// The WebDAV helpers of qml/helpers/WebDav.js: the URL of a file in a
// Nextcloud account and the reading of a PROPFIND answer, shared by the
// "Nextcloud folders" page, its settings and the notes sync.
//
// The fixtures under fixtures/webdav/ follow the Nextcloud multistatus format
// but are not captures of a real server (see their README): the device is
// unplugged and no real response had been recorded in the repository. They
// still cover every requested shape: empty answer, a single object, names with
// spaces and accents, and a truncated answer.

import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import path from "node:path"
import { fileURLToPath } from "node:url"
import { loadLibrary } from "./harnais.mjs"

const WebDav = loadLibrary("qml/helpers/WebDav.js",
                           ["davPath", "davUrl", "decodeXmlEntities",
                            "stripDavPrefix", "isMultistatus", "parsePropfind"])

const FIXTURES = path.join(path.dirname(fileURLToPath(import.meta.url)),
                           "fixtures", "webdav")
function fixture(name) {
    return readFileSync(path.join(FIXTURES, name), "utf8")
}

function dateUtc(year, month, day, hour) {
    return Date.UTC(year, month - 1, day, hour, 0, 0)
}

export default {
    "the dav path of the account root": () => {
        assert.equal(WebDav.davPath("bob", "/"), "/remote.php/dav/files/bob/")
        // Absent path is the root, not the literal "undefined".
        assert.equal(WebDav.davPath("bob", undefined), "/remote.php/dav/files/bob/")
    },

    "the dav url of the server root, base with or without trailing slashes": () => {
        const expected = "https://cloud.example.com/remote.php/dav/files/bob/"
        assert.equal(WebDav.davUrl("https://cloud.example.com", "bob", "/"), expected)
        assert.equal(WebDav.davUrl("https://cloud.example.com/", "bob", "/"), expected)
        assert.equal(WebDav.davUrl("https://cloud.example.com///", "bob", "/"), expected)
    },

    "a path without a leading slash is anchored at the account root": () => {
        assert.equal(WebDav.davUrl("https://x", "bob", "Docs/a.txt"),
                     "https://x/remote.php/dav/files/bob/Docs/a.txt")
    },

    "spaces and accents are percent-encoded as UTF-8": () => {
        assert.equal(WebDav.davUrl("https://x", "bob", "/Mon Dossier/rapport final.pdf"),
                     "https://x/remote.php/dav/files/bob/Mon%20Dossier/rapport%20final.pdf")
        assert.equal(WebDav.davUrl("https://x", "bob", "/café/été.txt"),
                     "https://x/remote.php/dav/files/bob/caf%C3%A9/%C3%A9t%C3%A9.txt")
    },

    "an already encoded path is not encoded twice": () => {
        // hrefs read back from a WebDAV answer arrive encoded ("%20",
        // "%C3%A9"); re-encoding them would ask for a file named "%20".
        assert.equal(WebDav.davUrl("https://x", "bob", "/caf%C3%A9/a%20b"),
                     "https://x/remote.php/dav/files/bob/caf%C3%A9/a%20b")
        // A "%" no decoder can read is raw text and gets encoded normally.
        assert.equal(WebDav.davUrl("https://x", "bob", "/100%"),
                     "https://x/remote.php/dav/files/bob/100%25")
    },

    "a user with reserved characters is encoded in the path": () => {
        assert.equal(WebDav.davUrl("https://x", "j.j@dom", "/"),
                     "https://x/remote.php/dav/files/j.j%40dom/")
    },

    "XML character references are decoded once": () => {
        assert.equal(WebDav.decodeXmlEntities("rock &amp; roll"), "rock & roll")
        assert.equal(WebDav.decodeXmlEntities("&amp;lt;"), "&lt;")
        assert.equal(WebDav.decodeXmlEntities("&#39;&#x1F512;"), "'\u{1F512}")
    },

    "a folder listing keeps children and drops the requested folder": () => {
        const entries = WebDav.parsePropfind(fixture("folder.xml"), "bob", "/")
        assert.deepEqual(entries.map(entry => entry.name),
                         ["Mon Dossier", "café.txt", "rapport final.pdf",
                          "rock & roll.mp3"])
        assert.deepEqual(entries[0], {
            name: "Mon Dossier",
            path: "/Mon Dossier/",
            isFolder: true,
            mtime: dateUtc(2026, 12, 28, 8) + 5 * 60000
        })
        assert.deepEqual(entries[1], {
            name: "café.txt",
            path: "/café.txt",
            isFolder: false,
            mtime: dateUtc(2026, 12, 29, 9) + 30 * 60000
        })
        // No getlastmodified on this entry: epoch 0, never NaN.
        assert.equal(entries[3].mtime, 0)
    },

    "the requested sub-folder itself is dropped too": () => {
        const entries = WebDav.parsePropfind(fixture("folder.xml"), "bob",
                                             "/Mon Dossier")
        assert.deepEqual(entries.map(entry => entry.name),
                         ["café.txt", "rapport final.pdf", "rock & roll.mp3"])
    },

    "a single response not naming the folder is returned": () => {
        // The old split()/slice(1) parser skipped this one as if it were the
        // folder entry; a Depth 0 answer or a one-child folder has only it.
        const entries = WebDav.parsePropfind(fixture("single.xml"), "bob", "/")
        assert.equal(entries.length, 1)
        assert.equal(entries[0].name, "seul.txt")
        assert.equal(entries[0].isFolder, false)
        assert.equal(entries[0].mtime, dateUtc(2026, 12, 30, 12))
    },

    "a single response for the folder itself is empty": () => {
        const xml = '<d:multistatus xmlns:d="DAV:"><d:response>'
                + '<d:href>/remote.php/dav/files/bob/</d:href>'
                + '<d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype>'
                + '</d:prop></d:propstat></d:response></d:multistatus>';
        assert.deepEqual(WebDav.parsePropfind(xml, "bob", "/"), [])
    },

    "an empty or absent answer yields no entries": () => {
        assert.deepEqual(WebDav.parsePropfind(fixture("empty.xml"), "bob", "/"), [])
        assert.deepEqual(WebDav.parsePropfind("", "bob", "/"), [])
        assert.deepEqual(WebDav.parsePropfind(null, "bob", "/"), [])
        assert.deepEqual(WebDav.parsePropfind(undefined, "bob", "/"), [])
    },

    "a truncated answer keeps its complete entries and ignores the rest": () => {
        const entries = WebDav.parsePropfind(fixture("truncated.xml"), "bob", "/")
        assert.deepEqual(entries.map(entry => entry.name),
                         ["premier.txt", "deuxième.txt"])
        assert.equal(entries[1].mtime, dateUtc(2026, 12, 28, 8) + 60000)
        // A block that never closes is not half-read as an entry.
        const onlyCut = '<d:multistatus xmlns:d="DAV:"><d:response>'
                + '<d:href>/remote.php/dav/files/bob/coup%C3%A9.txt</d:href>';
        assert.deepEqual(WebDav.parsePropfind(onlyCut, "bob", "/"), [])
    },

    "a sub-path installation and an absolute href still give the account path": () => {
        const xml = '<?xml version="1.0"?><D:multistatus xmlns:D="DAV:">'
                + '<D:response><D:href>/nextcloud/remote.php/dav/files/bob/Docs/a%20b.txt</D:href>'
                + '<D:propstat><D:prop><D:resourcetype/></D:prop></D:propstat></D:response>'
                + '<D:response><D:href>https://cloud.example.com/remote.php/dav/files/bob/caf%C3%A9.txt</D:href>'
                + '<D:propstat><D:prop><D:resourcetype/></D:prop></D:propstat></D:response>'
                + '</D:multistatus>';
        const entries = WebDav.parsePropfind(xml, "bob", "/")
        assert.deepEqual(entries.map(entry => entry.path),
                         ["/Docs/a b.txt", "/café.txt"])
        assert.deepEqual(entries.map(entry => entry.name),
                         ["a b.txt", "café.txt"])
    },

    "a user name is matched as a whole path segment": () => {
        // "bob" must not strip the prefix of ".../files/bobby/...".
        const xml = '<d:multistatus xmlns:d="DAV:"><d:response>'
                + '<d:href>/remote.php/dav/files/bobby/x.txt</d:href>'
                + '<d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat>'
                + '</d:response></d:multistatus>';
        const entries = WebDav.parsePropfind(xml, "bob", "/")
        assert.equal(entries.length, 1)
        assert.equal(entries[0].path, "/remote.php/dav/files/bobby/x.txt")
    },

    "an href with an XML entity or a broken escape does not raise": () => {
        const xml = '<d:multistatus xmlns:d="DAV:">'
                + '<d:response><d:href>/remote.php/dav/files/bob/a&amp;b.txt</d:href>'
                + '<d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat></d:response>'
                + '<d:response><d:href>/remote.php/dav/files/bob/100%.txt</d:href>'
                + '<d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat></d:response>'
                + '</d:multistatus>';
        const entries = WebDav.parsePropfind(xml, "bob", "/")
        assert.deepEqual(entries.map(entry => entry.name),
                         ["a&b.txt", "100%.txt"])
    },

    "an invalid or missing date yields epoch 0": () => {
        const xml = '<d:multistatus xmlns:d="DAV:">'
                + '<d:response><d:href>/remote.php/dav/files/bob/a.txt</d:href>'
                + '<d:propstat><d:prop><d:getlastmodified>pas une date</d:getlastmodified>'
                + '</d:prop></d:propstat></d:response></d:multistatus>';
        const entries = WebDav.parsePropfind(xml, "bob", "/")
        assert.equal(entries.length, 1)
        assert.equal(entries[0].mtime, 0)
    },

    "a response without a namespace prefix is read too": () => {
        const xml = '<multistatus xmlns="DAV:"><response>'
                + '<href>/remote.php/dav/files/bob/sans-prefixe.txt</href>'
                + '<propstat><prop><resourcetype/></prop></propstat>'
                + '</response></multistatus>';
        const entries = WebDav.parsePropfind(xml, "bob", "/")
        assert.deepEqual(entries.map(entry => entry.name), ["sans-prefixe.txt"])
        assert.equal(WebDav.isMultistatus(xml), true)
    },

    "a body is a multistatus only when it opens one": () => {
        assert.equal(WebDav.isMultistatus(fixture("folder.xml")), true)
        assert.equal(WebDav.isMultistatus(fixture("truncated.xml")), true)
        assert.equal(WebDav.isMultistatus(""), false)
        assert.equal(WebDav.isMultistatus(null), false)
        assert.equal(WebDav.isMultistatus("<html><body>response</body></html>"), false)
    },

    "stripDavPrefix decodes hrefs and keeps the account-relative path": () => {
        assert.equal(WebDav.stripDavPrefix("/remote.php/dav/files/bob/Docs/caf%C3%A9.txt", "bob"),
                     "/Docs/café.txt")
        assert.equal(WebDav.stripDavPrefix("/remote.php/dav/files/bob/", "bob"), "/")
        assert.equal(WebDav.stripDavPrefix("/remote.php/dav/files/bob", "bob"), "/")
    }
}
