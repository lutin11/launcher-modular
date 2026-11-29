import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0

// EPG grid read from Kodi's PVR JSON-RPC API. This is the Kodi-side guide:
// it is separate from the internet XMLTV guide page and is used to switch
// channels and schedule recordings.
Item {
    id: tvGrid
    anchors.fill: parent

    property int pageIndex: -1
    property string pageUid: ""
    property string pageName: "Kodi.qml"
    property bool loading: false
    property string statusText: ""
    property bool statusIsError: false
    property var channels: []
    property var callbacks: ({})
    property int requestCounter: 0
    property real windowStart: 0
    property real windowEnd: 0
    property int hours: 3
    property var selectedProgram: null
    property var selectedChannel: null

    readonly property real channelColumnWidth: units.gu(12)
    readonly property real hourWidth: units.gu(9)
    readonly property real rowHeight: units.gu(6)
    readonly property real headerHeight: units.gu(4)
    readonly property real timeWidth: Math.max(width - channelColumnWidth, hours * hourWidth)

    // Opaque page background: the pushed page otherwise shows Home through.
    Rectangle { anchors.fill: parent; color: "#111111" }

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        return ({})
    }

    function endpoint() {
        var config = pageConfig()
        var value = String(config.kodiUrl || "").trim().replace(/\/+$/, "")
        if (value.length > 0 && !/\/jsonrpc$/i.test(value))
            value += "/jsonrpc"
        return value
    }

    function request(method, params, callback) {
        var config = pageConfig()
        var url = endpoint()
        if (url.length === 0) {
            statusText = i18n.tr("Configure the Kodi server in the settings.")
            statusIsError = true
            return
        }
        requestCounter++
        var tag = "kodi-pvr-" + requestCounter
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

    function load() {
        if (loading)
            return
        var now = new Date()
        now.setMinutes(0, 0, 0)
        windowStart = now.getTime()
        windowEnd = windowStart + hours * 3600000
        loading = true
        statusText = i18n.tr("Loading Kodi TV guide…")
        statusIsError = false
        channels = []
        channelList = []
        request("PVR.GetChannels",
                { properties: ["channel", "channelid", "thumbnail", "channelnumber"] },
                function (status, body) {
            var parsed = parseResponse(status, body)
            var listed = parsed && parsed.result
                    ? (parsed.result.channels || parsed.result) : null
            if (!listed || listed.length === 0) {
                loading = false
                statusText = i18n.tr("Kodi PVR is not available or returned no channels.")
                statusIsError = true
                return
            }
            channelList = listed.slice(0, 12)
            loadBroadcasts(channelList[0], 0, [])
        })
    }

    function loadBroadcasts(channel, index, result) {
        request("PVR.GetBroadcasts", { channelid: channel.channelid,
                properties: ["title", "plot", "starttime", "endtime", "isactive"] },
                function (status, body) {
            var parsed = parseResponse(status, body)
            var programs = []
            if (parsed && parsed.result && parsed.result.broadcasts) {
                var broadcasts = parsed.result.broadcasts
                for (var programIndex = 0; programIndex < broadcasts.length; programIndex++) {
                    var item = broadcasts[programIndex]
                    var start = new Date(item.starttime).getTime()
                    var stop = new Date(item.endtime).getTime()
                    if (!start || !stop || stop <= start || stop < windowStart || start > windowEnd)
                        continue
                    programs.push({
                        title: item.title || i18n.tr("Untitled"),
                        description: item.plot || "",
                        start: start,
                        stop: stop,
                        broadcastid: item.broadcastid || 0
                    })
                }
            }
            programs.sort(function (a, b) { return a.start - b.start })
            result.push({
                id: channel.channelid,
                number: channel.channelnumber || (index + 1),
                name: channel.channel || i18n.tr("Channel"),
                stream: "",
                programs: programs
            })
            if (index + 1 >= channelList.length) {
                channels = result
                loading = false
                statusText = channels.length === 0
                        ? i18n.tr("No channel found.")
                        : i18n.tr("%1 channel(s)").arg(channels.length)
                statusIsError = channels.length === 0
            } else {
                loadBroadcasts(channelList[index + 1], index + 1, result)
            }
        })
    }

    property var channelList: []

    function parseResponse(status, body) {
        if (status !== 200)
            return null
        try { return JSON.parse(body) } catch (error) { return null }
    }

    function switchChannel(channel) {
        request("Player.Open", { item: { channelid: channel.id } }, function (status, body) {
            var parsed = parseResponse(status, body)
            if (!parsed || parsed.error) {
                statusText = parsed && parsed.error && parsed.error.message
                        ? parsed.error.message : i18n.tr("Cannot switch channel.")
                statusIsError = true
            } else {
                statusText = i18n.tr("Channel: %1").arg(channel.name)
                statusIsError = false
            }
        })
    }

    function recordProgram(channel, program) {
        request("PVR.Record", { broadcastid: program.broadcastid, record: true },
                function (status, body) {
            var parsed = parseResponse(status, body)
            if (!parsed || parsed.error) {
                statusText = parsed && parsed.error && parsed.error.message
                        ? parsed.error.message : i18n.tr("Cannot record this programme.")
                statusIsError = true
            } else {
                statusText = i18n.tr("Recording: %1").arg(program.title)
                statusIsError = false
            }
        })
    }

    function openProgram(channel, program) {
        selectedChannel = channel
        selectedProgram = program
        PopupUtils.open(programDialog)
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

    Component.onCompleted: load()

    Component {
        id: programDialog
        Dialog {
            id: programDialogItem
            title: tvGrid.selectedProgram ? tvGrid.selectedProgram.title : ""
            text: tvGrid.selectedProgram
                  ? (tvGrid.selectedProgram.description || i18n.tr("No description"))
                  : ""

            Button {
                text: i18n.tr("Watch")
                color: "#0E8420"
                onClicked: {
                    PopupUtils.close(programDialogItem)
                    if (tvGrid.selectedChannel)
                        tvGrid.switchChannel(tvGrid.selectedChannel)
                }
            }
            Button {
                text: i18n.tr("Record")
                onClicked: {
                    PopupUtils.close(programDialogItem)
                    if (tvGrid.selectedChannel && tvGrid.selectedProgram)
                        tvGrid.recordProgram(tvGrid.selectedChannel, tvGrid.selectedProgram)
                }
            }
            Button {
                text: i18n.tr("Close")
                onClicked: PopupUtils.close(programDialogItem)
            }
        }
    }

    function programX(start) {
        return Math.max(0, (start - windowStart) / (windowEnd - windowStart) * timeWidth)
    }

    function programWidth(start, stop) {
        return Math.max(units.gu(1), Math.min(timeWidth, (stop - start) / (windowEnd - windowStart) * timeWidth))
    }

    function timeLabel(hour) {
        return Qt.formatTime(new Date(windowStart + hour * 3600000), "HH:mm")
    }

    Item {
        id: header
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: units.gu(6)
        z: 3
        Rectangle { anchors.fill: parent; color: "#111111" }
        Label {
            anchors { left: parent.left; leftMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            text: i18n.tr("Kodi TV guide")
            color: launchermodular.settings.textColor
            font.pixelSize: units.gu(2)
            font.bold: true
        }
        Row {
            anchors { right: parent.right; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
            height: parent.height
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "reload"; color: "#E95420" }
                MouseArea { anchors.fill: parent; onClicked: tvGrid.load() }
            }
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "back"; color: launchermodular.settings.textColor }
                MouseArea { anchors.fill: parent; onClicked: pageStack.pop() }
            }
        }
    }

    Label {
        id: statusLabel
        anchors { top: header.bottom; left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: units.gu(4)
        verticalAlignment: Text.AlignVCenter
        text: tvGrid.statusText
        color: tvGrid.statusIsError ? "#E95420" : "#AEA79F"
        elide: Text.ElideRight
    }

    Flickable {
        id: verticalFlick
        anchors { top: statusLabel.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: units.gu(1) }
        contentWidth: width
        contentHeight: gridColumn.height
        clip: true
        flickableDirection: Flickable.VerticalFlick

        Row {
            id: gridColumn
            width: parent.width
            height: channels.length * rowHeight + headerHeight

            Column {
                width: tvGrid.channelColumnWidth
                height: parent.height
                Item { width: parent.width; height: headerHeight }
                Repeater {
                    model: tvGrid.channels
                    Item {
                        width: parent.width
                        height: tvGrid.rowHeight
                        Label {
                            anchors { left: parent.left; right: parent.right; margins: units.gu(0.5); verticalCenter: parent.verticalCenter }
                            text: modelData.number + " " + modelData.name
                            color: launchermodular.settings.textColor
                            elide: Text.ElideRight
                            font.pixelSize: units.gu(1.4)
                        }
                    }
                }
            }

            Flickable {
                width: parent.width - tvGrid.channelColumnWidth
                height: parent.height
                contentWidth: tvGrid.timeWidth
                contentHeight: height
                clip: true
                flickableDirection: Flickable.HorizontalFlick

                Item {
                    width: tvGrid.timeWidth
                    height: parent.height
                    Row {
                        width: parent.width
                        height: tvGrid.headerHeight
                        Repeater {
                            model: tvGrid.hours
                            Item {
                                width: tvGrid.hourWidth
                                height: tvGrid.headerHeight
                                Label { anchors.centerIn: parent; text: tvGrid.timeLabel(index); color: "#AEA79F"; font.pixelSize: units.gu(1.3) }
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: units.dp(1); color: "#33FFFFFF" }
                            }
                        }
                    }
                    Column {
                        y: tvGrid.headerHeight
                        width: parent.width
                        Repeater {
                            model: tvGrid.channels
                            Item {
                                id: channelRow
                                width: parent.width
                                height: tvGrid.rowHeight
                                property var channelData: modelData
                                Rectangle { anchors.fill: parent; color: index % 2 === 0 ? "#0DFFFFFF" : "transparent" }
                                Repeater {
                                    model: channelRow.channelData.programs
                                    Rectangle {
                                        x: tvGrid.programX(modelData.start)
                                        y: units.gu(0.6)
                                        width: tvGrid.programWidth(modelData.start, modelData.stop)
                                        height: parent.height - units.gu(1.2)
                                        radius: units.gu(0.5)
                                        color: index % 2 === 0 ? "#394A5A" : "#4A3940"
                                        border.width: units.dp(1); border.color: "#33FFFFFF"
                                        Label {
                                            anchors.fill: parent; anchors.margins: units.gu(0.5)
                                            text: modelData.title; color: "#FFFFFF"; elide: Text.ElideRight
                                            maximumLineCount: 2; wrapMode: Text.WordWrap; font.pixelSize: units.gu(1.3)
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: tvGrid.openProgram(channelRow.channelData, modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ActivityIndicator { anchors.centerIn: parent; running: tvGrid.loading; visible: running }
}
