#!/bin/sh
# Est-ce que le magasin d'instantanes (qml/helpers/SnapshotStore.qml) garde,
# rende, laisse vieillir et refuse ce qu'il doit ?
#
# Pourquoi cette sonde existe: les deux caches demenages hors du fichier de
# reglages le 29 decembre (tache 5bis.3) passent desormais par
# QtQuick.LocalStorage. Le harnais Node ne peut pas ouvrir cette base et la CI
# ne compile que le C++: seule une sonde qmlscene dans l'image Clickable atteint
# le fichier. Les regles verifiees ici sont celles dont depend un ecran: une
# copie perimee doit rendre vide (sinon la page affiche un agenda d'il y a huit
# jours), une copie trop grosse doit etre refusee SANS effacer la precedente
# (sinon une reponse pathologique fait perdre a l'utilisateur son seul affiche
# hors ligne), et la reprise du profil d'une version precedente doit conserver la
# date qu'il porte.
#
# Le fichier est charge tel que le build le livre, avec DEBUG_MODE remplace par
# false (propriete de contexte fournie par le C++, absente de qmlscene: sans
# cette mutation, toute les branches de journalisation levent).
#
#   sh tools/debug/snapshot-store-check.sh
#   SNAPSHOT_STORE_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/snapshot-store-check.sh
#   SNAPSHOT_STORE_BUILD=/chemin/vers/un/arbre/mute sh tools/debug/snapshot-store-check.sh
#
# Un arbre de build est necessaire, du meme framework que l'image:
#   CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64
#
# La base appartient a la sonde (toutes ses cles commencent par « sonde ») et est
# creee dans le conteneur, qui est detruit: aucune donnee de l'application n'est
# lue ni ecrite. Le run ne demande pas le reseau (--network=none).
#
# Sortie: 0 si le rapport est conforme, 1 sinon (y compris aucune rapport: une
# image silencieuse ne prouve rien).

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
BUILD=${SNAPSHOT_STORE_BUILD:-"$REPO/build/x86_64-linux-gnu/app/install/qml"}
IMAGE=${SNAPSHOT_STORE_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}

if [ ! -f "$BUILD/helpers/SnapshotStore.qml" ]; then
    echo "pas d'arbre de build: $BUILD/helpers/SnapshotStore.qml"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64"
    exit 1
fi

WORK=$(mktemp -d /tmp/snapshot-store-check.XXXXXX)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/store"
printf 'SnapshotStore 1.0 SnapshotStore.qml\n' > "$WORK/store/qmldir"
sed 's/\bDEBUG_MODE\b/false/g' "$BUILD/helpers/SnapshotStore.qml" \
    > "$WORK/store/SnapshotStore.qml"
# Le fichier appelle les regles du cache HTTP: il les lit a cote de lui.
cp "$BUILD/helpers/CachePolicy.js" "$WORK/store/CachePolicy.js"

cat > "$WORK/probe.qml" <<'EOF'
import QtQuick 2.12
import "store"
import "store/CachePolicy.js" as CachePolicy

Item {
    id: racine
    width: 10
    height: 10

    readonly property real jour: 24 * 60 * 60 * 1000

    // Un corps de `n` caracteres, construit par morceaux: le plafond du magasin
    // est de l'ordre de quatre megaoctets, et une concatenation ligne a ligne
    // couterait plus cher que ce qu'elle est censee mesurer.
    function corps(n) {
        var cent = ""
        for (var i = 0; i < 10; i++)
            cent += "0123456789"
        var morceaux = []
        for (var k = 0; k < Math.ceil(n / 100); k++)
            morceaux.push(cent)
        return morceaux.join("").substring(0, n)
    }

    function rendu(nom, appel) {
        try {
            console.log("SONDE " + nom + ":" + appel())
        } catch (e) {
            console.log("SONDE " + nom + ":LEVEE " + e)
        }
    }

    Component.onCompleted: {
        var store = storeObject

        // 1. ecrire puis relire la meme cle
        rendu("ecriture", function() { return store.write("sonde-a", '{"v":1}', 1000) })
        rendu("lecture", function() { return store.row("sonde-a").body + "|" + store.row("sonde-a").stamp })

        // 2. une cle que personne n'a ecrite
        rendu("inconnue", function() {
            var lu = store.read("sonde-inconnue", "")
            return lu.body.length + ":" + lu.stamp
        })

        // 3. une copie de huit jours n'est plus une copie de travail: elle rend
        //    vide et la ligne disparait (le read est le seul balayage)
        rendu("perimee-ecriture", function() {
            return store.write("sonde-vieille", '{"v":2}', Date.now() - 8 * jour)
        })
        rendu("perimee-lecture", function() {
            var lu = store.read("sonde-vieille", "")
            return lu.body.length + ":" + store.row("sonde-vieille").body.length
        })

        // 4. une copie d'une heure est utilisable (la borne est de sept jours)
        rendu("fraiche", function() {
            store.write("sonde-heure", '{"v":3}', Date.now() - 3600000)
            return store.read("sonde-heure", "").body
        })

        // 5. un corps au plafond est accepte, un corps au-dessus est refuse, et
        //    la copie precedente survit: c'est le seul affiche hors ligne de la
        //    page. Le plafond est celui du cache HTTP (CachePolicy), lu sur
        //    l'autre rive pour que la sonde suive la regle et pas un nombre.
        rendu("plafond-accepte", function() {
            return store.write("sonde-plafond", racine.corps(CachePolicy.MAX_STORED_BODY_BYTES), 2000)
        })
        rendu("plafond-refuse", function() {
            var refuse = store.write("sonde-plafond",
                                     racine.corps(CachePolicy.MAX_STORED_BODY_BYTES + 1),
                                     Date.now())
            // Le rapport rend des comparaison, pas le plafond: c'est la regle
            // shipping qui decide ou il est, un nombre ici le figerait.
            return refuse + ":"
                    + (store.row("sonde-plafond").body.length === CachePolicy.MAX_STORED_BODY_BYTES)
                    + ":" + (store.row("sonde-plafond").stamp === 2000)
        })
        rendu("plafond-oublie", function() { return store.remove("sonde-plafond") })

        // 6. un corps vide veut dire « il n'y a rien a garder »
        rendu("vide", function() {
            store.write("sonde-vide", '{"v":5}', 3000)
            var refuse = store.write("sonde-vide", "", Date.now())
            return refuse + ":" + store.row("sonde-vide").body.length
        })

        // 7. la copie que le profil d'une version precedente porte est reprise
        //    avec la date qu'elle contient — pas remise a aujourd'hui, sans quoi
        //    le moteur croirait avoir une copie fraiche
        rendu("reprise", function() {
            var hier = Date.now() - 3600000
            var lu = store.read("sonde-profil", '{"stamp":' + hier + ',"v":6}')
            return (lu.stamp === hier) + ":" + (lu.body.indexOf('"v":6') >= 0)
        })
        rendu("reprise-une-fois", function() {
            // Le deuxieme appel ne voit plus la valeur du profil: la reprise est
            // ecrite dans la base, c'est la base qui repond.
            var lu = store.read("sonde-profil", "")
            return (lu.stamp > 0) + ":" + (lu.body.indexOf('"v":6') >= 0)
        })
        rendu("reprise-sans-date", function() {
            var lu = store.read("sonde-profil-sans-stamp", '{"v":7}')
            return (lu.stamp > 0 && lu.stamp <= Date.now())
                    + ":" + (lu.body.indexOf('"v":7') >= 0)
        })
        rendu("reprise-perimee", function() {
            // Une copie de 1970 n'est pas reprise : elle serait ecrite puis
            // jetee par le meme appel, et le profil la perd de toute facon.
            var lu = store.read("sonde-profil-vieux", '{"stamp":4000,"v":9}')
            return lu.body.length + ":" + store.row("sonde-profil-vieux").body.length
        })

        // 8. oublier: le premier appel retire une ligne, le second n'en trouve
        //    plus (rowsAffected est la seule trace d'une suppression)
        rendu("suppression", function() {
            store.write("sonde-fini", '{"v":8}', 5000)
            return store.remove("sonde-fini") + ":" + store.remove("sonde-fini")
        })
        rendu("sans-nom", function() { return store.write("", "{}", Date.now()) })

        Qt.quit()
    }

    SnapshotStore {
        id: storeObject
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
    echo "--- ECHEC: un appel du magasin a leve"
    FAILED=1
fi
for attente in "ecriture:true" \
               "lecture:{\"v\":1}|1000" \
               "inconnue:0:0" \
               "perimee-ecriture:true" \
               "perimee-lecture:0:0" \
               "fraiche:{\"v\":3}" \
               "plafond-accepte:true" \
               "plafond-refuse:false:true:true" \
               "plafond-oublie:true" \
               "vide:false:0" \
               "reprise:true:true" \
               "reprise-une-fois:true:true" \
               "reprise-sans-date:true:true" \
               "reprise-perimee:0:0" \
               "suppression:true:false" \
               "sans-nom:false"; do
    if ! printf '%s\n' "$OUT" | grep -q "^SONDE $attente\$"; then
        echo "--- ECHEC: le rapport ne rend pas « $attente »"
        FAILED=1
    fi
done

if [ "$FAILED" -eq 0 ]; then
    echo "--- rapport conforme: le magasin rend une copie fraiche, perime une copie de huit jours,"
    echo "    refuse un corps trop gros sans perdre le precedent, et reprend celle du profil"
fi
exit "$FAILED"
