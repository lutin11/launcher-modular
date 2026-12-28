import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import Lomiri.Components 1.3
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

    ListModel {
        id: searchModel
    }

    ListModel {
        id: searchResults
    }

    FolderSearch {
        id: folderSearch
        rootFolder: rootVideo
        rootAvailable: MySettings.isDirectory(rootVideo)
        nameFilters: videoNameFilters
        debugMode: DEBUG_MODE
        resultsModel: searchResults
        indexModel: searchModel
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
            visible: folderSearch.folder != "file://" + rootVideo && searchField.text.length === 0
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
                    folderSearch.folder = folderSearch.parentFolder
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
                    folderSearch.scheduleSearch(text)
                } else {
                    folderSearch.cancelSearch()
                    // Back to the initial state: reassigning the same folder
                    // emits nothing (Qt deduplicates the value), so waiting
                    // for a status change here would leave the list empty.
                    // Refill the visible model directly.
                    folderSearch.initSearchModel()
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
                    } else if(folderSearch.folder == "file://" + rootVideo) {
                            folderSearch.folder = ""; // force refresh
                    }
                    folderSearch.folder = rootVideo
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
                                    folderSearch.searchTerm = ""
                                    folderSearch.folder = model.filePath
                                }
                            }
                        }
                    }
                }
            } // Item
        }// delegate Rectangle
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: (folderSearch.loading || folderSearch.indexing)
                 && searchResults.count === 0
        visible: running
    }

    // Same format as the centred messages of the other pages: no video in
    // the folder (missing root, or a search without result).
    EmptyStateMessage {
        visible: searchResults.count === 0
                 && !folderSearch.loading && !folderSearch.indexing
        text: !folderSearch.rootAvailable
              ? i18n.tr("Folder not found: %1").arg(folderSearch.currentFolderPath)
              : (folderSearch.searchTerm.length > 0
                 ? i18n.tr("No video matching the search.")
                 : i18n.tr("No video to display."))
    }
}
