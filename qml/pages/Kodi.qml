import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0
import SecureStore 1.0
import "../components"
import "kodi"
import "kodi/KodiConfig.js" as KodiConfig

// Remote control for Kodi through its JSON-RPC API, with several Kodi
// instances per page. The page opens on the list of the configured
// instances (no connection is made before the user chooses one); tapping a
// row connects the controls to that instance. Instances are edited in a
// dialog and stored in the per-page configuration, passwords encrypted by
// the launcher's SecureStore.
Item {
    id: kodi
    anchors.fill: parent

    property int pageIndex: -1
    property string pageUid: ""
    property string pageName: ""

    property string statusText: ""
    property bool statusIsError: false
    property bool busy: false
    property bool connected: false
    property var callbacks: ({})
    property int requestCounter: 0
    property string nowPlaying: ""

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

    // Opaque page background: the pushed page otherwise shows Home through.
    Rectangle { anchors.fill: parent; color: "#111111" }

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        if (pageIndex >= 0 && pageIndex < launchermodular.pageModel.count) {
            var data = launchermodular.pageModel.get(pageIndex).data
            if (data && typeof data === "object")
                return data
        }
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

    // Payload of the editor dialog: update in place or append, then persist.
    function saveInstance(payload) {
        var list = instances.slice()
        var found = false
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === payload.id) {
                // Without a usable encryption key the password cannot be
                // stored: keep the one already saved for this instance.
                var password = payload.password
                if (password.length > 0 && !SecureStore.keyReady()) {
                    password = list[i].password || ""
                    statusText = i18n.tr("Secrets cannot be encrypted on this device. The password was not saved.")
                    statusIsError = true
                }
                list[i] = {
                    "id": list[i].id,
                    "name": payload.name,
                    "host": payload.host,
                    "port": payload.port,
                    "https": payload.https,
                    "user": payload.user,
                    "password": password
                }
                found = true
                break
            }
        }
        if (!found) {
            list.push({
                "id": KodiConfig.newId(),
                "name": payload.name,
                "host": payload.host,
                "port": payload.port,
                "https": payload.https,
                "user": payload.user,
                "password": SecureStore.keyReady() ? payload.password : ""
            })
        }
        instances = list
        if (activeId.length === 0)
            activeId = list[list.length - 1].id
        persistInstances()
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

    Component {
        id: instanceEditorComponent
        InstanceEditor { }
    }

    function openEditor(instanceOrNull) {
        PopupUtils.open(instanceEditorComponent, kodi, {
            "instance": instanceOrNull,
            "onSave": kodi.saveInstance
        })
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
            headers += "\nAuthorization: Basic "
                    + Qt.btoa((inst.user || "") + ":" + (inst.password || ""))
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
                statusText = parsed && parsed.error && parsed.error.message
                        ? parsed.error.message
                        : status === 401 ? i18n.tr("Authentication failed")
                                         : status === 0 ? i18n.tr("Network error")
                                                        : i18n.tr("Kodi did not answer")
                statusIsError = true
                connected = false
                return
            }
            connected = true
            statusText = i18n.tr("Connected")
            statusIsError = false
        })
    }

    function action(name) {
        send("Input.ExecuteAction", { action: name })
    }

    function refreshStatus() {
        if (busy)
            return
        busy = true
        statusText = i18n.tr("Connecting…")
        request("JSONRPC.Ping", {}, function (status, body) {
            var parsed = null
            try { parsed = JSON.parse(body) } catch (error) { parsed = null }
            if (status !== 200 || !parsed || parsed.error) {
                busy = false
                connected = false
                statusText = status === 401 ? i18n.tr("Authentication failed")
                                             : status === 0 ? i18n.tr("Network error")
                                                            : i18n.tr("Could not reach Kodi. Check the address and the web server.")
                statusIsError = true
                return
            }
            connected = true
            statusIsError = false
            readVolume()
            request("Player.GetActivePlayers", {}, function (activeStatus, activeBody) {
                var active = null
                try { active = JSON.parse(activeBody) } catch (error) { active = null }
                if (activeStatus !== 200 || !active || !active.result || active.result.length === 0) {
                    busy = false
                    nowPlaying = ""
                    statusText = i18n.tr("Connected, nothing playing")
                    return
                }
                var player = active.result[0]
                request("Player.GetItem", { playerid: player.playerid, properties: ["title", "artist", "showtitle"] },
                        function (itemStatus, itemBody) {
                    busy = false
                    var item = null
                    try { item = JSON.parse(itemBody) } catch (error) { item = null }
                    if (itemStatus === 200 && item && item.result && item.result.item)
                        nowPlaying = item.result.item.title || item.result.item.label || ""
                    else
                        nowPlaying = ""
                    statusText = nowPlaying.length > 0
                            ? i18n.tr("Playing: %1").arg(nowPlaying)
                            : i18n.tr("Connected")
                })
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

    function openSettings() {
        pageStack.push(Qt.resolvedUrl("kodi/Settings.qml"),
                       { pageIndex: kodi.pageIndex, pageName: "Kodi.qml",
                         pageUid: kodi.pageUid })
    }

    // TV guide overlay page (EPG of the active instance).
    function openGuide() {
        pageStack.push(Qt.resolvedUrl("kodi/TvGrid.qml"),
            { pageIndex: kodi.pageIndex, pageName: "Kodi.qml",
              pageUid: kodi.pageUid })
    }

    Connections {
        target: NetworkHelper
        function onRequestFinished(tag, status, body) {
            if (callbacks[tag]) {
                var callback = callbacks[tag]
                delete callbacks[tag]
                callback(status, body)
            }
        }
    }

    Component.onCompleted: reloadInstances()
    onPageUidChanged: reloadInstances()
    // The list is edited by the settings page too: re-read it when the page
    // config changes (the revision bumps on every setPageConfig).
    onConfigRevisionChanged: reloadInstances()

    /* ------------------------------- header ------------------------------- */

    Item {
        id: header
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: units.gu(6)
        z: 3
        Rectangle { anchors.fill: parent; color: "#111111" }
        Label {
            anchors { left: parent.left; leftMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            text: i18n.tr("Kodi")
            color: launchermodular.settings.textColor
            font.pixelSize: units.gu(2.2)
            font.bold: true
        }
        Row {
            anchors { right: parent.right; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
            height: parent.height
            spacing: 0

            // Back from the controls to the instance list.
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                visible: kodi.showControls
                activeFocusOnTab: visible
                Accessible.role: Accessible.Button
                Accessible.name: i18n.tr("Back")
                Keys.onReturnPressed: kodi.showControls = false
                Keys.onSpacePressed: kodi.showControls = false
                Icon {
                    anchors.centerIn: parent
                    width: units.gu(2.5); height: width
                    name: "go-previous"
                    color: launchermodular.settings.textColor
                    Accessible.name: i18n.tr("Back")
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { kodi.showControls = false }
                }
                FocusFrame { target: parent; radiusGu: 0.4 }
            }
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                visible: kodi.showControls
                activeFocusOnTab: visible
                Accessible.role: Accessible.Button
                Accessible.name: i18n.tr("TV guide")
                Keys.onReturnPressed: kodi.openGuide()
                Keys.onSpacePressed: kodi.openGuide()
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "calendar-today"; color: launchermodular.settings.textColor }
                MouseArea {
                    anchors.fill: parent
                    onClicked: kodi.openGuide()
                }
                FocusFrame { target: parent; radiusGu: 0.4 }
            }
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                visible: kodi.showControls
                activeFocusOnTab: visible
                Accessible.role: Accessible.Button
                Accessible.name: i18n.tr("Reload")
                Keys.onReturnPressed: kodi.refreshStatus()
                Keys.onSpacePressed: kodi.refreshStatus()
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "reload"; color: "#E95420" }
                MouseArea { anchors.fill: parent; onClicked: kodi.refreshStatus() }
                FocusFrame { target: parent; radiusGu: 0.4 }
            }
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                activeFocusOnTab: visible
                Accessible.role: Accessible.Button
                Accessible.name: i18n.tr("Settings")
                Keys.onReturnPressed: kodi.openSettings()
                Keys.onSpacePressed: kodi.openSettings()
                Icon {
                    anchors.centerIn: parent
                    width: units.gu(2.5); height: width
                    name: "system-settings-symbolic"
                    color: launchermodular.settings.textColor
                    Accessible.name: i18n.tr("Settings")
                }
                MouseArea { anchors.fill: parent; onClicked: kodi.openSettings() }
                FocusFrame { target: parent; radiusGu: 0.4 }
            }
        }
    }

    Label {
        id: statusLabel
        anchors { top: header.bottom; left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: units.gu(4)
        verticalAlignment: Text.AlignVCenter
        text: kodi.statusText
        color: kodi.statusIsError ? "#E95420" : "#AEA79F"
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

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    visible: kodi.instances.length === 0
                    color: "#AEA79F"
                    text: i18n.tr("No Kodi configured yet. Add one to control it from this page.")
                }

                InstanceList {
                    width: parent.width
                    instances: kodi.instances
                    activeId: kodi.activeId
                    unnamedLabel: i18n.tr("Kodi")
                    onActivated: kodi.openInstance(instanceId)
                    onEditRequested: kodi.openEditor(KodiConfig.byId(kodi.instances, instanceId))
                    onRemoveRequested: {
                        kodi.pendingDeleteId = instanceId
                        PopupUtils.open(deleteInstanceDialog)
                    }
                }
            }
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
            onClicked: kodi.openEditor(null)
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

            // Navigation pad.
            Grid {
                width: units.gu(24)
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 3
                spacing: units.gu(0.5)

                Repeater {
                    model: [
                        { label: "", method: "", icon: "", empty: true },
                        { label: "", method: "Input.Up", icon: "go-up", empty: false },
                        { label: "", method: "", icon: "", empty: true },
                        { label: i18n.tr("Back"), method: "Input.Back", icon: "", empty: false },
                        { label: "OK", method: "Input.Select", icon: "", empty: false },
                        { label: i18n.tr("Home"), method: "Input.Home", icon: "", empty: false },
                        { label: "", method: "", icon: "", empty: true },
                        { label: "", method: "Input.Down", icon: "go-down", empty: false },
                        { label: "", method: "", icon: "", empty: true }
                    ]
                    Rectangle {
                        width: units.gu(7.5)
                        height: units.gu(6)
                        radius: units.gu(0.6)
                        color: modelData.empty ? "transparent" : "#1A1A1A"
                        border.width: modelData.empty ? 0 : units.dp(1)
                        border.color: "#33FFFFFF"

                        Icon {
                            anchors.centerIn: parent
                            visible: modelData.icon.length > 0
                            width: units.gu(2.5)
                            height: width
                            name: modelData.icon
                            color: launchermodular.settings.textColor
                        }
                        Label {
                            anchors.centerIn: parent
                            visible: modelData.label.length > 0
                            text: modelData.label
                            color: launchermodular.settings.textColor
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: modelData.method.length > 0
                            onClicked: kodi.send(modelData.method, {})
                        }
                        // Keyboard: Enter sends the same Input.* command.
                        activeFocusOnTab: !modelData.empty
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.label.length > 0 ? modelData.label
                                                                    : modelData.method
                        Keys.onReturnPressed: kodi.send(modelData.method, {})
                        Keys.onSpacePressed: kodi.send(modelData.method, {})
                        FocusFrame {
                            target: parent
                            visible: !modelData.empty && target.activeFocus
                        }
                    }
                }
            }

            // Playback.
            Row {
                width: parent.width
                spacing: units.gu(0.5)
                Repeater {
                    model: [
                        { icon: "media-skip-backward", action: "previous" },
                        { icon: "media-playback-start", action: "playpause" },
                        { icon: "media-playback-stop", action: "stop" },
                        { icon: "media-skip-forward", action: "next" }
                    ]
                    Rectangle {
                        width: (controls.width - units.gu(1.5)) / 4
                        height: units.gu(6)
                        radius: units.gu(0.6)
                        color: "#1A1A1A"
                        border.width: units.dp(1)
                        border.color: "#33FFFFFF"
                        Icon {
                            anchors.centerIn: parent
                            width: units.gu(2.5)
                            height: width
                            name: modelData.icon
                            color: launchermodular.settings.textColor
                        }
                        MouseArea { anchors.fill: parent; onClicked: kodi.action(modelData.action) }
                        // Keyboard: Enter on this stop triggers the same action.
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.action
                        Keys.onReturnPressed: kodi.action(modelData.action)
                        Keys.onSpacePressed: kodi.action(modelData.action)
                        FocusFrame { target: parent; radiusGu: 0.6 }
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

                Slider {
                    id: volumeSlider
                    width: parent.width - units.gu(6) - units.gu(1)
                    anchors.verticalCenter: parent.verticalCenter
                    minimumValue: 0
                    maximumValue: 100
                    // Keyboard: Tab stops on the slider, arrows move it. The
                    // arrows must not reach the page-switch handler while the
                    // slider is focused.
                    activeFocusOnTab: true
                    Keys.onLeftPressed: {
                        value = Math.max(minimumValue, value - 5)
                        event.accepted = true
                    }
                    Keys.onRightPressed: {
                        value = Math.min(maximumValue, value + 5)
                        event.accepted = true
                    }
                    // No binding on value: dragging would break it. The
                    // state from Kodi is pushed into the slider explicitly
                    // (readVolume), the user gesture is pulled back here.
                    onValueChanged: {
                        if (Math.round(value) !== kodi.volume) {
                            kodi.volume = Math.round(value)
                            volumeDebounce.restart()
                        }
                    }
                    Accessible.name: i18n.tr("Volume")
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: kodi.muted ? i18n.tr("Muted") : String(kodi.volume)
                    color: "#AEA79F"
                    width: units.gu(5)
                    horizontalAlignment: Text.AlignRight
                }
            }

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: kodi.nowPlaying
                visible: text.length > 0
                color: launchermodular.settings.textColor
                elide: Text.ElideRight
            }
        }
    }
}
