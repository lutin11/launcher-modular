#!/bin/sh
# Compile the QML of the built app, outside the running launcher.
#
# A page settings file that does not compile is not reported by the CI (it only
# compiles C++), nor by qmllint (it does not resolve the app imports): the only
# visible symptom inside the launcher is the gear answering "No configuration",
# because Main.qml.pageHasSettings() sees Component.Error and says nothing else.
#
#   sh tools/debug/qml-compile-check.sh                 # the whole qml/ tree
#   sh tools/debug/qml-compile-check.sh pages/rss/Settings.qml
#
# The build tree must exist (run "clickable desktop" or "clickable build" once).
# The check runs in the clickable Docker image, so it uses the same Qt 5.15 as
# the application; no network.
set -e

REPO=$(cd "$(dirname "$0")/../.." && pwd)
BUILD="$REPO/build/x86_64-linux-gnu/app/install"
IMAGE=clickable/amd64-ut24.04-1.x-amd64

if [ ! -d "$BUILD/qml" ]; then
    echo "pas d'arbre de build: $BUILD/qml"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build"
    exit 1
fi

# Written under /work, mounted read-write; the probe itself is regenerated.
PROBE_DIR=$(mktemp -d /tmp/qml-compile-check.XXXXXX)
cat > "$PROBE_DIR/probe.qml" <<'EOF'
import QtQuick 2.12
Item {
    // qmlscene exposes the arguments after the file name as the "arguments"
    // context property; one comma separated argument here.
    property var targets: (typeof arguments !== "undefined" && arguments.length > 0)
                          ? String(arguments[0]).split(",") : []
    property int failures: 0

    Component.onCompleted: {
        if (targets.length === 0) {
            console.log("aucun fichier a verifier")
            Qt.quit()
            return
        }
        for (var i = 0; i < targets.length; ++i) {
            var component = Qt.createComponent("file:///src/build/x86_64-linux-gnu/app/install/qml/" + targets[i])
            if (component.status === Component.Ready) {
                console.log("OK    " + targets[i])
            } else {
                failures++
                console.log("ERREUR " + targets[i] + " : " + component.errorString().replace(/\n/g, " | "))
            }
        }
        console.log(failures + " fichier(s) ne compilant pas")
        Qt.quit()
    }
}
EOF

if [ "$#" -gt 0 ]; then
    TARGETS=$(printf '%s,' "$@")
else
    TARGETS=$(cd "$BUILD/qml" && find . -name '*.qml' ! -path './.*' -printf '%P,' | sed 's/,$//')
fi

trap 'rm -rf "$PROBE_DIR"' EXIT

OUTPUT=$(docker run --rm --network=none -v "$REPO":/src -v "$PROBE_DIR":/work -w /work "$IMAGE" \
    qmlscene -I /src/build/x86_64-linux-gnu/app/install/lib/x86_64-linux-gnu \
             -platform offscreen /work/probe.qml "$TARGETS" 2>&1 \
    | grep -E "^(OK|ERREUR|aucun|[0-9]+ fichier)" || true)

printf '%s\n' "$OUTPUT"

if printf '%s\n' "$OUTPUT" | grep -q "^ERREUR"; then
    exit 1
fi
exit 0
