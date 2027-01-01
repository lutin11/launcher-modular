# Adds one of the QML extension plugins under plugins/.
#
# The top-level build sets QT_VERSION_MAJOR and PLUGIN_IMPORT_DIR: a click
# package installs in lib/<triplet>/<Plugin>/ while a desktop install uses
# lib/<triplet>/launchermodular/<Plugin>/. The fallbacks keep a plugin
# directory configurable on its own (Qt 5, historical click layout).
#
# Core and Qml are always linked; QT_MODULES lists the additional Qt modules
# the plugin actually uses. LIBRARIES holds non-Qt imported targets
# (OpenSSL::Crypto, ZLIB::ZLIB) found by the caller.
#
# Usage:
#   launchermodular_add_plugin(<Plugin>
#       SOURCES <file>...
#       [QT_MODULES <module>...]
#       [LIBRARIES <target>...])

if(NOT DEFINED QT_VERSION_MAJOR)
    set(QT_VERSION_MAJOR 5)
endif()

if(NOT PLUGIN_IMPORT_DIR)
    if(NOT ARCH_TRIPLET)
        if(DPKG_ARCHITECTURE)
            execute_process(
                COMMAND ${DPKG_ARCHITECTURE} -qDEB_HOST_MULTIARCH
                OUTPUT_VARIABLE ARCH_TRIPLET
                OUTPUT_STRIP_TRAILING_WHITESPACE
            )
        else()
            set(ARCH_TRIPLET "${CMAKE_LIBRARY_ARCHITECTURE}")
        endif()
    endif()
    set(PLUGIN_IMPORT_DIR "lib/${ARCH_TRIPLET}")
endif()

function(launchermodular_add_plugin PLUGIN)
    cmake_parse_arguments(PARSE_ARGV 1 ARG "" "" "SOURCES;QT_MODULES;LIBRARIES")
    if(ARG_UNPARSED_ARGUMENTS)
        message(FATAL_ERROR
            "launchermodular_add_plugin(${PLUGIN}): unexpected arguments: ${ARG_UNPARSED_ARGUMENTS}")
    endif()
    if(NOT ARG_SOURCES)
        message(FATAL_ERROR
            "launchermodular_add_plugin(${PLUGIN}): SOURCES is required")
    endif()

    set(_qt_modules Core Qml ${ARG_QT_MODULES})
    find_package(Qt${QT_VERSION_MAJOR} REQUIRED COMPONENTS ${_qt_modules})

    set(_qt_targets "")
    foreach(_module IN LISTS _qt_modules)
        list(APPEND _qt_targets "Qt${QT_VERSION_MAJOR}::${_module}")
    endforeach()

    add_library(${PLUGIN} MODULE ${ARG_SOURCES})
    set_target_properties(${PLUGIN} PROPERTIES
        AUTOMOC ON
        CXX_STANDARD 17
        CXX_STANDARD_REQUIRED ON
        LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/plugins/${PLUGIN}"
    )
    target_link_libraries(${PLUGIN} ${_qt_targets} ${ARG_LIBRARIES})

    install(TARGETS ${PLUGIN} DESTINATION ${PLUGIN_IMPORT_DIR}/${PLUGIN}/)
    install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/qmldir"
            DESTINATION ${PLUGIN_IMPORT_DIR}/${PLUGIN}/)
endfunction()
