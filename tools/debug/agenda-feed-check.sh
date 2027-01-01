#!/bin/sh
# Est-ce que qml/components/AgendaFeed.qml demarre le modele Nextcloud partage
# pour une vue d'agenda, et s'inscrit proprement a calendarKey ?
#
# Pourquoi cette sonde existe (tache M2.5 de docs/work/page-aujourdhui).
# AgendaFeed est le composant sans visuel que le widget Event et la page
# « Aujourd'hui » instancient : il rassemble les comptes des pages
# NextcloudCalendar, lit la copie des evenements (snapshotStore), les remet au
# singleton NextcloudCalendarModel et reclame calendarKey. C'est ce demarrage
# qui rend une vue d'agenda autonome d'un widget d'accueil actif : avant, il
# n'avait lieu que dans le Component.onCompleted du widget Event. Ce que le code
# seul ne dit pas, et qu'un appareil ne montre pas sans compte :
#
#   - que les comptes sont bien lus, developpes (un calendrier par entree) et
#     remis au modele AVANT que la copie des evenements ne lui soit donnee
#     (configureAccounts restaure depuis ce cacheJson) ;
#   - que la copie relue n'est pas reecrite, et que seule une nouvelle copie
#     du modele l'est ;
#   - que le modele non configure rend un modele vide sans lever, en
#     s'inscrivant quand meme ;
#   - que chaque vue s'inscrit une fois a calendarKey dans le vrai moteur
#     DataSync, et que la cle est rendue au dernier depart.
#
# Un faux NextcloudCalendarModel (meme interface, journal des appels) est pose
# par le script a cote de la copie livree d'AgendaFeed.qml ; le moteur DataSync
# est le vrai (qml/helpers/DataSync.qml copie en Engine.qml, DEBUG_MODE neutre).
# La moitie QtOrganizer n'est pas atteignable dans l'image (pas de fournisseur) :
# la sonde le dit dans son rapport, elle ne la contourne pas.
#
#   sh tools/debug/agenda-feed-check.sh
#   AGENDA_FEED_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/agenda-feed-check.sh
#   AGENDA_FEED_BUILD=/chemin/vers/un/copie/mutee sh tools/debug/agenda-feed-check.sh
#
# Un arbre de build est necessaire, du meme framework que l'image :
#   CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64
#
# Deux cibles dans chaque image :
#   arbre   — le composant tel que le build le livre, tout doit PASS ;
#   mutant  — le meme sans l'appel a loadAccounts() dans Component.onCompleted :
#             la sonde DOIT le refuser (configure-appels a 0, modele vide) ;
#             sans ce mutant, une sonde qui n'aurait pas vu un demarrage en
#             moins ne prouverait rien.
#
# Sortie : 0 si la cible reelle rend checks=24 failures=0 sans ligne d'erreur,
# si le mutant est refuse, et si la cible muette echoue ; 1 sinon.

set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
IMAGE=${AGENDA_FEED_IMAGE:-clickable/amd64-ut24.04-1.x-amd64}
BUILD=${AGENDA_FEED_BUILD:-"$REPO/build/x86_64-linux-gnu/app/install"}
PLUGINS="$BUILD/lib/x86_64-linux-gnu"
MAIN="$REPO/tools/debug/agendafeedprobe/main.qml"

if [ ! -f "$BUILD/qml/components/AgendaFeed.qml" ]; then
    echo "pas de composant livre: $BUILD/qml/components/AgendaFeed.qml"
    echo "lancez d'abord: CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64"
    exit 1
fi
if [ ! -f "$MAIN" ]; then
    echo "sonde absente: $MAIN"
    exit 1
fi

WORK=$(mktemp -d /tmp/agenda-feed.XXXXXX)
trap 'rm -rf "$WORK"' EXIT

for cible in arbre mutant; do
    mkdir -p "$WORK/$cible/components" "$WORK/$cible/helpers" \
             "$WORK/$cible/pages/nextcloudcalendar"
    cp "$MAIN" "$WORK/$cible/main.qml"
    cp "$BUILD/qml/helpers/AgendaSnapshot.qml" "$WORK/$cible/helpers/"
    cp "$BUILD/qml/pages/nextcloudcalendar/AgendaMerge.js" \
       "$WORK/$cible/pages/nextcloudcalendar/"
    # Le moteur DataSync tel que le build le livre, DEBUG_MODE neutralise : sous
    # qmlscene la propriete de contexte n'existe pas (meme raison que la sonde
    # rss-model-guard).
    sed 's/\bDEBUG_MODE\b/false/g' "$BUILD/qml/helpers/DataSync.qml" \
        > "$WORK/$cible/Engine.qml"
    # Un faux NextcloudCalendarModel : l'interface lue par AgendaFeed, un
    # journal des appels, une liste d'evenements fixe au lieu de CalDAV.
    printf 'singleton NextcloudCalendarModel 1.0 NextcloudCalendarModel.qml\n' \
        > "$WORK/$cible/pages/nextcloudcalendar/qmldir"
    cat > "$WORK/$cible/pages/nextcloudcalendar/NextcloudCalendarModel.qml" <<'QMLEOF'
pragma Singleton
import QtQuick 2.12

// Faux NextcloudCalendarModel pour tools/debug/agenda-feed-check.sh.
QtObject {
    id: modele

    property var accounts: []
    readonly property bool configured: accounts.length > 0
    property string cacheJson: ""
    property real cachedAt: 0
    property var eventList: []
    property int configureCount: 0
    property int refreshCount: 0
    property string cacheAtConfigure: ""
    signal updated()

    function configureAccounts(list) {
        configureCount = configureCount + 1
        cacheAtConfigure = cacheJson
        accounts = list
        updated()
    }

    function refreshWith(finir, daysBack, daysForward) {
        refreshCount = refreshCount + 1
        if (finir)
            finir(true, "")
    }

    // Meme fenetre que le vrai modele : [from, from + days] en millisecondes.
    function upcoming(days, from) {
        var result = []
        if (accounts.length === 0 || eventList.length === 0)
            return result
        var limit = from.getTime() + days * 86400000
        for (var index = 0; index < eventList.length; index++) {
            var event = eventList[index]
            if (event.start < from.getTime() || event.start > limit)
                continue
            result.push({ summary: event.summary, description: event.description,
                          location: event.location, start: event.start, end: event.end,
                          allDay: event.allDay, account: event.account })
        }
        return result
    }
}
QMLEOF
done

cp "$BUILD/qml/components/AgendaFeed.qml" "$WORK/arbre/components/AgendaFeed.qml"
# Mutant : le demarrage du modele n'est plus appele (loadAccounts retire de
# Component.onCompleted). La sonde doit le voir (configure-appels a 0).
perl -0pe 's/    Component\.onCompleted: \{\n        loadAccounts\(\)\n        rebuild\(\)\n    \}/    Component.onCompleted: {\n        rebuild()\n    }/' \
    "$BUILD/qml/components/AgendaFeed.qml" > "$WORK/mutant/components/AgendaFeed.qml"
if cmp -s "$BUILD/qml/components/AgendaFeed.qml" "$WORK/mutant/components/AgendaFeed.qml"; then
    echo "mutation introuvable: bloc Component.onCompleted de AgendaFeed.qml"
    exit 1
fi

echo "### $IMAGE"
echo "### arbre: $BUILD"
echo "### QtOrganizer: moitie systeme hors de portee de la sonde (pas de fournisseur dans l'image)"

FAILED=0
run_target() {
    local cible=$1
    local out
    out=$(timeout -s KILL 180 docker run --rm --network=none \
            -v "$WORK/$cible":/work -v "$PLUGINS":/plugins:ro -w /work \
            -e QT_QUICK_BACKEND=software "$IMAGE" \
            timeout 120 qmlscene -I /plugins -platform offscreen /work/main.qml 2>&1 \
            | sed -e 's/^qml: //' -e "s/^/SONDE $cible /" \
            | grep -E "^SONDE $cible (CHECK|SUMMARY)|Error|TypeError|ReferenceError|LEVEE" || true)
    printf '%s\n' "$out"
    printf '%s\n' "$out" > "$WORK/$cible.out"
}

run_target arbre
run_target mutant

EXPECTED=24
if ! grep -q "^SONDE arbre SUMMARY checks=$EXPECTED failures=0\$" "$WORK/arbre.out"; then
    echo "--- ECHEC: la cible arbre n'a pas rendu checks=$EXPECTED failures=0"
    FAILED=1
fi
if grep -q "^SONDE arbre CHECK .* FAIL" "$WORK/arbre.out"; then
    echo "--- ECHEC: au moins une verification echoue sur l'arbre"
    FAILED=1
fi
if grep -qE "^SONDE arbre .*(Error|ReferenceError|LEVEE)" "$WORK/arbre.out"; then
    echo "--- ECHEC: une erreur QML sur la cible arbre"
    FAILED=1
fi

if ! grep -q "^SONDE mutant CHECK configure-appels FAIL" "$WORK/mutant.out"; then
    echo "--- ECHEC: le mutant (sans loadAccounts) n'est pas refuse sur configure-appels"
    FAILED=1
fi
if ! grep -q "^SONDE mutant SUMMARY checks=$EXPECTED failures=[1-9]" "$WORK/mutant.out"; then
    echo "--- ECHEC: resume du mutant absent ou sans echec"
    FAILED=1
fi

if [ "$FAILED" -eq 0 ]; then
    echo "--- rapport conforme: $EXPECTED controles PASS sur l'arbre, mutant refuse"
fi
exit "$FAILED"
