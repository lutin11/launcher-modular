// Agenda merge library (qml/pages/nextcloudcalendar/AgendaMerge.js).
//
// The Event widget, the Nextcloud calendar page and its settings page all
// collected and expanded the Nextcloud accounts with three copies of the same
// loop, and the widget merged the two agenda halves on its own. The copies move
// here (task M2.1/M2.2 of docs/work/page-aujourdhui) so that one implementation
// serves every view, and the decisions can be asserted without QML or an
// account: what an account expands to, which calendars a view keeps, and how
// the merged list is windowed, sorted and cut.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const Merge = loadLibrary("qml/pages/nextcloudcalendar/AgendaMerge.js",
                          ["expandAccounts", "pageAccounts", "collectAccounts",
                           "accountKey", "dayBaseline", "windowEnd", "mergeEvents"])

// A fixed local day: Tuesday 29 December 2026 (no DST transition around it in
// the zones where the tests run, so a day is 24 hours).
function local(day, hour, minute) {
    return new Date(2026, 11, day, hour, minute || 0, 0, 0)
}

const account = (href, name) => ({ url: "https://nc.example", user: "alice",
                                   password: "secret", href: href, name: name || "" })

export default {
    // Un compte peut exposer plusieurs calendriers : le modele en veut un par
    // calendrier, chacun avec son href et son nom. Une entree sans href est
    // ignoree (le calendrier n'a pas ete choisi).
    "expansion: un compte, une entree par calendrier": () => {
        const expanded = Merge.expandAccounts([{
            url: "https://nc.example", user: "alice", password: "secret",
            href: "/fallback", name: "compte",
            calendars: [{ href: "/perso", name: "Perso" },
                        { href: "", name: "Sans href" },
                        { href: "/travail", name: "Travail" }]
        }])
        assert.deepEqual(expanded, [
            { url: "https://nc.example", user: "alice", password: "secret",
              href: "/perso", name: "Perso" },
            { url: "https://nc.example", user: "alice", password: "secret",
              href: "/travail", name: "Travail" }
        ])
    },

    // Sans calendrier choisi, le compte reste tel quel (href vide compris) : le
    // modele liste ses calendriers et prend le premier. Sans ce repli, un compte
    // configure ne se synchronisait jamais (l'ancien defaut de la page).
    "expansion: compte sans calendrier choisi garde son href": () => {
        const bare = Merge.expandAccounts([{ url: "https://nc.example", user: "alice",
                                             password: "secret" }])
        assert.deepEqual(bare, [{ url: "https://nc.example", user: "alice",
                                  password: "secret", href: "", name: "" }])
        const withHref = Merge.expandAccounts([account("/direct", "Direct")])
        assert.deepEqual(withHref, [account("/direct", "Direct")])
        // Des calendriers presents mais tous sans href retombent sur le compte.
        const invalid = Merge.expandAccounts([{
            url: "https://nc.example", user: "alice", password: "secret",
            href: "/direct", calendars: [{ name: "Sans href" }]
        }])
        assert.equal(invalid.length, 1)
        assert.equal(invalid[0].href, "/direct")
    },

    "expansion: entrees nulles ignorees, liste vide rendue vide": () => {
        assert.deepEqual(Merge.expandAccounts([]), [])
        assert.deepEqual(Merge.expandAccounts(undefined), [])
        const expanded = Merge.expandAccounts([null, { url: "u", user: "a", password: "p" }])
        assert.equal(expanded.length, 1)
        assert.equal(expanded[0].url, "u")
    },

    // Les comptes d'une page calendrier : la liste JSON écrite par les réglages
    // d'abord, puis le tableau historique, puis les champs du compte unique.
    "comptes de page: JSON prioritaire sur l'historique": () => {
        const stored = Merge.pageAccounts(
            { nextcloudUrl: "https://data.example", nextcloudUser: "bob",
              nextcloudPassword: "data", nextcloudAccounts: [{ url: "https://array.example" }] },
            { nextcloudAccountsJson: JSON.stringify([{ url: "https://json.example",
                                                        user: "alice", password: "p" }]) })
        assert.deepEqual(stored, [{ url: "https://json.example", user: "alice", password: "p" }])
    },

    "comptes de page: tableau historique puis compte unique": () => {
        const legacyArray = Merge.pageAccounts(
            { nextcloudAccounts: [{ url: "https://array.example", user: "bob", password: "q" }],
              nextcloudUrl: "https://single.example" }, {})
        assert.deepEqual(legacyArray, [{ url: "https://array.example", user: "bob", password: "q" }])

        const single = Merge.pageAccounts(
            { nextcloudUrl: "https://single.example", nextcloudUser: "bob",
              nextcloudPassword: "r", nextcloudCalendarHref: "/cal" }, {})
        assert.deepEqual(single, [{ url: "https://single.example", user: "bob",
                                    password: "r", href: "/cal", name: "" }])

        // La configuration par uid l'emporte sur les donnees de la page.
        const configWins = Merge.pageAccounts(
            { nextcloudUrl: "https://data.example", nextcloudUser: "data", nextcloudPassword: "d" },
            { nextcloudUrl: "https://config.example", nextcloudUser: "cfg",
              nextcloudPassword: "c" })
        assert.equal(configWins.length, 1)
        assert.equal(configWins[0].url, "https://config.example")
    },

    "comptes de page: JSON illisible tolere, champs incomplets ignores": () => {
        assert.deepEqual(Merge.pageAccounts({}, { nextcloudAccountsJson: "{" }), [])
        assert.deepEqual(Merge.pageAccounts({ nextcloudUrl: "https://x.example",
                                              nextcloudUser: "bob" }, {}), [])
        assert.deepEqual(Merge.pageAccounts(undefined, undefined), [])
    },

    // Tous les comptes connus : les pages calendrier ensemble, puis la liste
    // globale, puis les reglages d'un seul compte. Une page ne remplace pas les
    // autres.
    "collecte: pages ensemble, puis global, puis compte unique": () => {
        const pages = [
            { data: {}, config: { nextcloudAccountsJson: JSON.stringify([{ url: "https://a.example" }]) } },
            { data: { nextcloudUrl: "https://b.example", nextcloudUser: "b", nextcloudPassword: "p" }, config: {} }
        ]
        assert.deepEqual(Merge.collectAccounts(pages, {
            globalAccountsJson: JSON.stringify([{ url: "https://global.example" }]),
            legacy: { url: "https://legacy.example", user: "l", password: "p" }
        }), [{ url: "https://a.example" },
             { url: "https://b.example", user: "b", password: "p", href: "", name: "" }])

        // Aucune page : la liste globale ; sans elle, le compte unique.
        assert.deepEqual(Merge.collectAccounts([], {
            globalAccountsJson: JSON.stringify([{ url: "https://global.example" }]),
            legacy: { url: "https://legacy.example", user: "l", password: "p" }
        }), [{ url: "https://global.example" }])
        assert.deepEqual(Merge.collectAccounts([{ data: {}, config: {} }], {
            globalAccountsJson: "",
            legacy: { url: "https://legacy.example", user: "l", password: "p" }
        }), [{ url: "https://legacy.example", user: "l", password: "p",
               href: "", name: "" }])
        // Un compte unique incomplet n'est pas un compte.
        assert.deepEqual(Merge.collectAccounts([], {
            globalAccountsJson: "",
            legacy: { url: "https://legacy.example", user: "l", password: "" }
        }), [])
    },

    // La cle d'un calendrier vue par le filtre d'une page : serveur et href.
    "cle de calendrier: url|href": () => {
        assert.equal(Merge.accountKey({ url: "https://nc.example", href: "/perso" }),
                     "https://nc.example|/perso")
        assert.equal(Merge.accountKey({ url: "https://nc.example" }), "https://nc.example|")
        assert.equal(Merge.accountKey(undefined), "")
    },

    // Le point de depart de la fenetre est le jour courant a 00:01, comme le
    // widget l'a toujours fait ; la fin est `days` jours plus tard.
    "fenetre: jour courant a 00:01, fin a from + days": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        assert.equal(from.getFullYear(), 2026)
        assert.equal(from.getMonth(), 11)
        assert.equal(from.getDate(), 29)
        assert.equal(from.getHours(), 0)
        assert.equal(from.getMinutes(), 1)
        assert.equal(from.getSeconds(), 0)
        assert.equal(from.getMilliseconds(), 0)
        assert.equal(Merge.windowEnd(from, 1).getTime(), from.getTime() + 86400000)
        assert.equal(Merge.windowEnd(from, 3).getTime(), from.getTime() + 3 * 86400000)
    },

    // La fusion : les deux moities melangees et triees par heure de debut, avec
    // les roles que les vues lisent depuis toujours.
    "fusion: melange des deux moities, trie par debut": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const merged = Merge.mergeEvents(
            [{ label: "dentiste", description: "", start: local(29, 16, 0), allDay: false },
             { label: "reunion", description: "equipe", start: local(29, 9, 0), allDay: false }],
            [{ summary: "dejeuner", description: "avec Lea", start: local(29, 12, 0).getTime(),
               allDay: false, account: 0 }],
            { from: from, days: 1, limit: 10, accounts: [{ url: "https://nc.example", href: "/c" }] })
        assert.deepEqual(merged.map(entry => entry.label), ["reunion", "dejeuner", "dentiste"])
        assert.deepEqual(merged.map(entry => entry.source), ["system", "nextcloud", "system"])
        assert.equal(merged[1].description, "avec Lea")
        assert.equal(merged[0].start.getTime(), local(29, 9, 0).getTime())
        assert.ok(merged[0].start instanceof Date)
        assert.equal(merged[0].description, "equipe")
    },

    // La fenetre vaut pour les deux moities : rien avant from (y compris 00:00
    // du jour, avant la base de 00:01), rien apres from + days ; les bornes
    // elles-memes sont gardees.
    "fusion: bornes de fenetre sur les deux moities": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const merged = Merge.mergeEvents(
            [{ label: "veille", start: local(28, 23, 30) },
             { label: "minuit", start: local(29, 0, 0) },
             { label: "debut", start: local(29, 0, 1) },
             { label: "lendemain", start: local(30, 12, 0) }],
            [{ summary: "avant", start: local(28, 23, 59).getTime(), account: 0 },
             { summary: "fin", start: local(30, 0, 1).getTime(), account: 0 },
             { summary: "apres", start: local(30, 0, 2).getTime(), account: 0 }],
            { from: from, days: 1, accounts: [] })
        assert.deepEqual(merged.map(entry => entry.label), ["debut", "fin"])
    },

    // La limite coupe apres le tri : les premieres entrees du jour, pas les
    // premieres arrivees. Zero ne garde rien (le widget comptait jusqu'au
    // reglage) ; sans limite, tout passe.
    "fusion: limite appliquee apres le tri": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const system = [{ label: "c", start: local(29, 18, 0) },
                        { label: "a", start: local(29, 8, 0) }]
        const remote = [{ summary: "b", start: local(29, 12, 0).getTime(), account: 0 }]
        const labels = (limit) => Merge.mergeEvents(system, remote,
                { from: from, days: 1, limit: limit, accounts: [] })
                .map(entry => entry.label)
        assert.deepEqual(labels(2), ["a", "b"])
        assert.deepEqual(labels(0), [])
        assert.deepEqual(labels(undefined), ["a", "b", "c"])
    },

    // Le filtre de calendriers d'une page : une liste de cles url|href. Vide,
    // il ne retire rien ; non vide, il ne retire que de la moitie Nextcloud ;
    // un evenement dont le compte n'est pas dans la liste des comptes est
    // ecarte (cle vide).
    "fusion: filtre de calendriers sur la moitie Nextcloud seulement": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const accounts = [{ url: "https://nc.example", href: "/perso" },
                          { url: "https://nc.example", href: "/travail" }]
        const remote = [
            { summary: "perso", start: local(29, 9, 0).getTime(), account: 0 },
            { summary: "travail", start: local(29, 10, 0).getTime(), account: 1 },
            { summary: "inconnu", start: local(29, 11, 0).getTime(), account: 5 }
        ]
        const system = [{ label: "systeme", start: local(29, 8, 0) }]
        const labels = (filter) => Merge.mergeEvents(system, remote,
                { from: from, days: 1, filter: filter, accounts: accounts })
                .map(entry => entry.label)
        assert.deepEqual(labels([]), ["systeme", "perso", "travail", "inconnu"])
        assert.deepEqual(labels(["https://nc.example|/perso"]), ["systeme", "perso"])
        assert.deepEqual(labels(["https://nc.example|/perso", "https://nc.example|/travail"]),
                         ["systeme", "perso", "travail"])
        assert.deepEqual(labels(["https://nc.example|/absent"]), ["systeme"])
    },

    "fusion: champs par defaut et listes absentes": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        assert.deepEqual(Merge.mergeEvents(undefined, undefined, { from: from, days: 1 }), [])
        const merged = Merge.mergeEvents(
            [{ label: "journee", start: local(29, 9, 0), allDay: true }],
            [{ summary: "tout", start: local(29, 10, 0).getTime(), allDay: true, account: 0 }],
            { from: from, days: 1, accounts: [] })
        assert.equal(merged.length, 2)
        assert.equal(merged[0].allDay, true)
        assert.equal(merged[1].allDay, true)
        assert.equal(merged[0].description, "")
        assert.equal(merged[1].label, "tout")
        assert.equal(merged[1].description, "")
    },

    // Le doublon montre une fois : meme heure de debut et meme nom, quelle que
    // soit l'origine (la page « Aujourd'hui » demande cette regle le
    // 29 decembre : « si l'heure et le nom de l'evenement sont identiques »).
    // L'occurrence systeme est gardee (elle est lue la premiere) ; le widget
    // Event ne demande pas le dedoublonnage et garde donc ses deux lignes.
    "fusion: doublons de meme debut et meme nom montres une fois": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const start = local(29, 9, 30).getTime()
        const system = [{ label: "Dentiste", description: "systeme", start: new Date(start), allDay: false }]
        const remote = [{ summary: "Dentiste", description: "nextcloud", start: start, allDay: false, account: 0 }]
        const once = Merge.mergeEvents(system, remote,
                { from: from, days: 1, dedupe: true, accounts: [] })
        assert.equal(once.length, 1)
        assert.equal(once[0].label, "Dentiste")
        assert.equal(once[0].source, "system")
        assert.equal(once[0].description, "systeme")
        // Sans dedupe (le widget), les deux moities restent : rien ne change.
        const both = Merge.mergeEvents(system, remote, { from: from, days: 1, accounts: [] })
        assert.equal(both.length, 2)
    },

    // Meme nom a une autre heure, ou meme heure sous un autre nom : deux
    // evenements, pas un doublon.
    "fusion: doublon exige le meme debut ET le meme nom": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const merged = Merge.mergeEvents(
            [{ label: "Point", start: local(29, 9, 0) },
             { label: "Point", start: local(29, 10, 0) },
             { label: "Autre", start: local(29, 9, 0) }],
            [], { from: from, days: 1, dedupe: true, accounts: [] })
        assert.equal(merged.length, 3)
    },

    // Le doublon peut venir de deux calendriers de la meme moitie (deux
    // comptes Nextcloud, par exemple) ; la regle s'y applique aussi.
    "fusion: doublons dans une meme moitie": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const merged = Merge.mergeEvents([], [
            { summary: "Repas", start: local(29, 12, 0).getTime(), account: 0 },
            { summary: "Repas", start: local(29, 12, 0).getTime(), account: 1 },
            { summary: "Repas", start: local(29, 13, 0).getTime(), account: 1 }
        ], { from: from, days: 1, dedupe: true, accounts: [] })
        assert.equal(merged.length, 2)
    },

    // Une journee entiere dupliquee (meme debut de jour, meme nom) compte une
    // fois, comme un rendez-vous a l'heure.
    "fusion: doublon d'une journee entiere": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const day = local(30, 0, 1).getTime()
        const merged = Merge.mergeEvents(
            [{ label: "Jour ferie", start: new Date(day), allDay: true }],
            [{ summary: "Jour ferie", start: day, allDay: true, account: 0 }],
            { from: from, days: 2, dedupe: true, accounts: [] })
        assert.equal(merged.length, 1)
        assert.equal(merged[0].allDay, true)
    },

    // Le dedoublonnage passe avant la limite : un doublon ne vole pas une
    // place de la liste.
    "fusion: doublon retire avant la limite": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const merged = Merge.mergeEvents(
            [{ label: "A", start: local(29, 8, 0) },
             { label: "B", start: local(29, 9, 0) }],
            [{ summary: "A", start: local(29, 8, 0).getTime(), account: 0 },
             { summary: "C", start: local(29, 10, 0).getTime(), account: 0 }],
            { from: from, days: 1, limit: 3, dedupe: true, accounts: [] })
        assert.deepEqual(merged.map(entry => entry.label), ["A", "B", "C"])
    },

    // Un doublon Nextcloud ecarte par le filtre de calendriers ne masque rien :
    // la regle vient apres le filtre.
    "fusion: filtre puis doublon": () => {
        const from = Merge.dayBaseline(local(29, 15, 12))
        const accounts = [{ url: "https://nc.example", href: "/perso" },
                          { url: "https://nc.example", href: "/travail" }]
        const merged = Merge.mergeEvents(
            [{ label: "Reunion", start: local(29, 9, 0) }],
            [{ summary: "Reunion", start: local(29, 9, 0).getTime(), account: 1 }],
            { from: from, days: 1, dedupe: true,
              filter: ["https://nc.example|/perso"], accounts: accounts })
        assert.equal(merged.length, 1)
        assert.equal(merged[0].source, "system")
    }
}
