// The configuration model of the Hi-Fi page
// (qml/pages/hifi/HiFiConfig.js): the list of devices a page holds, the one the
// controls act on, and what a broken saved config must not do — take the page
// down, or lose the code of a device that is still reachable.
//
// The code of a device is stored in the "password" key of its instance, which
// is the name Main.qml encrypts through SecureStore. That is a rule with no
// visible effect until someone reads the settings file of a device: the tests
// below hold it, so renaming the key cannot silently write codes in clear text.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const HiFiConfig = loadLibrary("qml/pages/hifi/HiFiConfig.js",
                               ["newId", "fromConfig", "toConfig", "byId",
                                "displayName"])

export default {
    "an empty or absent configuration yields no device": () => {
        assert.deepEqual(HiFiConfig.fromConfig({}), { "instances": [], "activeId": "" })
        assert.deepEqual(HiFiConfig.fromConfig(undefined), { "instances": [], "activeId": "" })
        assert.deepEqual(HiFiConfig.fromConfig({ "hifiInstances": "pas une liste" }),
                         { "instances": [], "activeId": "" })
    },

    "a saved device keeps its four fields and fills the missing ones": () => {
        const loaded = HiFiConfig.fromConfig({
            "hifiInstances": [
                { "id": "a", "name": "Salon", "host": "192.168.1.13", "password": "1234" }
            ],
            "hifiActiveId": "a"
        })
        assert.deepEqual(loaded.instances,
                         [{ "id": "a", "name": "Salon", "host": "192.168.1.13",
                            "password": "1234" }])
        assert.equal(loaded.activeId, "a")
    },

    "the device code lives in the key the launcher encrypts": () => {
        // Nothing here calls SecureStore: Main.qml protects every key whose
        // name contains "password", so this name is the whole mechanism.
        const config = HiFiConfig.toConfig(
            [{ "id": "a", "name": "Salon", "host": "192.168.1.13", "password": "1234" }], "a")
        assert.equal(JSON.stringify(config).indexOf("1234") > 0, true)
        assert.equal(Object.keys(config.hifiInstances[0]).indexOf("password") >= 0, true)
        assert.equal(Object.keys(config.hifiInstances[0]).indexOf("pin"), -1)
    },

    "an entry without an address or that is not an object is dropped": () => {
        const loaded = HiFiConfig.fromConfig({
            "hifiInstances": [
                null,
                "rien",
                { "id": "a", "name": "Sans adresse" },
                { "id": "b", "host": "192.168.1.32" }
            ]
        })
        assert.equal(loaded.instances.length, 1)
        assert.equal(loaded.instances[0].id, "b")
        // A device nobody named is still usable, with an empty name: the row
        // falls back to its address (see displayName).
        assert.equal(loaded.instances[0].name, "")
        assert.equal(loaded.instances[0].password, "")
    },

    "an address is stored without the spaces typed around it": () => {
        const loaded = HiFiConfig.fromConfig({
            "hifiInstances": [{ "id": "a", "host": "  192.168.1.13  " }]
        })
        assert.equal(loaded.instances[0].host, "192.168.1.13")
    },

    "the first device is the active one, and a lost id falls back to it": () => {
        const loaded = HiFiConfig.fromConfig({
            "hifiInstances": [
                { "id": "a", "host": "192.168.1.13" },
                { "id": "b", "host": "192.168.1.32" }
            ]
        })
        assert.equal(loaded.activeId, "a")
        const chosen = HiFiConfig.fromConfig({
            "hifiInstances": [
                { "id": "a", "host": "192.168.1.13" },
                { "id": "b", "host": "192.168.1.32" }
            ],
            "hifiActiveId": "b"
        })
        assert.equal(chosen.activeId, "b")
        // An id pointing at a removed device must not leave the controls with no
        // target at all.
        const stale = HiFiConfig.fromConfig({
            "hifiInstances": [{ "id": "a", "host": "192.168.1.13" }],
            "hifiActiveId": "removed"
        })
        assert.equal(stale.activeId, "a")
    },

    "a round trip through the configuration keeps every device": () => {
        const instances = [
            { "id": "a", "name": "Majority", "host": "192.168.1.13", "password": "1234" },
            { "id": "b", "name": "TechniSat", "host": "192.168.1.32", "password": "4321" }
        ]
        const loaded = HiFiConfig.fromConfig(HiFiConfig.toConfig(instances, "b"))
        assert.deepEqual(loaded.instances, instances)
        assert.equal(loaded.activeId, "b")
    },

    "toConfig tolerates nothing configured yet": () => {
        assert.deepEqual(HiFiConfig.toConfig(undefined, undefined),
                         { "hifiInstances": [], "hifiActiveId": "" })
    },

    "byId finds a device or says there is none": () => {
        const instances = [{ "id": "a", "host": "192.168.1.13" }]
        assert.equal(HiFiConfig.byId(instances, "a"), instances[0])
        assert.equal(HiFiConfig.byId(instances, "z"), null)
        assert.equal(HiFiConfig.byId(undefined, "a"), null)
    },

    "a row is named by the user first, by the address otherwise, never by the code": () => {
        assert.equal(HiFiConfig.displayName({ "id": "a", "name": "Salon", "host": "192.168.1.13" },
                                            "Radio"), "Salon")
        assert.equal(HiFiConfig.displayName({ "id": "a", "host": "192.168.1.13" }, "Radio"),
                     "Radio 192.168.1.13")
        assert.equal(HiFiConfig.displayName(null, "Radio"), "")
        const codeless = HiFiConfig.displayName({ "id": "a", "host": "192.168.1.13",
                                                  "password": "1234" }, "Radio")
        assert.equal(codeless.indexOf("1234"), -1)
    },

    "generated ids are distinct": () => {
        const ids = {}
        for (let i = 0; i < 200; i++)
            ids[HiFiConfig.newId()] = true
        assert.equal(Object.keys(ids).length, 200)
    }
}
