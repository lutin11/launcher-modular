import QtQuick 2.12
import Lomiri.Components 1.3

// Scheduling of everything the launcher fetches from a server.
//
// Reading a page must never wait for the network, and a page that is opened
// twenty times a day must not ask the server twenty times: a source is updated
// on a period (settings.dataRefreshMinutes, one hour by default), on a gesture
// that asks for it, or when it has never been fetched at all. See
// docs/work/rafraichissement-periodique/.
//
// The engine lives in Main.qml rather than as a singleton because a QML
// singleton cannot see the launchermodular export, and therefore not the
// settings either (see NextcloudCalendarModel.qml:25-28). A page reaches it
// through launchermodular.dataSync.
//
// A refresh is asynchronous by contract: NetworkHelper answers through a signal
// (plugins/NetworkHelper/networkhelper.cpp:96) and every handler here ends by
// calling the "finir" callback it was given. Nothing in this file knows what a
// URL is.
QtObject {
    id: engine

    // Emitted once a source answered, successfully or not. A view connected to
    // it can rebuild itself; the state itself cannot be bound to, since a map
    // stored in a "var" property notifies no binding (AGENTS.md rule 4), so
    // reading age() or error() from an onVisibleChanged is the contract.
    signal synced(string key, bool success, string message)

    // Key names shared by more than one file, so that a page and a widget
    // cannot drift apart. A source used by a single page keeps its key to
    // itself (a folder page, a TV guide page).
    readonly property string calendarKey: "nextcloud-calendar"
    readonly property string newsKey: "rss"
    readonly property string weatherKey: "weather"

    // Keys of a source that belongs to one page (its address is in the page
    // configuration). They are built here rather than spelled out in each page
    // because the page settings write the configuration and have to ask for the
    // same key afterwards.
    //
    // A page whose uid has not arrived yet has NO key, rather than a flat one.
    // Main.qml injects pageUid after the page is created, so every page of these
    // three kinds starts empty, and a key built then was "tvguide:" - one name
    // shared by all of them, where the engine wakes the last subscriber of the
    // key, so one page would have refreshed another one's data. The periodic
    // pass observed on the device under "tvheadend:" is that key (see the note
    // in the tasks file). Returning "" makes the contract on "subscribers"
    // ("these keys carry the uid") true by construction instead of written down,
    // and register(), unregister() and now() refuse an empty key: an uid-less
    // page is simply not scheduled, which is also what its own subscribe() does
    // today.
    function foldersKey(uid) {
        return uid ? "nextcloud-folders:" + uid : ""
    }

    function tvGuideKey(uid) {
        return uid ? "tvguide:" + uid : ""
    }

    function tvHeadendKey(uid) {
        return uid ? "tvheadend:" + uid : ""
    }

    // Set by Main.qml to the launchermodular settings block. Read rather than
    // copied, so that changing the period in the settings page is taken into
    // account without a restart.
    property var settings: null

    // key -> [{ owner: <QML object>, refresh: function(finir) }]
    //
    // Several views can share one key (every calendar page plus the events
    // widget), and the first to register may be destroyed before the others:
    // the last subscriber is the one asked to refresh, and unregistering one
    // leaves the others alone.
    //
    // CONTRACT, and it is what makes waking one subscriber enough: the refresh
    // of a key has to write into state every view of that key reads, not into
    // the object that happened to be asked. Verified file by file on 27
    // December:
    //   - calendarKey  -> NextcloudCalendarModel (one model for the pages and
    //     the widget), so whichever subscriber is asked fills them all;
    //   - newsKey      -> RssModel, a "pragma Singleton"
    //     (qml/pages/rss/RssModel.qml:1), same reasoning;
    //   - weatherKey   -> the two XmlDataModels of the widget, which are NOT
    //     shared: safe only because the widget is a single Loader on the only
    //     home page (qml/pages/Home.qml:608, and PagesModal.qml:63 refuses a
    //     second home). A second weather widget, or any second view loading
    //     into its own model, would go stale silently;
    //   - foldersKey / tvGuideKey / tvHeadendKey carry the page uid, and return
    //     "" while it is missing, so they have exactly one subscriber each by
    //     construction — and none at all before the page knows who it is.
    //
    // A view that keeps its own data therefore must NOT claim the key: it
    // listens to synced(key) instead (the signal is emitted for the key, so
    // every connection to the engine hears it, not only the one that ran).
    // That is the way for an aggregating page - "today" - to follow the
    // calendar and the weather without ever being the one that fetches.
    property var subscribers: ({})
    // key -> { attempt: <ms>, success: <ms>, error: <string> }
    //
    // "attempt" drives the period, so a failure rests as long as a success:
    // retrying an unreachable server on every visit is what froze the pager.
    // "success" only tells a page how old its copy is. Not persisted: after a
    // restart the sources that keep no data of their own are stale by design,
    // and the ones that do (the calendar) hand their own timestamp over when
    // they register.
    property var state: ({})
    // Keys in registration order, so that a source never waits behind one
    // registered later.
    property var keys: []
    // Keys forced by the user while a refresh was already running, and which of
    // them were forced (a queued run keeps its "forced" flag until it starts).
    property var queued: []
    property var forced: []

    property bool busy: false
    property string running: ""
    // The key `running`, while the run going on was asked for by the user. Set
    // by start(), cleared by done(); read by activity().
    property string runningForced: ""

    // Minutes → milliseconds; 0 means "never" (manual refresh only).
    readonly property int periodMs:
        settings && settings.dataRefreshMinutes > 0
        ? settings.dataRefreshMinutes * 60000 : 0

    // One source at a time is the whole point of the engine; the gap is what
    // keeps a launch after two days offline from firing every source at once.
    property int gapMs: 5000
    property int pollMs: 30000
    // NetworkHelper gives up after 30 s (networkhelper.cpp:24). A handler that
    // never answers — a signal nobody connected — would otherwise keep every
    // other source locked for the rest of the session.
    property int watchdogMs: 40000

    // A page (or a widget) claims a key. "stamp" is the time of a fetch that
    // already happened and survived a restart, in milliseconds, or 0.
    function register(key, owner, refresh, stamp) {
        // The key first, on purpose: a page that asks for nothing by name has to
        // hear about it whether or not it brought a handler.
        if (!key) {
            // An empty key here is a page without an uid (the three builders
            // above return ""), and a page registered under no name is a page on
            // the screen that the engine cannot name. Returning quietly was
            // already reported once as "nothing happens" (27 December, see
            // now()), so this one prints whatever the debug mode.
            console.warn("DataSync: enregistrement refuse, cle vide (uid de page manquant)")
            return
        }
        if (!refresh)
            return
        var list = (subscribers[key] || []).slice()
        // The same object may register twice (a delegate recreated while its
        // data is still displayed): keep one entry per owner.
        for (var index = list.length - 1; index >= 0; index--) {
            if (list[index].owner === owner)
                list.splice(index, 1)
        }
        list.push({ owner: owner, refresh: refresh })
        engine.subscribers = withKey(engine.subscribers, key, list)

        if (engine.keys.indexOf(key) === -1)
            engine.keys = engine.keys.concat([key])
        // Which page holds which key: the field report of 27 December was a
        // page on the screen whose key the engine no longer knew, and nothing
        // said when the key had been given back. The count is printed for the
        // same reason: waking one subscriber is only safe while every view of
        // the key reads the state that refresh writes (see the contract on
        // "subscribers"), and a key gaining a second owner is where that would
        // stop being true. One line here is what a report needs to see it.
        if (DEBUG_MODE)
            console.log("DataSync: subscription " + key
                        + (list.length > 1 ? " (" + list.length + " abonnes, le dernier rafraichit)" : ""))

        // Seed the clock from a cache that outlived the session, so that a
        // launch does not become a fetch when the hour has not passed.
        if (stamp > 0 && !(key in engine.state))
            engine.state = withKey(engine.state, key,
                                   { attempt: stamp, success: stamp, error: "" })
        // A key that has never been fetched is worth a look now rather than at
        // the next tick: it is what fills a page the user just added. One that
        // was tried and failed is not: it rests for the period like a success.
        var entry = engine.state[key]
        if (!entry || !entry.attempt)
            Qt.callLater(engine.pump)
    }

    function unregister(key, owner) {
        if (!key)
            // Handing back no key is handing back nothing. Without this the call
            // below would print « plus aucun abonne pour , cle rendue » and take
            // apart the state map under the empty name.
            return
        var list = (engine.subscribers[key] || []).slice()
        var kept = []
        for (var index = 0; index < list.length; index++) {
            if (list[index].owner !== owner)
                kept.push(list[index])
        }
        var subs = withKey(engine.subscribers, key, kept)
        if (kept.length === 0) {
            if (DEBUG_MODE)
                console.log("DataSync: plus aucun abonne pour " + key + ", cle rendue")
            delete subs[key]
            var keys = engine.keys.slice()
            var position = keys.indexOf(key)
            if (position !== -1)
                keys.splice(position, 1)
            engine.keys = keys
            // What the engine knows about a source is what its subscribers
            // hold, and nothing else: with the last one gone the data goes too
            // (the news articles live in memory, a folder listing is a model on
            // the screen). Keeping the date would let the engine call fresh a
            // page that was destroyed and rebuilt empty, and it would stay
            // empty for the rest of the period - measured on the device with
            // one tour through every page. The next subscriber decides again
            // with the stamp it hands over: a source that did keep its data
            // (the calendar snapshot) is not fetched a second time, one that
            // kept nothing is.
            var states = withKey(engine.state, key, undefined)
            delete states[key]
            engine.state = states
            engine.queued = without(engine.queued, key)
            engine.forced = without(engine.forced, key)
        }
        engine.subscribers = subs
    }

    // A button, or a change the user just made: fetch now, whatever the period,
    // and whatever a local copy of the source may hold. The handler is told the
    // run is forced, so that a source with a cache of its own (the news feeds)
    // does not answer "Reload" with the copy of an hour ago.
    function now(key) {
        if (!key) {
            // Nothing can serve an ask with no name, and inventing one is what
            // put every uid-less page of a kind under "tvguide:" (see the key
            // builders). Dropping it here would though lose a request the user
            // just made — which is a desynchronisation, not a detail — so no
            // page offers this call without a key: the Reload actions check
            // syncKey. This line is the safety net under that, and it prints.
            console.warn("DataSync: rafraichissement ignore, cle vide (aucune page inscrite)")
            return
        }
        if (engine.keys.indexOf(key) === -1) {
            // Dropping the ask is the right answer (nobody is there to serve
            // it), but it used to be invisible: a configuration saved from the
            // page settings then showed nothing at all, and only the user
            // noticed (27 December). The log says which key has no subscriber.
            if (DEBUG_MODE)
                console.log("DataSync: demande ignoree, aucune page inscrite sous "
                            + key)
            return
        }
        // Asking twice for a run the user already started would list the same
        // folder twice: saving a configuration wakes the page (which asks) and
        // then says so itself. A scheduled pass is not covered by this - its
        // answer was built with the configuration of before it, so the ask
        // stays queued.
        if (engine.running === key && engine.runningForced === key) {
            if (DEBUG_MODE)
                console.log("DataSync: " + key + " deja en cours, demande de l'utilisateur")
            return
        }
        if (engine.busy) {
            if (engine.queued.indexOf(key) === -1)
                engine.queued = engine.queued.concat([key])
            engine.forced = engine.forced.concat([key])
            if (DEBUG_MODE)
                console.log("DataSync: " + key + " en file, une source a la fois")
            return
        }
        start(key, true)
    }

    // Called by a handler. "message" is what the source reported, empty on
    // success. Every exit of a handler must reach it: the watchdog covers the
    // mistake, at the price of holding the queue for watchdogMs.
    function done(key, success, message) {
        var previous = engine.state[key] || {}
        // A page destroyed while its run was going on: the answer belongs to
        // nobody, and recording it would hide the fetch the next page of the
        // same kind has to make (see unregister()).
        if (subscriber(key)) {
            engine.state = withKey(engine.state, key, {
                attempt: Date.now(),
                success: success ? Date.now() : (previous.success || 0),
                error: success ? "" : (message || "")
            })
        }
        if (key === engine.running) {
            engine.busy = false
            engine.running = ""
            engine.runningForced = ""
            watchdog.stop()
            // The next one a little later, never in the same breath.
            gapTimer.restart()
        }
        engine.synced(key, success, message || "")
    }

    // Whether a run of this key is going on or only waiting, and whether the
    // user asked for it: "none", "auto" or "forced".
    //
    // A page shows its loading indicator on "forced" and nothing else: a
    // scheduled pass that lands while the articles or a folder are already on
    // screen has nothing to announce, and spinning over content is what was
    // read as a hang on the device (news page, 27 December). Conversely a
    // button that shows nothing while its run is queued behind another source
    // looks dead (files page, same day) — which is why the waiting state counts.
    function activity(key) {
        // An empty key names no source at all. Both engine.running and
        // engine.runningForced are "" between two runs, so comparing them with
        // an empty key would answer "forced" — and a page that has no key yet
        // (its uid has not landed) would then spin on a refresh that does not
        // exist. Reached by qml/pages/NextcloudFolders.qml, which reads
        // activity(syncKey) unconditionally; measured by
        // tools/debug/datasync-key-check.sh, which is what caught it.
        if (!key)
            return "none"
        if (engine.running === key)
            return engine.runningForced === key ? "forced" : "auto"
        if (engine.queued.indexOf(key) !== -1)
            return engine.forced.indexOf(key) !== -1 ? "forced" : "auto"
        return "none"
    }

    // Milliseconds since the last successful fetch, -1 when there was none.
    function age(key) {
        var entry = engine.state[key]
        return entry && entry.success > 0 ? Date.now() - entry.success : -1
    }

    // What the last attempt reported, empty when nothing failed.
    function error(key) {
        var entry = engine.state[key]
        return entry ? (entry.error || "") : ""
    }

    // A forced refresh stays forced even if the source is not subscribed any
    // more at that moment (the page was swiped away mid-gesture): it is then
    // dropped, and the next page that claims the key finds it stale.
    function pump() {
        if (engine.busy)
            return
        while (engine.queued.length > 0) {
            var forced = engine.queued[0]
            engine.queued = engine.queued.slice(1)
            if (subscriber(forced)) {
                // The run keeps the flag it was queued with.
                var wasForced = engine.forced.indexOf(forced) !== -1
                engine.forced = engine.forced.filter(function (name) {
                    return name !== forced
                })
                start(forced, wasForced)
                return
            }
        }
        var period = engine.periodMs
        for (var index = 0; index < engine.keys.length; index++) {
            var key = engine.keys[index]
            if (!subscriber(key))
                continue
            var entry = engine.state[key] || {}
            // Never tried: worth a look now, whatever the period - a page the
            // user just added must not stay empty for an hour. A key tried and
            // failed waits for the period like a success: that is what keeps a
            // phone without network from replaying a losing request on every
            // gesture, and on every tick of the timer below.
            if (!entry.attempt) {
                start(key, false)
                return
            }
            if (period === 0)
                continue
            if (Date.now() - entry.attempt >= period) {
                start(key, false)
                return
            }
        }
    }

    // "forced" tells the handler that a local copy is not an answer: Reload
    // pressed by a user must reach the server, a scheduled pass may not.
    function start(key, forced) {
        var owner = subscriber(key)
        if (!owner)
            return
        engine.busy = true
        engine.running = key
        engine.runningForced = forced === true ? key : ""
        watchdog.restart()
        var finished = false
        var finir = function (success, message) {
            // Guards against a source answering twice (a retry timer plus the
            // original reply): only the first answer closes the run.
            if (finished)
                return
            finished = true
            engine.done(key, success === true, message || "")
        }
        try {
            // Which source is being asked, and who asked: the field report of
            // 27 December was a configuration saved with nothing happening, and
            // nothing in the log said whether the engine had seen the ask.
            if (DEBUG_MODE)
                console.log("DataSync: rafraichissement de " + key
                            + (forced === true ? " (demande de l'utilisateur)" : " (periodicite)"))
            owner.refresh(finir, forced === true)
        } catch (exception) {
            finir(false, String(exception))
        }
    }

    function subscriber(key) {
        var list = engine.subscribers[key]
        return list && list.length > 0 ? list[list.length - 1] : null
    }

    // A "var" map notifies no binding, so every change goes through a copy
    // (AGENTS.md rule 4).
    function withKey(map, key, value) {
        var copy = {}
        for (var name in map)
            copy[name] = map[name]
        copy[key] = value
        return copy
    }

    // A "var" list likewise: a copy with the key taken out.
    function without(list, key) {
        return list.filter(function (name) {
            return name !== key
        })
    }

    // QtObject has no default property, so a child Timer has to be named (measured
    // on desktop: “Cannot assign to non-existent default property”, which left the
    // whole type unavailable and every page without a scheduler).
    property Timer pumpTimer: Timer {
        id: pumpTimer

        running: true
        repeat: true
        interval: engine.pollMs
        onTriggered: engine.pump()
    }

    // Two sources behind are fetched one after the other, this long apart: a
    // launch after two days offline must not fire every request at once.
    property Timer gapTimer: Timer {
        id: gapTimer

        interval: engine.gapMs
        onTriggered: engine.pump()
    }

    // A handler that never calls back would hold every other source for the
    // rest of the session. Release it, and count the run as a failed attempt so
    // the period applies before it is tried again.
    property Timer watchdog: Timer {
        id: watchdog

        interval: engine.watchdogMs
        onTriggered: {
            if (engine.running.length === 0)
                return
            engine.done(engine.running, false,
                        i18n.tr("The server did not answer in time"))
        }
    }
}
