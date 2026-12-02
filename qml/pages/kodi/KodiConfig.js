.pragma library

// Shared model of the Kodi page: a page holds a list of instances
// (name + host + port + HTTPS + optional credentials) stored in its
// per-page configuration, plus the id of the instance the controls act on.
//
// The passwords live in the "password" key of each instance: the launcher
// encrypts every key whose name contains "password" through SecureStore
// (Main.qml protectSecrets/revealSecrets), so a page config read through
// launchermodular.getPageConfig()/setPageConfig() is transparently
// encrypted at rest and revealed in memory.
//
// The config also keeps kodiUrl/kodiUser/kodiPassword for the *active*
// instance: they are the keys of the former single-server layout, still
// read by kodi/TvGrid.qml.

function newId() {
    return "kodi-" + Date.now().toString(36) +
           "-" + Math.floor(Math.random() * 1e6).toString(36)
}

// "http://kodi.local:8080", "kodi.local:8080/jsonrpc"… -> parts of an
// instance. Used to migrate a configuration saved before multi-instances.
function parseLegacyUrl(url) {
    var value = String(url || "").trim()
    var https = value.toLowerCase().indexOf("https://") === 0
    value = value.replace(/^https?:\/\//i, "")
    value = value.replace(/\/jsonrpc$/i, "")
    value = value.replace(/\/+$/, "")
    var port = https ? "443" : "8080"
    var host = value
    var lastColon = value.lastIndexOf(":")
    var lastSlash = value.lastIndexOf("/")
    if (lastColon > lastSlash) {
        host = value.substring(0, lastColon)
        port = value.substring(lastColon + 1)
    }
    return { "host": host, "port": port, "https": https }
}

// A saved config -> { instances: [...], activeId: "..." }. A single-server
// config (kodiUrl without kodiInstances) is migrated to one instance; the
// caller persists the result on the next change.
function fromConfig(config) {
    var list = []
    if (config && Array.isArray(config.kodiInstances)) {
        for (var i = 0; i < config.kodiInstances.length; i++) {
            var raw = config.kodiInstances[i]
            if (!raw || !raw.host)
                continue
            list.push({
                "id": raw.id || newId(),
                "name": raw.name || "",
                "host": String(raw.host),
                "port": String(raw.port || (raw.https ? "443" : "8080")),
                "https": raw.https === true,
                "user": raw.user || "",
                "password": raw.password || ""
            })
        }
    }
    if (list.length === 0 && config && config.kodiUrl && config.kodiUrl.length > 0) {
        var legacy = parseLegacyUrl(config.kodiUrl)
        list.push({
            "id": newId(),
            "name": "",
            "host": legacy.host,
            "port": legacy.port,
            "https": legacy.https,
            "user": config.kodiUser || "",
            "password": config.kodiPassword || ""
        })
    }
    var activeId = ""
    for (var a = 0; a < list.length; a++) {
        if (list[a].id === config.kodiActiveId)
            activeId = list[a].id
    }
    if (activeId.length === 0 && list.length > 0)
        activeId = list[0].id
    return { "instances": list, "activeId": activeId }
}

// Instances + active id -> the config object to give to setPageConfig.
// kodiUrl/kodiUser/kodiPassword mirror the active instance (see header).
function toConfig(instances, activeId) {
    var active = null
    for (var i = 0; i < instances.length; i++) {
        if (instances[i].id === activeId)
            active = instances[i]
    }
    var config = {
        "kodiInstances": instances,
        "kodiActiveId": active ? active.id : ""
    }
    if (active) {
        config.kodiUrl = endpointBase(active)
        config.kodiUser = active.user || ""
        config.kodiPassword = active.password || ""
    } else {
        config.kodiUrl = ""
        config.kodiUser = ""
        config.kodiPassword = ""
    }
    return config
}

// "http(s)://host:port" without the /jsonrpc suffix (the form TvGrid and
// former settings pages expect).
function endpointBase(inst) {
    if (!inst)
        return ""
    return (inst.https ? "https://" : "http://") + inst.host + ":" +
           (inst.port && inst.port.length > 0 ? inst.port : (inst.https ? "443" : "8080"))
}

// Full JSON-RPC endpoint of an instance.
function endpoint(inst) {
    var base = endpointBase(inst)
    return base.length > 0 ? base + "/jsonrpc" : ""
}

// Sub-line of a list row: "192.168.1.22:8088".
function hostLine(inst) {
    if (!inst)
        return ""
    return inst.host + ":" + (inst.port && inst.port.length > 0 ? inst.port : "")
}

function byId(instances, id) {
    for (var i = 0; i < instances.length; i++) {
        if (instances[i].id === id)
            return instances[i]
    }
    return null
}
