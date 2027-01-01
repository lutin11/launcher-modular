#!/bin/sh
# What a WorkerScript thread can reach, in the two maintained images.
#
# This answers a question that decides an architecture, and the answer is not
# the same for the two halves of it:
#
#   * a QML module (U1db, the HTTP cache store) is NOT reachable from a worker:
#     Qt.createComponent does not exist there, so nothing can be created;
#   * XMLHttpRequest IS reachable, and a request runs to completion (handler
#     executed, body received).
#
# Measured 2026-12-27, identical under Qt 5.12.8 (ubuntu-sdk-20.04) and Qt
# 5.15.13 (ubuntu-touch-24.04-1.x). Re-run it rather than trust this comment:
# each line of the report comes from typeof or from the engine's own error
# string, and a probe is cheap while a wrong assumption about the cache is not.
#
#   sh tools/debug/worker-capabilities-check.sh
#   WORKER_PROBE_IMAGES="clickable/amd64-20.04-amd64" sh tools/debug/...
#
# Two things the probe needs, both easy to get wrong:
#   - QT_QUICK_BACKEND=software: on the offscreen platform without a GPU, the
#     scene graph aborts before the worker's reply comes back, and the run
#     prints nothing. Nothing printed is not a result.
#   - the folder has to be mounted at /work: the request target is
#     file:///work/u1db_component.qml. No network (--network=none); a local
#     file exercises the same request lifecycle.
#
# Exit codes: 0 every image answered, 1 an image sent no report (relaunch it:
# a silent image proves nothing about that target).
set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
PROBE="$REPO/tools/debug/workerprobe"
IMAGES=${WORKER_PROBE_IMAGES:-"clickable/amd64-ut24.04-1.x-amd64 clickable/amd64-20.04-amd64"}
FAILED=0

for img in $IMAGES; do
    echo "### $img"
    OUT=$(timeout -s KILL 240 docker run --rm --network=none --entrypoint sh \
            -v "$PROBE":/work -e QT_QUICK_BACKEND=software "$img" \
            -c 'timeout 120 qmlscene -platform offscreen /work/worker_probe_main.qml 2>&1' \
            | grep -E '^(qml: |XMLHttpRequest:)' | sed 's/^qml: //' || true)
    printf '%s\n' "$OUT"
    if printf '%s\n' "$OUT" | grep -q 'dans le worker'; then
        echo "--- rapport recu"
    else
        echo "--- AUCUN RAPPORT: aucune conclusion possible sur cette image"
        FAILED=1
    fi
    echo ""
done

exit "$FAILED"
