# ************************************************************
# CMake-Feature: Install
# ************************************************************
#
# Install layout below CMAKE_INSTALL_PREFIX (default <binary-dir>/Install):
#   bin/      executables, DLLs, PDBs and runtime files next to them
#   lib/      shared and static libraries (shared runtime dependencies on Linux)
#   include/  headers
# The sub directories come from CMAKE_INSTALL_{BINDIR,LIBDIR,INCLUDEDIR}.
# DESTINATION arguments override them; relative paths are relative to the
# install prefix, so "cmake --install <dir> --prefix <other>" keeps working.
#
# Deployment of runtime dependencies (Qt, DLLs, compiler runtime) and of
# data (resources, config files, translations), each with two switches:
#
#   Option                    Default  Effect
#   CM_COPY_DATA              OFF      Copy/update data in Output on every build.
#   CM_COPY_DEPENDENCIES      OFF      Copy dependencies to Output on every build.
#   CM_INSTALL_DATA           OFF      "cmake --install" includes the data.
#   CM_INSTALL_DEPENDENCIES   ON       "cmake --install" includes the dependencies.
#
# Whatever the options, these targets always do the job on demand:
#   cm_copy_data, cm_copy_dependencies        copy to Output
#   cm_install_data, cm_install_dependencies  install the Data / Dependencies component
# ************************************************************
include_guard(GLOBAL)

option(CM_COPY_DATA "Copy and update data, resource and config files in Output on every build." OFF)
option(CM_COPY_DEPENDENCIES "Copy runtime dependencies (Qt, DLLs, compiler runtime) to Output on every build." OFF)
option(CM_INSTALL_DATA "Include data, resource and config files in 'cmake --install'." OFF)
option(CM_INSTALL_DEPENDENCIES "Include runtime dependencies (Qt, shared libraries, compiler runtime) in 'cmake --install'." ON)




# ************************************************************
# (Internal) Install Options of Data and Dependencies
# ************************************************************
# cm_internal_install_options(<out-var> <DATA|DEPENDENCIES> <component-or-empty>)
#   "COMPONENT <name> [EXCLUDE_FROM_ALL]" for install(). The component
#   defaults to Data or Dependencies, and the target cm_install_data or
#   cm_install_dependencies installs it on demand. EXCLUDE_FROM_ALL is added
#   when CM_INSTALL_<kind> is OFF, so a plain "cmake --install" skips it.
function(cm_internal_install_options out_options in_kind in_component)
    set(_component "${in_component}")
    if(NOT _component)
        if(in_kind STREQUAL "DATA")
            set(_component "Data")
        else()
            set(_component "Dependencies")
        endif()
        string(TOLOWER "${in_kind}" _group)
        if(NOT TARGET cm_install_${_group})
            add_custom_target(cm_install_${_group}
                COMMAND "${CMAKE_COMMAND}" --install "${CMAKE_BINARY_DIR}" --config "$<CONFIG>" --component ${_component}
                COMMENT "Installing the ${_component} component"
                VERBATIM
            )
            set_target_properties(cm_install_${_group} PROPERTIES FOLDER "CMakeFeature")
        endif()
    endif()

    set(_options COMPONENT ${_component})
    if(NOT CM_INSTALL_${in_kind})
        list(APPEND _options EXCLUDE_FROM_ALL)
    endif()
    set(${out_options} "${_options}" PARENT_SCOPE)
    unset(_component)
    unset(_group)
    unset(_options)
endfunction()




# ************************************************************
# (Internal) Default Destination
# ************************************************************
# cm_internal_install_destination(<out-var> <destination-or-empty> <BIN|LIB|INCLUDE>)
#   <destination> when given, else CMAKE_INSTALL_<kind>DIR, else bin, lib or
#   include.
function(cm_internal_install_destination out_destination in_destination in_kind)
    if(in_destination)
        set(_destination "${in_destination}")
    elseif(CMAKE_INSTALL_${in_kind}DIR)
        set(_destination "${CMAKE_INSTALL_${in_kind}DIR}")
    else()
        string(TOLOWER "${in_kind}" _destination)
    endif()
    set(${out_destination} "${_destination}" PARENT_SCOPE)
    unset(_destination)
endfunction()




# ************************************************************
# Install Target
# ************************************************************
# cm_install_target(<target>... [COMPONENT <name>])
#   Executables and DLLs to bin, libraries to lib, public headers
#   (PUBLIC_HEADER and public FILE_SETs, CMake 3.23+) to include, macOS
#   bundles to the install prefix.
function(cm_install_target)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 0 arg "" "COMPONENT" "")
    cm_internal_install_destination(_binary "" BIN)
    cm_internal_install_destination(_library "" LIB)
    cm_internal_install_destination(_include "" INCLUDE)
    set(_component "")
    if(arg_COMPONENT)
        set(_component COMPONENT ${arg_COMPONENT})
    endif()

    foreach(_target IN LISTS arg_UNPARSED_ARGUMENTS)
        set(_file_sets "")
        if(NOT CMAKE_VERSION VERSION_LESS 3.23)
            get_target_property(_header_sets ${_target} INTERFACE_HEADER_SETS)
            foreach(_header_set IN LISTS _header_sets)
                list(APPEND _file_sets FILE_SET ${_header_set} DESTINATION "${_include}" ${_component})
            endforeach()
        endif()
        install(TARGETS ${_target}
            BUNDLE DESTINATION "." ${_component}
            RUNTIME DESTINATION "${_binary}" ${_component}
            LIBRARY DESTINATION "${_library}" ${_component}
            ARCHIVE DESTINATION "${_library}" ${_component}
            PUBLIC_HEADER DESTINATION "${_include}" ${_component}
            ${_file_sets}
        )
        cm_verbose("Install target ${_target} to ${_binary}, ${_library}, ${_include}")
    endforeach()
    unset(_binary)
    unset(_library)
    unset(_include)
    unset(_component)
    unset(_target)
    unset(_file_sets)
    unset(_header_sets)
    unset(_header_set)
    unset(arg_COMPONENT)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Install Files Keeping the Directory Tree
# ************************************************************
# cm_install_tree(<file>... BASE <dir> [DESTINATION <dir>] [COMPONENT <name>])
#   Installs files under DESTINATION (default: include) with their path
#   relative to BASE, e.g. BASE src, file src/core/Lib.h -> include/core/Lib.h.
#   Files outside BASE are skipped.
function(cm_install_tree)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 0 arg "" "BASE;DESTINATION;COMPONENT" "")
    if(NOT arg_BASE)
        cm_message(FATAL_ERROR "cm_install_tree: BASE is required.")
    endif()
    get_filename_component(_base "${arg_BASE}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
    cm_internal_install_destination(_destination "${arg_DESTINATION}" INCLUDE)
    set(_component "")
    if(arg_COMPONENT)
        set(_component COMPONENT ${arg_COMPONENT})
    endif()

    set(_installed "")
    foreach(_file IN LISTS arg_UNPARSED_ARGUMENTS)
        get_filename_component(_file "${_file}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
        file(RELATIVE_PATH _relative "${_base}" "${_file}")
        if(_relative MATCHES "^\\.\\./")
            cm_verbose("Skip ${_file}: outside ${_base}")
            continue()
        endif()
        get_filename_component(_subdirectory "${_relative}" DIRECTORY)
        install(FILES "${_file}" DESTINATION "${_destination}/${_subdirectory}" ${_component})
        list(APPEND _installed "${_relative}")
    endforeach()
    cm_message_list(VERBOSE "Install to ${_destination}:" ${_installed})
    unset(_base)
    unset(_destination)
    unset(_component)
    unset(_installed)
    unset(_file)
    unset(_relative)
    unset(_subdirectory)
    unset(arg_BASE)
    unset(arg_DESTINATION)
    unset(arg_COMPONENT)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Install Debug Symbols
# ************************************************************
# cm_install_debug_symbols(<target> [DESTINATION <dir>] [COMPONENT <name>])
#   Installs the linker PDB file of an executable or shared library to bin
#   (MSVC and clang-cl only; a no-op elsewhere).
function(cm_install_debug_symbols in_target)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    if(NOT MSVC)
        return()
    endif()
    cmake_parse_arguments(PARSE_ARGV 1 arg "" "DESTINATION;COMPONENT" "")
    get_target_property(_type ${in_target} TYPE)
    if(NOT _type MATCHES "EXECUTABLE|SHARED_LIBRARY|MODULE_LIBRARY")
        cm_verbose("No linker PDB for ${in_target} (${_type}).")
        return()
    endif()

    cm_internal_install_destination(_destination "${arg_DESTINATION}" BIN)
    set(_component "")
    if(arg_COMPONENT)
        set(_component COMPONENT ${arg_COMPONENT})
    endif()
    install(FILES "$<TARGET_PDB_FILE:${in_target}>" DESTINATION "${_destination}" OPTIONAL ${_component})
    cm_verbose("Install debug symbols of ${in_target} to ${_destination}")
    unset(_type)
    unset(_destination)
    unset(_component)
    unset(arg_DESTINATION)
    unset(arg_COMPONENT)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Install Compiler Runtime
# ************************************************************
# cm_install_compiler_runtime([DESTINATION <dir>] [COMPONENT <name>])
#   Installs the compiler runtime libraries required on Windows to bin:
#   - MSVC:  the Visual C++ redist found by InstallRequiredSystemLibraries.
#   - MinGW: libstdc++, libgcc_s and libwinpthread, as reported by the compiler.
#   Also copied to Output/bin (cm_copy_dependencies). A no-op on other platforms.
function(cm_install_compiler_runtime)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 0 arg "" "DESTINATION;COMPONENT" "")
    cm_internal_install_destination(_destination "${arg_DESTINATION}" BIN)
    cm_internal_install_options(_options DEPENDENCIES "${arg_COMPONENT}")

    set(_files "")
    if(MSVC)
        # Only collect the files; installed below like the MinGW DLLs.
        set(CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS_SKIP TRUE)
        include(InstallRequiredSystemLibraries)
        set(_files ${CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS})
    elseif(WIN32 AND CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
        # Only one libgcc_s variant exists per toolchain (seh, dw2 or sjlj).
        set(_required libstdc++-6.dll libwinpthread-1.dll)
        set(_optional libgcc_s_seh-1.dll libgcc_s_dw2-1.dll libgcc_s_sjlj-1.dll)
        foreach(_dll IN LISTS _required _optional)
            execute_process(
                COMMAND "${CMAKE_CXX_COMPILER}" "-print-file-name=${_dll}"
                OUTPUT_VARIABLE _path
                OUTPUT_STRIP_TRAILING_WHITESPACE
                RESULT_VARIABLE _result
            )
            if(_result EQUAL 0 AND NOT _path STREQUAL _dll AND EXISTS "${_path}")
                list(APPEND _files "${_path}")
            elseif(_dll IN_LIST _required)
                cm_message(WARNING "MinGW runtime DLL not found: ${_dll}")
            else()
                cm_verbose("MinGW runtime DLL not available: ${_dll}")
            endif()
        endforeach()
    else()
        cm_verbose("No compiler runtime to install for this platform.")
        return()
    endif()

    if(_files)
        install(PROGRAMS ${_files} DESTINATION "${_destination}" ${_options})
        if(CM_PROJECT_PATH_OUTPUT_EXECUTABLE)
            cm_internal_copy_at_build(DEPENDENCIES compiler_runtime "" "${CM_PROJECT_PATH_OUTPUT_EXECUTABLE}"
                "Copying compiler runtime" ${_files})
        endif()
    endif()
    cm_message_list(VERBOSE "Compiler runtime:" ${_files})
    unset(_destination)
    unset(_options)
    unset(_files)
    unset(_required)
    unset(_optional)
    unset(_dll)
    unset(_path)
    unset(_result)
    unset(arg_DESTINATION)
    unset(arg_COMPONENT)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Install Runtime DLLs of a Target
# ************************************************************
# cm_install_runtime_dlls(<target> [DESTINATION <dir>] [COMPONENT <name>])
#   Installs the DLLs of all imported shared libraries a target links to, to
#   bin, and copies them next to the target (cm_copy_dependencies).
#   $<TARGET_RUNTIME_DLLS>, CMake 3.21+, Windows only, also when cross compiling.
function(cm_install_runtime_dlls in_target)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    if(NOT WIN32)
        return()
    endif()
    if(CMAKE_VERSION VERSION_LESS 3.21)
        cm_message(WARNING "cm_install_runtime_dlls requires CMake 3.21 or newer.")
        return()
    endif()
    cmake_parse_arguments(PARSE_ARGV 1 arg "" "DESTINATION;COMPONENT" "")
    cm_internal_install_destination(_destination "${arg_DESTINATION}" BIN)
    cm_internal_install_options(_options DEPENDENCIES "${arg_COMPONENT}")
    if(NOT IS_ABSOLUTE "${_destination}")
        set(_destination "\${CMAKE_INSTALL_PREFIX}/${_destination}")
    endif()

    # The DLL list may be empty, which "cmake -E copy" does not accept: copy
    # through a generated script, both at install and at build time.
    set(_script "${CMAKE_CURRENT_BINARY_DIR}/cm_dlls/${in_target}_$<CONFIG>.cmake")
    file(GENERATE OUTPUT "${_script}" CONTENT "
set(_dlls \"$<TARGET_RUNTIME_DLLS:${in_target}>\")
if(_dlls)
    file(COPY \${_dlls} DESTINATION \"\${CM_DESTINATION}\")
endif()
unset(_dlls)
")
    install(CODE "
        set(CM_DESTINATION \"${_destination}\")
        include(\"${_script}\")
        unset(CM_DESTINATION)
    " ${_options})
    cm_internal_add_copy_target(DEPENDENCIES "${in_target}_dlls" ${in_target} "Copying runtime DLLs of ${in_target}"
        COMMAND "${CMAKE_COMMAND}" "-DCM_DESTINATION=$<TARGET_FILE_DIR:${in_target}>" -P "${_script}")
    cm_verbose("Install runtime DLLs of ${in_target} to ${_destination}")
    unset(_destination)
    unset(_options)
    unset(_script)
    unset(arg_DESTINATION)
    unset(arg_COMPONENT)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Install Runtime Dependencies
# ************************************************************
# cm_install_runtime_dependencies(<target>... [DESTINATION <dir>] [DIRECTORIES <dir>...]
#                                 [COMPONENT <name>])
#   At install time, resolves the shared libraries the targets need
#   (file(GET_RUNTIME_DEPENDENCIES)) and installs them, except the ones of the
#   operating system. DESTINATION defaults to lib (bin on Windows).
#   DIRECTORIES are extra search directories. Skipped when cross compiling,
#   unless CMAKE_GET_RUNTIME_DEPENDENCIES_PLATFORM is set; for Windows targets
#   see also cm_install_runtime_dlls(). Install only: in the build tree the
#   RPATH already points to the libraries.
function(cm_install_runtime_dependencies)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    if(CMAKE_CROSSCOMPILING AND NOT CMAKE_GET_RUNTIME_DEPENDENCIES_PLATFORM)
        cm_verbose("Runtime dependencies are not resolved when cross compiling.")
        return()
    endif()
    cmake_parse_arguments(PARSE_ARGV 0 arg "" "DESTINATION;COMPONENT" "DIRECTORIES")
    cm_internal_install_options(_options DEPENDENCIES "${arg_COMPONENT}")
    if(WIN32)
        cm_internal_install_destination(_destination "${arg_DESTINATION}" BIN)
    else()
        cm_internal_install_destination(_destination "${arg_DESTINATION}" LIB)
    endif()
    if(NOT IS_ABSOLUTE "${_destination}")
        set(_destination "\${CMAKE_INSTALL_PREFIX}/${_destination}")
    endif()
    # Executables, libraries and modules are passed separately.
    set(_executables "")
    set(_libraries "")
    set(_modules "")
    foreach(_target IN LISTS arg_UNPARSED_ARGUMENTS)
        get_target_property(_type ${_target} TYPE)
        if(_type STREQUAL "EXECUTABLE")
            list(APPEND _executables "$<TARGET_FILE:${_target}>")
        elseif(_type STREQUAL "SHARED_LIBRARY")
            list(APPEND _libraries "$<TARGET_FILE:${_target}>")
        elseif(_type STREQUAL "MODULE_LIBRARY")
            list(APPEND _modules "$<TARGET_FILE:${_target}>")
        endif()
    endforeach()

    install(CODE "
        file(GET_RUNTIME_DEPENDENCIES
            EXECUTABLES ${_executables}
            LIBRARIES ${_libraries}
            MODULES ${_modules}
            DIRECTORIES ${arg_DIRECTORIES}
            RESOLVED_DEPENDENCIES_VAR _cm_resolved
            UNRESOLVED_DEPENDENCIES_VAR _cm_unresolved
            PRE_EXCLUDE_REGEXES [[^api-ms-]] [[^ext-ms-]]
            POST_EXCLUDE_REGEXES [[^/lib/]] [[^/lib64/]] [[^/usr/]] [[^/System/]] [[.*[Ss]ystem32/]] [[.*[Ss]ys[Ww][Oo][Ww]64/]]
        )
        foreach(_cm_file IN LISTS _cm_resolved)
            file(INSTALL \"\${_cm_file}\" DESTINATION \"${_destination}\" FOLLOW_SYMLINK_CHAIN)
        endforeach()
        if(_cm_unresolved)
            message(WARNING \"Unresolved runtime dependencies: \${_cm_unresolved}\")
        endif()
        unset(_cm_resolved)
        unset(_cm_unresolved)
        unset(_cm_file)
    " ${_options})
    cm_verbose("Install runtime dependencies of ${arg_UNPARSED_ARGUMENTS} to ${_destination}")
    unset(_destination)
    unset(_options)
    unset(_executables)
    unset(_libraries)
    unset(_modules)
    unset(_target)
    unset(_type)
    unset(arg_DESTINATION)
    unset(arg_COMPONENT)
    unset(arg_DIRECTORIES)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()
