import QtQuick 2.12
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import XmltvHelper 1.0
import "../../components"

// Settings of one TV guide page. The XMLTV file supplies both the programme
// grid and the list of channels the user chooses to follow. The file may be
// plain XML, gzip or zip; XmltvHelper downloads and decompresses it.
SettingsPage {
    id: pageSettings

    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string tvGuidePageName: i18n.tr("tv guide")

    property string statusText: ""
    property bool statusIsError: false

    // Channel selection. selectedIds is reassigned on every change so the
    // checkboxes and the selected count stay in sync.
    property var channels: []
    property var filteredChannels: []
    property var selectedIds: []
    property var selectedMap: ({})
    property bool selectionConfigured: false
    property bool selectionTouched: false
    property string channelsSourceUrl: ""
    property string channelFilter: ""
    property string channelsStatus: ""
    property bool channelsError: false
    property bool channelsLoading: false
    property int channelRequestCounter: 0
    property var channelCallbacks: ({})

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        // Le repli « avant les uid » est resolu par identite : une page
        // deplacee ou decalee doit relire ses donnees a elle.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        if (data && typeof data === "object")
            return data
        return ({})
    }

    function loadConfig() {
        var config = pageConfig()
        var region = Qt.locale().name.split("_").length > 1
                ? Qt.locale().name.split("_")[1].toUpperCase() : ""
        countryField.text = config.iptvCountry || region
        m3uField.text = config.iptvM3uUrl || ""
        xmltvField.text = config.xmltvUrl || ""
        hoursField.text = String(config.tvGuideHours || 6)
        channelsField.text = String(config.tvGuideChannels || 12)

        selectionConfigured = Array.isArray(config.tvGuideChannelIds)
        selectedIds = selectionConfigured ? config.tvGuideChannelIds.slice() : []
        selectionTouched = false
        refreshSelectedMap()
        channelsStatus = selectedIds.length > 0
                ? i18n.tr("%1 channel(s) selected. Load the list to change the selection.").arg(selectedIds.length)
                : i18n.tr("Load the channel list to choose the channels to follow.")
    }

    function saveConfig() {
        var hours = Math.max(1, Math.min(48, parseInt(hoursField.text) || 6))
        var channelsLimit = Math.max(1, Math.min(200, parseInt(channelsField.text) || 12))
        var config = {
            "iptvCountry": countryField.text.trim().toUpperCase(),
            "iptvM3uUrl": m3uField.text.trim(),
            "xmltvUrl": xmltvField.text.trim(),
            "tvGuideHours": hours,
            "tvGuideChannels": channelsLimit
        }
        if (selectionConfigured || selectionTouched)
            config.tvGuideChannelIds = selectedIds.slice()
        launchermodular.setPageConfig(pageUid, config)
    }

    function refreshSelectedMap() {
        var map = ({})
        for (var index = 0; index < selectedIds.length; index++)
            map[selectedIds[index]] = true
        selectedMap = map
    }

    function applyChannels(list, sourceUrl) {
        channels = list.slice()
        channelsSourceUrl = sourceUrl
        if (!selectionConfigured) {
            var allIds = []
            for (var index = 0; index < channels.length; index++)
                allIds.push(channels[index].id)
            selectedIds = allIds
            refreshSelectedMap()
        }
        rebuildFiltered()
        channelsStatus = channels.length === 0
                ? i18n.tr("No channel found in the XMLTV file.")
                : i18n.tr("%1 channel(s) available.").arg(channels.length)
        channelsError = channels.length === 0
    }

    function setSelectedIds(ids) {
        selectedIds = ids.slice()
        selectionTouched = true
        refreshSelectedMap()
    }

    function toggleChannel(id, checked) {
        var next = selectedIds.slice()
        var index = next.indexOf(id)
        if (checked && index < 0)
            next.push(id)
        else if (!checked && index >= 0)
            next.splice(index, 1)
        setSelectedIds(next)
    }

    function selectAllChannels() {
        var ids = []
        for (var index = 0; index < channels.length; index++)
            ids.push(channels[index].id)
        setSelectedIds(ids)
    }

    function clearChannels() {
        setSelectedIds([])
    }

    function rebuildFiltered() {
        var term = channelFilter.toLowerCase()
        var result = []
        for (var index = 0; index < channels.length; index++) {
            var channel = channels[index]
            if (term.length === 0
                    || String(channel.name).toLowerCase().indexOf(term) !== -1
                    || String(channel.id).toLowerCase().indexOf(term) !== -1)
                result.push(channel)
        }
        filteredChannels = result
    }

    function loadChannels(forceDownload) {
        var url = xmltvField.text.trim()
        if (url.length === 0) {
            channelsStatus = i18n.tr("Enter the XMLTV guide URL first.")
            channelsError = true
            return
        }
        if (channelsLoading)
            return

        if (!forceDownload && XmltvHelper.hasCache(url, 0)) {
            var cachedChannels = XmltvHelper.channels(url)
            applyChannels(cachedChannels, url)
            return
        }

        channelsLoading = true
        channelsStatus = i18n.tr("Downloading the channel list…")
        channelsError = false
        channelRequestCounter++
        var tag = "xmltv-settings-" + channelRequestCounter
        channelCallbacks[tag] = function (status, cachedUrl, message) {
            channelsLoading = false
            if (message.length > 0 || cachedUrl.length === 0) {
                channelsStatus = status === 0
                        ? i18n.tr("Cannot download the channel list: %1").arg(message)
                        : i18n.tr("Cannot download the channel list (HTTP %1).").arg(status)
                channelsError = true
                return
            }
            var list = XmltvHelper.channels(url)
            if (list.length === 0) {
                channelsStatus = i18n.tr("No channel found in the XMLTV file.")
                channelsError = true
                return
            }
            applyChannels(list, url)
        }
        XmltvHelper.download(tag, url)
    }

    function sourceChanged() {
        if (channelsSourceUrl.length > 0 && xmltvField.text.trim() !== channelsSourceUrl) {
            channels = []
            filteredChannels = []
            channelsSourceUrl = ""
            selectedIds = []
            selectionConfigured = false
            selectionTouched = false
            refreshSelectedMap()
            channelsStatus = i18n.tr("The XMLTV source changed. Load the channel list again.")
            channelsError = false
        }
    }

    // The handler keeps the "onDownloadFinished:" form on purpose: the
    // "function onDownloadFinished()" syntax only exists from Qt 5.15 and
    // silently connects nothing under Qt 5.12 (20.04). Qt 5.15 therefore logs
    // a deprecation warning, which is accepted (see docs/ARCHITECTURE.md §2).
    Connections {
        target: XmltvHelper
        onDownloadFinished: {
            if (channelCallbacks[tag]) {
                var callback = channelCallbacks[tag]
                delete channelCallbacks[tag]
                callback(status, url, message)
            }
        }
    }

    headerTitle: i18n.tr("TV guide settings")
    backHandler: function() {
        saveConfig()
        pageStack.pop()
    }

    Component.onCompleted: {
        loadConfig()
        if (xmltvField.text.trim().length > 0
                && XmltvHelper.hasCache(xmltvField.text.trim(), 0))
            loadChannels(false)
    }

    SettingsSection {
        title: i18n.tr("Internet sources")
        description: i18n.tr("The IPTV playlist supplies the streams; the XMLTV guide supplies the programmes and the channel list.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.2)

                Label { text: i18n.tr("Country code"); color: "#FFFFFF" }
                LauncherTextField {
                    id: countryField
                    width: parent.width
                    placeholderText: "FR"
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhUppercaseOnly
                }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("When the playlist URL is empty, the public iptv-org playlist for this country is used.")
                }

                Label { text: i18n.tr("IPTV playlist (M3U)"); color: "#FFFFFF" }
                LauncherTextField {
                    id: m3uField
                    width: parent.width
                    placeholderText: "https://example.org/channels.m3u"
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText
                }

                Label { text: i18n.tr("XMLTV programme guide"); color: "#FFFFFF" }
                LauncherTextField {
                    id: xmltvField
                    width: parent.width
                    placeholderText: "https://example.org/guide.xml"
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText
                    onTextChanged: pageSettings.sourceChanged()
                }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("Plain XML, gzip (.xml.gz) and zip (.zip) files are supported. Channel ids are matched with the tvg-id values of the M3U playlist.")
                }

                Label { text: i18n.tr("Window length (hours)"); color: "#FFFFFF" }
                LauncherTextField {
                    id: hoursField
                    width: parent.width
                    inputMethodHints: Qt.ImhDigitsOnly
                }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("The guide opens on the current hour. Use the arrows above the grid to move by this many hours; the Now button returns to the current time.")
                }

                Label { text: i18n.tr("Maximum channels (when no selection)"); color: "#FFFFFF" }
                LauncherTextField {
                    id: channelsField
                    width: parent.width
                    inputMethodHints: Qt.ImhDigitsOnly
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Channels to follow")
        description: i18n.tr("Select the XMLTV channels displayed by this page. Without a saved selection, the guide shows up to the configured maximum number of channels.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                Row {
                    width: parent.width
                    spacing: units.gu(1)
                    Button {
                        width: (parent.width - units.gu(1)) / 2
                        text: i18n.tr("Load channels")
                        color: "#0E8420"
                        enabled: !pageSettings.channelsLoading
                        onClicked: pageSettings.loadChannels(false)
                    }
                    Button {
                        width: (parent.width - units.gu(1)) / 2
                        text: i18n.tr("Refresh")
                        enabled: !pageSettings.channelsLoading
                        onClicked: pageSettings.loadChannels(true)
                    }
                }

                LauncherTextField {
                    id: channelSearch
                    width: parent.width
                    visible: pageSettings.channels.length > 0
                    placeholderText: i18n.tr("Search a channel")
                    inputMethodHints: Qt.ImhNoPredictiveText
                    onTextChanged: {
                        pageSettings.channelFilter = text
                        pageSettings.rebuildFiltered()
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: pageSettings.channelsError ? "#E95420" : "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: pageSettings.channelsStatus
                }

                Label {
                    width: parent.width
                    visible: pageSettings.channels.length > 0
                    color: "#FFFFFF"
                    text: i18n.tr("%1 channel(s) selected").arg(pageSettings.selectedIds.length)
                }

                ListView {
                    id: channelList
                    width: parent.width
                    visible: pageSettings.filteredChannels.length > 0
                    height: Math.min(pageSettings.filteredChannels.length * units.gu(5), units.gu(45))
                    model: pageSettings.filteredChannels
                    clip: true
                    spacing: 0
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Item {
                        width: channelList.width
                        height: units.gu(5)

                        CheckBox {
                            id: channelCheck
                            anchors {
                                left: parent.left
                                verticalCenter: parent.verticalCenter
                            }
                            width: units.gu(6)
                            checked: pageSettings.selectedMap[modelData.id] === true
                            onCheckedChanged: {
                                if (checked !== (pageSettings.selectedMap[modelData.id] === true))
                                    pageSettings.toggleChannel(modelData.id, checked)
                            }
                        }

                        Column {
                            anchors {
                                left: channelCheck.right
                                right: parent.right
                                rightMargin: units.gu(1)
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: units.gu(0.2)
                            Label {
                                width: parent.width
                                text: modelData.name
                                color: "#FFFFFF"
                                elide: Text.ElideRight
                            }
                            Label {
                                width: parent.width
                                visible: text.length > 0 && text !== modelData.name
                                text: modelData.id
                                color: "#AEA79F"
                                font.pixelSize: units.gu(1.2)
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            anchors {
                                left: parent.left
                                right: parent.right
                                bottom: parent.bottom
                            }
                            height: units.dp(1)
                            color: "#1AFFFFFF"
                        }
                    }
                }

                Label {
                    width: parent.width
                    visible: pageSettings.channels.length > 0
                            && pageSettings.filteredChannels.length === 0
                    text: i18n.tr("No channel matches the search.")
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                }

                Row {
                    width: parent.width
                    spacing: units.gu(1)
                    visible: pageSettings.channels.length > 0
                    Button {
                        width: (parent.width - units.gu(1)) / 2
                        text: i18n.tr("Select all")
                        onClicked: pageSettings.selectAllChannels()
                    }
                    Button {
                        width: (parent.width - units.gu(1)) / 2
                        text: i18n.tr("Select none")
                        onClicked: pageSettings.clearChannels()
                    }
                }
            }
        }
    }

    SettingsCard {
        Column {
            width: parent.width
            spacing: units.gu(1)

            Button {
                width: parent.width
                text: i18n.tr("Save")
                color: "#0E8420"
                onClicked: {
                    pageSettings.saveConfig()
                    pageSettings.statusText = i18n.tr("Saved")
                    pageSettings.statusIsError = false
                }
            }

            Label {
                width: parent.width
                visible: text.length > 0
                wrapMode: Text.WordWrap
                color: pageSettings.statusIsError ? "#E95420" : "#AEA79F"
                text: pageSettings.statusText
            }
        }
    }
}
