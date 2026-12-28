import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import Lomiri.Components 1.3
import Lomiri.Thumbnailer 0.1
import MySettings 1.0

import QtQuick.Controls 2.2
import Lomiri.Content 1.3
import "../components"

Item {
    id: lomiriFolders
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("Files")

    property string lomiriRootFolder: MySettings.getHomeLocation()
    property var folderNameFilters: ["*"]

    property string selectedFilePath: ""

    // ============================================================
    // Search models
    // ============================================================

    ListModel {
        id: searchModel
    }

    ListModel {
        id: searchResults
    }

    FolderSearch {
        id: folderSearch
        rootFolder: lomiriRootFolder
        rootAvailable: MySettings.isDirectory(lomiriRootFolder)
        nameFilters: folderNameFilters
        lazy: true
        debugMode: DEBUG_MODE
        resultsModel: searchResults
        indexModel: searchModel
    }

    Component {
        id: contentItemComponent

        ContentItem {}
    }

    ContentPeerPicker {
        id: exportPeerPicker

        visible: false
        anchors.fill: parent
        z: 10

        handler: ContentHandler.Destination
        contentType: ContentType.All

        onPeerSelected: {

            if (selectedFilePath !== "") {

                var items = []

                items.push(
                    contentItemComponent.createObject(
                        lomiriFolders,
                        {
                            "url": "file://" + selectedFilePath
                        }
                    )
                )

                var transfer = peer.request()

                transfer.items = items
                transfer.state = ContentTransfer.Charged

                exportPeerPicker.visible = false
                selectedFilePath = ""
            }
        }

        onCancelPressed: {
            exportPeerPicker.visible = false
            selectedFilePath = ""
        }
    }

    Rectangle {
        id: searchBar

        height: launchermodular.entryBarHeight

        color: "transparent"

        // Same shape and disposition as the "New todo" field: side margins and
        // one shared radius (see the entryBar* properties in Main.qml).
        anchors {
            left: parent.left
            right: parent.right
            leftMargin: launchermodular.entryBarSideMargin
            rightMargin: launchermodular.entryBarSideMargin
        }

        Rectangle {
            id: searchFileBackground

            color:
                launchermodular.settings.backgroundColor

            radius: launchermodular.entryBarRadius

            opacity: launchermodular.entryBarWashOpacity

            anchors.fill: parent
        }

        Icon {
            id: iconBack

            visible:
                folderSearch.folder !=
                "file://" + lomiriRootFolder &&
                searchField.text.length === 0

            anchors {
                left: searchBar.left

                // Fixed margin, like the other entry bars: the font-size
                // setting must not drive a position.
                rightMargin: units.gu(1)

                leftMargin: units.gu(1)

                verticalCenter:
                    parent.verticalCenter
            }

            height:
                parent.height * 0.5

            width:
                height

            name: "revert"

            MouseArea {
                anchors.fill: parent

                onClicked: {
                    folderSearch.folder =
                        folderSearch.parentFolder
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

            height:
                searchBar.height

            color:
                launchermodular.settings.textColor

            background: Rectangle {
                height:
                    parent.height

                color:
                    "transparent"
            }

            placeholderText: ""

            Text {
                anchors.fill: parent

                anchors.leftMargin:
                    units.gu(2)

                anchors.rightMargin: units.gu(1)

                elide: Text.ElideRight

                verticalAlignment:
                    Text.AlignVCenter

                color:
                    launchermodular.entryBarPlaceholderColor

                text:
                    i18n.tr("Search a file")

                visible:
                    searchField.text.length === 0

                // The font size stays the user's setting on this page
                // (folderFontSize); only the shape and colours are shared.
                font.pixelSize:
                    units.gu(
                        launchermodular.settings.folderFontSize
                    )
            }

            inputMethodHints:
                Qt.ImhNoPredictiveText

            onTextChanged: {

                if (text.length > 0) {

                    folderSearch.scheduleSearch(text)

                } else {

                    folderSearch.cancelSearch()

                    // Back to the initial state: the view is fed only by
                    // searchResults, and reassigning the same folder to the
                    // FolderListModel emits nothing (same value), so waiting
                    // for a status change here would leave the page empty.
                    // Refill the visible model from the folder currently
                    // loaded, exactly like the search icon below.
                    folderSearch.initSearchModel()
                }
            }
        }

        ThemedIcon {
            id: iconSearch

            anchors {
                right:
                    searchBar.right

                rightMargin:
                    units.gu(1)

                leftMargin:
                    units.gu(1)

                verticalCenter:
                    parent.verticalCenter
            }

            height:
                parent.height * 0.5

            width:
                height

            // See Home.qml: the glyph of the theme may be missing on a desktop,
            // assets/ carries a copy of both names used here.
            themeName: {
                if (searchField.text.length > 0)
                    return "edit-clear"

                return "find"
            }

            MouseArea {
                anchors.fill: parent

                onClicked: {

                    if (searchField.text.length > 0) {
                        searchField.text = ""
                        folderSearch.initSearchModel()
                    } else if (
                        folderSearch.folder ===
                        "file://" + lomiriRootFolder
                    ) {

                        folderSearch.folder = ""
                    }

                    folderSearch.folder =
                        lomiriRootFolder
                }
            }
        }
    }

    // Search results ListView
    ListView {
        id: searchFileView

        model:
            searchResults

        width:
            parent.width

        anchors {
            fill: parent

            rightMargin:
                units.gu(2)

            leftMargin:
                units.gu(2)

            topMargin:
                units.gu(6)
        }

        clip: true

        focus: true

        delegate: Item {

            width:
                searchFileView.cellWidth

            height:
                searchFileViewName.implicitHeight

            Rectangle {
                id: searchFileRectangle

                opacity:
                    0.9

                color:
                    "#111111"

                height:
                    searchFileViewName.implicitHeight

                width:
                    parent.width

                Row {

                    spacing:
                        units.gu(1)

                    Icon {
                        id: searchFileViewItem

                        visible: true

                        height:
                            units.gu(
                                launchermodular.settings.folderFontSize
                            )

                        width:
                            units.gu(
                                launchermodular.settings.folderFontSize
                            )

                        name:
                            fileIsDir
                                ? "folder-symbolic"
                                : "text-x-generic-symbolic"

                        color:
                            launchermodular.settings.folderFontColor
                    }

                    Text {
                        id: searchFileViewName

                        text:
                            fileName

                        font.pixelSize:
                            units.gu(
                                launchermodular.settings.folderFontSize
                            )

                        color:
                            launchermodular.settings.folderFontColor

                        MouseArea {
                            anchors.fill: parent

                            onClicked: {

                                if (!fileIsDir) {

                                    selectedFilePath =
                                        model.filePath

                                    exportPeerPicker.visible =
                                        true

                                } else {

                                    folderSearch.searchTerm = ""

                                    folderSearch.folder =
                                        model.filePath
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
        running: (folderSearch.loading || folderSearch.indexing)
                 && searchResults.count === 0
        visible: running
    }

    // Same format as the centred messages of the other pages: the file list
    // is empty (empty folder, missing root, or a search without result).
    EmptyStateMessage {
        visible: searchResults.count === 0
                 && !folderSearch.loading && !folderSearch.indexing
        text: !folderSearch.rootAvailable
              ? i18n.tr("Folder not found: %1").arg(folderSearch.currentFolderPath)
              : (folderSearch.searchTerm.length > 0
                 ? i18n.tr("No file matching the search.")
                 : i18n.tr("No file to display."))
    }
}
