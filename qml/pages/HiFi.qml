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
    // [{ key, id, label, selectable }] — the device's own table, read once per
    // connection. Empty until it answers, and the source row stays hidden.
    property var sources: []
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
    property long lastSeen: 0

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

    // Volume intent, merged: either an absolute step (the slider), or a number
    // of steps (the − and + keys). -1 / 0 mean « nothing pending ».
    property int pendingStep: -1
    property int pendingDelta: 0

    // Nothing binds to `queue`: it is walked by these two functions and by
    // closeControls(), which is why it is edited in place (a QML array would not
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
        var tag = "hifi-" + requestCounter
        callbacks[tag] = function (status, body) {
            inFlight = false
            if (job.onDone)
                job.onDone(status, body)
            gapTimer.restart()
        }
        NetworkHelper.sendRequest(tag, "GET", job.url, "", "")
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
        showControls = true
        discover()
    }

    function closeControls() {
        showControls = false
        // Whatever was queued, and whatever follow-up was pending, belongs to
        // the device that is no longer shown.
        queue = []
        pendingStep = -1
        pendingDelta = 0
        followLeft = 0
        followTimer.stop()
        volumeTimer.stop()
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
                hifi.noteSuccess()
                if (apply)
                    apply(answer.ok ? answer.value : null)
            }
            if (done)
                done()
        })
    }

    // The six scalaires of a cycle, then the arm of the next one. A node the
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
        // showing 0 for a radio at 20 would invite a write of 0.
        readNode(FsApi.NODE.volume, function (value) {
            if (value !== null)
                hifi.showVolume(parseInt(value, 10))
        })
        readNode(FsApi.NODE.mute, function (value) { hifi.muted = value === "1" })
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

    // − and +: they accumulate while the device has not answered, and the write
    // that goes out is computed from the value just read. Reading first is what
    // keeps the page from overwriting a setting made on the device's remote one
    // second earlier (measured: the volume moved between two reads during the
    // probing session).
    function nudgeVolume(delta) {
        pendingDelta += delta
        volumeTimer.restart()
    }

    function setVolumePercent(percent) {
        pendingStep = FsApi.volumeFromPercent(percent, hifi.steps)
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
        statusText = i18n.tr("Device unreachable. Last known state below.")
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
                        text: hifi.station.length > 0 ? hifi.station
                                                      : i18n.tr("Nothing is playing")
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
                        // timer set), so it is said, and the power button below
                        // is what answers it.
                        visible: hifi.reachable && hifi.powerKnown && !hifi.powered
                        text: i18n.tr("Standby")
                        color: "#AEA79F"
                        font.italic: true
                    }
                }
            }

            /* ---------------------------- power, mute ---------------------------- */

            Row {
                width: parent.width
                spacing: units.gu(1)

                Button {
                    id: powerButton
                    width: (parent.width - units.gu(1)) / 2
                    height: units.gu(6)
                    // Offered even when the device is silent: a radio in standby
                    // answers commands, and turning it back on is the one thing
                    // worth trying then.
                    enabled: !hifi.codeRefused
                    text: hifi.powered ? i18n.tr("Switch off") : i18n.tr("Switch on")
                    color: hifi.powered ? "#E95420" : "transparent"
                    onClicked: hifi.setPower(!hifi.powered)
                }

                Button {
                    id: muteButton
                    width: (parent.width - units.gu(1)) / 2
                    height: units.gu(6)
                    enabled: hifi.reachable && !hifi.codeRefused
                    text: hifi.muted ? i18n.tr("Unmute") : i18n.tr("Mute")
                    onClicked: hifi.toggleMute()
                }
            }

            /* ------------------------------- volume ------------------------------- */

            // The slider only exists once the device has said how many steps it
            // has: a bar without a scale would move to a volume nobody can read.
            Row {
                width: parent.width
                spacing: units.gu(1)
                visible: hifi.steps > 0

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
                    width: parent.width - 2 * units.gu(6) - units.gu(6) - 2 * units.gu(1)
                    height: units.gu(6)
                    anchors.verticalCenter: parent.verticalCenter

                    property int value: 0
                    // True only while the page pushes a read into the slider, so
                    // a state update is not sent back to the device as a gesture.
                    property bool applying: false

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
                            volumeSlider.value = volumeSlider.valueFromX(mouse.x)
                        }
                        onPositionChanged: volumeSlider.value = volumeSlider.valueFromX(mouse.x)
                        onReleased: launchermodular.pagerSwipeLocked = false
                        onCanceled: launchermodular.pagerSwipeLocked = false
                    }
                }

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
                onClicked: PopupUtils.open(sourceChooser)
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
        id: sourceChooser
        Dialog {
            id: sourceChooserDialogue
            title: i18n.tr("Source")

            // Nine to eleven sources do not fit between a dialog title and its
            // buttons on a phone: the list scrolls inside the dialog instead of
            // pushing the buttons off screen.
            Flickable {
                id: sourceChooserFlick
                width: parent.width
                height: Math.min(units.gu(26), sourceChooserList.height)
                contentHeight: sourceChooserList.height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: sourceChooserList
                    width: parent.width
                    spacing: units.gu(0.5)

                    Repeater {
                        model: hifi.sources

                        Button {
                            // `sourceChooserList.spacing`, not a bare `spacing`:
                            // inside a delegate an unqualified name does not
                            // reach the item the Repeater sits in, and yields 0
                            // (AGENTS.md, measured 2026-12-30).
                            width: sourceChooserList.width
                            text: modelData.selectable
                                  ? modelData.label
                                  : i18n.tr("%1 (not available now)").arg(modelData.label)
                            enabled: modelData.selectable
                            // The source the device says it is on, marked: the
                            // mark comes from its answer, never from a guess.
                            color: modelData.key === hifi.sourceKey ? "#E95420" : "transparent"
                            onClicked: {
                                PopupUtils.close(sourceChooserDialogue)
                                hifi.chooseSource(modelData.key)
                            }
                        }
                    }
                }
            }

            Item {
                width: parent.width
                height: units.gu(4)

                Button {
                    anchors.right: parent.right
                    height: units.gu(4)
                    width: (parent.width / 2) - units.gu(2)
                    text: i18n.tr("Cancel")
                    onClicked: PopupUtils.close(sourceChooserDialogue)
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
