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
                    const docId = cachedReqDbInstance.putDoc({
                        "request": message.requestURL,
                        "postData": message.postData,
                        "response": message.responseText,
                        "timestamp": Date.now(),
                        "isResultJSON": _cachedHttpReq.isResultJSON
                    }, Qt.md5(message.requestURL));

                    if (DEBUG_MODE) console.log("CachedHttpRequest: Cached response with ID:", docId);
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
        interval: Math.max(0, _cachedHttpReq.cachingTimeMiliSec / 2)
        triggeredOnStart: true
        running: true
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
            if (getPreviousResponses.results.length > 0) {
                // The loop walks the same list the emptiness test used: the two
                // u1db lists are not refreshed as one, and reading a document
                // the store no longer holds (it is shared under one name, and a
                // former build emptied it while cleaning) logged
                // “u1db: Failed to get document [object Object]: No document”
                // on every request.
                for (let i in getPreviousResponses.results) {
                    const prvResponse = cachedReqDbInstance.getDoc(getPreviousResponses.results[i]);
                    if (!prvResponse)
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
            }
            return 1;
        }

        function cleanOldCachedDocs() {
            if (Connectivity.status == NetworkingStatus.Offline) return;

            // A window of 0 means "nothing is fresh", not "throw everything
            // away": the news page sets it to 0 for as long as a reload the
            // user asked for is going out (qml/pages/Rss.qml), and this timer
            // reads the same property. Wiping the store there deletes the
            // responses that are being written, and the next read of a
            // document the index still lists fails with
            // “u1db: Failed to get document [object Object]: No document”.
            if (cachingTimeMiliSec <= 0) return;

            getPreviousResponses.query = ["*"];
            if (DEBUG_MODE) console.log("CachedHttpRequest: Cleaning old documents...");

            getPreviousResponses.results.forEach(docId => {
                const prvResponse = cachedReqDbInstance.getDoc(docId);
                // The index can still list a document another instance of this
                // helper (the store is shared under one name) has just deleted:
                // nothing to clean, and reading `.request` on it would only add
                // an error to the log.
                if (!prvResponse) return;
                const age = Date.now() - prvResponse.timestamp;

                if (age > cachingTimeMiliSec * 1.25) {
                    if (DEBUG_MODE) console.log("CachedHttpRequest: Removing stale document for:", prvResponse.request);
                    cachedReqDbInstance.deleteDoc(docId);
                }
            });

            if (DEBUG_MODE) console.log("CachedHttpRequest: Cleaning complete.");
        }

        function mapJsonToRequest(json) {
            return Object.keys(json).map(key =>
                typeof json[key] == 'object' ? `${key}[]=${mapJsonToRequest(json[key])}` : `${key}=${json[key]}`
            ).join("&");
        }
    }
}
