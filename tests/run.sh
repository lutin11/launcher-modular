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
BUILD="${TMPDIR:-/tmp}/xmltvhelper-tests-$(basename "$CLICKABLE_FRAMEWORK" 2>/dev/null || echo local)"

cmake -S "$HERE/xmltvhelper" -B "$BUILD" \
      -DCMAKE_BUILD_TYPE=Release \
      -DTESTS_FIXTURE_DIR="$HERE/xmltvhelper/fixtures"
cmake --build "$BUILD" -j"$(nproc)"
cd "$BUILD"
ctest --output-on-failure
