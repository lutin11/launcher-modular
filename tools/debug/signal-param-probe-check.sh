#!/bin/sh
# Que voit un gestionnaire d'abonnement qui lit un nom que son signal ne
# declare pas, dans les deux images maintenues.
#
# Pourquoi une sonde et pas une relecture. qml/pages/Rss.qml branche
# « onResponseDataUpdated » sur « signal responseDataUpdated(var response,
# var id)» (qml/helpers/CachedHttpRequest.qml:10) et lisait « data » — un nom
# que ni le signal ni le fichier ne declarent. Ce que « data » devient la est
# une regle de portee du moteur QML: soit une ReferenceError (donc un journal
# d'erreur et aucun article), soit une resolution silencieuse sur une propriete
# heritee (donc un journal propre et une donnee fausse). Les deux se lisent
# dans le code, une seule est vraie, et le projet a deja vu des intuitions sur
# Qt se tromper.
#
# La sonde dit aussi si le correctif est possible dans ses deux formes: lire le
# parametre tel que declare (« id », qui est aussi le nom reserve d'un objet
# QML), ou lire un parametre renomme (« requestId »).
#
#   sh tools/debug/signal-param-probe-check.sh
#   SIGNAL_PROBE_IMAGES="clickable/amd64-20.04-amd64" sh tools/debug/...
#   SIGNAL_PROBE_DIR=/chemin/vers/un/copy/mutee sh tools/debug/...
#
# Comme les autres sondes: QT_QUICK_BACKEND=software (sans GPU, le scene graph
# abandonne avant la fin sur la plateforme offscreen), --network=none (rien ne
# sort), et aucun arbre de build necessaire.
#
# Sortie: 0 si chaque image a rendu un rapport ET que les deux noms declares y
# rendent l'objet passe a l'emission; 1 sinon — une image muette ne prouve rien,
# et un nom declare qui ne rend rien veut dire que le correctif propose ne
# fonctionnerait pas.
set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
PROBE=${SIGNAL_PROBE_DIR:-"$REPO/tools/debug/signalprobe"}
IMAGES=${SIGNAL_PROBE_IMAGES:-"clickable/amd64-ut24.04-1.x-amd64 clickable/amd64-20.04-amd64"}
FAILED=0

for img in $IMAGES; do
    echo "### $img"
    RAW=$(timeout -s KILL 240 docker run --rm --network=none --entrypoint sh \
            -v "$PROBE":/work -e QT_QUICK_BACKEND=software "$img" \
            -c 'timeout 120 qmlscene -platform offscreen /work/signal_param_probe_main.qml 2>&1' \
            || true)

    REPORT=$(printf '%s\n' "$RAW" | grep 'SONDE' || true)
    NOTES=$(printf '%s\n' "$RAW" | grep -Ei 'error|exception|is not defined' | grep -v 'SONDE' | head -5 || true)

    printf '%s\n' "$REPORT"
    if [ -n "$NOTES" ]; then
        echo "--- lignes d'erreur du moteur:"
        printf '%s\n' "$NOTES"
    fi

    if [ -z "$REPORT" ]; then
        echo "--- AUCUN RAPPORT: aucune conclusion possible sur cette image"
        FAILED=1
        echo ""
        continue
    fi

    # Les deux formes du correctif doivent rendre l'objet emis. Un nom qui ne le
    # rend pas n'est pas une nuance: le correctif ne marcherait pas sur cette
    # image, et il faut le savoir avant d'ecrire le patch.
    for nom in 'nom-declare:id' 'nom-declare:requestId'; do
        if printf '%s\n' "$REPORT" | grep "SONDE $nom " \
                | grep -q "url='http://exemple.org/flux.xml'"; then
            echo "--- $nom rend l'objet emis"
        else
            echo "--- ECHEC: $nom ne rend pas l'objet emis sur cette image"
            FAILED=1
        fi
    done
    echo ""
done

exit "$FAILED"
