// Kodi page configuration model (qml/pages/kodi/KodiConfig.js).
//
// The page stores zero, one or several Kodi instances in its per-page
// configuration. A single-server configuration from older versions must be
// migrated on read, and the active instance is mirrored into the legacy
// keys still read by the PVR grid. Every case below uses its own input
// literal and asserts the exact resulting shape.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const KodiConfig = loadLibrary(
    "qml/pages/kodi/KodiConfig.js",
    ["newId", "parseLegacyUrl", "fromConfig", "toConfig", "endpointBase",
     "endpoint", "hostLine", "byId"])

export default {
    "a legacy URL is parsed with its scheme and explicit port": () => {
        assert.deepEqual(KodiConfig.parseLegacyUrl("http://kodi.local:8088/jsonrpc"),
                         { "host": "kodi.local", "port": "8088", "https": false })
        assert.deepEqual(KodiConfig.parseLegacyUrl("https://kodi.local/jsonrpc"),
                         { "host": "kodi.local", "port": "443", "https": true })
    },

    "a legacy URL without a port takes the scheme default": () => {
        assert.deepEqual(KodiConfig.parseLegacyUrl("kodi.local"),
                         { "host": "kodi.local", "port": "8080", "https": false })
        assert.deepEqual(KodiConfig.parseLegacyUrl(" https://kodi.local/ "),
                         { "host": "kodi.local", "port": "443", "https": true })
    },

    "a single-server configuration is migrated to one named instance": () => {
        const loaded = KodiConfig.fromConfig({
            "kodiUrl": "http://kodi.local:8080",
            "kodiUser": "demo",
            "kodiPassword": "secret"
        })
        assert.equal(loaded.instances.length, 1)
        assert.equal(loaded.instances[0].host, "kodi.local")
        assert.equal(loaded.instances[0].port, "8080")
        assert.equal(loaded.instances[0].https, false)
        assert.equal(loaded.instances[0].user, "demo")
        assert.equal(loaded.instances[0].password, "secret")
        assert.equal(loaded.activeId, loaded.instances[0].id)
    },

    "an empty configuration yields no instance": () => {
        assert.deepEqual(KodiConfig.fromConfig({}),
                         { "instances": [], "activeId": "" })
        assert.deepEqual(KodiConfig.fromConfig(undefined),
                         { "instances": [], "activeId": "" })
    },

    "invalid instance rows are skipped and defaults are filled": () => {
        const loaded = KodiConfig.fromConfig({
            "kodiInstances": [
                null,
                { "id": "a", "name": "Salon", "host": "192.0.2.10" },
                { "id": "b", "host": "192.0.2.11", "https": true, "port": "" },
                { "id": "c" }
            ]
        })
        assert.equal(loaded.instances.length, 2)
        assert.deepEqual(loaded.instances[0],
                         { "id": "a", "name": "Salon", "host": "192.0.2.10",
                           "port": "8080", "https": false, "user": "", "password": "" })
        assert.equal(loaded.instances[1].port, "443")
        assert.equal(loaded.activeId, "a")
    },

    "the saved active id wins only when it still exists": () => {
        const loaded = KodiConfig.fromConfig({
            "kodiInstances": [
                { "id": "a", "host": "host-a" },
                { "id": "b", "host": "host-b" }
            ],
            "kodiActiveId": "b"
        })
        assert.equal(loaded.activeId, "b")
        const stale = KodiConfig.fromConfig({
            "kodiInstances": [{ "id": "a", "host": "host-a" }],
            "kodiActiveId": "gone"
        })
        assert.equal(stale.activeId, "a")
    },

    "the active instance is mirrored into the legacy keys": () => {
        const instances = [
            { "id": "a", "name": "A", "host": "host-a", "port": "8080",
              "https": false, "user": "u", "password": "p" },
            { "id": "b", "name": "B", "host": "host-b", "port": "443",
              "https": true, "user": "x", "password": "y" }
        ]
        const config = KodiConfig.toConfig(instances, "b")
        assert.equal(config.kodiActiveId, "b")
        assert.equal(config.kodiUrl, "https://host-b:443")
        assert.equal(config.kodiUser, "x")
        assert.equal(config.kodiPassword, "y")
        assert.equal(config.kodiInstances.length, 2)
    },

    "no active instance clears the legacy keys": () => {
        const config = KodiConfig.toConfig([], "")
        assert.deepEqual(config, {
            "kodiInstances": [],
            "kodiActiveId": "",
            "kodiUrl": "",
            "kodiUser": "",
            "kodiPassword": ""
        })
    },

    "endpoints default the port and append the JSON-RPC suffix": () => {
        assert.equal(KodiConfig.endpointBase({ "host": "h", "port": "", "https": false }),
                     "http://h:8080")
        assert.equal(KodiConfig.endpointBase({ "host": "h", "port": "", "https": true }),
                     "https://h:443")
        assert.equal(KodiConfig.endpointBase(null), "")
        assert.equal(KodiConfig.endpoint({ "host": "h", "port": "8088", "https": false }),
                     "http://h:8088/jsonrpc")
        assert.equal(KodiConfig.endpoint(null), "")
    },

    "host line and lookup tolerate missing values": () => {
        assert.equal(KodiConfig.hostLine({ "host": "h", "port": "8088" }), "h:8088")
        assert.equal(KodiConfig.hostLine({ "host": "h", "port": "" }), "h:")
        assert.equal(KodiConfig.hostLine(null), "")
        const rows = [{ "id": "a" }, { "id": "b" }]
        assert.equal(KodiConfig.byId(rows, "b"), rows[1])
        assert.equal(KodiConfig.byId(rows, "missing"), null)
    },

    "generated ids are prefixed and unique enough for a configuration": () => {
        const first = KodiConfig.newId()
        const second = KodiConfig.newId()
        assert.match(first, /^kodi-[a-z0-9]+-[a-z0-9]+$/)
        assert.notEqual(first, second)
    }
}
