import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import NetworkHelper 1.0

// TV guide grid fed by TVHeadend 4.3 (/api/epg/events/grid).
//
// The page is deliberately independent from the TVHeadend UI: it only needs
// the HTTP API. Channel labels stay in a fixed column; the programme grid and
// its time header scroll horizontally together.
Item {
    id: tvGuide
    anchors.fill: parent

    property int pageIndex: -1
    property string pageUid: ""
    property string pageName: ""

    property bool loading: false
    property string statusText: ""
    property bool statusIsError: false
    property string serverUrl: ""
    property int hours: 6
    property int maxChannels: 12
    property real windowStart: 0
    property real windowEnd: 0
    property var channels: []
    property var callbacks: ({})
    property int requestCounter: 0

    readonly property real channelColumnWidth: units.gu(13)
    readonly property real hourWidth: units.gu(9)
    readonly property real rowHeight: units.gu(6)
    readonly property real headerHeight: units.gu(4)
    readonly property real timeWidth: Math.max(width - channelColumnWidth, hours * hourWidth)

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

    function openSettings() {
        pageStack.push(Qt.resolvedUrl("tvguide/Settings.qml"),
                       { pageIndex: tvGuide.pageIndex, pageName: "TvGuide.qml",
                         pageUid: tvGuide.pageUid })
    }

    function load() {
        var config = pageConfig()
        serverUrl = String(config.tvheadendUrl || "").replace(/\/+$/, "")
        hours = Math.max(1, Math.min(48, parseInt(config.tvheadendHours) || 6))
        maxChannels = Math.max(1, Math.min(200, parseInt(config.tvheadendChannels) || 12))
        if (serverUrl.length === 0) {
            statusText = i18n.tr("Configure the TVHeadend server in this page's settings.")
            statusIsError = true
            channels = []
            return
        }
        var now = new Date()
        now.setMinutes(0, 0, 0)
        windowStart = now.getTime()
        windowEnd = windowStart + hours * 3600000
        var headers = ""
        var user = config.tvheadendUser || ""
        var password = config.tvheadendPassword || ""
        if (user.length > 0 || password.length > 0)
            headers = "Authorization: Basic " + Qt.btoa(user + ":" + password)
        loading = true
        statusText = i18n.tr("Loading the TV guide…")
        statusIsError = false
        requestCounter++
        var tag = "tvheadend-grid-" + requestCounter
        callbacks[tag] = function (status, body) {
            loading = false
            if (status !== 200) {
                statusText = status === 401
                        ? i18n.tr("Authentication failed")
                        : status === 0 ? i18n.tr("Network error")
                                       : i18n.tr("Server answered HTTP %1").arg(status)
                statusIsError = true
                return
            }
            parseGrid(body)
        }
        var start = Math.floor(windowStart / 1000)
        var end = Math.floor(windowEnd / 1000)
        NetworkHelper.sendRequest(tag, "GET",
            serverUrl + "/api/epg/events/grid?start=" + start + "&end=" + end
            + "&limit=" + (maxChannels * 30), "", headers)
    }

    function parseGrid(body) {
        var root
        try { root = JSON.parse(body) } catch (error) { root = null }
        var entries = root ? (root.entries || root) : []
        if (!entries || typeof entries.length === "undefined") {
            statusText = i18n.tr("The server returned an unexpected response.")
            statusIsError = true
            return
        }
        var byChannel = ({})
        for (var index = 0; index < entries.length; index++) {
            var entry = entries[index]
            if (!entry)
                continue
            var number = entry.channelNumber || entry.channelnumber || ""
            var name = entry.channelName || entry.channelname || entry.channel || i18n.tr("Channel")
            var key = String(number) + "|" + String(name)
            var start = Number(entry.start || 0) * 1000
            var stop = Number(entry.stop || entry.end || 0) * 1000
            if (start < 100000000000)
                start *= 1000
            if (stop < 100000000000)
                stop *= 1000
            if (stop <= start)
                continue
            if (!byChannel[key])
                byChannel[key] = { number: number, name: name, programs: [] }
            byChannel[key].programs.push({
                title: entry.title || entry.summary || i18n.tr("Untitled"),
                subtitle: entry.subtitle || "",
                description: entry.description || "",
                start: start,
                stop: stop
            })
        }
        var list = []
        for (var key in byChannel) {
            byChannel[key].programs.sort(function (a, b) { return a.start - b.start })
            list.push(byChannel[key])
        }
        list.sort(function (a, b) {
            var na = parseInt(a.number)
            var nb = parseInt(b.number)
            if (!isNaN(na) && !isNaN(nb))
                return na - nb
            return a.name.localeCompare(b.name)
        })
        channels = list.slice(0, maxChannels)
        statusText = channels.length === 0 ? i18n.tr("No programme found for this period.")
                                               : i18n.tr("%1 channel(s)").arg(channels.length)
        statusIsError = false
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
    onPageUidChanged: load()

    function programX(start) {
        return Math.max(0, (start - windowStart) / (windowEnd - windowStart) * timeWidth)
    }

    function programWidth(start, stop) {
        return Math.max(units.gu(1), Math.min(timeWidth, (stop - start) / (windowEnd - windowStart) * timeWidth))
    }

    function timeLabel(hour) {
        return Qt.formatTime(new Date(windowStart + hour * 3600000), "HH:mm")
    }

    // Top bar.
    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: units.gu(6)
        z: 3

        Rectangle { anchors.fill: parent; color: "#111111" }

        Label {
            anchors { left: parent.left; leftMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            text: i18n.tr("TV guide")
            color: launchermodular.settings.textColor
            font.pixelSize: units.gu(2.2)
            font.bold: true
        }

        Row {
            anchors { right: parent.right; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
            height: parent.height

            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "reload"; color: "#E95420" }
                MouseArea { anchors.fill: parent; onClicked: tvGuide.load() }
            }
            Rectangle {
                width: units.gu(5); height: parent.height; color: "transparent"
                Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "system-settings-symbolic"; color: launchermodular.settings.textColor }
                MouseArea { anchors.fill: parent; onClicked: tvGuide.openSettings() }
            }
        }
    }

    // Error/status line.
    Label {
        id: statusLabel
        anchors { top: header.bottom; left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: visible ? units.gu(4) : 0
        verticalAlignment: Text.AlignVCenter
        text: tvGuide.statusText
        color: tvGuide.statusIsError ? "#E95420" : "#AEA79F"
        elide: Text.ElideRight
        visible: text.length > 0
    }

    // Vertical scrolling of the channel rows.
    Flickable {
        id: verticalFlick
        anchors {
            top: statusLabel.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            margins: units.gu(1)
        }
        contentWidth: width
        contentHeight: gridColumn.height
        clip: true
        flickableDirection: Flickable.VerticalFlick

        Row {
            id: gridColumn
            width: parent.width
            height: channels.length * rowHeight + headerHeight

            // Fixed channel labels.
            Column {
                width: tvGuide.channelColumnWidth
                height: parent.height

                Item { width: parent.width; height: headerHeight }
                Repeater {
                    model: tvGuide.channels
                    Item {
                        width: parent.width
                        height: tvGuide.rowHeight
                        Label {
                            anchors { left: parent.left; right: parent.right; margins: units.gu(0.5); verticalCenter: parent.verticalCenter }
                            text: (modelData.number ? modelData.number + " " : "") + modelData.name
                            color: launchermodular.settings.textColor
                            elide: Text.ElideRight
                            font.pixelSize: units.gu(1.5)
                        }
                    }
                }
            }

            // Time header and programme blocks, horizontally scrollable.
            Flickable {
                width: parent.width - tvGuide.channelColumnWidth
                height: parent.height
                contentWidth: tvGuide.timeWidth
                contentHeight: height
                clip: true
                flickableDirection: Flickable.HorizontalFlick

                Item {
                    width: tvGuide.timeWidth
                    height: parent.height

                    Row {
                        width: parent.width
                        height: tvGuide.headerHeight
                        Repeater {
                            model: tvGuide.hours
                            Item {
                                width: tvGuide.hourWidth
                                height: tvGuide.headerHeight
                                Label {
                                    anchors.centerIn: parent
                                    text: tvGuide.timeLabel(index)
                                    color: "#AEA79F"
                                    font.pixelSize: units.gu(1.3)
                                }
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: units.dp(1); color: "#33FFFFFF" }
                            }
                        }
                    }

                    Column {
                        y: tvGuide.headerHeight
                        width: parent.width
                        Repeater {
                            model: tvGuide.channels
                            Item {
                                width: parent.width
                                height: tvGuide.rowHeight
                                Rectangle {
                                    anchors.fill: parent
                                    color: index % 2 === 0 ? "#0DFFFFFF" : "transparent"
                                }
                                Repeater {
                                    model: modelData.programs
                                    Rectangle {
                                        x: tvGuide.programX(modelData.start)
                                        y: units.gu(0.6)
                                        width: tvGuide.programWidth(modelData.start, modelData.stop)
                                        height: parent.height - units.gu(1.2)
                                        radius: units.gu(0.5)
                                        color: index % 2 === 0 ? "#394A5A" : "#4A3940"
                                        border.width: units.dp(1)
                                        border.color: "#33FFFFFF"

                                        Label {
                                            anchors.fill: parent
                                            anchors.margins: units.gu(0.5)
                                            text: modelData.title
                                            color: "#FFFFFF"
                                            elide: Text.ElideRight
                                            maximumLineCount: 2
                                            wrapMode: Text.WordWrap
                                            font.pixelSize: units.gu(1.3)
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

    ActivityIndicator {
        anchors.centerIn: parent
        running: tvGuide.loading
        visible: running
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: !tvGuide.loading && tvGuide.channels.length === 0
        text: tvGuide.statusIsError ? tvGuide.statusText
                                    : i18n.tr("No programme to display. Open the settings to configure TVHeadend.")
        color: launchermodular.settings.textColor
    }
}
