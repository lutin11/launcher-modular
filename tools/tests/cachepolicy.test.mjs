// The rules the HTTP cache applies to a stored answer (qml/helpers/CachePolicy.js).
//
// These are the comparisons CachedHttpRequest.qml used to keep inline, where no
// device could check them: CI only compiles QML, u1db is only evaluated on a
// phone, and the window can be driven to 0 by a reload the user asked for. The
// forms below are the ones that decide whether a page shows an article or an
// empty list — in particular a window of 0, which must mean "nothing is fresh"
// and never "delete the store".

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const CachePolicy = loadLibrary("qml/helpers/CachePolicy.js",
                                ["isFresh", "serveStale", "shouldEvict",
                                 "shouldStore", "ageFactor",
                                 "EVICT_GRACE_FACTOR", "MAX_STORED_BODY_BYTES"])

const WINDOW = 600000

export default {
    "a document inside the window is fresh": () => {
        assert.equal(CachePolicy.isFresh(0, WINDOW), true)
        assert.equal(CachePolicy.isFresh(WINDOW - 1, WINDOW), true)
    },

    "a document at the end of the window is not fresh": () => {
        assert.equal(CachePolicy.isFresh(WINDOW, WINDOW), false)
        assert.equal(CachePolicy.isFresh(WINDOW + 1, WINDOW), false)
    },

    "a document written while the clock went back is fresh": () => {
        // The store trusts its own timestamps, and a machine which resumed from
        // sleep can hold one a few seconds in the future. Throwing such a
        // document away would be worse than serving it.
        assert.equal(CachePolicy.isFresh(-5000, WINDOW), true)
    },

    "a window of 0 makes nothing fresh": () => {
        // The reload the user asks for runs on window 0, and a forced reload
        // which found the network unnecessary is the defect this replaces.
        assert.equal(CachePolicy.isFresh(0, 0), false)
        assert.equal(CachePolicy.isFresh(1000, 0), false)
    },

    "a missing window makes nothing fresh": () => {
        assert.equal(CachePolicy.isFresh(1000, undefined), false)
    },

    "an outdated document is served when a fresh one is not required": () => {
        // Offline: the store is all the page has, and its age is the reason it
        // must be shown rather than a reason to show nothing.
        assert.equal(CachePolicy.serveStale(WINDOW + 1, WINDOW, false), true)
        assert.equal(CachePolicy.serveStale(WINDOW * 100, WINDOW, false), true)
    },

    "an outdated document is refused while online": () => {
        assert.equal(CachePolicy.serveStale(WINDOW + 1, WINDOW, true), false)
    },

    "the age never decides on a stale answer": () => {
        // Pinned on purpose: an age condition here would empty an offline page
        // after a weekend without connectivity.
        assert.equal(CachePolicy.serveStale(0, WINDOW, false),
                     CachePolicy.serveStale(WINDOW * 10, WINDOW, false))
        assert.equal(CachePolicy.serveStale(0, 0, false), true)
    },

    "the age factor runs from 0 to 1 over the window": () => {
        assert.equal(CachePolicy.ageFactor(0, WINDOW), 0)
        assert.equal(CachePolicy.ageFactor(WINDOW / 2, WINDOW), 0.5)
        assert.equal(CachePolicy.ageFactor(WINDOW, WINDOW), 1)
        assert.equal(CachePolicy.ageFactor(WINDOW * 2, WINDOW), 2)
    },

    "a window of 0 has an age factor of 1": () => {
        // The caller compares the factor with recachingFactor. Infinity would
        // do the same thing and NaN — a document stamped at this very
        // millisecond — would fail the comparison by accident; with 1 the
        // request goes out because it means "past the window".
        assert.equal(CachePolicy.ageFactor(0, 0), 1)
        assert.equal(CachePolicy.ageFactor(1000, 0), 1)
    },

    "the eviction grace keeps a document past its window": () => {
        assert.equal(CachePolicy.EVICT_GRACE_FACTOR, 1.25)
        assert.equal(CachePolicy.shouldEvict(WINDOW, WINDOW, CachePolicy.EVICT_GRACE_FACTOR), false)
        assert.equal(CachePolicy.shouldEvict(WINDOW * 1.25, WINDOW, CachePolicy.EVICT_GRACE_FACTOR), false)
    },

    "a document past the grace is evicted": () => {
        assert.equal(CachePolicy.shouldEvict(WINDOW * 1.25 + 1, WINDOW, CachePolicy.EVICT_GRACE_FACTOR), true)
        assert.equal(CachePolicy.shouldEvict(WINDOW * 3, WINDOW, CachePolicy.EVICT_GRACE_FACTOR), true)
    },

    "a window of 0 evicts nothing": () => {
        // The sweep timer reads the window the user's refresh period gives, and
        // a forced reload must not empty the store behind the other pages.
        assert.equal(CachePolicy.shouldEvict(WINDOW * 100, 0, CachePolicy.EVICT_GRACE_FACTOR), false)
        assert.equal(CachePolicy.shouldEvict(WINDOW * 100, undefined, CachePolicy.EVICT_GRACE_FACTOR), false)
    },

    "a body under the ceiling is stored": () => {
        assert.equal(CachePolicy.shouldStore(1000, CachePolicy.MAX_STORED_BODY_BYTES), true)
    },

    "a body exactly at the ceiling is stored": () => {
        assert.equal(CachePolicy.shouldStore(CachePolicy.MAX_STORED_BODY_BYTES,
                                             CachePolicy.MAX_STORED_BODY_BYTES), true)
    },

    "a body over the ceiling is refused": () => {
        assert.equal(CachePolicy.shouldStore(CachePolicy.MAX_STORED_BODY_BYTES + 1,
                                             CachePolicy.MAX_STORED_BODY_BYTES), false)
    },

    "the ceiling is four megabytes": () => {
        // A feed is 30 to 300 kB. Pinned so that lowering it to what looks
        // generous, or raising it to what the store could hold, is a decision.
        assert.equal(CachePolicy.MAX_STORED_BODY_BYTES, 4 * 1024 * 1024)
    },

    "an unmeasurable body is still stored": () => {
        // The caller has the body either way; refusing it over a missing number
        // would turn the cache off in silence.
        assert.equal(CachePolicy.shouldStore(undefined, CachePolicy.MAX_STORED_BODY_BYTES), true)
        assert.equal(CachePolicy.shouldStore(null, CachePolicy.MAX_STORED_BODY_BYTES), true)
        assert.equal(CachePolicy.shouldStore("", CachePolicy.MAX_STORED_BODY_BYTES), true)
        assert.equal(CachePolicy.shouldStore(NaN, CachePolicy.MAX_STORED_BODY_BYTES), true)
    },

    "no ceiling stores everything": () => {
        assert.equal(CachePolicy.shouldStore(CachePolicy.MAX_STORED_BODY_BYTES * 10, 0), true)
        assert.equal(CachePolicy.shouldStore(CachePolicy.MAX_STORED_BODY_BYTES * 10, undefined), true)
    }
}
