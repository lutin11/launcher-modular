#!/bin/sh
# Est-ce que qml/components/FolderSearch.qml garde le comportement des trois
# pages (Fichiers, Musique, Videos) sans balayer le disque quand la page
# s'ouvre ?
#
# Pourquoi cette sonde existe. La tache 3.4 factorise le triplet «
# FolderListModel + copie du modele + debounce 200 ms » en un composant
# partage, utilise :
#   - en mode eager par Music.qml et Videos.qml (un FolderListModel liste le
#     dossier courant ET parcourt l'arbre au chargement de la page, comme
#     avant) ;
#   - en mode lazy par Folders.qml: un FolderListModel liste, un SECOND ne
#     doit etre cree qu'a la premiere recherche non vide.
#
# Ce que le code seul ne dit pas: un FolderListModel SANS folder charge le
# repertoire courant du processus et passe son status a Ready. L'ancien
# searchIndexModel de Folders.qml etait dans ce cas au chargement de la page,
# et son onStatusChanged lancait parseForder() aussitot: le correctif T36
# (retrait de startSearchIndex de Component.onCompleted) n'avait pas rendu
# l'index paresseux pour autant. Le composant cree le modele d'index dans un
# Loader inactif, active seulement par startSearchIndex().
#
# La sonde juge les deux modes sur une arborescence fixes (root, sub, deep,
# other, empty, outside) et verifie aussi que le mutant ou le Loader d'index
# est actif des le chargement est REFUSE (echec attendu sur l'etat paresseux):
# une sonde qui ne verrait jamais ce defaut ne prouverait rien.
#
#   sh tools/debug/folder-search-check.sh
#   FOLDER_SEARCH_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/...
#   FOLDER_SEARCH_BUILD=/chemin/vers/qml/components/FolderSearch.qml \
#       sh tools/debug/...
#
# Par defaut la sonde lit le fichier livre par le build:
#   CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64
# Le fichier n'importe que QtQuick 2.12 et Qt.labs.folderlistmodel 2.12.
#
# Sortie: 0 si la cible reelle a rendu toutes ses verifications en PASS et si
# le mutant echoue sur « lazy-idle-index-empty »; 1 sinon. Une cible muette ne
# prouve rien.

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=${FOLDER_SEARCH_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}
SOURCE=${FOLDER_SEARCH_BUILD:-"$REPO/build/x86_64-linux-gnu/app/install/qml/components/FolderSearch.qml"}
MAIN="$REPO/tools/debug/foldersearchprobe/main.qml"

if [ ! -f "$SOURCE" ]; then
    echo "pas de fichier livre: $SOURCE"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64"
    exit 1
fi
if [ ! -f "$MAIN" ]; then
    echo "sonde absente: $MAIN"
    exit 1
fi

WORK=$(mktemp -d /tmp/folder-search.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

# Fixtures: meme arborescence que celle documentee en tete de main.qml.
mkdir -p "$WORK/fixtures/root/sub/deep" "$WORK/fixtures/root/other" \
         "$WORK/fixtures/root/empty" "$WORK/fixtures/outside"
: > "$WORK/fixtures/root/a.mp3"
: > "$WORK/fixtures/root/b.txt"
: > "$WORK/fixtures/root/sub/c.mp3"
: > "$WORK/fixtures/root/sub/d.txt"
: > "$WORK/fixtures/root/sub/deep/e.mp3"
: > "$WORK/fixtures/root/sub/deep/f.txt"
: > "$WORK/fixtures/root/other/g.mp3"
: > "$WORK/fixtures/outside/z.mp3"

for cible in arbre mutant absent; do
    mkdir -p "$WORK/$cible"
    cp "$MAIN" "$WORK/$cible/main.qml"
done
cp "$SOURCE" "$WORK/arbre/FolderSearch.qml"
sed 's/active: false/active: true/' "$SOURCE" > "$WORK/mutant/FolderSearch.qml"
if cmp -s "$SOURCE" "$WORK/mutant/FolderSearch.qml"; then
    echo "mutation introuvable: active: false dans $SOURCE"
    exit 1
fi
# Mutant "absent": les deux gardes rootAvailable qui empechent de lire le
# repertoire de travail du processus quand la racine configuree n'existe pas.
perl -0pe 's/\n            if \(!search\.rootAvailable\)\n                return//; s/function parseForder\(\) \{\n        if \(!rootAvailable\)\n            return\n/function parseForder() {\n/' "$SOURCE" > "$WORK/absent/FolderSearch.qml"
if cmp -s "$SOURCE" "$WORK/absent/FolderSearch.qml"; then
    echo "mutation introuvable: gardes rootAvailable dans $SOURCE"
    exit 1
fi

echo "### $IMAGE"
echo "### source: $SOURCE"

FAILED=0
run_target() {
    local cible=$1
    local out
    out=$(timeout -s KILL 120 docker run --rm --network=none \
            -v "$WORK":/work -w /work \
            -e QT_QUICK_BACKEND=software "$IMAGE" \
            timeout 90 qmlscene -platform offscreen "/work/$cible/main.qml" 2>&1 \
            | sed -e 's/^qml: //' -e "s/^/SONDE $cible /" \
            | grep -E "^SONDE $cible (CHECK|SUMMARY|Error|TypeError)" || true)
    printf '%s\n' "$out"
    printf '%s\n' "$out" > "$WORK/$cible.out"
}

run_target arbre
run_target mutant
run_target absent

# Cible reelle: chaque verification doit PASS et le resume doit compter
# 0 echec sur le nombre attendu de controles.
EXPECTED=59
if ! grep -q "^SONDE arbre SUMMARY checks=$EXPECTED failures=0\$" "$WORK/arbre.out"; then
    echo "--- ECHEC: la cible arbre n'a pas rendu checks=$EXPECTED failures=0"
    FAILED=1
fi
if grep -q "^SONDE arbre CHECK .* FAIL" "$WORK/arbre.out"; then
    echo "--- ECHEC: au moins une verification echoue sur l'arbre"
    FAILED=1
fi

# Mutant (index cree des le chargement): il DOIT echouer sur l'etat paresseux,
# sinon la sonde ne mesure pas ce qu'elle pretend garder.
if ! grep -q "^SONDE mutant CHECK lazy-idle-index-empty FAIL" "$WORK/mutant.out"; then
    echo "--- ECHEC: le mutant (index actif au chargement) n'est pas refuse"
    FAILED=1
fi
if ! grep -q "^SONDE mutant SUMMARY checks=$EXPECTED failures=[1-9]" "$WORK/mutant.out"; then
    echo "--- ECHEC: resume du mutant absent ou sans echec"
    FAILED=1
fi
# Mutant "absent" (gardes rootAvailable retirees): il DOIT lire le repertoire
# de travail du processus et etre refuse sur l'index de la racine absente.
if ! grep -q "^SONDE absent CHECK missing-root-index-empty FAIL" "$WORK/absent.out"; then
    echo "--- ECHEC: le mutant sans garde rootAvailable n'est pas refuse"
    FAILED=1
fi
if ! grep -q "^SONDE absent SUMMARY checks=$EXPECTED failures=[1-9]" "$WORK/absent.out"; then
    echo "--- ECHEC: resume du mutant absent absent ou sans echec"
    FAILED=1
fi

if [ "$FAILED" -eq 0 ]; then
    echo "--- rapport conforme: $EXPECTED controles PASS en mode reel, mutants refuses"
fi
exit "$FAILED"
