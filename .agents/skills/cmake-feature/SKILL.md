---
name: cmake-feature
description: Conventions and workflow for writing or changing CMake-Feature (the cm_* CMake commands in Sub-Repos/CMake-Feature) and for using its commands in a project. Use when adding, editing, reviewing or calling a cm_* function or macro, touching any cm*.cmake file, or deciding whether a helper belongs in CMake-Feature at all.
---

# CMake-Feature

A small library of generic CMake commands (`cm_*`). Entry file `cmFeature.cmake`,
one module per topic in `Modules/cm<Topic>.cmake`, self test in `Tests/`, command
reference in `README.md`.

## What belongs here

Add a command only when it is **generic** (useful to any project, no
project or library specific names) **and** encapsulates real logic: several
CMake calls, platform or multi-config knowledge, or a default that saves
thought. A one to one wrapper of a built-in command (`configure_file`,
`source_group`, `add_compile_definitions`, `install(FILES)`, `string(UUID)`,
setting `CMAKE_AUTOMOC_EXECUTABLE`, ...) does **not** belong here; use the
built-in directly. Package lookup does not belong here either: use
`find_package(<Name> CONFIG)` or a `Find<Name>.cmake` module. When removing a command, add a row to the migration table
in `README.md` saying what to use instead.

## Naming

snake_case everywhere (as in Rust and in CMake's own commands): words are
separated by `_`, so names stay readable next to upper-case keywords and
acronyms (`_qt_conf`, `in_file_to_copy`). Only values visible outside are
UPPER_SNAKE_CASE.

| What | Rule | Example |
|---|---|---|
| File | lower case `cm` prefix, then PascalCase | `cmCompiler.cmake`, `cmFeature.cmake` |
| Public command (definition and call) | `cm_` + snake_case | `function(cm_glob out_files)`, `cm_glob(...)` |
| Internal command (only used inside CMake-Feature) | `cm_internal_` + snake_case; never a leading `_` | `cm_internal_copy_at_build(...)` |
| Input parameter | `in_` + snake_case | `in_target`, `in_file_to_copy` |
| Output parameter (name of a variable the command sets for the caller) | `out_` + snake_case | `out_files`, `out_install_dir` |
| Keyword arguments | `cmake_parse_arguments` prefix `arg`, keyword as written | `arg_TARGET`, `arg_UNPARSED_ARGUMENTS` |
| Local variable (function or macro, incl. `foreach` loop variables) | `_` + snake_case | `_destination`, `_qm_files` |
| Variable visible outside (PARENT_SCOPE, CACHE, option, global property) | `CM_` + UPPER_SNAKE_CASE | `CM_VERBOSE`, `CM_PROJECT_PATH_OUTPUT` |
| Build target | `cm_` + snake_case | `cm_copy_data`, `cm_copy_dependencies_qt_plugins` |

Exceptions to the `CM_` rule, both deliberate:
- `CMAKE_*` variables that a command sets on purpose (`CMAKE_DEBUG_POSTFIX`,
  `CMAKE_RUNTIME_OUTPUT_DIRECTORY`, `CMAKE_INSTALL_PREFIX`, `CMAKE_CXX_STANDARD`, ...).
- Result variables named by the caller: an `out_` parameter.

## Scope and cleanup

- Prefer `function()`; it has its own scope. Return values with
  `set(${out_x} ... PARENT_SCOPE)`. Every `out_` parameter must be set
  (or unset) for the caller on each path that succeeds; an `in_` parameter is
  only read, never written with `PARENT_SCOPE`. Put output parameters first:
  `cm_glob(<out_files> ...)`.
- Use `macro()` only when the command must act in the caller's scope:
  `project()` (`cm_initialise_local_project`), or chaining functions whose
  `PARENT_SCOPE` must reach the caller (`cm_initialise_cmake_system`).
  An internal helper shared by public functions is a `function()` returning
  its results through `out_` parameters; the public function sets them for
  its caller with `PARENT_SCOPE` (`cm_internal_compiler_standard`).
- **Unset every local before the command ends** with the built-in
  `unset(<name>)`, one call per variable, so nothing stays accessible to
  other code. This includes `foreach` loop variables and the `arg_*` variables
  from `cmake_parse_arguments` (`arg_UNPARSED_ARGUMENTS` and
  `arg_KEYWORDS_MISSING_VALUES` too). In a function an early `return()` may
  skip them (the scope ends anyway); a macro must reach its `unset()` calls.
- **No custom unset wrapper.** The only allowed exception is a generic
  helper that clears *cache* entries; it must be public and named
  `cm_unset_cache...`.
- Never call `return()` in a macro: it returns from the caller.
- Inside a function, use `cmake_parse_arguments(PARSE_ARGV <n> arg ...)`; inside a
  macro, `cmake_parse_arguments(arg ... ${ARGN})`.
- A function parameter is a variable (`${in_target}`); a macro parameter is text
  substitution (also `${in_target}`, but `if(in_target)` does not work in a
  macro; write `if("${in_target}")`).

## Messages: two levels, one flag

`CM_VERBOSE` (option, default `OFF`) is the only switch.

- **Default (`STATUS`)**: what a person wants to read on every configure. The
  project summary (project, version, platform, compiler with language standard,
  warning preset, build type, install directory), one line per sub project,
  packages found, the Qt runtime source, warnings and errors. Keep it short.
- **Verbose (`cm_verbose`, `cm_message_list(VERBOSE ...)`)**: everything else,
  e.g. files globbed, copied or installed, directories, flags, tool paths, and
  the call trace. Shown with `-DCM_VERBOSE=ON`, `--log-level=VERBOSE` or
  `CMAKE_MESSAGE_LOG_LEVEL=VERBOSE`.

Every public command that does something starts with
`cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})` (in a macro:
`cm_internal_trace(cm_<name> ${ARGV})`) and reports its result with `cm_verbose`.
Lists of files go through `cm_message_list(VERBOSE "<title>:" ${files})`, one
item per line. Do not use `message()` directly except for the fixed blocks of
the project summary and sub project header.

## Layout of a command

```cmake
# ************************************************************
# Title
# ************************************************************
# cm_name(<out-var> <required> [OPTION] [KEYWORD <value>] [LIST <value>...])
#   What it does, defaults, and anything surprising.
function(cm_name out_result in_required)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 2 arg "OPTION" "KEYWORD" "LIST")
    ...
    set(_result "...")
    cm_verbose("Did X with ${in_required}: ${_result}")
    set(${out_result} "${_result}" PARENT_SCOPE)
    unset(_result)
    unset(arg_OPTION)
    unset(arg_KEYWORD)
    unset(arg_LIST)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()
```

Four blank lines between sections, two between commands in one section, four
space indentation, the usage line in the comment written in lower case.

## Workflow for any change

1. Edit the module; document the command in its comment block and in the
   command reference of `README.md` (the check fails for an undocumented
   public command).
2. Cover it in `Tests/CMakeLists.txt` or `Tests/App/CMakeLists.txt` with
   `cm_assert(...)`; use `cm_assert_clean(...)` after a macro to prove nothing
   leaked.
3. Run, from the CMake-Feature directory:

   ```bash
   cmake -P Tests/cmCheckConventions.cmake
   cmake -S Tests -B <scratch>/default && cmake --build <scratch>/default
   cmake -S Tests -B <scratch>/verbose -DCM_VERBOSE=ON
   cmake --install <scratch>/default
   ```

   Read the default output: it must stay a short summary. Read the verbose
   output: the new command must show its call and its details.
4. If a project uses CMake-Feature, configure and build it as well.

`cmCheckConventions.cmake` checks file names, snake_case command
definitions and calls (no upper case, no leading `_`), parameter names
(`in_`/`out_` snake_case, out_ set with `PARENT_SCOPE`, in_ never), the
`arg` parse prefix, `CM_` names of outside variables, `return()`
in macros, unset wrappers, README coverage, and that locals created by `set()`
or `foreach()` are `_snake_case` and cleared with `unset()`. Locals created by other commands (`list()`, `string()`,
`file()`, `get_*()`) are not tracked; unset those by hand.
