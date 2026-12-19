import QtQuick 2.12
import Lomiri.Components 1.3
import QtQuick.Controls 2.2 as QControls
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
          enabled: !_mainFeed.refreshing,
          activeColor: _mainFeed.refreshing ? "#80AEA79F" : "#E95420",
          action: function() { _mainFeed.updateFeed() } }
    ]

    property var model: RssModel.itemModel
    property var refreshing: cachedHttpRequestInstance.waitingForResults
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
    }

    // Derived state, not an imperative flag: the former assignment scheme left
    // the empty state visible when updateFeed() was re-entered while a request
    // was still running (early return set isFeeds to false after the articles
    // of the first pass had already been appended), and the asynchronous
    // db.transaction of buildModel() missed the feeds on first display.
    readonly property bool isFeeds: model ? model.count > 0 : false
    property bool completed: false

    // Refresh policy, set in qml/pages/rss/Settings.qml: the switch decides
    // between a timed reload and a reload the user asks for, the interval says
    // how often. Read from appSettings rather than copied, so that changing
    // either in the settings page is taken into account by a page that is
    // already alive.
    readonly property bool autoRefreshEnabled: appSettings.rssAutoRefresh === true
    readonly property int refreshMinutes:
        appSettings.rssRefreshMinutes > 0 ? appSettings.rssRefreshMinutes : 15
    readonly property int refreshIntervalMs: refreshMinutes * 60000

    function feedCount() {
        return RssModel.itemModel ? RssModel.itemModel.count : 0
    }

    Component.onCompleted: {
        RssModel.dbInit()
        // The stored feeds are read as soon as the page exists, so that they
        // are loaded once even if the page is not the one shown at startup.
        RssModel.buildModel()
        completed = true
        if (feedCount() > 0)
            _mainFeed.updateFeed()
        // The feeds are read asynchronously: with none counted yet the timer
        // stays off here and is armed by the sorting timer, once the articles
        // of the first pass have arrived.
        scheduleAutoRefresh()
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
            if (!launchermodular.settings.rssFeedChanged || !visible || !completed)
                return
            if (DEBUG_MODE) console.log("reload after feed change")
            RssModel.buildModel()
            _mainFeed.updateFeed()
            launchermodular.settings.rssFeedChanged = false
        }
    }

    onVisibleChanged: {
        if (!visible || !completed) {
            // Hidden: nothing to fetch in the background.
            if (!visible)
                autoRefreshTimer.stop()
            return
        }
        // A page shown for the first time may have been created before the
        // feeds were stored: read them again, then load them once.
        if (feedCount() === 0)
            RssModel.buildModel()
        // Coming back on screen reloads the news: the maintainer reported the
        // page kept showing the articles of the previous visit. The reload
        // stays cheap — inside the refresh window CachedHttpRequest answers
        // from the stored response instead of the network — and it is the same
        // entry point as the reload button, with its own guards.
        if (feedCount() > 0 && !_mainFeed.refreshing && !listSortingTimer.running) {
            if (DEBUG_MODE) console.log("reload")
            _mainFeed.updateFeed()
            launchermodular.settings.rssFeedChanged = false
        }
        scheduleAutoRefresh()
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
                console.log("Feed item append failed:", e)
            }
        }
    }

    // Timer  used to allow  for multiple updates that  result in a single sorting
    Timer {
        id: listSortingTimer

        interval: 1000
        repeat: false
        running: false

        onTriggered: {
            if (DEBUG_MODE) console.log("Timer Sorting..")

            feedList.model.sort()
            // The articles of this pass have arrived: the next automatic
            // reload is counted from now.
            _mainFeed.scheduleAutoRefresh()
        }
    }

    // Timed reload, when the "Auto refresh" switch is on. Only while the page
    // is shown: a page of the launcher that is not on screen has nothing to
    // refresh, and the SwipeView may not even keep it alive; a reload that
    // nobody sees would only cost data and battery. Switching the setting off
    // stops the timer, and the reload button or the pull remain the only ways
    // to fetch.
    //
    // A single-shot timer driven by scheduleAutoRefresh() rather than a
    // repeating one with a bound "running": the countdown has to restart on
    // every fetch, manual included, and start()/restart() on a property that
    // carries a binding would silently break it.
    Timer {
        id: autoRefreshTimer

        interval: _mainFeed.refreshIntervalMs
        repeat: false

        onTriggered: {
            _mainFeed.updateFeed()
            // Counted from here even when updateFeed() declined to fetch (an
            // offline page, a pass already running): the next attempt is one
            // interval away, and nothing is retried in a loop.
            _mainFeed.scheduleAutoRefresh()
        }
    }

    // (Re)arms the timed reload, or stops it when the page must not refresh by
    // itself any more.
    function scheduleAutoRefresh() {
        if (autoRefreshEnabled && visible && feedCount() > 0)
            autoRefreshTimer.restart()
        else
            autoRefreshTimer.stop()
    }

    onAutoRefreshEnabledChanged: scheduleAutoRefresh()
    onRefreshMinutesChanged: scheduleAutoRefresh()

    CachedHttpRequest {
        id: cachedHttpRequestInstance

        isResultJSON: false
        isLoggingEnabled: false

        onlyReturnFreshCache:
            Connectivity.status !== NetworkingStatus.Offline

        // Auto refresh on: the window is the interval itself, so a feed is
        // fetched at most once per interval however often the page is shown.
        // Off: 0, and CachedHttpRequest then never finds a response fresh, so
        // every manual reload really goes to the network — an offline page
        // still falls back on the stored articles (onlyReturnFreshCache).
        // The former value, appSettings.feedCacheTimeout, was never declared in
        // Main.qml and read as NaN (docs/KNOWN_ISSUES.md §2.4).
        cachingTimeMiliSec:
            _mainFeed.autoRefreshEnabled ? _mainFeed.refreshIntervalMs : 0

        recachingFactor: 0.25
        cachedResponseIsEnough: true
    }

    //--------------------------------- Functions ----------------------------------

    function updateFeed() {
        if (!RssModel.itemModel ||
            feedCount() === 0 ||
            _mainFeed.refreshing ||
            listSortingTimer.running) {
            // Nothing to fetch: the empty state follows the feed count
            // through the isFeeds binding, never an assignment here.
            return
        }

        if (Connectivity.status === NetworkingStatus.Offline) {
            if (DEBUG_MODE) console.log("Limited connectivity... not updating.")

            // Keep the cached articles (FeedsModel is a ListModel: count,
            // not length).
            if (feedList.model && feedList.model.count > 0)
                return
        }

        if (DEBUG_MODE) console.log("updating the feeds..")

        // A reload the user asked for re-phases the countdown too: the next
        // automatic pass is one interval away. An early return above leaves the
        // countdown as it was, which is what an offline or busy page should do;
        // autoRefreshTimer arms itself again when it fires.
        scheduleAutoRefresh()

        feedList.model.clear()
        channelsList = []

        for (let i = 0;
             i < RssModel.itemModel.count;
             ++i) {

            const url = RssModel.itemModel.get(i)

            cachedHttpRequestInstance.send(
                url.rss_uri,
                {
                    "url": url.rss_uri
                }
            )
        }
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

            visible: _mainFeed.isFeeds === false

            color: "transparent"

            ProgressBar {
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    margins: units.gu(2)
                }

                indeterminate: true
                visible: _mainFeed.isFeeds
            }

            Label {
                id: noFeeds

                text: _mainFeed.isFeeds
                    ? i18n.tr("Loading feeds…")
                    : i18n.tr("No feed configured yet. Add the address of an RSS feed to see its articles here.")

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
                visible: !_mainFeed.isFeeds
                text: i18n.tr("Add a feed")
                onClicked: pageStack.push(Qt.resolvedUrl("rss/Settings.qml"))
            }
        }

        pullToRefresh {
            enabled: true

            // Do not tie the pull-to-refresh spinner to an empty model: with
            // no article the indicator never stopped, even after an error.
            refreshing:
                listSortingTimer.running ||
                _mainFeed.refreshing

            onRefresh: {
                _mainFeed.updateFeed()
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
        target: cachedHttpRequestInstance

        onResponseDataUpdated: {
            try {
                if (!response) {
                    if (DEBUG_MODE) {
                        console.log(
                        "Empty response for:",
                        data ? data.url : "unknown URL")
                    }
                    return
                }

                const feedUrl =
                        data && data.url
                    ? data.url
                    : "unknown URL"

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
                console.log(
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
                        console.log(
                            "Couldn't parse item:",
                            i,
                            "for:",
                            channelData.feedUrl,
                            e
                        )
                    }
                }

                listSortingTimer.restart()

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
