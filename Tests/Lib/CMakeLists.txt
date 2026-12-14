cm_initialise_local_project("Lib" "Test shared library." LANGUAGES CXX)

add_library(FeatureLib SHARED src/Lib.cpp)
target_include_directories(FeatureLib PUBLIC "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>")
set_target_properties(FeatureLib PROPERTIES PUBLIC_HEADER "include/FeatureLib/Lib.h")
cm_install_target(FeatureLib)
