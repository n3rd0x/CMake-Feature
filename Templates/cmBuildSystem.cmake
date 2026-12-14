# ************************************************************
# Template: copy next to the top level CMakeLists.txt and include it right
# after project():
#
#   project(MyProject VERSION 1.0.0 LANGUAGES CXX)
#   include("${CMAKE_CURRENT_SOURCE_DIR}/BuildSystem.cmake")
#   cm_compiler_cxx_standard(17)
#   cm_initialise_cmake_system()
# ************************************************************

# Project local CMake modules (include(<Name>) looks here first).
list(PREPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/Sources/CMake")

# CMake-Feature (sets CM_FEATURE_DIR).
include("${CMAKE_CURRENT_SOURCE_DIR}/Sub-Repos/CMake-Feature/cmFeature.cmake")
