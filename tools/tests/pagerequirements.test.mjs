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
import { readdirSync, readFileSync } from "node:fs"
import path from "node:path"
import { fileURLToPath } from "node:url"
import { loadLibrary } from "./harnais.mjs"

const PageRequirements = loadLibrary(
    "qml/helpers/PageRequirements.js",
    ["isAvailable", "missingModules", "MODULES"])

const QML_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../qml")
const HARD_MODULES = new Set([
    "QtQuick", "QtQuick.Layouts", "QtQuick.Window", "QtQuick.Controls",
    "QtGraphicalEffects", "Qt.labs.settings", "Qt.labs.folderlistmodel",
    "QtQml.Models", "Lomiri.Components", "Lomiri.Components.ListItems",
    "Lomiri.Components.Popups", "Lomiri.Components.Themes",
    "MySettings", "AppHandler", "Terminalaccess", "Platform", "SecureStore",
    "NetworkHelper", "XmltvHelper", "ContactHelper", "LibertineLauncher",
    "CalculatorHelper"
])

function qmlFiles(directory) {
    const files = []
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
        const full = path.join(directory, entry.name)
        if (entry.isDirectory())
            files.push(...qmlFiles(full))
        else if (entry.name.endsWith(".qml"))
            files.push(full)
    }
    return files
}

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
    },

    "Rss and TvGuide require QtQuick.XmlListModel": () => {
        const platform = platformWith({
            "hasConnectivityModule": true,
            "hasLocalStorageModule": true,
            "hasU1dbModule": true,
            "hasXmlListModelModule": false
        })
        assert.equal(PageRequirements.isAvailable(platform, "Rss.qml"), false)
        assert.deepEqual(PageRequirements.missingModules(platform, "Rss.qml"),
                         ["QtQuick.XmlListModel"])
        assert.equal(PageRequirements.isAvailable(platform, "TvGuide.qml"), false)
        assert.deepEqual(PageRequirements.missingModules(platform, "TvGuide.qml"),
                         ["QtQuick.XmlListModel"])
        platform.hasXmlListModelModule = true
        assert.equal(PageRequirements.isAvailable(platform, "Rss.qml"), true)
        assert.equal(PageRequirements.isAvailable(platform, "TvGuide.qml"), true)
    },

    "every imported QML module is known to Platform or a documented hard dependency": () => {
        const knownModules = new Set(Object.values(PageRequirements.MODULES))
        const unknown = []
        for (const file of qmlFiles(QML_ROOT)) {
            const source = readFileSync(file, "utf8")
            for (const line of source.split(/\r?\n/)) {
                const match = line.match(/^\s*import\s+([A-Za-z][A-Za-z0-9_.]*)/)
                if (!match)
                    continue
                const module = match[1]
                if (!knownModules.has(module) && !HARD_MODULES.has(module))
                    unknown.push(module + " (" + path.relative(QML_ROOT, file) + ")")
            }
        }
        assert.deepEqual(unknown, [])
    }
}
