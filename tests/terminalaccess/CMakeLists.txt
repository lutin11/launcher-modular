cmake_minimum_required(VERSION 3.16)
project(terminalaccess-tests LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt5 REQUIRED COMPONENTS Core Test)

set(PLUGIN_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../plugins/Terminalaccess")

add_executable(tst_terminalaccess
    ${PLUGIN_DIR}/terminalaccess.cpp
    tst_terminalaccess.cpp)
target_include_directories(tst_terminalaccess PRIVATE ${PLUGIN_DIR})
target_link_libraries(tst_terminalaccess Qt5::Core Qt5::Test)

enable_testing()
add_test(NAME terminalaccess COMMAND tst_terminalaccess)
