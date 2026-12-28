.pragma library

// Central builders for the HTTP Basic authentication header and for the
// WebDAV address of a Nextcloud account.
//
// The Basic header used to be spelled out in about ten places of the
// launcher, most of them "Basic " + Qt.btoa(user + ":" + password). Since
// task 3.2 every QML call goes through authLine() or basicAuthHeader(), so
// this file is the only place that builds it. Qt.btoa converts a JS string
// through the engine's own string-to-bytes conversion: the result for
// non-ASCII credentials is not guaranteed, differs between engine versions
// and cannot be checked here.
// The UTF-8 encoding required by RFC 7617 is therefore done explicitly in
// this file: plain ECMAScript only, so the same bytes come out of QJSEngine
// under Qt 5.12 (ubuntu-sdk-20.04), Qt 5.15 (ubuntu-touch-24.04-1.x) and
// node, where tools/tests/httpauth.test.mjs compares the result with
// Buffer.from(text, "utf8") as ground truth. No Qt-only function is used.
//
// The separator between the user and the password stays the first ":" of
// the decoded pair, exactly like applyCredentials in
// plugins/NetworkHelper/networkhelper.cpp: a password containing ":" or
// "=" survives unchanged. No credential must ever be logged from here or
// from a caller (AGENTS.md, known sensitive points).

var B64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

// Text to UTF-8 bytes, including the surrogate pairs of the characters
// outside the Basic Multilingual Plane (emoji in a password, folder names).
function utf8Bytes(str) {
    var bytes = []
    for (var i = 0; i < str.length; i++) {
        var code = str.charCodeAt(i)
        if (code >= 0xd800 && code <= 0xdbff && i + 1 < str.length) {
            var next = str.charCodeAt(i + 1)
            if (next >= 0xdc00 && next <= 0xdfff) {
                code = 0x10000 + ((code - 0xd800) << 10) + (next - 0xdc00)
                i++
                bytes.push(0xf0 | (code >> 18))
                bytes.push(0x80 | ((code >> 12) & 0x3f))
                bytes.push(0x80 | ((code >> 6) & 0x3f))
                bytes.push(0x80 | (code & 0x3f))
                continue
            }
        }
        if (code < 0x80) {
            bytes.push(code)
        } else if (code < 0x800) {
            bytes.push(0xc0 | (code >> 6))
            bytes.push(0x80 | (code & 0x3f))
        } else {
            bytes.push(0xe0 | (code >> 12))
            bytes.push(0x80 | ((code >> 6) & 0x3f))
            bytes.push(0x80 | (code & 0x3f))
        }
    }
    return bytes
}

function base64FromBytes(bytes) {
    var out = ""
    for (var i = 0; i < bytes.length; i += 3) {
        var b0 = bytes[i]
        var b1 = i + 1 < bytes.length ? bytes[i + 1] : -1
        var b2 = i + 2 < bytes.length ? bytes[i + 2] : -1
        out += B64_ALPHABET.charAt(b0 >> 2)
        out += B64_ALPHABET.charAt(((b0 & 0x03) << 4) | (b1 < 0 ? 0 : (b1 >> 4)))
        out += b1 < 0 ? "=" : B64_ALPHABET.charAt(((b1 & 0x0f) << 2) | (b2 < 0 ? 0 : (b2 >> 6)))
        out += b2 < 0 ? "=" : B64_ALPHABET.charAt(b2 & 0x3f)
    }
    return out
}

// "Basic base64(user:password)", UTF-8. Never returns undefined: absent
// (undefined/null) credentials stand for the empty string, so a header
// missing its password is a wrong password the server rejects with 401,
// not a malformed header that fails somewhere else.
function basicAuthHeader(user, password) {
    var u = (user === undefined || user === null) ? "" : String(user)
    var p = (password === undefined || password === null) ? "" : String(password)
    return "Basic " + base64FromBytes(utf8Bytes(u + ":" + p))
}

// The whole "Authorization" line, as NetworkHelper.sendRequest wants it:
// "Name: value" lines separated by newlines
// (plugins/NetworkHelper/networkhelper.cpp splits on '\n' and drops every
// piece without a colon). Handing that function basicAuthHeader() alone is
// the trap this exists to close: "Basic …" carries no name, so the plugin
// discards it and the request goes out **anonymously** — a Nextcloud server
// answers 401 and nothing in the launcher says the header was never sent.
// XMLHttpRequest takes the value alone (setRequestHeader names it), which is
// what basicAuthHeader() returns.
function authLine(user, password) {
    return "Authorization: " + basicAuthHeader(user, password)
}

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
    return "/remote.php/dav/files/" + encodeURIComponent(user) + clean
}

// Full WebDAV URL: server base (with or without trailing slashes) + davPath.
function davUrl(serverBase, user, path) {
    return String(serverBase === undefined || serverBase === null ? "" : serverBase)
            .replace(/\/+$/, "") + davPath(user, path)
}
