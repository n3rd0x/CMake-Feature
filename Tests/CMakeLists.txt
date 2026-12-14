# ************************************************************
# Self test of CMake-Feature. Configure, build and install:
#
#   cmake -S Tests -B build-test [-DCM_VERBOSE=ON]
#   cmake --build build-test
#   cmake --install build-test
#
# Conventions check (no configure needed):
#
#   cmake -P Tests/cmCheckConventions.cmake
# ************************************************************
cmake_minimum_required(VERSION 3.19)
project(FeatureTest VERSION 1.2.3.4 DESCRIPTION "CMake-Feature self test." LANGUAGES CXX)

include("${CMAKE_CURRENT_SOURCE_DIR}/../cmFeature.cmake")

# cm_assert(<condition-string> <text>): evaluates if(<condition>) in the caller's variables.
function(cm_assert in_condition in_text)
    cmake_language(EVAL CODE "if(NOT (${in_condition}))\n message(FATAL_ERROR [[Assertion failed: ${in_text}]])\nendif()")
endfunction()

# cm_assert_clean(<variable>...): none of the variables may leak into this scope.
function(cm_assert_clean)
    foreach(_variable IN LISTS ARGN)
        if(DEFINED ${_variable})
            message(FATAL_ERROR "Assertion failed: '${_variable}' leaked into the caller's scope.")
        endif()
    endforeach()
    unset(_variable)
endfunction()

cm_compiler_cxx_standard(17)
cm_assert(CMAKE_CXX_STANDARD_REQUIRED "standard not required")
cm_assert("CMAKE_CXX_STANDARD EQUAL 17" "standard: ${CMAKE_CXX_STANDARD}")
cm_initialise_cmake_system()
add_compile_definitions(VERSION="${PROJECT_VERSION}" RELEASE="${CM_PROJECT_BUILD_TIME}")

# Macros must not leak their locals or parsed arguments.
cm_assert_clean(_standard _required _extensions
    arg_EXTENSIONS arg_OPTIONAL arg_UNPARSED_ARGUMENTS arg_KEYWORDS_MISSING_VALUES)

# Project paths.
cm_assert(CM_PROJECT_BUILD_TIME "missing build time")
cm_assert(CM_PROJECT_PATH_OUTPUT_EXECUTABLE "missing executable path")
cm_assert("CMAKE_RUNTIME_OUTPUT_DIRECTORY STREQUAL CM_PROJECT_PATH_OUTPUT_EXECUTABLE" "runtime output directory")
cm_assert("CMAKE_INSTALL_PREFIX STREQUAL \"${CMAKE_BINARY_DIR}/Install\"" "install prefix: ${CMAKE_INSTALL_PREFIX}")
cm_assert("CMAKE_INSTALL_BINDIR STREQUAL \"bin\" AND CMAKE_INSTALL_LIBDIR STREQUAL \"lib\"" "install layout")
cm_assert("WIN32 OR CMAKE_INSTALL_RPATH" "missing install RPATH")
cm_assert(CMAKE_EXPORT_COMPILE_COMMANDS "compile_commands.json not enabled")
cm_assert(CMAKE_DEBUG_POSTFIX "missing debug postfix")

# Messages.
cm_message(STATUS "Status " "concatenated" " message")
cm_verbose("Verbose with ;semicolon")
cm_message_list(VERBOSE "A list:" one two three)
cm_message_variables(VERBOSE PROJECT_NAME UNDEFINED_VARIABLE)

# Utilities.
set(ENV{CM_TEST_PATH} "C:\\Some\\Path")
cm_env_path(env_path CM_TEST_PATH)
cm_assert("env_path STREQUAL \"C:/Some/Path\"" "cm_env_path: ${env_path}")

# Data without target and qt helpers that do not require Qt.
cm_add_data_target("${CMAKE_CURRENT_SOURCE_DIR}/data/Config.h" NAME "Renamed.h")
cm_qt_write_conf(qt.conf PLUGINS . TRANSLATIONS translations)
file(READ "${CMAKE_CURRENT_BINARY_DIR}/qt.conf" qt_conf)
cm_assert("qt_conf MATCHES \"Plugins=.\nTranslations=translations\"" "cm_qt_write_conf: ${qt_conf}")
cm_qt_generate_translation()

add_subdirectory(Lib)
add_subdirectory(App)
