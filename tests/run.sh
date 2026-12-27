#!/bin/sh
# Build and run the XmltvHelper tests inside the Clickable container
# (Qt + zlib + cmake are already in the image). From the project root:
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
