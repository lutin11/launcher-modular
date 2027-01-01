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
//
// What it decides today is the visibility of the « reached over unencrypted
// http » warning in the three server settings pages: a true here silences the
// warning. It never gates the credentials themselves — the field saves what the
// user typed either way. So a wrong true costs a missing warning, and a wrong
// false costs a warning the user can read past.
function isLocalHostUrl(url) {
    var host = hostOf(url)
    if (host.length === 0)
        return false
    if (host === "localhost" || host.endsWith(".local"))
        return true
    return host === "::1" || isPrivateIpAddress(host)
}

// Host of a web URL, lowercased and stripped of its credentials, its port and
// the brackets of an IPv6 literal; empty when the URL is not a web URL or has
// no authority at all ("http://", "https:/example.com", "file:///x").
//
// This is read by two rules that must agree on where the authority starts and
// ends: the local-network rule above, and "can this address be sent at all"
// (hasHttpHost, used by the feed batch in qml/pages/Rss.qml). Written twice,
// the two would drift, and the drift would show up as a feed the page either
// refuses to fetch or fetches with an address nothing answers.
function hostOf(url) {
    if (!hasAllowedScheme(url, ["http", "https"]))
        return ""

    var text = String(url).trim()
    var rest = text.replace(/^[A-Za-z][A-Za-z0-9+.\-]*:\/\//, "")
    if (rest === text)
        // No "//" after the scheme, so no authority: "https:/example.com" is a
        // web scheme (isHttpUrl is true, and openUrlExternally may try it) but
        // it names no host, so a request cannot be aimed at it.
        return ""

    // The authority ends at the first "/", "?" or "#" (RFC 3986): a "@" found
    // behind one of them belongs to the query or the fragment, not to a user
    // info. Cutting on "/" alone read "http://evil.com#@127.0.0.1" as the host
    // "127.0.0.1", and the local-network rule then silenced the « unencrypted
    // http » warning for a public host (review 1 January 2027).
    var host = rest.split(/[/?#]/)[0].split("@").pop()
    if (host.charAt(0) === "[") {
        // An IPv6 literal keeps its brackets and its colons ([::1]:8080), so
        // the port cannot be cut with split(":") here: doing so used to leave
        // "[" as the whole host and made no IPv6 address local, warning the
        // user of a loopback server (measured 27 December 2026 by
        // tools/tests/urlguard.test.mjs).
        var close = host.indexOf("]")
        host = close === -1 ? host.substring(1) : host.substring(1, close)
    } else {
        host = host.split(":")[0]
    }
    return host.toLowerCase()
}

// Whether an address names a host a request could reach. isHttpUrl is not
// enough here: it judges the scheme and nothing else, which is exactly what
// Qt.openUrlExternally needs, but "https://" alone passes it and answers
// nothing — and a row counted into a batch that never answers is what holds
// the batch open (qml/pages/Rss.qml).
function hasHttpHost(url) {
    return hostOf(url).length > 0
}

// The dotted-quad private ranges, judged on the parsed octets and not on a
// prefix of the name: indexOf("10.") === 0 also matched the public host names
// "10.evil.example" and "127.evil.example", which a DNS answer can put anywhere
// — and those hosts were getting their warning silenced. A name is therefore
// never taken for an address here: four numeric labels are required.
//
// Cost of that rule, written down: a wildcard-DNS name pointing at a private
// address ("192.168.1.50.nip.io") is a real LAN host and is now refused, so it
// gets the warning. Telling it from an attacker-chosen name would mean resolving
// DNS here, which this file must not do: it judges what was typed, offline.
function isPrivateIpAddress(host) {
    var labels = host.split(".")

    if (labels.length !== 4)
        return false

    var octets = []
    for (var i = 0; i < 4; i++) {
        if (!/^[0-9]{1,3}$/.test(labels[i]))
            return false
        // A label with a leading zero is not the number it spells: inet_aton
        // and friends read "010" as octal (= 8, a public address). Refusing it
        // here keeps the warning visible, the safe direction.
        if (labels[i].length > 1 && labels[i].charAt(0) === "0")
            return false
        octets.push(parseInt(labels[i], 10))
    }

    if (octets[0] === 10 || octets[0] === 127)
        return true
    if (octets[0] === 192 && octets[1] === 168)
        return true
    // 172.16.0.0/12
    return octets[0] === 172 && octets[1] >= 16 && octets[1] <= 31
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
    "Notes.qml", "Picture.qml", "Rss.qml", "Todo.qml", "Today.qml",
    "TvGuide.qml",
    "TvHeadend.qml", "Videos.qml"
]

function isBundledPage(fileName) {
    return BUNDLED_PAGES.indexOf(fileName) !== -1
}
