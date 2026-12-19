import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import Lomiri.Components 1.3
import Qt.labs.folderlistmodel 2.12
import Lomiri.Thumbnailer 0.1
import MySettings 1.0
import Platform 1.0

import QtQuick.Controls 2.2
import "../components"

Item {
    id: videos
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("Videos")

    // The folder can be changed in the page settings; the platform default is
    // used when the setting is empty.
    property string rootVideo: launchermodular.settings.folderVideo.length > 0
                             ? launchermodular.settings.folderVideo
                             : MySettings.getVideoLocation()
    property var videoNameFilters: ["*.mp4", "*.m4v", "*.webm", "*.mkv", "*.avi", "*.3gp", "*.ogv", "*.flv"]
    property string searchTerm: ""
    property var folders: []
    property bool initialParsingDone: false
    property string parentFolder: launchermodular.settings.folderVideo.length > 0
                                ? launchermodular.settings.folderVideo
                                : MySettings.getVideoLocation()
    property string pendingSearch: ""

    ListModel {
        id: searchModel
    }

    ListModel {
        id: searchResults
    }

    Timer {
        id: searchDebounce
        interval: 200
        repeat: false
        onTriggered: searchVideo(pendingSearch)
    }

    FolderListModel {
        id: videoFileModel
        folder: rootVideo
        showDotAndDotDot: false
        showDirsFirst: true
        showDirs: true
        showFiles: true
        nameFilters: videoNameFilters
        rootFolder: rootVideo

        onFolderChanged: {
            if (!String(folder).startsWith("file://" + rootVideo)) {
                videoFileModel.folder = rootVideo; // Revenir à la racine
            } else {
                videoFileModel.folder = folder
            }
        }
        onStatusChanged: if (videoFileModel.status == FolderListModel.Ready) {
            if (!initialParsingDone) {
                parseForder()
            } else {
                initSearchModel()
            }
        }
    }

    function initSearchModel() {
        searchResults.clear()
        for (var i = 0; i < videoFileModel.count; i++) {
            let filePath = videoFileModel.get(i, "filePath")
            let fileName = videoFileModel.get(i, "fileName")
            let fileIsDir = videoFileModel.get(i, "fileIsDir")
            parentFolder = videoFileModel.parentFolder
            searchResults.append({filePath : filePath, fileName : fileName, fileIsDir: fileIsDir});
        }
    }

    function parseForder() {
        for (var i = 0; i < videoFileModel.count; i++) {
            let filePath = videoFileModel.get(i, "filePath")
            let fileName = videoFileModel.get(i, "fileName")
            let fileIsDir = videoFileModel.get(i, "fileIsDir")

            if (!fileIsDir) {
                searchModel.append({filePath : filePath, fileName : fileName, fileIsDir: fileIsDir});
            } else {
                folders.push(filePath)
            }
        }
        parseNextFolder()
    }

    function parseNextFolder() {
        if(folders.length > 0) {
            let aFolder = folders.pop();
            videoFileModel.folder = aFolder;
        } else {
            initialParsingDone = true;
            if (DEBUG_MODE) console.log("searching model complet")
            // "file://" + root is the root itself, a subfolder of it would
            // also pass a startsWith test and must still go through the
            // folder change below.
            var atRoot = String(videoFileModel.folder) === "file://" + rootVideo
            videoFileModel.folder = rootVideo;
            if (atRoot) {
                // The root was never left (a folder that only holds videos):
                // reassigning the same folder emits nothing (Qt deduplicates
                // the value) and the status change that fills the visible
                // model would never come. Fill it here (initSearchModel
                // clears first, so a later repeat is harmless).
                initSearchModel();
            }
        }
    }

    // Encode each path segment: file names often contain spaces or accents,
    // and Qt.openUrlExternally needs a valid URL.
    function openVideo(path) {
        var encoded = path.split("/").map(encodeURIComponent).join("/")
        var url = (Platform.isTouch ? "video://" : "file://") + encoded
        if (Platform.isTouch)
            Qt.openUrlExternally(url)
        else
            Platform.openExternally(url)
    }

    function searchVideo(term) {
        if (DEBUG_MODE) console.log("searchVideo with term:" + term)
        searchTerm = term
        var results = []
        var termLower = term.toLowerCase()
        for (var i = 0; i < searchModel.count; i++) {
            var item = searchModel.get(i);
            if (item.fileName.toLowerCase().indexOf(termLower) !== -1) {
                results.push({filePath: item.filePath, fileName: item.fileName, fileIsDir: item.fileIsDir});
            }
        }
        searchResults.clear()
        for (var j = 0; j < results.length; j++) {
            searchResults.append(results[j]);
        }
    }

    Rectangle {
        id: searchBar
        height: launchermodular.entryBarHeight
        color: "transparent"

        // Same shape and disposition as the "New todo" field (see the
        // entryBar* properties in Main.qml).
        anchors {
            left: parent.left
            right: parent.right
            leftMargin: launchermodular.entryBarSideMargin
            rightMargin: launchermodular.entryBarSideMargin
        }

        Rectangle {
            id: searchVideoBackground
            color: launchermodular.settings.backgroundColor
            radius: launchermodular.entryBarRadius
            opacity: launchermodular.entryBarWashOpacity
            anchors.fill: parent
        }
        Icon {
            id: iconBack
            visible: videoFileModel.folder != "file://" + rootVideo && searchField.text.length === 0
            anchors {
                left: searchBar.left
                // Fixed margin, like the other entry bars: the font-size
                // setting must not drive a position.
                rightMargin: units.gu(1)
                leftMargin: units.gu(1)
                verticalCenter: parent.verticalCenter
            }
            height: parent.height*0.5
            width: height
            name: "revert"

            MouseArea {
                anchors.fill: parent
                onClicked:{
                    videoFileModel.folder = videoFileModel.parentFolder
                }
            }
        }

        LauncherTextField {
            id: searchField
            focus: false
            anchors {
                left: iconBack.right
                right: iconSearch.left
            }
            height: searchBar.height
            color: launchermodular.settings.textColor
            background: Rectangle {
              height: parent.height
              color: "transparent"
            }

            placeholderText: ""
            // Custom placeholder
            Text {
                anchors.fill: parent
                anchors.leftMargin: units.gu(2)
                anchors.rightMargin: units.gu(1)
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                color: launchermodular.entryBarPlaceholderColor
                text: i18n.tr("Search your video")
                visible: searchField.text.length == 0
                // The font size stays the user's setting on this page
                // (videoFontSize); only the shape and colours are shared.
                font.pixelSize: units.gu(launchermodular.settings.videoFontSize)
            }
            inputMethodHints: Qt.ImhNoPredictiveText
            onTextChanged: {
                if(text.length > 0) {
                    pendingSearch = text
                    searchDebounce.restart()
                } else {
                    searchDebounce.stop()
                    searchTerm = ""
                    // Back to the initial state: reassigning the same folder
                    // emits nothing (Qt deduplicates the value), so waiting
                    // for a status change here would leave the list empty.
                    // Refill the visible model directly.
                    initSearchModel()
                }
            }
        }
        ThemedIcon {
            id: iconSearch
            anchors {
                right: searchBar.right
                rightMargin: units.gu(1)
                leftMargin: units.gu(1)
                verticalCenter: parent.verticalCenter
            }
            height: parent.height*0.5
            width: height
            // See Home.qml: the glyph of the theme may be missing on a desktop,
            // assets/ carries a copy of both names used here.
            themeName: {
                if (searchField.text.length > 0) {
                    "edit-clear"
                } else {
                    "find"
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked:{
                    if(searchField.text.length > 0){
                        searchField.text = ""
                        searchField.focus = false
                    } else if(videoFileModel.folder == "file://" + rootVideo) {
                            videoFileModel.folder = ""; // force refresh
                    }
                    videoFileModel.folder = rootVideo
                }
            }
        }
    }

    ListView {
        id: searchVideoView
        model: searchResults

        width: parent.width
        anchors {
            fill: parent
            rightMargin: units.gu(2)
            leftMargin: units.gu(2)
            topMargin: units.gu(6)
        }
        clip: true  // To avoid rendering content outside of the visible area

        focus: true

        delegate: Item {
            width: searchVideoView.cellWidth
            height: searchVideoViewName.implicitHeight

            Rectangle {
                id: searchVideoRectangle
                opacity: 0.9
                color: "#111111"
                height: searchVideoViewName.implicitHeight
                width: parent.width

                Row {
                    spacing: units.gu(1)
                    Icon {
                        id: searchVideoViewItem
                        visible: true
                        height: units.gu(launchermodular.settings.videoFontSize)
                        width: units.gu(launchermodular.settings.videoFontSize)
                        name: fileIsDir ? "folder-symbolic" : "stock_video"
                        color: "#E95420"
                    }
                    Text {
                        id: searchVideoViewName
                        text: fileName
                        font.pixelSize: units.gu(launchermodular.settings.videoFontSize)
                        font.bold: fileIsDir ? true : false
                        color: "#E95420"

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                if (!fileIsDir) {
                                    // Ubuntu Touch knows the video:// scheme and
                                    // opens its media player. A desktop has no
                                    // such handler: use file:// so xdg-open
                                    // starts the default video player.
                                    openVideo(model.filePath)
                                } else {
                                    searchTerm = ""
                                    videoFileModel.folder = model.filePath
                                }
                            }
                        }
                    }
                }
            } // Item
        }// delegate Rectangle
    }

    // Same format as the centred messages of the other pages: no video in
    // the folder (or a search without result).
    EmptyStateMessage {
        visible: searchResults.count === 0
        text: searchTerm.length > 0 ? i18n.tr("No video matching the search.")
                                    : i18n.tr("No video to display.")
    }
}
