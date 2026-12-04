cmake_minimum_required(VERSION 3.16.3 FATAL_ERROR)

# A downstream project that uses TractographyTRX only through
# find_package(ITK). Point ITK_DIR at an installed ITK
# (<prefix>/lib/cmake/ITK-X.Y) or at an ITK build tree that has the
# TractographyTRX module enabled. It checks that the exported targets carry
# everything needed to compile and link code that uses both the ITK TRX
# classes and the trx-cpp API directly.
project(TractographyTRXConsumer LANGUAGES CXX)

find_package(ITK REQUIRED COMPONENTS ITKCommon TractographyTRX)

if(NOT TARGET trx-cpp::trx)
  message(FATAL_ERROR
    "find_package(ITK COMPONENTS TractographyTRX) did not define trx-cpp::trx")
endif()

add_executable(TractographyTRXConsumer TractographyTRXConsumer.cxx)
if(TARGET ITK::TractographyTRXModule)
  # ITK 6 module interface targets.
  target_link_libraries(TractographyTRXConsumer
    PRIVATE
      ITK::ITKCommonModule
      ITK::TractographyTRXModule
      trx-cpp::trx
  )
else()
  # ITK 5.
  include(${ITK_USE_FILE})
  target_link_libraries(TractographyTRXConsumer
    PRIVATE
      ${ITK_LIBRARIES}
      trx-cpp::trx
  )
endif()

enable_testing()
add_test(
  NAME TractographyTRXConsumer
  COMMAND TractographyTRXConsumer "${CMAKE_CURRENT_BINARY_DIR}/consumer.trx"
)
