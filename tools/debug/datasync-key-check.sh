#!/bin/sh
# Est-ce que le moteur de synchronisation refuse une cle vide sans rien ecrire,
# et est-ce qu'une cle valide traverse toujours le moteur de bout en bout.
#
# Pourquoi cette sonde existe. La regle posee le 28 decembre (decision D11) est
# qu'une page sans uid n'a PAS de cle: les trois fabricants
# (foldersKey / tvGuideKey / tvHeadendKey dans qml/helpers/DataSync.qml)
# rendent une chaine vide, et register(), unregister() et now() refusent une cle
# vide. Ce que le code seul ne dit pas:
#
#   - une cle plate (« tvheadend: », « tvguide: ») etait construite avant, et le
#     passage periodique sous « tvheadend: » a ete OBSERVE sur l'appareil. Une
#     cle plate est un nom partage: le moteur reveille le dernier abonne, donc
#     une page sans uid aurait rafraichi la donnee d'une autre;
#   - un refus muet perdrait une demande de l'utilisateur, ce qui est une
#     desynchronisation — la consigne du mainteneur est explicite. Les deux logs
#     de refus ne sont donc pas gardes par DEBUG_MODE, et la cible « arbre »,
#     lancee sans la propriete de contexte, le prouve d'elle-meme: elle rend les
#     refus alors qu'elle n'a pas de DEBUG_MODE.
#
# La cible mutante (DEBUG_MODE remplace par false, mutation mecanique) sert a
# autre chose: prouver que la garde n'a rien casse. Sans elle, « if (DEBUG_MODE) »
# leve au milieu de register() — une ReferenceError deja mesuree, voir
# tools/debug/rss-model-guard-check.sh pour la meme raison — et le chemin d'une
# souscription valide (inscription, drapeau forced, horodatage de la reponse,
# desinscription) serait inatteignable. Une sonde qui ne verifierait que les refus
# laisserait passer un moteur qui refuse tout.
#
#   sh tools/debug/datasync-key-check.sh
#   DATASYNC_KEY_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/...
#   DATASYNC_KEY_BUILD=/chemin/vers/un/arbre/mute sh tools/debug/...
#
# Un arbre de build est nécessaire, du même framework que l'image:
#   CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64
#
# Sortie: 0 si chaque cible a rendu son rapport et que chaque attente est
# respectee; 1 sinon. Une image muette ne prouve rien.

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
BUILD=${DATASYNC_KEY_BUILD:-"$REPO/build/x86_64-linux-gnu/app/install/qml"}
IMAGE=${DATASYNC_KEY_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}
MAIN="$REPO/tools/debug/datasyncprobe/datasync_key_probe_main.qml"

if [ ! -f "$BUILD/helpers/DataSync.qml" ]; then
    echo "pas d'arbre de build: $BUILD/helpers/DataSync.qml"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64"
    exit 1
fi
if [ ! -f "$MAIN" ]; then
    echo "sonde absente: $MAIN"
    exit 1
fi

WORK=$(mktemp -d /tmp/datasync-key.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

# La sonde instancie « Engine », donc une copie de DataSync.qml portee a cote
# d'elle: le repertoire principal de qmlscene est importe implicitement. C'est
# bien le fichier que le build livre qui est juge, pas une reecriture.
for cible in arbre mutant; do
    mkdir -p "$WORK/$cible"
    cp "$MAIN" "$WORK/$cible/main.qml"
    if [ "$cible" = "arbre" ]; then
        cp "$BUILD/helpers/DataSync.qml" "$WORK/$cible/Engine.qml"
    else
        sed 's/\bDEBUG_MODE\b/false/g' "$BUILD/helpers/DataSync.qml" \
            > "$WORK/$cible/Engine.qml"
    fi
done

echo "### $IMAGE"
echo "### arbre: $BUILD"

FAILED=0
REPORT=""
for cible in arbre mutant; do
    OUT=$(timeout -s KILL 300 docker run --rm --network=none \
            -v "$WORK/$cible":/work -w /work \
            -e QT_QUICK_BACKEND=software "$IMAGE" \
            timeout 240 qmlscene -platform offscreen /work/main.qml 2>&1 \
            | sed -e 's/^qml: //' -e "s/^SONDE /SONDE $cible /" \
            | grep -E '^(SONDE|.*Error|.*error|.*refuse|.*ignore)' || true)
    REPORT="$REPORT
$OUT"
    if ! printf '%s\n' "$OUT" | grep -q "^SONDE $cible "; then
        echo "--- AUCUN RAPPORT pour $cible: aucune conclusion possible"
        echo "    une Engine.qml qui ne charge pas produit exactement cela."
        FAILED=1
    fi
    printf '%s\n' "$OUT" | head -24
done

printf '%s\n' "$REPORT" > /tmp/datasync-key-report.txt

# Ce qui doit etre vrai dans les DEUX cibles: les fabricants, et le fait qu'une
# cle vide ne cree rien nulle part.
for cible in arbre mutant; do
    for attente in "stub-appelable:function" \
                   "cle-dossiers-uid:nextcloud-folders:abc" \
                   "cle-guide-uid:tvguide:abc" \
                   "cle-tete-uid:tvheadend:abc" \
                   "cle-dossiers-vide:''" \
                   "cle-guide-vide:''" \
                   "cle-tete-vide:''" \
                   "cle-guide-indefini:''" \
                   "register-vide-cles:0" \
                   "register-vide-abonnes:absent" \
                   "now-vide-busy:false" \
                   "now-vide-running:''" \
                   "now-vide-file:0" \
                   "unregister-vide-cles:0" \
                   "age-vide:-1" \
                   "activite-vide:none" \
                   "erreur-vide:''" \
                   "handler-syncKey-vide:true" \
                   "handler-key-fraiche:tvheadend:abc" \
                   "binding-apres:tvheadend:abc"; do
        if ! printf '%s\n' "$REPORT" | grep -q "^SONDE $cible $attente\$"; then
            echo "--- ECHEC: $cible ne rend pas « $attente »"
            FAILED=1
        fi
    done
    # Un refus muet serait une demande perdue. Les logs ne sont pas gardes par
    # DEBUG_MODE: ils doivent donc passer aussi sur la cible « arbre ».
    for log in "enregistrement refuse, cle vide" "rafraichissement ignore, cle vide"; do
        if ! printf '%s\n' "$REPORT" | grep -q "$log"; then
            echo "--- ECHEC: aucun log « $log » (une cle vide refusee sans le dire"
            echo "    perd la demande de l'utilisateur: desynchronisation)"
            FAILED=1
        fi
    done
done

# Seul le mutant doit rendre le chemin valide complet: sans DEBUG_MODE neutre,
# register() leve avant la fin (constate), et rien de ce bloc n'est atteignable.
for attente in "register-valide-cles:1" \
               "cle-plate-absente:oui" \
               "now-valide:force" \
               "reponse-horodatee:horodate" \
               "reponse-erreur:''" \
               "desabonnement:0"; do
    if ! printf '%s\n' "$REPORT" | grep -q "^SONDE mutant $attente\$"; then
        echo "--- ECHEC: le mutant ne rend pas « $attente »"
        echo "    (chemin d'une souscription valide: inscription, drapeau forced,"
        echo "     horodatage de la reponse, desinscription)"
        FAILED=1
    fi
done

if [ "$FAILED" -eq 0 ]; then
    echo "--- rapport conforme: aucune cle vide acceptee, refus dit dans les deux"
    echo "    cibles, et une cle valide toujours servie de bout en bout"
fi
exit "$FAILED"
