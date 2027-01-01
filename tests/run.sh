#!/bin/sh
# Build and run the QtTest suites (XmltvHelper, ContactHelper, Terminalaccess,
# Platform) inside the Clickable container (Qt + zlib + cmake are already in
# the image). From the project root:
#
#   CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable run tests/run.sh
#   CLICKABLE_FRAMEWORK=ubuntu-sdk-20.04 clickable run tests/run.sh
#
# The first command also compiles the code against Qt 5.15, the second
# against Qt 5.12 — the two frameworks the app targets.
set -e

HERE="$(cd "$(dirname "$0")" && pwd)"
# Which Qt is really running the tests. The whole point of running this twice
# is to cover Qt 5.15 and Qt 5.12; without this line a green run says nothing
# about the version it exercised. Measured, 27 December: 5.15.13 in the
# ubuntu-touch-24.04-1.x image, 5.12.8 in ubuntu-sdk-20.04.
QT_VERSION="$(qmake -query QT_VERSION 2>/dev/null || echo inconnue)"

# The Qt version, not the framework name, goes into the build directory. The
# first attempt used CLICKABLE_FRAMEWORK — and did nothing: Clickable does not
# export that variable into the container (the line above prints « non
# renseigné » there), so every framework landed in the same directory, first
# through basename succeeding on an empty value, then through the "local"
# fallback. Qt is read from the toolchain itself, so it is right on the host
# and in the container. Containers are ephemeral, which hid the problem (both
# logs show a full compile), but a run on the host would have hit it: a CMake
# cache configured with one Qt reused by the other builds against the wrong
# headers and says nothing about either.
BUILD="${TMPDIR:-/tmp}/xmltvhelper-tests-qt${QT_VERSION}"

echo "Tests XmltvHelper - Qt=$QT_VERSION"
echo "Répertoire de build: $BUILD"

cmake -S "$HERE/xmltvhelper" -B "$BUILD" \
      -DCMAKE_BUILD_TYPE=Release \
      -DTESTS_FIXTURE_DIR="$HERE/xmltvhelper/fixtures"
cmake --build "$BUILD" -j"$(nproc)"
cd "$BUILD"
ctest --output-on-failure

# Deuxième suite : le garde-fou de journalisation de ContactHelper (SECU.md
# §S11). Le binaire est enregistré deux fois dans ctest, avec et sans
# LAUNCHERMODULAR_DEBUG, parce que le plugin lit la variable une seule fois
# (une `static`) : un processus ne peut démontrer qu'un des deux états.
# Le répertoire de build porte la version de Qt, pour la même raison que
# ci-dessus.
BUILD_CONTACT="${TMPDIR:-/tmp}/contacthelper-tests-qt${QT_VERSION}"
echo
echo "Tests ContactHelper - Qt=$QT_VERSION"
echo "Répertoire de build: $BUILD_CONTACT"

cmake -S "$HERE/contacthelper" -B "$BUILD_CONTACT" \
      -DCMAKE_BUILD_TYPE=Release
cmake --build "$BUILD_CONTACT" -j"$(nproc)"
cd "$BUILD_CONTACT"
ctest --output-on-failure

# Troisième suite : le lien dur de Terminalaccess, qui évite la copie d'une
# piste sur le thread GUI quand la musique et le cache sont sur le même
# système de fichiers.
BUILD_TERMINAL="${TMPDIR:-/tmp}/terminalaccess-tests-qt${QT_VERSION}"
echo
echo "Tests Terminalaccess - Qt=$QT_VERSION"
echo "Répertoire de build: $BUILD_TERMINAL"

cmake -S "$HERE/terminalaccess" -B "$BUILD_TERMINAL" \
      -DCMAKE_BUILD_TYPE=Release
cmake --build "$BUILD_TERMINAL" -j"$(nproc)"
cd "$BUILD_TERMINAL"
ctest --output-on-failure

# Quatrième suite : la détection de QtQuick.XmlListModel par Platform.
BUILD_PLATFORM="${TMPDIR:-/tmp}/platform-tests-qt${QT_VERSION}"
echo
echo "Tests Platform - Qt=$QT_VERSION"
echo "Répertoire de build: $BUILD_PLATFORM"

cmake -S "$HERE/platform" -B "$BUILD_PLATFORM" \
      -DCMAKE_BUILD_TYPE=Release
cmake --build "$BUILD_PLATFORM" -j"$(nproc)"
cd "$BUILD_PLATFORM"
ctest --output-on-failure
