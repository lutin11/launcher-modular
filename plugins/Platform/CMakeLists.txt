list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

launchermodular_add_plugin(Platform
    SOURCES
        plugin.cpp
        platform.cpp
    QT_MODULES Gui DBus
)
