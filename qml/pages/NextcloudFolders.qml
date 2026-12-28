import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Content 1.3
import MySettings 1.0
import Lomiri.DownloadManager 1.2
import Terminalaccess 1.0
import NetworkHelper 1.0
import "../components"
import "../helpers/HttpAuth.js" as HttpAuth

Item {
    id: nextcloudFolders
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    // Not used, but for compatibility with the one injected from Main.qml
    property var pageData: ({})

    // The page draws over the launcher background, which may be light: the
    // former hard-coded whites disappeared on a white background (maintainer
    // report). Draw with the ink the widgets use instead, as on the Nextcloud
    // calendar page.
    readonly property color pageInk: launchermodular.backgroundTextColor
    function inkAlpha(a) {
        return Qt.rgba(pageInk.r, pageInk.g, pageInk.b, a)
    }

    // Each Nextcloud page has its own account, stored in the page data. The
    // global settings remain the fallback for pages created before this.
    property int pageIndex: -1
    // Stable page identifier (injected by Main.qml): the configuration is
    // stored by uid in settings.pageConfigsJson, so it survives a restart.
    property string pageUid: ""

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("Nextcloud files")
    readonly property var headerActions: [
        { icon: "reload", name: i18n.tr("Reload"),
          // The same condition as every ask, shown rather than printed: no key
          // yet, no press (see TvHeadend.qml).
          enabled: nextcloudFolders.syncKey.length > 0,
          action: function() {
              // Not now(syncKey) directly: the button has the same condition as
              // every other ask, which is that this page holds its key.
              nextcloudFolders.requestListing()
          } }
    ]

    // Scheduling contract (qml/helpers/DataSync.qml): the key carries the page,
    // not the account. The account is read from the page data, which only
    // arrives after Component.onCompleted (Main.qml injects pageUid once the
    // page exists), so a key built from it would be registered as empty and the
    // reload button would then look for a key nobody holds (measured on the
    // device: the files page never loaded).
    readonly property string syncKey: launchermodular.dataSync.foldersKey(pageUid)
    // The key the page is actually subscribed under, so that it can leave the
    // previous one when its uid shows up.
    property string subscribedKey: ""

    property string accountUrl: ""
    property string accountUser: ""
    property string accountPassword: ""
    property string accountBasePath: "/"

    property string currentPath: ""
    property var pathHistory: []
    property bool loading: false
    property string errorMessage: ""
    property var selectedFiles: []
    property string downloadMessage: ""
    property var pendingDownloadedFiles: []   // {name, localPath} déjà téléchargés, en attente d'export

    readonly property string downloadCacheDir: MySettings.getHomeLocation() + "/.cache/launchermodular.lut11/nextcloud-downloads/"

    // A listing kept on disk (settings.nextcloudFoldersCacheJson), exactly like
    // the calendar keeps its snapshot: a page rebuilt after a swipe, or after a
    // restart, shows its folder at once and hands the age of that copy to the
    // refresh engine. Without it every arrival sent a PROPFIND, which is what
    // page-to-page navigation was supposed to stop (measured on the device).
    property real cachedAt: 0
    // One ask per page instance: an empty folder, or a folder that answered an
    // error, stays as it is until the engine's next pass or the reload button,
    // instead of being asked again on every arrival.
    property bool listingRequested: false
    // What the snapshot is a copy of, checked before it is used (see
    // fingerprint()).
    property string seenFingerprint: ""

    // A listing belongs to one account and one folder, so the snapshot and the
    // check on it are keyed by them. A function rather than a bound property:
    // it is read inside loadAccount(), right after those fields are written.
    function fingerprint() {
        return nextcloudFolders.accountUrl + "|" + nextcloudFolders.accountUser
                + "|" + nextcloudFolders.accountBasePath
    }

    // Set when a page configuration was saved somewhere in the launcher (see
    // Main.qml, setPageConfig): the hook below re-reads this page's own.
    property int configRevision: launchermodular.pageConfigRevision

    // Showing the page reads the account and shows the folder as it was last
    // listed; it does not query the server - except when there is nothing to
    // show at all: an empty files page is never an answer, and the listing may
    // never have been made (no snapshot, or a snapshot of another account).
    onVisibleChanged: {
        if (!visible)
            return
        loadAccount()
        askListingIfNeeded()
    }

    // One fetch per page instance when the page has nothing to display. A
    // scheduled pass counts as that fetch, so a folder which really is empty,
    // or a server that refused, is not asked again on the next arrival.
    function askListingIfNeeded() {
        if (nextcloudFolders.listingRequested || folderModel.count > 0)
            return
        if (!configured())
            return
        nextcloudFolders.requestListing()
    }

    // The one place this page asks the engine for its folder. Claiming the key
    // first is not decoration: measured on the device (27 December), a page
    // standing on the screen with the right account was no longer subscribed -
    // after a configuration save it showed the new start folder and nothing
    // else, while the engine answered "demande ignoree, aucune page inscrite
    // sous nextcloud-folders:<uid>". The listing came back only once the pager
    // had rebuilt the page, which is the swipe the user has to make today.
    // register() keeps one entry per owner, so claiming again costs nothing.
    function requestListing() {
        nextcloudFolders.subscribe()
        if (nextcloudFolders.syncKey.length === 0) {
            // No uid yet: Main.qml injects it after the page exists, and until
            // then there is no key to ask for (foldersKey returns ""). Saying so
            // is what the log is for. Reading the key rather than comparing it
            // to subscribedKey is deliberate: both are empty without an uid, so
            // the comparison would no longer catch this case.
            if (DEBUG_MODE)
                console.log("NextcloudFolders: demande impossible, pas de cle")
            return
        }
        nextcloudFolders.listingRequested = true
        launchermodular.dataSync.now(nextcloudFolders.syncKey)
    }

    // The key carries the uid, so the subscription moves when the uid shows up.
    function subscribe() {
        // Main.qml injects the uid just after the page exists (it gives one to
        // every page, generating it at load when missing). Subscribing before
        // that would schedule the page under a key the final page does not hold
        // and fetch with whatever account is readable then - the global one -
        // instead of this page's own.
        if (nextcloudFolders.pageUid.length === 0)
            return
        if (nextcloudFolders.subscribedKey.length > 0
                && nextcloudFolders.subscribedKey !== nextcloudFolders.syncKey)
            launchermodular.dataSync.unregister(nextcloudFolders.subscribedKey,
                                                nextcloudFolders)
        launchermodular.dataSync.register(nextcloudFolders.syncKey,
                                          nextcloudFolders,
                                          nextcloudFolders.fetchListing,
                                          nextcloudFolders.cachedAt)
        nextcloudFolders.subscribedKey = nextcloudFolders.syncKey
    }

    Component.onCompleted: {
        Terminalaccess.makePath(downloadCacheDir)
        loadAccount()
        restoreCache()
        subscribe()
    }

    onPageUidChanged: {
        loadAccount()
        restoreCache()
        subscribe()
        askListingIfNeeded()
    }

    // A configuration the user just saved in the page settings has to show its
    // result (same hook as qml/pages/Kodi.qml and TvHeadend.qml). Without it a
    // new start folder waited for the application to be restarted - measured on
    // the device, 27 December: the saved path was read at the next start, never
    // by the page that was already open.
    //
    // loadAccount() is a settings lookup, no request: it re-reads this page's
    // account and, when the folder or the account changed, clears what is on
    // screen and the engine's date for it. askListingIfNeeded() then asks again,
    // and only when there is nothing left to show - so saving a configuration
    // that changed nothing here (another page's settings) costs no request.
    onConfigRevisionChanged: {
        loadAccount()
        askListingIfNeeded()
    }

    // Only a key this instance actually claimed. A page destroyed before
    // Main.qml injected its uid never subscribed, and handing back syncKey then
    // made the engine log "plus aucun abonne pour nextcloud-folders:" for a key
    // it had never held (measured 27 December: that line reads exactly like a
    // lost subscription, and it is what an investigation was chasing).
    Component.onDestruction: {
        if (nextcloudFolders.subscribedKey.length > 0)
            launchermodular.dataSync.unregister(nextcloudFolders.subscribedKey,
                                                nextcloudFolders)
    }

    // Handler of the key: the folder on screen, or the root when the page has
    // not been navigated yet.
    function fetchListing(finir) {
        // The account may have been edited in the page settings since the last
        // run; reading it again is a settings lookup, not a request.
        nextcloudFolders.loadAccount()
        // A scheduled pass is the one ask this page instance makes (see
        // askListingIfNeeded).
        nextcloudFolders.listingRequested = true
        if (!configured()) {
            finir(true, "")
            return
        }
        // A request that never answered would otherwise leave the page spinning
        // (the reload button cleared this before fetching).
        nextcloudFolders.loading = false
        nextcloudFolders.selectedFiles = []
        var dossier = nextcloudFolders.currentPath.length > 0
                ? nextcloudFolders.currentPath : "/"
        if (DEBUG_MODE)
            console.log("NextcloudFolders: repertoire demande " + dossier
                        + (configured() ? "" : " (compte incomplet)"))
        nextcloudFolders.fetchFolder(dossier, finir)
    }

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        // Legacy: pages created before the uid stored their account in the
        // page data. pageDataFor resolves the uid first, so a reordered page
        // still reads its own account.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        data = launchermodular.revealSecrets(data, "data")
        if (data && typeof data === "object")
            return data
        return ({})
    }

    // Reads this page's account: its own configuration when set, the global
    // settings otherwise.
    function loadAccount() {
        var config = pageConfig()
        accountUrl = config.nextcloudUrl || launchermodular.settings.nextcloudUrl || ""
        accountUser = config.nextcloudUser || launchermodular.settings.nextcloudUser || ""
        accountPassword = config.nextcloudPassword || launchermodular.getNextcloudPassword() || ""
        var base = config.nextcloudBasePath || launchermodular.settings.nextcloudBasePath || "/"
        if (accountBasePath !== base) {
            accountBasePath = base
            currentPath = base
        } else if (currentPath.length === 0) {
            currentPath = base
        }
        // A different account, or the same account at another address: whatever
        // is on screen and whatever the engine believes belong to the old one.
        var mine = fingerprint()
        if (mine !== nextcloudFolders.seenFingerprint) {
            nextcloudFolders.seenFingerprint = mine
            nextcloudFolders.cachedAt = 0
            nextcloudFolders.listingRequested = false
            // Whatever is on screen was listed from another account, and the
            // page must not keep it as an answer of this one.
            folderModel.clear()
        }
    }

    // Fills the page from the snapshot, when it is a copy of this account.
    function restoreCache() {
        var raw = launchermodular.settings.nextcloudFoldersCacheJson
        if (!raw || raw.length === 0)
            return
        try {
            var cache = JSON.parse(raw)
            if (!cache || cache.key !== fingerprint() || !cache.entries)
                return
            // The page opens on the folder the account was configured with, not
            // on wherever the last visit had navigated: a snapshot of another
            // folder is ignored, and the listing of the start folder is asked
            // for (device report, 27 December: the configured start folder was
            // not shown).
            if (cache.path !== nextcloudFolders.accountBasePath)
                return
            for (var i = 0; i < cache.entries.length; i++)
                folderModel.append(cache.entries[i])
            nextcloudFolders.currentPath = nextcloudFolders.accountBasePath
            nextcloudFolders.cachedAt = cache.stamp > 0 ? cache.stamp : 0
        } catch (error) {
            // A malformed snapshot is ignored; the next listing replaces it.
        }
    }

    // The folder on screen, kept for the next time this page exists. One
    // snapshot for the launcher: the last folder listed wins, and a page with
    // another account simply does not recognise it and fetches. A very large
    // folder is not copied into the settings file at all - the page will fetch
    // again, which costs less than a megabyte of configuration.
    function persistCache(path, entries) {
        if (entries.length > 400) {
            launchermodular.settings.nextcloudFoldersCacheJson = ""
            nextcloudFolders.cachedAt = 0
            return
        }
        nextcloudFolders.cachedAt = Date.now()
        launchermodular.settings.nextcloudFoldersCacheJson = JSON.stringify({
            key: fingerprint(),
            path: path,
            stamp: nextcloudFolders.cachedAt,
            entries: entries
        })
    }

    function configured() {
        return !!(accountUrl && accountUser && accountPassword)
    }

    /**
     * Build webDav URL
     * /remote.php/dav/files/<username>/<chemin>
     */
    function davUrl(path) {
        return HttpAuth.davUrl(accountUrl, accountUser, path)
    }

    function decodeXmlEntities(s) {
        return s.replace(/&amp;/g, "&")
                .replace(/&lt;/g, "<")
                .replace(/&gt;/g, ">")
                .replace(/&quot;/g, "\"")
                .replace(/&#39;/g, "'")
    }

    function expectedSelfPath(path) {
        return HttpAuth.davPath(accountUser, path)
    }

    /**
     * Remove th WebDAV prefix (/remote.php/dav/files/<user>)
     **/
    function stripDavPrefix(href) {
        var decoded = decodeURIComponent(href)
        var prefix = "/remote.php/dav/files/" + accountUser
        var idx = decoded.indexOf(prefix)
        if (idx !== -1) {
            return decoded.substring(idx + prefix.length) || "/"
        }
        return decoded
    }

    /**
     * Extract folder
     **/
    function parseWebDavEntries(xml, requestedPath) {
        var entries = []
        var blocks = xml.split(/<[^:>]*:?response[ >]/i).slice(1)
        var selfPath = expectedSelfPath(requestedPath).replace(/\/+$/, "")

        for (var i = 1; i < blocks.length; i++) {
            var block = blocks[i]
            var isCollection = /<[^:>]*:?collection\s*\/?>/i.test(block)
            //if (!isCollection) continue

            var hrefMatch = block.match(/<[^:>]*:?href[^>]*>([^<]*)<\/[^:>]*:?href>/i)
            if (!hrefMatch) continue

            var href = hrefMatch[1]
            var normalizedHref = decodeURIComponent(href).replace(/\/+$/, "")

            // Entrée correspondant au dossier demandé lui-même : pas un enfant, on l'ignore.
            if (normalizedHref === selfPath) continue
            var name = decodeXmlEntities(normalizedHref.split("/").pop())
            if (name.length === 0) continue
            var hrefPath = stripDavPrefix(href)
            // Last modification date, shown on the row (epoch 0 when the
            // server omits the property).
            var dateMatch = block.match(/<[^:>]*:?getlastmodified[^>]*>([^<]*)<\/[^:>]*:?getlastmodified>/i)
            var mtime = dateMatch ? new Date(dateMatch[1]).getTime() : 0
            entries.push({ name: name, path: hrefPath, isFolder: isCollection, mtime: mtime })
        }
        // Folder first, then ordered files
        entries.sort(function(a, b) {
            if (a.isFolder !== b.isFolder) return a.isFolder ? -1 : 1
            return a.name.localeCompare(b.name)
        })
        return entries
    }

    // Callbacks of the NetworkHelper requests, by tag: the pattern of the
    // two other Nextcloud callers of the plugin (qml/pages/notes/
    // NextcloudNotes.qml, qml/pages/nextcloudcalendar/
    // NextcloudCalendarModel.qml). The tag is prefixed per instance:
    // NetworkHelper is shared with the RSS, Kodi and CalDAV code, and two
    // "Nextcloud folders" pages must not collide either.
    property var callbacks: ({})
    property int requestCounter: 0
    property string instanceTag: Math.random().toString(36).substring(2, 8)

    // Written in the "onSignal:" style, not "function onSignal()": the
    // inline syntax exists only from Qt 5.15 and connects silently with no
    // effect under Qt 5.12 (ubuntu-sdk-20.04). The connection dies with the
    // page, so a reply landing after the pager destroyed it finds no
    // callback and stops there — the guard the XMLHttpRequest callback
    // needed ("Value is null and could not be converted to an object",
    // Qt 5.12) is not needed anymore.
    property var network: Connections {
        target: NetworkHelper
        onRequestFinished: {
            var callback = nextcloudFolders.callbacks[tag]
            if (callback) {
                delete nextcloudFolders.callbacks[tag]
                callback(status, body)
            }
        }
    }

    // One WebDAV request through NetworkHelper instead of XMLHttpRequest:
    // the verb is sent as is (sendCustomRequest), the answer is bounded by
    // the plugin's 30 s deadline and its 8 MB body cap, and a network
    // failure or a timeout comes back as status 0. The Basic header is kept
    // off the wire by the plugin and used to answer the server's challenge
    // (plugins/NetworkHelper/networkhelper.cpp).
    function request(method, url, body, extraHeaders, callback) {
        nextcloudFolders.requestCounter++
        var tag = "nextcloud-folders-" + nextcloudFolders.instanceTag
                + ":" + method + ":" + nextcloudFolders.requestCounter
        nextcloudFolders.callbacks[tag] = callback
        var headers = HttpAuth.authLine(nextcloudFolders.accountUser,
                                         nextcloudFolders.accountPassword)
        if (extraHeaders)
            headers += "\n" + extraHeaders
        NetworkHelper.sendRequest(tag, method, url, body ? body : "", headers)
    }

    // "finir" is the optional answer the refresh engine waits for; a plain call
    // (navigating into a folder) passes none.
    function fetchFolder(path, finir) {
        loading = true
        // A failure must not outlive the request that raised it: the folder
        // list stays hidden while errorMessage is set, so one aborted request
        // kept showing "Network error" over a folder that loaded fine later.
        nextcloudFolders.errorMessage = ""

        var body = '<?xml version="1.0" encoding="utf-8" ?>' +
                   '<d:propfind xmlns:d="DAV:">' +
                   '<d:prop><d:resourcetype/><d:displayname/><d:getlastmodified/></d:prop>' +
                   '</d:propfind>'
        nextcloudFolders.request("PROPFIND", nextcloudFolders.davUrl(path), body,
                                 "Depth: 1\nContent-Type: application/xml; charset=utf-8",
                                 function(status, text) {
            nextcloudFolders.loading = false
            if (status === 207 && text && text.indexOf("response") !== -1) {
                var entries = nextcloudFolders.parseWebDavEntries(text, path)
                folderModel.clear()
                for (var i = 0; i < entries.length; i++) {
                    folderModel.append(entries[i])
                }
                nextcloudFolders.currentPath = path
                nextcloudFolders.persistCache(path, entries)
                if (finir)
                    finir(true, "")
            } else if (status === 207) {
                // A 207 with no body, or one that is not a WebDAV
                // multistatus: not an empty folder — an incoherent server.
                // Saying so beats showing "this folder is empty" forever.
                nextcloudFolders.errorMessage = i18n.tr("The server sent an unreadable answer.")
                if (finir)
                    finir(false, nextcloudFolders.errorMessage)
            } else if (status === 401) {
                nextcloudFolders.errorMessage = i18n.tr("Authentication failed. Check username/app password.")
                if (finir)
                    finir(false, nextcloudFolders.errorMessage)
            } else if (status === 0) {
                // Unreachable server, bad URL, or the plugin's 30 s deadline:
                // one visible failure for the user, whatever the cause.
                nextcloudFolders.errorMessage = i18n.tr("Network error. Check server URL and connectivity.")
                if (finir)
                    finir(false, nextcloudFolders.errorMessage)
            } else {
                nextcloudFolders.errorMessage = i18n.tr("Error %1 while loading folder.").arg(status)
                if (finir)
                    finir(false, nextcloudFolders.errorMessage)
            }
        })
    }

    function openFolder(path) {
        // use slice() to force UI refresh
        var newHistory = pathHistory.slice()
        if (path && currentPath !== path) {
            newHistory.push(currentPath)
            pathHistory = newHistory // réassignation -> déclenche pathHistoryChanged
            fetchFolder(path)
        }
    }

    function goBack() {
        if (pathHistory.length === 0) return
        // use slice() to force UI refresh
        var newHistory = pathHistory.slice()
        var previous = newHistory.pop()
        pathHistory = newHistory // réassignation -> déclenche pathHistoryChanged
        fetchFolder(previous)
    }

    function isFileSelected(path) {
        for (var i = 0; i < selectedFiles.length; i++) {
            if (selectedFiles[i].path === path) return true
        }
        return false
    }

    function toggleFileSelection(name, path) {
        var idx = -1
        for (var i = 0; i < selectedFiles.length; i++) {
            if (selectedFiles[i].path === path) { idx = i; break }
        }
        var newSelection = selectedFiles.slice()
        if (idx !== -1) {
            newSelection.splice(idx, 1)
        } else {
            newSelection.push({ name: name, path: path })
        }
        selectedFiles = newSelection // réassignation -> déclenche selectedFilesChanged
    }

    // The file names come from the href of a WebDAV (or MITM http) response:
    // they are untrusted. Strip anything that could escape the cache directory
    // ("/", "\", "..", NUL and control bytes), cap the length, and keep the
    // extension readable. Same spirit as the music cache (MusicPlayer.qml).
    function safeCacheName(name, index) {
        var cleaned = String(name)
        cleaned = cleaned.replace(/[\x00-\x1f\x7f]/g, "")
        cleaned = cleaned.replace(/[\/\\]/g, "_")
        while (cleaned.indexOf("..") !== -1)
            cleaned = cleaned.replace(/\.\./g, ".")
        if (cleaned.length > 120)
            cleaned = cleaned.substring(cleaned.length - 80)
        if (cleaned.length === 0 || cleaned === ".")
            cleaned = "download-" + (index + 1)
        return cleaned
    }

    DownloadManager {
        id: manager
    }

    function downloadSelectedFiles() {
        if (selectedFiles.length === 0) return
        var queue = selectedFiles.slice()
        pendingDownloadedFiles = []
        downloadMessage = i18n.tr("Downloading 1/%1...").arg(queue.length)
        downloadNextFile(queue, 0)
    }

    function downloadNextFile(queue, index) {
        if (index >= queue.length) {
            downloadMessage = ""
            if (pendingDownloadedFiles.length > 0) {
                exportPeerPicker.visible = true
            }
            return
        }
        loading = true
        var file = queue[index]
        // This one stays on XMLHttpRequest on purpose, unlike the listing:
        // NetworkHelper.sendRequest hands the body back as a UTF-8 QString
        // (plugins/NetworkHelper/networkhelper.cpp:113), which rewrites
        // every byte a binary file holds that is not valid UTF-8, and its
        // 8 MB body cap would refuse the larger files this page downloads.
        // A binary download needs the "arraybuffer" response the QML xhr
        // provides. What the two ways now share is the auth header (HttpAuth).
        // Known limit of this remaining xhr: no bounded deadline, unlike
        // NetworkHelper — to fold it too, the plugin would need a binary
        // mode (out of this task's scope, reported).
        var xhr = new XMLHttpRequest()
        xhr.open("GET", davUrl(file.path))
        xhr.responseType = "arraybuffer"
        xhr.setRequestHeader("Authorization",
                             HttpAuth.basicAuthHeader(accountUser, accountPassword))

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            // Same contract as fetchFolder: a reply that arrives after the
            // page was destroyed stops the queue with it (see the guard there).
            if (!nextcloudFolders) return

            if (xhr.status === 200) {
                var cachePath = downloadCacheDir + safeCacheName(file.name, index)
                if (Terminalaccess.writeBytes(cachePath, xhr.response)) {
                    var updated = pendingDownloadedFiles.slice()
                    updated.push({ name: file.name, localPath: cachePath })
                    nextcloudFolders.pendingDownloadedFiles = updated
                } else {
                    nextcloudFolders.errorMessage = i18n.tr("Failed to save %1 locally.").arg(file.name)
                }
            } else {
                nextcloudFolders.errorMessage = i18n.tr("Failed to download %1 (error %2).").arg(file.name).arg(xhr.status)
            }

            nextcloudFolders.downloadMessage = i18n.tr("Downloading %1/%2...").arg(index + 2).arg(queue.length)
            downloadNextFile(queue, index + 1)
        }
        xhr.send()
    }

    ListModel {
        id: folderModel
    }

    Component {
        id: contentItemComponent
        ContentItem {}
    }

    // Display ("Send to...")
    ContentPeerPicker {
        id: exportPeerPicker
        visible: false
        anchors.fill: parent
        z: 10
        handler: ContentHandler.Destination
        contentType: ContentType.All

        onPeerSelected: {
            var items = []
            for (var i = 0; i < pendingDownloadedFiles.length; i++) {
                items.push(contentItemComponent.createObject(nextcloudFolders, {
                    "url": "file://" + pendingDownloadedFiles[i].localPath
                }))
            }
            var transfer = peer.request()
            transfer.items = items
            transfer.state = ContentTransfer.Charged
            exportPeerPicker.visible = false
            pendingDownloadedFiles = []
            loading = false
            selectedFiles = []
        }

        onCancelPressed: {
            exportPeerPicker.visible = false
            pendingDownloadedFiles = []
            loading = false
            selectedFiles = []
        }
    }

    Rectangle {
        id: header
        width: parent.width
        height: units.gu(5)
        // Same as the other pages: the launcher background shows through.
        color: "transparent"

        Icon {
            id: backIcon
            visible: pathHistory.length > 0
            anchors.left: parent.left
            anchors.leftMargin: units.gu(1)
            anchors.verticalCenter: parent.verticalCenter
            height: units.gu(2.5)
            width: height
            name: "go-previous" //"back"
            color: nextcloudFolders.pageInk

            MouseArea {
                anchors.fill: parent
                anchors.margins: units.gu(-1) // zone de toucher plus large que l'icône
                onClicked: goBack()
            }
        }

        Label {
            anchors.left: backIcon.visible ? backIcon.right : parent.left
            anchors.leftMargin: units.gu(1)
            anchors.right: downloadIcon.visible ? downloadIcon.left : parent.right
            anchors.rightMargin: units.gu(1)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideMiddle
            color: nextcloudFolders.pageInk
            text: currentPath === "/" || currentPath === "" ? i18n.tr("Nextcloud") : currentPath
        }

        Icon {
            id: downloadIcon
            visible: selectedFiles.length > 0
            anchors.right: parent.right
            anchors.rightMargin: units.gu(1)
            anchors.verticalCenter: parent.verticalCenter
            height: units.gu(2.5)
            width: height
            name: "save"
            color: "#E95420"

            MouseArea {
                anchors.fill: parent
                anchors.margins: units.gu(-1)
                onClicked: downloadSelectedFiles()
            }
        }
    }

    // Message displayed if not configure: centred, in the launcher text
    // colour (same format as the other pages).
    EmptyStateMessage {
        visible: !configured()
        text: i18n.tr("Configure your Nextcloud server in this page's settings first.")
    }

    // Error message
    Label {
        anchors.top: header.bottom
        anchors.topMargin: units.gu(2)
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - units.gu(4)
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
        color: "#E95420"
        visible: errorMessage.length > 0
        text: errorMessage
    }

    // Confirm download
    Label {
        anchors.top: header.bottom
        anchors.topMargin: units.gu(1)
        anchors.horizontalCenter: parent.horizontalCenter
        color: nextcloudFolders.inkAlpha(0.65)
        visible: downloadMessage.length > 0
        text: downloadMessage

        Timer {
            interval: 3000
            running: downloadMessage.length > 0
            onTriggered: downloadMessage = ""
        }
    }

    ActivityIndicator {
        anchors.centerIn: parent

        // A scheduled pass does not cover the folder on screen with a spinner:
        // it has nothing to announce. A refresh the user asked for does - and
        // so does the time it waits behind another source, or the button looked
        // dead on the device (27 December report).
        readonly property bool asked:
            launchermodular.dataSync.activity(nextcloudFolders.syncKey) === "forced"

        running: loading || asked
        visible: loading || asked
    }

    ListView {
        id: folderListView
        visible: configured() && !loading && errorMessage.length === 0
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        clip: true
        model: folderModel

        delegate: Rectangle {
            width: folderListView.width
            height: units.gu(6)
            // The launcher background shows through, as on the other pages.
            color: !model.isFolder && isFileSelected(model.path) ? "#33E95420" : "transparent"

            // Last modification date (WebDAV getlastmodified), right aligned.
            Label {
                id: rowDate
                anchors.right: parent.right
                anchors.rightMargin: units.gu(1)
                anchors.verticalCenter: parent.verticalCenter
                color: nextcloudFolders.inkAlpha(0.65)
                fontSize: "small"
                text: model.mtime > 0
                      ? Qt.formatDateTime(new Date(model.mtime), "dd/MM/yyyy HH:mm") : ""
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: units.gu(1)
                anchors.right: rowDate.left
                anchors.rightMargin: units.gu(1)
                anchors.verticalCenter: parent.verticalCenter
                spacing: units.gu(1)

                Rectangle {
                    width: units.gu(2)
                    height: units.gu(2)
                    radius: units.gu(0.5)
                    visible: !model.isFolder
                    color: !model.isFolder && isFileSelected(model.path) ? "#E95420" : "transparent"
                    border.color: nextcloudFolders.pageInk
                    border.width: 1
                    anchors.verticalCenter: parent.verticalCenter

                    Label {
                        anchors.centerIn: parent
                        text: "\u2713"
                        color: "#FFFFFF"
                        visible: !model.isFolder && isFileSelected(model.path)
                        fontSize: "x-small"
                    }
                }

                Icon {
                    height: units.gu(3)
                    width: height
                    name: model.isFolder ? "folder-symbolic" : "text-x-generic-symbolic"
                    color: nextcloudFolders.pageInk
                    anchors.verticalCenter: parent.verticalCenter
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x
                    elide: Text.ElideRight
                    color: nextcloudFolders.pageInk
                    text: model.name
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (model.isFolder) {
                        openFolder(model.path)
                    } else {
                        toggleFileSelection(model.name, model.path)
                    }
                }
            }
        }

        Label {
            anchors.centerIn: parent
            visible: folderModel && folderModel.count === 0 && !loading && errorMessage.length === 0 && configured()
            color: nextcloudFolders.inkAlpha(0.65)
            text: i18n.tr("This folder is empty")
        }
    }
}
