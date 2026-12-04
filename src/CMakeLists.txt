set(
  TractographyTRX_SRCS
  itkTrxFileReader.cxx
  itkTrxFileWriter.cxx
  itkTrxGroup.cxx
  itkTrxStreamlineIOBase.cxx
  itkTrxStreamlineIO.cxx
  itkTrxStreamlineIOFactory.cxx
  itkTrxStreamlineData.cxx
  itkTrxStreamWriter.cxx
  itkTrxParcellationLabeler.cxx
  itkTrxGroupTdiMapper.cxx
)

itk_module_add_library(TractographyTRX ${TractographyTRX_SRCS})
target_link_libraries(TractographyTRX PRIVATE trx-cpp::trx)

# itk-module-init.cmake fetched trx-cpp, which built its vendored libzip
# ('zip'). Export and install both with this module's targets (ITKTargets for
# an in-tree build, TractographyTRXTargets for an external one), so projects
# using this module through find_package(ITK) -- from the ITK build tree or an
# installed ITK -- get trx-cpp::trx with its headers and link dependencies.
if(TractographyTRX_TRX_CPP_FETCHED)
  set_target_properties(trx zip PROPERTIES POSITION_INDEPENDENT_CODE ON)

  # Install the trx-cpp headers in their own directory under ITK's, so the
  # vendored json11.hpp and mio/ are only on the include path of code that
  # links trx-cpp::trx. trx/detail/zip_raii.h is private to trx's sources and
  # needs the libzip headers, which are not installed: libzip is only a
  # link-time dependency of trx.
  set(_trx_install_include_dir "${TractographyTRX_INSTALL_INCLUDE_DIR}/trx-cpp")
  get_target_property(_trx_source_dir trx SOURCE_DIR)
  install(
    DIRECTORY
      "${_trx_source_dir}/include/"
      "${_trx_source_dir}/third_party/mio/include/"
    DESTINATION "${_trx_install_include_dir}"
    COMPONENT Development
    FILES_MATCHING
    PATTERN "*.h"
    PATTERN "*.hpp"
    PATTERN "*.ipp"
    PATTERN "*.tpp"
    PATTERN "zip_raii.h" EXCLUDE
  )
  install(
    FILES "${_trx_source_dir}/third_party/json11/json11.hpp"
    DESTINATION "${_trx_install_include_dir}"
    COMPONENT Development
  )

  # Swap trx-cpp's and libzip's own install include dirs (<prefix>/include)
  # for the directory above.
  foreach(_target trx zip)
    get_target_property(_include_dirs ${_target} INTERFACE_INCLUDE_DIRECTORIES)
    if(_include_dirs)
      list(FILTER _include_dirs EXCLUDE REGEX "^\\$<INSTALL_INTERFACE:")
      set_target_properties(${_target} PROPERTIES INTERFACE_INCLUDE_DIRECTORIES "${_include_dirs}")
    endif()
  endforeach()
  target_include_directories(trx PUBLIC "$<INSTALL_INTERFACE:${_trx_install_include_dir}>")

  # trx-cpp includes <Eigen/Core>. ITK's internal Eigen is exposed only as
  # <itkeigen/Eigen/...> (ITK v5, and ITK main since May 2026), so plain
  # <Eigen/Core> does not resolve through ITK's Eigen target. In that case add
  # the itkeigen directory to trx. When an include dir already holds
  # Eigen/Core (e.g. ITK_USE_SYSTEM_EIGEN=ON), ITK's target provides it and
  # nothing is added.
  #
  # The build-tree path (in ITK's source tree for in-tree/superbuild builds)
  # must not reach the installed interface: an in-tree build uses the itkeigen
  # headers ITK installs; an external module build uses those of the ITK it was
  # built against.
  itk_module_load(ITKEigen3)
  foreach(_d ${ITKEigen3_INCLUDE_DIRS})
    get_filename_component(_d "${_d}" ABSOLUTE)
    if(EXISTS "${_d}/Eigen/Core")
      break()
    elseif(EXISTS "${_d}/itkeigen/Eigen/Core")
      if(ITK_SOURCE_DIR)
        set(_trx_eigen_install_dir "${ITK_INSTALL_INCLUDE_DIR}/itkeigen")
      else()
        set(_trx_eigen_install_dir "${_d}/itkeigen")
      endif()
      target_include_directories(trx PUBLIC
        "$<BUILD_INTERFACE:${_d}/itkeigen>"
        "$<INSTALL_INTERFACE:${_trx_eigen_install_dir}>"
      )
      message(STATUS "TractographyTRX Eigen include: ${_d}/itkeigen")
      break()
    endif()
  endforeach()

  # libzip links ZLIB::ZLIB, the bridge target itk-module-init.cmake creates so
  # that libzip's find_package(ZLIB) succeeds. It is not exported, so link
  # ITK's zlib target, which is, instead.
  foreach(_prop LINK_LIBRARIES INTERFACE_LINK_LIBRARIES)
    get_target_property(_libs zip ${_prop})
    if(_libs)
      string(REPLACE "ZLIB::ZLIB" "${TRX_ZLIB_TARGET}" _libs "${_libs}")
      set_target_properties(zip PROPERTIES ${_prop} "${_libs}")
    endif()
  endforeach()

  # Name, export (build tree) and install (install tree) trx and zip the way
  # ITK does its own third-party libraries, e.g. libitktrx-6.0.a, so they do not
  # clash with another trx-cpp or libzip installed in the same prefix.
  foreach(_target trx zip)
    itk_module_target(${_target})
  endforeach()
  set_target_properties(trx PROPERTIES EXPORT_NAME "${TractographyTRX_TRX_EXPORT_NAME}")
  set_target_properties(zip PROPERTIES EXPORT_NAME "${TractographyTRX_ZIP_EXPORT_NAME}")
endif()
