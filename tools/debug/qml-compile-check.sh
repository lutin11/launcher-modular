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
#
# Exit codes: 0 everything compiles, 1 a file does not compile, 2 the probe was
# interrupted (relaunch it: a silent run is not a success).
set -e

REPO=$(cd "$(dirname "$0")/../.." && pwd)
BUILD="$REPO/build/x86_64-linux-gnu/app/install"
# Which image resolves the imports. The two maintained frameworks ship
# different Qt versions (5.12.8 on ubuntu-sdk-20.04, 5.15.13 on
# ubuntu-touch-24.04-1.x), and a module can exist on one and not the other -
# which is the whole point of running the probe twice. So the image is
# selectable, and the build tree has to come from the same framework:
#   CLICKABLE_FRAMEWORK=ubuntu-sdk-20.04 clickable build
#   QML_PROBE_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/qml-compile-check.sh
IMAGE=${QML_PROBE_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}
# Files per container. One container for the whole tree looks cheaper but is
# not: a page which blocks while loading (a worker, a model, a request started
# by its Component) then hides which file it was, and the batch never ends.
PER_BATCH=${PER_BATCH:-10}

if [ ! -d "$BUILD/qml" ]; then
    echo "pas d'arbre de build: $BUILD/qml"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build"
    exit 1
fi

WORK=$(mktemp -d /tmp/qml-compile-check.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

LIST="$WORK/list"
if [ "$#" -gt 0 ]; then
    for f in "$@"; do printf '%s\n' "$f"; done > "$LIST"
else
    (cd "$BUILD/qml" && find . -name '*.qml' ! -path './.*' -printf '%P\n' | sort) > "$LIST"
fi

TOTAL=$(wc -l < "$LIST" | tr -d ' ')
echo "verification de $TOTAL fichier(s) de QML, par lots de $PER_BATCH"

# qmlscene takes one file and refuses anything else on its command line ("x
# does not exist"), so the list of a batch cannot be passed as an argument: the
# probe is written with the list inside it, once per batch.
write_probe() {
    {
        echo 'import QtQuick 2.12'
        echo 'Item {'
        echo '    property var targets: ['
        for name in $1; do
            echo "        \"file:///src/build/x86_64-linux-gnu/app/install/qml/$name\","
        done
        echo '    ]'
        echo '    property int failures: 0'
        echo ''
        echo '    Component.onCompleted: {'
        echo '        for (var i = 0; i < targets.length; ++i) {'
        echo '            var component = Qt.createComponent(targets[i])'
        echo '            if (component.status === Component.Ready) {'
        echo '                console.log("OK    " + targets[i])'
        echo '            } else {'
        echo '                failures++'
        echo '                console.log("ERREUR " + targets[i] + " : " + component.errorString().replace(/\n/g, " | "))'
        echo '            }'
        echo '        }'
        echo '        console.log(failures + " fichier(s) ne compilant pas sur " + targets.length)'
        echo '        Qt.quit()'
        echo '    }'
        echo '}'
    } > "$WORK/probe.qml"
}

RESULT="$WORK/result"
: > "$RESULT"
# A lot that printed no summary line is not a compile failure: it says nothing
# about the QML. Keeping those notices out of $RESULT is what stops the summary
# from claiming "10 fichiers ne compilent pas" when 0 file was looked at.
INTERRUPTS="$WORK/interruptions"
: > "$INTERRUPTS"
BATCH=""
BATCH_LABEL=""
BATCH_NO=0
INTERRUPTED=0

run_batch() {
    [ -n "$BATCH" ] || return 0
    BATCH_NO=$((BATCH_NO + 1))
    write_probe "$BATCH"
    # The timeout is inside the container: qmlscene does not always honour
    # Qt.quit() on the offscreen platform, and killing only the docker client
    # would leave the container running.
    # QT_QUICK_BACKEND=software is what the other containers of tools/debug/
    # pass: offscreen has no GL to ask for, and a machine without a GPU (a CI
    # runner) is then the only place where the difference shows.
    RAW="$WORK/raw.$BATCH_NO"
    set +e
    timeout -s KILL 300 docker run --rm --network=none \
            -v "$REPO":/src -v "$WORK":/work -w /work \
            -e QT_QUICK_BACKEND=software "$IMAGE" \
            timeout 240 qmlscene \
              -I /src/build/x86_64-linux-gnu/app/install/lib/x86_64-linux-gnu \
              -platform offscreen /work/probe.qml > "$RAW" 2>&1
    RC=$?
    set -e
    OUT=$(sed 's/^qml: //' "$RAW" | grep -E "^(OK|ERREUR|[0-9]+ fichier)" || true)
    if printf '%s\n' "$OUT" | grep -qE "^[0-9]+ fichier"; then
        printf '%s\n' "$OUT" >> "$RESULT"
    else
        # Without the summary line nothing can be concluded about this batch,
        # so say what the container answered: it is the only thing that tells a
        # refused image or a killed batch (rc 124/137) apart from a QML that
        # really does not load. Dropping it is what made a red CI unreadable.
        INTERRUPTED=1
        # The return code is read here because the output can be empty: a
        # segfault inside the container prints nothing at all (measured class:
        # a scene graph refused by a machine without a GPU). The code is then
        # the only trace of what happened.
        case "$RC" in
            124|137) MEANING="lot tue par un timeout (240 s dans le conteneur, 300 s dehors)" ;;
            125) MEANING="docker n'a pas pu demarrer le conteneur (image ou montage refuse)" ;;
            126|127) MEANING="commande introuvable dans l'image (qmlscene absent?)" ;;
            139) MEANING="qmlscene a vide son core (Segmentation fault) - sans GPU, penser au backend graphique" ;;
            134) MEANING="qmlscene a interrompu le processus (SIGABRT) - « Failed to create OpenGL context » sur une machine sans GPU fait exactement cela" ;;
            *) MEANING="code retour $RC du conteneur" ;;
        esac
        {
            echo "ARRET lot $BATCH_NO sans ligne de resume (docker rc=$RC, $MEANING): $BATCH_LABEL"
            if [ -s "$RAW" ]; then
                echo "--- sortie du conteneur, 40 premieres lignes ---"
                head -40 "$RAW"
                echo "--- fin de la sortie du lot $BATCH_NO ---"
            else
                echo "(aucune sortie du conteneur: rien sur stdout ni stderr)"
            fi
        } >> "$INTERRUPTS"
    fi
    BATCH=""
    BATCH_LABEL=""
}

COUNT=0
while IFS= read -r FILE; do
    [ -n "$FILE" ] || continue
    BATCH="$BATCH $FILE"
    if [ -z "$BATCH_LABEL" ]; then BATCH_LABEL="$FILE"; else BATCH_LABEL="$BATCH_LABEL $FILE"; fi
    COUNT=$((COUNT + 1))
    if [ "$COUNT" -ge "$PER_BATCH" ]; then run_batch; COUNT=0; fi
done < "$LIST"
run_batch

sed 's|file:///src/build/x86_64-linux-gnu/app/install/qml/||' "$RESULT" | awk '
/^ERREUR / && /pragma Singleton files cannot be used/ {
    # Not a defect: QQmlComponent (Qt.createComponent) refuses a file with
    # `pragma Singleton`, and every type which uses one. The launcher loads
    # those through their module (qmldir), which this probe does not do.
    print "SKIP  " $2 " (hors portee de la sonde : QQmlComponent et pragma Singleton)"
    next
}
{ print }' > "$WORK/final"
mv "$WORK/final" "$RESULT"

cat "$RESULT"
echo "---"
echo "$(grep -c "^OK" "$RESULT") fichier(s) compilent"
echo "$(grep -c "^SKIP" "$RESULT") fichier(s) hors portee de la sonde"
echo "$(grep -c "^ERREUR" "$RESULT") fichier(s) ne compilent pas"

if [ "$INTERRUPTED" -ne 0 ]; then
    # Printed last so it is the tail of a CI log, right where one looks.
    cat "$INTERRUPTS"
fi

if grep -q "^ERREUR" "$RESULT"; then
    exit 1
fi
if [ "$INTERRUPTED" -ne 0 ]; then
    echo "sonde interrompue sur au moins un lot: a relancer (eventuellement avec PER_BATCH=1)"
    exit 2
fi
exit 0
