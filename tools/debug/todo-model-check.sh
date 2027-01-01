#!/bin/sh
# Est-ce que TodoModel.update() met vraiment a jour la ligne et le modele
# miroir, et refuse une entree vide ou un index hors modele ?
#
# Pourquoi cette sonde existe: TodoModel.update() construisait ses parametres
# SQL avec un nom `todo` inexistant dans sa portee (docs/KNOWN_ISSUES.md §4.11).
# Le harnais Node ne peut pas ouvrir QtQuick.LocalStorage et la CI ne compile
# que le C++: seule une sonde qmlscene dans l'image Clickable atteint le
# singleton. Le meme fichier est teste avec DEBUG_MODE remplace par false
# (mutation mecanique) pour que save() et update() aillent jusqu'au bout sans
# la propriete de contexte fournie par le C++.
#
#   sh tools/debug/todo-model-check.sh
#   TODO_MODEL_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/todo-model-check.sh
#   TODO_MODEL_BUILD=/chemin/vers/un/arbre/mute sh tools/debug/todo-model-check.sh
#
# Un arbre de build est necessaire, du meme framework que l'image:
#   CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64
#
# Sortie: 0 si le rapport est conforme, 1 sinon.

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
BUILD=${TODO_MODEL_BUILD:-"$REPO/build/x86_64-linux-gnu/app/install/qml"}
IMAGE=${TODO_MODEL_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}

if [ ! -f "$BUILD/pages/todo/TodoModel.qml" ]; then
    echo "pas d'arbre de build: $BUILD/pages/todo/TodoModel.qml"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64"
    exit 1
fi

WORK=$(mktemp -d /tmp/todo-model-check.XXXXXX)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/pages/todo"
printf 'singleton TodoModel 1.0 TodoModel.qml\n' > "$WORK/pages/todo/qmldir"
sed 's/\bDEBUG_MODE\b/false/g' "$BUILD/pages/todo/TodoModel.qml" \
    > "$WORK/pages/todo/TodoModel.qml"

cat > "$WORK/probe.qml" <<'EOF'
import QtQuick 2.12
import "pages/todo"

Item {
    id: racine
    width: 10
    height: 10

    function rendu(nom, appel) {
        try {
            console.log("SONDE " + nom + ":" + appel())
        } catch (e) {
            console.log("SONDE " + nom + ":LEVEE " + e)
        }
    }

    Component.onCompleted: {
        rendu("dbInit", function() { TodoModel.dbInit(); return "fait" })
        rendu("save", function() {
            TodoModel.save("Premiere")
            return TodoModel.itemModel.count + ":" + TodoModel.itemModel.get(0).name
        })
        rendu("update-vide", function() { return TodoModel.update(0, "   ") })
        rendu("update-vide-modele", function() { return TodoModel.itemModel.get(0).name })
        rendu("update-valide", function() { return TodoModel.update(0, "Deuxieme") })
        rendu("update-valide-modele", function() { return TodoModel.itemModel.get(0).name })
        rendu("update-index-invalide", function() { return TodoModel.update(9, "Ailleurs") })
        rendu("build-apres-update", function() {
            TodoModel.buildModel()
            return TodoModel.itemModel.count + ":" + TodoModel.itemModel.get(0).name
        })
        Qt.quit()
    }
}
EOF

echo "### $IMAGE"
echo "### arbre: $BUILD"
OUT=$(timeout -s KILL 300 docker run --rm --network=none \
        -v "$WORK":/work -w /work \
        -e QT_QUICK_BACKEND=software "$IMAGE" \
        timeout 240 qmlscene -platform offscreen /work/probe.qml 2>&1 \
        | sed 's/^qml: //' | grep -E '^(SONDE|.*Error|.*error)' || true)
printf '%s\n' "$OUT"

if ! printf '%s\n' "$OUT" | grep -q '^SONDE '; then
    echo "--- AUCUN RAPPORT: aucune conclusion possible sur cette image"
    exit 1
fi

FAILED=0
if printf '%s\n' "$OUT" | grep -q ':LEVEE'; then
    echo "--- ECHEC: un appel du singleton a leve"
    FAILED=1
fi
for attente in "dbInit:fait" \
               "save:1:Premiere" \
               "update-vide:false" \
               "update-vide-modele:Premiere" \
               "update-valide:true" \
               "update-valide-modele:Deuxieme" \
               "update-index-invalide:false" \
               "build-apres-update:1:Deuxieme"; do
    if ! printf '%s\n' "$OUT" | grep -q "^SONDE $attente\$"; then
        echo "--- ECHEC: le rapport ne rend pas « $attente »"
        FAILED=1
    fi
done

if [ "$FAILED" -eq 0 ]; then
    echo "--- rapport conforme: update met a jour la base et le modele, refuse le vide et l'index hors modele"
fi
exit "$FAILED"
