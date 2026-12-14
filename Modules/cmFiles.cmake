# ************************************************************
# CMake-Feature: Files
# ************************************************************
include_guard(GLOBAL)




# ************************************************************
# Glob Files
# ************************************************************
# cm_glob(<out-var> PATTERNS <glob>... [RECURSE] [DIRECTORIES <dir>...])
#   Globs with CONFIGURE_DEPENDS so new or removed files trigger a re-configure.
#   Patterns are relative to each directory (default: current source dir).
#   Example: cm_glob(sources DIRECTORIES src PATTERNS *.cpp *.h)
function(cm_glob out_files)
    cmake_parse_arguments(PARSE_ARGV 1 arg "RECURSE" "" "DIRECTORIES;PATTERNS")
    if(NOT arg_PATTERNS)
        cm_message(FATAL_ERROR "cm_glob: PATTERNS is required.")
    endif()
    if(NOT arg_DIRECTORIES)
        set(arg_DIRECTORIES "${CMAKE_CURRENT_SOURCE_DIR}")
    endif()

    set(_globs "")
    foreach(_directory IN LISTS arg_DIRECTORIES)
        get_filename_component(_directory "${_directory}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
        foreach(_pattern IN LISTS arg_PATTERNS)
            list(APPEND _globs "${_directory}/${_pattern}")
        endforeach()
    endforeach()

    if(arg_RECURSE)
        file(GLOB_RECURSE _files CONFIGURE_DEPENDS ${_globs})
    else()
        file(GLOB _files CONFIGURE_DEPENDS ${_globs})
    endif()
    list(SORT _files)

    # Verbose: file names relative to the current source directory.
    list(LENGTH _files _count)
    set(_relatives "")
    foreach(_file IN LISTS _files)
        file(RELATIVE_PATH _relative "${CMAKE_CURRENT_SOURCE_DIR}" "${_file}")
        list(APPEND _relatives "${_relative}")
    endforeach()
    cm_message_list(VERBOSE "cm_glob(${out_files}): ${_count} file(s)" ${_relatives})

    set(${out_files} "${_files}" PARENT_SCOPE)
    unset(_globs)
    unset(_directory)
    unset(_pattern)
    unset(_files)
    unset(_count)
    unset(_relatives)
    unset(_file)
    unset(_relative)
    unset(arg_RECURSE)
    unset(arg_DIRECTORIES)
    unset(arg_PATTERNS)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Copy Data Files at Build Time
# ************************************************************
# cm_add_data_target(<file>... [TARGET <target>] [SUBDIR <dir>] [NAME <name>] [GENERATE]
#                    [INSTALL [DESTINATION <dir>] [COMPONENT <name>]])
#   Copies data files (resources, config files, ...) next to the executables:
#   to the output directory of TARGET, else the runtime output directory, in
#   SUBDIR when given. Only changed files are copied, so a copy also updates.
#   Runs on every build with CM_COPY_DATA (default OFF), else with the target
#   cm_copy_data. GENERATE runs configure_file(@ONLY) on the file first. NAME
#   renames the file and is only valid with a single file.
#   INSTALL also installs the files to DESTINATION (default: bin/<SUBDIR>) in
#   the Data component (CM_INSTALL_DATA, target cm_install_data).
function(cm_add_data_target)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 0 arg "GENERATE;INSTALL" "TARGET;SUBDIR;NAME;DESTINATION;COMPONENT" "")
    list(LENGTH arg_UNPARSED_ARGUMENTS _count)
    if(arg_NAME AND _count GREATER 1)
        cm_message(FATAL_ERROR "cm_add_data_target: NAME requires a single file.")
    endif()

    set(_files "")
    foreach(_source IN LISTS arg_UNPARSED_ARGUMENTS)
        get_filename_component(_source "${_source}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
        if(NOT EXISTS "${_source}")
            cm_message(WARNING "cm_add_data_target: failed to locate ${_source}")
            continue()
        endif()

        get_filename_component(_name "${_source}" NAME)
        if(arg_NAME)
            set(_name "${arg_NAME}")
        endif()

        if(arg_GENERATE)
            configure_file("${_source}" "${CMAKE_CURRENT_BINARY_DIR}/cm_data/${_name}" @ONLY)
            set(_source "${CMAKE_CURRENT_BINARY_DIR}/cm_data/${_name}")
        elseif(arg_NAME)
            configure_file("${_source}" "${CMAKE_CURRENT_BINARY_DIR}/cm_data/${_name}" COPYONLY)
            set(_source "${CMAKE_CURRENT_BINARY_DIR}/cm_data/${_name}")
        endif()
        list(APPEND _files "${_source}")
    endforeach()

    cm_internal_target_destination(_destination "${arg_TARGET}" "${arg_SUBDIR}")
    # Target name: <target or output>_<first file>, e.g. cm_copy_data_app_settings_ini.
    set(_copy_name "output")
    if(arg_TARGET)
        set(_copy_name "${arg_TARGET}")
    endif()
    if(_files)
        list(GET _files 0 _first_file)
        get_filename_component(_first_file "${_first_file}" NAME)
        string(APPEND _copy_name "_${_first_file}")
    endif()
    cm_internal_copy_at_build(DATA "${_copy_name}" "${arg_TARGET}" "${_destination}" "Copying data files" ${_files})

    if(arg_INSTALL AND _files)
        cm_internal_install_destination(_install_directory "${arg_DESTINATION}" BIN)
        if(arg_SUBDIR AND NOT arg_DESTINATION)
            string(APPEND _install_directory "/${arg_SUBDIR}")
        endif()
        cm_internal_install_options(_options DATA "${arg_COMPONENT}")
        install(FILES ${_files} DESTINATION "${_install_directory}" ${_options})
        cm_verbose("Install data files to ${_install_directory}")
    endif()
    unset(_count)
    unset(_files)
    unset(_source)
    unset(_name)
    unset(_destination)
    unset(_copy_name)
    unset(_first_file)
    unset(_install_directory)
    unset(_options)
    unset(arg_GENERATE)
    unset(arg_INSTALL)
    unset(arg_TARGET)
    unset(arg_SUBDIR)
    unset(arg_NAME)
    unset(arg_DESTINATION)
    unset(arg_COMPONENT)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Configure a Runtime File
# ************************************************************
# cm_configure_runtime_file(<template> [NAME <name>] [TARGET <target>] [SUBDIR <dir>]
#                           [INSTALL] [DESTINATION <install-dir>] [COMPONENT <name>])
#   Generic per-configuration config file (e.g. a plugins.cfg). The template is
#   expanded twice: @VAR@ through configure_file(), then generator expressions
#   such as $<CONFIG> or $<$<CONFIG:Debug>:_d> through file(GENERATE). The
#   result is copied next to the executables like cm_add_data_target(), and
#   installed with INSTALL (DESTINATION defaults to bin) in the Data component.
function(cm_configure_runtime_file in_template)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 1 arg "INSTALL" "NAME;TARGET;SUBDIR;DESTINATION;COMPONENT" "")
    get_filename_component(_template "${in_template}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
    if(NOT EXISTS "${_template}")
        cm_message(WARNING "cm_configure_runtime_file: failed to locate ${_template}")
        return()
    endif()

    if(NOT arg_NAME)
        get_filename_component(arg_NAME "${_template}" NAME)
        string(REGEX REPLACE "(_in|\\.in)(\\.[^.]*)?$" "\\2" arg_NAME "${arg_NAME}")
    endif()

    set(_base "${CMAKE_CURRENT_BINARY_DIR}/cm_runtime")
    set(_generated "${_base}/$<CONFIG>/${arg_NAME}")
    configure_file("${_template}" "${_base}/${arg_NAME}.in" @ONLY)
    file(GENERATE OUTPUT "${_generated}" INPUT "${_base}/${arg_NAME}.in")

    cm_internal_target_destination(_destination "${arg_TARGET}" "${arg_SUBDIR}")
    set(_copy_name "output_${arg_NAME}")
    if(arg_TARGET)
        set(_copy_name "${arg_TARGET}_${arg_NAME}")
    endif()
    cm_internal_copy_at_build(DATA "${_copy_name}" "${arg_TARGET}" "${_destination}" "Copying ${arg_NAME}" "${_generated}")

    if(arg_INSTALL)
        cm_internal_install_destination(_install_directory "${arg_DESTINATION}" BIN)
        cm_internal_install_options(_options DATA "${arg_COMPONENT}")
        install(FILES "${_generated}" DESTINATION "${_install_directory}" ${_options})
        cm_verbose("Install ${arg_NAME} to ${_install_directory}")
    endif()
    unset(_template)
    unset(_base)
    unset(_generated)
    unset(_copy_name)
    unset(_destination)
    unset(_install_directory)
    unset(_options)
    unset(arg_INSTALL)
    unset(arg_NAME)
    unset(arg_TARGET)
    unset(arg_SUBDIR)
    unset(arg_DESTINATION)
    unset(arg_COMPONENT)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Debugger Working Directory
# ************************************************************
# cm_set_debugger_working_directory(<target> [DIRECTORY <dir>])
#   Sets the IDE debugger working directory (Visual Studio, Xcode).
#   Default: the directory of the target file.
function(cm_set_debugger_working_directory in_target)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 1 arg "" "DIRECTORY" "")
    if(arg_DIRECTORY)
        set(_directory "${arg_DIRECTORY}")
    else()
        set(_directory "$<TARGET_FILE_DIR:${in_target}>")
    endif()
    set_target_properties(${in_target} PROPERTIES
        VS_DEBUGGER_WORKING_DIRECTORY "${_directory}"
        XCODE_SCHEME_WORKING_DIRECTORY "${_directory}"
    )
    cm_verbose("Debugger working directory of ${in_target}: ${_directory}")
    unset(_directory)
    unset(arg_DIRECTORY)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()
