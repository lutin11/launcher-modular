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

// The 8 three-hour slots of one local calendar day, converted explicitly from
// the service's UTC timestamps. `tzOffsetMinutes` is the device's
// `new Date().getTimezoneOffset()` (Paris = -60, UTC = 0, India = -330), so
// localMs = utcMs - tzOffsetMinutes * 60000. The local calendar day is read
// with the UTC getters on purpose: localMs is already offset, so its UTC fields
// hold the local wall clock (there is no zone database here). `dayOffset` moves
// the day that is kept: 0 is today (what the widget has always read), 1 is
// tomorrow — the « Aujourd'hui » page lets the user walk forward into the
// forecast, so a slot of another day is dropped, not silently kept. `past`
// compares the slot's true instant to nowMs, which is what makes a whole past
// day read as past and a future day not.
function daySlots(entries, nowMs, tzOffsetMinutes, dayOffset) {
    function dayKey(localMs) {
        var date = new Date(localMs)
        return date.getUTCFullYear() * 10000
                + (date.getUTCMonth() + 1) * 100
                + date.getUTCDate()
    }
    if (Object.prototype.toString.call(entries) !== "[object Array]")
        return []
    var offsetMs = tzOffsetMinutes * 60000
    var wanted = new Date(nowMs - offsetMs)
    if (typeof dayOffset === "number" && dayOffset !== 0)
        wanted.setUTCDate(wanted.getUTCDate() + dayOffset)
    var todayKey = wanted.getUTCFullYear() * 10000
            + (wanted.getUTCMonth() + 1) * 100
            + wanted.getUTCDate()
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
            // The column of the « Aujourd'hui » table shows more than the sky:
            // the wind and the humidity come along, under the names the model
            // roles use (qml/helpers/WeatherSource.qml).
            windSpeed: entry.windspeed == null ? "" : String(entry.windspeed),
            windDir: entry.winddir == null ? "" : String(entry.winddir),
            humidity: entry.humidityvalue == null ? "" : String(entry.humidityvalue),
            // Compare the two TRUE instants. `localMs` is shifted (its UTC fields
            // hold the local wall clock), so comparing it to nowMs compared a Paris
            // reading an hour in the future: a slot was dimmed one hour after it
            // had really passed (found by tools/tests/weatherrules.test.mjs, which
            // covers this rule since 29 December).
            past: utcMs < nowMs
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
            windSpeed: entry.windspeed == null ? "" : String(entry.windspeed),
            windDir: entry.winddir == null ? "" : String(entry.winddir),
            humidity: entry.humidityvalue == null ? "" : String(entry.humidityvalue),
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

// ---------------------------------------------------------------------------
// The day cut into slices (the « Aujourd'hui » row).
//
// The maintainer asked on 29 December, on the device: ask the user into how many
// slices a day is cut — one column per slice — and from what hour to what hour
// it is shown, midnight to midnight by default. Two of these rules exist so the
// question is asked honestly: the slices offered cannot be finer than the data
// the service actually sends, and a column has to say what it holds.
// ---------------------------------------------------------------------------

// The step assumed when nothing has been measured yet: three hours, what the
// free forecast of the service answers (measured 29 December, design
// page-aujourdhui §7). A list of slice counts is never allowed to be empty, so
// an unmeasured precision is read as this one rather than as zero.
var DEFAULT_STEP_MINUTES = 180

// The same, as the day's default cut: eight slices of three hours.
var DEFAULT_SLICE_COUNT = 8

// The precision the service answers with, in minutes: the smallest gap between
// two readable stamps. 180 for the three-hourly forecast, 60 for an hourly one.
// 0 when there is nothing to measure (fewer than two readable stamps) — the
// caller then uses DEFAULT_STEP_MINUTES instead of pretending a precision.
//
// The smallest gap, not the average: one missing stamp must not raise the
// measured precision (it would only make the offered slices coarser), and an
// extra stamp never lowers it below what two consecutive answers really are.
function stepMinutes(stamps) {
    if (Object.prototype.toString.call(stamps) !== "[object Array]")
        return 0
    var times = []
    for (var i = 0; i < stamps.length; i++) {
        var utcMs = parseUtc(stamps[i])
        if (!isNaN(utcMs))
            times.push(utcMs)
    }
    if (times.length < 2)
        return 0
    times.sort(function (a, b) { return a - b })
    var best = 0
    for (var j = 1; j < times.length; j++) {
        var gap = times[j] - times[j - 1]
        if (gap > 0 && (best === 0 || gap < best))
            best = gap
    }
    return best > 0 ? Math.round(best / 60000) : 0
}

// Into how many slices a day may be cut for a measured step: a slice has to hold
// a whole number of readings, at least one, and a whole number of slices has to
// fill the day. Three-hourly data therefore offers 1, 2, 4 and 8 — six columns of
// four hours would draw one reading as if it covered a window it does not cover.
// Hourly data offers every divisor of 24. An unknown step is read as
// DEFAULT_STEP_MINUTES, so the list is never empty.
function allowedSliceCounts(step) {
    var minutes = (typeof step === "number" && step > 0) ? step : DEFAULT_STEP_MINUTES
    var counts = []
    for (var count = 1; count <= 24; count++) {
        if (24 % count !== 0)
            continue
        var sliceMinutes = (24 / count) * 60
        if (sliceMinutes >= minutes && sliceMinutes % minutes === 0)
            counts.push(count)
    }
    return counts
}

// The day, cut into `sliceCount` slices, keeping those opening inside
// [startHour, endHour) — midnight to midnight by default. A window no slice
// opens inside falls back to the slices crossing it, so a day is never drawn
// empty (see the guard in the loop). `slots` is what
// daySlots or firstDaySlots returned for one local day (sorted, each with
// hour/minute/temp/icon/localMs).
//
// What a column holds, and why that:
//
//   hour/minute  the hour it opens — the label the row prints
//   localMs      the instant it opens, for callers that need one
//   temp         the mean of the readings inside, rounded. One number per
//                column is what « one column per slice » means; a slice with no
//                readable number says nothing rather than repeating a neighbour
//   icon         the drawing of the reading closest to the middle of the slice
//                (the earlier one on a tie): the sky of the slice, not of its
//                first minute
//   desc         the words of that same reading, for a caller that shows them
//   count        how many readings were merged. 1 when the data step is the
//                slice itself — three-hourly data cut by 8, the common case
//   past         the slice is over: it ends at or before `nowMs`. A slice the
//                day is living through therefore stays bright, and the first
//                slice that is not past is the one TodayRules.nowSlotIndex names
//                « Maintenant »
//
// Two silences are refused: a slice holding no reading is dropped, not drawn
// (an empty column reads as a hole in the answer), and a window where `endHour`
// is not after `startHour` (18 to 08 is the night, not today) falls back to the
// whole day — a setting nobody can have meant must not blank the row. An invalid
// `sliceCount` falls back to DEFAULT_SLICE_COUNT; the setting page is what keeps
// the choice inside allowedSliceCounts().
// A reading is kept only when it parses to a number: the service answers "" when
// a field is missing, and an empty string inside a mean would poison it.
function pushNumber(values, text) {
    var value = parseFloat(text)
    if (!isNaN(value))
        values.push(value)
}

function mean(values) {
    var sum = 0
    for (var i = 0; i < values.length; i++)
        sum += values[i]
    return sum / values.length
}

// The reading of a slice carrying the strongest wind, as { speed, dir }. A slice
// where nobody reports a speed says nothing ({ speed: null, dir: "" }) rather
// than 0, which would read as calm air.
function strongestWind(members) {
    var best = { speed: null, dir: "" }
    for (var i = 0; i < members.length; i++) {
        var speed = parseFloat(members[i].windSpeed)
        if (isNaN(speed))
            continue
        if (best.speed === null || speed > best.speed) {
            best.speed = speed
            best.dir = members[i].windDir == null ? "" : String(members[i].windDir)
        }
    }
    return best
}

// The bearing a compass code names, in degrees clockwise from north. The service
// answers `windDirection/@code` (the 16 codes, and `deg` beside them); the page
// draws an arrow, which needs a number. An empty or unknown code says nothing
// (null) rather than pointing north: a wrong arrow on a column is worse than a
// missing one. `hasOwnProperty` is what keeps "constructor" from answering a
// bearing through the prototype.
var COMPASS_BEARINGS = {
    N: 0, NNE: 22.5, NE: 45, ENE: 67.5, E: 90, ESE: 112.5, SE: 135, SSE: 157.5,
    S: 180, SSW: 202.5, SW: 225, WSW: 247.5, W: 270, WNW: 292.5, NW: 315,
    NNW: 337.5
}

function windBearing(code) {
    if (typeof code !== "string")
        return null
    var key = code.trim().toUpperCase()
    if (!Object.prototype.hasOwnProperty.call(COMPASS_BEARINGS, key))
        return null
    return COMPASS_BEARINGS[key]
}

// How far an up-pointing arrow must turn, clockwise, to show the wind: the code
// names where the wind comes FROM, so the arrow of a south wind points up (the
// air goes north), and a south-west wind turns it 45 degrees to the right.
// Asked on the device on 30 December: « remplacer le texte de la direction du
// vent par des fleches ». null when the code says nothing, and the drawer shows
// no arrow at all.
function windArrowRotation(code) {
    var from = windBearing(code)
    if (from === null)
        return null
    return (from + 180) % 360
}

function sliceDay(slots, sliceCount, startHour, endHour, nowMs) {
    if (Object.prototype.toString.call(slots) !== "[object Array]" || slots.length === 0)
        return []

    var count = sliceCount
    if (typeof count !== "number" || count < 1 || count > 24 || 24 % count !== 0)
        count = DEFAULT_SLICE_COUNT
    var from = startHour
    if (typeof from !== "number" || from % 1 !== 0 || from < 0 || from > 23)
        from = 0
    var to = endHour
    if (typeof to !== "number" || to % 1 !== 0 || to < 1 || to > 24)
        to = 24
    if (to <= from) {
        from = 0
        to = 24
    }

    // Two midnights, because the slots carry two kinds of instant and mixing them
    // is the bug this function exists not to repeat: `localMs` is shifted so its
    // UTC fields read the local wall clock (that is how the row prints 06:00
    // without a zone database), `utcMs` is the true instant. `past` therefore
    // compares true instants; the `localMs` handed back is the shifted one, like
    // the slots'.
    var dayStartLocalMs = NaN
    var dayStartUtcMs = NaN
    var sliceMinutes = (24 / count) * 60
    var slices = []
    // Slices that cross the window without opening inside it (see the guard
    // below). Kept apart so they never mix into the normal list.
    var spanning = []
    for (var start = 0; start < 24 * 60; start += sliceMinutes) {
        var members = []
        for (var i = 0; i < slots.length; i++) {
            var slot = slots[i]
            if (!slot || typeof slot.hour !== "number")
                continue
            var slotMinutes = slot.hour * 60 + (typeof slot.minute === "number" ? slot.minute : 0)
            if (typeof slot.localMs === "number" && !isNaN(slot.localMs)) {
                var candidate = slot.localMs - slotMinutes * 60000
                if (isNaN(dayStartLocalMs) || candidate < dayStartLocalMs)
                    dayStartLocalMs = candidate
                // A slot without utcMs is read as UTC (offset 0): the slice then
                // still says something about its hour, it just cannot know when.
                var utc = typeof slot.utcMs === "number" && !isNaN(slot.utcMs)
                        ? slot.utcMs : slot.localMs
                var utcCandidate = utc - slotMinutes * 60000
                if (isNaN(dayStartUtcMs) || utcCandidate < dayStartUtcMs)
                    dayStartUtcMs = utcCandidate
            }
            if (slotMinutes >= start && slotMinutes < start + sliceMinutes)
                members.push(slot)
        }
        if (members.length === 0)
            continue
        // The window is judged on where the slice opens: "a column opening
        // after the last hour is not shown" is what the settings say, and one
        // opening before the first hour is a column of a day the user did not
        // ask for. Except when the window is narrower than one slice: the slice
        // containing it is then the only thing the day has to show, and it goes
        // to "spanning" — measured 30 December, one column of 24 hours with a
        // 06:00-21:00 window drew an empty card on the page.
        if (start >= to * 60 || start + sliceMinutes <= from * 60)
            continue
        var target = start >= from * 60 ? slices : spanning

        var middle = start + sliceMinutes / 2
        var best = members[0]
        var bestGap = -1
        var temps = []
        var speeds = []
        var humidities = []
        for (var j = 0; j < members.length; j++) {
            var member = members[j]
            var gap = Math.abs(member.hour * 60
                                + (typeof member.minute === "number" ? member.minute : 0)
                                - middle)
            if (bestGap < 0 || gap < bestGap) {
                bestGap = gap
                best = member
            }
            pushNumber(temps, member.temp)
            pushNumber(humidities, member.humidity)
        }

        var openUtcMs = isNaN(dayStartUtcMs) ? NaN : dayStartUtcMs + start * 60000
        var wind = strongestWind(members)
        target.push({
            hour: Math.floor(start / 60),
            minute: start % 60,
            localMs: isNaN(dayStartLocalMs) ? NaN : dayStartLocalMs + start * 60000,
            utcMs: openUtcMs,
            temp: temps.length > 0 ? String(Math.round(mean(temps))) : "",
            // Wind force: the strongest reading of the slice, with its own
            // direction. A mean would say "light wind" on a gusty day.
            windSpeed: wind.speed === null ? "" : String(wind.speed),
            windDir: wind.dir,
            humidity: humidities.length > 0 ? String(Math.round(mean(humidities))) : "",
            icon: best.icon == null ? "" : String(best.icon),
            desc: best.desc == null ? "" : String(best.desc),
            count: members.length,
            past: !isNaN(openUtcMs) && openUtcMs + sliceMinutes * 60000 <= nowMs
        })
    }
    return slices.length > 0 ? slices : spanning
}

// ---------------------------------------------------------------------------
// The week view of the same answer (the « Aujourd'hui » page, week mode).
// ---------------------------------------------------------------------------

// One row per local calendar day, from `dayOffset` days ahead of today, at most
// `maxDays` rows (seven for the weekly view the maintainer asked on 29 December:
// the current day, then the six next). `entries` is the whole forecast list as
// the model holds it — the free answer covers about five days, so a week of
// seven rows is not always there, and this rule says so by omission: a day with
// no reading gets no row rather than a row of invented numbers.
//
// What a row holds:
//
//   dayUtcMs   the TRUE instant of that day's local midnight. Formatting the
//              day name from it is safe: `Qt.formatDateTime` reads a real
//              instant in the device zone, which is what a calendar day is
//   tempMin /
//   tempMax    the extremes of the day, rounded: one temperature per day would
//              hide a frost nobody would dress for
//   icon/desc  the reading nearest local noon — the sky a day is remembered by,
//              not the sky of its first hour
//   windSpeed  the strongest reading of the day, with its direction, for the
//              same reason as a slice: a mean would call a gale a breeze
//   humidity   the mean of the day, rounded
//   count      how many readings were merged, so a caller can say a day is only
//              partly covered
function weekDays(entries, nowMs, tzOffsetMinutes, dayOffset, maxDays) {
    if (Object.prototype.toString.call(entries) !== "[object Array]")
        return []
    var days = typeof maxDays === "number" && maxDays > 0 ? maxDays : 7
    var slots = []
    for (var offset = 0; offset < days; offset++) {
        var day = daySlots(entries, nowMs, tzOffsetMinutes,
                           (typeof dayOffset === "number" ? dayOffset : 0) + offset)
        if (day.length === 0)
            continue

        var temps = []
        var humidities = []
        var midday = day[0]
        var bestGap = -1
        for (var i = 0; i < day.length; i++) {
            var slot = day[i]
            var minutes = slot.hour * 60 + (typeof slot.minute === "number" ? slot.minute : 0)
            var gap = Math.abs(minutes - 12 * 60)
            if (bestGap < 0 || gap < bestGap) {
                bestGap = gap
                midday = slot
            }
            pushNumber(temps, slot.temp)
            pushNumber(humidities, slot.humidity)
        }
        var wind = strongestWind(day)
        // The first slot of the day is the earliest of the day (daySlots sorts),
        // so its true instant minus its own minutes is local midnight.
        var firstMinutes = day[0].hour * 60
                + (typeof day[0].minute === "number" ? day[0].minute : 0)
        var startUtc = typeof day[0].utcMs === "number" ? day[0].utcMs : NaN
        if (temps.length === 0)
            continue
        slots.push({
            dayUtcMs: isNaN(startUtc) ? NaN : startUtc - firstMinutes * 60000,
            tempMin: String(Math.round(Math.min.apply(null, temps))),
            tempMax: String(Math.round(Math.max.apply(null, temps))),
            icon: midday.icon == null ? "" : String(midday.icon),
            desc: midday.desc == null ? "" : String(midday.desc),
            windSpeed: wind.speed === null ? "" : String(wind.speed),
            windDir: wind.dir,
            humidity: humidities.length > 0 ? String(Math.round(mean(humidities))) : "",
            count: day.length
        })
    }
    return slots
}
