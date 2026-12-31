.pragma library

// The only place in the app that knows the grammar of the Frontier Silicon
// "fsapi" interface spoken by the TechniSat DIGITRADIO 143 CD and the Majority
// Quadriga. QML never sees an API string: it asks for a URL, hands the answer
// body back, and gets { ok, status, value } or a list of items.
//
// Everything here is measured on the two devices of the maintainer on
// 30 December 2026 (firmwares ir-cui-FS2340-0000-0292_V4.6.15.387cda-1A24 and
// ir-cui-FS2340-0000-0376_V4.6.10.af681c-1A16). The commands that prove each
// fact are in docs/work/page-hifi/design-page-hifi.md §1, the raw bytes in
// tools/tests/fixtures/hifi/. Three points are worth repeating, because they
// are not what the public documentation suggests:
//
//   * the verb is part of the path (GET/, SET/, LIST_GET_NEXT/), not of HTTP,
//     which is always GET — a bare node answers 404 on these firmwares;
//   * HTTP 200 is not a success: the status is in the body, and a refused
//     write arrives as 200 carrying <status>FS_NODE_BLOCKED</status>;
//   * the paging key of a list is a decimal number, 4294967295 means « from the
//     start », and the next page is asked with the key of the last item
//     received (measured: key 9 with maxItems 2 on an 11-item list returns
//     items 10 and 11 plus <listend/>; asking past the end answers
//     <status>FS_LIST_END</status>).
//
// A .pragma library file cannot import another one, so the host check needed to
// build a URL lives here rather than in HiFiConfig.js. The settings form
// imports both libraries and calls this one.

// First key of any list, as the device's own web app sends it.
var LIST_START_KEY = "4294967295"

// How many memories a remote control's keypad carries, and therefore how many
// the page offers: the sheet of memories is that keypad (1 to 9 over three
// rows, then Mute, 10 and Power). It is a limit of the interface, not of the
// devices: measured on 31 December the Majority names 9 of its 40 slots and the
// TechniSat 2 of 30, so both fit on the pad today. What does not fit is listed
// as unreachable by padTable rather than renumbered onto it.
var PAD_KEYS = 10

// The two values of `netRemote.play.control` the page sends, from the table
// measured on the Majority on 31 December (design §1.3ter): 1 puts the reader
// back in the state where the CD was heard playing (status 2); 2 is the only
// value that moved that state (status 2 -> 3). No further name is given: 3 and
// 4 were accepted without a measurable effect and 5 to 9 were refused, so the
// skip and seek keys have no value to send.
var TRANSPORT_PLAY = 1
var TRANSPORT_STOP = 2

// The nodes this page reads or writes, named once. A node a firmware does not
// have (measured: play.info.title is absent where play.info.text exists)
// answers FS_NODE_DOES_NOT_EXIST, which the page reads as « hide that
// control », never as an error.
var NODE = {
    "power": "netRemote.sys.power",
    "mode": "netRemote.sys.mode",
    "volume": "netRemote.sys.audio.volume",
    "mute": "netRemote.sys.audio.mute",
    "station": "netRemote.play.info.name",
    "detail": "netRemote.play.info.text",
    // Whether the reader is reading. Measured on 31 December: this is the only
    // node that answers about playback itself. `play.info.name` was empty on
    // the Majority **while a CD was audibly playing track 6**, and
    // `play.position` and `play.info.duration` stayed 0 — so a page that reads
    // the name to decide whether something plays tells the user « nothing is
    // playing » while music comes out of the box (reported from the phone the
    // same evening, and the reason this node is read).
    "playStatus": "netRemote.play.status",
    // The reader's only command, written with a value (measured 31 December on
    // the Majority with a CD playing, design §1.3ter): 2 is the one value that
    // changed the state read back (status 2 -> 3), 1 brought it back to 2 —
    // where the CD was heard playing. Values 0 and 5 to 9 were refused even
    // while the CD played, so the skip keys have no command to send.
    "playControl": "netRemote.play.control",
    "volumeSteps": "netRemote.sys.caps.volumeSteps",
    "modes": "netRemote.sys.caps.validModes",
    "radioId": "netRemote.sys.info.radioId",
    "version": "netRemote.sys.info.version",
    // The memories of the current source. Measured on the Majority on 31
    // December: nav.presets answers FS_NODE_BLOCKED while nav.state is 0, and
    // its list once 1 is written (the maker's own web page writes that first,
    // « Ensure that the navigation nodes are enabled »). nav.caps says whether
    // the source has any at all. Writing selectPreset is what changes station.
    "navState": "netRemote.nav.state",
    "navCaps": "netRemote.nav.caps",
    "presets": "netRemote.nav.presets",
    "selectPreset": "netRemote.nav.action.selectPreset"
}

// ------------------------------------------------------------------ addresses --

// A host as typed by the user: an IPv4 address or a name, nothing else. A path,
// a query or a userinfo in there would move the commands to another resource
// than the device the page was configured for, so they are refused instead of
// encoded. IPv6 is not accepted: these devices answer on IPv4 only.
function isHost(value) {
    var host = String(value === undefined || value === null ? "" : value).trim()
    if (host.length === 0 || host.length > 253)
        return false
    return /^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$/.test(host)
}

function hostOf(host) {
    return isHost(host) ? String(host).trim() : ""
}

// The description document to ask first: it carries the fsapi endpoint.
function deviceUrl(host) {
    var host_name = hostOf(host)
    return host_name.length > 0 ? "http://" + host_name + "/device" : ""
}

// The /device body, plus the host it was asked on -> the fsapi base, without a
// trailing slash. A missing or unusable <webfsapi> falls back to /fsapi on the
// same host, which is where both measured devices answer anyway.
//
// The answer comes from the network, so it does not get to choose the host: an
// endpoint naming another one is ignored. Without that rule a single reply
// could send every later request, PIN included, somewhere else on the network.
function endpointFromDevice(body, host) {
    var expected = hostOf(host)
    if (expected.length === 0)
        return ""
    var fallback = "http://" + expected + "/fsapi"
    var found = first(String(body === undefined || body === null ? "" : body),
                      /<webfsapi>([^<]*)<\/webfsapi>/)
    if (found.length === 0)
        return fallback
    var parts = /^http:\/\/([^:\/]+)(?::(\d{1,5}))?\/([A-Za-z0-9_-]+)\/?$/.exec(found)
    if (!parts || parts[1].toLowerCase() !== expected.toLowerCase())
        return fallback
    return "http://" + parts[1] + (parts[2] ? ":" + parts[2] : "") + "/" + parts[3]
}

// An fsapi base built by this file, accepted only in the shape it wrote. This
// is what stops a value from another page, or a hand-edited config, from
// turning a command URL into a request for someone else.
function cleanBase(base) {
    var value = String(base === undefined || base === null ? "" : base).trim()
    return /^http:\/\/[A-Za-z0-9.-]+(:\d{1,5})?\/[A-Za-z0-9_-]+$/.test(value) ? value : ""
}

// One read. The pin is always sent: measured on the Majority, a request with no
// pin parameter answers 500 with an HTML page, and pin= or a wrong pin answers
// 403 « Error ». Both mean « the code was refused », see isAuthFailure.
function readUrl(base, node, pin) {
    var clean = cleanBase(base)
    if (clean.length === 0)
        return ""
    return clean + "/GET/" + node + "?pin=" + encoded(pin)
}

// One write. The value is encoded, so a label or an odd pin cannot open a
// second parameter.
function writeUrl(base, node, pin, value) {
    var clean = cleanBase(base)
    if (clean.length === 0)
        return ""
    return clean + "/SET/" + node + "?pin=" + encoded(pin) +
           "&value=" + encodeURIComponent(String(value === undefined ? "" : value))
}

// One page of a list. key is the last key received, or LIST_START_KEY to start.
function listUrl(base, node, pin, key, maxItems) {
    var clean = cleanBase(base)
    if (clean.length === 0)
        return ""
    var from = /^\d+$/.test(String(key)) ? String(key) : LIST_START_KEY
    var count = parseInt(maxItems, 10)
    if (isNaN(count) || count < 1)
        count = 12
    return clean + "/LIST_GET_NEXT/" + node + "/" + from +
           "?pin=" + encoded(pin) + "&maxItems=" + count
}

function encoded(pin) {
    return encodeURIComponent(String(pin === undefined || pin === null ? "" : pin))
}

// ------------------------------------------------------------------- answers --

// A scalar answer -> { ok, status, value, type }.
//
// value is the text between the type tags (« 33 », « FRANCE INTER    »), or
// null when the answer carries none: a successful write answers FS_OK with no
// <value> at all, and so does every refused status. type is the tag the device
// chose (u8, u32, c8_array…), kept for the debug log only: the page never
// branches on it, since the same reading is typed differently by firmware.
//
// An empty body, or one that is not an fsapi answer (an HTML error page from
// the device, a proxy), gives ok false with an empty status: never a success.
function parse(body) {
    var text = String(body === undefined || body === null ? "" : body)
    var status = first(text, /<status>([A-Z0-9_]+)<\/status>/)
    var answer = { "ok": status === "FS_OK", "status": status, "value": null, "type": "" }
    var value = /<value><([a-z0-9_]+)>([^<]*)<\/[a-z0-9_]+><\/value>/.exec(text)
    if (value) {
        answer.type = value[1]
        answer.value = value[2]
    }
    return answer
}

// A list answer -> { ok, status, items, end }.
//
// items is [{ key, fields }], fields holding one string per <field> (for the
// source table: id, label, selectable). end is true when the device has nothing
// more: either <listend/> beside the last item, or FS_LIST_END when a page was
// asked past the end. Reading a whole list means looping while end is false,
// asking each time with nextKey() of what was kept.
function parseList(body) {
    var text = String(body === undefined || body === null ? "" : body)
    var status = first(text, /<status>([A-Z0-9_]+)<\/status>/)
    var items = []
    var item = /<item key="(\d+)">([\s\S]*?)<\/item>/g
    var match
    while ((match = item.exec(text)) !== null) {
        var fields = {}
        var field = /<field name="([^"]+)"><[a-z0-9_]+>([^<]*)<\/[a-z0-9_]+><\/field>/g
        var one
        while ((one = field.exec(match[2])) !== null)
            fields[one[1]] = one[2]
        items.push({ "key": match[1], "fields": fields })
    }
    return {
        "ok": status === "FS_OK",
        "status": status,
        "items": items,
        "end": text.indexOf("<listend/>") >= 0 || status === "FS_LIST_END"
    }
}

// The source table of one device, in the order the device lists it, with its
// own labels. Nothing is invented here: the TechniSat and the Majority do not
// use the same keys for the same thing (key 4 is DAB+ on one, FM on the other),
// so a page numbering sources itself would switch the wrong input.
//
// The selectable flag is kept, but it is not a promise: measured on the
// TechniSat, « Line in » is selectable=1 and refuses the write — the device
// answers and the mode stays where it was. So the page re-reads NODE.mode after
// asking and shows what the device says it is on.
function sources(items) {
    var list = []
    if (!items)
        return list
    for (var i = 0; i < items.length; i++) {
        var fields = items[i].fields
        if (!fields || !fields.label)
            continue
        list.push({
            "key": String(items[i].key),
            "id": fields.id || "",
            "label": trimDeviceText(fields.label),
            "selectable": fields.selectable === "1"
        })
    }
    return list
}

// The memories of the source the device is on, in the order it lists them,
// under the names it gave them. Measured on the Majority on 31 December, once
// nav.state is armed: 12 items, keys 0 to 11, fields « name », « type » and
// « url » (empty for a DAB station). The names are the user's own, padded like
// every text field, and two of them were identical (« RCA » twice, two DAB
// ensembles): the page therefore shows the name and keeps the device's key,
// never a number it made up.
//
// The key IS the value to write to selectPreset: the maker's page writes
// `data[0] - 1` where data[0] is the row number it displays from 1, which is
// the same 0-based index the device used as the item key.
function presets(items) {
    var list = []
    if (!items)
        return list
    for (var i = 0; i < items.length; i++) {
        var fields = items[i].fields
        if (!fields)
            continue
        // Trimmed first, and empty after that means « free slot ». Measured on
        // the TechniSat, ten of twelve items carried an empty name and the two
        // devices pad text to a fixed width, so a free slot can just as well
        // arrive as a row of spaces: testing the raw field would have kept it
        // and shown a row that can be neither named nor played.
        var name = trimDeviceText(fields.name)
        if (name.length === 0)
            continue
        list.push({
            "key": String(items[i].key),
            "name": name,
            "type": trimDeviceText(fields.type)
        })
    }
    return list
}

// Whether the source the device is on has memories at all, from nav.caps.
// Bit 0x2 means « this mode has presets », bit 0x4 « they may be rewritten »,
// both read out of the maker's own page. Measured: 7 on the TechniSat, 3 on the
// Majority — bit 0x2 set on both, bit 0x4 on the TechniSat only, and the page
// never rewrites one either way. An unreadable caps answers false: a keyboard
// that would be refused is worse than no keyboard.
function modeHasPresets(caps) {
    var value = parseInt(caps, 10)
    // Negative is the page's own « never read », not a device answer: a caps of
    // -1 would test bit 0x2 as set (two's complement) and show a key for a
    // device that has said nothing. Only a real, readable caps opens the sheet.
    if (isNaN(value) || value < 0)
        return false
    return (value & 2) !== 0
}

// The memories laid out on a remote control's keypad: `count` fixed keys, where
// the key printed N carries the device's key N-1. Measured on both devices, and
// the maker's own page does the same thing: it numbers a row from 1 and writes
// that row minus one to selectPreset.
//
// A position the device left nameless stays a key, and a dead one — like the
// empty memory of a radio, which takes a press and answers nothing. Measured
// 2026-12-31: the Majority had named 9 of its 40 slots, the TechniSat 2 of 30.
//
// Positions, not rows of the answer: the TechniSat answered key 0 and key 1 with
// the same name and the same URL, so the only way to keep two keys distinct is
// to anchor them to the position the device itself used.
//
// Anything at or past `count` goes into `beyond`. Renumbering it onto the pad
// would invent a position the device does not have; the page says it cannot
// reach it instead. Measured: `beyond` is empty on both devices today.
function padTable(memories, count) {
    var list = memories || []
    var named = {}
    for (var i = 0; i < list.length; i++)
        named[String(list[i].key)] = list[i].name
    var slots = []
    for (var p = 0; p < count; p++) {
        var name = named[String(p)]
        slots.push({ "position": p + 1, "key": String(p),
                     "name": name === undefined ? "" : name })
    }
    var beyond = []
    for (var j = 0; j < list.length; j++) {
        var key = parseInt(list[j].key, 10)
        if (isNaN(key) || key >= count)
            beyond.push(list[j])
    }
    return { "slots": slots, "beyond": beyond }
}

// The key to ask the next page with, or LIST_START_KEY when nothing came back.
function nextKey(items) {
    if (!items || items.length === 0)
        return LIST_START_KEY
    return String(items[items.length - 1].key)
}

// -------------------------------------------------------------------- values --

// Does the device say it is reading? **True only on the value measured with an
// ear next to the box**: 2 was read on the TechniSat while France Inter was
// playing and on the Majority while a CD was playing track 6 (31 December).
//
// Everything else is false, and that is deliberate: the other value seen on
// these firmwares so far is 3, which appeared after a transport write and was
// never heard. Calling it « stopped » would be an interpretation — a paused
// disc would get a sentence saying nothing plays — so this function answers one
// question only, and the page stays silent rather than claiming. Same rule as
// the pad's grey keys, which wait for a `nav.caps` the device actually named
// (design §1.3ter).
function isReading(value) {
    return parseInt(value, 10) === 2
}


// The device pads its text fields to a fixed width (« FRANCE INTER    »,
// measured), and pads some of them on the left too. The padding is not content:
// it would push the row of the station name to the ellipsis for nothing.
function trimDeviceText(value) {
    return String(value === undefined || value === null ? "" : value).replace(/^\s+|\s+$/g, "")
}

// The volume range of a device: the number of steps it reports, 0 when it does
// not (a device without the node is a device whose slider cannot be scaled).
function volumeLimit(steps) {
    var count = parseInt(steps, 10)
    return isNaN(count) || count < 1 ? 0 : count
}

// A step inside the device's range. An unreadable value is 0 (silence) rather
// than the old number: a page showing 9 while the device is at 20 would then
// write 9 back on the next touch.
function clampVolume(value, steps) {
    var limit = volumeLimit(steps)
    if (limit === 0)
        return 0
    var wanted = parseInt(value, 10)
    if (isNaN(wanted))
        return 0
    return wanted < 0 ? 0 : (wanted > limit ? limit : wanted)
}

// Slider position, 0..100, of a step count. 0 when the device gave no range, so
// the page can hide the slider instead of showing a dead one.
function percentFromVolume(value, steps) {
    var limit = volumeLimit(steps)
    if (limit === 0)
        return 0
    return Math.round(clampVolume(value, steps) * 100 / limit)
}

// The step a slider position asks for. Round, not floor: at 100 % the user
// means the loudest step, and flooring 33 * 100 / 100 gives 33 only by luck
// while 99.5 of a dragged slider would answer 32.
function volumeFromPercent(percent, steps) {
    var limit = volumeLimit(steps)
    if (limit === 0)
        return 0
    var position = parseFloat(percent)
    if (isNaN(position))
        return 0
    if (position < 0)
        position = 0
    if (position > 100)
        position = 100
    return Math.round(position * limit / 100)
}

// ------------------------------------------------------------------ transport --

// « The code does not open this device » rather than « this device is not
// there ». Measured: 403 is what a wrong or missing pin costs, while an
// unreachable device answers with status 0 and no body at all. Telling the two
// apart is what makes the settings page say « check the code » instead of
// « check the cable ».
function isAuthFailure(status) {
    return status === 401 || status === 403
}

// A body is worth parsing only when the transport answered: these firmwares
// answer 200 with an HTML error page when a request is malformed (measured on a
// request missing its pin), so the page checks the status before reading a body
// and treats anything but 200 as « nothing to read ».

// ------------------------------------------------------------------ internals --

function first(text, pattern) {
    var found = pattern.exec(text)
    return found ? found[1] : ""
}
