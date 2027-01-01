// The Basic header builder of qml/helpers/HttpAuth.js, used by every
// Nextcloud request the QML sends through NetworkHelper. The WebDAV address
// and the PROPFIND parser live in WebDav.js and are tested in webdav.test.mjs.
//
// The ground truth for the header is Buffer.from(text, "utf8"): the same
// UTF-8 encoding RFC 7617 requires and the C++ plugin expects — Qt.btoa
// converts a JS string through the engine's own rules, which these tests
// cannot check and the app must not depend on. The pair is decoded back the
// way applyCredentials does (plugins/NetworkHelper/networkhelper.cpp):
// base64-decode, then split at the FIRST ":", so a password holding ":" or
// "=" must survive intact.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const HttpAuth = loadLibrary("qml/helpers/HttpAuth.js",
                             ["basicAuthHeader", "authLine"])

// Reverse of basicAuthHeader, as the plugin or a server would read it.
function decodeHeader(header) {
    assert.match(header, /^Basic [A-Za-z0-9+/=]+$/,
                 "not a well-formed Basic header: " + JSON.stringify(header))
    const pair = Buffer.from(header.substring("Basic ".length), "base64").toString("utf8")
    const separator = pair.indexOf(":")
    assert.notEqual(separator, -1, "decoded credentials hold no ':' separator")
    return { user: pair.substring(0, separator), password: pair.substring(separator + 1) }
}

export default {
    "ascii credentials encode as the standard base64": () => {
        const header = HttpAuth.basicAuthHeader("alice", "pa55w0rd")
        assert.equal(header, "Basic " + Buffer.from("alice:pa55w0rd", "utf8").toString("base64"))
        assert.deepEqual(decodeHeader(header), { user: "alice", password: "pa55w0rd" })
    },

    "a UTF-8 password is encoded as UTF-8, not one byte per character": () => {
        const header = HttpAuth.basicAuthHeader("été", "pässwörd éé")
        assert.equal(header, "Basic " + Buffer.from("été:pässwörd éé", "utf8").toString("base64"))
        // The failure mode this replaces: treating each character as one
        // byte (Latin-1) truncates every accent and gives another header.
        assert.notEqual(header,
                        "Basic " + Buffer.from("été:pässwörd éé", "latin1").toString("base64"))
        assert.deepEqual(decodeHeader(header), { user: "été", password: "pässwörd éé" })
    },

    "characters outside the basic plane survive the surrogate pair": () => {
        // A folder-name emoji used as a password: two JS code units, four
        // UTF-8 bytes.
        const header = HttpAuth.basicAuthHeader("user", "sûr🔒pass")
        assert.equal(header, "Basic " + Buffer.from("user:sûr🔒pass", "utf8").toString("base64"))
        assert.equal(decodeHeader(header).password, "sûr🔒pass")
    },

    "a password with colons and equal signs survives the split": () => {
        // The separator is the FIRST ":", like applyCredentials in the C++
        // plugin: everything after it is the password, "=" included.
        const header = HttpAuth.basicAuthHeader("bob", "pa:ss=wörd==")
        assert.deepEqual(decodeHeader(header), { user: "bob", password: "pa:ss=wörd==" })
    },

    "empty credentials still give a parseable header": () => {
        // base64(":") — the server answers 401, which is the honest outcome
        // for an unset password; no half-written header, no exception.
        assert.equal(HttpAuth.basicAuthHeader("", ""), "Basic Og==")
    },

    "no input silently returns undefined": () => {
        // A header function that returned undefined would produce
        // "Authorization: undefined" on the wire, an error the user cannot
        // read. Whatever comes in, a string "Basic <base64>" comes out.
        // (undefined and null stand for the empty string, per RFC 7617 the
        // password side only accepts the pair "user:password".)
        const inputs = [[undefined, undefined], [null, null],
                        ["user", undefined], [undefined, "password"],
                        [null, "password"], ["user", null],
                        [0, 0], ["", 0]]
        for (const [user, password] of inputs) {
            const header = HttpAuth.basicAuthHeader(user, password)
            assert.equal(typeof header, "string")
            assert.match(header, /^Basic [A-Za-z0-9+/=]+$/)
        }
    },

    "the header line is named, as NetworkHelper splits it": () => {
        // Regression guard. plugins/NetworkHelper/networkhelper.cpp splits
        // the header block on '\n' and drops every piece without a colon:
        // handing it basicAuthHeader() alone ("Basic …") sends the request
        // anonymously, and a Nextcloud server then answers 401 with nothing
        // saying the header was thrown away. authLine() is the form that
        // survives that parser.
        const parsed = {}
        HttpAuth.authLine("bob", "mot de passe")
                .split("\n")
                .forEach(line => {
                    const colon = line.indexOf(":")
                    if (colon > 0)
                        parsed[line.slice(0, colon).toLowerCase()] =
                            line.slice(colon + 1).trim()
                })
        assert.equal(parsed["authorization"],
                     HttpAuth.basicAuthHeader("bob", "mot de passe"))
        // And the value form is what XMLHttpRequest expects: a value, no
        // name inside it (setRequestHeader names the header itself).
        assert.equal(HttpAuth.basicAuthHeader("bob", "pass").indexOf(":"), -1)
    },

    "authLine on absent credentials still produces a parsable line": () => {
        // Same rule as basicAuthHeader: absent stands for the empty string,
        // so the server rejects a wrong password instead of meeting a
        // malformed header.
        assert.equal(HttpAuth.authLine(undefined, undefined),
                     "Authorization: Basic Og==")
    }
}
