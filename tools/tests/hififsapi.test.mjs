// The protocol boundary of the Hi-Fi page (qml/pages/hifi/FsApi.js): the URLs
// of the Frontier Silicon fsapi interface and the reading of its answers.
//
// The fixtures under fixtures/hifi/ are the bytes two real devices answered on
// 30 December 2026 (see their README and docs/work/page-hifi/design-page-hifi.md
// §1). That matters for one reason: the interesting behaviours here are exactly
// the ones the public documentation does not tell — the verb inside the path, a
// refusal arriving with HTTP 200, a paging key that starts at 4294967295 — and
// an invented fixture would have been written from the documentation.

import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import path from "node:path"
import { fileURLToPath } from "node:url"
import { loadLibrary } from "./harnais.mjs"

const FsApi = loadLibrary("qml/pages/hifi/FsApi.js",
                          ["LIST_START_KEY", "NODE", "isHost", "deviceUrl",
                           "endpointFromDevice", "cleanBase", "readUrl",
                           "writeUrl", "listUrl", "parse", "parseList",
                           "sources", "presets", "modeHasPresets",
                           "PAD_KEYS", "padTable", "nextKey",
                           "trimDeviceText",
                           "volumeLimit", "clampVolume", "percentFromVolume",
                           "volumeFromPercent", "isAuthFailure", "isReading",
                           "TRANSPORT_PLAY", "TRANSPORT_STOP"])

const FIXTURES = path.join(path.dirname(fileURLToPath(import.meta.url)),
                           "fixtures", "hifi")
function fixture(name) {
    return readFileSync(path.join(FIXTURES, name), "utf8")
}

const BASE = "http://192.168.1.13:80/fsapi"

export default {
    "the device description carries the fsapi endpoint it answers on": () => {
        assert.equal(FsApi.endpointFromDevice(fixture("device-majority.xml"),
                                              "192.168.1.13"),
                     "http://192.168.1.13:80/fsapi")
        assert.equal(FsApi.endpointFromDevice(fixture("device-technisat.xml"),
                                              "192.168.1.32"),
                     "http://192.168.1.32:80/fsapi")
    },

    "a description without webfsapi falls back to /fsapi on the same host": () => {
        assert.equal(FsApi.endpointFromDevice("<netRemote><version>x</version></netRemote>",
                                              "192.168.1.9"),
                     "http://192.168.1.9/fsapi")
        assert.equal(FsApi.endpointFromDevice("", "192.168.1.9"),
                     "http://192.168.1.9/fsapi")
        assert.equal(FsApi.endpointFromDevice(undefined, "192.168.1.9"),
                     "http://192.168.1.9/fsapi")
    },

    "an endpoint naming another host is ignored, the PIN travels no further": () => {
        // The description comes from the network. Following it to another host
        // would send every later request, code included, to that host.
        const hijack = "<netRemote><webfsapi>http://192.168.1.9:65535/evil</webfsapi></netRemote>"
        assert.equal(FsApi.endpointFromDevice(hijack, "192.168.1.13"),
                     "http://192.168.1.13/fsapi")
        // An https endpoint is not used either: these devices speak http, and
        // the page has no certificate story to make.
        assert.equal(FsApi.endpointFromDevice(
                         "<webfsapi>https://192.168.1.13/fsapi</webfsapi>", "192.168.1.13"),
                     "http://192.168.1.13/fsapi")
    },

    "only a plain address is accepted, so no path joins the command": () => {
        assert.equal(FsApi.isHost("192.168.1.13"), true)
        assert.equal(FsApi.isHost("radio.local"), true)
        assert.equal(FsApi.isHost(" 192.168.1.13 "), true)
        assert.equal(FsApi.isHost("192.168.1.13/device"), false)
        assert.equal(FsApi.isHost("192.168.1.13?pin=1"), false)
        assert.equal(FsApi.isHost("http://192.168.1.13"), false)
        assert.equal(FsApi.isHost("@evil.example"), false)
        assert.equal(FsApi.isHost(""), false)
        assert.equal(FsApi.isHost(undefined), false)
        assert.equal(FsApi.deviceUrl("192.168.1.13"), "http://192.168.1.13/device")
        assert.equal(FsApi.deviceUrl("192.168.1.13/x"), "")
    },

    "a command URL is refused when the base is not one this file built": () => {
        assert.equal(FsApi.cleanBase(BASE), BASE)
        assert.equal(FsApi.cleanBase("http://192.168.1.13"), "")
        assert.equal(FsApi.cleanBase("http://192.168.1.13:80/fsapi/../"), "")
        assert.equal(FsApi.cleanBase("file:///etc/fsapi"), "")
        assert.equal(FsApi.readUrl("http://192.168.1.13", FsApi.NODE.volume, "1"), "")
        assert.equal(FsApi.writeUrl("", FsApi.NODE.volume, "1", 2), "")
        assert.equal(FsApi.listUrl(undefined, FsApi.NODE.modes, "1", "", 4), "")
    },

    "the verb of a command is in the path, the code in the query": () => {
        assert.equal(FsApi.readUrl(BASE, FsApi.NODE.volume, "1234"),
                     "http://192.168.1.13:80/fsapi/GET/netRemote.sys.audio.volume?pin=1234")
        assert.equal(FsApi.writeUrl(BASE, FsApi.NODE.mode, "1234", 4),
                     "http://192.168.1.13:80/fsapi/SET/netRemote.sys.mode?pin=1234&value=4")
        assert.equal(FsApi.listUrl(BASE, FsApi.NODE.modes, "1234", FsApi.LIST_START_KEY, 16),
                     "http://192.168.1.13:80/fsapi/LIST_GET_NEXT/netRemote.sys.caps.validModes"
                     + "/4294967295?pin=1234&maxItems=16")
    },

    "a value and a code are encoded, so neither opens a second parameter": () => {
        assert.equal(FsApi.writeUrl(BASE, FsApi.NODE.mode, "12 34", "3&maxItems=9"),
                     "http://192.168.1.13:80/fsapi/SET/netRemote.sys.mode"
                     + "?pin=12%2034&value=3%26maxItems%3D9")
        // An empty code is still sent: measured, pin= answers 403, while a
        // request without the parameter answers 500 with an HTML page.
        assert.equal(FsApi.readUrl(BASE, FsApi.NODE.power, ""),
                     "http://192.168.1.13:80/fsapi/GET/netRemote.sys.power?pin=")
    },

    "a list starts at the wraparound key and asks a bounded page": () => {
        // An absent or odd key means « from the start », never the literal
        // "undefined" in the path.
        assert.equal(FsApi.listUrl(BASE, FsApi.NODE.modes, "1", undefined, 8).indexOf("/4294967295?") > 0, true)
        assert.equal(FsApi.listUrl(BASE, FsApi.NODE.modes, "1", "3; DELETE", 8).indexOf("/4294967295?") > 0, true)
        assert.equal(FsApi.listUrl(BASE, FsApi.NODE.modes, "1", 7, 8).indexOf("/7?") > 0, true)
        assert.equal(FsApi.listUrl(BASE, FsApi.NODE.modes, "1", 0, 0).indexOf("maxItems=12") > 0, true)
    },

    "a scalar answer of each type the device uses reads as text": () => {
        const steps = FsApi.parse(fixture("get-volumesteps-33.xml"))
        assert.deepEqual({ ok: steps.ok, status: steps.status, value: steps.value, type: steps.type },
                         { ok: true, status: "FS_OK", value: "33", type: "u8" })
        const mode = FsApi.parse(fixture("get-mode.xml"))
        assert.equal(mode.type, "u32")
        const id = FsApi.parse(fixture("get-radioid-majority.xml"))
        assert.equal(id.value, "4C09FA164AAA")
        assert.equal(id.type, "c8_array")
    },

    "the padding of a text field is not content": () => {
        // Measured on the Majority while DAB+ played: the running-text field is
        // padded to a fixed width, the station name is not always.
        const detail = FsApi.parse(fixture("get-text-padded.xml"))
        assert.equal(/ $/.test(detail.value), true)
        assert.equal(FsApi.trimDeviceText(detail.value),
                     "AFFAIRES SENSIBLES - FRANCE INTER 1ERE RADIO DE FRANCE")
        const station = FsApi.parse(fixture("get-station-name.xml"))
        assert.equal(FsApi.trimDeviceText(station.value), "Radio Paradise The Globe")
        assert.equal(FsApi.trimDeviceText("  FRANCE INTER    "), "FRANCE INTER")
        assert.equal(FsApi.trimDeviceText(undefined), "")
    },

    "a successful write answers FS_OK with no value at all": () => {
        const written = FsApi.parse(fixture("set-ok.xml"))
        assert.equal(written.ok, true)
        assert.equal(written.value, null)
        assert.equal(written.type, "")
    },

    "a refusal arriving with HTTP 200 is not a success": () => {
        // The two statuses measured on the devices for nav.presets and for a
        // node the firmware does not have.
        const blocked = FsApi.parse(fixture("list-node-blocked.xml"))
        assert.equal(blocked.ok, false)
        assert.equal(blocked.status, "FS_NODE_BLOCKED")
        const absent = FsApi.parse(fixture("get-node-does-not-exist.xml"))
        assert.equal(absent.ok, false)
        assert.equal(absent.status, "FS_NODE_DOES_NOT_EXIST")
        assert.equal(absent.value, null)
    },

    "an empty body and an error page are never a success": () => {
        for (const body of ["", undefined, null,
                            "<html><head><title>500 Internal Server Error</title></head></html>"]) {
            const answer = FsApi.parse(body)
            assert.equal(answer.ok, false)
            assert.equal(answer.status, "")
            assert.equal(answer.value, null)
        }
    },

    "any status but FS_OK is a failure, even a name this page has never seen": () => {
        // FS_OUT_OF_RANGE is named by the grammar of this API (design §1) and
        // has no fixture: no byte of it was recorded. What matters is that a
        // status the page does not know cannot pass as a success.
        const outOfRange = FsApi.parse("<fsapiResponse>\n<status>FS_OUT_OF_RANGE</status>\n"
                                       + "</fsapiResponse>")
        assert.equal(outOfRange.ok, false)
        assert.equal(outOfRange.status, "FS_OUT_OF_RANGE")
        assert.equal(outOfRange.value, null)
        // A body carrying both a success and something else keeps the first
        // status: the device answers one <status> per response, so a body with
        // two of them is not a device talking.
        assert.equal(FsApi.parse("<status>FS_OK</status><status>FS_NODE_BLOCKED</status>").ok, true)
    },

    "each device keeps its own source table, order, keys and labels": () => {
        const majority = FsApi.sources(FsApi.parseList(fixture("list-validmodes-majority.xml")).items)
        const technisat = FsApi.sources(FsApi.parseList(fixture("list-validmodes-technisat.xml")).items)
        assert.equal(majority.length, 11)
        assert.equal(technisat.length, 9)
        assert.deepEqual(majority[0], { key: "0", id: "AIRABLE_RADIO",
                                       label: "Radio", selectable: true })
        assert.deepEqual(technisat[0], { key: "0", id: "AIRABLE_RADIO",
                                        label: "Radio Internet", selectable: true })
        // The reason no table of sources may be written in the code: the same
        // key is another input on the other model.
        assert.equal(majority[4].label, "DAB+")
        assert.equal(technisat[4].label, "FM")
        // A label with an accent and a space comes through as the device wrote it.
        assert.equal(majority[3].label, "Lecteur Média")
    },

    "a source the device calls selectable can still refuse the write": () => {
        // Measured on the TechniSat: « Line in » (key 8) is selectable=1 and
        // stays out when asked for. The flag is displayed, never trusted.
        const technisat = FsApi.sources(FsApi.parseList(fixture("list-validmodes-technisat.xml")).items)
        assert.equal(technisat[8].label, "Line in")
        assert.equal(technisat[8].selectable, true)
    },

    "a page without listend is not the end of the list": () => {
        const page = FsApi.parseList(fixture("list-page-partial.xml"))
        assert.equal(page.ok, true)
        assert.equal(page.end, false)
        assert.equal(page.items.length, 2)
        assert.equal(FsApi.nextKey(page.items), "1")
    },

    "the page carrying the last item carries listend": () => {
        const page = FsApi.parseList(fixture("list-validmodes-majority.xml"))
        assert.equal(page.end, true)
        assert.equal(FsApi.nextKey(page.items), "10")
    },

    "asking past the end says so, with no item and no loop": () => {
        const beyond = FsApi.parseList(fixture("list-end.xml"))
        assert.equal(beyond.ok, false)
        assert.equal(beyond.status, "FS_LIST_END")
        assert.equal(beyond.end, true)
        assert.equal(beyond.items.length, 0)
        // nextKey of an empty page restarts rather than repeating a key forever.
        assert.equal(FsApi.nextKey(beyond.items), FsApi.LIST_START_KEY)
    },

    "a blocked list yields no item and is not a success": () => {
        const blocked = FsApi.parseList(fixture("list-node-blocked.xml"))
        assert.equal(blocked.ok, false)
        assert.equal(blocked.status, "FS_NODE_BLOCKED")
        assert.equal(blocked.items.length, 0)
    },

    "paging with nextKey loses no item and repeats none": () => {
        // The paging semantics were measured page by page on the Majority: a
        // page holds the items strictly after the key asked for, 4294967295
        // starts from the beginning, and the page holding the last item carries
        // listend. That device is replayed here on its own 11-item table.
        const all = FsApi.parseList(fixture("list-validmodes-majority.xml")).items
        function devicePage(key, size) {
            const from = key === FsApi.LIST_START_KEY ? 0 : Number(key) + 1
            const window = all.slice(from, from + size)
            return { "items": window, "end": window.length === 0 || from + window.length >= all.length }
        }

        const seen = []
        let key = FsApi.LIST_START_KEY
        for (let pages = 0; pages < 20; pages++) {
            const page = devicePage(key, 3)
            for (const item of page.items)
                seen.push(item.key)
            if (page.end)
                break
            key = FsApi.nextKey(page.items)
        }
        assert.deepEqual(seen, ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10"])
    },

    "the volume is scaled by the steps of the device that reports them": () => {
        assert.equal(FsApi.volumeLimit("33"), 33)
        assert.equal(FsApi.volumeLimit("0"), 0)
        assert.equal(FsApi.volumeLimit(undefined), 0)
        assert.equal(FsApi.clampVolume("40", "33"), 33)
        assert.equal(FsApi.clampVolume("-2", "33"), 0)
        // An unreadable volume is read as 0, not as the number on screen: a page
        // showing 9 while the device sits at 20 would write 9 back on the next
        // touch of the slider.
        assert.equal(FsApi.clampVolume("abc", "33"), 0)
        assert.equal(FsApi.percentFromVolume("9", "33"), 27)
        assert.equal(FsApi.percentFromVolume("33", "33"), 100)
        assert.equal(FsApi.volumeFromPercent("100", "33"), 33)
        assert.equal(FsApi.volumeFromPercent(50, 33), 17)
        assert.equal(FsApi.volumeFromPercent("140", "33"), 33)
    },

    "a device that gives no range gives no slider position": () => {
        assert.equal(FsApi.percentFromVolume("9", "0"), 0)
        assert.equal(FsApi.volumeFromPercent(80, undefined), 0)
        assert.equal(FsApi.clampVolume(9, undefined), 0)
    },

    "a refused code is told apart from an absent device": () => {
        // Measured: 403 « Error » is a wrong or empty pin, an unreachable
        // device answers 0 with no body, and a malformed request 500 with HTML.
        assert.equal(FsApi.isAuthFailure(403), true)
        assert.equal(FsApi.isAuthFailure(401), true)
        assert.equal(FsApi.isAuthFailure(0), false)
        assert.equal(FsApi.isAuthFailure(500), false)
    },

    "the memories of an armed device read as items of name and type": () => {
        // Measured on the Majority on 31 December, once nav.state was written
        // to 1: FS_OK, items keyed from 0, fields « name », « type », « url ».
        // The names of the fixture are invented, the shape is the device's.
        const page = FsApi.parseList(fixture("list-presets-arme.xml"))
        assert.equal(page.ok, true)
        assert.equal(page.items.length, 4)
        // No <listend/> and no FS_LIST_END: the device stopped where maxItems
        // did, which is why the walker must keep asking until a page comes back
        // short or the status says the end (see the next case).
        assert.equal(page.end, false)
        const list = FsApi.presets(page.items)
        assert.equal(list.length, 4)
        assert.deepEqual(list[0], { "key": "0", "name": "STATION UNE", "type": "DAB" })
        // The key is kept as the device wrote it: it is what selectPreset takes.
        assert.equal(list[3].key, "3")
        assert.equal(list[3].type, "WEB")
    },

    "the memories of a blocked device read as none, never as an error": () => {
        // What nav.presets answers while nav.state is 0, measured on both
        // devices: a refusal in the body, with HTTP 200.
        const page = FsApi.parseList(fixture("list-node-blocked.xml"))
        assert.equal(page.ok, false)
        assert.deepEqual(FsApi.presets(page.items), [])
        // A source table is not a memory list: it has no « name » field, so
        // reading it as one yields nothing instead of nonsense.
        const modes = FsApi.parseList(fixture("list-validmodes-majority.xml"))
        assert.deepEqual(FsApi.presets(modes.items), [])
        assert.deepEqual(FsApi.presets(null), [])
        // A free slot whose name is padded with spaces, not empty: these devices
        // pad every text to a fixed width, so « free » can look like a row of
        // spaces. Measured on the TechniSat, 10 of 12 items had nothing in them.
        const padded = FsApi.parseList(
            "<fsapiResponse><status>FS_OK</status>"
            + "<item key=\"0\"><field name=\"name\"><c8_array>STATION     </c8_array></field>"
            + "<field name=\"type\"><c8_array>DAB</c8_array></field></item>"
            + "<item key=\"1\"><field name=\"name\"><c8_array>              </c8_array></field>"
            + "<field name=\"type\"><c8_array></c8_array></field></item></fsapiResponse>")
        const kept = FsApi.presets(padded.items)
        assert.equal(kept.length, 1)
        assert.equal(kept[0].key, "0")
    },

    "a source with no memory says so instead of offering ten dead keys": () => {
        // nav.caps measured: 7 on the TechniSat, 3 on the Majority. Bit 0x2 is
        // « this mode has presets », bit 0x4 « they may be rewritten » — read
        // out of the maker's own page, which shows the table only for 0x2.
        assert.equal(FsApi.modeHasPresets("7"), true)
        assert.equal(FsApi.modeHasPresets("3"), true)
        assert.equal(FsApi.modeHasPresets("1"), false)
        assert.equal(FsApi.modeHasPresets("0"), false)
        // Unreadable caps hides the control rather than guessing it exists.
        assert.equal(FsApi.modeHasPresets(""), false)
        assert.equal(FsApi.modeHasPresets(undefined), false)
        assert.equal(FsApi.modeHasPresets("u32"), false)
        // -1 is the page's « never read ». It must close the sheet: in two's
        // complement -1 carries bit 0x2, so an unguarded test would offer a
        // Memories key before the device had answered anything at all.
        assert.equal(FsApi.modeHasPresets(-1), false)
        assert.equal(FsApi.modeHasPresets("-1"), false)
    },

    "le pave porte les dix positions de l'appareil": () => {
        // La touche N porte la cle N-1, quelle que soit l'ordre de la reponse :
        // un poste qui repond « cle 2 » doit etre rencontre par la touche 3, pas
        // par la ligne suivante de la liste (design §1.3bis, mesure des deux
        // postes : le Majorite nomme 9 de ses 40 cases, le TechniSat 2 de 30).
        var pave = FsApi.padTable([
            { "key": "2", "name": "FIP", "type": "DAB" },
            { "key": "0", "name": "FRANCE INTER", "type": "DAB" }
        ], FsApi.PAD_KEYS)
        assert.equal(pave.slots.length, 10)
        assert.equal(pave.slots[0].position, 1)
        assert.equal(pave.slots[0].key, "0")
        assert.equal(pave.slots[0].name, "FRANCE INTER")
        assert.equal(pave.slots[2].position, 3)
        assert.equal(pave.slots[2].name, "FIP")
        // Une position que l'appareil n'a pas nommee reste une touche : elle est
        // la, eteinte, comme la memoire vide d'une radio.
        assert.equal(pave.slots[1].name, "")
        assert.equal(pave.beyond.length, 0)
    },

    "deux memorisations du meme nom restent deux touches": () => {
        // Mesure du 31 decembre sur le TechniSat : la cle 0 et la cle 1 portent
        // le meme nom et la meme URL. Ancrees a leur position, elles ne peuvent
        // pas etre confondues ; ancrees au nom, si.
        var pave = FsApi.padTable([
            { "key": "0", "name": "Radio Paradise Global Mix", "type": "AirableRadio" },
            { "key": "1", "name": "Radio Paradise Global Mix", "type": "AirableRadio" }
        ], FsApi.PAD_KEYS)
        assert.equal(pave.slots[0].key, "0")
        assert.equal(pave.slots[1].key, "1")
        assert.equal(pave.slots[0].name, pave.slots[1].name)
        assert.notEqual(pave.slots[0].key, pave.slots[1].key)
    },

    "ce que dix touches n'atteignent pas est dit, pas renumerote": () => {
        // Une memoire a la cle 12 n'a pas de touche. La renumeroter en 10
        // inventerait une position que l'appareil n'a pas ; elle est donc rendue
        // part, et la page le dit. (Aucun des deux postes n'en est la aujourd'hui.)
        var pave = FsApi.padTable([
            { "key": "9", "name": "DIX", "type": "DAB" },
            { "key": "12", "name": "TREIZE", "type": "DAB" }
        ], FsApi.PAD_KEYS)
        assert.equal(pave.slots[9].position, 10)
        assert.equal(pave.slots[9].name, "DIX")
        assert.equal(pave.beyond.length, 1)
        assert.equal(pave.beyond[0].key, "12")
    },

    "un appareil qui n'a rien rendu ne fait pas une touche allumee": () => {
        var pave = FsApi.padTable([], FsApi.PAD_KEYS)
        assert.equal(pave.slots.length, FsApi.PAD_KEYS)
        for (var i = 0; i < pave.slots.length; i++)
            assert.equal(pave.slots[i].name, "")
        assert.equal(pave.beyond.length, 0)
    },

    "seul le 2 mesure a l'oreille dit qu'un lecteur lit": () => {
        // 2 is the value read on both devices while sound came out of them
        // (France Inter on the TechniSat, track 6 of a CD on the Majority,
        // 31 December). The page shows its caption on this alone.
        assert.equal(FsApi.isReading("2"), true)
        assert.equal(FsApi.isReading(2), true)
        assert.equal(FsApi.isReading(" 2"), true)
    },

    "rien d'autre ne le dit, pas meme le 3 vu apres l'arret": () => {
        // 3 appeared after a transport write and was never heard; calling it
        // « stopped » would be an interpretation, so it simply is not « playing ».
        // An absent node (null), an empty answer and junk stay unknown, which
        // keeps the false « Nothing is playing » off the screen.
        assert.equal(FsApi.isReading("3"), false)
        assert.equal(FsApi.isReading("0"), false)
        assert.equal(FsApi.isReading("1"), false)
        assert.equal(FsApi.isReading(""), false)
        assert.equal(FsApi.isReading(null), false)
        assert.equal(FsApi.isReading(undefined), false)
        assert.equal(FsApi.isReading("France INTER"), false)
    },

    "le transport n'a que les deux valeurs mesurees sur le Majority": () => {
        // Measured on 31 December with a CD audibly playing (design §1.3ter):
        // 2 stopped it and 1 brought it back to play; values 5 to 9 were refused,
        // so the reduced bar sends these two and no other.
        assert.equal(FsApi.TRANSPORT_PLAY, 1)
        assert.equal(FsApi.TRANSPORT_STOP, 2)
        assert.equal(FsApi.NODE.playControl, "netRemote.play.control")
    }
}
