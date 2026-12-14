# ************************************************************
# CMake-Feature: Conventions Check
# ************************************************************
#
#   cmake -P Tests/cmCheckConventions.cmake
#
# Checks every .cmake / CMakeLists.txt file of CMake-Feature for the rules in
# .agents/skills/cmake-feature/SKILL.md:
#   - .cmake file names start with "cm" (cmCompiler.cmake).
#   - Commands are defined and called in snake_case: cm_<name> (internal:
#     cm_internal_<name>); no upper-case definitions, no leading "_". Upper-case
#     calls are rejected too.
#   - Parameters are in_snake_case (input) or out_snake_case (name of a
#     variable the command sets for the caller); an out_ parameter is set
#     with PARENT_SCOPE (in a macro: set()), an in_ parameter never is.
#     cmake_parse_arguments() uses the prefix "arg" (arg_<KEYWORD>).
#   - Variables visible outside (PARENT_SCOPE with a literal name, CACHE,
#     option(), global properties) start with CM_ (or CMAKE_ for CMake's own).
#   - Locals assigned with set() or foreach() are _snake_case (or arg_<KEYWORD>)
#     and are cleared with the built-in unset(<name>) before the command ends.
#   - No custom unset wrappers (except cm_unset_cache* for cache entries).
#   - Macros never call return().
#   - Every public command (not cm_internal_*) is documented in README.md.
# Exits with an error when a rule is broken.
# ************************************************************
cmake_minimum_required(VERSION 3.19)

get_filename_component(_root "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
set(CM_CHECK_ERRORS 0)
set(_public_commands "")


# cm_check_error(<file> <line> <text>)
macro(cm_check_error in_file in_line in_text)
    message(SEND_ERROR "${in_file}:${in_line}: ${in_text}")
    math(EXPR CM_CHECK_ERRORS "${CM_CHECK_ERRORS} + 1")
endmacro()


# cm_check_body(<file> <line> <kind> <name> <body> <locals> <parameters>)
#   Verifies that each local is unset and each out_ parameter is set in the
#   body of the command.
function(cm_check_body in_file in_line in_kind in_name in_body in_locals in_parameters)
    string(REGEX MATCHALL "unset\\([A-Za-z0-9_]+\\)" _unsets "${in_body}")
    string(REPLACE ";" " " _unsets " ${_unsets} ")
    list(REMOVE_DUPLICATES in_locals)
    foreach(_local IN LISTS in_locals)
        if(NOT _unsets MATCHES "[(]${_local}[)]")
            cm_check_error("${in_file}" ${in_line} "${in_kind} ${in_name}: local '${_local}' is not unset with unset(${_local}).")
        endif()
    endforeach()
    foreach(_parameter IN LISTS in_parameters)
        if(NOT _parameter MATCHES "^out_")
            continue()
        endif()
        if(in_kind STREQUAL "function")
            set(_pattern "set\\(\\$\\{${_parameter}\\}[^)]*PARENT_SCOPE")
        else()
            set(_pattern "set\\(\\$\\{${_parameter}\\}")
        endif()
        if(NOT in_body MATCHES "${_pattern}")
            cm_check_error("${in_file}" ${in_line} "${in_kind} ${in_name}: out parameter '${_parameter}' is never set for the caller.")
        endif()
    endforeach()
    set(CM_CHECK_ERRORS ${CM_CHECK_ERRORS} PARENT_SCOPE)
    unset(_unsets)
    unset(_local)
    unset(_parameter)
    unset(_pattern)
endfunction()


file(GLOB_RECURSE _files "${_root}/*.cmake" "${_root}/CMakeLists.txt")
list(FILTER _files EXCLUDE REGEX "/build[^/]*/")
foreach(_file IN LISTS _files)
    file(RELATIVE_PATH _relative "${_root}" "${_file}")
    get_filename_component(_base_name "${_file}" NAME)
    if(_base_name MATCHES "\\.cmake$" AND NOT _base_name MATCHES "^cm[A-Z][A-Za-z0-9]*\\.cmake$")
        cm_check_error("${_relative}" 1 "file name must start with 'cm' (cm<Name>.cmake).")
    endif()

    # One list item per line; ';', '[' and ']' would break CMake lists.
    file(READ "${_file}" _content)
    string(REPLACE ";" "<cmSemicolon>" _content "${_content}")
    string(REPLACE "[" "<cmOpen>" _content "${_content}")
    string(REPLACE "]" "<cmClose>" _content "${_content}")
    string(REPLACE "\n" ";" _lines "${_content}")

    set(_line_number 0)
    set(_kind "")
    foreach(_line IN LISTS _lines)
        math(EXPR _line_number "${_line_number} + 1")
        if(_line MATCHES "^[ ]*#")
            continue()
        endif()

        # Definition.
        if(_line MATCHES "^[ ]*(function|macro)\\(([A-Za-z0-9_]+)([^)]*)\\)")
            set(_kind "${CMAKE_MATCH_1}")
            set(_name "${CMAKE_MATCH_2}")
            set(_parameters "${CMAKE_MATCH_3}")
            set(_start ${_line_number})
            set(_body "")
            set(_locals "")
            if(NOT _name MATCHES "^cm_[a-z0-9_]+$")
                cm_check_error("${_relative}" ${_line_number} "${_kind} '${_name}' must be defined as cm_<name> or cm_internal_<name> (snake_case).")
            endif()
            if(NOT _name MATCHES "^cm_internal_")
                list(APPEND _public_commands "${_name}")
            endif()
            if(_name MATCHES "unset" AND NOT _name MATCHES "^cm_unset_cache")
                cm_check_error("${_relative}" ${_line_number} "'${_name}': no unset wrappers, use unset() (only cm_unset_cache* for cache entries).")
            endif()
            string(REGEX MATCHALL "[^ \t]+" _parameters "${_parameters}")
            foreach(_parameter IN LISTS _parameters)
                if(NOT _parameter MATCHES "^(in|out)_[a-z][a-z0-9_]*$")
                    cm_check_error("${_relative}" ${_line_number} "${_name}: parameter '${_parameter}' must be in_snake_case or out_snake_case.")
                endif()
            endforeach()
            continue()
        endif()

        # End of definition.
        if(_line MATCHES "^[ ]*end(function|macro)\\(")
            if(_kind)
                cm_check_body("${_relative}" ${_start} ${_kind} ${_name} "${_body}" "${_locals}" "${_parameters}")
            endif()
            set(_kind "")
            continue()
        endif()

        # Calls in lower case.
        if(_line MATCHES "(^|[^A-Za-z0-9_{])(_?(CM|Cm)_[A-Za-z0-9_]+)\\(")
            cm_check_error("${_relative}" ${_line_number} "call '${CMAKE_MATCH_2}' in lower case.")
        endif()

        # cmake_parse_arguments() prefix.
        if(_line MATCHES "cmake_parse_arguments\\((PARSE_ARGV [0-9]+ )?([A-Za-z0-9_]+)"
                AND NOT CMAKE_MATCH_2 STREQUAL "arg" AND _kind)
            cm_check_error("${_relative}" ${_line_number} "cmake_parse_arguments() prefix must be 'arg', not '${CMAKE_MATCH_2}'.")
        endif()

        # An input parameter is never written for the caller.
        if(_kind AND _line MATCHES "set\\(\\$\\{(in_[a-z][a-z0-9_]*)\\}[ ].*PARENT_SCOPE")
            cm_check_error("${_relative}" ${_line_number} "${_name}: '${CMAKE_MATCH_1}' is set for the caller and must be an out_ parameter.")
        endif()

        # Variables visible outside.
        set(_outside "")
        if(_line MATCHES "^[ ]*set\\(([A-Za-z_][A-Za-z0-9_]*)[ ].*[ ](PARENT_SCOPE\\)|CACHE[ ])")
            set(_outside "${CMAKE_MATCH_1}")
        elseif(_line MATCHES "^[ ]*option\\(([A-Za-z_][A-Za-z0-9_]*)")
            set(_outside "${CMAKE_MATCH_1}")
        elseif(_line MATCHES "set_property\\(GLOBAL PROPERTY ([A-Za-z_][A-Za-z0-9_]*)")
            set(_outside "${CMAKE_MATCH_1}")
        endif()
        # Test code outside commands is user code (e.g. FAKE_HOME of a package).
        if(_outside AND NOT _outside MATCHES "^(CM_|CMAKE_)" AND (_kind OR NOT _relative MATCHES "^Tests/"))
            cm_check_error("${_relative}" ${_line_number} "'${_outside}' is visible outside and must start with CM_.")
        endif()

        if(NOT _kind)
            continue()
        endif()
        string(APPEND _body " ${_line}")

        if(_kind STREQUAL "macro" AND _line MATCHES "(^|[^a-z_])return\\(")
            cm_check_error("${_relative}" ${_line_number} "macro ${_name}: return() would leave the caller.")
        endif()

        # Locals.
        set(_local "")
        if(_line MATCHES "^[ ]*set\\(([A-Za-z_][A-Za-z0-9_]*)" AND NOT _outside)
            set(_local "${CMAKE_MATCH_1}")
        elseif(_line MATCHES "^[ ]*foreach\\(([A-Za-z_][A-Za-z0-9_]*)")
            set(_local "${CMAKE_MATCH_1}")
        endif()
        if(_local AND NOT _local MATCHES "^(CM_|CMAKE_)")
            if(NOT _local MATCHES "^(_[a-z][a-z0-9_]*|arg_[A-Z0-9_]+)$")
                cm_check_error("${_relative}" ${_line_number} "${_name}: local '${_local}' must be _snake_case.")
            endif()
            list(APPEND _locals "${_local}")
        endif()
    endforeach()
endforeach()

# Documentation.
file(READ "${_root}/README.md" _readme)
list(REMOVE_DUPLICATES _public_commands)
foreach(_command IN LISTS _public_commands)
    string(TOLOWER "${_command}" _command)
    if(_command MATCHES "^cm_(assert|check)" )
        continue()
    endif()
    string(FIND "${_readme}" "${_command}(" _position)
    if(_position EQUAL -1)
        cm_check_error("README.md" 1 "public command ${_command}() is not documented.")
    endif()
endforeach()

list(LENGTH _files _file_count)
if(CM_CHECK_ERRORS GREATER 0)
    message(FATAL_ERROR "${CM_CHECK_ERRORS} convention error(s) in ${_file_count} file(s).")
endif()
message(STATUS "Conventions OK: ${_file_count} file(s).")
