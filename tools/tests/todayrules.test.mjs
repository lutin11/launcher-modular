// Today page rules (qml/pages/today/TodayRules.js).
//
// The « Aujourd'hui » page decides in pure JavaScript which sections are shown
// and in which order, what its cached copies are worth, what the zero bilan of
// an empty day counts, which tile of the hourly row is named « Now », and which
// alarms of the phone ring on the day the header shows. None
// of this is reachable on a device before runtime, and CI only compiles QML
// (AGENTS.md): the rules live in TodayRules.js so this harness can assert them.
//
// The cases that matter most are the dirty inputs: todaySectionOrder is user
// data (empty, partial, duplicated, unknown names, non-strings) and must never
// make the page throw or lose a section; and decision Q3 keeps zero counts in
// the bilan instead of a "free day" message.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const Rules = loadLibrary("qml/pages/today/TodayRules.js",
                          ["DEFAULT_ORDER", "normaliseOrder",
                           "visibleSections", "copyState", "bilanParts",
                           "nowSlotIndex", "highlightedIndex", "historyDayRange",
                           "alarmRingsOnDay", "sortAlarmRows"])

// La météo est première depuis le 29 décembre (demande du mainteneur sur
// l'appareil : la journée s'ouvre sur le ciel). Les alarmes suivent l'agenda
// depuis le 30 décembre (mainteneur : lister les alarmes du jour). Un ordre
// enregistré par une version précédente garde sa séquence, normaliseOrder ne
// fait que combler — une installation existante reçoit donc les alarmes a la
// fin de sa liste.
const DEFAULT = ["weather", "agenda", "alarms", "calls", "messages"]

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
            Rules.normaliseOrder(["messages", "calls", "agenda", "weather"]),
            ["messages", "calls", "agenda", "weather", "alarms"])
        assert.deepEqual(Rules.normaliseOrder(["calls", "weather"]),
                         ["calls", "weather", "agenda", "alarms", "messages"])
    },

    // Un nom en double n'apparait qu'une fois, a sa premiere position.
    "doublons retires": () => {
        assert.deepEqual(Rules.normaliseOrder(["agenda", "agenda", "agenda"]),
                         ["agenda", "weather", "alarms", "calls", "messages"])
        assert.deepEqual(
            Rules.normaliseOrder(["calls", "agenda", "calls", "messages", "agenda"]),
            ["calls", "agenda", "messages", "weather", "alarms"])
    },

    // Un nom inconnu ou non textuel est ignore sans lever. « favorites » est
    // inconnu depuis le 29 decembre (la section est sortie de la page) : un
    // ordre enregistre par une version precedente la perd tout simplement, au
    // lieu de menager un hote sans fichier a charger.
    "noms inconnus et section retiree ignores": () => {
        assert.deepEqual(Rules.normaliseOrder(["agenda", "meteo", "weather", null, 3, {}]),
                         ["agenda", "weather", "alarms", "calls", "messages"])
        assert.deepEqual(Rules.normaliseOrder(["???", true]), DEFAULT)
        assert.deepEqual(Rules.normaliseOrder(["favorites", "agenda", "weather",
                                               "calls", "messages"]),
                         ["agenda", "weather", "calls", "messages", "alarms"])
        assert.deepEqual(Rules.normaliseOrder(["favorites", "messages"]),
                         ["messages", "weather", "agenda", "alarms", "calls"])
    },

    // Les noms absents sont ajoutes a la fin, dans l'ordre par defaut.
    "noms manquants ajoutes dans lordre par defaut": () => {
        assert.deepEqual(Rules.normaliseOrder(["messages"]),
                         ["messages", "weather", "agenda", "alarms", "calls"])
        assert.deepEqual(Rules.normaliseOrder(["weather"]),
                         ["weather", "agenda", "alarms", "calls", "messages"])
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
            ["messages", "agenda", "weather", "alarms", "calls"])
        assert.deepEqual(
            Rules.visibleSections(undefined,
                                  { agenda: true, weather: true, calls: true,
                                    messages: true },
                                  { agenda: true, weather: true }),
            DEFAULT)
    },

    // Une section desactivee dans les reglages disparait, les autres restent.
    "section desactivee absente": () => {
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, { weather: false }, {}),
            ["agenda", "alarms", "calls", "messages"])
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, { agenda: true }, {}),
            DEFAULT)
    },

    // Une section que la plateforme ne fournit pas disparait, meme si son
    // reglage est actif.
    "section indisponible absente": () => {
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, {}, { calls: false, messages: false }),
            ["weather", "agenda", "alarms"])
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, { calls: true }, { calls: false }),
            ["weather", "agenda", "alarms", "messages"])
    },

    // Toutes masquees ou indisponibles : liste vide, la page dira elle-meme
    // qu'elle est eteinte (design Q3).
    "tout desactive donne une liste vide": () => {
        assert.deepEqual(
            Rules.visibleSections(DEFAULT,
                                  { agenda: false, weather: false, alarms: false,
                                    calls: false, messages: false }, {}),
            [])
        assert.deepEqual(
            Rules.visibleSections(DEFAULT, {},
                                  { agenda: false, weather: false, alarms: false,
                                    calls: false, messages: false }),
            [])
    },

    // L'ordre personnalise est respecte aussi apres filtrage.
    "visibleSections respecte lordre personnalise": () => {
        assert.deepEqual(
            Rules.visibleSections(["calls", "weather"], { weather: false },
                                  { calls: false }),
            ["agenda", "alarms", "messages"])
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

    // Le tuile nommee « Maintenant » est la premiere qui n'est pas passee :
    // c'est la prochaine plage, celle que le regard cherche.
    "nowSlotIndex designe la premiere plage a venir": () => {
        assert.equal(Rules.nowSlotIndex([{ past: true }, { past: true },
                                         { past: false }, { past: false }]), 2)
        assert.equal(Rules.nowSlotIndex([{ past: false }]), 0)
    },

    // Le soir, toutes les plages du jour sont derriere nous : aucune ne porte le
    // nom, la rangee garde ses heures.
    "nowSlotIndex rend -1 quand la journee est passee": () => {
        assert.equal(Rules.nowSlotIndex([{ past: true }, { past: true }]), -1)
        assert.equal(Rules.nowSlotIndex([]), -1)
    },

    // Entreees salies : rien ne leve, et une plage sans champ past n'est pas
    // comptee passee (elle reste une plage a venir).
    "nowSlotIndex ignore ce qui nest pas une plage": () => {
        assert.equal(Rules.nowSlotIndex(undefined), -1)
        assert.equal(Rules.nowSlotIndex(null), -1)
        assert.equal(Rules.nowSlotIndex("x"), -1)
        assert.equal(Rules.nowSlotIndex([null, { past: true }, {}]), 2)
    },

    // Un autre jour que celui de l'horloge n'a pas de « maintenant » : ni
    // colonne du jour ni ligne de la semaine ne doit etre mise en avant
    // (demande du mainteneur, 30 decembre 2026).
    "highlightedIndex ne surligne que le jour courant": () => {
        assert.equal(Rules.highlightedIndex(2, 0), 2)
        assert.equal(Rules.highlightedIndex(0, 0), 0)
        assert.equal(Rules.highlightedIndex(2, 1), -1)
        assert.equal(Rules.highlightedIndex(2, -1), -1)
        assert.equal(Rules.highlightedIndex(0, 3), -1)
        assert.equal(Rules.highlightedIndex(-1, 0), -1)
        assert.equal(Rules.highlightedIndex("2", 0), -1)
        assert.equal(Rules.highlightedIndex(2, undefined), -1)
        assert.equal(Rules.highlightedIndex(2, NaN), -1)
    },

    // Les bornes du jour choisi pour le journal d'appels/messages suivent le
    // calendrier local : le service stocke et compare les horodatages en heure
    // locale (mesure du 30 decembre 2026 dans lm-demo, a Paris comme a Tokyo).
    "historyDayRange donne les bornes du jour local": () => {
        const previous = process.env.TZ
        try {
            process.env.TZ = "Europe/Paris"
            const now = Date.UTC(2026, 11, 19, 10, 0, 0) // 11:00 local
            assert.deepEqual(Rules.historyDayRange(now, 0),
                             { start: "2026-12-19 00:00:00",
                               end: "2026-12-20 00:00:00" })
            assert.deepEqual(Rules.historyDayRange(now, 1),
                             { start: "2026-12-20 00:00:00",
                               end: "2026-12-21 00:00:00" })
            assert.deepEqual(Rules.historyDayRange(now, -1),
                             { start: "2026-12-18 00:00:00",
                               end: "2026-12-19 00:00:00" })
            // Changement d'heure a Paris (29 mars 2026) : la journee dure 23 h,
            // mais le jour calendaire reste le 29 pour les deux bornes.
            assert.deepEqual(Rules.historyDayRange(Date.UTC(2026, 2, 29, 12, 0, 0), 0),
                             { start: "2026-03-29 00:00:00",
                               end: "2026-03-30 00:00:00" })
            // Une date illisible ne fabrique pas de bornes.
            assert.deepEqual(Rules.historyDayRange("pas une date", 0),
                             { start: "", end: "" })
        } finally {
            if (previous === undefined)
                delete process.env.TZ
            else
                process.env.TZ = previous
        }
    },

    // Le bilan suit l'ordre des sections visibles, et les zeros restent
    // (decision Q3 : journee vide = bilan chiffre, pas « journee libre »).
    "bilanParts ordonne et garde les zeros": () => {
        assert.deepEqual(
            Rules.bilanParts(["agenda", "calls", "messages"],
                             { agenda: 3, calls: 0, messages: 2 }),
            [{ section: "agenda", count: 3 },
             { section: "calls", count: 0 },
             { section: "messages", count: 2 }])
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
            Rules.bilanParts(["agenda", "weather", "calls", "messages"],
                             { agenda: 1, messages: 2 }),
            [{ section: "agenda", count: 1 },
             { section: "messages", count: 2 }])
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
    },

    // --- les alarmes du jour (demande du mainteneur, 30 decembre 2026) -----
    //
    // Les valeurs ci-dessous sont les enums de Lomiri.Components, tels qu'ils
    // sont ecrits dans plugins.qmltypes des deux images maintenues (verifie le
    // 30 decembre) : OneTime 0, Repeating 1, les jours de lundi 1 a dimanche 64,
    // Daily 127, AutoDetect 128.

    // Une alarme eteinte ne sonnera pas : le jour ne doit pas l'annoncer.
    "alarmRingsOnDay ignore une alarme desactivee": () => {
        const wednesday = new Date(2026, 11, 30)
        assert.equal(Rules.alarmRingsOnDay({ enabled: false, type: 1,
                                             daysOfWeek: 127, date: wednesday },
                                           wednesday), false)
    },

    // Une alarme ponctuelle ne sonne que le jour qu'elle porte, a minuit pres :
    // 23:59 la veille n'est pas le jour demande.
    "alarmRingsOnDay une ponctuelle le jour de sa date": () => {
        const day = new Date(2026, 11, 30, 7, 5)
        const alarm = { enabled: true, type: 0, daysOfWeek: 0, date: day }
        assert.equal(Rules.alarmRingsOnDay(alarm, day), true)
        assert.equal(Rules.alarmRingsOnDay(alarm, new Date(2026, 11, 30, 23, 59)),
                     true)
        assert.equal(Rules.alarmRingsOnDay(alarm, new Date(2026, 11, 31)), false)
        assert.equal(Rules.alarmRingsOnDay(alarm, new Date(2026, 11, 29)), false)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 0 }, day), false)
    },

    // Une alarme repetee suit les jours nommes : le bit du jour demande decide,
    // et « tous les jours » (127) repond vrai sept jours sur sept.
    "alarmRingsOnDay une repetee suit les jours de la semaine": () => {
        // 28 decembre 2026 lundi, 30 mercredi, 3 janvier 2027 dimanche.
        const monday = new Date(2026, 11, 28)
        const wednesday = new Date(2026, 11, 30)
        const sunday = new Date(2027, 0, 3)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 1,
                                             daysOfWeek: 4, date: monday },
                                           wednesday), true)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 1,
                                             daysOfWeek: 4, date: monday },
                                           monday), false)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 1,
                                             daysOfWeek: 1, date: wednesday },
                                           monday), true)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 1,
                                             daysOfWeek: 64, date: wednesday },
                                           sunday), true)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 1,
                                             daysOfWeek: 127, date: wednesday },
                                           monday), true)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 1,
                                             daysOfWeek: 127, date: wednesday },
                                           sunday), true)
    },

    // AutoDetect sans jour nomme : le service n'a rien choisi. Le resume du jour
    // part du principe que l'alarme sonne, pour ne jamais cacher une sonnerie
    // que le telephone annoncera (hypothese ecrite dans TodayRules.js).
    "alarmRingsOnDay autodedetect est tenu pour quotidien": () => {
        const alarm = { enabled: true, type: 1, daysOfWeek: 128,
                        date: new Date(2026, 11, 30, 6, 0) }
        assert.equal(Rules.alarmRingsOnDay(alarm, new Date(2026, 11, 30)), true)
        assert.equal(Rules.alarmRingsOnDay(alarm, new Date(2027, 0, 3)), true)
    },

    // Entrees salies : aucune alarme fantome sur le jour, et aucune exception.
    "alarmRingsOnDay ignore ce qui nest pas une alarme": () => {
        const day = new Date(2026, 11, 30)
        assert.equal(Rules.alarmRingsOnDay(undefined, day), false)
        assert.equal(Rules.alarmRingsOnDay(null, day), false)
        assert.equal(Rules.alarmRingsOnDay({}, day), false)
        assert.equal(Rules.alarmRingsOnDay({ type: "x" }, day), false)
        // Un `daysOfWeek` qui n'est pas un nombre n'est pas interprete : la
        // regle retombe sur la date de l'alarme, comme pour une ponctuelle.
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 1,
                                             daysOfWeek: "4", date: day }, day),
                     true)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 1,
                                             daysOfWeek: "4", date: day },
                                           new Date(2027, 0, 3)), false)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 0,
                                             date: day }, undefined), false)
        assert.equal(Rules.alarmRingsOnDay({ enabled: true, type: 0,
                                             date: day }, "pas une date"), false)
    },

    // Le service repond dans l'ordre ou les alarmes ont ete ecrites, pas dans
    // l'ordre ou elles sonnent (mesure a l'ecran du conteneur le 30 decembre :
    // 18:30, puis 06:15, puis 09:25 sur la meme carte). Une journee s'lit du
    // matin vers le soir.
    "sortAlarmRows remet les alarmes dans l'ordre de la journee": () => {
        const rows = [
            { at: 18 * 60 + 30, time: "18:30", message: "Course" },
            { at: 6 * 60 + 15, time: "06:15", message: "Reveil" },
            { at: 9 * 60 + 25, time: "09:25", message: "Revue de code" }
        ]
        assert.deepEqual(Rules.sortAlarmRows(rows).map(function (row) {
            return row.time
        }), ["06:15", "09:25", "18:30"])
    },

    // Le tableau du demandeur n'est pas reordonne : la section garde ce que le
    // service a rendu, telle quelle, a cote de ce qu'elle affiche.
    "sortAlarmRows travaille sur une copie": () => {
        const rows = [
            { at: 600, time: "10:00", message: "Apres" },
            { at: 300, time: "05:00", message: "Avant" }
        ]
        Rules.sortAlarmRows(rows)
        assert.deepEqual(rows.map(function (row) {
            return row.time
        }), ["10:00", "05:00"])
    },

    // Deux alarmes a la meme minute : l'ordre ne doit pas dependre de la facon
    // dont le service les a stockees.
    "sortAlarmRows departage deux alarmes a la meme minute par le nom": () => {
        const rows = [
            { at: 420, time: "07:00", message: "Sport" },
            { at: 420, time: "07:00", message: "Debout" }
        ]
        assert.deepEqual(Rules.sortAlarmRows(rows).map(function (row) {
            return row.message
        }), ["Debout", "Sport"])
    },

    // Rien de cassant : une rangee sans heure reste en tete plutot que de faire
    // tomber la liste, et une liste vide ou absente rend une liste vide.
    "sortAlarmRows accepte le vide et ce qui na pas dheure": () => {
        assert.deepEqual(Rules.sortAlarmRows([]), [])
        assert.deepEqual(Rules.sortAlarmRows(undefined), [])
        assert.deepEqual(Rules.sortAlarmRows(null), [])
        const rows = [{ message: "Sans date" }, { at: 60, time: "01:00" }]
        assert.deepEqual(Rules.sortAlarmRows(rows).map(function (row) {
            return row.message
        }), ["Sans date", undefined])
    }
}
