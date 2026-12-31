.pragma library

// What the Kodi page can honestly say about the item it is playing: a title,
// the metadata that is worth a line of its own, and a paragraph when Kodi has
// one.
//
// Pure on purpose. The page (qml/pages/Kodi.qml) owns the request and the
// drawing; this file only decides what is showable, which is what
// `node tools/tests/run.mjs` can reach. A rule written in the QML would only
// ever be tested on a screen.
//
// The field names are not guesses: they come from Kodi's own schema,
// xbmc/interfaces/json-rpc/schema/types.json, the "List.Fields.All" enum that
// Player.GetItem accepts (read in the sources on 30 December 2026, and confirmed
// the next day against a running Kodi 21.3 server asking it JSONRPC.Introspect):
// plot, plotoutline, tagline, showtitle, album, artist, year, genre, season,
// episode, and channel for live content. "summary" is deliberately absent from
// that enum — it belongs to add-ons — so a description never asks for it and
// never reads it.

// A field of Kodi's answer as displayable text: "" when it said nothing.
// Several of those fields answer a list (artist and genre are arrays in the
// schema), a list becomes one line of its parts, and a number keeps its digits.
function text(value) {
    if (value === undefined || value === null)
        return ""
    if (Object.prototype.toString.call(value) === "[object Array]") {
        var parts = []
        for (var i = 0; i < value.length; i++) {
            var part = text(value[i])
            if (part.length > 0)
                parts.push(part)
        }
        return parts.join(", ")
    }
    return String(value).trim()
}

// A season or an episode number as digits, or "" when there is none. 0 is a
// real value (specials of a series), so it is not treated as missing.
function count(value) {
    if (typeof value === "number")
        return isNaN(value) || value < 0 ? "" : String(Math.floor(value))
    var digits = parseInt(text(value), 10)
    return isNaN(digits) || digits < 0 ? "" : String(digits)
}

function twoDigits(value) {
    return value.length < 2 ? "0" + value : value
}

// A year as digits, or "" when Kodi does not know it. Kodi answers **0** for an
// unknown year, and a box reading "0" under a title is not information about
// the content.
function positive(value) {
    if (typeof value === "number")
        return isNaN(value) || value < 1 ? "" : String(Math.floor(value))
    var digits = parseInt(text(value), 10)
    return isNaN(digits) || digits < 1 ? "" : String(digits)
}

// "S02E05" when both are known, "S02" or "E05" when Kodi answered only one,
// "" when neither. The label is built here so the page never formats a number.
function episodeLabel(item) {
    var season = count(item.season)
    var episode = count(item.episode)
    if (season.length === 0 && episode.length === 0)
        return ""
    var label = ""
    if (season.length > 0)
        label += "S" + twoDigits(season)
    if (episode.length > 0)
        label += "E" + twoDigits(episode)
    return label
}

/*
 * describe(item) -> { title: "", detail: [], description: "" }
 *
 * item is the "item" object of a Player.GetItem answer, or null when nothing
 * is playing. Nothing is invented: a field Kodi did not send simply does not
 * appear.
 *
 *   title       item.title, else item.label (the page already preferred those)
 *   detail      the known metadata, in this order: channel, artist, album,
 *               showtitle, S##E##, year, genre — an empty array when none of
 *               them is there
 *   description plot, else plotoutline, else tagline, else ""
 *
 * A live TV or radio item of a Kodi with a TV back end (PVR, or an IPTV add-on)
 * lands on the two fields that carry something there: the programme title, and
 * channel for the name of the channel — a movie answers no channel at all, so
 * the line never appears on one. What a live answer looks like in detail was
 * not watched: no broadcaster was reachable (see the chantier's design).
 *
 * The page shows the "no information available" sentence when both detail and
 * description are empty: a bare title with nothing behind it is not a
 * description of the content.
 */
function describe(item) {
    var info = { title: "", detail: [], description: "" }
    if (!item || typeof item !== "object")
        return info

    info.title = text(item.title) || text(item.label)

    var parts = [text(item.channel), text(item.artist), text(item.album),
                 text(item.showtitle), episodeLabel(item), positive(item.year),
                 text(item.genre)]
    for (var i = 0; i < parts.length; i++) {
        if (parts[i].length > 0)
            info.detail.push(parts[i])
    }

    info.description = text(item.plot) || text(item.plotoutline) || text(item.tagline)
    return info
}
