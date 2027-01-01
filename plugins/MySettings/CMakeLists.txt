list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

launchermodular_add_plugin(MySettings
    SOURCES
        plugin.cpp
        mysettings.cpp
        accountsservice.cpp
        desktopwallpaper.cpp
    QT_MODULES DBus
)
