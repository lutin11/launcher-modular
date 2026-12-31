import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0
import SecureStore 1.0
import "../components"
import "../helpers/HttpAuth.js" as HttpAuth
import "kodi"
import "kodi/KodiConfig.js" as KodiConfig
import "kodi/KodiItem.js" as KodiItem

// Remote control for Kodi through its JSON-RPC API, with several Kodi
// instances per page. The page opens on the list of the configured
// instances (no connection is made before the user chooses one); tapping a
// row connects the controls to that instance. Instances are edited in a
// dialog and stored in the per-page configuration, passwords encrypted by
// the launcher's SecureStore.
Item {
    id: kodi
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    property int pageIndex: -1
    property string pageUid: ""
    property string pageName: ""

    // Shared header contract (see Main.qml): the title and the actions the
    // page exposes next to the settings gear. Rebuilt when the controls view
    // toggles, so the buttons only appear where they make sense.
    readonly property string headerTitle: i18n.tr("Kodi")
    readonly property var headerActions: {
        if (!showControls)
            return []
        return [
            { icon: "go-previous", name: i18n.tr("Back"),
              action: function() { kodi.showControls = false } },
            { icon: "calendar-today", name: i18n.tr("TV guide"),
              action: function() { kodi.openGuide() } },
            { icon: "reload", name: i18n.tr("Reload"), activeColor: "#E95420",
              action: function() { kodi.refreshStatus() } }
        ]
    }

    property string statusText: ""
    property bool statusIsError: false
    property bool busy: false
    // No "connected" flag: nothing reads one, and the status line already says
    // what happened (the ping, a refused command, the server reached).
    property var callbacks: ({})
    property int requestCounter: 0
    property string nowPlaying: ""
    // The item Kodi says it is playing, as Kodi answered it (null when nothing
    // plays). What is worth showing out of it is decided by kodi/KodiItem.js,
    // a pure file the Node harness covers — not by a binding on the screen.
    property var nowItem: null
    readonly property var nowInfo: KodiItem.describe(nowItem)
    // Player.Seek requires the player's id (xbmc/interfaces/json-rpc/schema/
    // methods.json): it is the answer of Player.GetActivePlayers, which used to
    // be read and dropped. -1 means « the page does not know a player ».
    property int activePlayerId: -1

    // Model of the page: see kodi/KodiConfig.js.
    property var instances: []
    property string activeId: ""
    // false: instance list; true: controls of the active instance.
    property bool showControls: false
    // Volume/mute of the active instance, read from Kodi on connect.
    property int volume: 50
    property bool muted: false
    // Set when the page config changes elsewhere (settings page saved).
    property int configRevision: launchermodular.pageConfigRevision

    // No opaque background here: the launcher background configured for Home
    // (wallpaper, colour, veil, blur) shows through every page, as requested.

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        // La donnee est cherchée par uid : la position de cette page bouge
        // quand une autre est deplacee ou retiree, son identite non.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        if (data && typeof data === "object")
            return data
        return ({})
    }

    function reloadInstances() {
        var loaded = KodiConfig.fromConfig(pageConfig())
        instances = loaded.instances
        activeId = loaded.activeId
        if (instances.length === 0)
            showControls = false
    }

    function persistInstances() {
        if (pageUid.length === 0)
            return
        launchermodular.setPageConfig(pageUid,
            KodiConfig.toConfig(instances, activeId))
    }

    function activeInstance() {
        return KodiConfig.byId(instances, activeId)
    }

    // The configurations are edited on the page settings (the editor moved
    // out of the modal): see pages/kodi/Settings.qml. The page still deletes
    // a configuration from its list.
    function deleteInstance(id) {
        var list = []
        for (var i = 0; i < instances.length; i++) {
            if (instances[i].id !== id)
                list.push(instances[i])
        }
        instances = list
        if (activeId === id) {
            activeId = list.length > 0 ? list[0].id : ""
            showControls = false
        }
        persistInstances()
    }

    // Tapping a row: only then the page connects (no probe on display).
    function openInstance(id) {
        activeId = id
        persistInstances()
        showControls = true
        refreshStatus()
    }

    property string pendingDeleteId: ""
    Component {
        id: deleteInstanceDialog
        Dialog {
            id: deleteInstanceDialogue
            title: i18n.tr("Delete configuration")
            text: {
                var inst = KodiConfig.byId(kodi.instances, kodi.pendingDeleteId)
                return inst && inst.name.length > 0
                       ? i18n.tr("Remove %1?").arg(inst.name)
                       : i18n.tr("Remove this Kodi configuration?")
            }

            // Buttons wrapped in an Item: the Dialog's implicit Column
            // refuses anchored children, which broke their hit-testing.
            Item {
                width: parent.width
                height: units.gu(4)

                Button {
                    anchors.left: parent.left
                    height: units.gu(4)
                    width: (parent.width/2)-units.gu(2)
                    text: i18n.tr("Delete")
                    color: Theme.palette.normal.negative
                    onClicked: {
                        kodi.deleteInstance(kodi.pendingDeleteId)
                        kodi.pendingDeleteId = ""
                        PopupUtils.close(deleteInstanceDialogue)
                    }
                }
                Button {
                    anchors.right: parent.right
                    height: units.gu(4)
                    width: (parent.width/2)-units.gu(2)
                    text: i18n.tr("Cancel")
                    onClicked: {
                        kodi.pendingDeleteId = ""
                        PopupUtils.close(deleteInstanceDialogue)
                    }
                }
            }
        }
    }

    // The configuration editor is no longer a modal: its content lives on
    // this page's settings (pages/kodi/Settings.qml), in the look of the
    // calendar settings. The page hands over what to open: a new
    // configuration, or the one with this id.
    function openSettingsForEdit(instanceId) {
        pageStack.push(Qt.resolvedUrl("kodi/Settings.qml"),
                       { pageIndex: kodi.pageIndex, pageName: kodi.pageName,
                         pageUid: kodi.pageUid, requestEditId: instanceId })
    }

    function openSettingsForAdd() {
        pageStack.push(Qt.resolvedUrl("kodi/Settings.qml"),
                       { pageIndex: kodi.pageIndex, pageName: kodi.pageName,
                         pageUid: kodi.pageUid, requestAdd: true })
    }

    function request(method, params, callback) {
        var inst = activeInstance()
        var url = KodiConfig.endpoint(inst)
        if (url.length === 0) {
            statusText = i18n.tr("Add a Kodi configuration first.")
            statusIsError = true
            return
        }
        requestCounter++
        var tag = "kodi-" + requestCounter
        callbacks[tag] = callback
        var headers = "Content-Type: application/json"
        if ((inst.user && inst.user.length > 0)
                || (inst.password && inst.password.length > 0))
            headers += "\n" + HttpAuth.authLine(inst.user, inst.password)
        NetworkHelper.sendRequest(tag, "POST", url,
            JSON.stringify({ jsonrpc: "2.0", id: requestCounter, method: method,
                             params: params || {} }), headers)
    }

    function send(method, params) {
        if (busy)
            return
        busy = true
        request(method, params, function (status, body) {
            busy = false
            var parsed = null
            try { parsed = JSON.parse(body) } catch (error) { parsed = null }
            if (status !== 200 || !parsed || parsed.error) {
                // A refused command arrives as HTTP 200 carrying an "error" object:
                // the server is reached, the command is not possible. Nothing else
                // is therefore touched but the sentence.
                var server = parsed && parsed.error && parsed.error.message
                        ? parsed.error.message : ""
                statusText = method === "Player.Seek" && server.length > 0
                        ? seekRefusal(server)
                        : server.length > 0 ? server
                        : status === 401 ? i18n.tr("Authentication failed")
                                         : status === 0 ? i18n.tr("Network error")
                                                        : i18n.tr("Kodi did not answer")
                statusIsError = true
                return
            }
            statusText = i18n.tr("Connected")
            statusIsError = false
            // Everything a key sends except the volume and the mute can change
            // what plays; the box under the slider then follows, see nudgeStatus.
            // Only after a command Kodi accepted: a refusal keeps its own sentence
            // on the line, and a follow-up read would replace it with « Connected,
            // nothing playing » 1.5 s later (measured on a real Kodi 21.3 server on
            // 2026-12-31, where the refusal of a stale player id was visible for
            // one second and a half).
            if (method !== "Application.SetVolume" && method !== "Application.SetMute")
                nudgeStatus()
        })
    }

    // A jump the server refuses. Measured on a Kodi 21.3 server on 2026-12-31:
    // a refused Player.Seek answers HTTP 200 with
    // {"error":{"code":-32100,"message":"Failed to execute method."}} — Kodi names
    // neither the content nor the reason, which tells the user nothing (it is what
    // a live broadcast of a TV add-on answers to a jump, per PlayerOperations.cpp
    // CanSeek()). The line therefore says what the tap tried and did not get; the
    // server's own sentence goes to the log, where the code is what matters.
    function seekRefusal(message) {
        if (DEBUG_MODE)
            console.log("Kodi: jump refused by the server: " + message)
        return i18n.tr("Kodi refused this jump")
    }

    // Why this follow-up exists: the page reads the player on connecting and on
    // the ↻ of the header, and nothing else — no polling on display, measured on
    // a real device on 30 December, where a movie started with the pad left the
    // box at « Nothing is playing » until the user thought to press ↻. Kodi
    // answers a command right away but opens its player a moment later, so the
    // state is read again after the key: three reads at the most, 1.5 s apart,
    // ended early when a player answers or the server refuses. Still nothing
    // re-reads while nobody presses.
    property int followUpLeft: 0

    Timer {
        id: followUpTimer
        interval: 1500
        onTriggered: refreshStatus(true)
    }

    function nudgeStatus() {
        followUpLeft = 3
        followUpTimer.restart()
    }

    function action(name) {
        send("Input.ExecuteAction", { action: name })
    }

    // Jumps inside what is playing, « << » and « >> ». The step names are
    // Kodi's own (the "step" enum of Player.Seek in schema/methods.json:
    // smallforward, smallbackward, bigforward, bigbackward — the same four in
    // the Leia, Matrix, Nexus and Omega sources of PlayerOperations.cpp): the
    // page never invents a number of seconds, Kodi chooses the jump like its
    // own remote does.
    //
    // With no known player nothing is sent: an id of -1 would only earn an
    // error back, and the line above the controls says why the tap did nothing.
    // What Kodi refuses (a live stream, a webradio: PlayerOperations.cpp
    // answers FailedToExecute when CanSeek() is false) comes back through the
    // error path of send(), which prints Kodi's own message.
    function seek(step) {
        if (activePlayerId < 0) {
            statusText = i18n.tr("Nothing is playing")
            return
        }
        send("Player.Seek", { playerid: activePlayerId, value: { step: step } })
    }

    // The two property lists of Player.GetItem. The rich one carries the
    // description; every name in it is in the enum "List.Fields.All" of Kodi's
    // schema (read in the sources on 30 December 2026 — « summary » is
    // deliberately absent, it is an add-on field). A Kodi old enough not to
    // know one of them answers an error, and the page would then lose even the
    // title it displayed before this box existed: so the first rejection
    // switches to the short list — the one this page asked until then — and the
    // request is made once more. Never a loop: the retry cannot retry.
    // "channel" is the name of a live TV or radio channel: a Kodi serving live
    // content (PVR, or an IPTV add-on) answers it for such an item, where movie
    // and music fields stay empty. It is in the enum the server itself published
    // (read on 2026-12-31 with JSONRPC.Introspect on a Kodi 21.3 server, which
    // lists channel, channeltype, channelnumber, starttime, endtime); only the
    // name is taken here, since a live item has nothing else worth a line. No
    // live broadcaster was reachable to watch the answer, so this is the schema
    // speaking, not a measurement of playback: see
    // docs/work/kodi-navigation-lecture/design-kodi-navigation-lecture.md.
    readonly property var richItemProperties: ["title", "artist", "album", "year",
                                               "genre", "showtitle", "season",
                                               "episode", "plot", "plotoutline",
                                               "tagline", "channel"]
    readonly property var plainItemProperties: ["title", "artist", "showtitle"]
    property bool plainItemPropertiesOnly: false

    function readItem(playerId) {
        request("Player.GetItem",
                { playerid: playerId,
                  properties: plainItemPropertiesOnly ? plainItemProperties
                                                      : richItemProperties },
                function (status, body) {
            var parsed = null
            try { parsed = JSON.parse(body) } catch (error) { parsed = null }
            var item = parsed && parsed.result && parsed.result.item
                    ? parsed.result.item : null
            if (!item && !plainItemPropertiesOnly && parsed && parsed.error) {
                plainItemPropertiesOnly = true
                readItem(playerId)
                return
            }
            busy = false
            nowItem = item
            // The title stays a plain string: the status line above the
            // controls is built from it, exactly as before the box.
            nowPlaying = item ? (item.title || item.label || "") : ""
            statusText = nowPlaying.length > 0
                    ? i18n.tr("Playing: %1").arg(nowPlaying)
                    : i18n.tr("Connected")
            statusIsError = false
        })
    }

    function refreshStatus(quiet) {
        if (busy)
            return
        busy = true
        // The ↻ of the header and the connection say « Connecting… ». The
        // follow-up after a key (followUpTimer) does not: the line already
        // reads something true, and blinking it on every press makes it
        // unreadable.
        if (!quiet)
            statusText = i18n.tr("Connecting…")
        request("JSONRPC.Ping", {}, function (status, body) {
            var parsed = null
            try { parsed = JSON.parse(body) } catch (error) { parsed = null }
            if (status !== 200 || !parsed || parsed.error) {
                busy = false
                followUpLeft = 0 // a server refusing the ping gets no retry
                statusText = status === 401 ? i18n.tr("Authentication failed")
                                             : status === 0 ? i18n.tr("Network error")
                                                            : i18n.tr("Could not reach Kodi. Check the address and the web server.")
                statusIsError = true
                return
            }
            statusIsError = false
            readVolume()
            request("Player.GetActivePlayers", {}, function (activeStatus, activeBody) {
                var active = null
                try { active = JSON.parse(activeBody) } catch (error) { active = null }
                if (activeStatus !== 200 || !active || !active.result || active.result.length === 0) {
                    busy = false
                    activePlayerId = -1
                    nowItem = null
                    nowPlaying = ""
                    statusText = i18n.tr("Connected, nothing playing")
                    // A movie started from the pad opens its player a moment
                    // after the command answered: look again, bounded (see
                    // nudgeStatus). Outside a follow-up this stays as it was.
                    if (followUpLeft > 1) {
                        followUpLeft--
                        followUpTimer.restart()
                    } else {
                        followUpLeft = 0
                    }
                    return
                }
                // The id is kept, not dropped as it was: Player.Seek needs it,
                // and it is the only way « << » and « >> » can address the
                // player that is actually running.
                activePlayerId = active.result[0].playerid
                followUpLeft = 0 // the box is about to be filled by readItem
                readItem(activePlayerId)
            })
        })
    }

    // Volume and mute of the current state, so the slider matches Kodi.
    function readVolume() {
        request("Application.GetProperties",
                { properties: ["volume", "muted"] },
                function (status, body) {
            var parsed = null
            try { parsed = JSON.parse(body) } catch (error) { parsed = null }
            if (status === 200 && parsed && parsed.result) {
                if (typeof parsed.result.volume === "number") {
                    kodi.volume = parsed.result.volume
                    volumeSlider.value = parsed.result.volume
                }
                if (typeof parsed.result.muted === "boolean")
                    kodi.muted = parsed.result.muted
            }
        })
    }

    // Slider moved: send the value once the finger settles (Kodi answers
    // every SetVolume, one request per pixel would flood it).
    Timer {
        id: volumeDebounce
        interval: 300
        onTriggered: kodi.send("Application.SetVolume", { volume: kodi.volume })
    }

    function toggleMute() {
        send("Application.SetMute", { mute: !kodi.muted })
        // SetMute echoes the new state; assume it applied, the next
        // refreshStatus() re-reads the truth.
        kodi.muted = !kodi.muted
    }

    // TV guide overlay page (EPG of the active instance).
    function openGuide() {
        pageStack.push(Qt.resolvedUrl("kodi/TvGrid.qml"),
            { pageIndex: kodi.pageIndex, pageName: "Kodi.qml",
              pageUid: kodi.pageUid })
    }

    Connections {
        target: NetworkHelper
        onRequestFinished: {
            if (callbacks[tag]) {
                var callback = callbacks[tag]
                delete callbacks[tag]
                callback(status, body)
            }
        }
    }

    Component.onCompleted: reloadInstances()
    // Never leave the pager locked if the page dies mid-drag.
    Component.onDestruction: launchermodular.pagerSwipeLocked = false
    onPageUidChanged: reloadInstances()
    // The list is edited by the settings page too: re-read it when the page
    // config changes (the revision bumps on every setPageConfig).
    onConfigRevisionChanged: reloadInstances()

    Label {
        id: statusLabel
        anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: units.gu(4)
        verticalAlignment: Text.AlignVCenter
        text: kodi.statusText
        color: kodi.statusIsError ? "#E95420" : "#AEA79F"
        // Wrap instead of cutting: the messages telling the user what to fix
        // are longer than the phone width.
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    /* --------------------------- instance list --------------------------- */

    Item {
        id: listArea
        anchors {
            top: statusLabel.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: !kodi.showControls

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
                    visible: kodi.instances.length > 0
                    color: launchermodular.settings.textColor
                    text: i18n.tr("Choose which Kodi to connect to:")
                }

                InstanceList {
                    width: parent.width
                    instances: kodi.instances
                    activeId: kodi.activeId
                    unnamedLabel: i18n.tr("Kodi")
                    onActivated: kodi.openInstance(instanceId)
                    onEditRequested: kodi.openSettingsForEdit(instanceId)
                    onRemoveRequested: {
                        kodi.pendingDeleteId = instanceId
                        PopupUtils.open(deleteInstanceDialog)
                    }
                }
            }
        }

        // Same format as the centred messages of the other pages (replaces
        // the grey line that used to sit at the top of the list).
        EmptyStateMessage {
            visible: kodi.instances.length === 0
            text: i18n.tr("No Kodi configured yet. Add one to control it from this page.")
        }

        // Bottom action of the mock-up: a full-width orange button.
        Button {
            id: addButton
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
                margins: units.gu(2)
            }
            text: i18n.tr("+ Add a configuration")
            color: "#E95420"
            onClicked: kodi.openSettingsForAdd()
        }
    }

    /* ------------------------------ controls ------------------------------ */

    Flickable {
        anchors {
            top: statusLabel.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            margins: units.gu(2)
        }
        visible: kodi.showControls
        contentHeight: controls.height
        clip: true

        Column {
            id: controls
            width: parent.width
            spacing: units.gu(2)

            // Navigation pad: the four directions and OK. The pad had Up, Down,
            // OK, Back and Home and **no left and no right at all**, so every Kodi
            // screen that scrolls sideways (menu tabs, horizontal lists, the OSD)
            // was unreachable (maintainer: « mettre une vrai navigation < gauche >
            // droit »). Home and Back are no longer on it: the maintainer asked for
            // them on a line of their own, just below, on 30 December.
            Grid {
                id: navPad
                // Three columns must not overflow a narrow phone: the pad takes what
                // the page offers, never more than its old proportions.
                width: Math.min(units.gu(24), parent.width)
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 3
                spacing: units.gu(0.5)
                readonly property real cellWidth: (width - (columns - 1) * spacing) / columns

                Repeater {
                    // Every entry spells every field: a missing one would reach a
                    // string property as undefined and print a binding error.
                    model: [
                        { method: "", action: "", seek: "", icon: "",
                          label: "", keyName: "", empty: true },
                        { method: "Input.Up", action: "", seek: "", icon: "go-up",
                          label: "", keyName: i18n.tr("Up"), empty: false },
                        { method: "", action: "", seek: "", icon: "",
                          label: "", keyName: "", empty: true },

                        { method: "Input.Left", action: "", seek: "", icon: "",
                          label: "<", keyName: i18n.tr("Left"), empty: false },
                        { method: "Input.Select", action: "", seek: "", icon: "",
                          label: "OK", keyName: i18n.tr("OK"), empty: false },
                        { method: "Input.Right", action: "", seek: "", icon: "",
                          label: ">", keyName: i18n.tr("Right"), empty: false },

                        { method: "", action: "", seek: "", icon: "",
                          label: "", keyName: "", empty: true },
                        { method: "Input.Down", action: "", seek: "", icon: "go-down",
                          label: "", keyName: i18n.tr("Down"), empty: false },
                        { method: "", action: "", seek: "", icon: "",
                          label: "", keyName: "", empty: true }
                    ]
                    RemoteKey {
                        width: navPad.cellWidth
                        height: units.gu(6)
                        method: modelData.method
                        action: modelData.action
                        seek: modelData.seek
                        icon: modelData.icon
                        label: modelData.label
                        keyName: modelData.keyName
                        empty: modelData.empty
                        handler: kodi
                        textColor: launchermodular.settings.textColor
                    }
                }
            }

            // Home and Back, on their own line (maintainer, 30 December: « créer
            // une ligne avec le bouton Home (logo) et Back »). Home is the icon
            // (« remplacer Home par l'icône Home ») — go-home is in suru, the theme
            // of the session, which inherits Humanity. The two keys share the width
            // of the pad above them, so the column of keys reads as one block.
            Row {
                id: systemRow
                width: navPad.width
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: units.gu(0.5)

                Repeater {
                    model: [
                        { method: "Input.Home", action: "", seek: "", icon: "go-home",
                          label: "", keyName: i18n.tr("Home"), empty: false },
                        { method: "Input.Back", action: "", seek: "", icon: "",
                          label: i18n.tr("Back"), keyName: i18n.tr("Back"),
                          empty: false }
                    ]
                    RemoteKey {
                        // `systemRow.spacing` and not a bare `spacing`: inside a
                        // delegate, an unqualified name does not reach the item the
                        // Repeater sits in. Measured in both maintained images with
                        // the probe of `tools/debug/delegate-scope-check.sh`: the
                        // binding prints « ReferenceError: spacing is not defined »
                        // once and yields **0**, so both keys land at x = 0 and paint
                        // over each other (the maintainer's test report, 30 December).
                        width: (systemRow.width - systemRow.spacing) / 2
                        height: units.gu(6)
                        method: modelData.method
                        action: modelData.action
                        seek: modelData.seek
                        icon: modelData.icon
                        label: modelData.label
                        keyName: modelData.keyName
                        empty: modelData.empty
                        handler: kodi
                        textColor: launchermodular.settings.textColor
                    }
                }
            }

            // Playback, in the order the maintainer wrote on 30 December:
            // « |< |<< carré (stop) triangle (lecture) >>| >| ». The two jumps are
            // media-seek-backward and media-seek-forward (the bar and the double
            // arrow of that order), previous and next keep the single arrow with a
            // bar; all six names are installed in suru, the theme of the session.
            // The jumps go through Player.Seek, everything else through
            // Input.ExecuteAction — see kodi/RemoteKey.qml.
            Row {
                width: parent.width
                spacing: units.gu(0.5)
                Repeater {
                    model: [
                        { method: "", action: "previous", seek: "",
                          icon: "media-skip-backward", label: "",
                          keyName: i18n.tr("Previous"), empty: false },
                        { method: "", action: "", seek: "smallbackward",
                          icon: "media-seek-backward", label: "",
                          keyName: i18n.tr("Rewind"), empty: false },
                        { method: "", action: "stop", seek: "",
                          icon: "media-playback-stop", label: "",
                          keyName: i18n.tr("Stop"), empty: false },
                        { method: "", action: "playpause", seek: "",
                          icon: "media-playback-start", label: "",
                          keyName: i18n.tr("Play or pause"), empty: false },
                        { method: "", action: "", seek: "smallforward",
                          icon: "media-seek-forward", label: "",
                          keyName: i18n.tr("Fast forward"), empty: false },
                        { method: "", action: "next", seek: "",
                          icon: "media-skip-forward", label: "",
                          keyName: i18n.tr("Next"), empty: false }
                    ]
                    RemoteKey {
                        width: (parent.width - units.gu(2.5)) / 6
                        height: units.gu(6)
                        method: modelData.method
                        action: modelData.action
                        seek: modelData.seek
                        icon: modelData.icon
                        label: modelData.label
                        keyName: modelData.keyName
                        empty: modelData.empty
                        handler: kodi
                        textColor: launchermodular.settings.textColor
                    }
                }
            }

            // Volume: mute button + slider (the former +/- keys moved the
            // volume one step at a time without showing the level).
            Row {
                width: parent.width
                spacing: units.gu(1)

                Rectangle {
                    width: units.gu(6)
                    height: units.gu(6)
                    radius: units.gu(0.6)
                    color: kodi.muted ? "#26E95420" : "#1A1A1A"
                    border.width: units.dp(1)
                    border.color: kodi.muted ? "#E95420" : "#33FFFFFF"

                    Icon {
                        anchors.centerIn: parent
                        width: units.gu(2.5)
                        height: width
                        name: kodi.muted ? "audio-volume-muted" : "audio-volume-high"
                        color: launchermodular.settings.textColor
                        Accessible.name: i18n.tr("Mute")
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: units.gu(-1)
                        onClicked: kodi.toggleMute()
                    }
                    // Keyboard: Enter toggles mute.
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n.tr("Mute")
                    Keys.onReturnPressed: kodi.toggleMute()
                    Keys.onSpacePressed: kodi.toggleMute()
                    FocusFrame { target: parent; radiusGu: 0.6 }
                }

                // Custom slider rather than Lomiri's Slider: its InfoCard
                // bubble stays on screen when the release is stolen by the
                // pager flick, and a quick drag started on it can be captured
                // by the page swipe (BUGS n°17). The plain track + handle
                // shows the level continuously (the value label sits to the
                // right) and the MouseArea locks the pager swipe for the
                // duration of the drag (pagerSwipeLocked, see Main.qml).
                Item {
                    id: volumeSlider
                    width: parent.width - units.gu(6) - units.gu(5) - units.gu(2)
                    height: units.gu(6)
                    anchors.verticalCenter: parent.verticalCenter

                    // 0..100 like Kodi's Application.SetVolume.
                    property int value: 50

                    // No binding on value: dragging would break it. The
                    // state from Kodi is pushed into the slider explicitly
                    // (readVolume), the user gesture is pulled back here.
                    onValueChanged: {
                        if (value !== kodi.volume) {
                            kodi.volume = value
                            volumeDebounce.restart()
                        }
                    }

                    // Keyboard: Tab stops on the slider, arrows move it. The
                    // arrows must not reach the page-switch handler while the
                    // slider is focused.
                    activeFocusOnTab: true
                    Keys.onLeftPressed: {
                        value = Math.max(0, value - 5)
                        event.accepted = true
                    }
                    Keys.onRightPressed: {
                        value = Math.min(100, value + 5)
                        event.accepted = true
                    }
                    Accessible.role: Accessible.Slider
                    Accessible.name: i18n.tr("Volume")
                    FocusFrame { target: volumeSlider; radiusGu: 0.6 }

                    // Handle travel: from one handle edge to the other, so
                    // 0 and 100 stay fully visible.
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
                        // The pager stops reacting for the duration of the
                        // drag (see pagerSwipeLocked in Main.qml): a quick
                        // horizontal gesture started here must set the volume
                        // and never turn the pages.
                        onPressed: {
                            launchermodular.pagerSwipeLocked = true
                            volumeSlider.value = volumeSlider.valueFromX(mouse.x)
                        }
                        onPositionChanged: volumeSlider.value = volumeSlider.valueFromX(mouse.x)
                        onReleased: launchermodular.pagerSwipeLocked = false
                        onCanceled: launchermodular.pagerSwipeLocked = false
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: kodi.muted ? i18n.tr("Muted") : String(kodi.volume)
                    color: "#AEA79F"
                    width: units.gu(5)
                    horizontalAlignment: Text.AlignRight
                }
            }

            // What is playing, and what Kodi says about it — the box under the
            // volume bar. Always here while the controls are up: a sentence is
            // an answer, the absence of a box would look like a broken page.
            // The three rules (title, metadata, paragraph) are decided in
            // kodi/KodiItem.js, which the Node harness covers; this is drawing.
            Rectangle {
                id: nowBox
                width: parent.width
                radius: units.gu(0.6)
                color: "#1A1A1A"
                border.width: units.dp(1)
                border.color: "#33FFFFFF"
                // A Rectangle is not sized by its children: without this the box
                // was 0 px tall, its border invisible and its text printed over
                // the pad (seen on the demo screen, 30 December). The Column is
                // therefore placed by x/y — anchoring it with `fill` would make
                // the height depend on itself.
                height: nowBoxContent.height + 2 * units.gu(1)

                Column {
                    id: nowBoxContent
                    x: units.gu(1)
                    y: units.gu(1)
                    width: parent.width - 2 * units.gu(1)
                    spacing: units.gu(0.5)

                    Label {
                        width: parent.width
                        visible: kodi.nowInfo.title.length > 0
                        text: kodi.nowInfo.title
                        color: launchermodular.settings.textColor
                        font.bold: true
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Label {
                        width: parent.width
                        visible: kodi.nowInfo.detail.length > 0
                        text: kodi.nowInfo.detail.join(" · ")
                        color: "#AEA79F"
                        font.pixelSize: units.gu(1.4)
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        width: parent.width
                        visible: kodi.nowInfo.description.length > 0
                        text: kodi.nowInfo.description
                        color: launchermodular.settings.textColor
                        wrapMode: Text.WordWrap
                    }

                    Label {
                        width: parent.width
                        // Nothing but a title is not a description of a
                        // content, and no title at all means nothing is read:
                        // the box says which of the two it is.
                        visible: kodi.nowInfo.detail.length === 0
                                 && kodi.nowInfo.description.length === 0
                        text: kodi.nowInfo.title.length > 0
                                ? i18n.tr("No information available about this content.")
                                : i18n.tr("Nothing is playing")
                        color: "#AEA79F"
                        font.italic: true
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }
}
