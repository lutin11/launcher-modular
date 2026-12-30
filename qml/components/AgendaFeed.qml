import QtQuick 2.12
import QtOrganizer 5.0
import Platform 1.0
import "../helpers"
import "../pages/nextcloudcalendar"
import "../pages/nextcloudcalendar/AgendaMerge.js" as AgendaMerge

// One view's agenda: the phone's calendars and the Nextcloud calendar, merged
// and sorted into a ListModel. It has no visuals: a view (the Event widget, the
// « Aujourd'hui » page) puts its delegates on `model` and passes what its own
// settings say (calendarIds, days, maxItems, nextcloudFilter).
//
// Why a component rather than code in the Event widget. The « Aujourd'hui »
// page shows the same agenda with its own window and its own calendar
// selections (docs/work/page-aujourdhui), and it must show it even when every
// widget of the home page is turned off. The setup of the shared Nextcloud
// model used to live in the widget's Component.onCompleted: with the widget off
// and the calendar page never opened, NextcloudCalendarModel had no account and
// the agenda stayed empty without saying so. Whoever shows an agenda now boots
// the model itself, and the decisions (accounts, merge, window, filter) are in
// qml/pages/nextcloudcalendar/AgendaMerge.js, under the node tests.
Item {
    id: feed
    visible: false
    width: 0
    height: 0

    // System calendar ids the view shows; empty means every calendar, the way
    // CollectionFilter has always read it.
    property var calendarIds: []
    // Window from today's baseline (AgendaMerge.dayBaseline) and number of
    // entries kept. The views' own settings own the values.
    property int days: 1
    property int maxItems: 6
    // Nextcloud calendars this view keeps, as "url|href" keys
    // (AgendaMerge.accountKey); empty means every configured calendar.
    property var nextcloudFilter: []
    // The same event (same start time, same label) shown once. Off by default:
    // the Event widget's list is unchanged; the « Aujourd'hui » page turns it on.
    property bool dedupe: false

    readonly property alias model: feedModel
    readonly property int count: feedModel.count
    readonly property var organizerModel: organizerLoader.item

    ListModel {
        id: feedModel
    }

    // Empty table is for all calendar selected (the comment the widget carried).
    CollectionFilter {
        id: calendarCollectionFilter
        ids: feed.calendarIds
    }

    // The system agenda needs a QtOrganizer provider. Without one (stock
    // Debian/Ubuntu/Mint ship only the QML module) the model is not created at
    // all: the feed still lists the Nextcloud events.
    Loader {
        id: organizerLoader
        active: Platform.hasCalendarFeature
        sourceComponent: Component {
            OrganizerModel {
                id: systemOrganizerModel

                function updateCalendarModel() {
                    update()
                }

                startPeriod: feed.windowStart()
                endPeriod: feed.windowEnd()
                sortOrders: [
                    SortOrder {
                        blankPolicy: SortOrder.BlanksFirst
                        detail: Detail.EventTime
                        field: EventTime.FieldStartDateTime
                        direction: Qt.AscendingOrder
                    }
                ]
                filter: (feed.calendarIds && feed.calendarIds.length > 0)
                        ? calendarCollectionFilter : null
                fetchHint: FetchHint {
                    detailTypesHint: [Detail.EventTime, Detail.DisplayLabel, Detail.Description, Detail.Guid, Detail.ItemType]
                    optimizationHints: FetchHint.NoBinaryBlobs
                }
                onModelChanged: Qt.callLater(feed.rebuild)
                manager: Platform.preferredOrganizerManager.length > 0
                         ? Platform.preferredOrganizerManager : "eds"
            }
        }
    }

    // Which day the window opens on: 0 is today (what the Event widget has
    // always shown), -1 is yesterday, 2 the day after tomorrow. The
    // « Aujourd'hui » page moves it so the user can walk back and forth; a view
    // that does not ask simply keeps today.
    //
    // What a moved window can and cannot show: the phone provider and the
    // Nextcloud cache only hold what they fetched, and a fetch has always
    // started today. So a window in the past lists what the models already
    // hold — which is honest, and is said in docs/work/page-aujourdhui rather
    // than hidden by pretending the day is empty.
    property int dayOffset: 0

    // The window: the chosen day at 00:01 (the baseline the widget has always
    // used) for `days` days. Reading `days` in the end keeps the OrganizerModel
    // binding following the setting, as it did inside the widget.
    function windowStart() {
        return AgendaMerge.dayBaseline(new Date(), feed.dayOffset)
    }

    function windowEnd() {
        return AgendaMerge.windowEnd(windowStart(), feed.days)
    }

    // Rebuilds the list from what both halves hold now.
    function rebuild() {
        var system = []
        var items = organizerModel ? organizerModel.items : []
        var count = organizerModel ? organizerModel.itemCount : 0
        for (var index = 0; index < count; index++) {
            var item = items[index]
            if (item.itemType === 505)
                continue
            var time = item.detail(Detail.EventTime)
            if (!time)
                continue
            system.push({ label: item.displayLabel, description: item.description || "",
                          start: time.startDateTime, allDay: time.allDay })
        }
        var remote = []
        if (NextcloudCalendarModel.configured)
            remote = NextcloudCalendarModel.upcoming(feed.days, feed.windowStart())
        var merged = AgendaMerge.mergeEvents(system, remote, {
            from: feed.windowStart(), days: feed.days, limit: feed.maxItems,
            filter: feed.nextcloudFilter, accounts: NextcloudCalendarModel.accounts,
            dedupe: feed.dedupe
        })
        feedModel.clear()
        for (var mergedIndex = 0; mergedIndex < merged.length; mergedIndex++)
            feedModel.append(merged[mergedIndex])
    }

    // What a pull or a double tap asks: reload the system model when there is
    // a provider, and in any case rebuild with what the models hold.
    function updateModel() {
        if (organizerModel)
            organizerModel.updateCalendarModel()
        else
            rebuild()
    }

    onCalendarIdsChanged: rebuild()
    onDaysChanged: rebuild()
    onMaxItemsChanged: rebuild()
    onNextcloudFilterChanged: rebuild()
    onDedupeChanged: rebuild()

    // The day changed (the arrows of the « Aujourd'hui » page): the list
    // has to be rebuilt, not only the phone's agenda. The Nextcloud
    // cache, on its side, is filtered when read by `windowStart()` — so
    // a day already fetched is found again without a request, and a day
    // never fetched stays missing, which is said above.
    onDayOffsetChanged: rebuild()

    // --- the Nextcloud side, shared by every agenda view --------------------
    //
    // NextcloudCalendarModel is a singleton: it holds the accounts and the
    // events every view reads (the calendar pages, this feed). It cannot see
    // Main.qml's launchermodular, so a view hands it the accounts and the saved
    // copy of the events (AgendaSnapshot.qml, shared with the calendar page).
    // Every view doing it is safe: configureAccounts does nothing when the list
    // is unchanged (NextcloudCalendarModel.qml:78), and the copy is written
    // only when the model produced a new one.
    AgendaSnapshot {
        id: snapshot
    }

    function loadAccounts() {
        var pages = []
        for (var index = 0; index < launchermodular.pageModel.count; index++) {
            var page = launchermodular.pageModel.get(index)
            if (page.name !== "NextcloudCalendar.qml")
                continue
            pages.push({
                data: launchermodular.revealSecrets(page.data || {}, "data"),
                config: (page.uid && page.uid.length > 0)
                        ? launchermodular.getPageConfig(page.uid) : ({})
            })
        }
        var stored = AgendaMerge.collectAccounts(pages, {
            globalAccountsJson: launchermodular.getNextcloudAccountsJson(),
            legacy: { url: launchermodular.settings.nextcloudUrl,
                      user: launchermodular.settings.nextcloudUser,
                      password: launchermodular.getNextcloudPassword() }
        })
        var list = AgendaMerge.expandAccounts(stored)
        // The copy comes before the accounts: configureAccounts restores the
        // events from it (NextcloudCalendarModel.configureAccounts -> restoreCache).
        NextcloudCalendarModel.cacheJson = snapshot.body()
        if (list.length > 0)
            NextcloudCalendarModel.configureAccounts(list)
        // The feed does not fetch on its own account: it claims the key the
        // calendar pages share, so that the agenda shows something even when no
        // calendar page has ever been opened. Several subscribers to this key
        // are safe: each refreshes the same shared model, which every view
        // reads (docs/ARCHITECTURE.md §8.1). A view that is not on the screen
        // claims nothing (see `active`).
        if (viewActive)
            claimKey()
    }

    function fetchEvents(finir) {
        NextcloudCalendarModel.refreshWith(finir, 60, 180)
    }

    // Whether the view that owns this feed is on the screen. Configuring the
    // shared model and claiming the key are two different things: a feed built
    // while its page is only a neighbour of the current entry (the pager
    // instantiates the neighbours, Main.qml:1829) still reads the saved copy, but
    // it must not hold the key, or the server is queried for a page nobody is
    // looking at. Measured on 29 December in the demo container: a calendar and a
    // weather subscription at startup, with the home page on screen and every
    // widget turned off. The default keeps the widget of the home page, and every
    // view that says nothing, behaving exactly as before.
    property bool viewActive: true

    onViewActiveChanged: {
        if (viewActive) {
            // loadAccounts() again rather than only the key: the accounts may
            // have been added while the view was hidden, and register() keeps
            // one entry per owner, so a second claim cannot double a refresh.
            loadAccounts()
            rebuild()
        } else
            releaseKey()
    }

    // Whether this feed holds the key right now. Handing back a key that was
    // never claimed is not a no-op in the log: unregister() prints « plus aucun
    // abonne pour <key>, cle rendue » whenever the key ends with no subscriber,
    // so a view that never claimed one would report a handback that never
    // happened (measured on 29 December in the demo container, where a feed
    // created inactive printed exactly that line at startup).
    property bool keyClaimed: false

    function claimKey() {
        keyClaimed = true
        launchermodular.dataSync.register(launchermodular.dataSync.calendarKey,
                                          feed, feed.fetchEvents,
                                          NextcloudCalendarModel.cachedAt)
    }

    function releaseKey() {
        if (!keyClaimed)
            return
        keyClaimed = false
        launchermodular.dataSync.unregister(launchermodular.dataSync.calendarKey, feed)
    }

    Component.onCompleted: {
        loadAccounts()
        rebuild()
    }

    Component.onDestruction: releaseKey()

    Connections {
        target: NextcloudCalendarModel

        onUpdated: Qt.callLater(feed.rebuild)
        onCacheJsonChanged: snapshot.persist(NextcloudCalendarModel.cacheJson,
                                             NextcloudCalendarModel.cachedAt)
    }
}
