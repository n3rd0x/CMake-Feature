# ************************************************************
# CMake-Feature: Project
# ************************************************************
#
# Variables set by cm_initialise_cmake_system() in the calling scope:
#   CM_PROJECT_BUILD_TIME                   Configure date (dd/mm-YYYY).
#   CM_PROJECT_PATH_OUTPUT                  <binary-dir>/Output
#                                           (multi-config: <binary-dir>/$<CONFIG>/Output)
#   CM_PROJECT_PATH_OUTPUT_EXECUTABLE       <output>/bin
#   CM_PROJECT_PATH_OUTPUT_LIBRARY          <output>/lib
#   CM_PROJECT_PATH_OUTPUT_PDB              <output>/pdb (MSVC only)
#   CMAKE_{RUNTIME,LIBRARY,ARCHIVE,PDB}_OUTPUT_DIRECTORY, CMAKE_DEBUG_POSTFIX
#   CMAKE_INSTALL_RPATH                     $ORIGIN/../lib (@loader_path on macOS)
#
# Cache defaults (an explicit value always wins):
#   CMAKE_INSTALL_PREFIX                    <binary-dir>/Install
#   CMAKE_INSTALL_{BINDIR,LIBDIR,INCLUDEDIR} bin, lib, include
#   CMAKE_EXPORT_COMPILE_COMMANDS           ON
# ************************************************************
include_guard(GLOBAL)




# ************************************************************
# Initialise CMake System
# ************************************************************
# cm_initialise_cmake_system([OUTPUT <dir>] [BINARY <dir>] [LIBRARY <dir>] [PDB <dir>])
#   One call setup for the top level project: build type, output and install
#   paths, compiler options and the project summary. Arguments are forwarded
#   to cm_initialise_project_paths(). A macro so that the commands it calls
#   set their variables in the caller's scope.
macro(cm_initialise_cmake_system)
    cm_internal_trace(cm_initialise_cmake_system ${ARGV})
    string(TIMESTAMP CM_PROJECT_BUILD_TIME "%d/%m-%Y")
    if(NOT DEFINED CMAKE_DEBUG_POSTFIX)
        set(CMAKE_DEBUG_POSTFIX "_d")
    endif()
    # CMake creates this entry empty; an explicit ON/OFF is kept.
    if("${CMAKE_EXPORT_COMPILE_COMMANDS}" STREQUAL "")
        set(CMAKE_EXPORT_COMPILE_COMMANDS ON CACHE BOOL "Write compile_commands.json (clangd, IDEs)." FORCE)
    endif()

    cm_initialise_build_type()
    cm_initialise_project_paths(${ARGV})
    cm_compiler_apply_options()
    cm_print_project_summary()
endmacro()




# ************************************************************
# Initialise Build Type
# ************************************************************
# cm_initialise_build_type([<default>])
#   For single-config generators: sets CMAKE_BUILD_TYPE to <default>
#   (or CM_DEFAULT_BUILD_TYPE, or RelWithDebInfo) when none was given.
function(cm_initialise_build_type)
    get_property(_multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
    if(_multi_config)
        cm_verbose("Multi-config generator, configurations: ${CMAKE_CONFIGURATION_TYPES}")
        return()
    endif()

    if(NOT CMAKE_BUILD_TYPE)
        if(ARGC GREATER 0)
            set(_build_type "${ARGV0}")
        elseif(CM_DEFAULT_BUILD_TYPE)
            set(_build_type "${CM_DEFAULT_BUILD_TYPE}")
        else()
            set(_build_type "RelWithDebInfo")
        endif()
        set(CMAKE_BUILD_TYPE "${_build_type}" CACHE STRING "Build type." FORCE)
        cm_verbose("No build type given, using ${_build_type}.")
    endif()
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS Debug Release RelWithDebInfo MinSizeRel)
    unset(_multi_config)
    unset(_build_type)
endfunction()




# ************************************************************
# Initialise Project Paths
# ************************************************************
# cm_initialise_project_paths([OUTPUT <dir>] [BINARY <dir>] [LIBRARY <dir>] [PDB <dir>])
#   Build output: OUTPUT defaults to <binary-dir>/Output, or
#   <binary-dir>/<Config>/Output for multi-config generators; BINARY, LIBRARY
#   and PDB are sub directories of it (bin, lib, pdb).
#   Install: prefix <binary-dir>/Install with bin, lib and include below it,
#   and an install RPATH so executables in bin find the libraries in lib.
function(cm_initialise_project_paths)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 0 arg "" "OUTPUT;BINARY;LIBRARY;PDB" "")
    get_property(_multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
    if(NOT arg_OUTPUT)
        if(_multi_config)
            set(arg_OUTPUT "${CMAKE_BINARY_DIR}/$<CONFIG>/Output")
        else()
            set(arg_OUTPUT "${CMAKE_BINARY_DIR}/Output")
        endif()
    endif()
    if(NOT arg_BINARY)
        set(arg_BINARY "bin")
    endif()
    if(NOT arg_LIBRARY)
        set(arg_LIBRARY "lib")
    endif()
    if(NOT arg_PDB)
        set(arg_PDB "pdb")
    endif()

    # Output directories. A generator expression in the path stops multi-config
    # generators from appending their own per-config sub directory.
    set(_executable "${arg_OUTPUT}/${arg_BINARY}")
    set(_library "${arg_OUTPUT}/${arg_LIBRARY}")
    set(CM_PROJECT_PATH_OUTPUT "${arg_OUTPUT}" PARENT_SCOPE)
    set(CM_PROJECT_PATH_OUTPUT_EXECUTABLE "${_executable}" PARENT_SCOPE)
    set(CM_PROJECT_PATH_OUTPUT_LIBRARY "${_library}" PARENT_SCOPE)
    set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${_executable}" PARENT_SCOPE)
    set(CMAKE_LIBRARY_OUTPUT_DIRECTORY "${_library}" PARENT_SCOPE)
    set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${_library}" PARENT_SCOPE)
    if(MSVC)
        set(CM_PROJECT_PATH_OUTPUT_PDB "${arg_OUTPUT}/${arg_PDB}" PARENT_SCOPE)
        set(CMAKE_PDB_OUTPUT_DIRECTORY "${arg_OUTPUT}/${arg_PDB}" PARENT_SCOPE)
    endif()

    # Install layout. Cache entries without FORCE keep any explicit value.
    if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
        set(CMAKE_INSTALL_PREFIX "${CMAKE_BINARY_DIR}/Install" CACHE PATH "Install path prefix." FORCE)
    endif()
    set(CMAKE_INSTALL_BINDIR "bin" CACHE PATH "Executables and DLLs, relative to the install prefix.")
    set(CMAKE_INSTALL_LIBDIR "lib" CACHE PATH "Libraries, relative to the install prefix.")
    set(CMAKE_INSTALL_INCLUDEDIR "include" CACHE PATH "Headers, relative to the install prefix.")

    # Installed executables find the installed shared libraries.
    if(NOT DEFINED CMAKE_INSTALL_RPATH)
        if(APPLE)
            set(CMAKE_INSTALL_RPATH "@loader_path/../${CMAKE_INSTALL_LIBDIR}" PARENT_SCOPE)
        elseif(UNIX)
            set(CMAKE_INSTALL_RPATH "\$ORIGIN/../${CMAKE_INSTALL_LIBDIR}" PARENT_SCOPE)
        endif()
    endif()

    cm_verbose("Output directory: ${arg_OUTPUT}")
    cm_verbose("Executable directory: ${_executable}")
    cm_verbose("Library directory: ${_library}")
    cm_verbose("Install directory: ${CMAKE_INSTALL_PREFIX} (${CMAKE_INSTALL_BINDIR}, ${CMAKE_INSTALL_LIBDIR}, ${CMAKE_INSTALL_INCLUDEDIR})")
    unset(_multi_config)
    unset(_executable)
    unset(_library)
    unset(arg_OUTPUT)
    unset(arg_BINARY)
    unset(arg_LIBRARY)
    unset(arg_PDB)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Print Project Summary
# ************************************************************
# cm_print_project_summary()
#   Project, version, platform, compilers, language standards, warning
#   preset, build type and install prefix. Details are verbose.
function(cm_print_project_summary)
    set(_line "**********************************************************************")
    message(STATUS "${_line}")
    message(STATUS "* Project:      ${CMAKE_PROJECT_NAME}")
    if(CMAKE_PROJECT_DESCRIPTION)
        message(STATUS "* Description:  ${CMAKE_PROJECT_DESCRIPTION}")
    endif()
    if(CMAKE_PROJECT_VERSION)
        message(STATUS "* Version:      ${CMAKE_PROJECT_VERSION}")
    endif()
    if(CM_PROJECT_BUILD_TIME)
        message(STATUS "* Time:         ${CM_PROJECT_BUILD_TIME}")
    endif()
    if(CMAKE_CROSSCOMPILING)
        message(STATUS "* Target:       ${CMAKE_SYSTEM_NAME} (${CMAKE_SYSTEM_PROCESSOR}), cross compiling")
    else()
        message(STATUS "* Platform:     ${CMAKE_SYSTEM_NAME} (${CMAKE_SYSTEM_PROCESSOR})")
    endif()
    foreach(_language C CXX)
        if(CMAKE_${_language}_COMPILER_LOADED)
            if(_language STREQUAL "CXX")
                set(_label "C++")
            else()
                set(_label "C")
            endif()
            set(_compiler "${CMAKE_${_language}_COMPILER_ID} ${CMAKE_${_language}_COMPILER_VERSION}")
            if(DEFINED CMAKE_${_language}_STANDARD)
                string(APPEND _compiler " (${_label}${CMAKE_${_language}_STANDARD})")
            endif()
            string(SUBSTRING "${_label} Compiler:     " 0 14 _label)
            message(STATUS "* ${_label}${_compiler}")
        endif()
    endforeach()
    if(DEFINED CM_COMPILER_WARNINGS)
        set(_warnings "${CM_COMPILER_WARNINGS}")
        if(CM_COMPILER_WARNINGS_AS_ERRORS)
            string(APPEND _warnings " (as errors)")
        endif()
        message(STATUS "* Warnings:     ${_warnings}")
    endif()

    get_property(_multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
    if(_multi_config)
        message(STATUS "* Configs:      ${CMAKE_CONFIGURATION_TYPES}")
    else()
        message(STATUS "* Build Type:   ${CMAKE_BUILD_TYPE}")
    endif()
    message(STATUS "* Install:      ${CMAKE_INSTALL_PREFIX}")
    if(DEFINED CM_COPY_DATA)
        message(STATUS "* Copy:         data ${CM_COPY_DATA}, dependencies ${CM_COPY_DEPENDENCIES}")
        message(STATUS "* Install with: data ${CM_INSTALL_DATA}, dependencies ${CM_INSTALL_DEPENDENCIES}")
    endif()
    message(STATUS "${_line}")

    cm_verbose("Host: ${CMAKE_HOST_SYSTEM} (${CMAKE_HOST_SYSTEM_PROCESSOR})")
    cm_verbose("CMake: ${CMAKE_VERSION} (${CMAKE_GENERATOR})")
    foreach(_language C CXX)
        if(CMAKE_${_language}_COMPILER_LOADED)
            cm_verbose("${_language} compiler: ${CMAKE_${_language}_COMPILER}")
        endif()
    endforeach()
    if(MSVC)
        cm_verbose("MSVC: ${MSVC_VERSION} (toolset ${MSVC_TOOLSET_VERSION})")
    endif()
    if(CMAKE_TOOLCHAIN_FILE)
        cm_verbose("Toolchain file: ${CMAKE_TOOLCHAIN_FILE}")
    endif()
    cm_verbose("Library suffixes: ${CMAKE_FIND_LIBRARY_SUFFIXES}")
    unset(_line)
    unset(_language)
    unset(_compiler)
    unset(_label)
    unset(_warnings)
    unset(_multi_config)
endfunction()




# ************************************************************
# Initialise Local Project
# ************************************************************
# cm_initialise_local_project(<name> <description> [VERSION <version>] [LANGUAGES <lang>...])
#   Calls project() for a sub project. VERSION defaults to the top level
#   project version, LANGUAGES to the languages enabled so far. A macro
#   because project() must run in the caller's scope.
macro(cm_initialise_local_project in_name in_description)
    cm_internal_trace(cm_initialise_local_project "${in_name}" "${in_description}" ${ARGN})
    cmake_parse_arguments(arg "" "VERSION" "LANGUAGES" ${ARGN})
    if(arg_UNPARSED_ARGUMENTS)
        cm_message(AUTHOR_WARNING "cm_initialise_local_project(${in_name}): unknown arguments: ${arg_UNPARSED_ARGUMENTS}")
    endif()

    set(_version "${arg_VERSION}")
    if(NOT _version)
        set(_version "${CMAKE_PROJECT_VERSION}")
    endif()
    set(_languages ${arg_LANGUAGES})
    if(NOT _languages)
        get_property(_languages GLOBAL PROPERTY ENABLED_LANGUAGES)
        list(REMOVE_ITEM _languages NONE RC)
    endif()

    set(_arguments "${in_name}" DESCRIPTION "${in_description}" LANGUAGES ${_languages})
    if(_version)
        list(APPEND _arguments VERSION "${_version}")
    endif()
    project(${_arguments})

    message(STATUS "----------------------------------------------------------------------")
    message(STATUS "- ${PROJECT_NAME}: ${PROJECT_DESCRIPTION}")
    cm_verbose("Languages: ${_languages}")
    cm_verbose("Version: ${PROJECT_VERSION}")

    unset(_version)
    unset(_languages)
    unset(_arguments)
    unset(arg_VERSION)
    unset(arg_LANGUAGES)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endmacro()
