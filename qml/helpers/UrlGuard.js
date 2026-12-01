.pragma library

// Validation of the addresses the launcher opens with Qt.openUrlExternally or
// loads remotely. Every URL that does not come from the user typing it in the
// search bar (RSS feeds, m3u playlists, persisted custom icon actions,
// imported collections, Web servers) is untrusted data and must never reach
// openUrlExternally with an arbitrary scheme: schemes such as file:, qml: or
// terminal-like handlers would run code or leak local files.

// Scheme of a URL, lowercased; empty when there is none or when it is not a
// valid scheme token (RFC 3986).
function schemeOf(url) {
    if (!url)
        return ""
    var match = String(url).trim().match(/^([A-Za-z][A-Za-z0-9+.\-]*):/)
    return match ? match[1].toLowerCase() : ""
}

// Whether the URL uses one of the allowed schemes (plain strings, no regex).
function hasAllowedScheme(url, allowedSchemes) {
    var scheme = schemeOf(url)
    if (scheme.length === 0)
        return false
    for (var i = 0; i < allowedSchemes.length; i++) {
        if (scheme === allowedSchemes[i])
            return true
    }
    return false
}

// Web pages: what the search bar already enforces, applied everywhere a
// remote document can hand over a URL (RSS items, custom icon actions).
function isHttpUrl(url) {
    return hasAllowedScheme(url, ["http", "https"])
}

// Media streams of an IPTV playlist: web schemes plus the usual streaming
// schemes handled by the system player. Never file: or local handlers.
function isStreamUrl(url) {
    return hasAllowedScheme(url, ["http", "https", "rtsp", "rtmp"])
}

// Whether an http:// URL targets a local or private network host, where
// sending credentials unencrypted is a much smaller risk than over the
// Internet (typical Kodi/TVHeadend/Nextcloud-on-LAN setups).
function isLocalHostUrl(url) {
    if (!hasAllowedScheme(url, ["http", "https"]))
        return false
    var rest = String(url).trim().replace(/^[A-Za-z][A-Za-z0-9+.\-]*:\/\//, "")
    var host = rest.split("/")[0].split("@").pop().split(":")[0].toLowerCase()
    if (host.length === 0)
        return false
    if (host === "localhost" || host.endsWith(".local") || host === "::1")
        return true
    if (host.indexOf("127.") === 0 || host.indexOf("10.") === 0
            || host.indexOf("192.168.") === 0)
        return true
    // 172.16.0.0/12
    if (host.indexOf("172.") === 0) {
        var second = parseInt(host.split(".")[1], 10)
        if (second >= 16 && second <= 31)
            return true
    }
    return false
}

// Path part of an "internal:///" custom icon action: a plain relative QML
// file name, optionally under pages/. Anything with a parent-directory
// reference, a scheme, an absolute path or an unexpected character is
// refused; whether the page actually exists is checked by the caller.
function internalPageFileName(actionPath) {
    if (!actionPath)
        return ""
    var path = String(actionPath).trim()
    if (path.length === 0 || path.indexOf("..") !== -1)
        return ""
    if (path.charAt(0) === "/" || /^[A-Za-z][A-Za-z0-9+.\-]*:/.test(path))
        return ""
    if (!/^[\w.\-\/]+\.qml$/.test(path))
        return ""
    var fileName = path
    var slash = fileName.lastIndexOf("/")
    if (slash !== -1)
        fileName = fileName.substring(slash + 1)
    return fileName
}

// Pages shipped with the launcher (qml/pages/*.qml). An "internal:///" action
// may only open one of them, or a page of the user's own directory
// ~/.launchermodular/pages (checked by the caller); arbitrary local QML files
// outside these two locations are refused, even when the settings or an
// imported collection name one.
var BUNDLED_PAGES = [
    "Calendar.qml", "Clock.qml", "Folders.qml", "Home.qml", "Kodi.qml",
    "Music.qml", "NextcloudCalendar.qml", "NextcloudFolders.qml",
    "Notes.qml", "Picture.qml", "Rss.qml", "Todo.qml", "TvGuide.qml",
    "TvHeadend.qml", "Videos.qml"
]

function isBundledPage(fileName) {
    return BUNDLED_PAGES.indexOf(fileName) !== -1
}
