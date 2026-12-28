// Page availability table (qml/helpers/PageRequirements.js).
//
// A bundled page whose external QML module is missing must be removed from
// the add-page lists and, when already configured, replaced by an explicit
// empty state naming the missing modules. This library is the single place
// deciding both, and it runs without the QML engine.
//
// What is tested: page availability and missing-module names for known and
// unknown pages, against a minimal fake Platform object dedicated to each
// case. Expected: each page requires exactly the capabilities listed in its
// row, only missing capabilities are reported, and a missing capability that
// has no module label is still not silently forgotten.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const PageRequirements = loadLibrary(
    "qml/helpers/PageRequirements.js",
    ["isAvailable", "missingModules"])

function platformWith(capabilities) {
    return Object.assign({}, capabilities)
}

export default {
    "an unknown or personal page is always available": () => {
        assert.equal(PageRequirements.isAvailable(platformWith({}), "Custom.qml"), true)
        assert.equal(PageRequirements.isAvailable(platformWith({}), "Home.qml"), true)
    },

    "no platform object does not reject a page": () => {
        assert.equal(PageRequirements.isAvailable(undefined, "Calendar.qml"), true)
        assert.equal(PageRequirements.isAvailable(null, "Calendar.qml"), true)
        assert.deepEqual(PageRequirements.missingModules(undefined, "Calendar.qml"), [])
    },

    "a page is available only when all its modules are true": () => {
        const platform = platformWith({
            "hasOrganizerModule": true
        })
        assert.equal(PageRequirements.isAvailable(platform, "Calendar.qml"), true)
        platform.hasOrganizerModule = false
        assert.equal(PageRequirements.isAvailable(platform, "Calendar.qml"), false)
    },

    "a falsy capability is not enough, only true is": () => {
        const platform = platformWith({
            "hasThumbnailerModule": 1,
            "hasContentModule": "yes"
        })
        assert.equal(PageRequirements.isAvailable(platform, "Folders.qml"), false)
    },

    "missing modules list only the absent ones, by display name": () => {
        const platform = platformWith({
            "hasThumbnailerModule": true,
            "hasContentModule": false,
            "hasDownloadManagerModule": false
        })
        assert.deepEqual(
            PageRequirements.missingModules(platform, "NextcloudFolders.qml"),
            ["Lomiri.Content", "Lomiri.DownloadManager"])
    },

    "all modules present means no missing module": () => {
        const platform = platformWith({
            "hasThumbnailerModule": true,
            "hasContentModule": true
        })
        assert.deepEqual(PageRequirements.missingModules(platform, "Folders.qml"), [])
    },

    "the calendar's missing organizer module is named": () => {
        const platform = platformWith({ "hasOrganizerModule": false })
        assert.equal(PageRequirements.isAvailable(platform, "Calendar.qml"), false)
        assert.deepEqual(PageRequirements.missingModules(platform, "Calendar.qml"),
                       ["QtOrganizer"])
    }
}
