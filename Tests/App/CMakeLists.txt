cm_initialise_local_project("App" "Test application." LANGUAGES CXX)
cm_assert_clean(_version _languages _arguments arg_VERSION arg_LANGUAGES arg_UNPARSED_ARGUMENTS)
cm_assert("PROJECT_NAME STREQUAL \"App\"" "cm_initialise_local_project: ${PROJECT_NAME}")

cm_glob(sources DIRECTORIES src PATTERNS *.cpp *.h)
cm_assert(sources "cm_glob found no sources")
source_group(TREE "${CMAKE_CURRENT_SOURCE_DIR}/src" PREFIX "Source Files" FILES ${sources})

add_executable(${PROJECT_NAME} ${sources})
set_target_properties(${PROJECT_NAME} PROPERTIES OUTPUT_NAME "FeatureApp")
cm_target_warnings(${PROJECT_NAME} LEVEL All)
cm_compiler_add_flags(-fno-omit-frame-pointer TARGET ${PROJECT_NAME} LANGUAGES CXX CHECK)
cm_set_debugger_working_directory(${PROJECT_NAME})

cm_add_data_target("${CMAKE_SOURCE_DIR}/data/settings.ini" TARGET ${PROJECT_NAME} SUBDIR config GENERATE INSTALL)
set(PLUGIN_FOLDER "./plugins")
cm_configure_runtime_file("${CMAKE_SOURCE_DIR}/data/plugins_in.cfg" TARGET ${PROJECT_NAME} INSTALL)

target_link_libraries(${PROJECT_NAME} PRIVATE FeatureLib)

cm_install_target(${PROJECT_NAME})
cm_install_runtime_dependencies(${PROJECT_NAME})
cm_install_tree("${CMAKE_SOURCE_DIR}/data/Config.h" BASE "${CMAKE_SOURCE_DIR}")
cm_install_debug_symbols(${PROJECT_NAME})
cm_install_compiler_runtime()
cm_install_runtime_dlls(${PROJECT_NAME})
cm_print_target(${PROJECT_NAME} LEVEL VERBOSE)

# Deploy targets exist whatever the options.
foreach(_deploy_target cm_copy_data cm_install_data cm_install_dependencies)
    cm_assert("TARGET ${_deploy_target}" "missing target ${_deploy_target}")
endforeach()
