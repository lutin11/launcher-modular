set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(NOT DEFINED QT_VERSION_MAJOR)
    set(QT_VERSION_MAJOR 5)
endif()
set(PLUGIN XmltvHelper)

set(SRC
    xmltvhelper.cpp
    xmltvhelper.h
    xmltvcore.cpp
    xmltvcore.h
    plugin.cpp
    plugin.h
)

set(CMAKE_AUTOMOC ON)

find_package(ZLIB REQUIRED)
find_package(Qt${QT_VERSION_MAJOR} REQUIRED COMPONENTS Core Qml Network Concurrent)
add_library(${PLUGIN} MODULE ${SRC})
set_target_properties(${PLUGIN} PROPERTIES LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/${PLUGIN})
target_link_libraries(${PLUGIN}
    Qt${QT_VERSION_MAJOR}::Core
    Qt${QT_VERSION_MAJOR}::Qml
    Qt${QT_VERSION_MAJOR}::Network
    Qt${QT_VERSION_MAJOR}::Concurrent
    ZLIB::ZLIB)

if(NOT PLUGIN_IMPORT_DIR)
    execute_process(
        COMMAND dpkg-architecture -qDEB_HOST_MULTIARCH
        OUTPUT_VARIABLE ARCH_TRIPLET
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )
    set(PLUGIN_IMPORT_DIR "lib/${ARCH_TRIPLET}")
endif()

install(TARGETS ${PLUGIN} DESTINATION ${PLUGIN_IMPORT_DIR}/${PLUGIN}/)
install(FILES qmldir DESTINATION ${PLUGIN_IMPORT_DIR}/${PLUGIN}/)
