#!/bin/sh
# What QtQuick.LocalStorage hands back, in the two maintained images.
#
# Three of the four models that store user data read a value off an executeSql()
# result the way they read it off a different kind of query (`result.insertId`
# and `result.nb` are read on the result of a SELECT, where those names are not
# the answer). The consequence is a row the application believes it owns and can
# no longer address: an update or a delete that touches nothing. CI compiles QML
# only, and node cannot open a LocalStorage database, so this probe is the only
# device that reaches that boundary - which is why it stays in the repository.
#
#   sh tools/debug/localstorage-capabilities-check.sh
#   LOCALSTORAGE_PROBE_IMAGES="clickable/amd64-20.04-amd64" sh tools/debug/...
#
# QT_QUICK_BACKEND=software is required, as for the worker probe: on the
# offscreen platform without a GPU the scene graph aborts before the report is
# printed, and a silent run is not a result.
#
# The database belongs to the probe ("localstorage-sonde") and is created in the
# container, which is discarded: no application data is read or written. The run
# needs no network (--network=none).
#
# Exit codes: 0 every image produced a report, 1 an image produced none (run it
# again: a silent image proves nothing about that target).
set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
PROBE="$REPO/tools/debug/localstorage-probe"
IMAGES=${LOCALSTORAGE_PROBE_IMAGES:-"clickable/amd64-ut24.04-1.x-amd64 clickable/amd64-20.04-amd64"}
FAILED=0

for img in $IMAGES; do
    echo "### $img"
    OUT=$(timeout -s KILL 240 docker run --rm --network=none --entrypoint sh \
            -v "$PROBE":/work -e QT_QUICK_BACKEND=software "$img" \
            -c 'timeout 120 qmlscene -platform offscreen /work/probe.qml 2>&1' || true)
    printf '%s\n' "$OUT"
    if printf '%s\n' "$OUT" | grep -q '===== FIN ====='; then
        echo "--- rapport recu"
    else
        echo "--- AUCUN RAPPORT: aucune conclusion possible sur cette image"
        FAILED=1
    fi
    echo ""
done

exit "$FAILED"
