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
                           "attachView", "detachView"])

// The expression qml/widgets/Weather.qml carried, recopied from the file as it
// was before the extraction (kind substituted for the two hard-coded paths).
function endpointAvant(kind, city, unitsFormat, localeName, key) {
    return "https://api.openweathermap.org/data/2.5/" + kind + "?q=" + city
            + unitsFormat + "&lang=" + localeName.split("_")[0]
            + "&mode=xml&appid=" + key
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
    }
}
