cmake_minimum_required(VERSION 3.16)
project(platform-tests LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt5 REQUIRED COMPONENTS Core Gui DBus Test)

set(PLUGIN_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../plugins/Platform")

add_executable(tst_platform
    ${PLUGIN_DIR}/platform.cpp
    tst_platform.cpp)
target_include_directories(tst_platform PRIVATE ${PLUGIN_DIR})
target_link_libraries(tst_platform Qt5::Core Qt5::Gui Qt5::DBus Qt5::Test)

enable_testing()
add_test(NAME platform COMMAND tst_platform)
