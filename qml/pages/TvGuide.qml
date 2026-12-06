import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0
import XmltvHelper 1.0
import QtQuick.XmlListModel 2.12
import "../helpers/UrlGuard.js" as UrlGuard

// TV guide built from internet sources: channels come from an IPTV M3U
// playlist, programmes from an XMLTV file. No TVHeadend or Kodi server is
// needed by this page.
Item {
    id: tvGuide
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    property int pageIndex: -1
    property string pageUid: ""
    property string pageName: ""

    // The grid draws over the launcher background, which may be light: the
    // former hard-coded white grid lines and labels were nearly invisible
    // on a white background (maintainer report). Draw with the ink the
    // widgets use instead, as on the Nextcloud calendar page.
    readonly property color pageInk: launchermodular.backgroundTextColor
    function inkAlpha(a) {
        return Qt.rgba(pageInk.r, pageInk.g, pageInk.b, a)
    }

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("TV guide")
    readonly property var headerActions: [
        { icon: "reload", name: i18n.tr("Reload"), activeColor: "#E95420",
          action: function() { tvGuide.load() } }
    ]

    property string country: ""
    property string m3uUrl: ""
    property string xmltvUrl: ""
    property int hours: 6
    property int maxChannels: 12

    property bool loading: false
    property bool hasPrograms: false
    property string statusText: ""
    property bool statusIsError: false
    property real windowStart: 0
    property real windowEnd: 0
    property var channels: []
    property var m3uChannels: []
    property var callbacks: ({})
    property int requestCounter: 0
    property var selectedChannelIds: []
    property bool selectionConfigured: false
    property var xmltvCallbacks: ({})
    property int xmltvRequestCounter: 0
    property bool xmltvDownloading: false
    property string xmltvDownloadingUrl: ""
    property var selectedChannel: null
    property var selectedProgram: null

    readonly property real channelColumnWidth: units.gu(13)
    readonly property real hourWidth: units.gu(9)
    readonly property real rowHeight: units.gu(6)
    readonly property real headerHeight: units.gu(4)
    readonly property real timeWidth: Math.max(width - channelColumnWidth, hours * hourWidth)

    // No opaque background: the Home background (wallpaper, colour, veil,
    // blur) shows through every page.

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

    function localeCountry() {
        var parts = Qt.locale().name.split("_")
        return parts.length > 1 ? parts[1].toUpperCase() : ""
    }

    function load() {
        var config = pageConfig()
        country = String(config.iptvCountry || localeCountry()).toUpperCase()
        m3uUrl = String(config.iptvM3uUrl || "").trim()
        xmltvUrl = String(config.xmltvUrl || "").trim()
        hours = Math.max(1, Math.min(48, parseInt(config.tvGuideHours) || 6))
        maxChannels = Math.max(1, Math.min(200, parseInt(config.tvGuideChannels) || 12))
        selectionConfigured = Array.isArray(config.tvGuideChannelIds)
        selectedChannelIds = selectionConfigured ? config.tvGuideChannelIds.slice() : []
        if (m3uUrl.length === 0 && country.length > 0)
            m3uUrl = "https://iptv-org.github.io/iptv/countries/" + country.toLowerCase() + ".m3u"

        resetWindow()
        m3uChannels = []
        channels = []
        hasPrograms = false
        loading = true
        statusText = i18n.tr("Loading the TV guide…")
        statusIsError = false

        if (xmltvUrl.length === 0) {
            loading = false
            statusText = i18n.tr("Configure an XMLTV guide URL in this page's settings.")
            statusIsError = true
            return
        }

        loadXmltv()
        if (m3uUrl.length > 0)
            loadM3u()
        else
            rebuild()
    }

    function resetWindow() {
        var now = new Date()
        now.setMinutes(0, 0, 0)
        windowStart = now.getTime()
        windowEnd = windowStart + hours * 3600000
    }

    function shiftWindow(direction) {
        if (windowStart <= 0)
            return
        windowStart += direction * hours * 3600000
        windowEnd = windowStart + hours * 3600000
        rebuild()
    }

    function goToNow() {
        resetWindow()
        rebuild()
    }

    function sameDay(first, second) {
        return first.getFullYear() === second.getFullYear()
                && first.getMonth() === second.getMonth()
                && first.getDate() === second.getDate()
    }

    function windowLabel() {
        if (windowStart <= 0)
            return ""
        var start = new Date(windowStart)
        var end = new Date(windowEnd)
        return Qt.formatDateTime(start, "ddd dd/MM HH:mm") + " – "
                + (sameDay(start, end) ? Qt.formatTime(end, "HH:mm")
                                       : Qt.formatDateTime(end, "dd/MM HH:mm"))
    }

    function setXmltvSource(url) {
        if (epgModel.source === url && channelModel.source === url) {
            epgModel.reload()
            channelModel.reload()
        } else {
            epgModel.source = url
            channelModel.source = url
        }
    }

    // XMLTV files may be served as plain XML, gzip or zip. XmlListModel cannot
    // open compressed files, so XmltvHelper decompresses to the cache and the
    // models read the resulting local XML. A cached file is shown immediately;
    // it is refreshed in the background when it is older than six hours.
    function loadXmltv() {
        var cached = XmltvHelper.cachedUrl(xmltvUrl)
        var hasCache = XmltvHelper.hasCache(xmltvUrl, 0)
        if (hasCache)
            setXmltvSource(cached)

        if (!XmltvHelper.hasCache(xmltvUrl, 6 * 3600))
            downloadXmltv()
    }

    function downloadXmltv() {
        if (xmltvDownloading && xmltvDownloadingUrl === xmltvUrl)
            return
        var sourceUrl = xmltvUrl
        xmltvDownloading = true
        xmltvDownloadingUrl = sourceUrl
        xmltvRequestCounter++
        var tag = "xmltv-" + xmltvRequestCounter
        xmltvCallbacks[tag] = function (status, url, message) {
            if (xmltvDownloadingUrl === sourceUrl) {
                xmltvDownloading = false
                xmltvDownloadingUrl = ""
            }
            if (sourceUrl !== xmltvUrl)
                return
            if (message.length > 0 || url.length === 0) {
                if (!XmltvHelper.hasCache(sourceUrl, 0)) {
                    loading = false
                    statusText = status === 0
                            ? i18n.tr("Cannot download the XMLTV guide: %1").arg(message)
                            : i18n.tr("Cannot download the XMLTV guide (HTTP %1).").arg(status)
                    statusIsError = true
                    channels = []
                }
                return
            }
            setXmltvSource(url)
        }
        XmltvHelper.download(tag, sourceUrl)
    }

    function loadM3u() {
        requestCounter++
        var tag = "iptv-m3u-" + requestCounter
        callbacks[tag] = function (status, body) {
            if (status !== 200) {
                loading = false
                statusText = status === 0 ? i18n.tr("Network error")
                                          : i18n.tr("Cannot load the IPTV playlist (HTTP %1)").arg(status)
                statusIsError = true
                return
            }
            parseM3u(body)
            rebuild()
        }
        NetworkHelper.sendRequest(tag, "GET", m3uUrl, "", "")
    }

    function parseM3u(text) {
        var list = []
        var lines = String(text).replace(/\r\n?/g, "\n").split("\n")
        var pending = null
        for (var index = 0; index < lines.length; index++) {
            var line = lines[index].trim()
            if (line.indexOf("#EXTINF") === 0) {
                var idMatch = line.match(/tvg-id="([^"]*)"/i)
                var nameMatch = line.match(/tvg-name="([^"]*)"/i)
                var groupMatch = line.match(/group-title="([^"]*)"/i)
                var comma = line.lastIndexOf(",")
                pending = {
                    id: idMatch ? idMatch[1] : "",
                    name: nameMatch && nameMatch[1].length > 0
                          ? nameMatch[1]
                          : (comma >= 0 ? line.substring(comma + 1).trim() : ""),
                    group: groupMatch ? groupMatch[1] : "",
                    stream: ""
                }
            } else if (line.length > 0 && line.charAt(0) !== "#" && pending) {
                pending.stream = line
                list.push(pending)
                pending = null
            }
            if (!selectionConfigured && list.length >= maxChannels)
                break
        }
        m3uChannels = list
    }

    function xmltvTime(value) {
        var match = String(value).match(/^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?\s*([+-]\d{4})?/)
        if (!match)
            return 0
        var text = match[1] + "-" + match[2] + "-" + match[3] + "T"
                + match[4] + ":" + match[5] + ":" + (match[6] || "00")
        if (match[7])
            text += match[7].substring(0, 3) + ":" + match[7].substring(3)
        var valueDate = new Date(text)
        return isNaN(valueDate.getTime()) ? 0 : valueDate.getTime()
    }

    function rebuild() {
        if (xmltvUrl.length === 0)
            return
        var names = ({})
        for (var channelIndex = 0; channelIndex < channelModel.count; channelIndex++) {
            var channel = channelModel.get(channelIndex)
            names[channel.id] = channel.name
        }
        var streams = ({})
        for (var streamIndex = 0; streamIndex < m3uChannels.length; streamIndex++) {
            var streamEntry = m3uChannels[streamIndex]
            if (streamEntry.id)
                streams[streamEntry.id] = streamEntry.stream
        }
        var programsByChannel = ({})
        for (var programIndex = 0; programIndex < epgModel.count; programIndex++) {
            var program = epgModel.get(programIndex)
            var start = xmltvTime(program.start)
            var stop = xmltvTime(program.stop)
            if (!start || !stop || stop <= start || stop < windowStart || start > windowEnd)
                continue
            var key = program.channel
            if (!programsByChannel[key])
                programsByChannel[key] = []
            programsByChannel[key].push({
                title: program.title || i18n.tr("Untitled"),
                description: program.description || "",
                start: start,
                stop: stop
            })
        }
        var result = []
        if (selectionConfigured) {
            // The user chose XMLTV channels: keep their XMLTV order and names,
            // and attach the matching IPTV stream when its tvg-id matches.
            var seen = ({})
            for (var selectedIndex = 0; selectedIndex < selectedChannelIds.length; selectedIndex++) {
                var selectedId = selectedChannelIds[selectedIndex]
                if (!selectedId || seen[selectedId])
                    continue
                seen[selectedId] = true
                result.push({
                    id: selectedId,
                    name: names[selectedId] || selectedId,
                    number: result.length + 1,
                    stream: streams[selectedId] || "",
                    programs: (programsByChannel[selectedId] || []).slice()
                })
            }
        } else if (m3uChannels.length > 0) {
            for (var m3uIndex = 0; m3uIndex < m3uChannels.length; m3uIndex++) {
                var entry = m3uChannels[m3uIndex]
                var id = entry.id
                result.push({
                    id: id,
                    name: entry.name || names[id] || i18n.tr("Channel"),
                    number: m3uIndex + 1,
                    stream: entry.stream,
                    programs: (programsByChannel[id] || []).slice()
                })
            }
        } else {
            for (var id in names) {
                result.push({
                    id: id,
                    name: names[id] || id,
                    number: result.length + 1,
                    stream: "",
                    programs: (programsByChannel[id] || []).slice()
                })
            }
        }
        for (var channelResult = 0; channelResult < result.length; channelResult++)
            result[channelResult].programs.sort(function (a, b) { return a.start - b.start })
        channels = selectionConfigured ? result : result.slice(0, maxChannels)
        var visibleProgramCount = 0
        for (var visibleIndex = 0; visibleIndex < channels.length; visibleIndex++)
            visibleProgramCount += channels[visibleIndex].programs.length
        hasPrograms = visibleProgramCount > 0
        loading = false
        if (channels.length === 0) {
            statusText = selectionConfigured && selectedChannelIds.length === 0
                    ? i18n.tr("No channel selected. Open the settings to choose the channels to follow.")
                    : i18n.tr("No channel found.")
            statusIsError = !(selectionConfigured && selectedChannelIds.length === 0)
        } else if (!hasPrograms) {
            statusText = i18n.tr("No programme for this period.")
            statusIsError = false
        } else {
            statusText = i18n.tr("%1 channel(s)").arg(channels.length)
            statusIsError = false
        }
    }

    XmlListModel {
        id: epgModel
        source: ""
        query: "/tv/programme"
        XmlRole { name: "channel"; query: "string(@channel)" }
        XmlRole { name: "start"; query: "string(@start)" }
        XmlRole { name: "stop"; query: "string(@stop)" }
        XmlRole { name: "title"; query: "string(title)" }
        XmlRole { name: "description"; query: "string(desc)" }
        onStatusChanged: {
            if (status === XmlListModel.Ready)
                tvGuide.rebuild()
            else if (status === XmlListModel.Error) {
                tvGuide.loading = false
                tvGuide.statusText = i18n.tr("Cannot read the XMLTV guide.")
                tvGuide.statusIsError = true
            }
        }
    }

    XmlListModel {
        id: channelModel
        source: ""
        query: "/tv/channel"
        XmlRole { name: "id"; query: "string(@id)" }
        XmlRole { name: "name"; query: "string(display-name)" }
        onStatusChanged: {
            if (status === XmlListModel.Ready)
                tvGuide.rebuild()
        }
    }

    function openProgram(channel, program) {
        selectedChannel = channel
        selectedProgram = program
        PopupUtils.open(programDialog)
    }

    function programTimeLabel(program) {
        if (!program)
            return ""
        var start = new Date(program.start)
        var end = new Date(program.stop)
        return Qt.formatDateTime(start, "ddd dd/MM HH:mm") + " – "
                + (sameDay(start, end) ? Qt.formatTime(end, "HH:mm")
                                       : Qt.formatDateTime(end, "dd/MM HH:mm"))
    }

    function watchSelectedProgram() {
        if (!selectedChannel || selectedChannel.stream.length === 0)
            return
        // The stream URL comes from a remote m3u playlist: only web and
        // streaming schemes, never file: or another local handler.
        if (UrlGuard.isStreamUrl(selectedChannel.stream))
            Qt.openUrlExternally(selectedChannel.stream)
        else
            console.log("Stream URL refused: " + selectedChannel.stream)
    }

    Component {
        id: programDialog

        Dialog {
            id: programDialogItem
            title: tvGuide.selectedProgram ? tvGuide.selectedProgram.title
                                          : i18n.tr("Programme")
            width: Math.min(tvGuide.width - units.gu(4), units.gu(46))
            __closeOnDismissAreaPress: true

            Flickable {
                width: parent.width
                height: Math.min(detailsColumn.height, units.gu(30))
                contentHeight: detailsColumn.height
                clip: true
                flickableDirection: Flickable.VerticalFlick

                Column {
                    id: detailsColumn
                    width: parent.width
                    spacing: units.gu(0.8)

                    Label {
                        width: parent.width
                        text: tvGuide.selectedChannel ? tvGuide.selectedChannel.name : ""
                        color: "#E95420"
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                    }
                    Label {
                        width: parent.width
                        text: tvGuide.programTimeLabel(tvGuide.selectedProgram)
                        color: "#AEA79F"
                        wrapMode: Text.WordWrap
                    }
                    Label {
                        width: parent.width
                        text: tvGuide.selectedProgram
                              && tvGuide.selectedProgram.description.length > 0
                              ? tvGuide.selectedProgram.description
                              : i18n.tr("No description")
                        color: "#FFFFFF"
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                    }
                }
            }

            Button {
                text: i18n.tr("Watch")
                color: "#0E8420"
                visible: tvGuide.selectedChannel
                         && tvGuide.selectedChannel.stream.length > 0
                onClicked: {
                    PopupUtils.close(programDialogItem)
                    tvGuide.watchSelectedProgram()
                }
            }
            Button {
                text: i18n.tr("Close")
                onClicked: PopupUtils.close(programDialogItem)
            }
        }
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

    Connections {
        target: XmltvHelper
        function onDownloadFinished(tag, status, url, message) {
            if (xmltvCallbacks[tag]) {
                var callback = xmltvCallbacks[tag]
                delete xmltvCallbacks[tag]
                callback(status, url, message)
            }
        }
    }

    Connections {
        target: launchermodular
        function onPageConfigRevisionChanged() {
            if (tvGuide.pageUid.length > 0)
                tvGuide.load()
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

    Item {
        id: timeBar
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            leftMargin: units.gu(1)
            rightMargin: units.gu(1)
        }
        height: units.gu(5)

        Row {
            width: parent.width
            height: parent.height
            spacing: units.gu(1)

            Rectangle {
                width: units.gu(5)
                height: parent.height
                radius: launchermodular.entryBarRadius
                color: "transparent"

                // Same translucent wash as the entry bars (see the entryBar*
                // properties in Main.qml), kept behind the glyph.
                Rectangle {
                    anchors.fill: parent
                    color: launchermodular.settings.backgroundColor
                    opacity: launchermodular.entryBarWashOpacity
                    radius: launchermodular.entryBarRadius
                }

                Icon {
                    anchors.centerIn: parent
                    width: units.gu(2.2)
                    height: width
                    name: "go-previous"
                    color: tvGuide.pageInk
                }
                MouseArea { anchors.fill: parent; onClicked: tvGuide.shiftWindow(-1) }
            }

            Label {
                width: parent.width - units.gu(5) * 3 - units.gu(3)
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                text: tvGuide.windowLabel()
                color: tvGuide.pageInk
                elide: Text.ElideRight
                font.pixelSize: units.gu(1.4)
            }

            Rectangle {
                width: units.gu(5)
                height: parent.height
                radius: launchermodular.entryBarRadius
                color: "transparent"

                // Same translucent wash as the entry bars, kept behind the glyph.
                Rectangle {
                    anchors.fill: parent
                    color: launchermodular.settings.backgroundColor
                    opacity: launchermodular.entryBarWashOpacity
                    radius: launchermodular.entryBarRadius
                }

                Icon {
                    anchors.centerIn: parent
                    width: units.gu(2.2)
                    height: width
                    name: "go-next"
                    color: tvGuide.pageInk
                }
                MouseArea { anchors.fill: parent; onClicked: tvGuide.shiftWindow(1) }
            }

            Rectangle {
                width: units.gu(5)
                height: parent.height
                radius: launchermodular.entryBarRadius
                color: "transparent"

                // Same translucent wash as the entry bars, kept behind the label.
                Rectangle {
                    anchors.fill: parent
                    color: launchermodular.settings.backgroundColor
                    opacity: launchermodular.entryBarWashOpacity
                    radius: launchermodular.entryBarRadius
                }

                Label {
                    anchors.centerIn: parent
                    text: i18n.tr("Now")
                    color: "#E95420"
                    font.pixelSize: units.gu(1.2)
                    font.bold: true
                }
                MouseArea { anchors.fill: parent; onClicked: tvGuide.goToNow() }
            }
        }
    }

    Label {
        id: statusLabel
        anchors { top: timeBar.bottom; left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: visible ? units.gu(4) : 0
        verticalAlignment: Text.AlignVCenter
        text: tvGuide.statusText
        color: tvGuide.statusIsError ? "#E95420" : tvGuide.inkAlpha(0.65)
        // Same as the other pages: wrap the (long) configuration messages
        // instead of cutting them.
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        // When there is nothing to show (no channel, or no programme for
        // this period), the same information is already displayed centred in
        // the page (the Labels below): showing both reads as a duplicate. The
        // status line only complements a guide that has programmes (channel
        // count) or reports an error while data is displayed.
        visible: text.length > 0 && !(!tvGuide.loading && !tvGuide.hasPrograms)
    }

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
                                    color: tvGuide.inkAlpha(0.65)
                                    font.pixelSize: units.gu(1.3)
                                }
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: units.dp(1); color: tvGuide.inkAlpha(0.28) }
                            }
                        }
                    }

                    Column {
                        y: tvGuide.headerHeight
                        width: parent.width
                        Repeater {
                            model: tvGuide.channels
                            Item {
                                id: channelRow
                                width: parent.width
                                height: tvGuide.rowHeight
                                property var channelData: modelData
                                Rectangle {
                                    anchors.fill: parent
                                    color: index % 2 === 0 ? tvGuide.inkAlpha(0.05) : "transparent"
                                }
                                Repeater {
                                    model: channelRow.channelData.programs
                                    Rectangle {
                                        x: tvGuide.programX(modelData.start)
                                        y: units.gu(0.6)
                                        width: tvGuide.programWidth(modelData.start, modelData.stop)
                                        height: parent.height - units.gu(1.2)
                                        radius: units.gu(0.5)
                                        color: index % 2 === 0 ? "#394A5A" : "#4A3940"
                                        border.width: units.dp(1)
                                        border.color: tvGuide.inkAlpha(0.28)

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
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: tvGuide.openProgram(channelRow.channelData, modelData)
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
                                    : i18n.tr("No channel to display. Open the settings to choose the channels to follow and configure the XMLTV source.")
        color: launchermodular.settings.textColor
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: !tvGuide.loading && tvGuide.channels.length > 0 && !tvGuide.hasPrograms
        text: i18n.tr("No programme for this period. Use the arrows to move to another time window.")
        color: tvGuide.inkAlpha(0.65)
    }
}
