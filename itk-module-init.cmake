option(TractographyTRX_FETCH_TRX_CPP "Fetch trx-cpp if not found" ON)
set(TRX_CPP_GIT_TAG "c8ed5c38f77a9ca69ae90edf0767bd710dc4a2db" CACHE STRING "trx-cpp git tag")

find_package(trx-cpp QUIET)
if(trx-cpp_FOUND)
  message(STATUS "Trx-cpp found via find_package. trx-cpp_DIR=${trx-cpp_DIR}")
endif()
if(NOT trx-cpp_FOUND)
  if(TractographyTRX_FETCH_TRX_CPP)
    set(TRX_BUILD_TESTS OFF)
    set(TRX_BUILD_EXAMPLES OFF)
    set(TRX_BUILD_BENCHMARKS OFF)
    # libzip builds its OSS-Fuzz executables by default.
    set(BUILD_OSSFUZZ OFF)
    include(FetchContent)

    # Pass ITK-provided Eigen and ZLIB targets so trx-cpp skips its own
    # find_package calls and uses them directly. ITK names its Eigen target
    # differently by version, so probe -- an unset/absent target makes trx-cpp
    # fetch its own Eigen, whose headers then collide with ITK's bundled Eigen:
    #   ITK v6: ITK::ITKEigen3Module
    #   ITK v5: ITKInternalEigen3::Eigen
    set(TRX_EIGEN3_TARGET "")
    foreach(_trx_eigen_cand ITK::ITKEigen3Module ITKEigen3Module ITK::ITKEigen ITKInternalEigen3::Eigen)
      if(TARGET ${_trx_eigen_cand})
        set(TRX_EIGEN3_TARGET "${_trx_eigen_cand}")
        break()
      endif()
    endforeach()
    unset(_trx_eigen_cand)
    if(NOT TRX_EIGEN3_TARGET)
      message(FATAL_ERROR
        "TractographyTRX: ITK exports no recognized Eigen3 target; trx-cpp would "
        "fetch its own Eigen and collide with ITK's bundled Eigen headers.")
    endif()

    # ITK exports its bundled ZLIB under different target names by version:
    #   ITK v6: ITK::ITKZLIBModule (namespaced export set)
    #   ITK v5: zlib               (non-namespaced export set; no module target)
    # find_package(ITK) above has already defined these, so probe for whichever
    # this ITK provides. Assigning a name ITK does not export makes libzip's
    # 'zip' link to a phantom target and fails at generate ("target not found").
    set(TRX_ZLIB_TARGET "")
    foreach(_trx_zlib_cand ITK::ITKZLIBModule ITKZLIBModule ITK::zlib zlib)
      if(TARGET ${_trx_zlib_cand})
        set(TRX_ZLIB_TARGET "${_trx_zlib_cand}")
        break()
      endif()
    endforeach()
    unset(_trx_zlib_cand)
    if(NOT TRX_ZLIB_TARGET)
      message(FATAL_ERROR
        "TractographyTRX: ITK exports none of ITK::ITKZLIBModule / ITKZLIBModule "
        "/ ITK::zlib / zlib as a target; cannot bridge ITK's ZLIB to libzip.")
    endif()

    # Bridge ITK's ZLIB to the standard ZLIB::ZLIB target so that libzip's
    # find_package(ZLIB REQUIRED) finds it when trx-cpp fetches libzip.
    if(NOT TARGET ZLIB::ZLIB)
      add_library(ZLIB::ZLIB INTERFACE IMPORTED GLOBAL)
      set_target_properties(ZLIB::ZLIB PROPERTIES
        INTERFACE_LINK_LIBRARIES "${TRX_ZLIB_TARGET}"
      )
    endif()

    # Pre-populate ZLIB cache variables so FindZLIB succeeds without zlib.h
    # on disk. In a fresh superbuild, zlib.h is generated into the ITK build
    # tree only after the ZLIB build step runs — but cmake configure needs
    # find_package(ZLIB 1.1.2 REQUIRED) to pass first. Setting these cache
    # vars satisfies FindZLIB's version check; the ZLIB::ZLIB target above
    # already exists so FindZLIB skips target creation.
    itk_module_load(ITKZLIB)
    list(GET ITKZLIB_INCLUDE_DIRS 0 _trx_itkzlib_include_dir)
    set(ZLIB_INCLUDE_DIR "${_trx_itkzlib_include_dir}" CACHE PATH "" FORCE)
    set(ZLIB_LIBRARY "ZLIB::ZLIB" CACHE STRING "" FORCE)
    set(ZLIB_VERSION_STRING "1.3.0" CACHE STRING "" FORCE)
    unset(_trx_itkzlib_include_dir)

    message(STATUS "TractographyTRX ZLIB bridge: ZLIB_INCLUDE_DIR=${ZLIB_INCLUDE_DIR}")
    message(STATUS "TractographyTRX ZLIB bridge: ZLIB::ZLIB -> ${TRX_ZLIB_TARGET}")

    # Fetch trx-cpp. It will fetch its own libzip, whose find_package(ZLIB)
    # will find our pre-populated cache vars and ZLIB::ZLIB target above.
    message(STATUS "trx-cpp not found; fetching ${TRX_CPP_GIT_TAG}")
    FetchContent_Declare(
      trx_cpp
      GIT_REPOSITORY https://github.com/tee-ar-ex/trx-cpp.git
      GIT_TAG ${TRX_CPP_GIT_TAG}
    )
    set(_saved_BUILD_SHARED_LIBS ${BUILD_SHARED_LIBS})
    set(BUILD_SHARED_LIBS OFF)
    # Always build trx-cpp's vendored libzip. Otherwise trx-cpp's
    # find_package(libzip CONFIG) picks up any libzip that happens to be
    # installed on the build machine (e.g. Homebrew's), and the exported trx
    # target then depends on a libzip::zip that projects using this ITK cannot
    # resolve.
    set(_saved_CMAKE_DISABLE_FIND_PACKAGE_libzip ${CMAKE_DISABLE_FIND_PACKAGE_libzip})
    set(CMAKE_DISABLE_FIND_PACKAGE_libzip TRUE)
    FetchContent_MakeAvailable(trx_cpp)
    set(CMAKE_DISABLE_FIND_PACKAGE_libzip ${_saved_CMAKE_DISABLE_FIND_PACKAGE_libzip})
    unset(_saved_CMAKE_DISABLE_FIND_PACKAGE_libzip)
    set(BUILD_SHARED_LIBS ${_saved_BUILD_SHARED_LIBS})
    unset(_saved_BUILD_SHARED_LIBS)
    if(NOT TARGET trx OR NOT TARGET zip)
      message(FATAL_ERROR
        "TractographyTRX: fetching trx-cpp did not define the trx and zip targets.")
    endif()
    # src/CMakeLists.txt exports and installs trx and zip with this module's
    # targets, under these names. ITK 6 exports its targets in the ITK::
    # namespace; ITK 5 exports them without one, so prefix the names there to
    # avoid clashing with a consumer's own trx or zip targets.
    set(TractographyTRX_TRX_CPP_FETCHED TRUE)
    if(ITK_LIBRARY_NAMESPACE)
      set(TractographyTRX_TRX_EXPORT_NAME "${ITK_LIBRARY_NAMESPACE}::trx")
      set(TractographyTRX_ZIP_EXPORT_NAME "${ITK_LIBRARY_NAMESPACE}::zip")
    else()
      set(TractographyTRX_TRX_EXPORT_NAME "itktrx")
      set(TractographyTRX_ZIP_EXPORT_NAME "itkzip")
    endif()
  else()
    find_package(trx-cpp REQUIRED)
  endif()
endif()

# Export code: define trx-cpp::trx for projects that
# find_package(ITK COMPONENTS TractographyTRX) (e.g. ANTs), from either the ITK
# build tree or an installed ITK.
if(TractographyTRX_TRX_CPP_FETCHED)
  # trx is exported with this module's targets (see src/CMakeLists.txt) as
  # ${TractographyTRX_TRX_EXPORT_NAME}; forward trx-cpp::trx to it. For an
  # externally built module, this code runs before the module's targets file is
  # loaded, so the forwarded target is resolved only when the consumer generates.
  set(TractographyTRX_EXPORT_CODE_COMMON "
if(NOT TARGET trx-cpp::trx)
  add_library(trx-cpp::trx INTERFACE IMPORTED)
  set_target_properties(trx-cpp::trx PROPERTIES
    INTERFACE_LINK_LIBRARIES \"${TractographyTRX_TRX_EXPORT_NAME}\"
  )
endif()
")
else()
  # trx-cpp came from find_package(trx-cpp); find the same package again.
  set(TractographyTRX_EXPORT_CODE_COMMON "
if(NOT TARGET trx-cpp::trx)
  find_package(trx-cpp CONFIG QUIET HINTS \"${trx-cpp_DIR}\")
endif()
")
endif()

set(TractographyTRX_EXPORT_CODE_BUILD "${TractographyTRX_EXPORT_CODE_COMMON}")
set(TractographyTRX_EXPORT_CODE_INSTALL "${TractographyTRX_EXPORT_CODE_COMMON}")
