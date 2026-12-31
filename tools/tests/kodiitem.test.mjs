// What the Kodi page shows about the item it plays
// (qml/pages/kodi/KodiItem.js).
//
// The box under the volume bar has three parts — a title, the metadata worth a
// line, a paragraph — and one rule that decides whether anything is said at
// all: a bare title with nothing behind it is not a description. Every case
// below feeds the shape of a Player.GetItem answer and asserts the exact
// result, including the shapes Kodi answers for real: artist and genre are
// arrays, season and episode are numbers, an unknown field is missing rather
// than empty.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const KodiItem = loadLibrary("qml/pages/kodi/KodiItem.js",
                             ["describe", "episodeLabel", "text", "count", "positive"])

export default {
    "describe of nothing is an empty info": () => {
        assert.deepEqual(KodiItem.describe(null),
                         { title: "", detail: [], description: "" })
        assert.deepEqual(KodiItem.describe(undefined),
                         { title: "", detail: [], description: "" })
        assert.deepEqual(KodiItem.describe("movie"),
                         { title: "", detail: [], description: "" })
    },

    "describe takes the title, or the label when Kodi sent none": () => {
        assert.equal(KodiItem.describe({ title: "Blade Runner" }).title, "Blade Runner")
        assert.equal(KodiItem.describe({ label: "episode 4" }).title, "episode 4")
        assert.equal(KodiItem.describe({ title: "  ", label: "fallback" }).title, "fallback")
    },

    "a movie carries its plot and its year": () => {
        const info = KodiItem.describe({ title: "Dune", year: 2021, genre: ["SF", "Drame"],
                                         plot: "Une famille noble se bat pour une planète désertique." })
        assert.equal(info.title, "Dune")
        assert.deepEqual(info.detail, ["2021", "SF, Drame"])
        assert.equal(info.description, "Une famille noble se bat pour une planète désertique.")
    },

    "an episode carries its series and its position": () => {
        const info = KodiItem.describe({ title: "Pilot", showtitle: "The Expanse",
                                         season: 1, episode: 1,
                                         plot: "Un vaisseau de glace est retrouvé à la dérive." })
        assert.deepEqual(info.detail, ["The Expanse", "S01E01"])
        assert.equal(info.description, "Un vaisseau de glace est retrouvé à la dérive.")
    },

    "a song carries artist and album, and no paragraph": () => {
        const info = KodiItem.describe({ title: "Humane", artist: ["Kavinsky"],
                                         album: "Reborn", year: 2022 })
        assert.deepEqual(info.detail, ["Kavinsky", "Reborn", "2022"])
        assert.equal(info.description, "")
    },

    "the paragraph falls back, in order": () => {
        assert.equal(KodiItem.describe({ plotoutline: "Un résumé court." }).description,
                     "Un résumé court.")
        assert.equal(KodiItem.describe({ tagline: "Il n'y a pas de planète de rechange." }).description,
                     "Il n'y a pas de planète de rechange.")
        assert.equal(KodiItem.describe({ plot: "Le vrai résumé.",
                                         plotoutline: "Court.", tagline: "Accroche." }).description,
                     "Le vrai résumé.")
        // empty strings are not a paragraph
        assert.equal(KodiItem.describe({ plot: "", plotoutline: "Court." }).description, "Court.")
    },

    "a title alone is not a description": () => {
        const info = KodiItem.describe({ title: "Flux inconnu" })
        assert.equal(info.title, "Flux inconnu")
        assert.deepEqual(info.detail, [])
        assert.equal(info.description, "")
    },

    "an item with no title and no metadata says nothing at all": () => {
        const info = KodiItem.describe({ file: "pvr://channels/tv/Tout/" })
        assert.equal(info.title, "")
        assert.deepEqual(info.detail, [])
        assert.equal(info.description, "")
    },

    "empty and blank fields are not shown": () => {
        const info = KodiItem.describe({ title: "Film", artist: [], album: "   ",
                                         genre: [""], year: 0 })
        assert.deepEqual(info.detail, [])
    },

    "positive refuses what is not a year": () => {
        assert.equal(KodiItem.positive(1999), "1999")
        assert.equal(KodiItem.positive("2021"), "2021")
        assert.equal(KodiItem.positive(0), "")
        assert.equal(KodiItem.positive(-3), "")
        assert.equal(KodiItem.positive("inconnue"), "")
        assert.equal(KodiItem.positive(undefined), "")
    },

    "episodeLabel knows the three shapes": () => {
        assert.equal(KodiItem.episodeLabel({ season: 2, episode: 5 }), "S02E05")
        assert.equal(KodiItem.episodeLabel({ season: 12 }), "S12")
        assert.equal(KodiItem.episodeLabel({ episode: 7 }), "E07")
        assert.equal(KodiItem.episodeLabel({}), "")
        // season 0 is a real season (specials), not a missing value
        assert.equal(KodiItem.episodeLabel({ season: 0, episode: 3 }), "S00E03")
        // Kodi sometimes answers digits in a string
        assert.equal(KodiItem.episodeLabel({ season: "3", episode: "12" }), "S03E12")
    },

    "count refuses what is not a position": () => {
        assert.equal(KodiItem.count(4), "4")
        assert.equal(KodiItem.count("4"), "4")
        assert.equal(KodiItem.count(""), "")
        assert.equal(KodiItem.count("deux"), "")
        assert.equal(KodiItem.count(-1), "")
        assert.equal(KodiItem.count(NaN), "")
        assert.equal(KodiItem.count(null), "")
    },

    "a whole movie answer of a real Kodi reads as it looked on screen": () => {
        // Shape of a `Player.GetItem` answer of Kodi 21.3 (Omega), measured on a
        // real server on 2026-12-31, the rich property list accepted as sent.
        // Only the summary is shortened here — its words are not the point, its
        // role is: it is the paragraph. Two rules of `KodiItem.js` were decided
        // by this shape: `season` and `episode` answer **-1** (not missing, not
        // 0) when the item is not an episode, and an empty `artist` array must
        // not print anything beside a movie.
        const movie = { album: "", artist: [], episode: -1,
                        genre: ["Comédie", "Drame"], id: 44,
                        label: "Blanche comme neige",
                        plot: "Claire, jeune femme d’une grande beauté, suscite "
                                + "l’irrépressible jalousie de sa belle-mère…",
                        plotoutline: "", season: -1, showtitle: "",
                        tagline: "Il était une fois...",
                        title: "Blanche comme neige", type: "movie", year: 2019 }
        const info = KodiItem.describe(movie)
        assert.equal(info.title, "Blanche comme neige")
        assert.deepEqual(info.detail, ["2019", "Comédie, Drame"])
        assert.equal(info.description, movie.plot)
        assert.equal(KodiItem.episodeLabel(movie), "")
    },

    "a live item names its channel, and nothing else": () => {
        // Shape of a live TV answer, reasoned from the schema and not watched:
        // no TV back end (PVR or IPTV add-on) was reachable on 2026-12-31, on
        // any server. What is known is the field list a Kodi 21.3 server
        // publishes for live items (channel, channeltype, channelnumber,
        // starttime, endtime) and that the movie fields stay empty there. The
        // rule this case protects: the channel is the one live fact worth a
        // line, and it appears where a movie would show its year and genres.
        const live = { label: "France 2", title: "Envoyé spécial",
                       channel: "France 2", channelnumber: 23,
                       artist: [], album: "", showtitle: "", season: -1,
                       episode: -1, year: 0, genre: [], plot: "",
                       plotoutline: "", tagline: "" }
        const info = KodiItem.describe(live)
        assert.equal(info.title, "Envoyé spécial")
        assert.deepEqual(info.detail, ["France 2"])
        assert.equal(info.description, "")
    },

    "an empty channel answers nothing": () => {
        // Kodi sends the field with an empty value when the item is not live
        // content, exactly as it does for album and showtitle (measured on a
        // real server on 2026-12-31 for those two).
        const movie = { title: "Blanche comme neige", channel: "", year: 2019 }
        assert.deepEqual(KodiItem.describe(movie).detail, ["2019"])
    },

    "text flattens a list and trims what it can": () => {
        assert.equal(KodiItem.text([" a ", "b"]), "a, b")
        assert.equal(KodiItem.text(["", "  ", "c"]), "c")
        assert.equal(KodiItem.text([]), "")
        assert.equal(KodiItem.text(1999), "1999")
        assert.equal(KodiItem.text("  coupé  "), "coupé")
    }
}
