// Today page rules (qml/pages/today/TodayRules.js).
//
// The « Aujourd'hui » page decides in pure JavaScript which sections are shown
// and in which order, what its cached copies are worth, and what the zero bilan
// of an empty day counts. None of this is reachable on a device before runtime,
// and CI only compiles QML (AGENTS.md): the rules live in TodayRules.js so this
// harness can assert them.
//
// The cases that matter most are the dirty inputs: todaySectionOrder is user
// data (empty, partial, duplicated, unknown names, non-strings) and must never
// make the page throw or lose a section; and decision Q3 keeps zero counts in
// the bilan instead of a "free day" message.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const Rules = loadLibrary("qml/pages/today/TodayRules.js",
                          ["DEFAULT_ORDER", "normaliseOrder",
                           "visibleSections", "copyState", "bilanParts"])

const DEFAULT = ["agenda", "weather", "calls", "messages", "favorites"]

export default {
    // L'ordre par defaut du design quand le reglage est vide ou absent.
    "ordre par defaut si lordre est vide ou absent": () => {
        assert.deepEqual(Rules.normaliseOrder(undefined), DEFAULT)
        assert.deepEqual(Rules.normaliseOrder(null), DEFAULT)
        assert.deepEqual(Rules.normaliseOrder([]), DEFAULT)
        assert.deepEqual(Rules.normaliseOrder("agenda"), DEFAULT)
        assert.deepEqual(Rules.normaliseOrder(42), DEFAULT)
        assert.deepEqual(Rules.DEFAULT_ORDER, DEFAULT)
    },

    // L'ordre choisi par l'utilisateur est respecte tel quel.
    "ordre personnalise respecte": () => {
        assert.deepEqual(
            Rules.normaliseOrder(["favorites", "messages", "agenda", "weather", "calls"]),
            ["favorites", "messages", "agenda", "weather", "calls"])
        assert.deepEqual(Rules.normaliseOrder(["calls", "weather"]),
                         ["calls", "weather", "agenda", "messages", "favorites"])
    },

    // Un nom en double n'apparait qu'une fois, a sa premiere position.
    "doublons retires": () => {
        assert.deepEqual(Rules.normaliseOrder(["agenda", "agenda", "agenda"]),
                         ["agenda", "weather", "calls", "messages", "favorites"])
        assert.deepEqual(
            Rules.normaliseOrder(["calls", "agenda", "calls", "favorites", "agenda"]),
            ["calls", "agenda", "favorites", "weather", "messages"])
    },

    // Un nom inconnu ou non textuel est ignore sans lever.
    "noms inconnus ignores": () => {
        assert.deepEqual(Rules.normaliseOrder(["agenda", "meteo", "weather", null, 3, {}]),
                         ["agenda", "weather", "calls", "messages", "favorites"])
        assert.deepEqual(Rules.normaliseOrder(["???", true]), DEFAULT)
    },

    // Les noms absents sont ajoutes a la fin, dans l'ordre par defaut.
    "noms manquants ajoutes dans lordre par defaut": () => {
        assert.deepEqual(Rules.normaliseOrder(["messages"]),
                         ["messages", "agenda", "weather", "calls", "favorites"])
        assert.deepEqual(Rules.normaliseOrder(["favorites", "weather"]),
                         ["favorites", "weather", "agenda", "calls", "messages"])
    },

    // La regle des tableaux QML (AGENTS.md 4) : le tableau d'entree n'est jamais
    // modifie, la fonction rend toujours une liste neuve.
    "lordre dentree nest pas modifie": () => {
        const before = ["calls", "agenda", "calls"]
        const copy = before.slice()
        const result = Rules.normaliseOrder(before)
        assert.deepEqual(before, copy)
        assert.notEqual(result, before)
        const empty = []
        const fromEmpty = Rules.normaliseOrder(empty)
        assert.notEqual(fromEmpty, empty)
        assert.deepEqual(empty, [])
    },

    // Tout affiche et disponible : les cinq sections dans l'ordre normalise.
    "visibleSections garde les cinq sections dans lordre": () => {
        assert.deepEqual(
            Rules.visibleSections(["messages", "agenda"], {}, {}),
            ["messages", "agenda", "weather", "calls", "favorites"])
        assert.deepEqual(
            Rules.visibleSections(undefined,
                                  { agenda: true, weather: true, calls: true,
                                    messages: true, favorites: true },
                                  { agenda: true, weather: true, calls: true,
                                    messages: true }),
            DEFAULT)
    },

    // Une section desactivee dans les reglages disparait, les autres restent.
    "section desactivee absente": () => {
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, { weather: false }, {}),
            ["agenda", "calls", "messages", "favorites"])
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, { agenda: true }, {}),
            DEFAULT)
    },

    // Une section que la plateforme ne fournit pas disparait, meme si son
    // reglage est actif.
    "section indisponible absente": () => {
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, {}, { calls: false, messages: false }),
            ["agenda", "weather", "favorites"])
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, { calls: true }, { calls: false }),
            ["agenda", "weather", "messages", "favorites"])
    },

    // Toutes masquees ou indisponibles : liste vide, la page montrera son
    // EmptyStateMessage (design Q3).
    "tout desactive donne une liste vide": () => {
        assert.deepEqual(
            Rules.visibleSections(DEFAULT,
                                  { agenda: false, weather: false, calls: false,
                                    messages: false, favorites: false }, {}),
            [])
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, {},
                                  { agenda: false, weather: false, calls: false,
                                    messages: false, favorites: false }),
            [])
    },

    // L'ordre personnalise est respecte aussi apres filtrage.
    "visibleSections respecte lordre personnalise": () => {
        assert.deepEqual(
            Rules.visibleSections(["favorites", "calls", "weather"],
                                  { weather: false },
                                  { favorites: false }),
            ["calls", "agenda", "messages"])
    },

    // Un horodatage absent ou invalide signifie : aucune copie en cache.
    "copyState aucune copie si horodatage invalide": () => {
        assert.equal(Rules.copyState(0, 1000, 60000), "none")
        assert.equal(Rules.copyState(-5, 1000, 60000), "none")
        assert.equal(Rules.copyState(NaN, 1000, 60000), "none")
        assert.equal(Rules.copyState(undefined, 1000, 60000), "none")
        assert.equal(Rules.copyState(null, 1000, 60000), "none")
        assert.equal(Rules.copyState("100", 1000, 60000), "none")
        assert.equal(Rules.copyState(Infinity, 1000, 60000), "none")
    },

    // Copie fraiche, et exactement a la limite elle reste fraiche.
    "copyState fraiche a la limite": () => {
        assert.equal(Rules.copyState(1000, 2000, 60000), "fresh")
        assert.equal(Rules.copyState(1000, 61000, 60000), "fresh")
    },

    // Un milliseconde au-dela de la limite, la copie est perimee (strictement).
    "copyState perimee au-dela de la limite": () => {
        assert.equal(Rules.copyState(1000, 61001, 60000), "stale")
        assert.equal(Rules.copyState(1000, 120000, 60000), "stale")
    },

    // Le bilan suit l'ordre des sections visibles, et les zeros restent
    // (decision Q3 : journee vide = bilan chiffre, pas « journee libre »).
    "bilanParts ordonne et garde les zeros": () => {
        assert.deepEqual(
            Rules.bilanParts(["agenda", "calls", "messages", "favorites"],
                             { agenda: 3, calls: 0, messages: 2, favorites: 5 }),
            [{ section: "agenda", count: 3 },
             { section: "calls", count: 0 },
             { section: "messages", count: 2 },
             { section: "favorites", count: 5 }])
        assert.deepEqual(
            Rules.bilanParts(["messages", "agenda"],
                             { agenda: 0, messages: 0 }),
            [{ section: "messages", count: 0 },
             { section: "agenda", count: 0 }])
    },

    // La meteo na pas de compteur et les sections absentes de counts sont
    // sautees, sans decaler les autres.
    "bilanParts saute la meteo et les compteurs absents": () => {
        assert.deepEqual(
            Rules.bilanParts(["agenda", "weather", "calls", "favorites"],
                             { agenda: 1, favorites: 2 }),
            [{ section: "agenda", count: 1 },
             { section: "favorites", count: 2 }])
        // Un compteur non numerique est ignore comme un compteur absent.
        assert.deepEqual(
            Rules.bilanParts(["agenda", "calls"], { agenda: "3" }),
            [])
    },

    // Aucune section visible : aucun bilan, la page gere l'etat vide.
    "bilanParts liste vide donne un bilan vide": () => {
        assert.deepEqual(Rules.bilanParts([], {}), [])
        assert.deepEqual(Rules.bilanParts([], { agenda: 2 }), [])
        assert.deepEqual(Rules.bilanParts(undefined, {}), [])
    }
}
