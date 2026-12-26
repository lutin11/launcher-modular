import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Content 1.3
import MySettings 1.0
import Lomiri.DownloadManager 1.2
import Terminalaccess 1.0
import "../components"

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
          action: function() {
              nextcloudFolders.loading = false
              nextcloudFolders.selectedFiles = []
              nextcloudFolders.fetchFolder(nextcloudFolders.currentPath)
          } }
    ]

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

    onVisibleChanged: {
        if (visible) {
            loadAccount()
            if (configured() && currentPath.length > 0)
                fetchFolder(currentPath)
        }
    }

    Component.onCompleted: {
        Terminalaccess.makePath(downloadCacheDir)
        loadAccount()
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
    }

    function configured() {
        return !!(accountUrl && accountUser && accountPassword)
    }

    /**
     * Build webDav URL
     * /remote.php/dav/files/<username>/<chemin>
     */
    function davUrl(path) {
        var base = accountUrl.replace(/\/+$/, "")
        var cleanPath = path.split("/").map(encodeURIComponent).join("/")
        return base + "/remote.php/dav/files/" + encodeURIComponent(accountUser) + cleanPath
    }

    function decodeXmlEntities(s) {
        return s.replace(/&amp;/g, "&")
                .replace(/&lt;/g, "<")
                .replace(/&gt;/g, ">")
                .replace(/&quot;/g, "\"")
                .replace(/&#39;/g, "'")
    }

    function expectedSelfPath(path) {
        var cleanPath = path.split("/").map(encodeURIComponent).join("/")
        return "/remote.php/dav/files/" + encodeURIComponent(accountUser) + cleanPath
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

    function fetchFolder(path) {
        loading = true
        // A failure must not outlive the request that raised it: the folder
        // list stays hidden while errorMessage is set, so one aborted request
        // kept showing "Network error" over a folder that loaded fine later.
        nextcloudFolders.errorMessage = ""

        var xhr = new XMLHttpRequest()
        xhr.open("PROPFIND", davUrl(path))
        xhr.setRequestHeader("Depth", "1")
        xhr.setRequestHeader("Content-Type", "application/xml; charset=utf-8")
        xhr.setRequestHeader("Authorization", "Basic " + Qt.btoa(accountUser + ":" + accountPassword))

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            // Root properties are addressed through the id inside this
            // callback: an unqualified write can land on the read-only QML
            // global object ("Invalid write to global property", seen in
            // the field at this line).
            // The id itself is null once the page has been destroyed, which
            // the pager does to pages that are no longer neighbours: a reply
            // landing after that belongs to nobody (Qt 5.12 report: "Value
            // is null and could not be converted to an object").
            if (!nextcloudFolders) return
            nextcloudFolders.loading = false

            if (xhr.status === 207) {
                var entries = parseWebDavEntries(xhr.responseText, path)
                folderModel.clear()
                for (var i = 0; i < entries.length; i++) {
                    folderModel.append(entries[i])
                }
                nextcloudFolders.currentPath = path
            } else if (xhr.status === 401) {
                nextcloudFolders.errorMessage = i18n.tr("Authentication failed. Check username/app password.")
            } else if (xhr.status === 0) {
                nextcloudFolders.errorMessage = i18n.tr("Network error. Check server URL and connectivity.")
            } else {
                nextcloudFolders.errorMessage = i18n.tr("Error %1 while loading folder.").arg(xhr.status)
            }
        }

        var body = '<?xml version="1.0" encoding="utf-8" ?>' +
                   '<d:propfind xmlns:d="DAV:">' +
                   '<d:prop><d:resourcetype/><d:displayname/><d:getlastmodified/></d:prop>' +
                   '</d:propfind>'
        xhr.send(body)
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
        var xhr = new XMLHttpRequest()
        xhr.open("GET", davUrl(file.path))
        xhr.responseType = "arraybuffer"
        xhr.setRequestHeader("Authorization", "Basic " + Qt.btoa(accountUser + ":" + accountPassword))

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
        running: loading
        visible: loading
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
