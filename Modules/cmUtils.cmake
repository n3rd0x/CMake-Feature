# ************************************************************
# CMake-Feature: Utilities
# ************************************************************
include_guard(GLOBAL)




# ************************************************************
# Environment Path
# ************************************************************
# cm_env_path(<out-var> <env-var>)
#   Reads a path from the environment, converts backslashes to forward
#   slashes and strips quotes. <out-var> is unset when the variable is empty.
function(cm_env_path out_path in_env)
    set(_value "$ENV{${in_env}}")
    if(_value STREQUAL "")
        unset(${out_path} PARENT_SCOPE)
    else()
        # Not file(TO_CMAKE_PATH): it splits on ':' on non-Windows hosts.
        string(REPLACE "\\" "/" _value "${_value}")
        string(REPLACE "\"" "" _value "${_value}")
        cm_verbose("Environment ${in_env} = ${_value}")
        set(${out_path} "${_value}" PARENT_SCOPE)
    endif()
    unset(_value)
endfunction()




# ************************************************************
# Clear Cache Entries if a Variable Changed
# ************************************************************
# cm_clear_if_changed(<variable> <cache-var>...)
#   Unsets the given cache entries when <variable> differs from the value it
#   had on the previous configure, so dependent find_*() calls run again.
function(cm_clear_if_changed in_variable)
    set(_previous "CM_PREVIOUS_${in_variable}")
    if(DEFINED CACHE{${_previous}} AND NOT "${${in_variable}}" STREQUAL "$CACHE{${_previous}}")
        cm_verbose("${in_variable} changed, clearing: ${ARGN}")
        foreach(_cache_variable IN LISTS ARGN)
            unset(${_cache_variable} CACHE)
        endforeach()
    endif()
    set(${_previous} "${${in_variable}}" CACHE INTERNAL "Previous value of ${in_variable}.")
    unset(_previous)
    unset(_cache_variable)
endfunction()




# ************************************************************
# Print Target
# ************************************************************
# cm_print_target(<target> [LEVEL <level>])
#   Prints the most relevant properties of a target (default level: STATUS).
function(cm_print_target in_target)
    cmake_parse_arguments(PARSE_ARGV 1 arg "" "LEVEL" "")
    if(NOT arg_LEVEL)
        set(arg_LEVEL STATUS)
    endif()
    if(NOT TARGET ${in_target})
        cm_message(WARNING "cm_print_target: '${in_target}' is not a target.")
        return()
    endif()

    cm_message(${arg_LEVEL} "Target ${in_target}:")
    foreach(_property
        TYPE
        IMPORTED
        OUTPUT_NAME
        CXX_STANDARD
        SOURCES
        INCLUDE_DIRECTORIES
        INTERFACE_INCLUDE_DIRECTORIES
        COMPILE_DEFINITIONS
        COMPILE_OPTIONS
        LINK_LIBRARIES
        INTERFACE_LINK_LIBRARIES
        IMPORTED_LOCATION
    )
        get_target_property(_value ${in_target} ${_property})
        if(_value)
            cm_message_list(${arg_LEVEL} "  ${_property}:" ${_value})
        endif()
    endforeach()
    unset(_property)
    unset(_value)
    unset(arg_LEVEL)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# (Internal) Runtime Output Directory
# ************************************************************
# cm_internal_runtime_output_dir(<out-var>)
#   Directory where executables are placed, with "/$<CONFIG>" appended for
#   multi-config generators.
function(cm_internal_runtime_output_dir out_directory)
    if(CMAKE_RUNTIME_OUTPUT_DIRECTORY)
        set(_directory "${CMAKE_RUNTIME_OUTPUT_DIRECTORY}")
    elseif(CM_PROJECT_PATH_OUTPUT_EXECUTABLE)
        set(_directory "${CM_PROJECT_PATH_OUTPUT_EXECUTABLE}")
    else()
        set(_directory "${CMAKE_CURRENT_BINARY_DIR}")
    endif()

    get_property(_multi_config GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
    if(_multi_config AND NOT _directory MATCHES "\\$<")
        string(APPEND _directory "/$<CONFIG>")
    endif()
    set(${out_directory} "${_directory}" PARENT_SCOPE)
    unset(_directory)
    unset(_multi_config)
endfunction()




# ************************************************************
# (Internal) Destination Next to a Target
# ************************************************************
# cm_internal_target_destination(<out-var> <target-or-empty> <subdir-or-empty>)
#   $<TARGET_FILE_DIR:target>, or the runtime output directory without a
#   target, with "/<subdir>" appended when given.
function(cm_internal_target_destination out_destination in_target in_subdir)
    if(in_target)
        set(_destination "$<TARGET_FILE_DIR:${in_target}>")
    else()
        cm_internal_runtime_output_dir(_destination)
    endif()
    if(in_subdir)
        string(APPEND _destination "/${in_subdir}")
    endif()
    set(${out_destination} "${_destination}" PARENT_SCOPE)
    unset(_destination)
endfunction()




# ************************************************************
# (Internal) Copy Target
# ************************************************************
# cm_internal_add_copy_target(<DATA|DEPENDENCIES> <name> <target-or-empty> <comment> COMMAND <command>...)
#   Adds a custom target cm_copy_<kind>_<name> (lower case, e.g.
#   cm_copy_data_app_settings_ini; "_2", "_3", ... when taken) running the
#   commands and attaches it to the umbrella target cm_copy_data or
#   cm_copy_dependencies, which runs them
#   on demand. When CM_COPY_<kind> is ON it also runs on every build (ALL).
#   With a <target> it runs after that target is built, so the copy can use
#   its output (e.g. $<TARGET_RUNTIME_DLLS>).
function(cm_internal_add_copy_target in_kind in_name in_target in_comment)
    string(TOLOWER "${in_kind}" _group)
    string(MAKE_C_IDENTIFIER "cm_copy_${_group}_${in_name}" _copy_target)
    string(TOLOWER "${_copy_target}" _copy_target)
    set(_base_name "${_copy_target}")
    set(_index 1)
    while(TARGET ${_copy_target})
        math(EXPR _index "${_index} + 1")
        set(_copy_target "${_base_name}_${_index}")
    endwhile()

    set(_all "")
    if(CM_COPY_${in_kind})
        set(_all ALL)
    endif()
    add_custom_target(${_copy_target} ${_all} ${ARGN} COMMENT "${in_comment}" VERBATIM)
    set_target_properties(${_copy_target} PROPERTIES FOLDER "CMakeFeature")
    if(in_target)
        add_dependencies(${_copy_target} ${in_target})
    endif()

    if(NOT TARGET cm_copy_${_group})
        add_custom_target(cm_copy_${_group})
        set_target_properties(cm_copy_${_group} PROPERTIES FOLDER "CMakeFeature")
    endif()
    add_dependencies(cm_copy_${_group} ${_copy_target})
    cm_verbose("Copy target ${_copy_target} in cm_copy_${_group} (every build: ${CM_COPY_${in_kind}})")
    unset(_group)
    unset(_copy_target)
    unset(_base_name)
    unset(_index)
    unset(_all)
endfunction()




# ************************************************************
# (Internal) Copy Files at Build Time
# ************************************************************
# cm_internal_copy_at_build(<DATA|DEPENDENCIES> <name> <target-or-empty> <destination> <comment>
#                           [DIRECTORY] <path>...)
#   Copies files (or, with DIRECTORY, the content of directories) to
#   <destination> through cm_internal_add_copy_target(). Only changed files are
#   copied, so running it again updates the destination. Paths may be
#   generator expressions without semicolons.
function(cm_internal_copy_at_build in_kind in_name in_target in_destination in_comment)
    cmake_parse_arguments(PARSE_ARGV 5 arg "DIRECTORY" "" "")
    if(NOT arg_UNPARSED_ARGUMENTS)
        return()
    endif()

    set(_commands COMMAND "${CMAKE_COMMAND}" -E make_directory "${in_destination}")
    if(arg_DIRECTORY)
        set(_copy copy_directory)
        if(NOT CMAKE_VERSION VERSION_LESS 3.26)
            set(_copy copy_directory_if_different)
        endif()
        foreach(_path IN LISTS arg_UNPARSED_ARGUMENTS)
            list(APPEND _commands COMMAND "${CMAKE_COMMAND}" -E ${_copy} "${_path}" "${in_destination}")
        endforeach()
    else()
        list(APPEND _commands COMMAND "${CMAKE_COMMAND}" -E copy_if_different ${arg_UNPARSED_ARGUMENTS} "${in_destination}")
    endif()

    cm_internal_add_copy_target(${in_kind} "${in_name}" "${in_target}" "${in_comment}" ${_commands})
    cm_message_list(VERBOSE "Copy to ${in_destination}:" ${arg_UNPARSED_ARGUMENTS})
    unset(_commands)
    unset(_copy)
    unset(_path)
    unset(arg_DIRECTORY)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()
