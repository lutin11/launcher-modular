import QtQuick 2.12
import Lomiri.Connectivity 1.0
import U1db 1.0 as U1db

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

    function send(url, id, getData, postData) {
        id = id || Math.random();
        const requestURL = url + (getData ? "?" + _internal.mapJsonToRequest(getData) : "");
        if (DEBUG_MODE) console.log("CachedHttpRequest: Retrieving data for:", requestURL, "id:", id);

        waitingForResults = true;
        _internal.cacheDelivered = false;
        const cachedFactorPassed = _internal.retrieveFromCache(requestURL, id);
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
                    if (!cachedResponseIsEnough || !message.cachedResponseReturned) {
                        responseDataUpdated(response, message.id);
                    }
                } catch (error) {
                    console.log("CachedHttpRequest: Error processing response from:", message.requestURL, "id:", message.id, "Error:", error);
                    requestError(error, message.responseText, message.id);
                }
            } else {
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
        // periodMs 0, and the news page puts the window to 0 for as long as a
        // reload the user asked for is going out. Cleaning then has nothing to
        // do (see cleanOldCachedDocs) - and since this timer is single-shot
        // with `triggeredOnStart`, while setting `interval` restarts a running
        // QTimer, toggling the window around a reload would fire a sweep at
        // once. Hence the floor and the guard.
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

        function retrieveFromCache(requestURL, id) {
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
                const response = prvResponse.isResultJSON ? JSON.parse(prvResponse.response) : prvResponse.response;

                if (age < cachingTimeMiliSec) {
                    if (DEBUG_MODE) console.log("CachedHttpRequest: Loading cached response for:", requestURL);
                    _internal.cacheDelivered = true;
                    _cachedHttpReq.responseDataUpdated(response, id);
                    return age / cachingTimeMiliSec;
                }

                if (!onlyReturnFreshCache) {
                    if (DEBUG_MODE) console.log("CachedHttpRequest: Returning outdated cached response for:", requestURL);
                    _internal.cacheDelivered = true;
                    _cachedHttpReq.responseDataUpdated(response, id);
                    return 1;
                }
            }
            return 1;
        }

        function cleanOldCachedDocs() {
            if (Connectivity.status == NetworkingStatus.Offline) return;

            // A window of 0 means "nothing is fresh", not "throw everything
            // away": the news page sets it to 0 for as long as a reload the
            // user asked for is going out (qml/pages/Rss.qml), and this timer
            // reads the same property.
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
                if (age > cachingTimeMiliSec * 1.25) {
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
