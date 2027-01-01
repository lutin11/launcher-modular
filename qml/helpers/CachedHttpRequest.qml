import QtQuick 2.12
import Lomiri.Connectivity 1.0
import U1db 1.0 as U1db

import "CachePolicy.js" as CachePolicy

Item {
    id: _cachedHttpReq

    signal responseDataUpdated(var response, var id)
    signal requestError(var error, var errorResults, var id)

    property bool isResultJSON: true
    property int cachingTimeMiliSec: 600000
    property real recachingFactor: 0.9
    property bool onlyReturnFreshCache: true
    property bool cachedResponseIsEnough: false
    property bool waitingForResults: false
    property bool isLoggingEnabled: false
    property alias selfCleaningTimeMs: selfCleaningTimer.interval

    // options is optional and takes { windowMs, bypassCache }:
    //   windowMs    — freshness window for this request only;
    //   bypassCache — true to answer from the network and nothing else, which a
    //                 reload the user asked for needs.
    // Absent, both fall back to cachingTimeMiliSec, so a caller which ignores
    // them behaves exactly as before. The window is deliberately a per-request
    // argument: this helper is shared by the whole launcher (one instance in
    // Main.qml, because two sweeps over one store deleted each other's fresh
    // answers), so a page which wrote the property around its own loop turned
    // off the cache of every other page alive at the same time — and toggled
    // the cleaning timer below with it.
    function send(url, id, getData, postData, options) {
        id = id || Math.random();
        const requestURL = url + (getData ? "?" + _internal.mapJsonToRequest(getData) : "");
        const windowMs = _internal.effectiveWindowMs(options);
        if (DEBUG_MODE) console.log("CachedHttpRequest: Retrieving data for:", requestURL, "id:", id, "window:", windowMs);

        waitingForResults = true;
        _internal.cacheDelivered = false;
        const cachedFactorPassed = _internal.retrieveFromCache(requestURL, id, windowMs);
        if (cachedFactorPassed < recachingFactor) return;

        // A cached response was returned only if retrieveFromCache emitted one.
        const cachedResponseReturned = _internal.cacheDelivered;

        if (DEBUG_MODE) console.log("CachedHttpRequest: Sending request to URL:", requestURL);

        cachedHttpRequestWorker.sendMessage({
            "requestURL": requestURL,
            "postData": postData,
            "id": id,
            "cachedResponseReturned": cachedResponseReturned,
            "logActions": isLoggingEnabled
        });

        return id;
    }

    WorkerScript {
        id: cachedHttpRequestWorker
        source: "CachedHttpRequest.js"
        onMessage: (message) => {
            waitingForResults = false;
            if (message.success) {
                try {
                    const response = _cachedHttpReq.isResultJSON ? JSON.parse(message.responseText) : message.responseText;
                    // The ceiling is checked on the length of the text the
                    // worker handed over, never on an encoded copy: encoding
                    // it here would cost exactly what the ceiling is meant to
                    // keep off the GUI thread (CachePolicy.shouldStore).
                    if (CachePolicy.shouldStore(message.responseText.length,
                                                CachePolicy.MAX_STORED_BODY_BYTES)) {
                        const docId = Qt.md5(message.requestURL);
                        const revision = cachedReqDbInstance.putDoc({
                            "request": message.requestURL,
                            "postData": message.postData,
                            "response": message.responseText,
                            "timestamp": Date.now(),
                            "isResultJSON": _cachedHttpReq.isResultJSON
                        }, docId);

                        // putDoc() returns the **revision** of the document
                        // (src/database.cpp: getReplicaUid() + ":1"), not its
                        // docId — the log used to call it "ID", which read as a
                        // collision between two URLs (measured 27 December: the same
                        // string for two feeds, because both were revision 1 of this
                        // database).
                        if (DEBUG_MODE)
                            console.log("Cached response stored under:", docId,
                                        "revision:", revision);
                    } else if (isLoggingEnabled) {
                        // Once per answer at most, and only for a caller that
                        // asked for the cache log: a huge feed polled by the
                        // engine would repeat it on every pass.
                        console.log("CachedHttpRequest: Not caching", message.requestURL,
                                    "-", message.responseText.length, "text units over the",
                                    CachePolicy.MAX_STORED_BODY_BYTES, "ceiling.");
                    }
                    // Emitted either way: an answer too big to keep is still the
                    // answer the caller asked for.
                    if (!cachedResponseIsEnough || !message.cachedResponseReturned) {
                        responseDataUpdated(response, message.id);
                    }
                } catch (error) {
                    console.warn("CachedHttpRequest: Error processing response from:", message.requestURL, "id:", message.id, "Error:", error);
                    // Guarded exactly like the success above, for the same
                    // reason seen from the other side: a caller which already
                    // received the stored copy has its answer for this send(),
                    // and answering twice for one request spends the slot of
                    // another request in a batch — qml/pages/Rss.qml:302 counts
                    // answers per request and refuses the ones that arrive after
                    // its counter reaches 0. Without this, a stale copy served
                    // offline plus its failed network retry could drop the
                    // articles of a second feed of the same batch.
                    if (!cachedResponseIsEnough || !message.cachedResponseReturned)
                        requestError(error, message.responseText, message.id);
                }
            } else {
                // Same rule as in the catch above.
                if (!cachedResponseIsEnough || !message.cachedResponseReturned)
                    requestError(message.event, message.responseText, message.id);
            }
        }
    }

    onResponseDataUpdated: { waitingForResults = false; }
    onRequestError: { waitingForResults = false; }

    U1db.Database {
        id: cachedReqDbInstance
        path: "cached-requests-db"
    }

    U1db.Index {
        id: requestIndex
        database: cachedReqDbInstance
        name: "requestIndex"
        expression: [ "request" ]
    }

    U1db.Query {
        id: getPreviousResponses
        index: requestIndex
        query: ["*"]
    }

    Timer {
        id: selfCleaningTimer
        // A window of 0 is a trap twice over: the period on “Never” gives
        // periodMs 0, and a window of 0 means “nothing is fresh”, not “throw
        // everything away” (qml/helpers/CachePolicy.js). Cleaning then has
        // nothing to do (see cleanOldCachedDocs) - and the floor is not
        // decoration: this timer is single-shot with `triggeredOnStart`, while
        // setting `interval` restarts a running QTimer, so a binding on the
        // window alone fires a sweep as soon as the user changes the refresh
        // period. The news page used to toggle the window around a manual
        // reload, which did it on every reload; a reload that bypasses the
        // cache is per request now, see send().
        interval: Math.max(60000, _cachedHttpReq.cachingTimeMiliSec / 2)
        triggeredOnStart: true
        running: _cachedHttpReq.cachingTimeMiliSec > 0
        onTriggered: _internal.cleanOldCachedDocs();
    }

    QtObject {
        id: _internal
        // True only when retrieveFromCache() actually emitted a response.
        // The previous flag also became true when onlyReturnFreshCache was
        // false, even without any cached document: on a desktop where
        // Lomiri.Connectivity reports Offline, every network response was then
        // suppressed and the RSS page stayed empty forever.
        property bool cacheDelivered: false

        // Window this one request is judged by: its own if it asked for one,
        // the shared window otherwise; and 0 when it asked to bypass the cache
        // (a reload the user requested must come from the server). 0 is used
        // rather than a "skip the store" flag because it is what the callers
        // already meant, and because it keeps one rule to reason about: see
        // qml/helpers/CachePolicy.js for why it evicts nothing.
        function effectiveWindowMs(options) {
            if (options && options.bypassCache)
                return 0;
            if (options && options.windowMs !== undefined)
                return options.windowMs;
            return _cachedHttpReq.cachingTimeMiliSec;
        }

        function retrieveFromCache(requestURL, id, windowMs) {
            getPreviousResponses.query = [requestURL];
            // Measured on the device, 27 December, and settled in the source of
            // the module (u1db-qt 0.1.8, src/index.cpp): `Query.results` is not
            // the content of the documents. Index::generateIndexResults() builds
            // one entry per document as { docId, result }, where `result` holds
            // **only the fields of the index expression** — here `request`.
            // So a stored `timestamp` is never visible in `results`, whatever
            // the way it is read:
            //   * reading `results[i]` and handing it to `getDoc()` produced
            //     "u1db: Failed to get document [object Object]: No document"
            //     and undefined (the original defect);
            //   * reading `results[i]` directly finds no `timestamp` and skips,
            //     so the stored answer still never served.
            // The content therefore comes from `documents` (the docId's) plus
            // `getDoc(id)`, exactly as cleanOldCachedDocs() does below. A
            // document `deleteDoc()` touched keeps its row with an empty
            // content: getDoc() answers an empty object rather than undefined,
            // hence the test on `timestamp` and not on the value.
            const docIds = getPreviousResponses.documents;
            for (let i = 0; i < docIds.length; i++) {
                const prvResponse = cachedReqDbInstance.getDoc(docIds[i]);
                if (!prvResponse || prvResponse.timestamp === undefined)
                    continue;
                const age = Date.now() - prvResponse.timestamp;
                // Decided before the body is touched, and that order is the
                // point: the read of this store happens on the GUI thread and
                // the parse that follows is the dearest thing this cache does
                // there. A stale copy on an online device is answered "none",
                // and used to be parsed on the way to that answer (hundreds of
                // milliseconds for a large feed) on every pass of the engine.
                const decision = CachePolicy.serveDecision(age, windowMs,
                                                           onlyReturnFreshCache);
                if (decision === CachePolicy.SERVE_NONE)
                    continue;

                // Only the copy that is actually served is turned into an
                // object. U1db hands the content back as text, so an
                // unparseable document can no longer break a request that was
                // going to the network anyway.
                const response = prvResponse.isResultJSON ? JSON.parse(prvResponse.response) : prvResponse.response;

                _internal.cacheDelivered = true;
                _cachedHttpReq.responseDataUpdated(response, id);
                if (decision === CachePolicy.SERVE_FRESH) {
                    if (DEBUG_MODE) console.log("CachedHttpRequest: Loading cached response for:", requestURL);
                    return CachePolicy.ageFactor(age, windowMs);
                }

                if (DEBUG_MODE) console.log("CachedHttpRequest: Returning outdated cached response for:", requestURL);
                // 1 = "past the window": the caller is free to go to the
                // network as well. There is no ratio to compute here, the
                // answer is not fresh by definition.
                return 1;
            }
            return 1;
        }

        function cleanOldCachedDocs() {
            if (Connectivity.status == NetworkingStatus.Offline) return;

            // A window of 0 means "nothing is fresh", not "throw everything
            // away": the period on "Never" gives 0, and shouldEvict refuses
            // there too (qml/helpers/CachePolicy.js). Returning early just
            // saves walking a store we are not going to touch.
            if (cachingTimeMiliSec <= 0) return;

            getPreviousResponses.query = ["*"];
            if (DEBUG_MODE) console.log("CachedHttpRequest: Cleaning old documents...");

            // The docId's, this time: `documents` is the list of ids, and
            // `getDoc` expects one. Deleting by id is also the only way a
            // deletion lands on the document it names.
            const docIds = getPreviousResponses.documents;
            for (let i = 0; i < docIds.length; i++) {
                const prvResponse = cachedReqDbInstance.getDoc(docIds[i]);
                // A row left empty by an earlier deleteDoc answers an empty
                // object: nothing to age, and `.request` would be undefined.
                if (!prvResponse || prvResponse.timestamp === undefined)
                    continue;

                const age = Date.now() - prvResponse.timestamp;
                if (CachePolicy.shouldEvict(age, cachingTimeMiliSec, CachePolicy.EVICT_GRACE_FACTOR)) {
                    if (DEBUG_MODE) console.log("CachedHttpRequest: Removing stale document for:", prvResponse.request);
                    cachedReqDbInstance.deleteDoc(docIds[i]);
                }
            }

            if (DEBUG_MODE) console.log("CachedHttpRequest: Cleaning complete.");
        }

        function mapJsonToRequest(json) {
            return Object.keys(json).map(key =>
                typeof json[key] == 'object' ? `${key}[]=${mapJsonToRequest(json[key])}` : `${key}=${json[key]}`
            ).join("&");
        }
    }
}
