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

var DEFAULT_ORDER = ["agenda", "weather", "calls", "messages", "favorites"]

// Accepts anything for `order` (undefined, null, a partial or dirty list) and
// returns a NEW array holding all five known section names exactly once: the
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
// explicit false marks a section unavailable (favorites are always available,
// so they have no key there). A section is kept only when shown AND available.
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
