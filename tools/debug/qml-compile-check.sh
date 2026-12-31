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
# The first lot is always a control lot the script writes itself (one file that
# must load, one that must refuse): a broken probe generator would otherwise
# report nothing at all. Generation is done with printf, never echo, and
# tools/debug/probe-generation-check.sh checks it is the same under every shell.
#
# The build tree must exist (run "clickable desktop" or "clickable build" once).
# The check runs in the clickable Docker image, so it uses the same Qt 5.15 as
# the application; no network.
#
# Exit codes: 0 everything compiles, 1 a file does not compile, 2 the probe was
# interrupted or its own control lot is wrong (relaunch it: a silent run is not
# a success).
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

WORK=$(mktemp -d /tmp/qml-compile-check.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

# Where a target is read inside the container, and the URL the probe prints back.
SRC_PREFIX="file:///src/build/x86_64-linux-gnu/app/install/qml"

# qmlscene takes one file and refuses anything else on its command line ("x
# does not exist"), so the list of a batch cannot be passed as an argument: the
# probe is written with the list inside it, once per batch.
#
# Generating that file is the only place in this script where the shell has a
# meaning, so every line goes through printf '%s\n', never echo: echo is not one
# command. Under bash it prints « \n » as two characters, under dash (what a
# GitHub Actions runner calls /bin/sh) it prints a real line break - which cut
# the regex of the error message in half, so the generated probe itself stopped
# being valid QML and EVERY batch died (« probe.qml:24 Unterminated regular
# expression literal », CI run 52612960897, reproduced the same evening here
# with « dash tools/debug/qml-compile-check.sh »). Keep printf: that is what
# tools/debug/probe-generation-check.sh now checks, lot by lot.
#
# $1: the target URLs, separated by spaces.
write_probe() {
    {
        printf '%s\n' \
            'import QtQuick 2.12' \
            'Item {' \
            '    property var targets: ['
        for url in $1; do
            printf '        "%s",\n' "$url"
        done
        printf '%s\n' \
            '    ]' \
            '    property int failures: 0' \
            '' \
            '    Component.onCompleted: {' \
            '        for (var i = 0; i < targets.length; ++i) {' \
            '            var component = Qt.createComponent(targets[i])' \
            '            if (component.status === Component.Ready) {' \
            '                console.log("OK    " + targets[i])' \
            '            } else {' \
            '                failures++' \
            '                console.log("ERREUR " + targets[i] + " : " + component.errorString().replace(/\n/g, " | "))' \
            '            }' \
            '        }' \
            '        console.log(failures + " fichier(s) ne compilant pas sur " + targets.length)' \
            '        Qt.quit()' \
            '    }' \
            '}'
    } > "$WORK/probe.qml"
}

# PROBE_DUMP=1 writes a witness probe and prints it, without Docker: it is what
# tools/debug/probe-generation-check.sh runs under every shell of the machine,
# to compare the bytes.
if [ -n "${PROBE_DUMP:-}" ]; then
    write_probe "${PROBE_TARGET_URL:-$SRC_PREFIX/Main.qml}"
    cat "$WORK/probe.qml"
    exit 0
fi

if [ ! -d "$BUILD/qml" ]; then
    echo "pas d'arbre de build: $BUILD/qml"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build"
    exit 1
fi

LIST="$WORK/list"
NOT_QML="$WORK/not-qml"
: > "$LIST"
: > "$NOT_QML"
if [ "$#" -gt 0 ]; then
    # A .js given on the command line is not a QML file: QQmlComponent reads it as
    # QML and answers « Expected token `numeric literal' », which reads like a defect
    # in the file (hit twice on 2026-12-30, on KodiConfig.js and TodayRules.js). It is
    # out of scope, like a singleton: it is checked by `node --check` or the harness
    # tools/tests/run.mjs, not here.
    for f in "$@"; do
        case "$f" in
            *.qml) printf '%s\n' "$f" >> "$LIST" ;;
            *) printf '%s\n' "$f" >> "$NOT_QML" ;;
        esac
    done
else
    (cd "$BUILD/qml" && find . -name '*.qml' ! -path './.*' -printf '%P\n' | sort) > "$LIST"
fi

TOTAL=$(wc -l < "$LIST" | tr -d ' ')
echo "verification de $TOTAL fichier(s) de QML, par lots de $PER_BATCH"
if [ -s "$NOT_QML" ]; then
    echo "ignore(s) - la sonde charge du QML, pas du JavaScript :"
    sed 's/^/  /' "$NOT_QML"
fi

# Runs the generated probe: one container per call, so a batch that blocks (a
# worker, a model, a request started by a Component) hides only its own files
# instead of never ending. The timeout is inside the container because qmlscene
# does not always honour Qt.quit() on the offscreen platform, and killing only
# the docker client would leave the container running. QT_QUICK_BACKEND=software
# is what the other containers of tools/debug/ pass: offscreen has no GL to ask
# for, and a machine without a GPU (a CI runner) is the only place where the
# difference shows. Sets RC; $1 is where the raw output is kept.
run_probe_container() {
    set +e
    timeout -s KILL 300 docker run --rm --network=none \
            -v "$REPO":/src -v "$WORK":/work -w /work \
            -e QT_QUICK_BACKEND=software "$IMAGE" \
            timeout 240 qmlscene \
              -I /src/build/x86_64-linux-gnu/app/install/lib/x86_64-linux-gnu \
              -platform offscreen /work/probe.qml > "$1" 2>&1
    RC=$?
    set -e
}

# --- The probe checks itself before saying anything about the application. ---
# A badly generated probe does not fail one file: it prevents looking at
# anything, which is exactly what made the CI red without naming the cause on
# 29 December. So the first lot has a result known in advance and written here:
# one file that must load, one that must refuse. The second one also forces the
# error branch to print its message - the very line dash was breaking. A gap
# here is a defect of the probe, so the generated file is printed as written.
printf '%s\n' 'import QtQuick 2.12' 'Item { }' > "$WORK/controle-ok.qml"
printf '%s\n' 'Item { ceci nest pas du qml }' > "$WORK/controle-bad.qml"
write_probe "file:///work/controle-ok.qml file:///work/controle-bad.qml"
CONTROL="$WORK/controle.raw"
run_probe_container "$CONTROL"
if ! grep -q "OK    file:///work/controle-ok.qml" "$CONTROL" \
   || ! grep -q "ERREUR file:///work/controle-bad.qml" "$CONTROL" \
   || ! grep -q "ne compilant pas sur 2" "$CONTROL"; then
    echo "ARRET : la sonde elle-meme est hors d'etat (le lot de controle est faux)"
    echo "(docker rc=$RC) Le probe genere etait, tel qu'ecrit :"
    sed 's/^/  /' "$WORK/probe.qml"
    echo "--- sortie du conteneur, 40 premieres lignes ---"
    head -40 "$CONTROL"
    echo "--- fin ---"
    echo "Le defaut est dans write_probe() de $0, pas dans le QML de l'application."
    exit 2
fi

RESULT="$WORK/result"
: > "$RESULT"
# The ignored arguments are counted as out of scope, so the summary says what was
# not looked at instead of leaving it unmentioned.
while IFS= read -r name; do
    printf 'SKIP  %s (hors portee : un .js ne se charge pas par QQmlComponent, voir node --check)\n' "$name"
done < "$NOT_QML" >> "$RESULT"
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
    URLS=""
    for name in $BATCH; do
        URLS="$URLS $SRC_PREFIX/$name"
    done
    write_probe "$URLS"
    RAW="$WORK/raw.$BATCH_NO"
    run_probe_container "$RAW"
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

sed "s|$SRC_PREFIX/||" "$RESULT" | awk '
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
