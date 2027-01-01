// Which addresses the launcher may open, and which ones count as « local »
// (qml/helpers/UrlGuard.js).
//
// This file is the only thing standing between a remote document and
// Qt.openUrlExternally: an RSS item, an m3u line, a persisted custom-icon
// action, an imported collection. Nothing else checks the scheme there, and the
// CI only compiles — so a scheme that stops being refused is invisible until a
// phone runs it. These tests are the device that can see it.
//
// The isLocalHostUrl cases are not decoration: that function decides whether
// the three server settings pages silence their « reached over unencrypted
// http » warning. The four « evil.example » rows are hosts a public DNS can
// answer for, which an earlier prefix test (indexOf("10.") === 0) called local
// and therefore warned about nothing.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const UrlGuard = loadLibrary("qml/helpers/UrlGuard.js",
                             ["schemeOf", "hasAllowedScheme", "isHttpUrl",
                              "isStreamUrl", "isLocalHostUrl", "hostOf",
                              "hasHttpHost", "internalPageFileName",
                              "isBundledPage"])

export default {
    "schemeOf: the scheme, lowercased, or nothing": () => {
        assert.equal(UrlGuard.schemeOf("https://example.com/feed"), "https")
        assert.equal(UrlGuard.schemeOf("HTTPS://example.com"), "https")
        assert.equal(UrlGuard.schemeOf("  http://example.com "), "http")
        assert.equal(UrlGuard.schemeOf("file:///etc/passwd"), "file")
        assert.equal(UrlGuard.schemeOf("internal:///Rss.qml"), "internal")
        // A scheme needs a letter first and only legal characters after it.
        assert.equal(UrlGuard.schemeOf("1http://example.com"), "")
        assert.equal(UrlGuard.schemeOf("example.com/feed"), "")
        assert.equal(UrlGuard.schemeOf("//example.com/feed"), "")
        assert.equal(UrlGuard.schemeOf(""), "")
        assert.equal(UrlGuard.schemeOf(null), "")
        assert.equal(UrlGuard.schemeOf(undefined), "")
    },

    "isHttpUrl: web schemes only, whatever the rest of the URL claims": () => {
        assert.equal(UrlGuard.isHttpUrl("http://a.example/feed.xml"), true)
        assert.equal(UrlGuard.isHttpUrl("https://a.example/feed.xml"), true)
        assert.equal(UrlGuard.isHttpUrl("HTTPS://A.EXAMPLE/Feed"), true)
        // The schemes that would read files or run code.
        assert.equal(UrlGuard.isHttpUrl("file:///etc/passwd"), false)
        assert.equal(UrlGuard.isHttpUrl("qml:Rss.qml"), false)
        assert.equal(UrlGuard.isHttpUrl("internal:///Rss.qml"), false)
        assert.equal(UrlGuard.isHttpUrl("data:text/html,<script>1</script>"), false)
        assert.equal(UrlGuard.isHttpUrl("javascript:alert(1)"), false)
        assert.equal(UrlGuard.isHttpUrl("ftp://a.example/feed.xml"), false)
        assert.equal(UrlGuard.isHttpUrl(""), false)
        assert.equal(UrlGuard.isHttpUrl(null), false)
        assert.equal(UrlGuard.isHttpUrl(undefined), false)
    },

    "isHttpUrl: a scheme that only looks like http is refused": () => {
        // Read as a prefix, « httpd: » and « xhttps: » would pass a startsWith.
        assert.equal(UrlGuard.isHttpUrl("httpd://a.example"), false)
        assert.equal(UrlGuard.isHttpUrl("xhttps://a.example"), false)
        assert.equal(UrlGuard.isHttpUrl("httpsx://a.example"), false)
        // Splitting the scheme with a character that is not legal in one.
        assert.equal(UrlGuard.isHttpUrl("java\nscript:alert(1)"), false)
        assert.equal(UrlGuard.isHttpUrl("java script:alert(1)"), false)
    },

    "isHttpUrl: it validates the scheme, not the shape of the URL": () => {
        // Pinning the boundary of the guard on purpose: these reach
        // openUrlExternally with a web scheme and the platform decides. The
        // guard is not a URL parser and must not pretend to be one.
        assert.equal(UrlGuard.isHttpUrl("https:/example.com"), true)
        assert.equal(UrlGuard.isHttpUrl("http:"), true)
    },

    "hasAllowedScheme: the caller's list decides, an empty list refuses": () => {
        assert.equal(UrlGuard.hasAllowedScheme("https://a.example", ["http"]), false)
        assert.equal(UrlGuard.hasAllowedScheme("http://a.example", ["http"]), true)
        assert.equal(UrlGuard.hasAllowedScheme("http://a.example", []), false)
        // No scheme at all: nothing to match, so no exception either.
        assert.equal(UrlGuard.hasAllowedScheme("a.example", ["http"]), false)
    },

    "isStreamUrl: web plus the player's streaming schemes, never file": () => {
        assert.equal(UrlGuard.isStreamUrl("http://a.example/live.m3u8"), true)
        assert.equal(UrlGuard.isStreamUrl("rtsp://a.example:554/stream"), true)
        assert.equal(UrlGuard.isStreamUrl("rtmp://a.example/live/stream"), true)
        assert.equal(UrlGuard.isStreamUrl("file:///home/user/clip.mp4"), false)
        assert.equal(UrlGuard.isStreamUrl("rtsps://a.example/stream"), false)
    },

    "isLocalHostUrl: loopback and the private ranges": () => {
        assert.equal(UrlGuard.isLocalHostUrl("http://localhost:8080/jsonrpc"), true)
        assert.equal(UrlGuard.isLocalHostUrl("http://nas.local/nextcloud"), true)
        assert.equal(UrlGuard.isLocalHostUrl("http://127.0.0.1/x"), true)
        assert.equal(UrlGuard.isLocalHostUrl("http://10.0.0.5:8080/x"), true)
        assert.equal(UrlGuard.isLocalHostUrl("http://192.168.1.10:5000/"), true)
        assert.equal(UrlGuard.isLocalHostUrl("http://172.16.0.1/"), true)
        assert.equal(UrlGuard.isLocalHostUrl("http://172.31.255.254/"), true)
        // The address in brackets: what an IPv6 URL actually carries.
        assert.equal(UrlGuard.isLocalHostUrl("http://[::1]:8080/jsonrpc"), true)
    },

    "isLocalHostUrl: a public host is not local, even one named like a range": () => {
        assert.equal(UrlGuard.isLocalHostUrl("http://172.32.0.1/"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://172.15.0.1/"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://8.8.8.8/"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://example.com/"), false)
        // A public name must not be read as an address because its first label
        // happens to start with a private prefix.
        assert.equal(UrlGuard.isLocalHostUrl("http://10.evil.example/x"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://127.evil.example/x"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://192.168.evil.example/x"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://172.evil.example/x"), false)
        // And a private address hidden in a path or a query is not the host.
        assert.equal(UrlGuard.isLocalHostUrl("http://evil.example/?u=10.0.0.1"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://evil.example/127.0.0.1"), false)
    },

    "isLocalHostUrl: the host, not the credentials in front of it": () => {
        assert.equal(UrlGuard.isLocalHostUrl("http://user:pw@10.0.0.1/x"), true)
        assert.equal(UrlGuard.isLocalHostUrl("http://user:pw@evil.example/x"), false)
        // Only web schemes: a file: URL never becomes « local » to allow
        // credentials on it.
        assert.equal(UrlGuard.isLocalHostUrl("file:///10.0.0.1"), false)
    },

    "isLocalHostUrl: what it does not claim": () => {
        // A link-local IPv6 address needs a zone index to be reachable, so it
        // stays « remote » here — the safe direction: it refuses credentials,
        // it never grants them.
        assert.equal(UrlGuard.isLocalHostUrl("http://[fe80::1]:8080/"), false)
        // A host with no label at all cannot be judged local.
        assert.equal(UrlGuard.isLocalHostUrl("http:///x"), false)
        // The cost of requiring four numeric labels, pinned so it stays a
        // known cost and not a surprise: a wildcard-DNS name in front of a
        // real LAN address still gets the warning. Telling it from a name an
        // attacker chose would mean resolving DNS, which this file does not.
        assert.equal(UrlGuard.isLocalHostUrl("http://192.168.1.50.nip.io/"), false)
        // Un octet a zero initial n'est pas l'octet ecrit: les resolveurs de
        // type inet_aton lisent « 010 » en octal (= 8, public). Le refuser ici
        // laisse l'avertissement se montrer, le sens sur.
        assert.equal(UrlGuard.isLocalHostUrl("http://010.1.1.1/"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://0177.0.0.1/"), false)
    },

    // hostOf existe pour que la regne du reseau local et la regne « cette ligne
    // de flux peut-elle etre envoyee » (qml/pages/Rss.qml, tache 3.9) lisent la
    // meme chose la ou l'autorite commence et s'arrete: deux jugements ecrits
    // separement finissent par diverger.
    "hostOf: l'autorite, sans le port, ni l'usager, ni les crochets": () => {
        assert.equal(UrlGuard.hostOf("https://example.com/feed"), "example.com")
        assert.equal(UrlGuard.hostOf("https://example.com:8443/feed"), "example.com")
        assert.equal(UrlGuard.hostOf("HTTP://Example.COM/x"), "example.com")
        assert.equal(UrlGuard.hostOf("http://user:pw@example.com/x"), "example.com")
        // Un litteral IPv6 garde ses deux-points: le port ne se decoupe pas avec
        // un separateur qui fait aussi partie de l'adresse.
        assert.equal(UrlGuard.hostOf("http://[::1]:8080/jsonrpc"), "::1")
        assert.equal(UrlGuard.hostOf("http://[fe80::1]/x"), "fe80::1")
        // Pas d'autorite: rien a renvoyer, et pas d'exception.
        assert.equal(UrlGuard.hostOf("http:///x"), "")
        assert.equal(UrlGuard.hostOf("http://"), "")
        assert.equal(UrlGuard.hostOf("http:"), "")
        assert.equal(UrlGuard.hostOf("https:/example.com"), "")
        assert.equal(UrlGuard.hostOf("example.com/feed"), "")
        assert.equal(UrlGuard.hostOf(""), "")
        assert.equal(UrlGuard.hostOf(null), "")
        assert.equal(UrlGuard.hostOf(undefined), "")
    },

    "hostOf: seuls les schemas web ont une autorite": () => {
        // Le reste n'est pas un serveur: file: et les autres ne doivent pas
        // devenir jugables par les regles reseau local / envoyable.
        assert.equal(UrlGuard.hostOf("file:///etc/passwd"), "")
        assert.equal(UrlGuard.hostOf("ftp://a.example/feed.xml"), "")
        assert.equal(UrlGuard.hostOf("rtsp://a.example:554/stream"), "")
        assert.equal(UrlGuard.hostOf("internal:///Rss.qml"), "")
    },

    // Le fragment et la requete viennent APRIS l'autorite (RFC 3986): un « @ »
    // qu'ils contiennent ne designe pas un usager. Decoupe d'abord sur « / »,
    // une URL comme « http://evil.com#@127.0.0.1 » rendait « 127.0.0.1 », et
    // la regne du reseau local taisait l'avertissement « http non chiffre »
    // pour un hote public (revue du 1er janvier 2027, PR #37).
    "hostOf: la requete et le fragment ne sont pas l'autorite": () => {
        assert.equal(UrlGuard.hostOf("http://evil.com#@127.0.0.1"), "evil.com")
        assert.equal(UrlGuard.hostOf("http://evil.com?@127.0.0.1/"), "evil.com")
        assert.equal(UrlGuard.hostOf("http://evil.com:8080/?x=http://10.0.0.1"), "evil.com")
        assert.equal(UrlGuard.isLocalHostUrl("http://evil.com#@127.0.0.1"), false)
        assert.equal(UrlGuard.isLocalHostUrl("http://evil.com?@10.0.0.1/"), false)
        // Le vrai format « autorite puis requete » reste juge sur son hote.
        assert.equal(UrlGuard.hostOf("http://10.0.0.5/x?a=1#frag"), "10.0.0.5")
        assert.equal(UrlGuard.isLocalHostUrl("http://10.0.0.5/x?a=1#frag"), true)
        // Pas d'hote du tout: un fragment devant un « @ » n'en invente pas un.
        assert.equal(UrlGuard.hostOf("http://#@1.2.3.4"), "")
    },

    "hasHttpHost: ce qu'une requete peut realmente viser": () => {
        // isHttpUrl regarde le schema et rien d'autre (c'est ce qu'il faut a
        // Qt.openUrlExternally). Pour envoyer une requete il faut de plus un
        // hote: « https:// » seul ne repond jamais et ne doit donc pas etre
        // compte dans un lot (docs/KNOWN_ISSUES.md, tache 3.9).
        assert.equal(UrlGuard.hasHttpHost("https://example.com/feed"), true)
        assert.equal(UrlGuard.hasHttpHost("http://10.0.0.5:8080/feed"), true)
        assert.equal(UrlGuard.hasHttpHost("http://[::1]:8080/jsonrpc"), true)
        assert.equal(UrlGuard.hasHttpHost("https:/example.com"), false)
        assert.equal(UrlGuard.hasHttpHost("http://"), false)
        assert.equal(UrlGuard.hasHttpHost("http:///feed"), false)
        assert.equal(UrlGuard.hasHttpHost("file:///home/user/feed.xml"), false)
        assert.equal(UrlGuard.hasHttpHost(""), false)
        assert.equal(UrlGuard.hasHttpHost(" "), false)
        assert.equal(UrlGuard.hasHttpHost(null), false)
        assert.equal(UrlGuard.hasHttpHost(undefined), false)
    },

    "internalPageFileName: a plain QML name, nothing else": () => {
        assert.equal(UrlGuard.internalPageFileName("Rss.qml"), "Rss.qml")
        assert.equal(UrlGuard.internalPageFileName("pages/Rss.qml"), "Rss.qml")
        assert.equal(UrlGuard.internalPageFileName("../Secret.qml"), "")
        assert.equal(UrlGuard.internalPageFileName("/etc/passwd"), "")
        assert.equal(UrlGuard.internalPageFileName("file:///etc/passwd"), "")
        assert.equal(UrlGuard.internalPageFileName("Rss.txt"), "")
        assert.equal(UrlGuard.internalPageFileName(""), "")
        assert.equal(UrlGuard.internalPageFileName(null), "")
    },

    "isBundledPage: only the pages the launcher ships": () => {
        assert.equal(UrlGuard.isBundledPage("Rss.qml"), true)
        assert.equal(UrlGuard.isBundledPage("TvGuide.qml"), true)
        assert.equal(UrlGuard.isBundledPage("Settings.qml"), false)
        assert.equal(UrlGuard.isBundledPage(""), false)
    },
}
