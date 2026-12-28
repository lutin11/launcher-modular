#!/bin/sh
# Est-ce que le singleton RssModel se charge, et est-ce que son garde d'adresse
# refuse ce qu'il doit refuser sans rien écrire en base.
#
# Pourquoi cette sonde existe: l'import de qml/helpers/UrlGuard.js dans
# qml/pages/rss/RssModel.qml est un risque que la sonde de compilation ne voit
# pas. Mesure du 27 décembre: une copie de RssModel.qml dont l'import pointe vers
# un fichier inexistant laisse « pages/rss/Settings.qml » — qui utilise ce
# singleton — compiler sans une seule ligne d'erreur. Le moteur ne résout les
# imports d'un singleton qu'à son premier usage, donc un module absent ne se
# voit qu'à l'exécution, c'est-à-dire chez l'utilisateur (AGENTS.md, règle 7).
#
# Cette sonde est aussi la seule à vérifier le garde lui-même: RssModel.save()
# n'a aucun test (le magasin LocalStorage n'existe pas dans le harnais Node), et
# son défaut est précisément ce que la page ne peut pas rattraper — une ligne
# sans adresse compte dans un lot de requêtes qui n'attend jamais de réponse
# (docs/KNOWN_ISSUES.md, tâche 3.9).
#
#   sh tools/debug/rss-model-guard-check.sh
#   RSS_GUARD_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/rss-model-guard-check.sh
#   RSS_GUARD_BUILD=/chemin/vers/un/copie/mutee sh tools/debug/rss-model-guard-check.sh
#
# Un arbre de build est nécessaire, du même framework que l'image:
#   CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64
#
# Deux cibles sont testées dans chaque image:
#   arbre   — le fichier tel que le build le livre. Il prouve l'import et les
#             refus, et s'arrête là: save() lit ensuite DEBUG_MODE, une propriété
#             de contexte enregistrée par le C++ (debugflags.cpp:33) que qmlscene
#             ne fournit pas;
#   mutant  — le même fichier avec DEBUG_MODE remplacé par false, mutation
#             mécanique et écrite, pour que le chemin d'insertion (l'INSERT, le
#             rowid, l'ajout au modèle miroir) aille au bout.
#
# Sortie: 0 si chaque cible a rendu son rapport et que chaque attente est
# respectée; 1 sinon. Une image muette ne prouve rien, et un refus qui devient
# vrai veut dire que l'adresse vide entre en base.

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
BUILD=${RSS_GUARD_BUILD:-"$REPO/build/x86_64-linux-gnu/app/install/qml"}
IMAGE=${RSS_GUARD_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}

if [ ! -f "$BUILD/pages/rss/RssModel.qml" ]; then
    echo "pas d'arbre de build: $BUILD/pages/rss/RssModel.qml"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64"
    exit 1
fi

WORK=$(mktemp -d /tmp/rss-model-guard.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

# Les racines sont des repertoires de modules QML: QQmlComponent refuse un
# fichier « pragma Singleton » (« pragma Singleton files cannot be used by
# QQmlComponent », mesure du 27 decembre), donc la seule facon d'atteindre
# RssModel est de l'importer comme un module et de laisser le moteur instancier
# le singleton. Les imports d'un fichier se resolvent la ou il se trouve, donc
# chaque racine reproduit l'arborescence de l'arbre de build — « helpers/ » a
# cote de « pages/ » — et le chemin que le moteur suit reste celui qui est teste.
#
# Une ligne d'erreur du moteur est attendue sur la cible « arbre »:
# « ReferenceError: DEBUG_MODE is not defined ». Elle vient de
# Component.onCompleted du singleton, qui appelle buildModel()
# (qml/pages/rss/RssModel.qml:144), et DEBUG_MODE est une propriete de contexte
# enregistree par le C++ (debugflags.cpp:33) que qmlscene ne fournit pas. C'est
# aussi ce qui oblige a une cible mutante pour aller jusqu'a l'insertion.
mkdir -p "$WORK/arbre/pages/rss" "$WORK/arbre/helpers"
mkdir -p "$WORK/mutant/pages/rss" "$WORK/mutant/helpers"
printf 'singleton RssModel 1.0 RssModel.qml\n' > "$WORK/arbre/pages/rss/qmldir"
cp "$WORK/arbre/pages/rss/qmldir" "$WORK/mutant/pages/rss/qmldir"
cp "$BUILD/helpers/UrlGuard.js" "$WORK/arbre/helpers/"
cp "$BUILD/helpers/UrlGuard.js" "$WORK/mutant/helpers/"
cp "$BUILD/pages/rss/RssModel.qml" "$WORK/arbre/pages/rss/"
sed 's/\bDEBUG_MODE\b/false/g' "$BUILD/pages/rss/RssModel.qml" > "$WORK/mutant/pages/rss/RssModel.qml"

# Le rapport vient du moteur; les esperances sont dans le script, pas ici.
cat > "$WORK/probe.qml" <<EOF
import QtQuick 2.12
import "arbre/pages/rss"
import "mutant/pages/rss" as M

// Le singleton de l'arbre est nomme tel quel; le mutant porte un alias pour
// qu'un seul fichier QML puisse en importer deux du meme nom.
Item {
    id: racine
    width: 10
    height: 10

    property var noms: ["arbre", "mutant"]

    ListModel { id: copieModele }

    // Chaque appel est seul dans son try: une exception dans un appel ne doit
    // pas emporter les autres, sinon la moitie du rapport manque et le diagnostic
    // devient « rien ne vient » au lieu de « cet appel leve ». Mesure du
    // 27 decembre sur une copie sans garde: save("") atteignait DEBUG_MODE,
    // levait, et faisait disparaitre les onze lignes suivantes.
    function rendu(nom, etiquette, appel) {
        try {
            console.log("SONDE " + nom + " " + etiquette + ":" + appel())
        } catch (e) {
            console.log("SONDE " + nom + " " + etiquette + ":LEVEE " + e)
        }
    }

    function tester(indice) {
        var nom = noms[indice]
        var modele
        try {
            modele = indice === 0 ? RssModel : M.RssModel
        } catch (e) {
            console.log("SONDE " + nom + " chargement:ECHEC " + e)
            return
        }

        if (!modele) {
            console.log("SONDE " + nom + " chargement:ECHEC pas d'objet")
            return
        }
        console.log("SONDE " + nom + " chargement:pret")

        rendu(nom, "dbInit", function() { modele.dbInit(); return "fait" })
        rendu(nom, "refuse-vide", function() { return modele.save("") })
        rendu(nom, "refuse-espaces", function() { return modele.save("   ") })
        rendu(nom, "refuse-schema", function() { return modele.save("file:///etc/passwd") })
        rendu(nom, "refuse-sans-hote", function() { return modele.save("https://") })
        rendu(nom, "lignes-apres-refus", function() { return modele.itemModel.count })

        // Seul le mutant va jusqu'a l'insertion: voir l'en-tete du script.
        if (indice === 1) {
            rendu(nom, "accepte-valide",
                  function() { return modele.save("http://exemple.org/feed.xml") })
            rendu(nom, "lignes-apres-insertion",
                  function() { return modele.itemModel.count })
            rendu(nom, "update-invalide",
                  function() { return modele.update(0, "") })
            rendu(nom, "update-invalide-modele",
                  function() { return modele.itemModel.get(0).rss_uri })
            rendu(nom, "update-valide",
                  function() { return modele.update(0, "http://exemple.org/new.xml") })
            rendu(nom, "update-valide-modele",
                  function() { return modele.itemModel.get(0).rss_uri })
            rendu(nom, "update-index-invalide",
                  function() { return modele.update(9, "http://exemple.org/x.xml") })
            rendu(nom, "populate-copie",
                  function() {
                      modele.populateModel(copieModele)
                      return copieModele.count + ":" + copieModele.get(0).rss_uri
                  })
            rendu(nom, "build-apres-update",
                  function() {
                      modele.buildModel()
                      return modele.itemModel.count + ":" + modele.itemModel.get(0).rss_uri
                  })
        }
    }

    Component.onCompleted: {
        tester(0)
        tester(1)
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
    echo "    un import introuvable dans le module sonde produit exactement cela:"
    echo "    le fichier de la sonde ne charge pas, donc rien ne s'execute."
    exit 1
fi

FAILED=0
# Un appel qui leve n'est pas un refus: le garde n'a pas decide, c'est le moteur
# qui a interrompu save() avant lui.
if printf '%s\n' "$OUT" | grep -q ':LEVEE'; then
    echo "--- ECHEC: un appel du singleton a leve (voir la ligne SONDE correspondante)"
    FAILED=1
fi
# Chaque cible doit se charger (c'est le sort de l'import de UrlGuard) et refuser
# les quatre adresses, sans rien laisser en base.
for nom in arbre mutant; do
    if ! printf '%s\n' "$OUT" | grep -q "^SONDE $nom chargement:pret$"; then
        echo "--- ECHEC: $nom ne se charge pas (import du singleton?)"
        FAILED=1
        continue
    fi
    if ! printf '%s\n' "$OUT" | grep -q "^SONDE $nom dbInit:fait$"; then
        echo "--- ECHEC: $nom n'a pas pu ouvrir sa table (rien de teste ensuite ne prouve rien)"
        FAILED=1
    fi
    for attente in refuse-vide refuse-espaces refuse-schema refuse-sans-hote; do
        if printf '%s\n' "$OUT" | grep -q "^SONDE $nom $attente:true$"; then
            echo "--- ECHEC: $nom accepte une adresse inutilisable ($attente)"
            FAILED=1
        elif ! printf '%s\n' "$OUT" | grep -q "^SONDE $nom $attente:false$"; then
            echo "--- ECHEC: $nom ne rapporte pas $attente"
            FAILED=1
        fi
    done
    if ! printf '%s\n' "$OUT" | grep -q "^SONDE $nom lignes-apres-refus:0$"; then
        echo "--- ECHEC: $nom a ecrit en base malgre le garde"
        FAILED=1
    fi
done

# Le mutant doit laisser une ligne quand l'adresse est bonne: un garde qui
# refuserait tout passerait au-dessus de ces tests.
if ! printf '%s\n' "$OUT" | grep -q '^SONDE mutant accepte-valide:true$'; then
    echo "--- ECHEC: le mutant refuse une adresse valide"
    FAILED=1
fi
if ! printf '%s\n' "$OUT" | grep -q '^SONDE mutant lignes-apres-insertion:1$'; then
    echo "--- ECHEC: l'insertion d'une adresse valide n'a pas atteint le modele"
    FAILED=1
fi
for attente in "update-invalide:false" \
               "update-invalide-modele:http://exemple.org/feed.xml" \
               "update-valide:true" \
               "update-valide-modele:http://exemple.org/new.xml" \
               "update-index-invalide:false" \
               "populate-copie:1:http://exemple.org/new.xml" \
               "build-apres-update:1:http://exemple.org/new.xml"; do
    if ! printf '%s\n' "$OUT" | grep -q "^SONDE mutant $attente\$"; then
        echo "--- ECHEC: le mutant ne rend pas « $attente » (update/populateModel)"
        FAILED=1
    fi
done

if [ "$FAILED" -eq 0 ]; then
    echo "--- rapport conforme: import resolu, quatre adresses refusees, insertion valide faite"
fi
exit "$FAILED"
