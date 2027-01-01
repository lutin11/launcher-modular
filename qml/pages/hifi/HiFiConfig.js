.pragma library

// Shared model of the Hi-Fi page: a page holds a list of devices (a name, an
// address, the code of the device) in its per-page configuration, plus the id
// of the device the controls act on.
//
// The device code lives in the "password" key of each instance: the launcher
// encrypts every configuration key whose name contains "password" through
// SecureStore (Main.qml protectSecrets/revealSecrets), so a config read with
// launchermodular.getPageConfig()/setPageConfig() is encrypted at rest and
// revealed in memory, with no work here. Keeping the code out of that key would
// write it to the settings file in clear text.
//
// Addresses are not secrets, but they are not trusted either: FsApi.js refuses
// a host that is not a plain address, and the settings form validates with it.
//
// Unlike the Kodi page there is no single-server layout to migrate: this page
// has never shipped without a list.

// A counter, not only a clock and a draw: two devices added inside the same
// millisecond would otherwise have a real chance of sharing an id (the test
// suite shows a collision in 200 draws without it), and two instances with the
// same id would mean the controls acting on the wrong radio.
var idCounter = 0

function newId() {
    idCounter++
    return "hifi-" + Date.now().toString(36) + "-" + idCounter.toString(36) +
           "-" + Math.floor(Math.random() * 1e6).toString(36)
}

// A saved config -> { instances: [...], activeId: "..." }. Anything that cannot
// be used is dropped rather than repaired: an instance without an address could
// only fail, and an entry that is not an object at all (a hand-edited settings
// file, a config written by an older build) must not take the page down.
function fromConfig(config) {
    var list = []
    if (config && Array.isArray(config.hifiInstances)) {
        for (var i = 0; i < config.hifiInstances.length; i++) {
            var raw = config.hifiInstances[i]
            if (!raw || !raw.host)
                continue
            list.push({
                "id": raw.id || newId(),
                "name": raw.name || "",
                "host": String(raw.host).replace(/^\s+|\s+$/g, ""),
                "password": raw.password || ""
            })
        }
    }
    var activeId = ""
    for (var a = 0; a < list.length; a++) {
        if (list[a].id === config.hifiActiveId)
            activeId = list[a].id
    }
    // A first device is the one in use: making the user pick it again after
    // adding it would be a tap for nothing.
    if (activeId.length === 0 && list.length > 0)
        activeId = list[0].id
    return { "instances": list, "activeId": activeId }
}

// Instances + active id -> the object to hand to setPageConfig.
function toConfig(instances, activeId) {
    return {
        "hifiInstances": instances || [],
        "hifiActiveId": activeId || ""
    }
}

function byId(instances, id) {
    if (!instances)
        return null
    for (var i = 0; i < instances.length; i++) {
        if (instances[i].id === id)
            return instances[i]
    }
    return null
}

// The line a user recognises: their own name for the device, or its address
// when they did not name it. Never the code.
function displayName(inst, unnamed) {
    if (!inst)
        return ""
    var name = String(inst.name || "")
    return name.length > 0 ? name : (unnamed || "") + " " + inst.host
}
