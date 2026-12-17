cmake_minimum_required(VERSION 3.16)
project(xmltvhelper-tests LANGUAGES CXX)

# Tests for the XmltvHelper plugin (pure functions and the slim() flow).
# Built and run by tests/run.sh inside the Clickable container, for both
# target frameworks (Qt 5.12 and Qt 5.15). Not part of the application
# build: the app CMakeLists never references this directory.

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt5 REQUIRED COMPONENTS Core Network Concurrent Test)
find_package(ZLIB REQUIRED)

if(NOT TESTS_FIXTURE_DIR)
    set(TESTS_FIXTURE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/fixtures")
endif()

set(PLUGIN_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../plugins/XmltvHelper")

add_executable(tst_xmltvcore
    ${PLUGIN_DIR}/xmltvcore.cpp
    tst_xmltvcore.cpp)
target_include_directories(tst_xmltvcore PRIVATE ${PLUGIN_DIR})
target_compile_definitions(tst_xmltvcore PRIVATE TESTS_FIXTURE_DIR="${TESTS_FIXTURE_DIR}")
target_link_libraries(tst_xmltvcore Qt5::Core Qt5::Test ZLIB::ZLIB)

add_executable(tst_xmltvhelper
    ${PLUGIN_DIR}/xmltvcore.cpp
    ${PLUGIN_DIR}/xmltvhelper.cpp
    tst_xmltvhelper.cpp)
target_include_directories(tst_xmltvhelper PRIVATE ${PLUGIN_DIR})
target_compile_definitions(tst_xmltvhelper PRIVATE TESTS_FIXTURE_DIR="${TESTS_FIXTURE_DIR}")
target_link_libraries(tst_xmltvhelper
    Qt5::Core Qt5::Network Qt5::Concurrent Qt5::Test ZLIB::ZLIB)

enable_testing()
add_test(NAME xmltvcore COMMAND tst_xmltvcore)
add_test(NAME xmltvhelper COMMAND tst_xmltvhelper)
