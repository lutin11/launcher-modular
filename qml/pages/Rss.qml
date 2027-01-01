import QtQuick 2.12
import Lomiri.Components 1.3
import QtQuick.XmlListModel 2.12
import QtQml.Models 2.2
import Lomiri.Connectivity 1.0

import "../components"
import "../helpers"
import "rss"
import NetworkHelper 1.0
import "../helpers/UrlGuard.js" as UrlGuard

Item {
    id: _mainFeed
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    clip: true

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("News feeds")
    readonly property var headerActions: [
        { icon: "reload", name: i18n.tr("Reload"),
          enabled: launchermodular.dataSync.activity(_mainFeed.syncKey) !== "forced",
          activeColor: launchermodular.dataSync.activity(_mainFeed.syncKey) === "forced"
                       ? "#80AEA79F" : "#E95420",
          action: function() { launchermodular.dataSync.now(_mainFeed.syncKey) } }
    ]

    property var model: RssModel.itemModel
    // One helper for the whole launcher (Main.qml), see the comment there: with
    // an instance per page, two news pages alive at once - which an enrolling
    // swipe does - delete each other's stored answers. Its window is shared the
    // same way, so this page never writes it: what it needs per request goes
    // through the options of send(), see updateFeed.
    readonly property var feedCache: launchermodular.feedCache
    property var refreshing: _mainFeed.feedCache.waitingForResults
    // A refresh the user asked for (the pull or the header button) and whose
    // answer has not come back yet. Only that one is allowed to spin over the
    // articles: a scheduled pass is silent (see pullToRefresh below).
    property bool userRefresh: false
    property var currentSearch: null
    property var currentSection: null
    property var channelsList: []

    // The models used to read a feed are created without a parent, and each of
    // them keeps a connection to the function that reads it, which refers back
    // to the model: the pair only dies when the garbage collector breaks the
    // cycle. When the page is destroyed while a response is on its way — the
    // SwipeView destroys and recreates its neighbours while a direction key is
    // held — the model can still be alive with a context that is not, and
    // QtQuick.XmlListModel then dereferences a null engine and the launcher
    // crashes (docs/KNOWN_ISSUES.md §2.8). Every model is therefore tracked
    // here and released by the page, and a response that arrives after the
    // page is gone finds nothing.
    property var openModels: []

    function trackModel(model) {
        _mainFeed.openModels = _mainFeed.openModels.concat([model])
        return model
    }

    // Cancel the reply first, then release the model: aborting the request is
    // what keeps Qt from delivering a response to an object being destroyed.
    // Being in the list, or not, is what says whether a model was released
    // already: a handler can call this again while it is still running.
    function releaseModel(model) {
        var rest = _mainFeed.openModels.slice()
        var index = rest.indexOf(model)

        if (index === -1) return

        rest.splice(index, 1)
        _mainFeed.openModels = rest

        model.source = ""
        model.xml = ""
        model.destroy()
    }

    Component.onDestruction: {
        var models = _mainFeed.openModels.slice()

        for (var i = 0; i < models.length; ++i)
            _mainFeed.releaseModel(models[i])

        _mainFeed.openModels = []
        // The key goes back to the engine: a page of the same file still alive
        // (a second news page) keeps it through its own subscription.
        launchermodular.dataSync.unregister(_mainFeed.syncKey, _mainFeed)
    }

    // Derived state, not an imperative flag: the former assignment scheme left
    // the empty state visible when updateFeed() was re-entered while a request
    // was still running (early return set isFeeds to false after the articles
    // of the first pass had already been appended), and the asynchronous
    // db.transaction of buildModel() missed the feeds on first display.
    readonly property bool isFeeds: model ? model.count > 0 : false
    readonly property bool hasArticles: feedList.model ? feedList.model.count > 0 : false
    // A pass has not answered yet, is running, or was just asked for while
    // queued: with no article on screen there is nothing to show but progress.
    readonly property bool loadingArticles:
        !hasArticles
        && (refreshing || pendingFeeds > 0 || !syncFinished
            || launchermodular.dataSync.activity(syncKey) === "forced")
    property bool completed: false
    // Last failure reported by the engine, duplicated here because the engine
    // state is a var map whose changes do not notify bindings (DataSync.qml).
    property string syncError: ""
    property bool syncFinished: false

    // Refresh policy: qml/helpers/DataSync.qml decides when the feeds are
    // fetched (settings.dataRefreshMinutes, one hour by default); the reload
    // button and the pull ask for it on the spot. The page used to carry its
    // own switch and interval and to reload on every visit.
    readonly property string syncKey: launchermodular.dataSync.newsKey
    // What the pass in progress still expects, and what it reported: the engine
    // needs one answer for the batch, while a request answers per feed.
    property int pendingFeeds: 0
    property int failedFeeds: 0
    property var syncFinir: null

    function feedCount() {
        return RssModel.itemModel ? RssModel.itemModel.count : 0
    }

    Component.onCompleted: {
        RssModel.dbInit()
        // The stored feeds are read as soon as the page exists, so that they
        // are loaded once even if the page is not the one shown at startup.
        RssModel.buildModel()
        completed = true
        // The articles come from the engine from here on. No stamp: the list of
        // articles lives in memory only, so after a restart there is nothing to
        // show and the first pass is worth making.
        launchermodular.dataSync.register(_mainFeed.syncKey, _mainFeed,
                                          _mainFeed.fetchFeeds, 0)
    }

    // Returning from the page settings must show the new feeds without the
    // refresh button: the settings page is pushed on top of the pager, so
    // this page's "visible" never toggles and the flag would wait forever.
    // React to the flag as soon as the settings store it (the save happens
    // in rss/Settings.qml).
    Connections {
        target: launchermodular.settings
        // The flag is a bool property named rssFeedChanged, so its notify
        // signal is rssFeedChangedChanged: writing onRssFeedChanged here did
        // not connect to anything ("Cannot assign to non-existent property"
        // in the log) and feeds saved in the settings page waited for a
        // manual reload.
        onRssFeedChangedChanged: {
            if (!launchermodular.settings.rssFeedChanged || !completed)
                return
            if (DEBUG_MODE) console.log("reload after feed change")
            RssModel.buildModel()
            // A feed the user just added is not something to fetch in an hour.
            launchermodular.dataSync.now(_mainFeed.syncKey)
            launchermodular.settings.rssFeedChanged = false
        }
    }

    // The answer of the engine for this page's key: it is what stops the
    // indicator of a refresh the user asked for. Binding the indicator to
    // activity() alone would already stop it, but a run dropped by the engine
    // (the page was swiped away while waiting) would leave the flag set, and
    // the next scheduled pass would then look like a request of the user.
    Connections {
        target: launchermodular.dataSync

        // Style “onSignal:” and not “function onSignal()”: the project targets
        // Qt 5.12, where the function form is not available (see the same
        // choice in the Connections above).
        onSynced: {
            if (key !== _mainFeed.syncKey)
                return
            _mainFeed.userRefresh = false
            _mainFeed.syncFinished = true
            _mainFeed.syncError = success ? "" : message
        }
    }

    // Showing the page reads the stored feeds; it does not fetch them. The
    // maintainer had asked for the opposite (the page kept showing the articles
    // of the previous visit), which the engine now answers on its period and
    // the reload button answers at once: with a dozen feeds, reloading on every
    // visit was a dozen requests for a gesture made twenty times a day.
    onVisibleChanged: {
        if (visible && completed && feedCount() === 0)
            RssModel.buildModel()
    }

    Component {
        id: channelComponent

        RssChannel {
        }
    }

    Component {
        id: channelItemsComponent

        RssChannelItems {
            id: channelItemsComponentObj
        }
    }

    WorkerScript {
        id: feedItemsParser

        source: "../Jslibs/Processing/FeedItemsParser.js"

        onMessage: (message) => {
            try {
                var item = message.item

                if (item) {
                    feedList.model.append(item)
                }
            } catch (e) {
                console.warn("Feed item append failed:", e)
            }
        }
    }

    //--------------------------------- Functions ----------------------------------

    // Fetches every feed once. Returns whether requests actually went out.
    // "ignoreCache" is what distinguishes a refresh the user asked for from one
    // the engine scheduled: the first must reach the server, the second takes
    // the stored answer when it is inside the period.
    function updateFeed(ignoreCache) {
        if (!RssModel.itemModel ||
            feedCount() === 0 ||
            _mainFeed.refreshing) {
            // Nothing to fetch: the empty state follows the feed count
            // through the isFeeds binding, never an assignment here.
            return false
        }

        if (Connectivity.status === NetworkingStatus.Offline) {
            if (DEBUG_MODE) console.log("Limited connectivity... not updating.")

            // Keep the cached articles (FeedsModel is a ListModel: count,
            // not length).
            if (feedList.model && feedList.model.count > 0)
                return false
        }

        if (DEBUG_MODE) console.log("updating the feeds..")

        // Every row is judged before anything is touched, and a row whose
        // address names no host is left out of the batch instead of joining
        // it. Two reasons, and the counter is the dearest: pendingFeeds below
        // is the only notion this batch has of an end, so a row that can never
        // be answered must not be counted in it — otherwise the batch waits
        // for a request that was never made. The other reason is the screen:
        // clearing the article list for a request that cannot go out loses
        // articles for nothing.
        //
        // An empty row is possible: the table does not constrain rss_uri
        // (qml/pages/rss/RssModel.qml:18), and the settings wrote what the
        // field held before the guard of 3.9 existed.
        var targets = []
        var unusable = 0
        for (let i = 0;
             i < RssModel.itemModel.count;
             ++i) {

            const uri = RssModel.itemModel.get(i).rss_uri

            if (UrlGuard.hasHttpHost(uri)) {
                targets.push(uri)
            } else {
                unusable += 1
                if (DEBUG_MODE) {
                    console.log("Feed row without a usable address, skipped:",
                                JSON.stringify(uri))
                }
            }
        }

        if (targets.length === 0) {
            // Nothing to ask. The articles on screen stay, and the batch is
            // answered as a failure — the unusable rows are reported through
            // the same message as a feed the server refused, which is what
            // they are from the user's side.
            _mainFeed.failedFeeds = unusable
            return false
        }

        feedList.model.clear()
        channelsList = []
        // The engine wants one answer for the batch, and a dozen parallel GETs
        // have no other notion of an end than counting them. Only the requests
        // that went out are counted; the skipped rows are already counted as
        // failures of this batch.
        _mainFeed.pendingFeeds = targets.length
        _mainFeed.failedFeeds = unusable

        // The helper belongs to the launcher (Main.qml), so its window is
        // global: a forced reload says so per request with bypassCache rather
        // than writing the property, which used to turn the cache off for every
        // other page alive while the loop ran.
        for (let i = 0;
             i < targets.length;
             ++i) {

            _mainFeed.feedCache.send(
                targets[i],
                {
                    "url": targets[i]
                },
                null,
                null,
                { bypassCache: ignoreCache === true }
            )
        }
        return true
    }

    // Handler of the key for the engine. "forced" is a Reload the user asked
    // for: the stored answers must not stand in for the network.
    function fetchFeeds(finir, forced) {
        if (!RssModel.itemModel || feedCount() === 0) {
            // No feed configured: nothing to ask, and no reason to retry.
            finir(true, "")
            return
        }
        if (_mainFeed.syncFinir) {
            // A pass is already running (a pull-to-refresh started before the
            // engine woke up): it will answer for both.
            return
        }
        _mainFeed.syncFinir = finir
        if (!_mainFeed.updateFeed(forced === true)
                && !_mainFeed.refreshing
                && _mainFeed.pendingFeeds === 0)
            _mainFeed.finishSync(Connectivity.status === NetworkingStatus.Offline)
    }

    // One answer for the whole batch.
    function finishSync(offline) {
        var finir = _mainFeed.syncFinir
        _mainFeed.syncFinir = null
        if (!finir)
            return
        var failed = _mainFeed.failedFeeds
        finir(failed === 0 && !offline,
              offline ? i18n.tr("No network connection")
                      : (failed > 0
                         ? i18n.tr("%1 feed(s) could not be loaded").arg(failed)
                         : ""))
    }

    // One request of the batch answered, well or badly.
    function feedAnswered(failed) {
        if (_mainFeed.pendingFeeds === 0)
            return
        if (failed)
            _mainFeed.failedFeeds += 1
        _mainFeed.pendingFeeds -= 1
        if (_mainFeed.pendingFeeds === 0)
            _mainFeed.finishSync(false)
    }

    function detectFeedType(xml) {
        if (!xml)
            return "unknown"

        const text = String(xml).trim()

        /*
         * <feed xmlns="http://www.w3.org/2005/Atom">
         */

        if (/<rss(?:\s|>)/i.test(text))
            return "rss"

        if (/<feed(?:\s|>)/i.test(text))
            return "atom"

        if (/<rdf:RDF(?:\s|>)/i.test(text))
            return "rdf"

        return "unknown"
    }

    Feed {
        id: feedList

        anchors {
            fill: parent
            leftMargin: units.gu(1)
            rightMargin: units.gu(1)
        }

        model: FeedsModel {
            id: feedModel
        }

        Rectangle {
            anchors.fill: parent

            z: 1
            opacity: 0.6

            // Only the empty states cover the page; articles on screen stay
            // visible during a scheduled pass.
            visible: !_mainFeed.isFeeds || !_mainFeed.hasArticles

            color: "transparent"

            ActivityIndicator {
                anchors.centerIn: parent
                running: _mainFeed.loadingArticles
                visible: running
            }

            Label {
                id: noFeeds

                visible: !_mainFeed.loadingArticles

                text: !_mainFeed.isFeeds
                    ? i18n.tr("No feed configured yet. Add the address of an RSS feed to see its articles here.")
                    : (_mainFeed.syncError.length > 0
                       ? _mainFeed.syncError
                       : i18n.tr("No article to display."))

                color: launchermodular.settings.textColor

                font.weight: Font.Bold

                wrapMode: Text.Wrap

                horizontalAlignment: Text.AlignHCenter

                anchors {
                    verticalCenter: parent.verticalCenter
                    left: parent.left
                    right: parent.right
                    margins: units.gu(2)
                }
            }

            Button {
                anchors {
                    top: noFeeds.bottom
                    topMargin: units.gu(2)
                    horizontalCenter: parent.horizontalCenter
                }
                visible: !_mainFeed.loadingArticles
                         && (!_mainFeed.isFeeds || _mainFeed.syncError.length > 0)
                text: !_mainFeed.isFeeds ? i18n.tr("Add a feed")
                                         : i18n.tr("Reload")
                onClicked: {
                    if (!_mainFeed.isFeeds)
                        launchermodular.openCurrentPageSettings()
                    else
                        launchermodular.dataSync.now(_mainFeed.syncKey)
                }
            }
        }

        pullToRefresh {
            enabled: true

            // Do not tie the pull-to-refresh spinner to an empty model: with
            // no article the indicator never stopped, even after an error.
            //
            // Tie it instead to the request the user just made, and only while
            // the engine still owes it an answer. Measured on the device: with
            // any request, the indicator spun over the articles every time the
            // page came back into view, because the engine re-reads the feeds
            // from its local copy - a pass with nothing to show.
            refreshing:
                _mainFeed.userRefresh
                && launchermodular.dataSync.activity(_mainFeed.syncKey) !== "none"

            onRefresh: {
                // The pull is a request of the user: forced, so the stored
                // answers do not stand in for the network.
                _mainFeed.userRefresh = true
                launchermodular.dataSync.now(_mainFeed.syncKey)
            }
        }

        delegate: FeedItem {
            visible:
                !_mainFeed.currentSection ||
                _mainFeed.currentSection === itemData["channel"]

            onClicked: {
                feedList.currentIndex = index
                // The URL comes from a remote feed: only web schemes are
                // opened, never a local or exotic protocol handed over by a
                // malicious feed.
                if (UrlGuard.isHttpUrl(itemData.url)) {
                    Qt.openUrlExternally(itemData.url)
                } else if (DEBUG_MODE) {
                    console.log("RSS item URL refused: " + itemData.url)
                }
            }
        }
    }

    Connections {
        target: _mainFeed.feedCache

        // A feed that did not answer (offline, refused, undecodable) is still an
        // answer as far as the batch is concerned: without this a single dead
        // feed would hold the engine until its watchdog released it.
        onRequestError: _mainFeed.feedAnswered(true)

        onResponseDataUpdated: {
            // The helper belongs to the launcher now (Main.qml), so every live
            // instance of this page hears every answer - an enrolling swipe is
            // enough to have two of them. Only the page that has a batch on its
            // own books may read one, or the same articles are appended twice
            // to the shared model.
            if (_mainFeed.pendingFeeds === 0)
                return

            // Counted before any early return: a response the page ignores is
            // one request the engine still expects.
            _mainFeed.feedAnswered(false)
            try {
                if (!response) {
                    if (DEBUG_MODE) {
                        console.log(
                        "Empty response for:",
                        id ? id.url : "unknown URL")
                    }
                    return
                }

                // The helper echoes back what send() was handed as its second
                // argument, and the signal declares that argument as "id"
                // (qml/helpers/CachedHttpRequest.qml:10). Reading "data" here
                // was the defect: no signal parameter and no property of this
                // file carries that name, so the engine resolved it on the
                // inherited Item.data list — silently, with no ReferenceError
                // and no "url" key. Every feed therefore reported "unknown URL",
                // valid or not, and the item parser turned that into the domain
                // "unknown" for every article
                // (qml/Jslibs/Processing/FeedItemsParser.js:6-12). Measured in
                // both maintained images by
                // tools/debug/signal-param-probe-check.sh.
                const feedUrl = id && id.url ? id.url : "unknown URL"

                const feedType =
                    _mainFeed.detectFeedType(response)

                if (DEBUG_MODE) {
                    console.log(
                        "Feed URL:",
                        feedUrl
                    )

                    console.log(
                        "Feed type:",
                        feedType
                    )

                    console.log(
                        "Feed response length:",
                        String(response).length
                    )
                }

                /*
                 * The response isn't XML/RSS/Atom, ignore it
                 */
                if (feedType === "unknown") {
                    if (DEBUG_MODE) {
                        console.log(
                            "Unable to detect RSS/Atom XML for:",
                            feedUrl
                        )

                        console.log(
                            String(response).substring(0, 500)
                        )
                    }

                    return
                }

                const channel =
                    _mainFeed.trackModel(
                        channelComponent.createObject(
                            null,
                            {}
                        )
                    )

                if (!channel) {
                    if (DEBUG_MODE) {
                        console.log(
                            "Could not create RssChannel for:",
                            feedUrl
                        )
                    }
                    return
                }

                const loadChannelData = function() {
                    if (channel.status === XmlListModel.Error) {
                        if (DEBUG_MODE) {
                            console.log(
                                "RssChannel XML error for:",
                                feedUrl
                            )

                            console.log(
                                "RssChannel error:",
                                channel.errorString
                            )
                        }
                        channel.statusChanged.disconnect(
                            loadChannelData
                        )

                        _mainFeed.releaseModel(channel)

                        return
                    }

                    if (channel.status !== XmlListModel.Ready) return

                    let channelData = null

                    if (channel.count > 0) channelData = channel.get(0)


                    if (!channelData && feedType === "atom") {
                        channel.statusChanged.disconnect(
                            loadChannelData
                        )

                        channel.namespaceDeclarations =
                            "declare default element namespace " +
                            "'http://www.w3.org/2005/Atom';"

                        channel.statusChanged.connect(
                            loadChannelData
                        )

                        channel.xml = response

                        return
                    }

                    if (!channelData) {
                        if (DEBUG_MODE) {
                            console.log(
                                "No channel data found for:",
                                feedUrl
                            )
                        }

                        channel.statusChanged.disconnect(
                            loadChannelData
                        )

                        _mainFeed.releaseModel(channel)

                        return
                    }

                    channelData.isAtom = feedType === "atom";

                    channelData.feedUrl = feedUrl
                    channelData.fullXml = response

                    if (DEBUG_MODE) {
                        console.log(
                            "channel:",
                            JSON.stringify(channelData)
                        )
                    }

                    channelsList.push(channelData)

                    channel.statusChanged.disconnect(
                        loadChannelData
                    )

                    loadChannelItems(channelData)

                    _mainFeed.releaseModel(channel)
                }

                channel.statusChanged.connect(
                    loadChannelData
                )

                // Configure Atom before assigning XML: without the namespace
                // declaration the first pass finds no channel, and re-adding
                // the same document inside the retry does not reload it on
                // Qt 5.15. (A leftover "channelData = null" write here threw
                // "Invalid write to global property" on Qt 5.12 before
                // channel.xml was ever assigned, killing every Atom feed;
                // the variable lives in loadChannelData, not here.)
                if (feedType === "atom") {
                    channel.namespaceDeclarations =
                        "declare default element namespace " +
                        "'http://www.w3.org/2005/Atom';"
                }

                channel.xml = response

            } catch (e) {
                console.warn(
                    "Failed to load channel:",
                    e
                )
            }
        }

        function loadChannelItems(channelData) {
            if (!channelData ||
                !channelData.fullXml) {
                if (DEBUG_MODE) {
                    console.log(
                        "Invalid channel data; cannot load items."
                    )
                }

                return
            }

            const channelItems =
                _mainFeed.trackModel(
                    channelItemsComponent.createObject(
                        null,
                        {}
                    )
                )

            if (!channelItems) {
                if (DEBUG_MODE) {
                    console.log(
                        "Could not create RssChannelItems."
                    )
                }

                return
            }

            if (channelData.isAtom) {
                channelItems.namespaceDeclarations =
                    "declare default element namespace " +
                    "'http://www.w3.org/2005/Atom';"
            }

            const parseChannelItems = function() {
                if (channelItems.status === XmlListModel.Error) {
                    if (DEBUG_MODE) {
                        console.log(
                            "RssChannelItems XML error for:",
                            channelData.feedUrl
                        )

                        console.log(
                            "RssChannelItems error:",
                            channelItems.errorString
                        )
                    }

                    channelItems.statusChanged.disconnect(
                        parseChannelItems
                    )

                    _mainFeed.releaseModel(channelItems)

                    return
                }

                if (channelItems.status !== XmlListModel.Ready)
                    return

                if (channelItems.count === 0) {
                    if (DEBUG_MODE) {
                        console.log(
                            "No feed items found for:",
                            channelData.feedUrl
                        )
                    }

                    channelItems.statusChanged.disconnect(
                        parseChannelItems
                    )

                    _mainFeed.releaseModel(channelItems)

                    return
                }

                const count =
                    Math.min(
                        channelItems.count,
                        appSettings.itemsToLoadPerChannel
                    )

                for (let i = 0; i < count; ++i) {
                    try {
                        const item =
                            channelItems.get(i)

                        if (item) {
                            feedItemsParser.sendMessage({
                                item: item,
                                channelData: channelData
                            })
                        }

                    } catch (e) {
                        console.warn(
                            "Couldn't parse item:",
                            i,
                            "for:",
                            channelData.feedUrl,
                            e
                        )
                    }
                }

                channelItems.statusChanged.disconnect(
                    parseChannelItems
                )

                _mainFeed.releaseModel(channelItems)
            }

            channelItems.statusChanged.connect(
                parseChannelItems
            )

            channelItems.xml =
                channelData.fullXml
        }
    }
}
