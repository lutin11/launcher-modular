import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import NetworkHelper 1.0
import XmltvHelper 1.0
import QtQuick.XmlListModel 2.12
import "../components"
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

    // Shared header contract (see Main.qml). "loading" is what says a fetch is
    // in flight (see the sync contract below): like Rss.qml, the button is
    // inert and greyed while a request lasts, so two presses cannot put two
    // answers on top of each other. Every exit of the flow sets loading back
    // to false — success, download error, model error, page left mid-request
    // (NetworkHelper still answers here) — so the button never stays locked.
    readonly property string headerTitle: i18n.tr("TV guide")
    readonly property var headerActions: [
        { icon: "reload", name: i18n.tr("Reload"),
          // Not before the page holds its key (see TvHeadend.qml): the uid is
          // injected after the page exists, and an ask with no name is dropped
          // by the engine rather than served under a key shared with the other
          // guide pages.
          enabled: !tvGuide.loading && tvGuide.syncKey.length > 0,
          activeColor: (tvGuide.loading || tvGuide.syncKey.length === 0)
                       ? "#80AEA79F" : "#E95420",
          action: function() { launchermodular.dataSync.now(tvGuide.syncKey) } }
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
    // Local cached file URL per remote icon URL, filled by XmltvHelper:
    // images are downloaded sequentially (Wikimedia answers 429 to bursts)
    // and rendered from disk, so QQuickImage never requests the remote host.
    property var iconFiles: ({})
    property var m3uChannels: []
    property var callbacks: ({})
    property int requestCounter: 0
    property var selectedChannelIds: []
    property bool selectionConfigured: false
    property var xmltvCallbacks: ({})
    property int xmltvRequestCounter: 0
    // The XmlListModel cannot parse national feeds (hundreds of megabytes):
    // the models read the copy filtered to the current window (XmltvHelper
    // slim()). slimTag is the last request asked for; a later answer to an
    // older tag is ignored. slimFailed falls back to the unfiltered file.
    property string slimTag: ""
    property bool slimFailed: false
    property bool xmltvDownloading: false
    property string xmltvDownloadingUrl: ""
    // Maximum age of the guide file on disk before a pass downloads a new one.
    // The maintainer fixed this at one day on 27 December (D9), and it is the
    // one remote source of the launcher that does NOT follow
    // dataSync.periodMs. The engine keeps deciding *when* this page is asked to
    // refresh — that part of the uniformisation stands — but a guide body is
    // the opposite of every other source here: grids are published in advance,
    // and one pass writes the whole decompressed file, several hundreds of
    // megabytes. Following a one-hour period therefore meant 24 full downloads
    // and 24 full writes to flash a day for a page kept next to the screen.
    // A user who wants today's last-minute change has the "Reload" button, and
    // any pass the engine makes while the user asked for one is forced: both
    // bypass this age (see tvGuide.forced in loadXmltv()).
    readonly property int guideMaxAgeSeconds: 24 * 60 * 60
    property var selectedChannel: null
    property var selectedProgram: null
    // Horloge de la page : rafraîchie chaque minute par nowTimer, elle place
    // le trait "maintenant" et met en évidence les programmes en cours.
    property real nowTime: 0

    // Icône au-dessus du nom : la colonne descend de gu(9) à gu(6) sans
    // réduire la largeur du nom (≈ 5,4 gu), la grille gagne 3 gu.
    readonly property real channelColumnWidth: units.gu(6)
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
        // La donnee est cherchée par uid : la position de cette page bouge
        // quand une autre est deplacee ou retiree, son identite non.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        if (data && typeof data === "object")
            return data
        return ({})
    }

    function localeCountry() {
        var parts = Qt.locale().name.split("_")
        return parts.length > 1 ? parts[1].toUpperCase() : ""
    }

    function load() {
        var config = pageConfig()
        loadedConfig = configSignature(config)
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
        // The filtered file only holds the previous window: ask for the new
        // one (which reloads the models and rebuilds through statusChanged).
        requestWindow()
    }

    function goToNow() {
        resetWindow()
        requestWindow()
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
        // Always hand out an URL that changes: when the filtered file is
        // replaced in place (new download for another window, corrected
        // guide), XmlListModel deduplicates the source string and reload()
        // itself keeps the previously parsed elements (measured: models
        // stayed empty after the file on disk was fixed, until restart).
        // The query parameter is ignored when the file is read, it only
        // forces a fresh read.
        var fresh = url + (url.indexOf("?") === -1 ? "?" : "&") + "t=" + Date.now()
        epgModel.source = fresh
        channelModel.source = fresh
    }

    // XMLTV files may be served as plain XML, gzip or zip. XmlListModel cannot
    // open compressed files, so XmltvHelper decompresses to the cache and the
    // models read the resulting local XML. A cached file is shown immediately;
    // it is refreshed in the background when it is older than
    // guideMaxAgeSeconds.
    function loadXmltv() {
        if (XmltvHelper.hasCache(xmltvUrl, 0))
            requestWindow()

        // A period of "never" is expressed as an age nothing reaches, so an
        // existing file is kept and only the reload button below fetches a new
        // one. With no file at all the page would stay empty: it downloads in
        // that case whatever the period says.
        //
        // A forced pass always downloads: that is the reload button, and the
        // pull-to-refresh — the one day below never stands between the user and
        // the guide they just asked for.
        var maxAge = launchermodular.dataSync.periodMs === 0
                ? 2147483647
                : tvGuide.guideMaxAgeSeconds
        if (tvGuide.forced || !XmltvHelper.hasCache(xmltvUrl, maxAge))
            downloadXmltv()
    }

    // Feeds a XmlListModel-friendly file for the current time window: the
    // filtered copy built by XmltvHelper (small), or the unfiltered cache
    // when filtering failed (see onSlimFinished).
    function requestWindow() {
        if (!XmltvHelper.hasCache(xmltvUrl, 0))
            return // downloadXmltv() is running and calls this back on success
        if (slimFailed) {
            setXmltvSource(XmltvHelper.cachedUrl(xmltvUrl))
            return
        }
        xmltvRequestCounter++
        slimTag = "xmltv-slim-" + xmltvRequestCounter
        XmltvHelper.slim(slimTag, xmltvUrl, windowStart, windowEnd)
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
            requestWindow()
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
                var logoMatch = line.match(/tvg-logo="([^"]*)"/i)
                var comma = line.lastIndexOf(",")
                pending = {
                    id: idMatch ? idMatch[1] : "",
                    name: nameMatch && nameMatch[1].length > 0
                          ? nameMatch[1]
                          : (comma >= 0 ? line.substring(comma + 1).trim() : ""),
                    group: groupMatch ? groupMatch[1] : "",
                    logo: logoMatch ? logoMatch[1] : "",
                    stream: ""
                }
            } else if (line.length > 0 && line.charAt(0) !== "#" && pending) {
                pending.stream = line
                list.push(pending)
                pending = null
            }
            // La liste complète est nécessaire pour retrouver les chaînes que
            // le guide XMLTV couvre (rebuild() les place en tête) ; la borne
            // ne protège que des playlists pathologiques.
            if (!selectionConfigured && list.length >= 1500)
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

    // Rapproche les identifiants de chaînes des deux sources : iptv-org écrit
    // « TF1.fr@SD », XMLTV écrit « TF1.fr ». Sans cette normalisation aucun
    // programme ne rejoint sa chaîne et la grille reste vide.
    function channelKey(id) {
        var text = String(id || "")
        var at = text.indexOf("@")
        if (at >= 0)
            text = text.substring(0, at)
        return text.toLowerCase()
    }

    function rebuild() {
        if (xmltvUrl.length === 0)
            return
        var names = ({})
        var icons = ({})
        for (var channelIndex = 0; channelIndex < channelModel.count; channelIndex++) {
            var channel = channelModel.get(channelIndex)
            names[channelKey(channel.id)] = channel.name
            if (channel.icon && channel.icon.length > 0)
                icons[channelKey(channel.id)] = channel.icon
        }
        var streams = ({})
        for (var streamIndex = 0; streamIndex < m3uChannels.length; streamIndex++) {
            var streamEntry = m3uChannels[streamIndex]
            if (streamEntry.id)
                streams[channelKey(streamEntry.id)] = streamEntry.stream
        }
        var programsByChannel = ({})
        for (var programIndex = 0; programIndex < epgModel.count; programIndex++) {
            var program = epgModel.get(programIndex)
            var start = xmltvTime(program.start)
            var stop = xmltvTime(program.stop)
            if (!start || !stop || stop <= start || stop < windowStart || start > windowEnd)
                continue
            var key = channelKey(program.channel)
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
                    name: names[channelKey(selectedId)] || selectedId,
                    number: result.length + 1,
                    stream: streams[channelKey(selectedId)] || "",
                    icon: icons[channelKey(selectedId)] || "",
                    programs: (programsByChannel[channelKey(selectedId)] || []).slice()
                })
            }
        } else if (m3uChannels.length > 0) {
            // Les chaînes couvertes par le guide sont placées en tête : la
            // grille est limitée à maxChannels et une playlist IPTV contient
            // souvent beaucoup plus de flux que le guide n'en connaît (sinon
            // la grille affiche des lignes vides).
            var withGuide = []
            var withoutGuide = []
            for (var m3uIndex = 0; m3uIndex < m3uChannels.length; m3uIndex++) {
                var entry = m3uChannels[m3uIndex]
                var entryId = entry.id
                var row = {
                    id: entryId,
                    name: entry.name || names[channelKey(entryId)] || i18n.tr("Channel"),
                    number: m3uIndex + 1,
                    stream: entry.stream,
                    // Logo M3U (tvg-logo) ; à défaut l'icône XMLTV de la chaîne.
                    icon: entry.logo || icons[channelKey(entryId)] || "",
                    programs: (programsByChannel[channelKey(entryId)] || []).slice()
                }
                if (row.programs.length > 0)
                    withGuide.push(row)
                else
                    withoutGuide.push(row)
            }
            result = withGuide.concat(withoutGuide)
        } else {
            // Clés déjà normalisées (channelKey) dans names/icons, donc le
            // rapprochement avec programsByChannel se fait sans re-normaliser.
            for (var id in names) {
                result.push({
                    id: id,
                    name: names[id] || id,
                    number: result.length + 1,
                    stream: "",
                    icon: icons[id] || "",
                    programs: (programsByChannel[id] || []).slice()
                })
            }
        }
        for (var channelResult = 0; channelResult < result.length; channelResult++)
            result[channelResult].programs.sort(function (a, b) { return a.start - b.start })
        channels = selectionConfigured ? result : result.slice(0, maxChannels)
        var files = ({})
        for (var iconIndex = 0; iconIndex < channels.length; iconIndex++) {
            var channelIcon = channels[iconIndex].icon
            if (!channelIcon)
                continue
            var localIcon = XmltvHelper.requestIcon(channelIcon)
            if (localIcon.length > 0)
                files[channelIcon] = localIcon
        }
        iconFiles = files
        var visibleProgramCount = 0
        for (var visibleIndex = 0; visibleIndex < channels.length; visibleIndex++)
            visibleProgramCount += channels[visibleIndex].programs.length
        if (DEBUG_MODE)
            console.log("TvGuide: channelModel=" + channelModel.count
                        + " epgModel=" + epgModel.count
                        + " m3u=" + m3uChannels.length
                        + " lignes=" + channels.length
                        + " programmes affiches=" + visibleProgramCount)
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
        XmlRole { name: "icon"; query: "string(icon/@src)" }
        onStatusChanged: {
            if (status === XmlListModel.Ready)
                tvGuide.rebuild()
        }
    }

    function openProgram(channel, program) {
        selectedChannel = channel
        selectedProgram = program
        programDialogItem.open()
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
            console.warn("Stream URL refused: " + selectedChannel.stream)
    }

    // In-page card: a Dialog opened through PopupUtils would be painted by
    // the window Overlay and rotated by 90° on desktop (see CardDialog).
    CardDialog {
        id: programDialogItem

        title: tvGuide.selectedProgram ? tvGuide.selectedProgram.title
                                       : i18n.tr("Programme")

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

        buttons: [
            Button {
                text: i18n.tr("Watch")
                color: "#0E8420"
                visible: tvGuide.selectedChannel
                         && tvGuide.selectedChannel.stream.length > 0
                onClicked: {
                    programDialogItem.close()
                    tvGuide.watchSelectedProgram()
                }
            },
            Button {
                text: i18n.tr("Close")
                onClicked: programDialogItem.close()
            }
        ]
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

    Connections {
        target: XmltvHelper
        onDownloadFinished: {
            if (xmltvCallbacks[tag]) {
                var callback = xmltvCallbacks[tag]
                delete xmltvCallbacks[tag]
                callback(status, url, message)
            }
        }
        onIconReady: {
            var files = ({})
            for (var key in tvGuide.iconFiles)
                files[key] = tvGuide.iconFiles[key]
            files[remoteUrl] = localUrl
            tvGuide.iconFiles = files
        }
        onSlimFinished: {
            if (tag !== tvGuide.slimTag)
                return
            if (message.length > 0 || url.length === 0) {
                // The filtered file could not be built: fall back to the
                // unfiltered cache (slower to parse, but correct).
                tvGuide.slimFailed = true
                if (XmltvHelper.hasCache(tvGuide.xmltvUrl, 0))
                    tvGuide.setXmltvSource(XmltvHelper.cachedUrl(tvGuide.xmltvUrl))
                else {
                    tvGuide.loading = false
                    tvGuide.statusText = i18n.tr("Cannot read the XMLTV guide.")
                    tvGuide.statusIsError = true
                }
                return
            }
            tvGuide.slimFailed = false
            tvGuide.setXmltvSource(url)
        }
    }

    Connections {
        target: launchermodular
        onPageConfigRevisionChanged: {
            if (tvGuide.pageUid.length > 0)
                tvGuide.load()
        }
    }

    // Scheduling contract (qml/helpers/DataSync.qml): one key per page, since
    // each guide page has its own XMLTV address, and the uid is what tells two
    // guide pages apart. "loading" is what says a fetch is going on, so the
    // answer to the engine follows it wherever the flow ends (no guide
    // configured, download failure, models filled).
    // Inside onPageUidChanged the syncKey binding has not been re-evaluated
    // yet (measured with qmlscene: the handler still reads ""): subscribe()
    // rebuilds the key from pageUid instead of reading syncKey.
    function currentSyncKey() {
        return launchermodular.dataSync.tvGuideKey(tvGuide.pageUid)
    }
    readonly property string syncKey: currentSyncKey()
    property string subscribedKey: ""
    property bool forced: false
    property var syncFinir: null

    function finishSync() {
        var finir = tvGuide.syncFinir
        tvGuide.syncFinir = null
        if (!finir)
            return
        finir(!tvGuide.statusIsError, tvGuide.statusIsError ? tvGuide.statusText : "")
    }

    onLoadingChanged: {
        if (loading)
            return
        // A forced run only forces its own pass.
        forced = false
        finishSync()
    }

    function subscribe() {
        // Same reason as in NextcloudFolders.qml: Main.qml injects the uid just
        // after the page exists, and a subscription made before that belongs to
        // a key the final page does not hold.
        if (tvGuide.pageUid.length === 0)
            return
        var key = tvGuide.currentSyncKey()
        if (key.length === 0)
            return
        if (tvGuide.subscribedKey.length > 0 && tvGuide.subscribedKey !== key)
            launchermodular.dataSync.unregister(tvGuide.subscribedKey, tvGuide)
        launchermodular.dataSync.register(key, tvGuide,
                                          function (finir, isForced) {
                                              // Asking for the guide, not reporting
                                              // on it. Until now this handler closed
                                              // the run when no request was going on,
                                              // which made both the periodic pass and
                                              // the "Reload" button a lie: the engine
                                              // recorded a success at that instant, so
                                              // the guide on screen kept its age and
                                              // the next pass waited a full period.
                                              //
                                              // "forced" is set first: loadXmltv()
                                              // reads it to decide whether a cached
                                              // guide may answer (hasCache).
                                              tvGuide.forced = isForced === true
                                              tvGuide.syncFinir = finir
                                              if (tvGuide.loading) {
                                                  // A pass is already going on - the
                                                  // page loaded itself on creation.
                                                  // Adopt it: it will close this run
                                                  // through onLoadingChanged, and a
                                                  // second download of a guide that
                                                  // can weigh hundreds of megabytes
                                                  // is exactly what the launcher must
                                                  // never do.
                                                  return
                                              }
                                              tvGuide.load()
                                              // Nothing was started (no XMLTV URL
                                              // configured): no "loading" transition
                                              // will ever come, so this page answers
                                              // for itself instead of holding the
                                              // queue until the watchdog fires.
                                              if (!tvGuide.loading)
                                                  tvGuide.finishSync()
                                          }, 0)
        tvGuide.subscribedKey = key
    }

    Component.onCompleted: {
        load()
        subscribe()
    }

    // Only a key this instance actually claimed (see NextcloudFolders.qml): a
    // page destroyed before its uid arrives never subscribed.
    Component.onDestruction: {
        if (tvGuide.subscribedKey.length > 0)
            launchermodular.dataSync.unregister(tvGuide.subscribedKey, tvGuide)
    }

    // The uid arrives after the page is created: the key changes with it.
    onPageUidChanged: {
        load()
        subscribe()
    }

    // « Save » in this page's settings has to show its result without waiting
    // for a restart (measured on the device, 27 December, for the Nextcloud
    // folders page: a saved setting was only read at the next start). Same hook
    // as qml/pages/Kodi.qml and TvHeadend.qml.
    //
    // The revision counts every page of the launcher, and load() downloads a
    // guide: the fields this page reads are compared, so saving another page's
    // settings costs no request here.
    property int configRevision: launchermodular.pageConfigRevision
    property string loadedConfig: ""

    function configSignature(config) {
        return [config.iptvCountry, config.iptvM3uUrl, config.xmltvUrl,
                config.tvGuideHours, config.tvGuideChannels,
                Array.isArray(config.tvGuideChannelIds)
                ? config.tvGuideChannelIds.join(",") : ""].join("\n")
    }

    onConfigRevisionChanged: {
        var mine = configSignature(pageConfig())
        if (mine === tvGuide.loadedConfig)
            return
        tvGuide.load()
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

    // Pure local clock: it moves the "now" line and highlights the running
    // programmes, it fetches nothing. The pager keeps neighbouring pages
    // alive (Main.qml), so a timer running "always" wakes for a screen nobody
    // looks at: bound to visible, it stops with the page and triggeredOnStart
    // fires again the moment the page reappears, giving back a correct time
    // on arrival (same hook as Clock.qml's onVisibleChanged).
    Timer {
        id: nowTimer
        interval: 60000
        running: tvGuide.visible
        repeat: true
        triggeredOnStart: true
        // Nothing else prints here, so this is the only way to see on a device
        // that the timer really stops when the page is not the current entry
        // (task 4.2 of docs/work/refacto-qualite). DEBUG_MODE only.
        onRunningChanged: if (DEBUG_MODE)
            console.log("TvGuide: minuteur maintenant " + (running ? "demarre" : "arrete"))
        onTriggered: tvGuide.nowTime = Date.now()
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
                    color: launchermodular.surfaceColor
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
                    color: launchermodular.surfaceColor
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
                    color: launchermodular.surfaceColor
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
                        // Icône de la chaîne au-dessus du nom : la colonne
                        // reste étroite au profit de la grille.
                        Column {
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: units.gu(0.2)
                            Image {
                                id: guideChannelIcon
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: visible ? units.gu(2.5) : 0
                                height: units.gu(2.5)
                                fillMode: Image.PreserveAspectFit
                                source: tvGuide.iconFiles[modelData.icon] || ""
                                // Une icône distante peut être absente ou ne pas
                                // charger : seul le nom reste, centré.
                                visible: status === Image.Ready
                            }
                            Label {
                                anchors { left: parent.left; right: parent.right; leftMargin: units.gu(0.3); rightMargin: units.gu(0.3) }
                                horizontalAlignment: Text.AlignHCenter
                                text: (modelData.number ? modelData.number + " " : "") + modelData.name
                                color: launchermodular.settings.textColor
                                elide: Text.ElideRight
                                font.pixelSize: units.gu(1.5)
                            }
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
                                        id: guideProgramBar
                                        // Programme en cours : surbrillance
                                        // façon maquette — fond orange clair
                                        // translucide, bordure orange, barre
                                        // légèrement rehaussée (horloge nowTime).
                                        readonly property bool live: modelData.start <= tvGuide.nowTime
                                                && tvGuide.nowTime < modelData.stop
                                        x: tvGuide.programX(modelData.start)
                                        y: live ? units.gu(0.2) : units.gu(0.6)
                                        // start avant la fenêtre : x est borné à 0,
                                        // la largeur doit partir de windowStart, sinon
                                        // la barre déborde sur la suivante.
                                        width: tvGuide.programWidth(Math.max(modelData.start, windowStart), modelData.stop)
                                        height: parent.height - (live ? units.gu(0.4) : units.gu(1.2))
                                        z: live ? 1 : 0
                                        radius: units.gu(0.5)
                                        color: live ? Qt.rgba(0.914, 0.329, 0.125, 0.35)
                                                    : (index % 2 === 0 ? "#394A5A" : "#4A3940")
                                        border.width: live ? units.dp(2) : units.dp(1)
                                        border.color: live ? "#E95420"
                                                           : tvGuide.inkAlpha(0.28)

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

                    // Trait vertical de l'heure courante, déplacé par
                    // l'horloge nowTime ; visible seulement dans la fenêtre.
                    Rectangle {
                        readonly property real nowX: (tvGuide.nowTime - windowStart)
                                / (windowEnd - windowStart) * tvGuide.timeWidth
                        visible: nowX >= 0 && nowX <= tvGuide.timeWidth
                        x: nowX
                        y: tvGuide.headerHeight
                        width: units.dp(2)
                        height: parent.height - tvGuide.headerHeight
                        color: "#E95420"
                        z: 1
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
