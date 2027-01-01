list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

launchermodular_add_plugin(LibertineLauncher
    SOURCES
        plugin.cpp
        libertinelauncher.cpp
        libertineworker.cpp
)
