import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0
import "../components"
import "hifi"
import "hifi/FsApi.js" as FsApi
import "hifi/HiFiConfig.js" as HiFiConfig

// Remote control for the salon's network radios, over the Frontier Silicon
// "fsapi" HTTP interface (TechniSat DIGITRADIO 143 CD, Majority Quadriga, and
// any other device of that family). The page opens on the list of the
// configured devices and connects to none of them until a row is tapped; from
// then on it reads the device it shows, and only that one, while it stays on
// screen.
//
// Nothing about the protocol is decided here: URLs and the reading of answers
// belong to hifi/FsApi.js, the saved devices to hifi/HiFiConfig.js, and both
// are covered by the Node harness (tools/tests/hififsapi.test.mjs,
// hificonfig.test.mjs) on bytes the two real devices answered. What this file
// holds is the queue, the refresh engine, and the drawing.
//
// The two rules a reader should keep in mind, both measured on the devices on
// 30 December 2026 and written in docs/work/page-hifi/design-page-hifi.md:
//
//   * the device answers what it *did*, not what it was told — a source it
//     refuses (the TechniSat's Line in) accepts the command and stays where it
//     was, so every write is followed by a read;
//   * the volume moves without the page: the physical remote is still used in
//     the room, so a write is computed from the value just read, never from the
//     one on screen.
Item {
    id: hifi

    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    property int pageIndex: -1
    property string pageUid: ""
    property string pageName: ""

    readonly property string headerTitle: i18n.tr("Hi-Fi")
    readonly property var headerActions: {
        if (!showControls)
            return []
        return [
            { icon: "go-previous", name: i18n.tr("Back"),
              action: function() { hifi.closeControls() } },
            { icon: "reload", name: i18n.tr("Reload"), activeColor: "#E95420",
              action: function() { hifi.pollNow() } }
        ]
    }

    /* ------------------------------ the devices ------------------------------ */

    // Model of the page: see hifi/HiFiConfig.js.
    property var instances: []
    property string activeId: ""
    // false: the list of devices; true: the controls of the active one.
    property bool showControls: false
    // Set when the page config changes elsewhere (the settings page saved).
    property int configRevision: launchermodular.pageConfigRevision

    // Last known state per device id, one translated sentence each. The whole
    // map is replaced on every change: an in-place key would not rebind.
    property var stateOf: ({})

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        // Data is keyed by uid: the position of a page moves when another is
        // added or removed, its identity does not.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        if (data && typeof data === "object")
            return data
        return ({})
    }

    function reloadInstances() {
        var loaded = HiFiConfig.fromConfig(pageConfig())
        instances = loaded.instances
        activeId = loaded.activeId
        if (instances.length === 0)
            showControls = false
        // The settings page edits the same list this page reads: the shown
        // device can be gone, or its address changed. The endpoint in `base` was
        // read from the address it was discovered on, so anything else here would
        // keep commanding the device the user just corrected.
        if (showControls) {
            var inst = activeInstance()
            if (!inst)
                closeControls()
            else if (inst.host !== boundHost)
                openInstance(inst.id)
        }
    }

    function persistInstances() {
        if (pageUid.length === 0)
            return
        launchermodular.setPageConfig(pageUid, HiFiConfig.toConfig(instances, activeId))
    }

    function activeInstance() {
        return HiFiConfig.byId(instances, activeId)
    }

    // The code of the active device, "" when none was saved. Never displayed
    // and never written to a log: it only ever goes into a request to the
    // device it belongs to.
    function activePin() {
        var inst = activeInstance()
        return inst && inst.password ? String(inst.password) : ""
    }

    function deleteInstance(id) {
        var list = []
        for (var i = 0; i < instances.length; i++) {
            if (instances[i].id !== id)
                list.push(instances[i])
        }
        instances = list
        if (activeId === id) {
            activeId = list.length > 0 ? list[0].id : ""
            closeControls()
        }
        persistInstances()
    }

    function openSettingsForEdit(instanceId) {
        pageStack.push(Qt.resolvedUrl("hifi/Settings.qml"),
                       { pageIndex: hifi.pageIndex, pageName: hifi.pageName,
                         pageUid: hifi.pageUid, requestEditId: instanceId })
    }

    function openSettingsForAdd() {
        pageStack.push(Qt.resolvedUrl("hifi/Settings.qml"),
                       { pageIndex: hifi.pageIndex, pageName: hifi.pageName,
                         pageUid: hifi.pageUid, requestAdd: true })
    }

    /* --------------------------- what is known --------------------------- */

    // fsapi endpoint of the active device, learned from its /device document.
    // Empty until that document answers: no command is sent before it.
    property string base: ""
    // What the device says it is doing. Only ever written from an answer.
    property bool powered: false
    // False until a reading of the power node came back: a device that has no
    // such node must not be reported as « standby », which is a statement about
    // it rather than about what we know.
    property bool powerKnown: false
    property int steps: 0
    property int volume: 0
    property bool muted: false
    property string station: ""
    property string detail: ""
    property string sourceKey: ""
    // What `play.status` answered as text, "" when the device has not said
    // anything this cycle. Only read through FsApi.isReading: the numbers are
    // an enum no document read here names (design §1.3ter).
    property string playStatus: ""
    // [{ key, id, label, selectable }] — the device's own table, read once per
    // connection. Empty until it answers, and the source row stays hidden.
    property var sources: []
    // A caption for a reader that says it reads without saying what: « CD
    // playing » under the name the device itself gave that source, and just
    // « Playing » when it gave none. Design §1.4 forbids a hard-coded table of
    // source names — the two devices name them differently — so nothing here
    // invents « CD »; it repeats the device's own word. Empty when the status
    // is one this page has not heard playing (FsApi.isReading).
    readonly property string playingLine: {
        if (!FsApi.isReading(playStatus))
            return ""
        var label = ""
        for (var i = 0; i < sources.length; i++)
            if (String(sources[i].key) === sourceKey)
                label = sources[i].label
        return label.length > 0 ? i18n.tr("%1 playing").arg(label)
                                : i18n.tr("Playing")
    }
    // What the power key will do, in its own word: « On » when the device is
    // stopped (the press will switch it on), « Off » when it runs. Unknown
    // stays « Power »: `powered` is false until a reading says otherwise, and
    // writing « On » on that default would promise an action nobody read.
    readonly property string powerKeyLabel: !powerKnown ? i18n.tr("Power")
                                                        : (powered ? i18n.tr("Off")
                                                                   : i18n.tr("On"))
    // The device answered at least once since the controls were opened.
    property bool reachable: false
    // The device refused the code: another remedy than a cable, so another
    // message, and a way to the settings without going back through the list.
    property bool codeRefused: false
    // Consecutive unanswered reads; the refresh engine stops at the ceiling.
    property int failures: 0

    property string statusText: ""
    property bool statusIsError: false
    // A command is on its way (the label of the row that started it).
    property string pendingLabel: ""
    // Date.now() of the last answer that told us something about the device.
    // A `real`, not an `int`: a millisecond timestamp left the 32-bit range
    // twenty-five days after 1970, and a double holds the present value exactly.
    property real lastSeen: 0

    /* ------------------------------- timing ------------------------------- */

    // Cadence of the reads while the page is on screen. A starting hypothesis,
    // not a measurement: five seconds is what makes a station change started on
    // the device's own remote appear quickly, on a device that answered twenty
    // reads in a row without complaining during the probing session.
    readonly property int pollMs: 5000
    // Pause between two commands. The device's own web application spaces its
    // XHR by about that much; nothing here is sent in parallel.
    readonly property int gapMs: 300
    // A burst of volume taps or a dragged slider becomes one write, sent when
    // the hand stops: five taps mean « five steps », not five commands.
    readonly property int volumeMs: 400
    // Reads of the whole state after a command that changes it (power, source),
    // and how many of them. Measured: the power node follows in 2 to 3 seconds,
    // so a single read right after the command would show the old state.
    readonly property int followMs: 1500
    readonly property int followMax: 2
    // Reads that came back unanswered before the page gives up on the device.
    readonly property int failureMax: 2

    /* ------------------------------ the queue ------------------------------ */

    // One request at a time. NetworkHelper answers every request through one
    // global signal and tells them apart by their tag, so two requests in flight
    // would work — but these devices are a single-threaded web server, and the
    // user is better served by their last command than by a pile of them.
    //
    // A job is { url, onDone }. An empty url is a barrier: it runs nothing and
    // calls onDone when its turn comes, which is how the end of a cycle is
    // noticed without counting answers.
    property var queue: []
    property var callbacks: ({})
    property int requestCounter: 0
    property bool inFlight: false
    // Which device the transport belongs to. A request already sent cannot be
    // cancelled, and NetworkHelper answers whenever it likes: going back to the
    // list, opening another device or editing an address therefore cannot undo a
    // command on its way. Each job carries the epoch it was queued in, and an
    // answer from an older one is dropped instead of writing the wrong device's
    // state on screen.
    property int epoch: 0
    // The address the transport was bound to, so reloadInstances() notices an
    // address edited on the settings page while the controls are open.
    property string boundHost: ""

    // Volume intent, merged: either an absolute step (the slider), or a number
    // of steps (the − and + keys). -1 / 0 mean « nothing pending ».
    property int pendingStep: -1
    property int pendingDelta: 0

    // Nothing binds to `queue`: it is walked by these two functions and by
    // resetTransport(), which is why it is edited in place (a QML array would not
    // have notified a binding, and there is none to notify).
    function enqueue(url, onDone) {
        queue.push({ "url": url, "onDone": onDone })
        pump()
    }

    function pump() {
        if (inFlight || queue.length === 0)
            return
        var job = queue.shift()
        if (job.url.length === 0) {
            if (job.onDone)
                job.onDone(200, "")
            gapTimer.restart()
            return
        }
        inFlight = true
        requestCounter++
        var jobEpoch = epoch
        var tag = "hifi-" + requestCounter
        callbacks[tag] = function (status, body) {
            inFlight = false
            // The device this was asked of is no longer the one shown: keep the
            // queue moving, tell nothing of the answer.
            if (jobEpoch === epoch && job.onDone)
                job.onDone(status, body)
            gapTimer.restart()
        }
        NetworkHelper.sendRequest(tag, "GET", job.url, "", "")
    }

    // Everything in flight or queued belongs to the device that is no longer
    // shown, and so does the endpoint it was read from.
    function resetTransport() {
        queue = []
        epoch++
        pendingStep = -1
        pendingDelta = 0
        followLeft = 0
        followTimer.stop()
        volumeTimer.stop()
        boundHost = ""
        // The memories, the caps that revealed them and the state to give back
        // all belong to the device that is no longer shown. Forgetting the state
        // to restore is deliberate: writing it now would arm or disarm a device
        // the user is no longer looking at.
        memories = []
        navCaps = -1
        navStateBefore = ""
        navArmed = false
        walkEpoch++
        walkBusy = false
        padWalkSource = ""
        presetDone = false
    }

    // NetworkHelper always answers, even a dead radio: an unreachable host
    // finishes with status 0 and an empty body, and its own deadline cuts a
    // hanging request after 30 s (plugins/NetworkHelper/networkhelper.cpp:24).
    // Nothing can therefore sit in flight forever and freeze the queue.
    Timer {
        id: gapTimer
        interval: hifi.gapMs
        onTriggered: hifi.pump()
    }

    Connections {
        target: NetworkHelper
        // Qt 5.12 form: `function onRequestFinished()` connects to nothing under
        // Qt 5.12 and prints nothing either (tools/debug/connections-syntax-check.sh).
        onRequestFinished: {
            if (callbacks[tag]) {
                var callback = callbacks[tag]
                delete callbacks[tag]
                callback(status, body)
            }
        }
    }

    /* ------------------------- opening a device ------------------------- */

    function openInstance(id) {
        activeId = id
        persistInstances()
        resetTransport()
        var inst = activeInstance()
        boundHost = inst ? inst.host : ""
        base = ""
        sources = []
        steps = 0
        volume = 0
        powered = false
        powerKnown = false
        muted = false
        sourceKey = ""
        reachable = false
        codeRefused = false
        failures = 0
        lastSeen = 0
        station = ""
        detail = ""
        playStatus = ""
        showControls = true
        discover()
    }

    function closeControls() {
        showControls = false
        resetTransport()
        statusText = ""
        statusIsError = false
    }

    // The /device document, which carries the endpoint of the API. Asked first
    // because the port and the path are the device's choice, not ours.
    function discover() {
        var inst = activeInstance()
        if (!inst)
            return
        var url = FsApi.deviceUrl(inst.host)
        if (url.length === 0) {
            statusText = i18n.tr("This device has no usable address. Check its settings.")
            statusIsError = true
            return
        }
        statusText = i18n.tr("Connecting…")
        statusIsError = false
        enqueue(url, function (status, body) {
            if (status === 0) {
                sayUnreachable()
                return
            }
            // The document is served without the code, so a refusal here can
            // only mean the address answers to something else.
            base = FsApi.endpointFromDevice(body, inst.host)
            if (base.length === 0) {
                statusText = i18n.tr("That address does not serve a controllable radio.")
                statusIsError = true
                return
            }
            loadCapabilities()
            loadSources()
            pollCycle()
        })
    }

    // How many volume steps this device has. Asked once per connection: a radio
    // does not change its scale while you listen. Without it the slider stays
    // hidden — a bar with no scale would move to a volume nobody can read.
    function loadCapabilities() {
        readNode(FsApi.NODE.volumeSteps, function (value) {
            hifi.steps = FsApi.volumeLimit(value)
            hifi.showVolume(hifi.volume)
        })
        // Read with the other capabilities: whether this source has memories
        // decides whether the « Memories » key is on screen at all.
        readNavCaps()
    }

    /* ------------------------------ the reads ------------------------------ */

    // One read of one node. `apply` receives the value the device gave, or null
    // when it answered that it has no such node; `done` runs whichever way it
    // went, so a cycle never stops half way.
    //
    // What counts as a failure is the transport, not the answer: a device that
    // replies « I have no such node », or « that node is blocked », is alive, and
    // stopping the refresh engine on it would be wrong. Only status 0 (no
    // answer) and a non-200 that is not a refused code are counted.
    function readNode(node, apply, done) {
        var inst = activeInstance()
        if (!inst || base.length === 0) {
            if (done)
                done()
            return
        }
        enqueue(FsApi.readUrl(base, node, activePin()), function (status, body) {
            if (FsApi.isAuthFailure(status)) {
                hifi.codeRefused = true
                hifi.sayCodeRefused()
            } else if (status !== 200) {
                hifi.noteFailure()
            } else {
                var answer = FsApi.parse(body)
                if (answer.status.length === 0) {
                    // 200 with no <status> is not this API talking (measured:
                    // these firmwares answer 200 with an HTML error page when a
                    // request is malformed). Counting it as a success would let
                    // a proxy masquerading as the radio keep the engine running.
                    hifi.noteFailure()
                } else {
                    hifi.noteSuccess()
                    if (apply)
                        apply(answer.ok ? answer.value : null)
                }
            }
            if (done)
                done()
        })
    }

    // The seven scalaires of a cycle, then the arm of the next one. A node the
    // device does not have answers once and simply stays empty.
    function pollCycle() {
        if (base.length === 0)
            return
        readNode(FsApi.NODE.power, function (value) {
            if (value === null)
                return
            hifi.powerKnown = true
            hifi.powered = value === "1"
        })
        readNode(FsApi.NODE.mode, function (value) { hifi.sourceKey = value === null ? "" : String(value) })
        // A node that came back empty leaves the last reading where it is:
        // showing 0 for a radio at 20 would invite a write of 0. Held back while
        // the hand is on the slider, which is the one moment the number on screen
        // is not the device's.
        readNode(FsApi.NODE.volume, function (value) {
            if (value !== null && !hifi.volumeHeld)
                hifi.showVolume(parseInt(value, 10))
        })
        readNode(FsApi.NODE.mute, function (value) { hifi.muted = value === "1" })
        // The one node that answers about the reader itself. Measured on 31
        // December: `play.info.name` stayed empty on the Majority while a CD
        // was audibly playing, so the name cannot say whether anything reads —
        // this does (value 2 heard playing on both devices, design §1.3ter).
        readNode(FsApi.NODE.playStatus, function (value) { hifi.playStatus = value === null ? "" : String(value) })
        readNode(FsApi.NODE.station, function (value) { hifi.station = value === null ? "" : FsApi.trimDeviceText(value) })
        readNode(FsApi.NODE.detail, function (value) {
            hifi.detail = value === null ? "" : FsApi.trimDeviceText(value)
        }, function () {
            // Done whatever this last reading did: the row of the list is
            // refreshed and the next cycle armed, so a device that stopped
            // answering in the middle of a cycle still counts as one failure
            // and stops the engine rather than stalling it.
            hifi.refreshRowState()
            hifi.noteCycleEnd()
        })
    }

    // The button, and the moment the user asks « now »: the counter of failures
    // starts over, since that is what the retry is for.
    function pollNow() {
        failures = 0
        if (base.length === 0) {
            discover()
            return
        }
        loadSources()
        // Reload asks the caps and the memories again as well: a memory stored
        // on the radio's own panel since the page opened is only seen by a new
        // walk (31 December: « le pavé n'actualise pas toujours bien les
        // informations de mémoire »).
        readNavCaps()
        if (padArmWanted || navCaps < 0)
            watchMemories(true)
        pollCycle()
    }

    // The table of sources, read to its end. Asked once per connection and on
    // « Reload »: a radio does not change the inputs it has while you listen.
    // Pages are asked with the key of the last item kept, which is what these
    // firmwares expect (measured, see hifi/FsApi.js).
    property string listKey: FsApi.LIST_START_KEY
    property var listKeep: []

    function loadSources() {
        if (base.length === 0)
            return
        listKey = FsApi.LIST_START_KEY
        listKeep = []
        readSourcePage()
    }

    function readSourcePage() {
        enqueue(FsApi.listUrl(base, FsApi.NODE.modes, activePin(), listKey, 16),
                function (status, body) {
            if (status !== 200) {
                // No table today: the source row stays hidden rather than
                // offering a list invented by the page.
                if (status !== 0)
                    hifi.noteFailure()
                else
                    sayUnreachable()
                return
            }
            var page = FsApi.parseList(body)
            var kept = listKeep.slice()
            for (var i = 0; i < page.items.length; i++)
                kept.push(page.items[i])
            listKeep = kept
            sources = FsApi.sources(kept)
            if (!page.end && page.items.length > 0) {
                listKey = FsApi.nextKey(page.items)
                readSourcePage()
            }
        })
    }

    /* ------------------------------ the memories ------------------------------ */

    // The memories of the source the device is on. They are the user's own, so
    // nothing here is numbered by the page: the device lists them, the page
    // shows the names it gave them, and the key it listed them under is what
    // selects one (measured 31 December, see FsApi.presets).
    //
    // Reading them needs a write first: nav.presets answers FS_NODE_BLOCKED
    // while nav.state is 0, and both devices of the maintainer were at 0. The
    // page therefore arms the navigation, exactly as the maker's own page does,
    // and gives the value back when it stops looking. It is the only write the
    // page makes that is not a command the user asked for, so it is scoped to
    // the moment the pad is worth reading and undone, and the page never
    // rewrites a memory.
    property var memories: []
    property int navCaps: -1
    property string navStateBefore: ""
    // Is the device armed for this page (nav.state written to 1)? The pad itself
    // is no longer something one opens: the maintainer asked on 31 December for
    // the « Memories » key to go and the keypad to be shown always, greyed where
    // the source holds no memories. What stays switchable is therefore only the
    // arming, which is a write.
    property bool navArmed: false
    property string presetKey: FsApi.LIST_START_KEY
    // The source the visible table was read for. A page of the table that comes
    // back after the user changed source answers a question nobody is asking
    // any more, and its names would be painted onto the keys of another source
    // (the same class of trap as a closed sheet: the answer is late, not wrong).
    property string padWalkSource: ""
    // Has the device answered once? Until then the pad is empty because it is
    // reading, and « no memory here » would be a claim it has no right to make
    // yet.
    property bool presetDone: false
    // One walk (nav.state read, arming, then pages) at a time. `walkEpoch`
    // moves every time a walk starts or is abandoned; an answer of an older
    // walk is dropped instead of appending a second copy of the table to
    // `memories` or arming the device for a question nobody is asking any more.
    property int walkEpoch: 0
    property bool walkBusy: false

    // The pad is armed only while the page is worth asking about at all: the
    // same window as the refresh engine (`visible`, a device that answers
    // nothing, a refused code), never wider. `nav.caps` decides whether the
    // source has memories; a caps the device never named (-1) is not a reason to
    // refuse, because the maintainer's rule on 31 December is to leave the keys
    // live on a doubt rather than grey them on a guess.
    readonly property bool padArmWanted: pollAllowed
                                         && (navCaps < 0 || FsApi.modeHasPresets(navCaps))

    onPadArmWantedChanged: {
        if (padArmWanted)
            watchMemories()
        else
            forgetMemories()
    }

    // The table belongs to the source, not to the device (measured: `nav.caps`
    // is 7 on one source and 3 on another). Changing source therefore refills
    // the keys, and the caps are read again for the new source: the radio can
    // change source on its own panel, and the bit read for the previous source
    // would keep the pad grey on a source that has memories (reported on
    // 31 December: « le pavé n'actualise pas toujours bien les informations de
    // mémoire ») or armed on one that has none.
    onSourceKeyChanged: {
        if (base.length === 0)
            return
        navCaps = -1
        readNavCaps()
        if (padArmWanted)
            watchMemories()
    }

    /* The keypad of memories, laid out as a remote control: three columns, four
       rows —

           1   2   3
           4   5   6
           7   8   9
         Mute  10  Power

       and the point of a keypad is that a number plays a memory, so the ten
       keys are the device's own positions: key N carries the device's key N-1,
       which is what both posts were measured with and what the maker's page
       writes. A position the device left nameless stays a key and stays dark,
       like the empty memory of a radio (measured: the Majority had named 9 of
       its 40 slots, the TechniSat 2 of 30).

       Each key is drawn as its own bordered rectangle carrying the number and
       the name the device gave the position (request of 31 December: the name
       sits inside the key, and the whole rectangle is its touch zone). */
    readonly property var pad: FsApi.padTable(memories, FsApi.PAD_KEYS)

    // The twelve cells, in the order a Grid lays them out. The last row is not
    // memories: it is the mute key and the power key of the controls view, here
    // because that is where a remote carries them.
    readonly property var padCells: {
        var cells = []
        for (var i = 0; i < FsApi.PAD_KEYS - 1; i++)
            cells.push({ "kind": "memory", "key": pad.slots[i].key,
                         "text": String(pad.slots[i].position),
                         "name": pad.slots[i].name, "icon": "" })
        cells.push({ "kind": "mute", "key": "", "text": "", "name": "",
                     "icon": "audio-volume-muted" })
        cells.push({ "kind": "memory", "key": pad.slots[FsApi.PAD_KEYS - 1].key,
                     "text": String(FsApi.PAD_KEYS),
                     "name": pad.slots[FsApi.PAD_KEYS - 1].name, "icon": "" })
        cells.push({ "kind": "power", "key": "", "text": "", "name": "",
                     "icon": "system-shutdown" })
        return cells
    }

    // What ten keys cannot reach. Measured empty on both posts; the row exists
    // so that a device with more memories is not silently cut.
    readonly property var padBeyond: pad.beyond

    /* Une touche du pave. Aucune ne le ferme : sur une telecommande un appui ne
       change pas d'ecran, et l'utilisateur doit comparer ce que la radio annonce
       avec les touches qui restent sous ses yeux. */
    function pressPad(cell) {
        if (cell.kind === "mute")
            toggleMute()
        else if (cell.kind === "power")
            setPower(!powered)
        else
            chooseMemory(cell.key)
    }

    // Whether the source the device is on has memories. Read with the other
    // capabilities and after every source change, because it is a property of
    // the source, not of the device.
    function readNavCaps() {
        readNode(FsApi.NODE.navCaps, function (value) {
            var count = parseInt(value, 10)
            hifi.navCaps = isNaN(count) ? -1 : count
        })
    }

    // Reads the table of the source the pad is showing. Called when the page
    // becomes worth asking about and again when the source changes; there is no
    // key for it any more.
    function watchMemories(force) {
        // One walk at a time for a source: starting a second one would only
        // double the traffic and let two answers write the same keys. `force`
        // is the Reload key — the table may have changed on the radio itself.
        if (!force && walkBusy && padWalkSource === sourceKey)
            return
        walkEpoch++
        var myEpoch = walkEpoch
        walkBusy = true
        padWalkSource = sourceKey
        memories = []
        presetKey = FsApi.LIST_START_KEY
        presetDone = false
        // The keys appear at once, greyed: arming and reading the pages take a
        // round trip, and a pad that shows nothing for a second reads as broken.
        //
        // What the device is armed to, kept to be given back when the page stops
        // looking. Read first, never assumed: a device already armed needs no
        // write at all, and writing 1 to it would leave a change to undo. A
        // value read of an earlier arming is kept: the device is armed by this
        // page and still owes its previous value back.
        readNode(FsApi.NODE.navState, function (value) {
            if (myEpoch !== hifi.walkEpoch)
                return
            var state = value === null ? "" : String(value)
            if (state === "1") {
                if (hifi.navStateBefore.length === 0)
                    hifi.navStateBefore = "1"
                hifi.navArmed = true
                hifi.readPresetPage(myEpoch)
                return
            }
            hifi.navStateBefore = state
            hifi.navArmed = false
            hifi.armNavigation(myEpoch)
        })
    }

    function armNavigation(myEpoch) {
        // Armed only once the device accepted it: a refusal must not leave the
        // page believing it holds something to undo.
        writeNode(FsApi.NODE.navState, 1, i18n.tr("Memories"), function () {
            if (myEpoch !== hifi.walkEpoch)
                return
            hifi.navArmed = true
            hifi.readPresetPage(myEpoch)
        })
    }

    // One page of memories. The device stops where it was asked to and sends no
    // <listend/> before the real end (measured), so a page full of items means
    // « ask the next one » and only a short page or FS_LIST_END closes the walk.
    function readPresetPage(myEpoch) {
        enqueue(FsApi.listUrl(base, FsApi.NODE.presets, activePin(), presetKey, 16),
                function (status, body) {
            if (status !== 200) {
                if (status !== 0)
                    hifi.noteFailure()
                else
                    sayUnreachable()
                return
            }
            // The page stopped looking, another walk replaced this one, or the
            // source changed while this page was on its way: its names belong to
            // keys that are no longer the ones on screen, and walking on would
            // only keep a device armed for a question nobody is asking.
            if (myEpoch !== hifi.walkEpoch
                    || hifi.sourceKey !== hifi.padWalkSource)
                return
            var page = FsApi.parseList(body)
            if (!page.ok) {
                // Blocked, or nothing memorised on this source: the pad says
                // it has none. It never offers keys the device did not name.
                hifi.memories = []
                hifi.presetDone = true
                hifi.walkBusy = false
                return
            }
            var rows = hifi.memories.slice()
            var fresh = FsApi.presets(page.items)
            for (var i = 0; i < fresh.length; i++)
                rows.push(fresh[i])
            hifi.memories = rows
            if (!page.end && page.items.length > 0) {
                presetKey = FsApi.nextKey(page.items)
                readPresetPage(myEpoch)
            } else {
                // A short page is the end on these firmwares: they send no
                // <listend/> when they stop at maxItems (measured).
                hifi.presetDone = true
                hifi.walkBusy = false
            }
        })
    }

    function chooseMemory(key) {
        writeNode(FsApi.NODE.selectPreset, key, i18n.tr("Selecting memory…"), function () {
            // What the radio is playing is the only proof that took. The device
            // needs a moment to tune, so this is the same follow-up a source
            // change uses rather than one immediate read.
            hifi.followUp()
        })
    }

    // The rows of the sheet of sources. The memories are not rows: they are the
    // keypad above, where a number is the whole point. The mark on a row always
    // comes from what the device answers, never from a guess.
    readonly property var chooserRows: {
        var rows = []
        for (var j = 0; j < sources.length; j++)
            rows.push({ "key": sources[j].key, "label": sources[j].label,
                        "selectable": sources[j].selectable,
                        "active": sources[j].key === sourceKey })
        return rows
    }

    readonly property string chooserTitle: i18n.tr("Source")

    // The page stopped looking at the pad: give back the navigation state found
    // before arming it. An unreadable value means nothing was armed, so nothing
    // is written back, and a value already at 1 is left alone — the device was
    // armed by someone else and owes us nothing.
    //
    // One caller (`padArmWanted` going false). `resetTransport` deliberately does
    // NOT come through here: handing an armment back to a device the user is no
    // longer looking at would be a write nobody asked for, so that path drops the
    // state without writing.
    function forgetMemories() {
        // Any walk on its way is abandoned first: its answers belong to a question
        // the page no longer asks (`walkEpoch`), and its late pages must not
        // repaint keys the page has just put out.
        walkEpoch++
        walkBusy = false
        padWalkSource = ""
        memories = []
        presetDone = false
        var before = navStateBefore
        navStateBefore = ""
        if (!navArmed)
            return
        navArmed = false
        if (before.length > 0 && before !== "1")
            writeNode(FsApi.NODE.navState, before, i18n.tr("Memories"), null)
    }

    /* ----------------------------- the commands ----------------------------- */

    // One write, then what the device says it became. `label` names the command
    // on the status line, `after` reads the node back.
    function writeNode(node, value, label, after) {
        if (base.length === 0)
            return
        pendingLabel = label
        enqueue(FsApi.writeUrl(base, node, activePin(), value), function (status, body) {
            hifi.pendingLabel = ""
            if (FsApi.isAuthFailure(status)) {
                hifi.codeRefused = true
                hifi.sayCodeRefused()
                return
            }
            if (status !== 200) {
                sayUnreachable()
                return
            }
            var answer = FsApi.parse(body)
            if (!answer.ok) {
                // The device refused, in words of its own status. Measured: a
                // refusal arrives as HTTP 200 with the refusal in the body, so
                // this branch is the only place a refusal can be seen.
                statusText = i18n.tr("The device refused this command.")
                statusIsError = true
                return
            }
            hifi.noteSuccess()
            if (after)
                after()
        })
    }

    function setPower(on) {
        writeNode(FsApi.NODE.power, on ? 1 : 0,
                  on ? i18n.tr("Switching on…") : i18n.tr("Switching off…"),
                  function () { hifi.followUp() })
    }

    function toggleMute() {
        writeNode(FsApi.NODE.mute, hifi.muted ? 0 : 1, i18n.tr("Mute…"),
                  function () {
            readNode(FsApi.NODE.mute, function (value) { hifi.muted = value === "1" })
        })
    }

    // The reduced transport bar of point 6: two values, nothing else. Measured
    // on the Majority on 31 December (design §1.3ter): 2 stops, 1 resumes, and
    // 0 and 5 to 9 are refused, so no skip key has anything to send.
    function sendTransport(value) {
        writeNode(FsApi.NODE.playControl, value,
                  value === FsApi.TRANSPORT_STOP ? i18n.tr("Stopping…")
                                                 : i18n.tr("Playing…"),
                  function () { hifi.followUp() })
    }

    // A source is asked for, then read back. The read-back is not a detail: on
    // the TechniSat, « Line in » is listed as selectable and refuses — the
    // device answers the write and stays on the source it was on.
    function chooseSource(key) {
        var wanted = sourceLabel(key)
        writeNode(FsApi.NODE.mode, key, i18n.tr("Switching source…"), function () {
            readNode(FsApi.NODE.mode, function (value) {
                var now = value === null ? "" : String(value)
                hifi.sourceKey = now
                if (now !== String(key))
                    statusText = wanted.length > 0
                                 ? i18n.tr("The device stayed on %1.").arg(hifi.sourceLabel(now))
                                 : i18n.tr("The device did not change source.")
                statusIsError = false
                // A source of these radios is also the answer to « does it have
                // memories », so the bit is read again with it (measured: caps
                // belongs to the mode, 7 on one source, 3 on another). The
                // assignment of sourceKey above already goes through
                // onSourceKeyChanged, which reads the caps too.
                hifi.followUp()
            })
        })
    }

    // Two more reads, for a command whose effect takes a couple of seconds
    // (power, a source change). Not a poll: it stops by itself.
    property int followLeft: 0
    Timer {
        id: followTimer
        interval: hifi.followMs
        onTriggered: {
            hifi.pollCycle()
            hifi.followLeft = hifi.followLeft - 1
            if (hifi.followLeft > 0)
                followTimer.restart()
        }
    }

    function followUp() {
        followLeft = followMax
        followTimer.restart()
    }

    /* -------------------------------- volume -------------------------------- */

    // The slider is pushed to, never bound: a binding would be broken by the
    // first drag, and the other way round a state read would move a slider the
    // user is holding. `applying` keeps the push from being taken for a gesture.
    function showVolume(value) {
        var step = FsApi.clampVolume(value, hifi.steps)
        hifi.volume = step
        volumeSlider.applying = true
        volumeSlider.value = FsApi.percentFromVolume(step, hifi.steps)
        volumeSlider.applying = false
    }

    // While the hand is on the slider, or an intent has not been written yet,
    // the number on screen is the user's, not the device's: a cycle that read
    // the volume in that moment would move the handle under the finger. The read
    // that follows our own write settles it, and the next cycle corrects a write
    // the device never accepted.
    readonly property bool volumeHeld: volumeSlider.dragging || pendingStep >= 0
                                       || pendingDelta !== 0

    function setVolumePercent(percent) {
        var step = FsApi.volumeFromPercent(percent, hifi.steps)
        hifi.volume = step
        pendingStep = step
        volumeTimer.restart()
    }

    // − and + (asked back on both sides of the slider on 31 December): they
    // accumulate while the device has not answered, and the write that goes
    // out is computed from the value just read. Reading first is what keeps the
    // page from overwriting a setting made on the device's remote one second
    // earlier (measured: the volume moved between two reads during the probing
    // session). Kept from the first version of this page, where those two keys
    // were on the sides already.
    function nudgeVolume(delta) {
        pendingDelta += delta
        volumeTimer.restart()
    }

    Timer {
        id: volumeTimer
        interval: hifi.volumeMs
        onTriggered: hifi.flushVolume()
    }

    function flushVolume() {
        if (pendingStep >= 0) {
            var wanted = pendingStep
            pendingStep = -1
            writeVolume(wanted)
            return
        }
        if (pendingDelta === 0)
            return
        var delta = pendingDelta
        pendingDelta = 0
        readNode(FsApi.NODE.volume, function (value) {
            var read = value === null ? hifi.volume : parseInt(value, 10)
            if (isNaN(read))
                read = hifi.volume
            hifi.writeVolume(FsApi.clampVolume(read + delta, hifi.steps))
        })
    }

    function writeVolume(step) {
        writeNode(FsApi.NODE.volume, step, i18n.tr("Setting volume…"), function () {
            readNode(FsApi.NODE.volume, function (value) {
                // A drag started since the write went out outranks the answer
                // of a command the user has already left behind.
                if (hifi.volumeHeld)
                    return
                hifi.showVolume(value === null ? hifi.volume : parseInt(value, 10))
            })
        })
    }

    /* --------------------------- what the page says --------------------------- */

    function sourceLabel(key) {
        for (var i = 0; i < sources.length; i++) {
            if (sources[i].key === String(key))
                return sources[i].label
        }
        return ""
    }

    function noteSuccess() {
        failures = 0
        reachable = true
        codeRefused = false
        lastSeen = Date.now()
        // The maintainer asked on 31 December for « Connected » or « Disconnected »
        // instead of the « Connecting… » that never left the screen. It was written
        // when the first request went out (discover) and **nothing ever replaced it
        // on a success**: only the error branches set a sentence. This is the one
        // place the page knows a read succeeded, so this is the one place « Connected
        // is written — and the same wording the Kodi page already uses, so the
        // translation exists.
        statusText = i18n.tr("Connected")
        statusIsError = false
    }

    function noteFailure() {
        failures++
        if (failures >= failureMax)
            reachable = false
    }

    // End of one cycle: the next one is armed only while the page is worth
    // asking. Arming at the end of a cycle, rather than on a fixed repeat, is
    // what keeps a slow device from piling cycles up behind itself.
    function noteCycleEnd() {
        // While a follow-up is running it is the one that reads: arming the
        // poll timer too would double the traffic for a few seconds.
        if (followLeft === 0 && pollAllowed)
            pollTimer.restart()
    }

    // The refresh engine runs for the device whose view is shown, on the page
    // that is on screen. `visible` is exactly that: the pager keeps its
    // neighbouring pages alive but outside the viewport, and the same rule was
    // proved by a device journal on 29 December for Clock and TvHeadend
    // (docs/work/refacto-qualite/tasks-refacto-qualite.md:512-533).
    readonly property bool pollAllowed: visible && showControls
                                        && base.length > 0 && !codeRefused
                                        && failures < failureMax

    onPollAllowedChanged: {
        if (!pollAllowed)
            pollTimer.stop()
        else
            pollTimer.restart()
    }

    Timer {
        id: pollTimer
        interval: hifi.pollMs
        // Not a repeat: the cycle re-arms itself when it is over (noteCycleEnd).
        onTriggered: hifi.pollCycle()
    }

    function sayUnreachable() {
        reachable = false
        // « Déconnecté » (maintainer, 31 December). The moment the last reading
        // settles is already said by the « Read at » line under the controls, so
        // this line carries the state and nothing else.
        statusText = i18n.tr("Disconnected")
        statusIsError = true
    }

    function sayCodeRefused() {
        statusText = i18n.tr("The device refused this code.")
        statusIsError = true
    }

    // One line for the row of a device, built from what was last read. Built
    // here and handed over as text: the row does not know the protocol.
    function refreshRowState() {
        var inst = activeInstance()
        if (!inst)
            return
        var parts = []
        if (!reachable && lastSeen === 0)
            parts.push(i18n.tr("Unreachable"))
        else if (!reachable)
            parts.push(i18n.tr("Last seen at %1").arg(Qt.formatTime(new Date(lastSeen), "HH:mm")))
        else {
            if (powerKnown && !powered)
                parts.push(i18n.tr("Off"))
            if (sourceKey.length > 0)
                parts.push(sourceLabel(sourceKey))
            if (station.length > 0)
                parts.push(station)
            if (muted)
                parts.push(i18n.tr("Muted"))
        }
        var map = {}
        for (var key in stateOf)
            map[key] = stateOf[key]
        map[inst.id] = parts.filter(function (part) { return part.length > 0 }).join(" · ")
        stateOf = map
    }

    /* --------------------------------- drawing --------------------------------- */

    Label {
        id: statusLabel
        anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: units.gu(4)
        verticalAlignment: Text.AlignVCenter
        text: hifi.pendingLabel.length > 0 ? hifi.pendingLabel : hifi.statusText
        color: hifi.statusIsError ? "#E95420" : "#AEA79F"
        // Wrap instead of cutting: the sentences telling the user what to fix
        // are longer than the phone width.
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    /* ---------------------------- the list of devices ---------------------------- */

    Item {
        id: listArea
        anchors {
            top: statusLabel.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: !hifi.showControls

        Flickable {
            id: listFlick
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                bottom: addButton.top
                margins: units.gu(2)
            }
            contentHeight: listColumn.height
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Column {
                id: listColumn
                width: parent.width
                spacing: units.gu(1.5)

                Label {
                    width: parent.width
                    visible: hifi.instances.length > 0
                    color: launchermodular.settings.textColor
                    text: i18n.tr("Choose which device to control:")
                }

                InstanceList {
                    width: parent.width
                    instances: hifi.instances
                    activeId: hifi.activeId
                    unnamedLabel: i18n.tr("Radio")
                    stateOf: hifi.stateOf
                    onActivated: hifi.openInstance(instanceId)
                    onEditRequested: hifi.openSettingsForEdit(instanceId)
                    onRemoveRequested: {
                        hifi.pendingDeleteId = instanceId
                        PopupUtils.open(deleteInstanceDialog)
                    }
                }
            }
        }

        EmptyStateMessage {
            visible: hifi.instances.length === 0
            text: i18n.tr("No radio configured yet. Add one to control it from this page.")
        }

        Button {
            id: addButton
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
                margins: units.gu(2)
            }
            text: i18n.tr("+ Add a device")
            color: "#E95420"
            onClicked: hifi.openSettingsForAdd()
        }
    }

    property string pendingDeleteId: ""
    Component {
        id: deleteInstanceDialog
        Dialog {
            id: deleteInstanceDialogue
            title: i18n.tr("Delete device")
            text: {
                var inst = HiFiConfig.byId(hifi.instances, hifi.pendingDeleteId)
                return inst && inst.name.length > 0
                       ? i18n.tr("Remove %1?").arg(inst.name)
                       : i18n.tr("Remove this device?")
            }

            // Buttons wrapped in an Item: the Dialog's implicit Column refuses
            // anchored children, which broke their hit-testing (Kodi page).
            Item {
                width: parent.width
                height: units.gu(4)

                Button {
                    anchors.left: parent.left
                    height: units.gu(4)
                    width: (parent.width / 2) - units.gu(2)
                    text: i18n.tr("Delete")
                    color: Theme.palette.normal.negative
                    onClicked: {
                        hifi.deleteInstance(hifi.pendingDeleteId)
                        hifi.pendingDeleteId = ""
                        PopupUtils.close(deleteInstanceDialogue)
                    }
                }
                Button {
                    anchors.right: parent.right
                    height: units.gu(4)
                    width: (parent.width / 2) - units.gu(2)
                    text: i18n.tr("Cancel")
                    onClicked: {
                        hifi.pendingDeleteId = ""
                        PopupUtils.close(deleteInstanceDialogue)
                    }
                }
            }
        }
    }

    /* ------------------------------- the controls ------------------------------- */

    Flickable {
        anchors {
            top: statusLabel.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            margins: units.gu(2)
        }
        visible: hifi.showControls
        contentHeight: controls.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: controls
            width: parent.width
            spacing: units.gu(2)

            /* ------------------------- what is playing ------------------------- */

            Rectangle {
                id: nowBox
                width: parent.width
                radius: units.gu(0.6)
                color: "#1A1A1A"
                border.width: units.dp(1)
                border.color: "#33FFFFFF"
                // A Rectangle is not sized by its children; the Column inside is
                // therefore placed by x/y (anchoring it with `fill` would make
                // the height depend on itself — same trap as the Kodi page).
                height: nowBoxContent.height + 2 * units.gu(1)

                Column {
                    id: nowBoxContent
                    x: units.gu(1)
                    y: units.gu(1)
                    width: parent.width - 2 * units.gu(1)
                    spacing: units.gu(0.5)

                    Label {
                        width: parent.width
                        // The station's own text when the device publishes one.
                        // When it publishes none — measured on 31 December: the
                        // Majority publishes nothing on its CD while a disc is
                        // audibly playing — the caption comes from `play.status`,
                        // the only node that answered about the reader. The old
                        // fixed « Nothing is playing » was reported false from a
                        // phone on 31 December with a CD reading, and a page may
                        // not assert what no measurement supports: with a status
                        // the page does not know, this line stays empty rather
                        // than claiming (design §1.3ter).
                        text: hifi.station.length > 0 ? hifi.station : hifi.playingLine
                        color: launchermodular.settings.textColor
                        font.bold: true
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Label {
                        width: parent.width
                        visible: hifi.detail.length > 0
                        text: hifi.detail
                        color: "#AEA79F"
                        font.pixelSize: units.gu(1.4)
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        width: parent.width
                        // The device is asleep: that is its normal state in this
                        // house (measured twice on 30 December, with no sleep
                        // timer set), so it is said, and the Marche/arrêt key of
                        // the pad below is what answers it.
                        visible: hifi.reachable && hifi.powerKnown && !hifi.powered
                        text: i18n.tr("Standby")
                        color: "#AEA79F"
                        font.italic: true
                    }
                }
            }

            /* La ligne Marche/arrêt et Muet a été ôtée le 31 décembre sur demande du
               mainteneur : le pavé en porte les deux touches, et une commande deux fois
               à l'écran est deux fois à comprendre. Rien n'est perdu — les deux
               fonctions sont les mêmes, `pressPad` les appelle. */

            /* ------------------------------- volume ------------------------------- */

            // The slider only exists once the device has said how many steps it
            // has: a bar without a scale would move to a volume nobody can read.
            //
            // Présentation reprise de la page Kodi à la demande du mainteneur
            // (31 décembre) : une pastille d'icône, la barre, le nombre. Les touches
            // « - » et « + » ont été ôtées puis redemandées le 31 décembre de chaque
            // côté du curseur, pour décrémenter et incrémenter d'un pas. Le code de
            // la barre est celui de Kodi, y compris les raisons (voir les
            // commentaires en face, qml/pages/Kodi.qml).
            Row {
                width: parent.width
                spacing: units.gu(1)
                visible: hifi.steps > 0

                // Pastille du muet, comme sur Kodi : le contour et le fond prennent
                // la couleur d'alerte quand le son est coupé, ce qui se lit de loin.
                Rectangle {
                    width: units.gu(6)
                    height: units.gu(6)
                    radius: units.gu(0.6)
                    color: hifi.muted ? "#26E95420" : "#1A1A1A"
                    border.width: units.dp(1)
                    border.color: hifi.muted ? "#E95420" : "#33FFFFFF"

                    Icon {
                        anchors.centerIn: parent
                        width: units.gu(2.5)
                        height: width
                        name: hifi.muted ? "audio-volume-muted" : "audio-volume-high"
                        color: launchermodular.settings.textColor
                        Accessible.name: i18n.tr("Mute")
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: units.gu(-1)
                        onClicked: hifi.toggleMute()
                    }
                    // Keyboard: Enter toggles mute.
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n.tr("Mute")
                    Keys.onReturnPressed: hifi.toggleMute()
                    Keys.onSpacePressed: hifi.toggleMute()
                    FocusFrame { target: parent; radiusGu: 0.6 }
                }

                // Le signe « - » à gauche du curseur : un pas de moins, cumulé
                // tant que l'appareil n'a pas répondu (nudgeVolume, HEAD).
                Button {
                    width: units.gu(6)
                    height: units.gu(6)
                    text: "-"
                    enabled: hifi.reachable && !hifi.codeRefused
                    Accessible.name: i18n.tr("Volume down")
                    onClicked: hifi.nudgeVolume(-1)
                }

                // Same custom slider as the Kodi page: Lomiri's Slider keeps its
                // InfoCard bubble when the pager steals the release, and a drag
                // started on it can be captured by the page swipe (BUGS n°17).
                Item {
                    id: volumeSlider
                    // Five items in this Row, so four gaps: the mute key of gu(6),
                    // the « - » key of gu(6), this slider, the « + » key of gu(6),
                    // and a label of gu(5).
                    width: parent.width - 3 * units.gu(6) - units.gu(5) - 4 * units.gu(1)
                    height: units.gu(6)
                    anchors.verticalCenter: parent.verticalCenter

                    property int value: 0
                    // True only while the page pushes a read into the slider, so
                    // a state update is not sent back to the device as a gesture.
                    property bool applying: false
                    // True while a finger holds the slider, so no reading of the
                    // device moves it (see volumeHeld).
                    property bool dragging: false

                    onValueChanged: {
                        if (!applying)
                            hifi.setVolumePercent(value)
                    }

                    readonly property real handleRadius: units.gu(1.25)
                    readonly property real travel: Math.max(1, width - 2 * handleRadius)
                    readonly property real handleX: handleRadius + (value / 100) * travel

                    function valueFromX(x) {
                        return Math.round(Math.max(0, Math.min(1, (x - handleRadius) / travel)) * 100)
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: units.gu(0.5)
                        radius: height / 2
                        color: "#33FFFFFF"
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 0
                        width: volumeSlider.handleX
                        height: units.gu(0.5)
                        radius: height / 2
                        color: "#AEA79F"
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: volumeSlider.handleX - volumeSlider.handleRadius
                        width: 2 * volumeSlider.handleRadius
                        height: width
                        radius: width / 2
                        color: "#AEA79F"
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: units.gu(-0.5)
                        onPressed: {
                            launchermodular.pagerSwipeLocked = true
                            volumeSlider.dragging = true
                            volumeSlider.value = volumeSlider.valueFromX(mouse.x)
                        }
                        onPositionChanged: volumeSlider.value = volumeSlider.valueFromX(mouse.x)
                        onReleased: {
                            volumeSlider.dragging = false
                            launchermodular.pagerSwipeLocked = false
                        }
                        onCanceled: {
                            volumeSlider.dragging = false
                            launchermodular.pagerSwipeLocked = false
                        }
                    }
                }

                // Le signe « + » à droite du curseur : un pas de plus.
                Button {
                    width: units.gu(6)
                    height: units.gu(6)
                    text: "+"
                    enabled: hifi.reachable && !hifi.codeRefused
                    Accessible.name: i18n.tr("Volume up")
                    onClicked: hifi.nudgeVolume(1)
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: units.gu(5)
                    horizontalAlignment: Text.AlignRight
                    color: "#AEA79F"
                    text: hifi.muted ? i18n.tr("Muted") : String(hifi.volume)
                }
            }

            /* ------------------------------- source ------------------------------- */

            Button {
                id: sourceButton
                width: parent.width
                // The table belongs to the device. Until it answers — and for a
                // device whose list stays blocked — there is nothing to offer,
                // and no list of inputs written in this file takes its place.
                visible: hifi.sources.length > 0
                enabled: hifi.reachable && !hifi.codeRefused
                text: hifi.sourceKey.length > 0 && hifi.sourceLabel(hifi.sourceKey).length > 0
                      ? i18n.tr("Source: %1").arg(hifi.sourceLabel(hifi.sourceKey))
                      : i18n.tr("Source")
                onClicked: PopupUtils.open(listChooser)
            }

            // La barre de lecture demandee le 31 decembre (point 6), placee sous
            // la ligne Sources : la forme de celle de Kodi (qml/pages/Kodi.qml)
            // reduite aux deux seules touches que l'appareil accepte (design
            // §1.3ter). « ■ » arrete (valeur 2), « ▶ » lit (valeur 1). Pas de
            // fleches : les valeurs de piste sont refusees, il n'y a rien a
            // leur ecrire. L'appui n'est possible que si l'appareil repond et
            // que le code n'est pas refuse, comme la ligne Sources au-dessus.
            Row {
                id: transportBar
                width: parent.width
                spacing: units.gu(0.5)
                visible: hifi.sources.length > 0

                Repeater {
                    model: [
                        { value: FsApi.TRANSPORT_STOP,
                          icon: "media-playback-stop", name: i18n.tr("Stop") },
                        { value: FsApi.TRANSPORT_PLAY,
                          icon: "media-playback-start", name: i18n.tr("Play") }
                    ]

                    Rectangle {
                        width: (transportBar.width - transportBar.spacing) / 2
                        height: units.gu(6)
                        radius: units.gu(0.6)
                        color: "#1A1A1A"
                        border.width: units.dp(1)
                        border.color: "#33FFFFFF"
                        opacity: hifi.reachable && !hifi.codeRefused ? 1 : 0.4

                        Icon {
                            anchors.centerIn: parent
                            width: units.gu(2.5)
                            height: width
                            name: modelData.icon
                            color: launchermodular.settings.textColor
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: hifi.reachable && !hifi.codeRefused
                            onClicked: hifi.sendTransport(modelData.value)
                        }
                        activeFocusOnTab: hifi.reachable && !hifi.codeRefused
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.name
                        Keys.onReturnPressed: {
                            if (hifi.reachable && !hifi.codeRefused)
                                hifi.sendTransport(modelData.value)
                        }
                        Keys.onSpacePressed: {
                            if (hifi.reachable && !hifi.codeRefused)
                                hifi.sendTransport(modelData.value)
                        }
                        FocusFrame { target: parent; radiusGu: 0.6 }
                    }
                }
            }

            /* ------------------------ the pad of memories ------------------------ */

            /* Le pavé, posé sous la ligne Sources. Deux décisions du mainteneur du
               31 décembre, prises à quelques heures d'intervalle : pas de modale (« une
               feuille qui recouvre le panneau cache justement ce que joue la radio »),
               puis plus de touche « Memories » — le pavé est donc **toujours là**, et il
               étend le contenu faisant défiler de la vue commandes plutôt que de lutter
               contre une hauteur de modale.

               Trois colonnes, quatre rangées :

                   1   2   3
                   4   5   6
                   7   8   9
                 Muet  10  Marche/arrêt

               et la touche N porte la clé N-1 de l'appareil (mesuré sur les deux
               postes, et c'est ce que fait la page du fabricant). Une position qu'il
               n'a pas nommée reste une touche, **éteinte** : comme la mémoire vide d'une
               radio, elle prend l'appui et ne joue rien — et c'est exactement ce que
               rend une source sans mémorisation, qui ne nomme aucune position. Le gris
               vient donc de l'appareil, aucun nom de source (« CD », « USB ») n'étant
               écrit ici : ces textes sont choisis par le poste et sa langue.

               Chaque touche est un rectangle bordé qui porte son numéro **et** le
               nom que l'appareil a donné à cette position (demande du 31 décembre :
               « dessiner un contour aux boutons des touches, les boutons doivent
               avoir le nom de la données mémorisée inclue et la zone du contacte »).
               Le nom était dessous, hors de la zone de contact ; il est maintenant
               dans la touche, dont toute la surface prend l'appui. */
            Column {
                id: memoryPadBox
                width: parent.width
                spacing: units.gu(0.5)

                // Dix touches est ce qu une telecommande a. Ce que l appareil a
                // memorise au-dela est dit, jamais renumere pour tenir.
                Label {
                    width: parent.width
                    visible: hifi.padBeyond.length > 0
                    wrapMode: Text.WordWrap
                    // Couleur explicite comme chaque libellé de ce panneau : le
                    // thème par défaut est sombre et le lanceur peut être clair
                    // ou sombre selon le réglage, un Label sans couleur devient
                    // donc illisible sur la moitié des configurations.
                    color: "#AEA79F"
                    text: i18n.tr("This remote has ten keys; the device holds memories the pad cannot reach.")
                }

                // Un pavé vide ressemblerait a un defecte : dire lequel des
                // deux cas c'est, avec les mots de l appareil. Deux origines a un
                // pavé sans touches allumees : la table relue et vide (`presetDone`),
                // ou l'appareil qui a dit par ses caps que cette source ne peut pas
                // porter de memorisation — auquel cas la marche n'a pas ete lancee et
                // `presetDone` ne viendra jamais le dire tout seul.
                Label {
                    width: parent.width
                    visible: hifi.memories.length === 0
                             && (hifi.presetDone
                                 || (hifi.navCaps >= 0 && !FsApi.modeHasPresets(hifi.navCaps)))
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    text: i18n.tr("The device has no memory on this source.")
                }

                Grid {
                    id: memoryPad
                    width: parent.width
                    columns: 3
                    spacing: units.gu(0.5)

                    Repeater {
                        model: hifi.padCells

                        Rectangle {
                            id: padKey
                            // `memoryPad.width` et `memoryPad.spacing` lus par
                            // leur id : dans un delegate, un nom seul n'atteint
                            // pas l'item qui declare le Repeater et rend 0
                            // (AGENTS.md, mesure du 30 decembre 2026).
                            width: (memoryPad.width - memoryPad.spacing * 2) / 3
                            height: units.gu(7)
                            radius: units.gu(0.6)
                            // Le muet est la seule touche d'etat du pave : il
                            // se peint comme le bouton muet du panneau.
                            color: modelData.kind === "mute" && hifi.muted
                                   ? "#E95420" : "#1A1A1A"
                            border.width: units.dp(1)
                            border.color: modelData.kind === "mute" && hifi.muted
                                          ? "#E95420" : "#33FFFFFF"

                            // Une mémoire que l'appareil n'a pas nommée est une
                            // touche éteinte, et c'est ce que donne une source sans
                            // mémorisation. La marche/arrêt reste offerte même quand
                            // l'appareil ne répond pas : une radio en veille répond
                            // aux commandes, et la rallumer est la seule chose qui
                            // vaille d'être tentée (raison de la ligne qui a été
                            // ôtée le 31 décembre, conservée ici).
                            readonly property bool live: modelData.kind === "power"
                                ? !hifi.codeRefused
                                : hifi.reachable && !hifi.codeRefused
                                  && (modelData.kind !== "memory"
                                      || modelData.name.length > 0)
                            opacity: live ? 1 : 0.4

                            Column {
                                anchors.centerIn: parent
                                width: parent.width - units.gu(1)
                                spacing: units.gu(0.2)

                                Icon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: modelData.icon.length > 0
                                    width: units.gu(2.5)
                                    height: width
                                    // Les deux noms existent dans le theme reellement
                                    // servi (`suru`, verifie dans l'image 24.04) :
                                    // `audio-volume-muted` et `system-shutdown`.
                                    name: modelData.icon
                                    // La demande du mainteneur du 31 décembre : verte
                                    // quand l'appareil est éteint (l'appui va l'allumer),
                                    // rouge quand il est en marche (l'appui va l'éteindre).
                                    // Les deux jetons existent dans le thème réellement
                                    // servi — vérifié le 31 décembre dans l'image 24.04 :
                                    // `Themes/Ambiance/1.3/AmbianceNormal.qml` définit
                                    // `positive: LomiriColors.green` et
                                    // `negative: LomiriColors.red`.
                                    color: modelData.kind === "power"
                                           ? (hifi.powered ? Theme.palette.normal.negative
                                                           : Theme.palette.normal.positive)
                                           : launchermodular.settings.textColor
                                }

                                Label {
                                    visible: modelData.text.length > 0
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.text
                                    color: launchermodular.settings.textColor
                                    font.bold: true
                                    font.pixelSize: units.gu(1.8)
                                }

                                Label {
                                    width: parent.width
                                    visible: text.length > 0
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    font.pixelSize: units.gu(1.4)
                                    // Le nom que l'appareil a donne a cette position,
                                    // ou le nom de la touche. Pour la touche
                                    // marche/arret, le verbe de ce que l'appui va
                                    // faire : « On » si l'appareil est eteint,
                                    // « Off » s'il est en marche.
                                    text: modelData.kind === "mute"
                                          ? (hifi.muted ? i18n.tr("Unmute")
                                                        : i18n.tr("Mute"))
                                          : (modelData.kind === "power"
                                             ? hifi.powerKeyLabel : modelData.name)
                                    // La couleur du texte que l'utilisateur regle, pas
                                    // celle du theme : ce nom est le contenu du pavé.
                                    color: launchermodular.settings.textColor
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: padKey.live
                                onClicked: hifi.pressPad(modelData)
                            }

                            activeFocusOnTab: padKey.live
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.kind === "mute"
                                ? (hifi.muted ? i18n.tr("Unmute") : i18n.tr("Mute"))
                                : modelData.kind === "power"
                                  ? hifi.powerKeyLabel
                                  : (modelData.name.length > 0
                                     ? modelData.text + " " + modelData.name
                                     : modelData.text)
                            Keys.onReturnPressed: {
                                if (padKey.live)
                                    hifi.pressPad(modelData)
                            }
                            Keys.onSpacePressed: {
                                if (padKey.live)
                                    hifi.pressPad(modelData)
                            }
                            FocusFrame { target: padKey; radiusGu: 0.6 }
                        }
                    }
                }
            }

            /* -------------------------- code refused, once -------------------------- */

            Label {
                width: parent.width
                visible: hifi.codeRefused
                text: i18n.tr("The device refuses this code. Its settings hold the code of the device.")
                color: "#E95420"
                wrapMode: Text.WordWrap
            }

            Button {
                visible: hifi.codeRefused
                width: parent.width
                text: i18n.tr("Open the settings of this device")
                onClicked: hifi.openSettingsForEdit(hifi.activeId)
            }

            /* ------------------------- last known moment ------------------------- */

            Label {
                width: parent.width
                // Kept visible while the device answers too: knowing the reading
                // is three seconds old is part of believing it.
                visible: hifi.lastSeen > 0
                text: i18n.tr("Read at %1").arg(Qt.formatTime(new Date(hifi.lastSeen), "HH:mm"))
                color: "#AEA79F"
                font.pixelSize: units.gu(1.4)
            }
        }
    }

    /* ---------------------------- the chooser of sources ---------------------------- */

    Component {
        id: listChooser
        Dialog {
            id: chooserDialogue
            title: hifi.chooserTitle
            // The sheet of sources, and nothing else since 31 December: the
            // memories are a keypad in the panel now (see memoryPadBox).
            //
            // Recorded here because it cost a page: this Dialog had been given
            // `onClosed`, and a phone answered « Cannot assign to non-existent
            // property "onClosed" » — that signal belongs to a QtQuick.Controls 2
            // Popup, while this Dialog is a Lomiri `PopupBase` (an
            // `OrientationHelper` with states, no close signal of its own). One
            // such line stops the whole page from loading, and `qmllint` says
            // nothing: `sh tools/debug/qml-compile-check.sh` is the check that
            // sees it (docs/UI_VALIDATION.md §8).

            // One child, and this file places what is inside it. Reported on a
            // device on 31 December: the Cancel button drew itself over the rows
            // of sources. Not an ordering problem — the Dialog keeps its declared
            // children in a Column (its `default property alias contents:
            // contentsColumn.data`, in Lomiri/Components/Popups/1.3/Dialog.qml
            // inside the image), so the button was where it was declared, below.
            // What happened is that the list was a Flickable without `clip`: such
            // a Flickable paints its content beyond its own box, and the rows
            // covered the button the Column had placed under it. Here the page
            // anchors the two inside one box, so a row cannot leave it.
            //
            // This cannot be measured in the image, only on a device: a Lomiri
            // Button dies in UCLomiriShape::updatePaintNode without a GL context
            // (AGENTS.md), tried under xvfb-run on 31 December — it reports a
            // geometry and then the process is gone.
            Item {
                width: parent.width
                // Long enough for the nine to eleven sources these devices list,
                // short enough that the dialog keeps its title and its button on
                // screen in landscape.
                height: Math.min(units.gu(26), hifi.height - units.gu(20))

                Button {
                    id: sourceCancel
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    height: units.gu(4)
                    width: (parent.width / 2) - units.gu(2)
                    text: i18n.tr("Cancel")
                    onClicked: PopupUtils.close(chooserDialogue)
                }

                // clip: a list taller than its box must stop at its box. Without
                // it the rows paint over whatever sits below, which is how a
                // scrollable body swallows a button.
                Flickable {
                    id: chooserFlick
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        bottom: sourceCancel.top
                        bottomMargin: units.gu(1)
                    }
                    contentHeight: chooserList.height
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Column {
                        id: chooserList
                        width: parent.width
                        spacing: units.gu(0.5)

                        Repeater {
                            model: hifi.chooserRows

                            Button {
                                // `chooserList.spacing`, not a bare `spacing`:
                                // inside a delegate an unqualified name does not
                                // reach the item the Repeater sits in, and yields 0
                                // (AGENTS.md, measured 2026-12-30).
                                width: chooserList.width
                                text: modelData.selectable
                                      ? modelData.label
                                      : i18n.tr("%1 (not available now)").arg(modelData.label)
                                enabled: modelData.selectable
                                // The source the device says it is on, marked: the
                                // mark comes from its answer, never from a guess.
                                color: modelData.active ? "#E95420" : "transparent"
                                onClicked: {
                                    PopupUtils.close(chooserDialogue)
                                    hifi.chooseSource(modelData.key)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /* --------------------------------- lifetime --------------------------------- */

    Component.onCompleted: reloadInstances()
    // Never leave the pager locked if the page dies mid-drag.
    Component.onDestruction: launchermodular.pagerSwipeLocked = false
    onPageUidChanged: reloadInstances()
    // The list is edited on the page settings too: re-read it when the page
    // config changes (the revision bumps on every setPageConfig).
    onConfigRevisionChanged: reloadInstances()
}
