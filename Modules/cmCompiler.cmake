# ************************************************************
# CMake-Feature: Compiler
# ************************************************************
#
# Cache options (created by cm_compiler_apply_options()):
#   CM_COMPILER_WARNINGS            None | Default | All | Strict  (default: Default)
#   CM_COMPILER_WARNINGS_AS_ERRORS  Treat warnings as errors.       (default: OFF)
#   CM_COMPILER_FLAGS               Extra flags for all languages (;-separated).
#   CM_COMPILER_CHECK_FLAGS         Verify CM_COMPILER_FLAGS before use. (default: OFF)
#   CM_COMPILER_MSVC_MP             MSVC multi-processor compilation /MP. (default: ON)
# ************************************************************
include_guard(GLOBAL)

include(CheckCompilerFlag)




# ************************************************************
# Language Standard
# ************************************************************
# cm_compiler_cxx_standard(<standard> [EXTENSIONS] [OPTIONAL])
# cm_compiler_c_standard(<standard> [EXTENSIONS] [OPTIONAL])
#   Sets CMAKE_<LANG>_STANDARD for all targets created afterwards in this
#   directory and below. A -DCMAKE_<LANG>_STANDARD=<n> on the command line wins.
#   EXTENSIONS enables compiler extensions (gnu++17 instead of c++17).
#   OPTIONAL allows decaying to an older standard if unsupported.
#   Call it before cm_initialise_cmake_system() to have it in the summary.
function(cm_compiler_cxx_standard in_standard)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cm_internal_compiler_standard(_standard _required _extensions CXX ${in_standard} ${ARGN})
    set(CMAKE_CXX_STANDARD ${_standard} PARENT_SCOPE)
    set(CMAKE_CXX_STANDARD_REQUIRED ${_required} PARENT_SCOPE)
    set(CMAKE_CXX_EXTENSIONS ${_extensions} PARENT_SCOPE)
    unset(_standard)
    unset(_required)
    unset(_extensions)
endfunction()


function(cm_compiler_c_standard in_standard)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cm_internal_compiler_standard(_standard _required _extensions C ${in_standard} ${ARGN})
    set(CMAKE_C_STANDARD ${_standard} PARENT_SCOPE)
    set(CMAKE_C_STANDARD_REQUIRED ${_required} PARENT_SCOPE)
    set(CMAKE_C_EXTENSIONS ${_extensions} PARENT_SCOPE)
    unset(_standard)
    unset(_required)
    unset(_extensions)
endfunction()


# (Internal) cm_internal_compiler_standard(<out-standard> <out-required> <out-extensions>
#                                          <language> <standard> [EXTENSIONS] [OPTIONAL])
#   The values for CMAKE_<LANG>_STANDARD, _STANDARD_REQUIRED and _EXTENSIONS.
function(cm_internal_compiler_standard out_standard out_required out_extensions in_language in_standard)
    cmake_parse_arguments(PARSE_ARGV 5 arg "EXTENSIONS;OPTIONAL" "" "")
    if(DEFINED CACHE{CMAKE_${in_language}_STANDARD})
        set(_standard "$CACHE{CMAKE_${in_language}_STANDARD}")
    else()
        set(_standard ${in_standard})
    endif()
    if(arg_OPTIONAL)
        set(_required OFF)
    else()
        set(_required ON)
    endif()
    if(arg_EXTENSIONS)
        set(_extensions ON)
    else()
        set(_extensions OFF)
    endif()

    cm_verbose("${in_language} standard: ${_standard} (required: ${_required}, extensions: ${_extensions})")
    set(${out_standard} ${_standard} PARENT_SCOPE)
    set(${out_required} ${_required} PARENT_SCOPE)
    set(${out_extensions} ${_extensions} PARENT_SCOPE)
    unset(_standard)
    unset(_required)
    unset(_extensions)
    unset(arg_EXTENSIONS)
    unset(arg_OPTIONAL)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Warning Flags
# ************************************************************
# cm_compiler_warning_flags(<out-var> <None|Default|All|Strict> [AS_ERRORS])
#   Returns the warning flags of the active compiler (MSVC style for MSVC and
#   clang-cl, GCC style for GNU/Clang). Language specific flags are wrapped in
#   $<COMPILE_LANGUAGE:CXX>.
function(cm_compiler_warning_flags out_flags in_level)
    cmake_parse_arguments(PARSE_ARGV 2 arg "AS_ERRORS" "" "")

    if(CMAKE_CXX_COMPILER_ID)
        set(_compiler_id "${CMAKE_CXX_COMPILER_ID}")
    else()
        set(_compiler_id "${CMAKE_C_COMPILER_ID}")
    endif()

    set(_flags "")
    if(MSVC)
        if(in_level STREQUAL "Default")
            set(_flags /W3)
        elseif(in_level STREQUAL "All")
            set(_flags /W4)
        elseif(in_level STREQUAL "Strict")
            set(_flags /W4 /permissive-)
        endif()
        if(arg_AS_ERRORS)
            list(APPEND _flags /WX)
        endif()
    elseif(_compiler_id MATCHES "GNU|Clang")
        if(in_level STREQUAL "Default")
            set(_flags -Wall)
        elseif(in_level STREQUAL "All")
            set(_flags -Wall -Wextra -Wpedantic)
        elseif(in_level STREQUAL "Strict")
            set(_flags
                -Wall -Wextra -Wpedantic
                -Wshadow -Wcast-qual -Winit-self -Wmissing-field-initializers -Wunused-parameter
                $<$<COMPILE_LANGUAGE:CXX>:-Wnon-virtual-dtor>
                $<$<COMPILE_LANGUAGE:CXX>:-Woverloaded-virtual>
            )
        endif()
        if(arg_AS_ERRORS)
            list(APPEND _flags -Werror)
        endif()
    elseif(NOT in_level STREQUAL "None")
        cm_verbose("No warning preset for compiler '${_compiler_id}'.")
    endif()

    set(${out_flags} "${_flags}" PARENT_SCOPE)
    unset(_compiler_id)
    unset(_flags)
    unset(arg_AS_ERRORS)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()


# cm_target_warnings(<target> [LEVEL <None|Default|All|Strict>] [AS_ERRORS])
#   Applies warning flags to a single target (PRIVATE). Defaults to the
#   CM_COMPILER_WARNINGS / CM_COMPILER_WARNINGS_AS_ERRORS cache options.
function(cm_target_warnings in_target)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 1 arg "AS_ERRORS" "LEVEL" "")
    if(NOT arg_LEVEL)
        set(arg_LEVEL "${CM_COMPILER_WARNINGS}")
    endif()
    set(_as_errors "")
    if(arg_AS_ERRORS OR CM_COMPILER_WARNINGS_AS_ERRORS)
        set(_as_errors AS_ERRORS)
    endif()

    cm_compiler_warning_flags(_flags "${arg_LEVEL}" ${_as_errors})
    if(_flags)
        target_compile_options(${in_target} PRIVATE ${_flags})
        cm_verbose("Warnings for ${in_target} (${arg_LEVEL}): ${_flags}")
    endif()
    unset(_as_errors)
    unset(_flags)
    unset(arg_LEVEL)
    unset(arg_AS_ERRORS)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Add Compiler Flags
# ************************************************************
# cm_compiler_add_flags(<flag>... [TARGET <target>] [LANGUAGES <lang>...] [CHECK])
#   Adds compile flags to a target (PRIVATE) or to the current directory.
#   LANGUAGES restricts the flags to the given languages (default: all).
#   CHECK verifies each flag with check_compiler_flag() and skips unsupported.
function(cm_compiler_add_flags)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 0 arg "CHECK" "TARGET" "LANGUAGES")
    set(_languages ${arg_LANGUAGES})
    if(NOT _languages AND arg_CHECK)
        get_property(_languages GLOBAL PROPERTY ENABLED_LANGUAGES)
        list(FILTER _languages INCLUDE REGEX "^(C|CXX|OBJC|OBJCXX|CUDA|HIP|Fortran)$")
    endif()

    set(_flags "")
    foreach(_flag IN LISTS arg_UNPARSED_ARGUMENTS)
        if(NOT _languages)
            list(APPEND _flags "${_flag}")
            continue()
        endif()

        foreach(_language IN LISTS _languages)
            if(arg_CHECK)
                string(MAKE_C_IDENTIFIER "CM_HAS_${_language}_FLAG_${_flag}" _result)
                string(TOUPPER "${_result}" _result)
                check_compiler_flag(${_language} "${_flag}" ${_result})
                if(NOT ${_result})
                    cm_message(STATUS "${_language} flag '${_flag}' is not supported, skipped.")
                    continue()
                endif()
            endif()
            list(APPEND _flags "$<$<COMPILE_LANGUAGE:${_language}>:${_flag}>")
        endforeach()
    endforeach()

    if(_flags)
        if(arg_TARGET)
            target_compile_options(${arg_TARGET} PRIVATE ${_flags})
        else()
            add_compile_options(${_flags})
        endif()
        cm_verbose("Add compiler flags: ${_flags}")
    endif()
    unset(_languages)
    unset(_flags)
    unset(_flag)
    unset(_language)
    unset(_result)
    unset(arg_CHECK)
    unset(arg_TARGET)
    unset(arg_LANGUAGES)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Apply Compiler Options
# ************************************************************
# cm_compiler_apply_options()
#   Creates the CM_COMPILER_* cache options and applies them to the current
#   directory and below. Called by cm_initialise_cmake_system(); the warning
#   preset is shown in the project summary.
function(cm_compiler_apply_options)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION})

    set(CM_COMPILER_WARNINGS "Default" CACHE STRING "Compiler warning preset: None, Default, All or Strict.")
    set_property(CACHE CM_COMPILER_WARNINGS PROPERTY STRINGS None Default All Strict)
    option(CM_COMPILER_WARNINGS_AS_ERRORS "Treat compiler warnings as errors." OFF)
    set(CM_COMPILER_FLAGS "" CACHE STRING "Additional compiler flags for all languages (semicolon separated).")
    option(CM_COMPILER_CHECK_FLAGS "Verify that each flag in CM_COMPILER_FLAGS is supported." OFF)

    # Warnings.
    set(_as_errors "")
    if(CM_COMPILER_WARNINGS_AS_ERRORS)
        set(_as_errors AS_ERRORS)
    endif()
    cm_compiler_warning_flags(_flags "${CM_COMPILER_WARNINGS}" ${_as_errors})
    if(_flags)
        add_compile_options(${_flags})
    endif()
    cm_verbose("Warning flags: ${_flags}")

    # MSVC parallel compilation.
    if(MSVC)
        option(CM_COMPILER_MSVC_MP "Enable MSVC multi-processor compilation (/MP)." ON)
        if(CM_COMPILER_MSVC_MP)
            add_compile_options($<$<OR:$<COMPILE_LANGUAGE:C>,$<COMPILE_LANGUAGE:CXX>>:/MP>)
            cm_verbose("Enable multi-processor compilation (/MP).")
        endif()
    endif()

    # User flags.
    if(CM_COMPILER_FLAGS)
        if(CM_COMPILER_CHECK_FLAGS)
            cm_compiler_add_flags(${CM_COMPILER_FLAGS} CHECK)
        else()
            cm_compiler_add_flags(${CM_COMPILER_FLAGS})
        endif()
    endif()
    unset(_as_errors)
    unset(_flags)
endfunction()
