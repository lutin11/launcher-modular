cmake_minimum_required(VERSION 3.16)
project(contacthelper-tests LANGUAGES CXX)

# Tests du plugin ContactHelper : le garde-fou de journalisation (SECU.md
# §S11). Construit et lancé par tests/run.sh dans le conteneur Clickable, pour
# les deux frameworks cibles (Qt 5.12 et Qt 5.15). Il n'est pas dans le build
# de l'application : le CMakeLists racine ne référence jamais ce répertoire.
#
# Le build est en Release (c'est tests/run.sh qui le demande), donc QT_DEBUG
# n'est pas défini et le test exerce bien la variable d'environnement, celle
# qui compte pour un paquet publié.

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt5 REQUIRED COMPONENTS Core Contacts Test)

set(PLUGIN_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../plugins/ContactHelper")

add_executable(tst_contacthelper
    ${PLUGIN_DIR}/contacthelper.cpp
    tst_contacthelper.cpp)
target_include_directories(tst_contacthelper PRIVATE ${PLUGIN_DIR})
target_link_libraries(tst_contacthelper Qt5::Core Qt5::Contacts Qt5::Test)

enable_testing()

# Deux fois le même binaire : verboseLogs() lit LAUNCHERMODULAR_DEBUG une fois
# pour toutes (une `static`), donc un processus ne peut montrer qu'un état.
#   - sans variable : le journal doit rester muet (c'est le cas publié) ;
#   - variable posée : la trace doit exister, sinon le debug est perdu.
add_test(NAME contacthelper-silence COMMAND tst_contacthelper)
add_test(NAME contacthelper-traces COMMAND tst_contacthelper)
set_tests_properties(contacthelper-traces PROPERTIES
    ENVIRONMENT "LAUNCHERMODULAR_DEBUG=1")
