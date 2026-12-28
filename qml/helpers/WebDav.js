.pragma library

// Shared WebDAV helpers: the address of a file in a Nextcloud account and the
// reading of a PROPFIND (Depth: 1) answer.
//
// Pure functions only (no XMLHttpRequest, no Qt type), so the same file is
// loaded by the pages and by tools/tests/webdav.test.mjs under node. The
// construction of the URL and the parsing of the multistatus used to live in
// two pages with subtle differences; there is now one implementation of each.
//
// The response is untrusted (network, or a MITM on plain http): every href is
// percent-decoded defensively and a value that cannot be decoded is kept as
// it came instead of raising in the middle of a folder listing.

var DAV_FILES_PREFIX = "/remote.php/dav/files/"

// One path segment, percent-encoded once. A segment that is already a
// valid percent-encoded form (an href taken from a WebDAV answer, "caf%C3%A9")
// is left as it is, so it is not encoded twice into "caf%25C3%25A9"; a
// stray "%" that no decoder could read ("100%") is encoded normally.
function encodeSegment(segment) {
    try {
        if (encodeURIComponent(decodeURIComponent(segment)) === segment)
            return segment
    } catch (error) {
        // Not percent-encoded (or a broken escape): encode the raw text.
    }
    return encodeURIComponent(segment)
}

// The WebDAV path of a file inside an account, as Nextcloud exposes it:
// /remote.php/dav/files/<user>/<path>. Common to the full URL (davUrl) and
// to the "self" path the listing compares the hrefs against.
function davPath(user, path) {
    var clean = String(path === undefined || path === null ? "/" : path)
            .split("/").map(encodeSegment).join("/")
    if (clean.charAt(0) !== "/")
        clean = "/" + clean
    return DAV_FILES_PREFIX + encodeURIComponent(user) + clean
}

// Full WebDAV URL: server base (with or without trailing slashes) + davPath.
function davUrl(serverBase, user, path) {
    return String(serverBase === undefined || serverBase === null ? "" : serverBase)
            .replace(/\/+$/, "") + davPath(user, path)
}

// Decimal or hexadecimal XML character reference to a JS string, including
// the surrogate pair of the code points above the Basic Multilingual Plane.
function fromCodePoint(code) {
    if (!isFinite(code) || code < 0 || code > 0x10ffff)
        return ""
    if (code <= 0xffff)
        return String.fromCharCode(code)
    code -= 0x10000
    return String.fromCharCode(0xd800 + (code >> 10),
                               0xdc00 + (code & 0x3ff))
}

// Decode the XML character references of a text node. &amp; comes last so
// "&amp;lt;" gives the literal "&lt;", not "<".
function decodeXmlEntities(text) {
    return String(text === undefined || text === null ? "" : text)
            .replace(/&#x([0-9a-f]+);/gi, function (match, code) {
                return fromCodePoint(parseInt(code, 16))
            })
            .replace(/&#(\d+);/g, function (match, code) {
                return fromCodePoint(parseInt(code, 10))
            })
            .replace(/&lt;/g, "<").replace(/&gt;/g, ">")
            .replace(/&quot;/g, "\"").replace(/&apos;/g, "'")
            .replace(/&amp;/g, "&")
}

function safeDecodeUriComponent(value) {
    try {
        return decodeURIComponent(value)
    } catch (error) {
        // Broken escape in an untrusted href: keep the text as it came.
        return value
    }
}

// The decoded path relative to the account root: "/remote.php/dav/files/bob/"
// becomes "/", ".../bob/Docs/" becomes "/Docs/". A server installed under a
// sub-path (/nextcloud/remote.php/...) or sending an absolute URL is handled
// by looking for the prefix, not by assuming the href starts with it.
function relativeToAccount(decodedHref, user) {
    var prefix = DAV_FILES_PREFIX + (user === undefined || user === null ? "" : String(user))
    var index = decodedHref.indexOf(prefix)
    if (index !== -1) {
        var after = decodedHref.substring(index + prefix.length)
        if (after === "" || after.charAt(0) === "/")
            return after || "/"
    }
    return decodedHref
}

// Exposed for callers and tests: one href (still XML-escaped or percent-
// encoded) to the decoded path relative to the account root.
function stripDavPrefix(href, user) {
    var decoded = safeDecodeUriComponent(decodeXmlEntities(href))
    return relativeToAccount(decoded, user)
}

// Whether a body claims to be a WebDAV multistatus at all. Used by the
// "Test connection" flow and the folder listing to tell an empty folder from
// an HTML error page served with status 207.
function isMultistatus(xmlText) {
    return /<(?:[A-Za-z_][\w.-]*:)?multistatus\b[^>]*>/i
            .test(String(xmlText === undefined || xmlText === null ? "" : xmlText))
}

// The requested path (relative to the account root) reduced to its comparison
// form: leading "/" guaranteed, trailing slashes removed, root is "".
function selfPathOf(requestedPath) {
    var value = String(requestedPath === undefined || requestedPath === null
                       || requestedPath === "" ? "/" : requestedPath)
    if (value.charAt(0) !== "/")
        value = "/" + value
    return value.replace(/\/+$/, "")
}

// Read the responses of a PROPFIND answer. Each complete <response> block
// yields { name, path, isFolder, mtime }: name is the decoded last segment,
// path the decoded path relative to the account root (kept with its trailing
// slash for a folder), mtime in epoch milliseconds or 0. The entry of the
// requested folder itself is left out; a truncated block at the end of the
// answer is ignored instead of half-read.
function parsePropfind(xmlText, user, requestedPath) {
    var entries = []
    if (xmlText === undefined || xmlText === null)
        return entries
    var selfPath = selfPathOf(requestedPath)
    var responsePattern =
            /<(?:[A-Za-z_][\w.-]*:)?response\b[^>]*>([\s\S]*?)<\/(?:[A-Za-z_][\w.-]*:)?response\s*>/gi
    var hrefPattern =
            /<(?:[A-Za-z_][\w.-]*:)?href\b[^>]*>([\s\S]*?)<\/(?:[A-Za-z_][\w.-]*:)?href\s*>/i
    var collectionPattern =
            /<(?:[A-Za-z_][\w.-]*:)?collection\b[^>]*>/i
    var datePattern =
            /<(?:[A-Za-z_][\w.-]*:)?getlastmodified\b[^>]*>([\s\S]*?)<\/(?:[A-Za-z_][\w.-]*:)?getlastmodified\s*>/i

    var block
    while ((block = responsePattern.exec(String(xmlText))) !== null) {
        var response = block[1]
        var hrefMatch = response.match(hrefPattern)
        if (!hrefMatch)
            continue
        var rawHref = hrefMatch[1].replace(/^\s+|\s+$/g, "")
        var decodedHref = safeDecodeUriComponent(decodeXmlEntities(rawHref))
        var relative = relativeToAccount(decodedHref, user)
        var normalized = relative.replace(/\/+$/, "")
        if (normalized === selfPath || normalized.length === 0)
            continue
        var name = normalized.substring(normalized.lastIndexOf("/") + 1)
        if (name.length === 0)
            continue
        var isFolder = collectionPattern.test(response)
        var mtime = 0
        var dateMatch = response.match(datePattern)
        if (dateMatch) {
            var stamp = new Date(dateMatch[1].replace(/^\s+|\s+$/g, "")).getTime()
            if (!isNaN(stamp))
                mtime = stamp
        }
        entries.push({ name: name, path: relative, isFolder: isFolder, mtime: mtime })
    }
    return entries
}
