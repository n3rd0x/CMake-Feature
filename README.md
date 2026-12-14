# CMake-Feature

A small, generic set of CMake helpers, reworked from
[CMake-Public](https://github.com/n3rd0x/CMake-Public).

- One entry file: `include(cmFeature.cmake)`.
- Every public command has the `cm_` prefix and prints a short summary by
  default; `-DCM_VERBOSE=ON` adds the details.
- Uses `function()` wherever possible and cleans up after itself, so helper
  variables never leak into your scope.
- Uses targets and generator expressions instead of global copy targets, so
  multi-config generators (Visual Studio, Xcode, Ninja Multi-Config) work.
- Only generic helpers. A command that would just wrap one built-in command is
  left out; use the built-in (see [Migrating from CMake-Public](#migrating-from-cmake-public)).

Requires CMake 3.19 or newer (tested with 4.2).

## Quick start

```cmake
cmake_minimum_required(VERSION 3.19)
project(MyApp VERSION 1.0.0 DESCRIPTION "My application." LANGUAGES CXX)

include("${CMAKE_CURRENT_SOURCE_DIR}/Sub-Repos/CMake-Feature/cmFeature.cmake")

cm_compiler_cxx_standard(17)          # before cm_initialise_cmake_system(), so it shows in the summary
cm_initialise_cmake_system()
add_compile_definitions(VERSION="${PROJECT_VERSION}" RELEASE="${CM_PROJECT_BUILD_TIME}")

add_subdirectory(Sources)
```

```cmake
# Sources/App/CMakeLists.txt
cm_initialise_local_project(App "The application." LANGUAGES CXX)

cm_glob(sources DIRECTORIES src PATTERNS *.cpp *.h)
add_executable(App ${sources})
cm_target_warnings(App LEVEL All)
cm_set_debugger_working_directory(App)
cm_add_data_target(config/settings.ini TARGET App SUBDIR config)
cm_install_target(App)
```

Default output:

```
-- **********************************************************************
-- * Project:      MyApp
-- * Description:  My application.
-- * Version:      1.0.0
-- * Time:         05/11-2026
-- * Platform:     Linux (x86_64)
-- * C++ Compiler: GNU 13.4.0 (C++17)
-- * Warnings:     Default
-- * Build Type:   RelWithDebInfo
-- * Install:      /path/to/build/Install
-- **********************************************************************
-- ----------------------------------------------------------------------
-- - App: The application.
```

With `-DCM_VERBOSE=ON` every `cm_*` call is traced and its details follow:

```
-- [Verbose] Call cm_glob(sources DIRECTORIES src PATTERNS *.cpp *.h)
-- [Verbose] cm_glob(sources): 2 file(s)
-- [Verbose]   [*] src/App.h
-- [Verbose]   [*] src/Main.cpp
```

`Tests/` is a complete example and self test:

```bash
cmake -P Tests/cmCheckConventions.cmake
cmake -S Tests -B build-test -DCM_VERBOSE=ON
cmake --build build-test
cmake --install build-test
```

## Options

| Option | Default | Effect |
|---|---|---|
| `CM_VERBOSE` | `OFF` | Show the details of every `cm_*` command: call trace, files, paths, flags. Also shown with `--log-level=VERBOSE` or `CMAKE_MESSAGE_LOG_LEVEL=VERBOSE`. |
| `CM_COMPILER_WARNINGS` | `Default` | Warning preset for the whole project: `None`, `Default`, `All`, `Strict`. |
| `CM_COMPILER_WARNINGS_AS_ERRORS` | `OFF` | Add `-Werror` / `/WX`. |
| `CM_COMPILER_FLAGS` | empty | Extra compile flags for all languages (`;` separated). |
| `CM_COMPILER_CHECK_FLAGS` | `OFF` | Check each `CM_COMPILER_FLAGS` entry with `check_compiler_flag()` and skip unsupported ones. |
| `CM_COMPILER_MSVC_MP` | `ON` | MSVC parallel compilation (`/MP`). |
| `CM_DEFAULT_BUILD_TYPE` | `RelWithDebInfo` | Build type when none is given (single-config generators). |
| `CMAKE_INSTALL_PREFIX` | `<build>/Install` | Install prefix, unless given explicitly. |
| `CMAKE_INSTALL_BINDIR` / `LIBDIR` / `INCLUDEDIR` | `bin` / `lib` / `include` | Install sub directories. |
| `CMAKE_EXPORT_COMPILE_COMMANDS` | `ON` | Write `compile_commands.json` (clangd, IDEs). |
| `CM_COPY_DATA` | `OFF` | Copy and update data, resource and config files in `Output` on every build. |
| `CM_COPY_DEPENDENCIES` | `OFF` | Copy runtime dependencies (Qt, DLLs, compiler runtime) to `Output` on every build. |
| `CM_INSTALL_DATA` | `OFF` | `cmake --install` includes the data (component `Data`). |
| `CM_INSTALL_DEPENDENCIES` | `ON` | `cmake --install` includes the runtime dependencies (component `Dependencies`). |

Copying to the build tree and installing data are opt-in. A project turns
them on before including CMake-Feature, e.g. `set(CM_COPY_DATA ON)`; a `-D` on
the command line still wins.

## Deployment: data and dependencies

Two kinds of files are deployed next to the executables, each to `Output`
(build tree) and to `Install`:

| | Data | Dependencies |
|---|---|---|
| What | resources, config files, translations | Qt libraries and plugins, DLLs, compiler runtime, shared libraries |
| Commands | `cm_add_data_target`, `cm_configure_runtime_file`, `cm_qt_add_translation`, `cm_qt_write_conf` | `cm_qt_install_runtime`, `cm_install_runtime_dlls`, `cm_install_compiler_runtime`, `cm_install_runtime_dependencies` |
| Copy on every build | `CM_COPY_DATA` (OFF) | `CM_COPY_DEPENDENCIES` (OFF) |
| Copy on demand | `cmake --build <b> --target cm_copy_data` | `cmake --build <b> --target cm_copy_dependencies` |
| Part of `cmake --install` | `CM_INSTALL_DATA` (OFF) | `CM_INSTALL_DEPENDENCIES` (ON) |
| Install on demand | `cmake --build <b> --target cm_install_data` | `cmake --build <b> --target cm_install_dependencies` |
| Install component | `Data` | `Dependencies` |

Copies use `copy_if_different`, so running them again updates changed files.
An option set to `OFF` only takes the files out of the default build or
install; the targets and `cmake --install <b> --component <Data|Dependencies>`
still work. Dependencies are copied to `Output` only on Windows: on Linux and
macOS the build tree finds them through the RPATH.

## Directory layout

```
<build>/                       single-config (with Conan: build/Release, build/Debug)
├── Output/bin                 executables, DLLs, data copied next to them
├── Output/lib                 libraries
├── Output/pdb                 MSVC only
└── Install/                   cmake --install <build>
    ├── bin                    executables, DLLs, qt.conf, runtime files
    ├── lib                    libraries (and shared runtime dependencies on Linux)
    ├── include                public headers
    └── plugins                Qt plugins (cm_qt_install_runtime)

<build>/<Config>/Output/...    multi-config generators (Visual Studio, Xcode, Ninja Multi-Config)
```

Installed executables get the RPATH `$ORIGIN/../lib` (`@loader_path/../lib` on
macOS), so they find the libraries in `lib` without `LD_LIBRARY_PATH`.

## Command reference

### Messages (`cmMessage.cmake`)

| Command | Description |
|---|---|
| `cm_message(<level> <text>...)` | `STATUS`, `VERBOSE`, `NOTICE`, `WARNING`, `AUTHOR_WARNING`, `DEPRECATION`, `SEND_ERROR`, `FATAL_ERROR`. |
| `cm_verbose(<text>...)` | Shorthand for `cm_message(VERBOSE ...)`. |
| `cm_message_list(<level> <title> <item>...)` | Title followed by `[*] item` lines. |
| `cm_message_variables(<level> <var>...)` | Prints `NAME = value` or `NAME (undefined)`. |

### Project (`cmProject.cmake`)

| Command | Description |
|---|---|
| `cm_initialise_cmake_system([OUTPUT <dir>] [BINARY ...] [LIBRARY ...] [PDB ...])` | Top level setup: `CM_PROJECT_BUILD_TIME`, `CMAKE_DEBUG_POSTFIX` (`_d`), build type, paths, compiler options, then the project summary. |
| `cm_initialise_build_type([<default>])` | Default `CMAKE_BUILD_TYPE` for single-config generators. |
| `cm_initialise_project_paths(...)` | Sets `CM_PROJECT_PATH_OUTPUT[_EXECUTABLE/_LIBRARY/_PDB]`, the `CMAKE_*_OUTPUT_DIRECTORY` variables, the install prefix and sub directories, and the install RPATH (see [Directory layout](#directory-layout)). |
| `cm_print_project_summary()` | Project, version, platform, compilers and standards, warnings, build type, install directory. |
| `cm_initialise_local_project(<name> <description> [VERSION <v>] [LANGUAGES <lang>...])` | `project()` for a sub project, inheriting version and languages, with a one line header. |


### Compiler (`cmCompiler.cmake`)

| Command | Description |
|---|---|
| `cm_compiler_cxx_standard(<std> [EXTENSIONS] [OPTIONAL])` | Sets `CMAKE_CXX_STANDARD` (required, no extensions by default). `-DCMAKE_CXX_STANDARD=` on the command line wins. |
| `cm_compiler_c_standard(<std> [EXTENSIONS] [OPTIONAL])` | The same for C. |
| `cm_compiler_warning_flags(<out> <level> [AS_ERRORS])` | Warning flags for GCC/Clang or MSVC/clang-cl. |
| `cm_target_warnings(<target> [LEVEL <level>] [AS_ERRORS])` | Applies warning flags to one target. |
| `cm_compiler_add_flags(<flag>... [TARGET <t>] [LANGUAGES <lang>...] [CHECK])` | Adds flags to a target or the directory, optionally checked and restricted per language. |
| `cm_compiler_apply_options()` | Creates and applies the `CM_COMPILER_*` options (called by `cm_initialise_cmake_system`). |

### Files (`cmFiles.cmake`)

| Command | Description |
|---|---|
| `cm_glob(<out> PATTERNS <glob>... [DIRECTORIES <dir>...] [RECURSE])` | Sorted glob with `CONFIGURE_DEPENDS`: adding or removing files triggers a re-configure. |
| `cm_add_data_target(<file>... [TARGET <t>] [SUBDIR <dir>] [NAME <name>] [GENERATE] [INSTALL [DESTINATION <d>] [COMPONENT <c>]])` | Copies and updates data next to the executables. `GENERATE` expands `@VAR@` first; `INSTALL` also installs it (`bin/<SUBDIR>`). |
| `cm_configure_runtime_file(<template> [NAME <n>] [TARGET <t>] [SUBDIR <d>] [INSTALL] [DESTINATION <d>] [COMPONENT <c>])` | Per-configuration config file: `@VAR@` and generator expressions such as `$<$<CONFIG:Debug>:_d>` are expanded, then the result is copied and optionally installed. |
| `cm_set_debugger_working_directory(<target> [DIRECTORY <dir>])` | Visual Studio / Xcode debugger working directory (default: the target's directory). |

Every copy gets its own build target named after what it copies, e.g.
`cm_copy_data_app_settings_ini`, grouped under `cm_copy_data` (see
[Deployment](#deployment-data-and-dependencies)).

### Install (`cmInstall.cmake`)

| Command | Description |
|---|---|
| `cm_install_target(<target>... [COMPONENT <c>])` | Executables and DLLs to `bin`, libraries to `lib`, `PUBLIC_HEADER` and public `FILE_SET`s to `include`. |
| `cm_install_tree(<file>... BASE <dir> [DESTINATION] [COMPONENT])` | Keeps the directory structure below `BASE` (default destination `include`). |
| `cm_install_debug_symbols(<target> [DESTINATION] [COMPONENT])` | Installs the PDB to `bin` (MSVC). |
| `cm_install_compiler_runtime([DESTINATION] [COMPONENT])` | MSVC redistributables, or the MinGW `libstdc++`, `libgcc_s` and `libwinpthread` DLLs, to `bin`; also copied to `Output/bin`. |
| `cm_install_runtime_dlls(<target> [DESTINATION] [COMPONENT])` | DLLs the target links to, to `bin` and next to the target (`$<TARGET_RUNTIME_DLLS>`, CMake 3.21+, Windows). |
| `cm_install_runtime_dependencies(<target>... [DESTINATION] [DIRECTORIES <dir>...] [COMPONENT])` | Resolves the shared libraries the targets need at install time and installs them (`lib`, `bin` on Windows), except system libraries. Skipped when cross compiling. |

`DESTINATION` arguments override the default sub directory; relative paths are
relative to the install prefix, so `cmake --install <build> --prefix <dir>` works.

### Packages

Use `find_package(<Name> CONFIG)`: Conan, vcpkg and most libraries ship a
CMake config. For a library without one, write a `Find<Name>.cmake` module.

### Qt (`cmQt.cmake`)

Works with Qt 5 and Qt 6, natively and when cross compiling. Host tools are
taken from `QT_HOST_<TOOL>_EXECUTABLE`, then the `Qt<N>::<tool>` target (not
when cross compiling), then `QT_HOST_PATH` and the Qt prefix. For AUTOMOC,
AUTORCC and AUTOUIC when cross compiling, set `CMAKE_AUTOMOC_EXECUTABLE`,
`CMAKE_AUTORCC_EXECUTABLE` and `CMAKE_AUTOUIC_EXECUTABLE` yourself
(CMake 3.27+).

| Command | Description |
|---|---|
| `cm_qt_major_version(<out>)` | `6`, `5` or empty. |
| `cm_qt_find_tool(<out> <tool>)` | Path of `moc`, `rcc`, `uic`, `lupdate`, `lrelease`, `windeployqt`, ... |
| `cm_qt_generate_translation(TS_FILES <ts>... SOURCES <file>... [OPTIONS ...])` | Runs `lupdate` at configure time. |
| `cm_qt_add_translation(<target> TS_FILES <ts>... [SUBDIR <d>] [INSTALL [DESTINATION <d>]])` | Compiles `.qm` files at build time and copies them next to the target. |
| `cm_qt_generate_resource(<qrc> [NAME <rcc>] [TARGET <t>] [SUBDIR <d>])` | External binary resource (`rcc -binary`). |
| `cm_qt_write_conf(<output> [PREFIX] [PLUGINS] [TRANSLATIONS] [LIBRARIES] [INSTALL [DESTINATION]])` | Writes a `qt.conf` (installed to `bin`). |
| `cm_qt_install_runtime([QT_DIR <prefix>] [NO_PLUGINS] [NO_CONF] [TRANSLATIONS] [COMPONENT <c>])` | Windows and Linux: installs every Qt library (`bin/*.dll` or `lib/*.so*`), the plugins to `plugins` and a `qt.conf` in `bin`; on Windows also copies them to `Output`. |

### Utilities (`cmUtils.cmake`)

| Command | Description |
|---|---|
| `cm_env_path(<out> <env-var>)` | Environment path with `/` separators and no quotes. |
| `cm_clear_if_changed(<var> <cache-var>...)` | Clears cache entries when `<var>` changed since the last configure. |
| `cm_print_target(<target> [LEVEL <level>])` | Dumps the main properties of a target. |

## Conventions

Everything is snake_case, like CMake's own commands (and Rust): commands
are `cm_<name>`, internal ones `cm_internal_<name>` (never a leading `_`),
defined and called the same way; input parameters are `in_snake_case`,
output parameters (the name of a variable the command sets for the caller)
are `out_snake_case`; parsed keywords are `arg_<KEYWORD>`; locals are
`_snake_case` and always cleared with the built-in `unset()`; everything
visible outside is `CM_UPPER_SNAKE_CASE`; files start with `cm`.

```cmake
function(cm_glob out_files)                              # definition = call: cm_<name>
    cmake_parse_arguments(PARSE_ARGV 1 arg "RECURSE" "" "DIRECTORIES;PATTERNS")  # arg_<KEYWORD>
    set(_files "")                                        # local: _snake_case
    ...
    set(${out_files} "${_files}" PARENT_SCOPE)            # out_ is set with PARENT_SCOPE
    unset(_files)                                         # built-in unset(), one per local
    unset(arg_RECURSE)
    unset(arg_DIRECTORIES)
    unset(arg_PATTERNS)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()

cm_glob(sources PATTERNS *.cpp)
```

The full rules and the workflow for changes are in
[`.agents/skills/cmake-feature/SKILL.md`](.agents/skills/cmake-feature/SKILL.md);
`cmake -P Tests/cmCheckConventions.cmake` enforces them.

## Migrating from CMake-Public

| CMake-Public | CMake-Feature |
|---|---|
| `include(BuildSystem.cmake)` with `CMAKE_MODULE_PATH` and 8 includes | `include(.../CMake-Feature/cmFeature.cmake)` (see `Templates/cmBuildSystem.cmake`) |
| `PROJECT_CMAKE_ENABLE_MESSAGE_VERBOSE` / `_DEBUG` | `CM_VERBOSE` |
| `cm_message_status(STATUS "x")`, `cm_message_verbose(STATUS "x")`, `cm_message_debug(STATUS "x")` | `cm_message(STATUS "x")`, `cm_verbose("x")` |
| `cm_message_*_output(STATUS "${list}")` | `cm_message_list(<level> <title> ${list})` |
| `cm_user_compiler_cxx_standard(17)` | `cm_compiler_cxx_standard(17)` |
| `cm_initialise_cmake_system()` | unchanged; it no longer adds `RELEASE=` itself |
| `PROJECT_BUILD_TIME`, `PROJECT_PATH_OUTPUT*` | `CM_PROJECT_BUILD_TIME`, `CM_PROJECT_PATH_OUTPUT*` |
| `PROJECT_PATH_INSTALL`, `CM_PROJECT_PATH_INSTALL`, `INSTALL_ROOT` environment | `CMAKE_INSTALL_PREFIX` (default `<build>/Install`; the `CMAKE_INSTALL_PREFIX` environment variable works with CMake 3.29+) |
| `PROJECT_PATH_ROOT` | `CMAKE_SOURCE_DIR` / `CMAKE_CURRENT_SOURCE_DIR` |
| `PROJECT_PATH_OUTPUT_INCLUDE`, `*_DEBUG` / `*_RELEASE` path variants | dropped; use `$<TARGET_FILE_DIR:...>` / `$<CONFIG>` |
| `CMAKE_INCLUDE_CURRENT_DIR` (was forced on) | no longer set; set it yourself if needed |
| `cm_initialise_local_project(Name "Desc" Languages CXX)` | `cm_initialise_local_project(Name "Desc" LANGUAGES CXX)` (the old keyword was never parsed) |
| `cm_initialise_local_variable()` (`LOCAL_PATH_SOURCE`, `LOCAL_PATH_HEADER`) | dropped; use `${CMAKE_CURRENT_SOURCE_DIR}/src` |
| `cm_add_definition(X=1)` | `add_compile_definitions(X=1)` |
| `cm_copy_project_template()` | `cm_set_debugger_working_directory(<target>)` |
| `PROJECT_COMPILER_ENABLE_FLAGS_OPTION`, `Compiler_Flag_*` cache entries | `CM_COMPILER_WARNINGS`, `CM_COMPILER_WARNINGS_AS_ERRORS`, `CM_COMPILER_FLAGS` |
| `qt_generate_translation("${ts}" "${src}")` | `cm_qt_generate_translation(TS_FILES ${ts} SOURCES ${src})` |
| `qt_generate_resource`, `qt_copy_*_translation` | `cm_qt_generate_resource`, `cm_qt_add_translation` |
| `Templates/qt_in.conf` | `cm_qt_write_conf()` |
| `Templates/MsvcProject_in.vcxproj.user` | `cm_set_debugger_working_directory()` (`VS_DEBUGGER_WORKING_DIRECTORY`) |
| `FindCustom<Name>.cmake` + `cm_package_*` search macros, `cm_find_package`, `cm_package_home` | `find_package(<Name> CONFIG)`, or a `Find<Name>.cmake` module |
| `FindCustomRedistMSVC`, MinGW runtime DLL block | `cm_install_compiler_runtime()` |
| `set_property(TARGET Qt6::moc PROPERTY IMPORTED_LOCATION ...)`, `AUTOMOC_EXECUTABLE` per target | `set(CMAKE_AUTOMOC_EXECUTABLE ...)` etc. (CMake 3.27+) |
| Manual Qt DLL / plugin / `qt.conf` install block | `cm_qt_install_runtime()` |
| `file(GLOB ...)` | `cm_glob()` (`CONFIGURE_DEPENDS`) |
| `cm_package_copy_binary`, `cm_package_install_binary`, `package_install_binary_from_target` | `cm_install_runtime_dependencies`, `cm_install_runtime_dlls`; `cm_add_data_target` for other files |
| `cm_package_get_environment_path(P VAR)` -> `P_ENV_VAR` | `cm_env_path(<out> VAR)` |
| `cm_install_target(... DESTINATION <dir>)` (everything in one directory) | `cm_install_target(...)` (`bin`, `lib`, `include`) |
| `cm_qt_install_runtime(DESTINATION <dir>)` (plugins next to the executable) | `cm_qt_install_runtime()` (`plugins/`, `qt.conf` in `bin`) |
| `cm_package_clear_if_changed` | `cm_clear_if_changed` |
| `get/has/replace/set_preprocessor_entry` (OGRE) | dropped: `configure_file()` with `#cmakedefine`, or `string(REGEX)` |
| `ogre_configure_plugin_config_cfg`, `ogre_configure_resource_config_cfg` | `cm_configure_runtime_file()` |
| `cm_add_data_target` (global `ALL_CopyData`) | `cm_add_data_target`, target `cm_copy_data`, option `CM_COPY_DATA` |
| `ALL_CopyRuntime`, `cm_package_copy_binary_from_target` | target `cm_copy_dependencies`, option `CM_COPY_DEPENDENCIES` |
| `QT_DEPLOY_LIBRARY`, `qt_copy_necessary_binaries` | `cm_qt_install_runtime()` with `CM_COPY_DEPENDENCIES` / `CM_INSTALL_DEPENDENCIES` |
| `install_headers`, `install_sources` | `cm_install_tree` |
| `install_files` | `install(FILES ...)` |
| `install_binary`, `install_debug_symbols` | `cm_install_runtime_dependencies`, `cm_install_debug_symbols` |
| `group_files`, `build_group_files` | `source_group([TREE <dir>] [PREFIX <group>] FILES ...)` |
| `generate_uuid` | `string(UUID <out> NAMESPACE <uuid> NAME <name> TYPE MD5)` |
| `cm_create_*_extension`, `cm_generate_dynamic_extension` | `CMAKE_{SHARED,STATIC}_LIBRARY_{PREFIX,SUFFIX}`, `CMAKE_EXECUTABLE_SUFFIX` |
| `cm_append_list`, `cm_add_value` | `list(APPEND)` + `list(REMOVE_DUPLICATES)` |
| `cm_copy_single_file`, `copy_file_to_output_directory` | `configure_file(... COPYONLY)`, `cm_add_data_target` |
| `copy_build_file_to_output_directory` | `RUNTIME_OUTPUT_DIRECTORY` / `add_custom_command(TARGET ... POST_BUILD)` |
| `CMAKE_ALLOW_LOOSE_LOOP_CONSTRUCTS` | dropped (no effect since CMake 3.0) |
| `cm_create_msvc_toolset*`, `PROJECT_BUILD_FOR_WIN_XP`, `verify_msvc_env`, `remove_new_cxx_features`, SDK and ndxLib macros | dropped (obsolete toolsets or project specific) |

Output layout change: single-config builds place binaries in
`<build>/Output/bin` instead of `<build>/Output/bin/<BuildType>`; multi-config
builds in `<build>/<Config>/Output/bin`. Installs go to `<build>/Install` with
`bin`, `lib` and `include` instead of one flat directory.
