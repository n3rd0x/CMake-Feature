# ************************************************************
# CMake-Feature: Messages
# ************************************************************
#
# Two levels of output for all cm_* commands:
#
#   STATUS  -> always shown: project summary, sub projects, packages found.
#   VERBOSE -> details (files copied, paths, flags, every cm_* call with its
#              arguments). Shown with -DCM_VERBOSE=ON, --log-level=VERBOSE or
#              CMAKE_MESSAGE_LOG_LEVEL=VERBOSE.
# ************************************************************
include_guard(GLOBAL)

option(CM_VERBOSE "Print detailed messages of the cm_* commands." OFF)




# ************************************************************
# (Internal) Emit a Message
# ************************************************************
# cm_internal_message_emit(<level> <text>)
function(cm_internal_message_emit in_level in_text)
    if(in_level STREQUAL "VERBOSE")
        if(CM_VERBOSE)
            message(STATUS "[Verbose] ${in_text}")
        else()
            message(VERBOSE "[Verbose] ${in_text}")
        endif()
    elseif(in_level MATCHES "^(STATUS|NOTICE|WARNING|AUTHOR_WARNING|DEPRECATION|SEND_ERROR|FATAL_ERROR)$")
        message(${in_level} "${in_text}")
    else()
        message(FATAL_ERROR "cm_message: unknown level '${in_level}'.")
    endif()
endfunction()




# ************************************************************
# Message
# ************************************************************
# cm_message(<level> <text>...)
#   <level>: STATUS, VERBOSE, NOTICE, WARNING, AUTHOR_WARNING, DEPRECATION,
#            SEND_ERROR or FATAL_ERROR.
#   The text arguments are concatenated like message() does, keeping
#   embedded semicolons.
function(cm_message in_level)
    string(TOUPPER "${in_level}" _level)
    set(_text "")
    set(_index 1)
    while(_index LESS ARGC)
        string(APPEND _text "${ARGV${_index}}")
        math(EXPR _index "${_index} + 1")
    endwhile()
    cm_internal_message_emit(${_level} "${_text}")
    unset(_level)
    unset(_text)
    unset(_index)
endfunction()


# cm_verbose(<text>...)
#   Shorthand for cm_message(VERBOSE <text>...).
function(cm_verbose)
    set(_text "")
    set(_index 0)
    while(_index LESS ARGC)
        string(APPEND _text "${ARGV${_index}}")
        math(EXPR _index "${_index} + 1")
    endwhile()
    cm_internal_message_emit(VERBOSE "${_text}")
    unset(_text)
    unset(_index)
endfunction()




# ************************************************************
# Message a List
# ************************************************************
# cm_message_list(<level> <title> [<item>...])
#   Title followed by one "  [*] <item>" line per item.
function(cm_message_list in_level in_title)
    cm_message(${in_level} "${in_title}")
    foreach(_item IN LISTS ARGN)
        cm_message(${in_level} "  [*] ${_item}")
    endforeach()
    unset(_item)
endfunction()




# ************************************************************
# Message Variables
# ************************************************************
# cm_message_variables(<level> <variable>...)
#   Prints "<name> = <value>" for each variable, or "<name> (undefined)".
function(cm_message_variables in_level)
    foreach(_variable IN LISTS ARGN)
        if(DEFINED ${_variable})
            cm_message(${in_level} "${_variable} = ${${_variable}}")
        else()
            cm_message(${in_level} "${_variable} (undefined)")
        endif()
    endforeach()
    unset(_variable)
endfunction()




# ************************************************************
# (Internal) Trace a Command Call
# ************************************************************
# cm_internal_trace(<command> <argument>...)
#   Verbose "Call <command>(<arguments>)" line, the command in lower case.
#   Inside a function: cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
#   Inside a macro:    cm_internal_trace(cm_<name> ${ARGV})
function(cm_internal_trace in_command)
    string(TOLOWER "${in_command}" _command)
    list(JOIN ARGN " " _arguments)
    cm_internal_message_emit(VERBOSE "Call ${_command}(${_arguments})")
    unset(_command)
    unset(_arguments)
endfunction()
