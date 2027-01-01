import QtQuick 2.12
import "pages/nextcloudcalendar"

// Sonde de qml/components/AgendaFeed.qml, pilotee par
// tools/debug/agenda-feed-check.sh.
//
// Pourquoi cette sonde. AgendaFeed est le composant qui demarre le modele
// Nextcloud partage pour chaque vue d'agenda (le widget Event, la page
// « Aujourd'hui ») : il rassemble les comptes des pages NextcloudCalendar, lit
// la copie des evenements, les remet au singleton NextcloudCalendarModel et
// reclame calendarKey. Rien de tout cela n'est atteignable avec le vrai modele
// ici (il lui faut NetworkHelper et un compte) : un faux singleton, avec la
// meme interface et un journal des appels, est pose par le script dans
// pages/nextcloudcalendar/. Le fichier juge est celui que le build livre.
//
// Le moteur DataSync, lui, est le vrai : le script copie
// qml/helpers/DataSync.qml en Engine.qml (DEBUG_MODE neutre), et ce sont ses
// regles d'abonnement qui sont mesurees (une entree par proprietaire, la cle
// rendue au dernier depart).
//
// La racine launchermodular de Main.qml n'existe pas sous qmlscene : une racine
// minimale est posee ici en id. Le composant est cree par Qt.createComponent
// depuis ce fichier, donc ses ids sont dans le contexte du composant cree,
// comme la racine de Main.qml l'est pour les pages.
Item {
    id: racine
    width: 10
    height: 10

    property int checks: 0
    property int failures: 0
    property bool withAccounts: true
    property var feed1: null
    property var feed2: null
    property var feed3: null

    Engine {
        id: moteur
        settings: null
    }

    QtObject {
        id: fauxReglages
        property var selectedCalendarIds: []
        property int limiteDaysWidgetEvent: 31
        property int limiteItemWidgetEvent: 6
        property string nextcloudCalendarCacheJson: "legacy-body"
        property string nextcloudUrl: ""
        property string nextcloudUser: ""
    }

    property string copieFixture: JSON.stringify({
        key: "https://nc.example|alice\nhttps://nc.example|alice",
        stamp: Date.now(),
        events: []
    })

    QtObject {
        id: fauxMagasin
        property int reads: 0
        property int writes: 0
        property string lectureNom: ""
        property string lectureLegacy: ""
        property string ecrite: ""
        function read(name, legacy) {
            reads = reads + 1
            lectureNom = name
            lectureLegacy = legacy
            return ({ stamp: Date.now(), body: racine.copieFixture })
        }
        function write(name, body, stamp) {
            writes = writes + 1
            ecrite = body
            return true
        }
    }

    QtObject {
        id: faussesPages
        property int count: 2
        function get(index) {
            if (index === 0)
                return ({ name: "NextcloudCalendar.qml", uid: "u-cal", data: ({}) })
            return ({ name: "Home.qml", uid: "u-home", data: ({}) })
        }
    }

    QtObject {
        id: launchermodular
        property var settings: fauxReglages
        property var snapshotStore: fauxMagasin
        property var dataSync: moteur
        property var pageModel: faussesPages
        function revealSecrets(value, key) { return value }
        function getPageConfig(uid) {
            if (racine.withAccounts && uid === "u-cal")
                return ({ nextcloudAccountsJson: JSON.stringify([
                    { url: "https://nc.example", user: "alice", password: "secret",
                      calendars: [{ href: "/perso", name: "Perso" },
                                  { href: "/travail", name: "Travail" }] }
                ]) })
            return ({})
        }
        function getNextcloudAccountsJson() { return "" }
        function getNextcloudPassword() { return "" }
    }

    // Les evenements du faux modele, dans la fenetre de days=1 autour de la base
    // du jour (aujourd'hui 00:01) plus un avant et un apres pour les bornes.
    // Deux calendriers : compte 0 = /perso, compte 1 = /travail.
    function poserEvenements() {
        var from = new Date()
        from.setHours(0, 1, 0, 0)
        var t = from.getTime()
        return [
            { summary: "perso-tot", description: "", start: t + 3600000,
              end: t + 5400000, allDay: false, account: 0 },
            { summary: "perso-midi", description: "equipe", start: t + 5400000,
              end: t + 7200000, allDay: false, account: 0 },
            { summary: "travail-tard", description: "", start: t + 7200000,
              end: t + 9000000, allDay: false, account: 1 },
            { summary: "veille", description: "", start: t - 3600000,
              end: t - 1800000, allDay: false, account: 0 },
            { summary: "lendemain", description: "", start: t + 2 * 86400000,
              end: t + 2 * 86400000 + 3600000, allDay: false, account: 0 }
        ]
    }

    function abonnes() {
        var liste = moteur.subscribers["nextcloud-calendar"]
        return liste ? liste.length : 0
    }

    function labels(feed) {
        var liste = []
        for (var i = 0; i < feed.model.count; i++)
            liste.push(feed.model.get(i).label)
        return liste.join(",")
    }

    function sources(feed) {
        var liste = []
        for (var i = 0; i < feed.model.count; i++)
            liste.push(feed.model.get(i).source)
        return liste.join(",")
    }

    function check(name, condition, detail) {
        checks++
        if (condition)
            console.log("CHECK " + name + " PASS")
        else {
            failures++
            console.log("CHECK " + name + " FAIL " + (detail || ""))
        }
    }

    function creerFeed(props) {
        var composant = Qt.createComponent(Qt.resolvedUrl("components/AgendaFeed.qml"))
        if (composant.status !== Component.Ready) {
            check("chargement", false, composant.errorString())
            return null
        }
        var feed = composant.createObject(racine, props)
        if (!feed) {
            check("creation", false, "createObject a rendu null")
            return null
        }
        return feed
    }

    Timer { id: etape1; interval: 300; repeat: false; onTriggered: racine.afterPump() }
    Timer { id: etape2; interval: 150; repeat: false; onTriggered: racine.afterDestroy1() }
    Timer { id: etape3; interval: 150; repeat: false; onTriggered: racine.afterDestroy2() }

    Component.onCompleted: {
        NextcloudCalendarModel.eventList = poserEvenements()
        feed1 = creerFeed({ days: 1, maxItems: 6 })
        if (!feed1) {
            console.log("SUMMARY checks=" + checks + " failures=" + failures)
            return
        }
        check("configure-appels", NextcloudCalendarModel.configureCount === 1,
              "appels=" + NextcloudCalendarModel.configureCount)
        check("comptes", NextcloudCalendarModel.accounts.length === 2,
              "n=" + NextcloudCalendarModel.accounts.length)
        check("copie-lue",
              fauxMagasin.reads === 1 && fauxMagasin.lectureNom === "nextcloud-calendar",
              "reads=" + fauxMagasin.reads + " nom=" + fauxMagasin.lectureNom)
        check("legacy-transmis", fauxMagasin.lectureLegacy === "legacy-body",
              "legacy=" + fauxMagasin.lectureLegacy)
        check("copie-au-modele", NextcloudCalendarModel.cacheJson === racine.copieFixture)
        check("copie-avant-comptes",
              NextcloudCalendarModel.cacheAtConfigure === racine.copieFixture,
              "vu=" + NextcloudCalendarModel.cacheAtConfigure.length)
        check("legacy-efface", fauxReglages.nextcloudCalendarCacheJson === "",
              "reste=" + fauxReglages.nextcloudCalendarCacheJson)
        // La copie relue n'est pas reecrite : la garde par storedSnapshot.
        check("copie-lue-pas-reecrite", fauxMagasin.writes === 0,
              "writes=" + fauxMagasin.writes)
        check("modele-entrees", feed1.count === 3, "count=" + feed1.count)
        check("modele-labels",
              labels(feed1) === "perso-tot,perso-midi,travail-tard", labels(feed1))
        check("modele-sources", sources(feed1) === "nextcloud,nextcloud,nextcloud",
              sources(feed1))
        check("abonnes-1", abonnes() === 1, "n=" + abonnes())
        check("cle-inscrite", moteur.keys.indexOf("nextcloud-calendar") !== -1)
        etape1.start()
    }

    function afterPump() {
        check("rafraichissement", NextcloudCalendarModel.refreshCount === 1,
              "n=" + NextcloudCalendarModel.refreshCount)
        check("moteur-au-repos",
              moteur.busy === false && moteur.age("nextcloud-calendar") >= 0,
              "busy=" + moteur.busy + " age=" + moteur.age("nextcloud-calendar"))
        feed1.maxItems = 2
        check("limite", feed1.count === 2 && labels(feed1) === "perso-tot,perso-midi",
              "count=" + feed1.count + " " + labels(feed1))
        feed1.maxItems = 6
        feed1.nextcloudFilter = ["https://nc.example|/perso"]
        check("filtre", labels(feed1) === "perso-tot,perso-midi", labels(feed1))
        feed1.nextcloudFilter = []
        NextcloudCalendarModel.cacheJson =
                "{\"key\":\"https://nc.example|alice\\nhttps://nc.example|alice\",\"stamp\":1,\"events\":[]}"
        check("copie-ecrite", fauxMagasin.writes === 1, "writes=" + fauxMagasin.writes)
        feed2 = creerFeed({ days: 1, maxItems: 6 })
        check("abonnes-2", abonnes() === 2, "n=" + abonnes())
        if (feed2)
            feed2.destroy()
        etape2.start()
    }

    function afterDestroy1() {
        check("abonnes-apres-destruction", abonnes() === 1, "n=" + abonnes())
        feed1.destroy()
        feed1 = null
        etape3.start()
    }

    function afterDestroy2() {
        check("abonnes-final",
              abonnes() === 0 && moteur.keys.indexOf("nextcloud-calendar") === -1,
              "n=" + abonnes())
        // Modele non configure : un modele vide, sans lever, et une inscription
        // quand meme (la cle reste servie par une vue qui n'a rien a montrer).
        NextcloudCalendarModel.accounts = []
        NextcloudCalendarModel.cacheJson = ""
        racine.withAccounts = false
        feed3 = creerFeed({ days: 1, maxItems: 6 })
        check("modele-vide", feed3 !== null && feed3.count === 0,
              feed3 ? "count=" + feed3.count : "pas de feed")
        check("configure-non-appele", NextcloudCalendarModel.configureCount === 2,
              "appels=" + NextcloudCalendarModel.configureCount)
        check("abonnes-vide", abonnes() === 1, "n=" + abonnes())
        if (feed3)
            feed3.destroy()
        console.log("SUMMARY checks=" + checks + " failures=" + failures)
    }
}
