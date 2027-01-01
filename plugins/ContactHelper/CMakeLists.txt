list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

# Qt 6 has no Qt PIM (Organizer/Contacts) module yet: the plugin is only
# built against Qt 5 until one exists (see docs/QT6.md).
if(QT_VERSION_MAJOR EQUAL 6)
    message(STATUS "ContactHelper: Qt 6 Contacts not available, plugin skipped")
    return()
endif()

launchermodular_add_plugin(ContactHelper
    SOURCES
        plugin.cpp
        contacthelper.cpp
    QT_MODULES Contacts
)
