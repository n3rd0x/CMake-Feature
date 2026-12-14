# ************************************************************
# CMake-Feature: Qt
# ************************************************************
#
# Version independent helpers for Qt 5 and Qt 6. Call find_package(Qt6 ...)
# or find_package(Qt5 ...) first. Host tools are resolved in this order:
#   1. QT_HOST_<TOOL>_EXECUTABLE (e.g. QT_HOST_LUPDATE_EXECUTABLE)
#   2. the Qt<N>::<tool> imported target (not when cross compiling)
#   3. find_program() in QT_HOST_PATH, the Qt prefix and PATH
#
# AUTOMOC/AUTORCC/AUTOUIC host tools for cross compiling are not wrapped: set
# CMAKE_AUTOMOC_EXECUTABLE etc. explicitly (CMake 3.27+).
# ************************************************************
include_guard(GLOBAL)




# ************************************************************
# Qt Major Version
# ************************************************************
# cm_qt_major_version(<out-var>)
#   6 or 5 depending on the Qt package found, empty if none.
function(cm_qt_major_version out_version)
    if(QT_VERSION_MAJOR)
        set(_major ${QT_VERSION_MAJOR})
    elseif(TARGET Qt6::Core)
        set(_major 6)
    elseif(TARGET Qt5::Core)
        set(_major 5)
    else()
        set(_major "")
    endif()
    set(${out_version} "${_major}" PARENT_SCOPE)
    unset(_major)
endfunction()




# ************************************************************
# (Internal) Qt Prefix
# ************************************************************
# cm_internal_qt_prefix(<out-var>)
#   Installation prefix of the Qt package found, empty if unknown.
function(cm_internal_qt_prefix out_prefix)
    cm_qt_major_version(_major)
    if(QT${_major}_INSTALL_PREFIX)
        set(_prefix "${QT${_major}_INSTALL_PREFIX}")
    elseif(Qt${_major}_DIR)
        # <prefix>/lib/cmake/Qt<N>
        get_filename_component(_prefix "${Qt${_major}_DIR}/../../.." ABSOLUTE)
    else()
        set(_prefix "")
    endif()
    set(${out_prefix} "${_prefix}" PARENT_SCOPE)
    unset(_major)
    unset(_prefix)
endfunction()




# ************************************************************
# Find a Qt Tool
# ************************************************************
# cm_qt_find_tool(<out-var> <tool>)
#   Absolute path of a Qt host tool (moc, rcc, uic, lupdate, lrelease,
#   windeployqt, ...). <out-var> is empty when not found. Searched results
#   are cached in CM_QT_<TOOL>_EXECUTABLE.
function(cm_qt_find_tool out_executable in_tool)
    string(TOUPPER "${in_tool}" _upper)
    cm_qt_major_version(_major)

    if(QT_HOST_${_upper}_EXECUTABLE AND EXISTS "${QT_HOST_${_upper}_EXECUTABLE}")
        set(_path "${QT_HOST_${_upper}_EXECUTABLE}")
    elseif(NOT CMAKE_CROSSCOMPILING AND _major AND TARGET Qt${_major}::${in_tool})
        get_target_property(_path Qt${_major}::${in_tool} LOCATION)
    else()
        cm_internal_qt_prefix(_prefix)
        set(_hints "")
        foreach(_root IN ITEMS "${QT_HOST_PATH}" "${_prefix}" "${QT_BINARY_DIR}")
            if(_root)
                list(APPEND _hints "${_root}" "${_root}/bin" "${_root}/libexec")
            endif()
        endforeach()
        find_program(CM_QT_${_upper}_EXECUTABLE NAMES ${in_tool} ${in_tool}-qt${_major} ${in_tool}${_major} HINTS ${_hints})
        mark_as_advanced(CM_QT_${_upper}_EXECUTABLE)
        set(_path "${CM_QT_${_upper}_EXECUTABLE}")
    endif()

    if(NOT _path)
        set(_path "")
    endif()
    cm_verbose("Qt tool ${in_tool}: ${_path}")
    set(${out_executable} "${_path}" PARENT_SCOPE)
    unset(_upper)
    unset(_major)
    unset(_path)
    unset(_prefix)
    unset(_hints)
    unset(_root)
endfunction()




# ************************************************************
# Update Translation Sources (lupdate)
# ************************************************************
# cm_qt_generate_translation(TS_FILES <file.ts>... SOURCES <file>... [OPTIONS <arg>...])
#   Runs lupdate at configure time to create or refresh the .ts files.
#   OPTIONS default to -no-obsolete. Does nothing without TS_FILES.
function(cm_qt_generate_translation)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 0 arg "" "" "TS_FILES;SOURCES;OPTIONS")
    if(NOT arg_TS_FILES)
        return()
    endif()
    if(NOT arg_OPTIONS)
        set(arg_OPTIONS -no-obsolete)
    endif()

    cm_qt_find_tool(_lupdate _lupdate)
    if(NOT _lupdate)
        cm_message(WARNING "lupdate not found, translations are not updated.")
        return()
    endif()

    # Pass sources through a list file to avoid command line limits.
    set(_list_file "${CMAKE_CURRENT_BINARY_DIR}/cm_lupdate_sources.lst")
    list(JOIN arg_SOURCES "\n" _content)
    file(WRITE "${_list_file}" "${_content}\n")

    foreach(_ts_file IN LISTS arg_TS_FILES)
        get_filename_component(_ts_file "${_ts_file}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
        execute_process(
            COMMAND "${_lupdate}" "@${_list_file}" -ts "${_ts_file}" ${arg_OPTIONS}
            RESULT_VARIABLE _result
            OUTPUT_VARIABLE _output
            ERROR_VARIABLE _output
        )
        if(_result EQUAL 0)
            cm_verbose("Update language file: ${_ts_file}")
            cm_verbose("${_output}")
        else()
            cm_message(WARNING "lupdate failed for ${_ts_file}:\n${_output}")
        endif()
    endforeach()
    unset(_lupdate)
    unset(_list_file)
    unset(_content)
    unset(_ts_file)
    unset(_result)
    unset(_output)
    unset(arg_TS_FILES)
    unset(arg_SOURCES)
    unset(arg_OPTIONS)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Compile Translations (lrelease)
# ************************************************************
# cm_qt_add_translation(<target> TS_FILES <file.ts>... [SUBDIR <dir>] [INSTALL [DESTINATION <dir>]])
#   Compiles .ts into .qm at build time and copies them next to <target>
#   (into SUBDIR when given). INSTALL also installs the .qm files (Data
#   component, see CM_INSTALL_DATA).
function(cm_qt_add_translation in_target)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 1 arg "INSTALL" "SUBDIR;DESTINATION" "TS_FILES")
    if(NOT arg_TS_FILES)
        return()
    endif()

    cm_qt_find_tool(_lrelease _lrelease)
    if(NOT _lrelease)
        cm_message(WARNING "lrelease not found, translations of ${in_target} are not compiled.")
        return()
    endif()

    set(_qm_files "")
    foreach(_ts_file IN LISTS arg_TS_FILES)
        get_filename_component(_ts_file "${_ts_file}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
        get_filename_component(_name "${_ts_file}" NAME_WE)
        set(_qm_file "${CMAKE_CURRENT_BINARY_DIR}/cm_qm/${_name}.qm")
        add_custom_command(
            OUTPUT "${_qm_file}"
            COMMAND "${_lrelease}" "${_ts_file}" -qm "${_qm_file}"
            DEPENDS "${_ts_file}"
            COMMENT "Compiling translation ${_name}.qm"
            VERBATIM
        )
        list(APPEND _qm_files "${_qm_file}")
    endforeach()

    cm_internal_target_destination(_destination "${in_target}" "${arg_SUBDIR}")
    add_custom_target(${in_target}_translations ALL
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${_destination}"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different ${_qm_files} "${_destination}"
        DEPENDS ${_qm_files}
        COMMENT "Copying translations of ${in_target}"
        VERBATIM
    )
    add_dependencies(${in_target} ${in_target}_translations)
    cm_message_list(VERBOSE "Translations of ${in_target}:" ${_qm_files})

    if(arg_INSTALL)
        cm_internal_install_destination(_install_directory "${arg_DESTINATION}" BIN)
        if(arg_SUBDIR AND NOT arg_DESTINATION)
            string(APPEND _install_directory "/${arg_SUBDIR}")
        endif()
        cm_internal_install_options(_options DATA "")
        install(FILES ${_qm_files} DESTINATION "${_install_directory}" ${_options})
        cm_verbose("Install translations of ${in_target} to ${_install_directory}")
    endif()
    unset(_lrelease)
    unset(_qm_files)
    unset(_ts_file)
    unset(_name)
    unset(_qm_file)
    unset(_destination)
    unset(_install_directory)
    unset(_options)
    unset(arg_INSTALL)
    unset(arg_SUBDIR)
    unset(arg_DESTINATION)
    unset(arg_TS_FILES)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Binary Resource (rcc -binary)
# ************************************************************
# cm_qt_generate_resource(<file.qrc> [NAME <file.rcc>] [TARGET <target>] [SUBDIR <dir>])
#   Builds an external binary resource and copies it next to the executables
#   (or next to TARGET). Load it at runtime with QResource::registerResource().
function(cm_qt_generate_resource in_qrc)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 1 arg "" "NAME;TARGET;SUBDIR" "")
    get_filename_component(_qrc "${in_qrc}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
    if(NOT arg_NAME)
        get_filename_component(arg_NAME "${_qrc}" NAME_WE)
        string(APPEND arg_NAME ".rcc")
    endif()

    cm_qt_find_tool(_rcc _rcc)
    if(NOT _rcc)
        cm_message(WARNING "rcc not found, ${arg_NAME} is not generated.")
        return()
    endif()

    set(_output "${CMAKE_CURRENT_BINARY_DIR}/cm_rcc/${arg_NAME}")
    add_custom_command(
        OUTPUT "${_output}"
        COMMAND "${_rcc}" -binary "${_qrc}" -o "${_output}"
        DEPENDS "${_qrc}"
        COMMENT "Generating binary resource ${arg_NAME}"
        VERBATIM
    )

    cm_internal_target_destination(_destination "${arg_TARGET}" "${arg_SUBDIR}")
    string(MAKE_C_IDENTIFIER "cm_rcc_${arg_NAME}" _rcc_target)
    add_custom_target(${_rcc_target} ALL
        COMMAND "${CMAKE_COMMAND}" -E make_directory "${_destination}"
        COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${_output}" "${_destination}"
        DEPENDS "${_output}"
        VERBATIM
    )
    if(arg_TARGET)
        add_dependencies(${arg_TARGET} ${_rcc_target})
    endif()
    cm_verbose("Binary resource ${arg_NAME} -> ${_destination}")
    unset(_qrc)
    unset(_rcc)
    unset(_output)
    unset(_destination)
    unset(_rcc_target)
    unset(arg_NAME)
    unset(arg_TARGET)
    unset(arg_SUBDIR)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# qt.conf
# ************************************************************
# cm_qt_write_conf(<output> [PREFIX <dir>] [PLUGINS <dir>] [TRANSLATIONS <dir>]
#                  [LIBRARIES <dir>] [INSTALL [DESTINATION <dir>]])
#   Writes a qt.conf with a [Paths] section: Prefix relative to the
#   executable, the other paths relative to Prefix. Default: Prefix=. only.
#   INSTALL installs it as qt.conf to DESTINATION (default: bin).
function(cm_qt_write_conf in_file)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    cmake_parse_arguments(PARSE_ARGV 1 arg "INSTALL" "PREFIX;PLUGINS;TRANSLATIONS;LIBRARIES;DESTINATION" "")
    if(NOT arg_PREFIX)
        set(arg_PREFIX ".")
    endif()

    set(_content "[Paths]\nPrefix=${arg_PREFIX}\n")
    if(arg_PLUGINS)
        string(APPEND _content "Plugins=${arg_PLUGINS}\n")
    endif()
    if(arg_TRANSLATIONS)
        string(APPEND _content "Translations=${arg_TRANSLATIONS}\n")
    endif()
    if(arg_LIBRARIES)
        string(APPEND _content "Libraries=${arg_LIBRARIES}\n")
    endif()

    get_filename_component(_output "${in_file}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_BINARY_DIR}")
    file(WRITE "${_output}" "${_content}")
    cm_verbose("Write ${_output}")

    if(arg_INSTALL)
        cm_internal_install_destination(_destination "${arg_DESTINATION}" BIN)
        cm_internal_install_options(_options DATA "")
        install(FILES "${_output}" DESTINATION "${_destination}" RENAME qt.conf ${_options})
        cm_verbose("Install qt.conf to ${_destination}")
    endif()
    unset(_content)
    unset(_output)
    unset(_destination)
    unset(_options)
    unset(arg_INSTALL)
    unset(arg_PREFIX)
    unset(arg_PLUGINS)
    unset(arg_TRANSLATIONS)
    unset(arg_LIBRARIES)
    unset(arg_DESTINATION)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()




# ************************************************************
# Install Qt Runtime
# ************************************************************
# cm_qt_install_runtime([QT_DIR <prefix>] [NO_PLUGINS] [NO_CONF] [TRANSLATIONS] [COMPONENT <name>])
#   Deploys the Qt runtime (Windows and Linux; a no-op on macOS, use
#   macdeployqt there):
#     Windows: <prefix>/bin/*.dll  -> bin
#     Linux:   <prefix>/lib/*.so*  -> lib
#     plugins/ -> plugins, translations/*.qm -> translations (TRANSLATIONS)
#     qt.conf in bin pointing Qt to them.
#   Install: Dependencies component (CM_INSTALL_DEPENDENCIES, target
#   cm_install_dependencies). Windows also copies the same layout to Output
#   (CM_COPY_DEPENDENCIES, target cm_copy_dependencies); on Linux the build
#   tree finds Qt through the RPATH. Broader than windeployqt, but never
#   misses a library and works when cross compiling. QT_DIR defaults to
#   QT_TARGET_PACKAGE_DIR, else the found Qt prefix.
function(cm_qt_install_runtime)
    cm_internal_trace(${CMAKE_CURRENT_FUNCTION} ${ARGV})
    if(APPLE OR NOT (WIN32 OR UNIX))
        cm_verbose("cm_qt_install_runtime: nothing to do on ${CMAKE_SYSTEM_NAME}.")
        return()
    endif()
    cmake_parse_arguments(PARSE_ARGV 0 arg "NO_PLUGINS;NO_CONF;TRANSLATIONS" "QT_DIR;COMPONENT" "")
    if(NOT arg_QT_DIR)
        if(QT_TARGET_PACKAGE_DIR)
            set(arg_QT_DIR "${QT_TARGET_PACKAGE_DIR}")
        else()
            cm_internal_qt_prefix(arg_QT_DIR)
        endif()
    endif()
    if(WIN32)
        set(_library_directory "${arg_QT_DIR}/bin")
        set(_library_pattern "*.dll")
        cm_internal_install_destination(_library_destination "" BIN)
    else()
        set(_library_directory "${arg_QT_DIR}/lib")
        set(_library_pattern "*.so*")
        cm_internal_install_destination(_library_destination "" LIB)
    endif()
    if(NOT arg_QT_DIR OR NOT EXISTS "${_library_directory}")
        cm_message(WARNING "cm_qt_install_runtime: Qt libraries not found ('${_library_directory}'), set QT_DIR.")
        return()
    endif()
    cm_message(STATUS "Qt runtime: ${arg_QT_DIR}")
    cm_internal_install_destination(_binary_destination "" BIN)
    cm_internal_install_options(_options DEPENDENCIES "${arg_COMPONENT}")

    # Copy to Output only where the build tree needs it (Windows).
    set(_copy FALSE)
    if(WIN32 AND CM_PROJECT_PATH_OUTPUT)
        set(_copy TRUE)
    endif()

    install(DIRECTORY "${_library_directory}/" DESTINATION "${_library_destination}" ${_options}
        FILES_MATCHING PATTERN "${_library_pattern}" PATTERN "cmake" EXCLUDE PATTERN "pkgconfig" EXCLUDE)
    if(_copy)
        file(GLOB _libraries "${_library_directory}/${_library_pattern}")
        cm_internal_copy_at_build(DEPENDENCIES qt_libraries "" "${CM_PROJECT_PATH_OUTPUT_EXECUTABLE}" "Copying Qt libraries"
            ${_libraries})
    endif()
    cm_verbose("Qt libraries: ${_library_directory} -> ${_library_destination}")

    # Keep plugin directory names: plugins/platforms, plugins/sqldrivers, ...
    set(_conf "")
    if(NOT arg_NO_PLUGINS AND EXISTS "${arg_QT_DIR}/plugins")
        install(DIRECTORY "${arg_QT_DIR}/plugins/" DESTINATION "plugins" ${_options})
        if(_copy)
            cm_internal_copy_at_build(DEPENDENCIES qt_plugins "" "${CM_PROJECT_PATH_OUTPUT}/plugins" "Copying Qt plugins" DIRECTORY
                "${arg_QT_DIR}/plugins")
        endif()
        list(APPEND _conf PLUGINS plugins)
        cm_verbose("Qt plugins: ${arg_QT_DIR}/plugins -> plugins")
    endif()
    if(arg_TRANSLATIONS AND EXISTS "${arg_QT_DIR}/translations")
        install(DIRECTORY "${arg_QT_DIR}/translations/" DESTINATION "translations" ${_options}
            FILES_MATCHING PATTERN "*.qm")
        if(_copy)
            cm_internal_copy_at_build(DEPENDENCIES qt_translations "" "${CM_PROJECT_PATH_OUTPUT}/translations" "Copying Qt translations"
                DIRECTORY "${arg_QT_DIR}/translations")
        endif()
        list(APPEND _conf TRANSLATIONS translations)
        cm_verbose("Qt translations: ${arg_QT_DIR}/translations -> translations")
    endif()

    # qt.conf paths are relative to Prefix, which is relative to the executable.
    if(NOT arg_NO_CONF)
        set(_qt_conf "${CMAKE_CURRENT_BINARY_DIR}/cm_qt/qt.conf")
        cm_qt_write_conf("${_qt_conf}" PREFIX .. LIBRARIES "${_library_destination}" ${_conf})
        install(FILES "${_qt_conf}" DESTINATION "${_binary_destination}" ${_options})
        if(_copy)
            cm_internal_copy_at_build(DEPENDENCIES qt_conf "" "${CM_PROJECT_PATH_OUTPUT_EXECUTABLE}" "Copying qt.conf" "${_qt_conf}")
        endif()
    endif()
    unset(_library_directory)
    unset(_library_pattern)
    unset(_library_destination)
    unset(_binary_destination)
    unset(_options)
    unset(_copy)
    unset(_libraries)
    unset(_conf)
    unset(_qt_conf)
    unset(arg_NO_PLUGINS)
    unset(arg_NO_CONF)
    unset(arg_TRANSLATIONS)
    unset(arg_QT_DIR)
    unset(arg_COMPONENT)
    unset(arg_UNPARSED_ARGUMENTS)
    unset(arg_KEYWORDS_MISSING_VALUES)
endfunction()
