list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

launchermodular_add_plugin(NetworkHelper
    SOURCES
        plugin.cpp
        networkhelper.cpp
    QT_MODULES Network
)
