.pragma library

// Every decision the HTTP cache of the launcher makes about a stored answer:
// may it be handed to a page, may a non-fresh one, may a new one be written,
// must an old one be deleted.
//
// The cache itself (qml/helpers/CachedHttpRequest.qml) is a u1db store on the
// application's writable area: the body is written as text, read back whole
// and parsed on the GUI thread. Keeping the rules here rather than as inline
// comparisons costs nothing at runtime and buys two things the QML cannot
// give: the thresholds are named and justified in one place, and the harness
// of tools/tests/run.mjs can assert them — CI only compiles QML, so a
// comparison changed in place is caught on a device or not at all.
//
// One rule explains the shape of the others: a window of 0 milliseconds means
// "nothing is fresh", and nothing else. The news page asks for it on every
// reload the user requests (a forced reload must reach the server), and the
// same property drives the self-cleaning timer of the helper; a 0 read as
// "everything is expired" would empty the store on each manual reload and
// would then re-fetch everything with no cache left. Hence the guard repeated
// in each decision: it must hold wherever a window of 0 arrives from.

// Default grace factor of shouldEvict(). A document is never deleted at the
// moment it stops being fresh: a page which received it inside the window may
// still be reading it, and the sweep runs on a timer over the same store the
// answers are being written to (the defect that made a single instance
// necessary, Main.qml). Measured at 1.25.
var EVICT_GRACE_FACTOR = 1.25

// Ceiling of one stored body, in bytes. A news feed weighs 30 to 300 kB, and
// any source the launcher might route through this cache next (a page of
// results, a TV guide for one day) stays under a few megabytes. Past four, a
// document is no longer a cache entry but a dump: it costs that space on the
// flash, then the same amount of memory again when it is read back, and the
// parse of a string that size takes hundreds of milliseconds on a phone — on
// the GUI thread, which is the point of the memory watch behind this cache.
// A body over the ceiling is answered to the caller and not stored: it is
// fetched again next time, which is what a cache that has no room does.
var MAX_STORED_BODY_BYTES = 4 * 1024 * 1024

// Whether a stored answer younger than `windowMs` may stand for the network.
// A negative age (a document stamped in the future by a clock that moved
// backwards) is fresh: it was written a moment ago as far as the store knows.
function isFresh(ageMs, windowMs) {
    if (!(windowMs > 0))
        return false
    return ageMs < windowMs
}

// Whether an answer which is **not** fresh may still be served. It is a
// question of connectivity, not of age: onlyReturnFreshCache is false when the
// device is offline (Main.qml), and then the store is the only content a page
// has — refusing it because it is three days old would show an empty page
// where the old articles are still worth reading. That is why the age and the
// window are deliberately not conditions here; they are part of the signature
// so that a caller cannot pass them by accident and so that a test pins the
// choice down: making age matter is a policy change, not a detail.
function serveStale(ageMs, windowMs, onlyReturnFreshCache) {
    return !onlyReturnFreshCache
}

// What to do with one stored answer, as a single three-way decision: hand it
// over as the answer (fresh), hand it over although it is not fresh (stale,
// which only happens offline), or leave the store alone and go to the network.
//
// The three answers are one function because the caller has to know all three
// **before** it reads the body. This store is read on the GUI thread - U1db is
// out of reach of a worker thread, measured in the two images of the toolchain
// on 27 December 2026 with tools/debug/worker-capabilities-check.sh - and the
// parse of a stored feed is the most expensive thing this cache does on that
// thread. Deciding after the parse means paying hundreds of milliseconds for a
// copy that is then not served, which is the ordinary case on a pass where the
// stored answer is stale and the device is online.
//
// A body that cannot be parsed therefore also stops breaking a request it was
// never going to serve: JSON.parse now runs on the served copy only.
var SERVE_FRESH = "fresh"
var SERVE_STALE = "stale"
var SERVE_NONE = "none"

function serveDecision(ageMs, windowMs, onlyReturnFreshCache) {
    if (isFresh(ageMs, windowMs))
        return SERVE_FRESH
    if (serveStale(ageMs, windowMs, onlyReturnFreshCache))
        return SERVE_STALE
    return SERVE_NONE
}

// Age as a fraction of the window: 0 for a document stored this millisecond,
// 1 at the end of the window, more than 1 past it. The caller compares it with
// recachingFactor to decide whether a copy it has just handed over is young
// enough to skip the network, or old enough to warrant a request on the side.
//
// A window of 0 has no ratio: the division gives Infinity, and NaN for a
// document stamped at this very millisecond. Both happen to fall through the
// caller's threshold, but by accident — so the answer is given outright, as
// "past the window", which is what a forced reload means.
function ageFactor(ageMs, windowMs) {
    if (!(windowMs > 0))
        return 1
    return ageMs / windowMs
}

// Whether a stored document has aged past any use and may be deleted. The
// grace factor keeps the sweep away from the window's edge, where a page may
// still be served (see EVICT_GRACE_FACTOR). A window of 0 deletes nothing, for
// the reason given above: the sweep timer reads the same window a manual
// reload sets to 0.
function shouldEvict(ageMs, windowMs, graceFactor) {
    if (!(windowMs > 0))
        return false
    return ageMs > windowMs * graceFactor
}

// Whether a body may be written to the store. `byteLength` is a length the
// caller can get without walking the text, because measuring it properly would
// mean encoding it on the GUI thread, which is what this ceiling is for: the
// helpers pass the number of UTF-16 units, so a non-ASCII feed is under-counted
// by up to three. The ceiling is a guard against a pathological answer, not an
// accounting of the store.
//
// A length that cannot be measured is accepted, and so is a ceiling of 0 or
// less, which reads as "no ceiling": the caller holds the body either way, and
// refusing a document over a missing number would silently turn the cache off.
function shouldStore(byteLength, maxBytes) {
    if (!(maxBytes > 0))
        return true
    if (typeof byteLength !== "number" || !isFinite(byteLength))
        return true
    return byteLength <= maxBytes
}
