// Weather source rules (qml/helpers/WeatherRules.js).
//
// The shared weather source decides two things that no device can check before
// runtime, and that CI does not check either (it only compiles QML): what a
// model is allowed to read, and which views are attached. The first decides
// whether an installation that shows no weather touches the network at all; the
// second decides whether it ever stops.
//
// The URL block is not a review of the design: it recopies the expression the
// widget built inline since the weather existed and runs both over the same
// matrix, so moving it into the source is proved equal to what it replaced,
// same motif as versions.test.mjs.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const Rules = loadLibrary("qml/helpers/WeatherRules.js",
                          ["endpoint", "language", "modelSource",
                           "attachView", "detachView", "parseUtc", "daySlots",
                           "firstDaySlots", "stepMinutes", "allowedSliceCounts",
                           "sliceDay", "weekDays", "DEFAULT_STEP_MINUTES",
                           "DEFAULT_SLICE_COUNT", "windBearing",
                           "windArrowRotation"])

// The expression qml/widgets/Weather.qml carried, recopied from the file as it
// was before the extraction (kind substituted for the two hard-coded paths).
function endpointAvant(kind, city, unitsFormat, localeName, key) {
    return "https://api.openweathermap.org/data/2.5/" + kind + "?q=" + city
            + unitsFormat + "&lang=" + localeName.split("_")[0]
            + "&mode=xml&appid=" + key
}

// Une journee de reponse du service : huit creneaux de trois heures, horodatees
// en UTC sans « Z ». Avec le decalage d'hiver de Paris (-60), cela fait des
// heures locales 01, 04, 07, 10, 13, 16, 19 et 22 — ce qui sert aussi a verifier
// qu'un creneau ne reste pas a l'heure UTC une fois affiche.
function creneaux(tempDepart) {
    return [0, 3, 6, 9, 12, 15, 18, 21].map((heure, i) => ({
        timefrom: "2026-12-29T" + String(heure).padStart(2, "0") + ":00:00",
        icon: i % 2 === 0 ? "01d" : "02d",
        temp: String(tempDepart + i),
        desc: "ciel " + i
    }))
}

// 24 releves horaires, hordates en UTC de minuit a 23:00: la journee complete
// que le mainteneur a demandee de tester le 29 decembre, affichee de 06:00 a
// 21:00. Avec le decalage d'hiver de Paris, les heures locales sont 01, 02, ...
// 00 — le premier releve du jour n'est donc pas a minuit local, ce qui verifie
// du meme coup qu'une colonne est etiquetee a l'heure de sa tranche.
function journee() {
    const PAD = n => String(n).padStart(2, "0")
    // Minuit a Paris, le 29 decembre, est 23:00 UTC la veille : c'est la
    // premiere horodate UTC de la journee demandee. Ecrire les horodatages a
    // partir de la, et non de minuit UTC, est ce qui fait que les 24 releves
    // tombent bien tous dans le meme jour local.
    const minuitParis = Date.UTC(2026, 11, 28, 23, 0, 0)
    return Array.from({ length: 24 }, (_, i) => {
        const utc = new Date(minuitParis + i * 3600000)
        return {
            timefrom: utc.getUTCFullYear() + "-" + PAD(utc.getUTCMonth() + 1)
                    + "-" + PAD(utc.getUTCDate()) + "T" + PAD(utc.getUTCHours()) + ":00:00",
            icon: i < 8 ? "04n" : (i < 18 ? "02d" : "03n"),
            temp: String(Math.round(6 + 5 * Math.sin(i / 24 * Math.PI * 2))),
            desc: "ciel " + i,
            windspeed: String(3 + (i % 5)),
            winddir: ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][i % 8],
            humidityvalue: String(60 + (i % 7) * 4)
        }
    })
}

const cities = ["Paris", "Paris,fr", "Sao Paulo,br", "Sète,fr"]
const units = ["&units=metric", "&units=imperial"]
const locales = ["fr_FR", "en_US", "de", "fr_FR.UTF-8"]
const keys = ["cle", ""]

export default {
    "url identique a l'expression du widget": () => {
        for (const kind of ["weather", "forecast"])
            for (const city of cities)
                for (const unitsFormat of units)
                    for (const localeName of locales)
                        for (const key of keys)
                            assert.equal(
                                Rules.endpoint(kind, city, unitsFormat,
                                               Rules.language(localeName), key),
                                endpointAvant(kind, city, unitsFormat, localeName, key),
                                "URL differente pour " + kind + " " + city)
    },

    // Le service ne connait que les tags a deux lettres ; un tag inconnu lui
    // fait renvoyer de l'anglais en silence.
    "langue coupee a lunderscore": () => {
        assert.equal(Rules.language("fr_FR"), "fr")
        assert.equal(Rules.language("pt_BR"), "pt")
        assert.equal(Rules.language("en"), "en")
        assert.equal(Rules.language(""), "")
    },

    // Le contrat du design §3 : la source ne telecharge pas pour personne.
    "aucune source sans vue attachee": () => {
        const end = "https://api.openweathermap.org/x"
        assert.equal(Rules.modelSource(end, false, true, true, false, "demo.xml"), "")
        // Attache mais avant le tour de boucle : la premiere image passe avant
        // la requete (le model se charge des qu'il recoit une source).
        assert.equal(Rules.modelSource(end, true, false, true, false, "demo.xml"), "")
        assert.equal(Rules.modelSource(end, true, true, true, false, "demo.xml"), end)
    },

    // Ni ville ni cle : rien a demander. Le guide visite lit un exemple
    // embarque ; n'importe qui d'autre ne lit rien, et voit le rappel a
    // configurer du widget.
    "exemple embarque seulement pendant la visite": () => {
        const end = "https://api.openweathermap.org/x"
        assert.equal(Rules.modelSource(end, true, true, false, true, "demo.xml"), "demo.xml")
        assert.equal(Rules.modelSource(end, true, true, false, false, "demo.xml"), "")
        // Configure, la visite ne change rien : le service reel repond.
        assert.equal(Rules.modelSource(end, true, true, true, true, "demo.xml"), end)
    },

    // Un attach() de trop est une dette que aucun detach() ne rembourse : la
    // source ne s'arrete plus. La liste rendue est donc identique quand la vue
    // y est deja.
    "double attachement ne change rien": () => {
        const view = { }
        const once = Rules.attachView([], view)
        assert.equal(once.length, 1)
        assert.equal(Rules.attachView(once, view), once)
        assert.equal(Rules.attachView(once, view).length, 1)
    },

    // La regle des tableaux QML (AGENTS.md 4) : push() sur une propriete ne
    // notifie aucune liaison, donc attachView rend une liste neuve.
    "attacher rend une liste neuve": () => {
        const before = []
        const after = Rules.attachView(before, { })
        assert.notEqual(after, before)
        assert.equal(before.length, 0)
        assert.equal(after.length, 1)
    },

    // Detacher une vue qui n'est pas la, ou une vue nulle, ne vide pas la liste
    // des autres : ce serait une coupure de rafraichissement silencieuse.
    "detacher ne touche pas les autres": () => {
        const a = { }
        const b = { }
        const both = Rules.attachView(Rules.attachView([], a), b)
        assert.equal(both.length, 2)
        const onlyB = Rules.detachView(both, a)
        assert.equal(onlyB.length, 1)
        assert.equal(onlyB[0], b)
        assert.equal(Rules.detachView(onlyB, { }).length, 1)
        assert.equal(Rules.detachView(onlyB, null).length, 1)
        assert.equal(Rules.detachView(onlyB, b).length, 0)
    },

    // Une vue nulle ne doit jamais entrer dans la liste : elle ne detachera
    // jamais, et la source resterait attachee pour rien.
    "vue nulle refusee": () => {
        const before = []
        assert.equal(Rules.attachView(before, null), before)
        assert.equal(Rules.attachView(before, undefined).length, 0)
    },

    // ---------------------------------------------------------------------
    // Les heures, puis le decoupage de la journee.
    //
    // Ce bloc a ete ecrit le 29 decembre : `parseUtc`, `daySlots` et
    // `firstDaySlots` etaient signalees « sous test » par le design de la page
    // « Aujourd'hui » et **ne l'etaient pas** — le harnais ne les chargeait meme
    // pas. La conversion UTC → heure locale est pourtant ce qui se casse le plus
    // facilement (un creneau de 23:00 UTC est deja demain a Paris), et c'est
    // maintenant la base du decoupage en tranches demande par le mainteneur.
    // ---------------------------------------------------------------------

    // Le service horodate en UTC, sans « Z » ; l'espace et le « Z » sont toleres
    // parce que d'anciennes donnees de demonstration les employaient. Un jour
    // inexistant n'est pas rattrape par `Date.UTC` : il est refuse.
    "parseUtc lit lUTC et refuse ce qui nest pas une date": () => {
        assert.equal(Rules.parseUtc("2026-12-29T12:00:00"), Date.UTC(2026, 11, 29, 12))
        assert.equal(Rules.parseUtc("2026-12-29 12:00:00"), Date.UTC(2026, 11, 29, 12))
        assert.equal(Rules.parseUtc(" 2026-12-29T12:00:00Z "), Date.UTC(2026, 11, 29, 12))
        assert.ok(isNaN(Rules.parseUtc("2030-02-30T00:00:00")))
        assert.ok(isNaN(Rules.parseUtc("demain")))
        assert.ok(isNaN(Rules.parseUtc("")))
        assert.ok(isNaN(Rules.parseUtc(42)))
        assert.ok(isNaN(Rules.parseUtc(null)))
    },

    // Les creneaux sont rendus a l'heure locale de l'appareil, triés, et le
    // creneau deja passe est marque. Le creneau de 23:00 UTC n'est plus du meme
    // jour local (minuit et demi a Paris) : il sort de la journee. C'est le cas
    // fragile que la tache M3.0 exigeait de couvrir.
    "daySlots convertit et garde la journee locale": () => {
        const maintenant = Date.UTC(2026, 11, 29, 14, 0, 0)
        const slots = Rules.daySlots([
            { timefrom: "2026-12-28T23:30:00", icon: "04d", temp: "5" },
            { timefrom: "2026-12-29T00:30:00", icon: "03d", temp: "6" },
            { timefrom: "2026-12-29T12:00:00", icon: "01d", temp: "8" },
            { timefrom: "2026-12-29T20:00:00", icon: "02d", temp: "7" },
            { timefrom: "2026-12-29T23:00:00", icon: "04d", temp: "4" }
        ], maintenant, -60)
        assert.deepEqual(slots.map(s => s.hour), [0, 1, 13, 21])
        assert.deepEqual(slots.map(s => s.minute), [30, 30, 0, 0])
        assert.deepEqual(slots.map(s => s.past), [true, true, true, false])
        assert.equal(slots[2].icon, "01d")
    },

    // Une entree sans horodatage, un horodatage invente, une entree nulle : rien
    // ne leve, et la journee ne se remplit pas de trous.
    "daySlots ignore les entrees salees": () => {
        const maintenant = Date.UTC(2026, 11, 29, 14, 0, 0)
        assert.deepEqual(Rules.daySlots([null, {}, { timefrom: "pas une date" },
                                        { timefrom: "2030-02-30T00:00:00" }],
                                       maintenant, -60), [])
        assert.deepEqual(Rules.daySlots(undefined, maintenant, -60), [])
        assert.deepEqual(Rules.daySlots("x", maintenant, -60), [])
    },

    // La demonstration embarquee date de 2030 : « aujourd'hui » n'y matcherait
    // rien, donc la premiere journee presente est utilisee, et aucune de ses
    // plages n'est dite passee.
    "firstDaySlots prend la premiere journee": () => {
        const slots = Rules.firstDaySlots([
            { timefrom: "2030-01-01T09:00:00", icon: "01d", temp: "3" },
            { timefrom: "2030-01-01T12:00:00", icon: "02d", temp: "4" },
            { timefrom: "2030-01-02T09:00:00", icon: "01d", temp: "2" }
        ], -60)
        assert.deepEqual(slots.map(s => s.hour), [10, 13])
        assert.deepEqual(slots.map(s => s.past), [false, false])
        assert.deepEqual(Rules.firstDaySlots([], -60), [])
    },

    // La precision du service est ce que deux reponses successives sont ecartees
    // de reellement : le plus petit trou. Un creneau manquant ne doit donc pas la
    // faire grossir (elle ne propose alors que des tranches trop grosses).
    "stepMinutes mesure le plus petit ecart": () => {
        assert.equal(Rules.stepMinutes(["2026-12-29T00:00:00", "2026-12-29T03:00:00",
                                       "2026-12-29T06:00:00"]), 180)
        assert.equal(Rules.stepMinutes(["2026-12-29T00:00:00", "2026-12-29T03:00:00",
                                       "2026-12-29T09:00:00"]), 180)
        assert.equal(Rules.stepMinutes(["2026-12-29T00:00:00", "2026-12-29T01:00:00"]), 60)
        assert.equal(Rules.stepMinutes(["2026-12-29T00:00:00"]), 0)
        assert.equal(Rules.stepMinutes([]), 0)
        assert.equal(Rules.stepMinutes(undefined), 0)
        assert.equal(Rules.stepMinutes(["rien", "2026-12-29T00:00:00"]), 0)
    },

    // Une tranche doit contenir un nombre entier de releves, au moins un, et un
    // nombre entier de tranches doit remplir le jour. Des donnees de trois heures
    // ne proposent donc jamais six colonnes de quatre heures.
    "allowedSliceCounts suit la precision des donnees": () => {
        assert.deepEqual(Rules.allowedSliceCounts(180), [1, 2, 4, 8])
        assert.deepEqual(Rules.allowedSliceCounts(60), [1, 2, 3, 4, 6, 8, 12, 24])
        assert.deepEqual(Rules.allowedSliceCounts(1440), [1])
        assert.deepEqual(Rules.allowedSliceCounts(90), [1, 2, 4, 8])
        // Aucune mesure : le pas du service gratuit, jamais une liste vide.
        assert.equal(Rules.DEFAULT_STEP_MINUTES, 180)
        assert.deepEqual(Rules.allowedSliceCounts(0), Rules.allowedSliceCounts(180))
        assert.deepEqual(Rules.allowedSliceCounts(undefined), Rules.allowedSliceCounts(180))
        for (const step of [60, 90, 180])
            for (const count of Rules.allowedSliceCounts(step)) {
                assert.equal(24 % count, 0)
                assert.equal(((24 / count) * 60) % step, 0)
            }
    },

    // Trois heures de donnees coupees en huit : une colonne par releve, l'heure
    // du releve, sa temperature, et rien d'invente.
    "sliceDay par defaut rend une colonne par releve": () => {
        const maintenant = Date.UTC(2026, 11, 29, 14, 0, 0)
        const slots = Rules.daySlots(creneaux(8), maintenant, -60)
        const tranches = Rules.sliceDay(slots, 8, 0, 24, maintenant)
        assert.equal(tranches.length, 8)
        // L'entete d'une colonne est l'heure ou la tranche **ouvre**, pas l'heure
        // du releve : avec huit tranches de trois heures, la journee commence a
        // minuit, meme si le premier releve local tombe a 01:00.
        assert.deepEqual(tranches.map(t => t.hour), [0, 3, 6, 9, 12, 15, 18, 21])
        assert.deepEqual(tranches.map(t => t.count), [1, 1, 1, 1, 1, 1, 1, 1])
        assert.deepEqual(tranches.map(t => t.temp), slots.map(s => s.temp))
        // Il est 15:00 locaux : la tranche 12:00-15:00 vient de finir, celle de
        // 15:00 est donc la premiere qui ne soit pas passee.
        assert.deepEqual(tranches.map(t => t.past), [true, true, true, true, true,
                                                     false, false, false])
    },

    // Couper en quatre fait des tranches de six heures : une colonne dit la
    // moyenne des releves qu'elle couvre, et le dessin est celui du releve le
    // plus proche du milieu de la tranche — le ciel de la tranche, pas celui de
    // sa premiere minute.
    "sliceDay moyenne les releves dune tranche": () => {
        const maintenant = Date.UTC(2026, 11, 29, 14, 0, 0)
        const slots = Rules.daySlots(creneaux(10), maintenant, -60)
        const tranches = Rules.sliceDay(slots, 4, 0, 24, maintenant)
        assert.equal(tranches.length, 4)
        assert.deepEqual(tranches.map(t => t.count), [2, 2, 2, 2])
        // Premiere tranche : 10 et 11 degres -> 10,5, arondi a 11.
        assert.equal(tranches[0].temp, "11")
        assert.equal(tranches[0].hour, 0)
        assert.deepEqual(tranches.map(t => t.hour), [0, 6, 12, 18])
        // Le releve de 04:00 est plus pres du milieu (03:00) que celui de 01:00.
        assert.equal(tranches[0].icon, "02d")
    },

    // « Autant de colonnes que de tranches », mais seulement entre l'heure de
    // debut et l'heure de fin choisies : la tranche qui ouvre a l'heure de fin
    // n'est pas montree, elle commence apres la fin demandee.
    "sliceDay borne la fenetre affichee": () => {
        const maintenant = Date.UTC(2026, 11, 29, 14, 0, 0)
        const slots = Rules.daySlots(creneaux(8), maintenant, -60)
        const tranches = Rules.sliceDay(slots, 8, 7, 13, maintenant)
        // Les tranches qui ouvrent a 09:00 et 12:00 sont dans la fenetre ; celle
        // de 06:00 en est hors (elle ouvre avant 07:00) et celle de 15:00 aussi.
        assert.deepEqual(tranches.map(t => t.hour), [9, 12])
    },

    // Une fenetre plus etroite qu'une tranche : rien n'ouvre « dedans », et la
    // section se dessinait vide — mesure du 30 decembre dans le conteneur de
    // demonstration, une colonne de 24 h demandee de 06:00 a 21:00 ne montrait
    // que le titre de la carte. C'est donc la tranche qui **contient** la
    // fenetre qui est montee, seule, et etiquetee a son heure d'ouverture : elle
    // ne fait pas semblant de commencer a 06:00.
    "sliceDay garde la colonne qui traverse une fenetre plus etroite quelle": () => {
        const maintenant = Date.UTC(2026, 11, 29, 12, 0, 0)
        const slots = Rules.daySlots(journee(), maintenant, -60)
        const tranches = Rules.sliceDay(slots, 1, 6, 21, maintenant)
        assert.equal(tranches.length, 1)
        assert.deepEqual(tranches.map(t => t.hour), [0])
        assert.equal(tranches[0].count, 24)
    },

    // La regle stricte garde son sens des qu'elle n'est pas vide : deux
    // tranches de douze heures demandees de 01:00 a 11:00 ne montrent pas celle
    // de 12:00, mais bien celle de 00:00, qui couvre la fenetre. Et 07:00-13:00
    // sur des tranches de trois heures reste 09:00 et 12:00.
    "sliceDay ne garde une traversante quen dernier recours": () => {
        const maintenant = Date.UTC(2026, 11, 29, 12, 0, 0)
        const slots = Rules.daySlots(journee(), maintenant, -60)
        assert.deepEqual(Rules.sliceDay(slots, 2, 1, 11, maintenant).map(t => t.hour), [0])
        const huit = Rules.daySlots(creneaux(10), maintenant, -60)
        assert.deepEqual(Rules.sliceDay(huit, 8, 7, 13, maintenant).map(t => t.hour),
                         [9, 12])
    },

    // Minuit a minuit est le reglage par defaut ; une fenetre qui ne peut rien
    // vouloir dire (18 h vers 8 h, c'est la nuit, pas aujourd'hui) retombe sur la
    // journee entiere plutot que de vider la rangee.
    "sliceDay sans reglage montre toute la journee": () => {
        const maintenant = Date.UTC(2026, 11, 29, 14, 0, 0)
        const slots = Rules.daySlots(creneaux(8), maintenant, -60)
        const complete = Rules.sliceDay(slots, 8, 0, 24, maintenant)
        assert.deepEqual(Rules.sliceDay(slots, 8, undefined, undefined, maintenant), complete)
        assert.deepEqual(Rules.sliceDay(slots, 8, 18, 8, maintenant), complete)
        assert.deepEqual(Rules.sliceDay(slots, 8, "7", "13", maintenant), complete)
        assert.deepEqual(Rules.sliceDay(slots, 8, 0, 24, maintenant), complete)
    },

    // Une tranche sans releve ne se dessine pas : une colonne vide se lirait
    // comme un trou dans la reponse du service.
    "sliceDay ne dessine pas une tranche vide": () => {
        const maintenant = Date.UTC(2026, 11, 29, 14, 0, 0)
        const slots = Rules.daySlots([
            { timefrom: "2026-12-29T00:00:00", icon: "01d", temp: "6" },
            { timefrom: "2026-12-29T21:00:00", icon: "02d", temp: "3" }
        ], maintenant, -60)
        const tranches = Rules.sliceDay(slots, 24, 0, 24, maintenant)
        assert.deepEqual(tranches.map(t => t.hour), [1, 22])
    },

    // La tranche que la journee traverse reste claire : elle est finie quand elle
    // est passee, pas quand son premier releve l'est. C'est ce qui fait que la
    // premiere tranche non passee est bien « Maintenant ».
    "sliceDay dit passee une tranche finie": () => {
        const slots = Rules.daySlots(creneaux(8), Date.UTC(2026, 11, 29, 14, 0, 0), -60)
        // 14:30 UTC = 15:30 locaux : la tranche 15:00-18:00 est en cours, bien que
        // son releve de 16:00 n'ait pas encore eu lieu et que celui de 13:00 soit
        // passe. La tranche 12:00-15:00, elle, est finie.
        const tranches = Rules.sliceDay(slots, 8, 0, 24, Date.UTC(2026, 11, 29, 14, 30, 0))
        assert.equal(tranches.find(t => t.hour === 15).past, false)
        assert.equal(tranches.find(t => t.hour === 12).past, true)
        // Le lendemain a 01:00 locaux : la derniere tranche est finie elle aussi.
        const tard = Rules.sliceDay(slots, 8, 0, 24, Date.UTC(2026, 11, 30, 0, 0, 0))
        assert.deepEqual(tard.map(t => t.past), [true, true, true, true,
                                                 true, true, true, true])
    },

    // Un decoupage impossible (cinq tranches ne remplissent pas le jour, un texte
    // n'est pas un nombre) retombe sur le reglage par defaut : la rangee se dessine,
    // et le reglage reste la seule chose a corriger.
    "sliceDay retombe sur huit si le decoupage est absurde": () => {
        const maintenant = Date.UTC(2026, 11, 29, 14, 0, 0)
        const slots = Rules.daySlots(creneaux(8), maintenant, -60)
        assert.equal(Rules.DEFAULT_SLICE_COUNT, 8)
        for (const count of [5, 7, -8, 0, 2.5, "8", null, undefined])
            assert.equal(Rules.sliceDay(slots, count, 0, 24, maintenant).length, 8)
        assert.deepEqual(Rules.sliceDay([], 4, 0, 24, maintenant), [])
        assert.deepEqual(Rules.sliceDay(undefined, 4, 0, 24, maintenant), [])
    },

    // ---------------------------------------------------------------------
    // Le jeu de 24 heures demande par le mainteneur (29 decembre) : une journee
    // complete de releves horaires, affichee de 06:00 a 21:00.
    //
    // C'est le cas ou le decoupage se casse : le pas mesure est 60, donc toutes
    // les colonnes sont autorisees, et la fenetre ne commence pas a minuit — ce
    // qui verifie du meme coup que la premiere colonne n'est pas annee a
    // l'heure du premier releve (01:00 locaux) mais a la premiere tranche de la
    // journee.
    // ---------------------------------------------------------------------

    // Le pas d'une journee horaire est mesure a 60 minutes, ce qui ouvre toutes
    // les decoupes divisant le jour : c'est ce qui rend le reglage libre ici.
    "une journee horaire autorise toutes les decoupes": () => {
        assert.equal(Rules.stepMinutes(journee().map(e => e.timefrom)), 60)
        assert.deepEqual(Rules.allowedSliceCounts(60), [1, 2, 3, 4, 6, 8, 12, 24])
    },

    // 24 heures de donnees, une colonne par heure, de 06:00 a 21:00 : 15
    // colonnees, etiquetees 06 a 20 — la tranche de 21:00 ouvrirait apres la fin
    // demandee. Chacune porte son icone, sa temperature, son vent et son
    // humidite, ce que la rangee affiche.
    "24 heures de donnees de 6h a 21h": () => {
        const maintenant = Date.UTC(2026, 11, 29, 12, 0, 0)
        const slots = Rules.daySlots(journee(), maintenant, -60)
        assert.equal(slots.length, 24)
        const tranches = Rules.sliceDay(slots, 24, 6, 21, maintenant)
        assert.equal(tranches.length, 15)
        assert.deepEqual(tranches.map(t => t.hour),
                         [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20])
        assert.deepEqual(tranches.map(t => t.minute), new Array(15).fill(0))
        assert.deepEqual(tranches.map(t => t.count), new Array(15).fill(1))
        // Une colonne dit ce qu'elle doit dire : temperature, vent (force et
        // orientation), humidite.
        for (const t of tranches) {
            assert.notEqual(t.temp, "")
            assert.notEqual(t.windSpeed, "")
            assert.notEqual(t.windDir, "")
            assert.notEqual(t.humidity, "")
            assert.match(t.icon, /^\d\d[dn]$/)
        }
        // Il est 13:00 locaux : les tranches d'avant sont passees, les autres non.
        assert.equal(tranches[0].past, true)
        assert.equal(tranches.find(t => t.hour === 13).past, false)
        assert.equal(tranches[tranches.length - 1].past, false)
    },

    // Memes donnees, meme fenetre, mais coupees en deux heures par colonne : huit
    // colonnees qui couvrent 06:00 a 21:00, chacune disant la moyenne des deux
    // releves qu'elle contient et le dessin de celui du milieu.
    "24 heures de donnees en tranches de deux heures": () => {
        const maintenant = Date.UTC(2026, 11, 29, 12, 0, 0)
        const slots = Rules.daySlots(journee(), maintenant, -60)
        const tranches = Rules.sliceDay(slots, 12, 6, 21, maintenant)
        assert.deepEqual(tranches.map(t => t.hour), [6, 8, 10, 12, 14, 16, 18, 20])
        assert.deepEqual(tranches.map(t => t.count), new Array(8).fill(2))
        // Le vent annonce est la plus forte des deux lectures, pas leur moyenne.
        for (const t of tranches)
            assert.ok(Number(t.windSpeed) >= 3 && Number(t.windSpeed) <= 7)
    },

    // La vue hebdomadaire : une rangee par jour, jusqu'a sept. Le service
    // gratuit ne repond que sur environ cinq jours, donc une semaine complete
    // n'existe pas toujours — et la regle le dit en omettant le jour, jamais en
    // inventant un releve.
    "weekDays donne une rangee par jour": () => {
        const maintenant = Date.UTC(2026, 11, 29, 12, 0, 0)
        const troisJours = []
        for (let jour = 0; jour < 3; jour++)
            for (let h = 0; h < 24; h++)
                troisJours.push({
                    timefrom: "2026-12-" + String(29 + jour).padStart(2, "0")
                            + "T" + String(h).padStart(2, "0") + ":00:00",
                    icon: h === 12 ? "01d" : "04n",
                    temp: String(3 + jour + (h > 6 && h < 18 ? 6 : 0)),
                    desc: "jour " + jour,
                    windspeed: String(2 + jour),
                    winddir: "W",
                    humidityvalue: "70"
                })
        const jours = Rules.weekDays(troisJours, maintenant, 0, 0, 7)
        assert.equal(jours.length, 3, "le quatrieme jour n'est pas repondu")
        assert.deepEqual(jours.map(j => j.count), [24, 24, 24])
        assert.deepEqual(jours.map(j => j.tempMin), ["3", "4", "5"])
        assert.deepEqual(jours.map(j => j.tempMax), ["9", "10", "11"])
        assert.deepEqual(jours.map(j => j.icon), ["01d", "01d", "01d"])
        assert.deepEqual(jours.map(j => j.windSpeed), ["2", "3", "4"])
        // Le jour est un vrai instant de minuit local : ses champs UTC lus a
        // l'heure de l'appareil donnent le bon quantieme.
        const premier = new Date(jours[0].dayUtcMs)
        assert.equal(premier.getUTCDate(), 29)
        assert.equal(premier.getUTCHours(), 0)
    },

    // Une vue qui commence demain (le deplacement dans le temps de la page)
    // commence la premiere rangee au surlendemain de la reponse ; une reponse
    // vide ou un mauvais argument ne levent rien.
    "weekDays decale et refuse ce qui nest pas une reponse": () => {
        const maintenant = Date.UTC(2026, 11, 29, 12, 0, 0)
        const deux = []
        for (let h = 0; h < 24; h++) {
            deux.push({ timefrom: "2026-12-29T" + String(h).padStart(2, "0") + ":00:00",
                        icon: "02d", temp: "5", windspeed: "4", winddir: "N",
                        humidityvalue: "80" })
            deux.push({ timefrom: "2026-12-30T" + String(h).padStart(2, "0") + ":00:00",
                        icon: "03d", temp: "7", windspeed: "9", winddir: "S",
                        humidityvalue: "60" })
        }
        assert.equal(Rules.weekDays(deux, maintenant, 0, 1, 7).length, 1)
        const demain = Rules.weekDays(deux, maintenant, 0, 1, 7)[0]
        assert.equal(demain.tempMin, "7")
        assert.equal(demain.windSpeed, "9")
        assert.deepEqual(Rules.weekDays(undefined, maintenant, 0, 0, 7), [])
        assert.deepEqual(Rules.weekDays([], maintenant, 0, 0, 7), [])
    },

    // Une journee dont aucun releve n'a de temperature lisible ne fait pas de
    // rangee : une ligne « - / - » se lirait comme une prevision reussie.
    "weekDays ignore un jour sans temperature": () => {
        const maintenant = Date.UTC(2026, 11, 29, 12, 0, 0)
        const sansTemp = []
        for (let h = 0; h < 24; h++)
            sansTemp.push({ timefrom: "2026-12-29T" + String(h).padStart(2, "0") + ":00:00",
                            icon: "02d", temp: "", humidityvalue: "" })
        assert.deepEqual(Rules.weekDays(sansTemp, maintenant, 0, 0, 7), [])
    },

    // La fleche de vent (demandee sur l'appareil le 30 decembre : « remplacer le
    // texte de la direction du vent par des fleches »). Le code du service dit
    // D'OU vient le vent ; une fleche qui tourne de 0 degre pointe vers le haut,
    // donc vers le nord : un vent du sud (S) ne tourne pas du tout, un vent du
    // nord (N) fait demi-tour, et un vent du sud-ouest (SW) part de 45 degres a
    // droite. C'est la seule convention qui lise juste a l'oeil nu ; l'autre
    // moitie de la question est ce que le code designe, et le service le dit.
    "windArrowRotation tourne la fleche la ou l'air va": () => {
        assert.equal(Rules.windArrowRotation("S"), 0)
        assert.equal(Rules.windArrowRotation("N"), 180)
        assert.equal(Rules.windArrowRotation("SW"), 45)
        assert.equal(Rules.windArrowRotation("E"), 270)
        // Les seize codes du service tournent regulierement de 22,5 degres.
        assert.equal(Rules.windBearing("NNE"), 22.5)
        assert.equal(Rules.windBearing("NNW"), 337.5)
        // Le service repond en majuscules, mais une valeur saisie ou reprise
        // d'ailleurs ne doit pas empecher le dessin.
        assert.equal(Rules.windArrowRotation(" ne "), 225)
    },

    // Un vent que personne n'a releve ne doit pointer nulle part : la vue
    // n'imprime aucune fleche la ou `windArrowRotation` dit null.
    "windArrowRotation refuse un code inconnu": () => {
        assert.equal(Rules.windArrowRotation(""), null)
        assert.equal(Rules.windArrowRotation("   "), null)
        assert.equal(Rules.windArrowRotation("X"), null)
        assert.equal(Rules.windArrowRotation(undefined), null)
        assert.equal(Rules.windArrowRotation(12), null)
        // Un code qui existe sur l'objet mais pas sur la boussole : la lookup
        // ne doit pas tomber sur le prototype.
        assert.equal(Rules.windArrowRotation("constructor"), null)
        assert.equal(Rules.windArrowRotation("toString"), null)
    }
}
