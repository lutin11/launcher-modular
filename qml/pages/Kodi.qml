import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import NetworkHelper 1.0

// Remote control for Kodi through its JSON-RPC API.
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

    function endpoint(config) {
        var value = String((config && config.kodiUrl) || "").trim().replace(/\/+$/, "")
        if (value.length > 0 && !/\/jsonrpc$/i.test(value))
            value += "/jsonrpc"
        return value
    }

    function request(method, params, callback) {
        var config = pageConfig()
        var url = endpoint(config)
        if (url.length === 0) {
            statusText = i18n.tr("Configure the Kodi server in this page's settings.")
            statusIsError = true
            return
        }
        requestCounter++
        var tag = "kodi-" + requestCounter
        callbacks[tag] = callback
        var headers = "Content-Type: application/json"
        if ((config.kodiUser && config.kodiUser.length > 0)
                || (config.kodiPassword && config.kodiPassword.length > 0))
            headers += "\nAuthorization: Basic "
                    + Qt.btoa((config.kodiUser || "") + ":" + (config.kodiPassword || ""))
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
                                                            : i18n.tr("Kodi did not answer")
                statusIsError = true
                return
            }
            connected = true
            statusIsError = false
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

    function openSettings() {
        pageStack.push(Qt.resolvedUrl("kodi/Settings.qml"),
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

    Component.onCompleted: refreshStatus()
    onPageUidChanged: refreshStatus()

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
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "calendar-today"; color: launchermodular.settings.textColor }
                MouseArea {
                    anchors.fill: parent
                    onClicked: pageStack.push(Qt.resolvedUrl("kodi/TvGrid.qml"),
                        { pageIndex: kodi.pageIndex, pageName: "Kodi.qml",
                          pageUid: kodi.pageUid })
                }
            }
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "reload"; color: "#E95420" }
                MouseArea { anchors.fill: parent; onClicked: kodi.refreshStatus() }
            }
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "system-settings-symbolic"; color: launchermodular.settings.textColor }
                MouseArea { anchors.fill: parent; onClicked: kodi.openSettings() }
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

    Flickable {
        anchors {
            top: statusLabel.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            margins: units.gu(2)
        }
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
                    }
                }
            }

            // Playback and volume.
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
                    }
                }
            }

            Row {
                width: parent.width
                spacing: units.gu(1)
                Rectangle {
                    width: (parent.width - units.gu(2)) / 3
                    height: units.gu(5)
                    radius: units.gu(0.6)
                    color: "#1A1A1A"
                    border.width: units.dp(1); border.color: "#33FFFFFF"
                    Label { anchors.centerIn: parent; text: "−"; color: "#FFFFFF"; font.pixelSize: units.gu(2) }
                    MouseArea { anchors.fill: parent; onClicked: kodi.action("volumedown") }
                }
                Rectangle {
                    width: (parent.width - units.gu(2)) / 3
                    height: units.gu(5)
                    radius: units.gu(0.6)
                    color: "#1A1A1A"
                    border.width: units.dp(1); border.color: "#33FFFFFF"
                    Label { anchors.centerIn: parent; text: i18n.tr("Mute"); color: "#FFFFFF" }
                    MouseArea { anchors.fill: parent; onClicked: kodi.action("mute") }
                }
                Rectangle {
                    width: (parent.width - units.gu(2)) / 3
                    height: units.gu(5)
                    radius: units.gu(0.6)
                    color: "#1A1A1A"
                    border.width: units.dp(1); border.color: "#33FFFFFF"
                    Label { anchors.centerIn: parent; text: "+"; color: "#FFFFFF"; font.pixelSize: units.gu(2) }
                    MouseArea { anchors.fill: parent; onClicked: kodi.action("volumeup") }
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
