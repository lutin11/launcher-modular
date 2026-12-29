.pragma library

// Every decision the shared weather source makes about a request: which view is
// attached, what an XmlListModel is allowed to read, and what that URL looks
// like.
//
// The source itself (qml/helpers/WeatherSource.qml) owns the two models and the
// subscription; it is QML, and no device reaches QML logic before runtime: CI
// only compiles it (AGENTS.md). Keeping the rules here costs nothing at runtime
// and lets tools/tests/run.mjs assert them, in particular the one that decides
// whether the launcher touches the network at all.
//
// The URL rule is not a reformulation: `endpoint` is the string the widget built
// inline since the weather existed, character for character, and
// `tools/tests/weatherrules.test.mjs` asserts it against the old expression
// over a matrix of cities, units and languages. Changing it here changes what
// OpenWeatherMap receives on every installation.

// The two endpoints of the weather service take the same query: city, unit,
// two-letter language, XML output, and the application key. `kind` is "weather"
// for the current conditions, "forecast" for the three-day outlook.
//
// Nothing here encodes or validates anything: the city is sent as the user
// typed it, exactly as before, and the key is handed in already decrypted by the
// caller (`launchermodular.secretValue`). The source never sees the ciphertext.
function endpoint(kind, city, unitsFormat, lang, key) {
    return "https://api.openweathermap.org/data/2.5/" + kind
            + "?q=" + city + unitsFormat
            + "&lang=" + lang + "&mode=xml&appid=" + key
}

// Two-letter language tag out of a locale name: "fr_FR" to "fr", "en_US" to
// "en". The service knows only the short tags, and an unknown one silently
// returns English, so a locale with no underscore has nothing to cut.
function language(localeName) {
    return localeName.split("_")[0]
}

// What an XmlListModel of the source may read.
//
// `attached` is the guard that matters: the models now live outside the widget,
// so without it an installation that shows no weather at all would query the
// service on every launch. `ready` is the defer that keeps the first request off
// the first frame (a model starts downloading as soon as it gets a source).
// `configured` is a city and a key; without them, the guided tour reads a
// bundled sample and anybody else reads nothing — the prompt on the widget, not
// a request.
function modelSource(end, attached, ready, configured, demo, sample) {
    if (!attached || !ready)
        return ""
    if (configured)
        return end
    return demo ? sample : ""
}

// Attaching a view returns a NEW list, like every array the launcher hands to a
// binding: pushing in place does not notify anything (AGENTS.md rule 4). A view
// already present is returned unchanged, which is what makes a double attach
// harmless instead of a debt that never gets paid back.
function attachView(views, view) {
    if (!view)
        return views
    for (var i = 0; i < views.length; i++)
        if (views[i] === view)
            return views
    return views.concat([view])
}

// Same rule: the list goes back without that view, and detaching a view that was
// never attached changes nothing.
function detachView(views, view) {
    var rest = []
    for (var i = 0; i < views.length; i++)
        if (views[i] !== view)
            rest.push(views[i])
    return rest
}

// The forecast `from` attributes are UTC with no `Z` and no offset written
// (design page-aujourdhui §7: measured `2026-12-29T12:00:00`), and `new Date()`
// in QML reads such a string as LOCAL time — it would shift every hour by the
// device offset a second time. The service writes the `T` separator; the space
// is accepted too because the old demo fixture used one. A trailing `Z` is
// tolerated the same way. Anything else is invalid and yields NaN: a bad date
// rolled over by Date.UTC (February 30th) is refused rather than shifted.
function parseUtc(text) {
    if (typeof text !== "string")
        return NaN
    var match = /^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})Z?$/
            .exec(text.replace(/^\s+|\s+$/g, ""))
    if (!match)
        return NaN
    var year = parseInt(match[1], 10)
    var month = parseInt(match[2], 10)
    var day = parseInt(match[3], 10)
    var hour = parseInt(match[4], 10)
    var minute = parseInt(match[5], 10)
    var second = parseInt(match[6], 10)
    if (month < 1 || month > 12 || day < 1 || day > 31
            || hour > 23 || minute > 59 || second > 59)
        return NaN
    var utcMs = Date.UTC(year, month - 1, day, hour, minute, second)
    // Date.UTC rolls 2030-02-30 over to March 2nd; refuse it.
    var check = new Date(utcMs)
    if (check.getUTCFullYear() !== year || check.getUTCMonth() !== month - 1
            || check.getUTCDate() !== day)
        return NaN
    return utcMs
}

// The 8 three-hour slots of the current local day, converted explicitly from
// the service's UTC timestamps. `tzOffsetMinutes` is the device's
// `new Date().getTimezoneOffset()` (Paris = -60, UTC = 0, India = -330), so
// localMs = utcMs - tzOffsetMinutes * 60000. The local calendar day is read
// with the UTC getters on purpose: localMs is already offset, so its UTC fields
// hold the local wall clock (there is no zone database here). Slots whose
// local calendar day is not today are dropped; `past` compares the slot's
// instant to nowMs.
function daySlots(entries, nowMs, tzOffsetMinutes) {
    function dayKey(localMs) {
        var date = new Date(localMs)
        return date.getUTCFullYear() * 10000
                + (date.getUTCMonth() + 1) * 100
                + date.getUTCDate()
    }
    if (Object.prototype.toString.call(entries) !== "[object Array]")
        return []
    var offsetMs = tzOffsetMinutes * 60000
    var todayKey = dayKey(nowMs - offsetMs)
    var slots = []
    for (var i = 0; i < entries.length; i++) {
        var entry = entries[i]
        if (!entry)
            continue
        var utcMs = parseUtc(entry.timefrom)
        if (isNaN(utcMs))
            continue
        var localMs = utcMs - offsetMs
        if (dayKey(localMs) !== todayKey)
            continue
        var local = new Date(localMs)
        slots.push({
            utcMs: utcMs,
            localMs: localMs,
            hour: local.getUTCHours(),
            minute: local.getUTCMinutes(),
            icon: entry.icon == null ? "" : String(entry.icon),
            iconnext: entry.iconnext == null ? "" : String(entry.iconnext),
            desc: entry.desc == null ? "" : String(entry.desc),
            temp: entry.temp == null ? "" : String(entry.temp),
            past: localMs < nowMs
        })
    }
    slots.sort(function (a, b) { return a.utcMs - b.utcMs })
    return slots
}

// The slots of the earliest local calendar day present in `entries`, for the
// guided-tour demo whose fixture dates (2030) are fixed far in the future:
// "today" would match nothing there. Same mapping and ordering as daySlots;
// none of these demo slots is marked past.
function firstDaySlots(entries, tzOffsetMinutes) {
    function dayKey(localMs) {
        var date = new Date(localMs)
        return date.getUTCFullYear() * 10000
                + (date.getUTCMonth() + 1) * 100
                + date.getUTCDate()
    }
    if (Object.prototype.toString.call(entries) !== "[object Array]")
        return []
    var offsetMs = tzOffsetMinutes * 60000
    var all = []
    for (var i = 0; i < entries.length; i++) {
        var entry = entries[i]
        if (!entry)
            continue
        var utcMs = parseUtc(entry.timefrom)
        if (isNaN(utcMs))
            continue
        var localMs = utcMs - offsetMs
        var local = new Date(localMs)
        all.push({
            utcMs: utcMs,
            localMs: localMs,
            hour: local.getUTCHours(),
            minute: local.getUTCMinutes(),
            icon: entry.icon == null ? "" : String(entry.icon),
            iconnext: entry.iconnext == null ? "" : String(entry.iconnext),
            desc: entry.desc == null ? "" : String(entry.desc),
            temp: entry.temp == null ? "" : String(entry.temp),
            past: false
        })
    }
    all.sort(function (a, b) { return a.utcMs - b.utcMs })
    if (all.length === 0)
        return []
    var firstKey = dayKey(all[0].localMs)
    var first = []
    for (var j = 0; j < all.length; j++)
        if (dayKey(all[j].localMs) === firstKey)
            first.push(all[j])
    return first
}
