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
                           "sources", "nextKey", "trimDeviceText",
                           "volumeLimit", "clampVolume", "percentFromVolume",
                           "volumeFromPercent", "isAuthFailure"])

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
    }
}
