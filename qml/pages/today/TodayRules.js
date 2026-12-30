.pragma library

// Pure decisions of the « Aujourd'hui » page: which sections are shown, in
// which order, what the cached copy of the server data is worth, and what the
// zero bilan counts.
//
// The page (qml/pages/Today.qml) owns the settings, the platform capabilities
// and the providers; it is QML, and no device reaches QML logic before runtime
// (AGENTS.md). Keeping the rules here costs nothing at runtime and lets
// tools/tests/run.mjs assert them:
//   - order: `todaySectionOrder` is user data and may be empty, partial or
//     dirty (unknown names, duplicates, non-strings);
//   - visibility: a section is shown only when both its setting allows it and
//     the platform can provide it (design Q2: a hidden section is not refreshed);
//   - copyState: matches the launcher's snapshot vocabulary ("none", "fresh",
//     "stale"), shared with the other pages;
//   - bilanParts: an empty day shows the zero bilan (design Q3), never a
//     "free day" message, so zero counts are kept.

// The four sections of the page. The favourites were a fifth until 29 December
// (maintainer): the home page already is a grid of the same shortcuts, and a
// section of a day's summary that launches an application says nothing about the
// day. Leaving the list is also how a retired section disappears from a user's
// saved order, since normaliseOrder() below ignores names it does not know.
// Weather first: the maintainer asked, on the device (29 December), that the
// day open on the sky. An order saved by an older build keeps its own sequence
// — normaliseOrder only fills what is missing.
var DEFAULT_ORDER = ["weather", "agenda", "calls", "messages"]

// Accepts anything for `order` (undefined, null, a partial or dirty list) and
// returns a NEW array holding all known section names exactly once: the
// known names present in `order` first, in that order, then the missing ones in
// DEFAULT_ORDER order. Unknown names, duplicates and non-strings are ignored.
// Never throws and never mutates the argument (AGENTS.md rule 4: the caller
// reassigns the result, it does not push into a binding's array).
function normaliseOrder(order) {
    var result = []
    if (Array.isArray(order)) {
        for (var i = 0; i < order.length; i++) {
            var name = order[i]
            if (typeof name !== "string")
                continue
            if (DEFAULT_ORDER.indexOf(name) === -1)
                continue
            if (result.indexOf(name) !== -1)
                continue
            result.push(name)
        }
    }
    for (var j = 0; j < DEFAULT_ORDER.length; j++) {
        if (result.indexOf(DEFAULT_ORDER[j]) === -1)
            result.push(DEFAULT_ORDER[j])
    }
    return result
}

// Filtered list of sections, in normalised order. `show` is the user's
// `todayShow*` settings: a key absent from the object means shown, only an
// explicit false hides it. `available` is the Platform capabilities: only an
// explicit false marks a section unavailable. A section is kept only when shown
// AND available.
function visibleSections(order, show, available) {
    var normalised = normaliseOrder(order)
    var visible = []
    for (var i = 0; i < normalised.length; i++) {
        var name = normalised[i]
        if (show && show[name] === false)
            continue
        if (available && available[name] === false)
            continue
        visible.push(name)
    }
    return visible
}

// What a cached copy of server data is worth. `cachedAt` is an epoch in ms,
// `nowMs` the current epoch, `maxAgeMs` the allowed age. A missing or invalid
// stamp (not a finite number, or <= 0) means there is no copy at all; a copy
// older than maxAgeMs (strictly) is stale; one exactly at the limit is still
// fresh. The names match the launcher's snapshot vocabulary.
function copyState(cachedAt, nowMs, maxAgeMs) {
    if (typeof cachedAt !== "number" || !isFinite(cachedAt) || cachedAt <= 0)
        return "none"
    if (nowMs - cachedAt > maxAgeMs)
        return "stale"
    return "fresh"
}

// The parts of the zero bilan, in the order of the visible sections. `counts`
// maps section names to numbers; weather has none. Only sections whose count
// is a number (typeof "number", zero included) are kept; sections absent from
// `counts` are skipped. Decision Q3: zero counts stay, because an empty day
// shows "0 rendez-vous, 0 appels, 0 messages…" rather than a "free day".
function bilanParts(sections, counts) {
    var parts = []
    if (!Array.isArray(sections))
        return parts
    for (var i = 0; i < sections.length; i++) {
        var section = sections[i]
        if (counts && typeof counts[section] === "number")
            parts.push({ section: section, count: counts[section] })
    }
    return parts
}

// The hourly row names one of its tiles « Now » instead of numbering it. The
// tile is the first slot that is not past — the next three hours the user is
// about to live through, which is the one a glance at the row is really about
// (maintainer, 29 December, when the row was laid out again).
//
// -1 when every slot of the day is past: late in the evening the row would
// otherwise put « Now » over a reading six hours old. The row then shows its
// hours, which is true. `slots` is what WeatherRules.daySlots returns (sorted,
// each slot carrying `past`); anything else answers -1.
function nowSlotIndex(slots) {
    if (!Array.isArray(slots))
        return -1
    for (var i = 0; i < slots.length; i++) {
        if (slots[i] && slots[i].past !== true)
            return i
    }
    return -1
}

// Which column or row of the weather section may be picked out. Only the day
// the clock is living through has a "now": when the page shows another day
// (dayOffset !== 0), nothing is highlighted — neither a column of the day view
// nor the first row of the week view (maintainer, 30 December 2026). A day
// whose slices are all past keeps -1 from nowSlotIndex.
function highlightedIndex(index, dayOffset) {
    if (dayOffset !== 0)
        return -1
    if (typeof index !== "number" || !isFinite(index) || index < 0)
        return -1
    return index
}

function pad2(value) {
    return value < 10 ? "0" + value : String(value)
}

// The local calendar day `dayOffset` (0 today, -1 yesterday, 1 tomorrow) as
// the SQL strings the history models compare their timestamps against:
// "YYYY-MM-DD HH:MM:SS", `start` inclusive and `end` exclusive. The history
// service writes and compares those columns as local wall-clock values, not
// UTC: measured in the demo container on 30 December 2026 (the library turns
// a UTC instant into local time before writing, `toLocalTimeString`, and a
// filter returns a row stamped 07:12 as 07:12 in Paris as in Tokyo). The
// boundaries therefore follow the local calendar; setDate crosses a daylight
// saving change (a day of 23 or 25 hours) instead of adding 24 hours.
function historyDayRange(now, dayOffset) {
    var day = new Date(now)
    if (isNaN(day.getTime()))
        return { start: "", end: "" }
    if (typeof dayOffset === "number" && dayOffset !== 0)
        day.setDate(day.getDate() + dayOffset)
    day.setHours(0, 0, 0, 0)
    var next = new Date(day.getTime())
    next.setDate(next.getDate() + 1)
    function sqlLocal(value) {
        return value.getFullYear() + "-" + pad2(value.getMonth() + 1)
                + "-" + pad2(value.getDate()) + " "
                + pad2(value.getHours()) + ":" + pad2(value.getMinutes())
                + ":" + pad2(value.getSeconds())
    }
    return { start: sqlLocal(day), end: sqlLocal(next) }
}
