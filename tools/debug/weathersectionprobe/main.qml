import QtQuick 2.12
import QtQuick.XmlListModel 2.12
import Lomiri.Components 1.3

// Probe of qml/pages/today/WeatherSection.qml, driven by
// tools/debug/weather-section-check.sh.
//
// Why this probe exists. The section is the only place where the day becomes
// columns: it reads the two weather models, asks WeatherRules for the slices and
// the week, and decides on the screen whether the day is drawn as a table or as
// a scrolled list. None of that is reachable from the Node harness (the rules
// are tested there, the section is not), and `qml-compile-check.sh` only loads a
// file — it lays nothing out and never evaluates a binding. What is measured
// here is therefore the two things a device would otherwise have to teach:
//
//   - that a setting moves the drawing on its own: the columns are a **binding**
//     on `todayWeatherSlices` and the two hours, so a user who changes a slice
//     count sees the table change without waiting for the service (a call inside
//     reload() would look the same until the answer never came);
//   - that the page's day travels: `dayOffset` re-reads the same answer for
//     another day, without a request (the arrows of the page header);
//   - that the fallback is decided by measured width, not by a screen size;
//   - that a column holds the mean temperature, the **strongest** wind with its
//     own direction, the mean humidity, and that the current column is picked
//     out while the past ones stay visible;
//   - that neither the column of the day view nor the first row of the week
//     view is highlighted once the page shows another day than today's;
//   - that the view attaches to the shared source only when the page is on
//     screen, and hands the key back when it is not.
//
// The two models are real XmlListModels reading fixtures the script writes next
// to this file, in the shape the service answers (stamps `2030-01-01T13:00:00`,
// UTC with no `Z`), so the roles and the conversion are the shipped ones. The
// fixture is relative to the container's today: the hourly day is the local day
// being lived through, which is what makes the current-column and past checks
// meaningful. The images run at UTC (measured), and the first check says so —
// a probe that silently mis-reads a timezone is worse than one that fails.
//
// The root `launchermodular` of Main.qml does not exist under qmlscene: a
// minimal root is posed here by id, and the section is created with
// Qt.createComponent from this file, so its ids resolve in the created
// component's context exactly as Main.qml's do for a page.
Item {
    id: racine
    width: units.gu(40)
    height: units.gu(60)
    visible: true

    property int checks: 0
    property int failures: 0
    property var section: null
    property bool pret: false
    readonly property int heureCourante: new Date().getHours()

    // Local midnight of the day being lived through, as a real instant. The
    // images run at UTC, so this is also the UTC midnight the fixture was cut
    // at — the checks below compare against it.
    readonly property real minuitLocal: {
        var day = new Date()
        day.setHours(0, 0, 0, 0)
        return day.getTime()
    }

    XmlListModel {
        id: modeleActuel
        source: "fixtures/current.xml"
        query: "/current"

        XmlRole { name: "icon"; query: "weather/string(@icon)" }
        XmlRole { name: "city"; query: "city/string(@name)" }
        XmlRole { name: "desc"; query: "weather/string(@value)" }
        XmlRole { name: "temp"; query: "temperature/string(@value)" }
        XmlRole { name: "windspeed"; query: "wind/speed/string(@value)" }
        XmlRole { name: "winddir"; query: "wind/direction/string(@code)" }
        XmlRole { name: "humidityvalue"; query: "humidity/string(@value)" }
    }

    // The shipped roles, copied so the probe measures what the application
    // reads (qml/helpers/WeatherSource.qml, the forecast model).
    XmlListModel {
        id: modelePrevision
        source: "fixtures/forecast.xml"
        query: "/weatherdata/forecast/time"

        XmlRole { name: "iconnext"; query: "symbol/string(@var)" }
        XmlRole { name: "timefrom"; query: "string(@from)" }
        XmlRole { name: "icon"; query: "symbol/string(@var)" }
        XmlRole { name: "desc"; query: "symbol/string(@name)" }
        XmlRole { name: "temp"; query: "temperature/string(@value)" }
        XmlRole { name: "windspeed"; query: "windSpeed/string(@mps)" }
        XmlRole { name: "winddir"; query: "windDirection/string(@code)" }
        XmlRole { name: "humidityvalue"; query: "humidity/string(@value)" }
    }

    QtObject {
        id: fauxReglages
        property int todayWeatherSlices: 8
        property int todayWeatherStartHour: 0
        property int todayWeatherEndHour: 24
        property bool todayWeatherWeekly: false
        property color textColor: "#FFFFFF"
        property string unitsFormat: "&units=metric"
    }

    // The shared source, as the section sees it: two models, the two gates, the
    // city, and the attach/detach journal. The real source keeps a list rather
    // than a counter for the same reason — a view attaching twice must not leave
    // a debt no detach() ever pays back.
    QtObject {
        id: fausseSource
        property var current: modeleActuel
        property var forecast: modelePrevision
        property bool weatherDemo: false
        property bool weatherConfigured: true
        property string cityLabel: "Paris"
        property var attachedViews: []
        readonly property bool attached: attachedViews.length > 0
        readonly property int attaches: attachCount
        property int attachCount: 0

        function attach(view) {
            attachCount = attachCount + 1
            if (fausseSource.attachedViews.indexOf(view) !== -1)
                return
            var liste = fausseSource.attachedViews.slice()
            liste.push(view)
            fausseSource.attachedViews = liste
        }

        function detach(view) {
            var liste = fausseSource.attachedViews.slice()
            var index = liste.indexOf(view)
            if (index !== -1)
                liste.splice(index, 1)
            fausseSource.attachedViews = liste
        }
    }

    QtObject {
        id: launchermodular
        property var settings: fauxReglages
        property var weatherSource: fausseSource
    }

    function check(name, condition, detail) {
        checks++
        if (condition)
            console.log("CHECK " + name + " PASS")
        else {
            failures++
            console.log("CHECK " + name + " FAIL " + (detail === undefined ? "" : detail))
        }
    }

    // The Component lives on the root, not in a local. Qt destroys the objects
    // an object created with createObject() when its Component dies, and a
    // Component in a local variable is garbage-collected on the next pass —
    // measured 30 December: the section vanished between two checks 250 ms
    // apart and the probe died on the dangling reference (rc 139).
    readonly property var composantSection:
        Qt.createComponent(Qt.resolvedUrl("pages/today/WeatherSection.qml"))

    // The wind arrow, measured on its own: the section only ever shows it, and
    // what a device would otherwise teach is that the rule reaches the drawing
    // (a `dir` of "SW" turns it 45 degrees) and that a wind nobody reported
    // draws nothing (a null there must not leave a full-size arrow on screen).
    readonly property var arrowComponent:
        Qt.createComponent(Qt.resolvedUrl("pages/today/WindArrow.qml"))

    function creerSection(props) {
        if (racine.composantSection.status !== Component.Ready) {
            check("chargement", false, racine.composantSection.errorString())
            return null
        }
        var vue = racine.composantSection.createObject(racine, props)
        if (!vue) {
            check("creation", false, "createObject a rendu null")
            return null
        }
        return vue
    }

    // Hours of the columns, as a single string: one line is enough to see that
    // a window or a day moved.
    function heures(liste) {
        var valeurs = []
        for (var i = 0; i < liste.length; i++)
            valeurs.push(liste[i].hour)
        return valeurs.join(",")
    }

    function toutesComptees(liste) {
        for (var i = 0; i < liste.length; i++)
            if (liste[i].count !== 1)
                return false
        return true
    }

    Timer {
        id: attente
        interval: 250
        repeat: false
        onTriggered: racine.verifier()
    }

    // The answer is asynchronous; nothing is judged before it. The model is told
    // to reload once the fixtures exist, which they do before qmlscene starts.
    Connections {
        target: modelePrevision
        onStatusChanged: {
            if (modelePrevision.status === XmlListModel.Ready && !racine.pret) {
                racine.pret = true
                attente.restart()
            }
        }
    }

    Component.onCompleted: {
        // The settings start as the shipped defaults, so the first measurements
        // are of a default day, and only then does anything move.
        section = creerSection({ width: units.gu(30) })
        if (!section) {
            console.log("SUMMARY checks=" + checks + " failures=" + failures)
            Qt.quit()
            return
        }
        // Not on screen yet: a section created by the pager as a neighbour must
        // ask the service for nothing (measured 29 December in the container).
        check("non-affichee-sans-abonnement", fausseSource.attached === false,
              "attaches=" + fausseSource.attachCount)
        // Nothing answered yet: no column, and no invented one.
        check("sans-reponse-sans-colonne", section.slicesList.length === 0,
              "n=" + section.slicesList.length)
        attente.start()
    }

    function verifier() {
        if (!pret) {
            console.log("SUMMARY checks=" + checks + " failures=" + failures + " (reponse absente)")
            Qt.quit()
            return
        }

        check("fuseau-utc", new Date().getTimezoneOffset() === 0,
              "offset=" + new Date().getTimezoneOffset())
        check("modele-pret", modelePrevision.status === XmlListModel.Ready
                            && modelePrevision.count === 56,
              "statut=" + modelePrevision.status + " n=" + modelePrevision.count)
        check("actuel-lu", section.nowRow !== null && section.nowRow.temp === "12.5",
              section.nowRow ? "temp=" + section.nowRow.temp : "rien")

        // --- le jour, tel que le reglage par defaut le coupe -------------
        check("decoupage-8", section.slicesList.length === 8,
              "n=" + section.slicesList.length)
        check("heures-8", heures(section.slicesList)
                           === "0,3,6,9,12,15,18,21", heures(section.slicesList))
        var matin = section.slicesList[2]
        // 06:00 covers the readings of 06, 07 and 08: temperatures 16, 17, 18,
        // wind 7, 8 and 9 (the fixture's wind grows with the hour), humidity
        // 56, 57, 58. The column owes the mean, the mean and the strongest.
        check("temperature-moyenne", matin && matin.temp === "17",
              matin ? "temp=" + matin.temp : "rien")
        check("humidite-moyenne", matin && matin.humidity === "57",
              matin ? "hum=" + matin.humidity : "rien")
        check("vent-le-plus-fort", matin && matin.windSpeed === "9" && matin.windDir === "N",
              matin ? "vent=" + matin.windSpeed + " " + matin.windDir : "rien")
        check("colonne-traversee-8", section.nowIndex === Math.floor(heureCourante / 3),
              "index=" + section.nowIndex + " heure=" + heureCourante)
        check("semaine-rangee-jour-courant", section.weekNowIndex === 0,
              "index=" + section.weekNowIndex)
        // Une colonne n'est jamais serree sous la largeur lisible : a huit
        // tranches dans une section de gu(30), la part qui lui reviendrait
        // (3.575) est sous le plancher — c'est donc le plancher qui s'applique,
        // et la journee se fait glisser. Demandé sur l'appareil le
        // 30 decembre : « il devrait y avoir un scroll horizontal permis pour
        // toutes les voir ».
        check("largeur-jamais-serree", section.columnWidth >= section.minColumnWidth,
              "largeur=" + section.columnWidth + " plancher=" + section.minColumnWidth)

        // --- un reglage change le dessin sans attendre le service --------
        fauxReglages.todayWeatherSlices = 24
        check("reglage-tranche-suivi", section.slicesList.length === 24,
              "n=" + section.slicesList.length)
        check("reglage-heures-24", heures(section.slicesList)
                                   === "0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23",
              heures(section.slicesList))
        check("une-releve-par-colonne", toutesComptees(section.slicesList))
        check("colonne-traversee-24", section.nowIndex === heureCourante,
              "index=" + section.nowIndex + " heure=" + heureCourante)
        // Vingt-quatre tranches : le plancher tient, c'est la journee qui
        // deborde et se glisse. C'est ce que la sonde refuse de voir cassé —
        // l'ancienne liste verticale est partie avec cette regle (le bloc
        // n'avait plus de largeur ou il pouvait se declencher).
        check("largeur-plancher-24", section.columnWidth === section.minColumnWidth,
              "largeur=" + section.columnWidth)
        check("jour-glissable-24", section.scrollsHorizontally === true,
              "colonnes=" + section.slicesList.length)
        // Deux tranches : la journee tient dans la section, il n'y a donc rien a
        // glisser. Le scroll n'est pas un geste permanent pose sous la meteo, il
        // apparait quand le contenu deborde — et la place disponible va aux
        // colonnes au lieu de rester vide.
        fauxReglages.todayWeatherSlices = 2
        check("jour-non-glisse-2", section.scrollsHorizontally === false
                                   && section.columnWidth > section.minColumnWidth,
              "largeur=" + section.columnWidth)
        fauxReglages.todayWeatherSlices = 24

        // Les heures demandees par le mainteneur (06:00 a 21:00) : les tranches
        // ouvertes apres la derniere heure ne sont pas montees.
        fauxReglages.todayWeatherStartHour = 6
        fauxReglages.todayWeatherEndHour = 21
        check("reglage-heures-suivi", section.slicesList.length === 15
                                      && section.slicesList[0].hour === 6
                                      && section.slicesList[14].hour === 20,
              "n=" + section.slicesList.length + " " + heures(section.slicesList))
        fauxReglages.todayWeatherStartHour = 0
        fauxReglages.todayWeatherEndHour = 24

        // The arrow of the wind, measured on the drawing object itself: the
        // rule is under test in tools/tests/, but that the section's ink reaches
        // it and that an absent reading draws nothing is only visible here.
        var fleche = arrowComponent.createObject(racine, { dir: "SW" })
        check("fleche-vent-tour", fleche !== null && fleche.turn === 45 && fleche.known === true,
              fleche ? "tour=" + fleche.turn : "creation impossible")
        var flecheVide = arrowComponent.createObject(racine, { dir: "" })
        check("fleche-vent-absente", flecheVide !== null && flecheVide.known === false,
              flecheVide ? "connue=" + flecheVide.known : "creation impossible")

        // --- les passees restent visibles, attenuees ---------------------
        var passeesJustes = true
        for (var i = 0; i < section.slicesList.length; i++)
            if (section.slicesList[i].past !== (i < heureCourante))
                passeesJustes = false
        check("tranches-passees", passeesJustes === true, "heure=" + heureCourante)

        // --- la semaine -------------------------------------------------
        fauxReglages.todayWeatherWeekly = true
        check("bascule-hebdo", section.weekly === true)
        check("semaine-cinq-jours", section.weekList.length === 5,
              "n=" + section.weekList.length)
        var jour0 = section.weekList[0]
        check("semaine-minuit", jour0 && jour0.dayUtcMs === minuitLocal,
              jour0 ? "ms=" + jour0.dayUtcMs + " attendu=" + minuitLocal : "rien")
        // The fixture's first day runs from 10 degrees at midnight to 33 at
        // 23:00, so the extremes are the day's first and last readings — a
        // single mean would hide the frost.
        check("semaine-extremes", jour0 && jour0.tempMin === "10" && jour0.tempMax === "33",
              jour0 ? "min=" + jour0.tempMin + " max=" + jour0.tempMax : "rien")
        check("semaine-vent", jour0 && jour0.windSpeed === "24" && jour0.windDir === "NW",
              jour0 ? "vent=" + jour0.windSpeed + " " + jour0.windDir : "rien")
        check("semaine-comptee", jour0 && jour0.count === 24,
              jour0 ? "count=" + jour0.count : "rien")

        // --- le jour que la page deplace --------------------------------
        section.dayOffset = 1
        check("jour-suivant-tranches", section.slicesList.length === 8
                                       && section.slicesList[0].hour === 0
                                       && section.slicesList[7].hour === 21,
              "n=" + section.slicesList.length + " " + heures(section.slicesList))
        check("jour-suivant-semaine", section.weekList.length === 4
                                      && section.weekList[0].dayUtcMs
                                         === minuitLocal + 86400000,
              "n=" + section.weekList.length)
        check("jour-suivant-extremes", section.weekList[0].tempMin === "20"
                                       && section.weekList[0].tempMax === "27",
              "min=" + section.weekList[0].tempMin + " max=" + section.weekList[0].tempMax)
        // Un autre jour que celui de l'horloge n'a pas de « maintenant » :
        // ni colonne du jour ni rangee de la semaine ne doit etre surlignee.
        check("jour-suivant-sans-colonne", section.nowIndex === -1,
              "index=" + section.nowIndex)
        check("jour-suivant-sans-rangee", section.weekNowIndex === -1,
              "index=" + section.weekNowIndex)

        // Un jour hors de la reponse : rien, et surtout rien d'invente.
        section.dayOffset = 30
        check("jour-hors-reponse", section.slicesList.length === 0
                                   && section.weekList.length === 0,
              "colonnes=" + section.slicesList.length + " rangees=" + section.weekList.length)
        section.dayOffset = 0
        check("retour-aujourdhui", section.slicesList.length === 24,
              "n=" + section.slicesList.length)
        check("retour-surbrillance", section.nowIndex === heureCourante
                                     && section.weekNowIndex === 0,
              "col=" + section.nowIndex + " rangee=" + section.weekNowIndex)

        // --- l'abonnement, du cote de la source partagee ----------------
        fauxReglages.todayWeatherWeekly = false
        section.viewActive = true
        check("affichee-abonnee", fausseSource.attached === true,
              "attaches=" + fausseSource.attachCount)
        check("affichee-dessinee", section.slicesList.length === 24
                                   && section.height > 0,
              "n=" + section.slicesList.length + " h=" + section.height)
        section.viewActive = false
        check("masquee-cle-rendue", fausseSource.attached === false)

        console.log("SUMMARY checks=" + checks + " failures=" + failures)
        // Un qmlscene qui ne quitte pas est une erreur pour le script: il ne
        // s'arrete que quand le timeout le tue, et la cible est comptee sans
        // resume (mesure du 30 decembre: rc 124 avec 33 checks verts).
        Qt.quit()
    }
}
