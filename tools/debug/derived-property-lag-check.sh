#!/bin/sh
# Est-ce qu'un gestionnaire `onXChanged` qui lit une propriete DERIVEE de X voit
# la valeur precedente ?
#
# Pourquoi cette sonde existe. `qml/pages/today/AlarmsSection.qml` reconstruit sa
# liste dans `onDayOffsetChanged`. Elle lisait pour cela une propriete
# `shownDay` calculatee a partir de `dayOffset`, et la carte du lendemain listait
# les alarmes de la veille : le gestionnaire s'execute **avant** que le moteur ne
# recalcule la liaison derivee, il lit donc le jour d'avant. Vu a l'ecran dans le
# conteneur de demo le 30 decembre (la carte « Alarms » du jeudi 31 portait
# l'eteinte-du-mardi et les deux alarmes du mercredi), et mesure ici le meme
# jour. La section calcule maintenant son jour a la volee (`dayToRead()`).
#
# Ce que la sonde garderait sans cette mesure : la regle est un fait du moteur,
# pas du bon sens. Si une image future rend la valeur fraiche, le commentaire du
# fichier n'a plus de raison d'etre — et surtout, une autre section pourrait
# revenir a la liaison derivee « puisque ga marche ». La sonde echoue donc quand
# le decalage disparait, au lieu de le laisser s'installer sans temoin.
#
#   sh tools/debug/derived-property-lag-check.sh
#   QML_PROBE_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/derived-property-lag-check.sh
#
# Pas de network, pas d'arbre de build : la sonde ne demande que QtQuick.
#
# Attendu des DEUX images maintenues :
#   scalaire=1     le gestionnaire s'execute bien apres l'ecriture (sinon ce
#                  n'est pas le decalage des liaisons qu'il mesure) ;
#   premier=30     la propriete derivee lue dans le gestionnaire rend le jour
#                  d'avant ;
#   apres=31       la meme propriete, lue juste apres, rend le bon jour ;
#   second=31      une seconde ecriture decale encore d'un cran : ce n'est pas
#                  un artefact du premier changement.
# Sortie : 0 si les quatre attentes sont rendues ; 1 sinon, y compris si une
# image n'imprime aucun rapport (une sonde muette ne prouve rien).

set -u

IMAGE=${QML_PROBE_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}

WORK=$(mktemp -d /tmp/derived-lag.XXXXXX)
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
'    id: racine' \
'    property int dayOffset: 0' \
'    readonly property var shownDay: {' \
'        var jour = new Date(2026, 11, 30)' \
'        jour.setDate(jour.getDate() + racine.dayOffset)' \
'        return jour.getDate()' \
'    }' \
'' \
'    function lire() {' \
'        return racine.shownDay' \
'    }' \
'' \
'    onDayOffsetChanged: {' \
'        if (racine.dayOffset === 1)' \
'            console.log("SONDE premier=" + racine.shownDay + " scalaire=" + racine.dayOffset)' \
'        if (racine.dayOffset === 5)' \
'            console.log("SONDE second=" + lire())' \
'    }' \
'' \
'    Component.onCompleted: {' \
'        console.log("SONDE base=" + racine.shownDay)' \
'        racine.dayOffset = 1' \
'        console.log("SONDE apres=" + racine.shownDay)' \
'        racine.dayOffset = 5' \
'        Qt.quit()' \
'    }' \
'}' > "$WORK/probe.qml"

timeout -s KILL 120 docker run --rm --network=none \
        -v "$WORK":/work -w /work \
        -e QT_QUICK_BACKEND=software "$IMAGE" \
        timeout 60 qmlscene -platform offscreen /work/probe.qml \
        > "$WORK/raw" 2>&1 || true
sed -e 's/^qml: //' "$WORK/raw" > "$WORK/lines"

echo "### $IMAGE"
cat "$WORK/lines"

FAILED=0
VERIFIEE=0

# Le controle prealable : le gestionnaire voit bien la nouvelle valeur du scalaire.
# Sans lui, un « premier=30 » ne prouverait qu'un gestionnaire plus ancien
# que l'ecriture, ce qui n'est pas la regle enoncee ici.
if grep -qx "SONDE premier=30 scalaire=1" "$WORK/lines"; then
    echo "SONDE controle scalaire frais dans le gestionnaire: PASS"
    VERIFIEE=$((VERIFIEE + 1))
else
    echo "--- ECHEC: pas de « SONDE premier=30 scalaire=1 »"
    echo "    soit le gestionnaire ne lit pas le scalaire a jour, soit la propriete"
    echo "    derivee rend deja le jour suivant: la regle du fichier n'est plus vraie"
    FAILED=1
fi

if grep -qx "SONDE base=30" "$WORK/lines"; then
    echo "SONDE jour de depart: PASS"
    VERIFIEE=$((VERIFIEE + 1))
else
    echo "--- ECHEC: la sonde n'a pas rendu son jour de depart"
    FAILED=1
fi

if grep -qx "SONDE apres=31" "$WORK/lines"; then
    echo "SONDE la meme propriete, lue hors du gestionnaire, suit l'ecriture: PASS"
    VERIFIEE=$((VERIFIEE + 1))
else
    echo "--- ECHEC: pas de « SONDE apres=31 » (la liaison derivee ne suit pas)"
    FAILED=1
fi

if grep -qx "SONDE second=31" "$WORK/lines"; then
    echo "SONDE seconde ecriture encore decalee d'un cran: PASS"
    VERIFIEE=$((VERIFIEE + 1))
else
    echo "--- ECHEC: pas de « SONDE second=31 »"
    echo "    un seul cran vu puis plus rien: le decalage n'est pas une regle stable,"
    echo "    le commentaire d'AlarmsSection.qml doit etre revu"
    FAILED=1
fi

# Une image qui n'imprime aucun rapport n'a rien mesure du tout.
if [ "$VERIFIEE" -eq 0 ]; then
    echo "--- ECHEC: aucun rapport de la sonde (image muette)"
    FAILED=1
fi

if [ "$FAILED" -ne 0 ]; then
    echo "--- le decalage n'est pas rendu tel qu'enonce: ne pas ecrire une"
    echo "    propriete derivee lue dans le gestionnaire de sa source"
    exit 1
fi

echo "OK: un gestionnaire lit la valeur precedente d'une propriete derivee"
exit 0
