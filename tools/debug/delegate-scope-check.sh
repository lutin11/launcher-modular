#!/bin/sh
# Un nom cru lu dans un delegate atteint-il l'item ou le Repeater est pose ?
#
# Pourquoi cette sonde existe. Le 30 decembre, la ligne Home/Back de la page Kodi
# ecrivait `width: (systemRow.width - spacing) / 2` dans le delegate : le mot
# `spacing` seul designe l'ecartement de la Row, et **un delegate ne voit pas les
# proprietes de l'item qui le contient** — seulement les siennes, celles du racine
# du composant et les ids. Les deux mesures ci-dessous, dans les DEUX images
# maintenues : la liaison imprime une fois « ReferenceError: spacing is not
# defined », rend **0**, et les deux touches se retrouvent en x = 0 lune sur
# lautre. C'est ce que le mainteneur a vu a son test : « les boutons Home et
# Retour sont supperposes ». Le fichier ne compilait pas mal, la sonde de
# compilation passait vert, et un seul message de log noye dans ceux du demarrage.
#
# La regle ne se devine pas : `width`, `height`, `x` se lisent bien sans
# qualificatif dans un delegate (ce sont les siennes), `spacing` non. Ecrire
# `monItem.spacing` coute six caracteres et leve le doute sur toute la ligne.
#
#   sh tools/debug/delegate-scope-check.sh
#   QML_PROBE_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/delegate-scope-check.sh
#
# Pas de network, pas d'arbre de build : la moitie runtime ne demande que QtQuick.
#
# Deux moities, deux sorties :
#   RUNTIME  attendu des deux images : `nu=0`, `qualifie=95`, et la ligne
#            ReferenceError presente. Si une image future rendait `nu=95`, la
#            regle nevaut plus et les commentaires ecrits dans `qml/pages/Kodi.qml`
#            devraient etre retires — la sonde echoue donc dans ce cas, au lieu
#            de laisser un doute sinstaller.
#   STATIQUE refus de tout mot 'spacing' lu cru dans une zone de delegate du depot
#            (`Repeater {` ou `delegate:`), avec son controle ecrit par la sonde :
#            un fichier qui doit etre refuse, un qui doit passer.
# Sortie : 0 si les deux moities passent ; 1 sinon, y compris si une image
# nimprime aucun rapport (une sonde muette ne prouve rien).

set -u

IMAGE=${QML_PROBE_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}
REPO=$(cd "$(dirname "$0")/../.." && pwd)

WORK=$(mktemp -d /tmp/delegate-scope.XXXXXX)
if [ -n "${KEEP:-}" ]; then
    echo "### dossier garde: $WORK"
else
    trap 'rm -rf "$WORK"' EXIT
fi

# printf et jamais echo : echo n'est pas une commande unique (bash imprime
# « \n », dash un vrai retour a la ligne — l'accident du run CI 52612960897).
printf '%s\n' \
'import QtQuick 2.12' \
'' \
'Item {' \
'    width: 300' \
'    height: 200' \
'    visible: true' \
'' \
'    Row {' \
'        id: row' \
'        width: 200' \
'        spacing: 10' \
'' \
'        Repeater {' \
'            model: [{ n: "nu" }, { n: "qualifie" }]' \
'            Rectangle {' \
'                id: cell' \
'                width: modelData.n === "nu" ? (row.width - spacing) / 2' \
'                                              : (row.width - row.spacing) / 2' \
'                height: 20' \
'                color: "red"' \
'                Component.onCompleted: Qt.callLater(report)' \
'                function report() {' \
'                    console.log("SONDE " + modelData.n + "=" + width + " x=" + x)' \
'                    if (modelData.n === "qualifie")' \
'                        Qt.quit()' \
'                }' \
'            }' \
'        }' \
'    }' \
'}' > "$WORK/probe.qml"

set +e
RAW="$WORK/raw"
timeout -s KILL 300 docker run --rm --network=none \
        -v "$WORK":/work -w /work \
        -e QT_QUICK_BACKEND=software "$IMAGE" \
        timeout 120 qmlscene -platform offscreen /work/probe.qml > "$RAW" 2>&1
DOCKER_RC=$?
set -e

echo "=== RUNTIME ($IMAGE)"
# Les lignes `console.log` de qmlscene arrivent prefixes de « qml: » (runbook
# desktop, depot toolKit, docs/DEBUG_README.md §6.1bis) : les attentes sont
# testees sur le rapport debarrasse du prefixe, ancre
# compris — « SONDE nu=0 » doit designer le debut de la ligne, sinon un rapport
# manquant se confondrait avec un rapport deforme.
sed -n 's/^qml: //p' "$RAW" > "$WORK/report"
grep -E '^SONDE' "$WORK/report" || echo "(aucun rapport de la sonde)"

RUNTIME_FAIL=""
if [ "$DOCKER_RC" -ne 0 ] && ! grep -q '^SONDE' "$WORK/report"; then
    RUNTIME_FAIL="conteneur en sortie $DOCKER_RC et aucun rapport"
fi
if ! grep -q '^SONDE nu=0' "$WORK/report"; then
    if grep -q '^SONDE nu=' "$WORK/report"; then
        RUNTIME_FAIL="le nom cru ne rend plus 0 : la regle a change d image en image, revoir les commentaires de qml/pages/Kodi.qml"
    else
        RUNTIME_FAIL="aucun rapport nu"
    fi
fi
if ! grep -q '^SONDE qualifie=95' "$WORK/report"; then
    RUNTIME_FAIL="$RUNTIME_FAIL ; le nom qualifie ne rend pas 95 : le harnais lui-meme est faux (Row pas disposee, image refusee)"
fi
if ! grep -q 'ReferenceError: spacing is not defined' "$RAW"; then
    RUNTIME_FAIL="$RUNTIME_FAIL ; la ligne ReferenceError attendue est absente : la sonde ne montre plus le message que le fichier imprime"
fi
[ -n "$RUNTIME_FAIL" ] && echo "ECHEC runtime: $RUNTIME_FAIL"

# --- Moitie statique : le depot, lu sans Docker. -------------------------------
# Un mot spacing lu cru est legitime sur l'item qui le declare (le cellWidth du
# pave Kodi l'ecrit bien dans le Grid). Il ne l'etait pas dans un delegate. La zone
# commence a `Repeater {` ou `delegate:` et finit a la accolade qui la referme ;
# les commentaires sont retires, et une déclaration `spacing:` ne compte pas.
SCAN='
{
    line = $0
    c = index(line, "//")
    if (c > 0) line = substr(line, 1, c - 1)
    if (mode == 0 && line ~ /(^|[^[:alnum:]_])(Repeater|delegate)[[:space:]]*[:{]/) {
        mode = 1
        depth = 0
    }
    if (mode == 1) {
        o = gsub(/\{/, "{", line)
        k = gsub(/\}/, "}", line)
        if (depth >= 1 && line ~ /[^./[:alnum:]_]spacing[^:=[:alnum:]_]/)
            printf "%s:%d: %s\n", FILENAME, FNR, $0
        depth = depth + o - k
        if (depth <= 0) { mode = 0; depth = 0 }
    }
}'

STAT_FAIL=""
echo "=== STATIQUE (depot, zone de delegate)"
HITS=$(find "$REPO/qml" -name '*.qml' -print0 | xargs -0 awk "$SCAN")
if [ -n "$HITS" ]; then
    echo "$HITS"
    echo "ECHEC statique: un mot 'spacing' lu cru dans un delegate (lire avec un id)"
    STAT_FAIL="oui"
fi

# Controles : la sonde doit savoir refuser et savoir laisser tranquille.
printf '%s\n' \
'import QtQuick 2.12' \
'Item {' \
'    Row {' \
'        id: ligne' \
'        spacing: 8' \
'        Repeater {' \
'            model: [1, 2]' \
'            Rectangle { width: (ligne.width - spacing) / 2; height: 8 }' \
'        }' \
'    }' \
'}' > "$WORK/controle-refuse.qml"
printf '%s\n' \
'import QtQuick 2.12' \
'Item {' \
'    Grid {' \
'        id: pave' \
'        columns: 3' \
'        spacing: 4' \
'        readonly property real cellWidth: (width - (columns - 1) * spacing) / columns' \
'    }' \
'}' > "$WORK/controle-ok.qml"

if awk "$SCAN" "$WORK/controle-refuse.qml" | grep -q 'controle-refuse.qml:8'; then
    echo "controle ok   : le fichier a refus est bien refuse"
else
    STAT_FAIL="oui"
    RUNTIME_FAIL="$RUNTIME_FAIL ; controle perdu : un delegate qui lit 'spacing' cru passe"
    echo "ECHEC controle: un delegate qui lit spacing cru passe inapercu"
fi
if awk "$SCAN" "$WORK/controle-ok.qml" | grep -q 'controle-ok.qml'; then
    STAT_FAIL="oui"
    RUNTIME_FAIL="$RUNTIME_FAIL ; faux positif : le controle Grid/cellWidth est refuse"
    echo "ECHEC controle: le controle Grid est refuse alors que la lecture est legitime"
else
    echo "controle ok   : la lecture legitime (Grid qui declare son spacing) passe"
fi

echo "---"
if [ -n "$RUNTIME_FAIL" ] || [ -n "$STAT_FAIL" ]; then
    echo "ECHEC"
    exit 1
fi
echo "les deux moities passent"
