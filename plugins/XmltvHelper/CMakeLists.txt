list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

find_package(ZLIB REQUIRED)

launchermodular_add_plugin(XmltvHelper
    SOURCES
        xmltvhelper.cpp
        xmltvhelper.h
        xmltvcore.cpp
        xmltvcore.h
        plugin.cpp
        plugin.h
    QT_MODULES Network Concurrent
    LIBRARIES ZLIB::ZLIB
)
