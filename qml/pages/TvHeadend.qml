import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0
import "../components"
import "../helpers/HttpAuth.js" as HttpAuth

// TVHeadend 4.3 guide and recordings, accessed through its HTTP API.
Item {
    id: tvheadend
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

    // Shared header contract (see Main.qml). "loading" is what says a request
    // is in flight: like Rss.qml, the button is inert and greyed until the
    // answer arrives, so two presses cannot overlap. loadGuide() and
    // loadRecordings() set loading back to false on every exit (success,
    // HTTP/network error, page left mid-request — NetworkHelper still answers
    // here), so the button never stays locked.
    readonly property string headerTitle: i18n.tr("TVHeadend")
    readonly property var headerActions: [
        { icon: "reload", name: i18n.tr("Reload"),
          // And not before the page holds its key: Main.qml injects pageUid
          // after the page exists, so an ask pressed in that window has no name
          // and the engine would drop it. A greyed button says that; a press
          // that does nothing reads as a dead button (see the news page, 27
          // December).
          enabled: !tvheadend.loading && tvheadend.syncKey.length > 0,
          activeColor: (tvheadend.loading || tvheadend.syncKey.length === 0)
                       ? "#80AEA79F" : "#E95420",
          action: function() { launchermodular.dataSync.now(tvheadend.syncKey) } }
    ]

    property string serverUrl: ""
    property int hours: 6
    property int maxChannels: 12
    property int viewMode: 0 // 0 guide, 1 recordings
    property bool loading: false
    property string statusText: ""
    property bool statusIsError: false
    // Whether the current tab shows no data: the message then moves to the
    // centre of the page (emptyState below) instead of the status line.
    readonly property bool emptyStateVisible: !loading && (viewMode === 0 ? channels.length === 0
                                                                          : recordings.length === 0)
    property var channels: []
    property var recordings: []
    property var callbacks: ({})
    property int requestCounter: 0
    property real windowStart: 0
    property real windowEnd: 0
    // Horloge de la page : rafraîchie chaque minute, elle place le trait
    // "maintenant" et met en évidence les programmes en cours.
    property real nowTime: 0
    property var selectedProgram: null
    property var selectedChannel: null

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

    function authHeaders() {
        var config = pageConfig()
        if ((config.tvheadendUser && config.tvheadendUser.length > 0)
                || (config.tvheadendPassword && config.tvheadendPassword.length > 0))
            return "\n" + HttpAuth.authLine(config.tvheadendUser, config.tvheadendPassword)
        return ""
    }

    function apiUrl(path) {
        return serverUrl + path
    }

    function request(method, path, body, contentType, callback) {
        requestCounter++
        var tag = "tvheadend-" + requestCounter
        callbacks[tag] = callback
        var headers = contentType.length > 0 ? "Content-Type: " + contentType : ""
        headers += authHeaders()
        NetworkHelper.sendRequest(tag, method, apiUrl(path), body, headers)
    }

    function load() {
        var config = pageConfig()
        serverUrl = String(config.tvheadendUrl || "").replace(/\/+$/, "")
        hours = Math.max(1, Math.min(48, parseInt(config.tvheadendHours) || 6))
        maxChannels = Math.max(1, Math.min(200, parseInt(config.tvheadendChannels) || 12))
        if (serverUrl.length === 0) {
            loading = false
            statusText = i18n.tr("Configure the TVHeadend server in this page's settings.")
            statusIsError = true
            channels = []
            recordings = []
            return
        }
        if (viewMode === 0)
            loadGuide()
        else
            loadRecordings()
    }

    function loadGuide() {
        var now = new Date()
        now.setMinutes(0, 0, 0)
        windowStart = now.getTime()
        windowEnd = windowStart + hours * 3600000
        loading = true
        statusText = i18n.tr("Loading the TV guide…")
        statusIsError = false
        // TVHeadend reads "start" and "limit" as pagination (row offset and
        // row count), not as a time window: a start carried in seconds asked
        // for row 1.8 billion and answered an empty page. The time window
        // goes in the "filter" list, as JSON: keep the programmes overlapping
        // the window, which have not stopped before it opens and start
        // before it closes.
        var filter = JSON.stringify([
            { field: "stop", type: "numeric", comparison: "gt",
              value: Math.floor(windowStart / 1000) },
            { field: "start", type: "numeric", comparison: "lt",
              value: Math.floor(windowEnd / 1000) }
        ])
        request("GET", "/api/epg/events/grid?limit=" + (maxChannels * 30)
                + "&sort=start&dir=ASC"
                + "&filter=" + encodeURIComponent(filter), "", "", function (status, body) {
            loading = false
            if (status !== 200) {
                statusText = status === 401 ? i18n.tr("Authentication failed")
                                            : status === 0 ? i18n.tr("Network error")
                                                           : i18n.tr("Server answered HTTP %1").arg(status)
                statusIsError = true
                return
            }
            parseGuide(body)
            // Icônes de chaînes en second plan : la grille est déjà affichée,
            // l'échec de cette requête laisse simplement le texte.
            loadChannelIcons()
        })
    }

    // channel/grid renvoie l'icône de chaque chaîne sous forme de référence
    // au cache d'images du serveur (imagecache/<n>) ; /imagecache/<n> sert
    // l'image. Sans accréditation sur un serveur protégé, l'image échoue et
    // la colonne masque l'icône (aucun mot de passe dans les URL).
    function loadChannelIcons() {
        request("GET", "/api/channel/grid?limit=1000&fields=uuid,icon", "", "",
                function (status, body) {
            if (status === 200)
                applyChannelIcons(body)
        })
    }

    function channelIconUrl(value) {
        var candidates = Array.isArray(value) ? value : [value]
        for (var index = 0; index < candidates.length; index++) {
            var text = String(candidates[index] === undefined
                              || candidates[index] === null ? "" : candidates[index])
            if (text.length === 0)
                continue
            if (/^https?:\/\//i.test(text))
                return text
            var match = text.match(/imagecache\/(\d+)/i)
            var id = match ? match[1] : (/^\d+$/.test(text) ? text : "")
            if (id.length > 0)
                return serverUrl + "/imagecache/" + id
        }
        return ""
    }

    function applyChannelIcons(body) {
        var root
        try { root = JSON.parse(body) } catch (error) { root = null }
        var entries = root ? (root.entries || root) : []
        if (!entries || typeof entries.length === "undefined")
            return
        var icons = ({})
        for (var index = 0; index < entries.length; index++) {
            var entry = entries[index]
            if (!entry || entry.uuid === undefined)
                continue
            var url = channelIconUrl(entry.icon)
            if (url.length > 0)
                icons[String(entry.uuid)] = url
        }
        var updated = channels.slice()
        var changed = false
        for (var channelIndex = 0; channelIndex < updated.length; channelIndex++) {
            var icon = icons[String(updated[channelIndex].id)] || ""
            if (icon.length > 0 && icon !== updated[channelIndex].icon) {
                updated[channelIndex].icon = icon
                changed = true
            }
        }
        // Les tableaux QML ne notifient pas la mutation in place : on réaffecte.
        if (changed)
            channels = updated
    }

    function parseGuide(body) {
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
            var channelUuid = entry.channelUuid || entry.channel || ""
            var entryKey = String(channelUuid) + "|" + String(entry.channelName || "")
            // TVHeadend returns epoch seconds; accept milliseconds too.
            var start = Number(entry.start || 0)
            var stop = Number(entry.stop || entry.end || 0)
            if (start < 100000000000) start *= 1000
            if (stop < 100000000000) stop *= 1000
            if (!start || !stop || stop <= start)
                continue
            if (!byChannel[entryKey])
                byChannel[entryKey] = {
                    id: channelUuid,
                    number: entry.channelNumber || entry.channelnumber || "",
                    name: entry.channelName || entry.channelname || i18n.tr("Channel"),
                    programs: []
                }
            // TVHeadend sert les logos par son imagecache (/imagecache/<id>) :
            // l'identifiant "image" des événements EPG est souvent le logo de
            // la chaîne ; channel/grid aura priorité si l'icône de chaîne
            // existe (applyChannelIcons).
            if (!byChannel[entryKey].icon)
                byChannel[entryKey].icon = channelIconUrl(entry.image)
            byChannel[entryKey].programs.push({
                eventId: entry.eventId || entry.eventid || 0,
                title: entry.title || entry.summary || i18n.tr("Untitled"),
                // TVHeadend (src/api/api_epg.c) : subtitle, summary (texte
                // court) et description (texte long) ; tous les diffuseurs ne
                // renseignent pas description, d'où les replis.
                description: entry.description || entry.summary || entry.subtitle || "",
                start: start,
                stop: stop,
                dvrState: entry.dvrState || entry.dvrstate || "",
                dvrUuid: entry.dvrUuid || entry.dvruuid || ""
            })
        }
        var list = []
        for (var key in byChannel) {
            var programs = byChannel[key].programs
            programs.sort(function (a, b) { return a.start - b.start })
            // Les événements TVHeadend peuvent se chevaucher (débordements
            // d'antenne, doublons d'un même créneau) : borner chaque émission
            // au début de la suivante pour que les barres ne se superposent
            // jamais.
            for (var programIndex = 0; programIndex + 1 < programs.length; programIndex++) {
                if (programs[programIndex + 1].start > programs[programIndex].start
                        && programs[programIndex + 1].start < programs[programIndex].stop)
                    programs[programIndex].stop = programs[programIndex + 1].start
            }
            list.push(byChannel[key])
        }
        list.sort(function (a, b) {
            var na = parseInt(a.number), nb = parseInt(b.number)
            if (!isNaN(na) && !isNaN(nb)) return na - nb
            return a.name.localeCompare(b.name)
        })
        channels = list.slice(0, maxChannels)
        statusText = channels.length === 0 ? i18n.tr("No programme found for this period.")
                                            : i18n.tr("%1 channel(s)").arg(channels.length)
        statusIsError = channels.length === 0
    }

    function loadRecordings() {
        loading = true
        statusText = i18n.tr("Loading recordings…")
        statusIsError = false
        recordings = []
        function finishWithError(status) {
            loading = false
            statusText = status === 401 ? i18n.tr("Authentication failed")
                                        : status === 403 ? i18n.tr("The server refused: this user cannot access recordings.")
                                        : status === 0 ? i18n.tr("Network error")
                                                       : i18n.tr("Server answered HTTP %1").arg(status)
            statusIsError = true
        }
        request("GET", "/api/dvr/entry/grid_upcoming?limit=100", "", "", function (upcomingStatus, upcomingBody) {
            if (upcomingStatus !== 200) {
                finishWithError(upcomingStatus)
                return
            }
            var upcoming = parseEntries(upcomingBody)
            request("GET", "/api/dvr/entry/grid_finished?limit=100", "", "", function (finishedStatus, finishedBody) {
                if (finishedStatus !== 200) {
                    finishWithError(finishedStatus)
                    return
                }
                var finished = parseEntries(finishedBody)
                var all = upcoming.concat(finished)
                all.sort(function (a, b) { return a.start - b.start })
                recordings = all
                loading = false
                statusText = recordings.length === 0 ? i18n.tr("No recording found.")
                                                      : i18n.tr("%1 recording(s)").arg(recordings.length)
                statusIsError = recordings.length === 0
            })
        })
    }

    function parseEntries(body) {
        var root
        try { root = JSON.parse(body) } catch (error) { root = null }
        var entries = root ? (root.entries || root) : []
        var result = []
        if (!entries || typeof entries.length === "undefined")
            return result
        for (var index = 0; index < entries.length; index++) {
            var entry = entries[index]
            if (!entry)
                continue
            var start = Number(entry.start || 0)
            var stop = Number(entry.stop || 0)
            if (start < 100000000000) start *= 1000
            if (stop < 100000000000) stop *= 1000
            result.push({
                uuid: entry.uuid || "",
                title: entry.disp_title || entry.title || i18n.tr("Untitled"),
                channel: entry.channel || entry.channelName || "",
                start: start,
                stop: stop,
                status: entry.sched_status || entry.status || ""
            })
        }
        return result
    }

    function recordProgram(channel, program) {
        if (!program.eventId) {
            statusText = i18n.tr("This programme cannot be recorded: missing event id.")
            statusIsError = true
            return
        }
        request("POST", "/api/dvr/entry/create_by_event",
                "event_id=" + encodeURIComponent(program.eventId) + "&config_uuid=",
                "application/x-www-form-urlencoded", function (status, body) {
            statusText = status >= 200 && status < 300
                    ? i18n.tr("Recording scheduled: %1").arg(program.title)
                    : i18n.tr("Cannot schedule the recording (HTTP %1).").arg(status)
            statusIsError = status < 200 || status >= 300
        })
    }

    function deleteRecording(recording) {
        if (!recording.uuid)
            return
        request("POST", "/api/idnode/delete",
                "uuid=" + encodeURIComponent(recording.uuid),
                "application/x-www-form-urlencoded", function (status, body) {
            statusText = status >= 200 && status < 300
                    ? i18n.tr("Recording deleted")
                    : i18n.tr("Cannot delete the recording (HTTP %1).").arg(status)
            statusIsError = status < 200 || status >= 300
            // Both answers of this block are a direct feedback of what the user
            // just did, on the view they are looking at: they reload locally and
            // immediately rather than through the engine, which may be busy with
            // another source and would answer five seconds later.
            if (!statusIsError)
                loadRecordings()
        })
    }

    function playChannel(channel) {
        if (!channel || !channel.id)
            return
        Qt.openUrlExternally(serverUrl + "/play/ticket/stream/channel/" + encodeURIComponent(channel.id))
    }

    function openProgram(channel, program) {
        selectedChannel = channel
        selectedProgram = program
        PopupUtils.open(programDialog)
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

    Component {
        id: programDialog
        Dialog {
            id: programDialogItem
            title: tvheadend.selectedProgram ? tvheadend.selectedProgram.title : ""
            text: tvheadend.selectedProgram
                  ? (tvheadend.selectedProgram.description || i18n.tr("No description"))
                  : ""
            Button {
                text: i18n.tr("Watch")
                color: "#0E8420"
                onClicked: {
                    PopupUtils.close(programDialogItem)
                    tvheadend.playChannel(tvheadend.selectedChannel)
                }
            }
            Button {
                text: i18n.tr("Record")
                color: "#E95420"
                visible: tvheadend.selectedProgram && tvheadend.selectedProgram.eventId > 0
                onClicked: {
                    PopupUtils.close(programDialogItem)
                    tvheadend.recordProgram(tvheadend.selectedChannel, tvheadend.selectedProgram)
                }
            }
            Button { text: i18n.tr("Close"); onClicked: PopupUtils.close(programDialogItem) }
        }
    }

    // Scheduling contract (qml/helpers/DataSync.qml): the page used to load
    // once at startup and never again, so a guide opened in the morning stayed
    // there all day. "loading" ends when the answer arrived, which is where the
    // engine is told about it. The key carries the uid, which only shows up
    // after the page is created.
    // Inside onPageUidChanged the syncKey binding has not been re-evaluated
    // yet (measured with qmlscene: the handler still reads ""): subscribe()
    // rebuilds the key from pageUid instead of reading syncKey.
    function currentSyncKey() {
        return launchermodular.dataSync.tvHeadendKey(tvheadend.pageUid)
    }
    readonly property string syncKey: currentSyncKey()
    property string subscribedKey: ""
    property var syncFinir: null

    function finishSync() {
        var finir = tvheadend.syncFinir
        tvheadend.syncFinir = null
        if (!finir)
            return
        finir(!tvheadend.statusIsError,
              tvheadend.statusIsError ? tvheadend.statusText : "")
    }

    onLoadingChanged: {
        if (!loading)
            finishSync()
    }

    function subscribe() {
        // Same reason as in NextcloudFolders.qml: the uid Main.qml injects
        // arrives after the page is created, and a subscription made before
        // that belongs to a key the final page does not hold.
        if (tvheadend.pageUid.length === 0)
            return
        var key = tvheadend.currentSyncKey()
        if (key.length === 0)
            return
        if (tvheadend.subscribedKey.length > 0
                && tvheadend.subscribedKey !== key)
            launchermodular.dataSync.unregister(tvheadend.subscribedKey, tvheadend)
        launchermodular.dataSync.register(key, tvheadend,
                                          function (finir) {
                                              tvheadend.syncFinir = finir
                                              // See TvGuide.qml: a run has to be
                                              // closed by an actual load, not before
                                              // it. "Reload" used to report a success
                                              // without asking the server anything.
                                              if (tvheadend.loading) {
                                                  // Adopt the pass in flight: it
                                                  // closes this run when it lands.
                                                  return
                                              }
                                              tvheadend.load()
                                              // Server not configured: load() did not
                                              // start a request, so no "loading"
                                              // transition will close the run and the
                                              // error state is the answer.
                                              if (!tvheadend.loading)
                                                  tvheadend.finishSync()
                                          }, 0)
        tvheadend.subscribedKey = key
    }

    Component.onCompleted: {
        load()
        subscribe()
    }

    // Only a key this instance actually claimed (see NextcloudFolders.qml): a
    // page destroyed before its uid arrives never subscribed.
    Component.onDestruction: {
        if (tvheadend.subscribedKey.length > 0)
            launchermodular.dataSync.unregister(tvheadend.subscribedKey, tvheadend)
    }
    // The uid Main.qml injects arrives after the page is created, and the
    // scheduling key carries it: the subscription moves with it.
    onPageUidChanged: {
        load()
        subscribe()
    }
    // « Save » in the page settings must apply without the refresh button:
    // setPageConfig bumps the revision (Main.qml) and the page re-reads its
    // configuration, like Kodi.qml does.
    property int configRevision: launchermodular.pageConfigRevision
    onConfigRevisionChanged: load()

    function programX(start) {
        return Math.max(0, (start - windowStart) / (windowEnd - windowStart) * timeWidth)
    }
    function programWidth(start, stop) {
        return Math.max(units.gu(1), Math.min(timeWidth, (stop - start) / (windowEnd - windowStart) * timeWidth))
    }
    function timeLabel(hour) {
        return Qt.formatTime(new Date(windowStart + hour * 3600000), "HH:mm")
    }

    // Les URL d'icônes viennent du serveur (et des réglages) : ne jamais
    // laisser un schéma local atteindre un Image.
    function iconUrl(url) {
        var text = String(url || "")
        return /^https?:\/\//i.test(text) ? text : ""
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
        running: tvheadend.visible
        repeat: true
        triggeredOnStart: true
        // Nothing else prints here, so this is the only way to see on a device
        // that the timer really stops when the page is not the current entry
        // (task 4.2 of docs/work/refacto-qualite). DEBUG_MODE only.
        onRunningChanged: if (DEBUG_MODE)
            console.log("TvHeadend: minuteur maintenant " + (running ? "demarre" : "arrete"))
        onTriggered: tvheadend.nowTime = Date.now()
    }

    Row {
        id: tabs
        anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: units.gu(4)
        spacing: units.gu(1)
        Button {
            width: (parent.width - units.gu(1)) / 2
            text: i18n.tr("Guide")
            color: tvheadend.viewMode === 0 ? "#E95420" : "#1A1A1A"
            onClicked: { tvheadend.viewMode = 0; tvheadend.load() }
        }
        Button {
            width: (parent.width - units.gu(1)) / 2
            text: i18n.tr("Recordings")
            color: tvheadend.viewMode === 1 ? "#E95420" : "#1A1A1A"
            onClicked: { tvheadend.viewMode = 1; tvheadend.load() }
        }
    }

    Label {
        id: statusLabel
        anchors { top: tabs.bottom; left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: visible ? units.gu(4) : 0
        verticalAlignment: Text.AlignVCenter
        text: tvheadend.statusText
        color: tvheadend.statusIsError ? "#E95420" : tvheadend.inkAlpha(0.65)
        // The configuration messages are longer than the phone width: let them
        // wrap on two lines instead of being cut after a few words.
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        // When the current tab has nothing to show, the message is displayed
        // centred in the page instead (see emptyState below); showing it both
        // at the top and in the middle would read as a duplicate.
        visible: text.length > 0 && !tvheadend.emptyStateVisible
    }

    // Same format as the centred messages of the other pages (TvGuide, Notes,
    // Rss): one sentence in the launcher text colour, centred in the page.
    EmptyStateMessage {
        id: emptyState
        visible: tvheadend.emptyStateVisible
        text: tvheadend.statusText.length > 0 ? tvheadend.statusText
                                              : (tvheadend.viewMode === 0
                                                 ? i18n.tr("No programme found for this period.")
                                                 : i18n.tr("No recording found."))
    }

    Flickable {
        id: guideFlick
        visible: tvheadend.viewMode === 0
        anchors { top: statusLabel.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: units.gu(1) }
        contentWidth: width
        contentHeight: gridColumn.height
        clip: true
        flickableDirection: Flickable.VerticalFlick

        Row {
            id: gridColumn
            width: parent.width
            height: tvheadend.channels.length * tvheadend.rowHeight + tvheadend.headerHeight

            Column {
                width: tvheadend.channelColumnWidth
                height: parent.height
                Item { width: parent.width; height: tvheadend.headerHeight }
                Repeater {
                    model: tvheadend.channels
                    Item {
                        width: parent.width
                        height: tvheadend.rowHeight
                        // Icône de la chaîne au-dessus du nom : la colonne
                        // reste étroite au profit de la grille.
                        Column {
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: units.gu(0.2)
                            Image {
                                id: tvhChannelIcon
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: visible ? units.gu(2.5) : 0
                                height: units.gu(2.5)
                                fillMode: Image.PreserveAspectFit
                                source: tvheadend.iconUrl(modelData.icon)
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
                width: parent.width - tvheadend.channelColumnWidth
                height: parent.height
                contentWidth: tvheadend.timeWidth
                contentHeight: height
                clip: true
                flickableDirection: Flickable.HorizontalFlick
                Item {
                    width: tvheadend.timeWidth
                    height: parent.height
                    Row {
                        width: parent.width
                        height: tvheadend.headerHeight
                        Repeater {
                            model: tvheadend.hours
                            Item {
                                width: tvheadend.hourWidth
                                height: tvheadend.headerHeight
                                Label { anchors.centerIn: parent; text: tvheadend.timeLabel(index); color: tvheadend.inkAlpha(0.65); font.pixelSize: units.gu(1.3) }
                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: units.dp(1); color: tvheadend.inkAlpha(0.28) }
                            }
                        }
                    }
                    Column {
                        y: tvheadend.headerHeight
                        width: parent.width
                        Repeater {
                            model: tvheadend.channels
                            Item {
                                id: channelRow
                                width: parent.width
                                height: tvheadend.rowHeight
                                property var channelData: modelData
                                Rectangle { anchors.fill: parent; color: index % 2 === 0 ? tvheadend.inkAlpha(0.05) : "transparent" }
                                Repeater {
                                    model: channelRow.channelData.programs
                                    Rectangle {
                                        id: tvhProgramBar
                                        // Programme en cours : surbrillance
                                        // façon maquette — fond orange clair
                                        // translucide, bordure orange, barre
                                        // légèrement rehaussée (horloge nowTime).
                                        readonly property bool live: modelData.start <= tvheadend.nowTime
                                                && tvheadend.nowTime < modelData.stop
                                        x: tvheadend.programX(modelData.start)
                                        y: live ? units.gu(0.2) : units.gu(0.6)
                                        // start avant la fenêtre : x est borné à 0,
                                        // la largeur doit partir de windowStart, sinon
                                        // la barre déborde sur la suivante.
                                        width: tvheadend.programWidth(Math.max(modelData.start, windowStart), modelData.stop)
                                        height: parent.height - (live ? units.gu(0.4) : units.gu(1.2))
                                        z: live ? 1 : 0
                                        radius: units.gu(0.5)
                                        color: modelData.dvrState.indexOf("recording") === 0 ? "#7A3030"
                                               : modelData.dvrState.indexOf("scheduled") === 0 ? "#604A20"
                                               : live ? Qt.rgba(0.914, 0.329, 0.125, 0.35)
                                               : (index % 2 === 0 ? "#394A5A" : "#4A3940")
                                        border.width: live ? units.dp(2) : units.dp(1)
                                        border.color: live ? "#E95420" : tvheadend.inkAlpha(0.28)
                                        Label {
                                            anchors.fill: parent; anchors.margins: units.gu(0.5)
                                            text: modelData.title; color: "#FFFFFF"; elide: Text.ElideRight
                                            maximumLineCount: 2; wrapMode: Text.WordWrap; font.pixelSize: units.gu(1.3)
                                        }
                                        // Petit rond rouge : l'émission est
                                        // enregistrée (en cours ou programmée).
                                        Rectangle {
                                            visible: modelData.dvrState.indexOf("recording") === 0
                                                    || modelData.dvrState.indexOf("scheduled") === 0
                                            anchors { top: parent.top; right: parent.right; margins: units.gu(0.3) }
                                            width: units.gu(0.8)
                                            height: width
                                            radius: width / 2
                                            color: "#E40000"
                                            border.width: units.dp(1)
                                            border.color: "#FFFFFF"
                                        }
                                        MouseArea { anchors.fill: parent; onClicked: tvheadend.openProgram(channelRow.channelData, modelData) }
                                    }
                                }
                            }
                        }
                    }

                    // Trait vertical de l'heure courante, déplacé par
                    // l'horloge nowTime ; visible seulement dans la fenêtre.
                    Rectangle {
                        readonly property real nowX: (tvheadend.nowTime - windowStart)
                                / (windowEnd - windowStart) * tvheadend.timeWidth
                        visible: nowX >= 0 && nowX <= tvheadend.timeWidth
                        x: nowX
                        y: tvheadend.headerHeight
                        width: units.dp(2)
                        height: parent.height - tvheadend.headerHeight
                        color: "#E95420"
                        z: 1
                    }
                }
            }
        }
    }

    ListView {
        id: recordingsView
        visible: tvheadend.viewMode === 1
        anchors { top: statusLabel.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: units.gu(2) }
        clip: true
        spacing: units.gu(1)
        model: tvheadend.recordings
        delegate: Rectangle {
            width: recordingsView.width
            height: recordColumn.height + units.gu(2)
            radius: units.gu(0.6)
            color: "#1A1A1A"
            border.width: units.dp(1); border.color: "#33FFFFFF"
            Column {
                id: recordColumn
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: units.gu(1) }
                spacing: units.gu(0.5)
                Label { width: parent.width; text: modelData.title; color: "#FFFFFF"; elide: Text.ElideRight; font.bold: true }
                Label {
                    width: parent.width
                    text: modelData.channel + " · " + Qt.formatDateTime(new Date(modelData.start), "dd/MM HH:mm")
                          + (modelData.status.length > 0 ? " · " + modelData.status : "")
                    color: "#AEA79F"; font.pixelSize: units.gu(1.3); elide: Text.ElideRight
                }
            }
            Icon {
                anchors { right: parent.right; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                name: "delete"; width: units.gu(2); height: width; color: "#ED3146"
                MouseArea {
                    anchors.fill: parent; anchors.margins: units.gu(-0.8)
                    onClicked: tvheadend.deleteRecording(modelData)
                }
            }
        }
    }

    ActivityIndicator { anchors.centerIn: parent; running: tvheadend.loading; visible: running }
}
