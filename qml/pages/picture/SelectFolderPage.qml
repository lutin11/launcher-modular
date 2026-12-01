import QtQuick 2.12
import Lomiri.Components 1.3
import Qt.labs.folderlistmodel 2.12
import MySettings 1.0

// Folder picker shared by the page settings (pictures, music, videos).
// The caller gives the setting to update, the folder shown first and the
// folder the navigation stops at:
//
//   pageStack.push(Qt.resolvedUrl("../picture/SelectFolderPage.qml"), {
//       settingName: "folderMusic",
//       rootPath: MySettings.getHomeLocation(),
//       startPath: launchermodular.settings.folderMusic
//   })
Page {
    id: folderPicker

    /// Settings property receiving the chosen folder (legacy global setting).
    property string settingName: "folderImage"
    /// Generic target and property, used by the page settings.
    property var target: null
    property string propertyName: ""
    /// Folder the user cannot go above.
    property string rootPath: MySettings.getHomeLocation()
    /// Folder shown when the page opens.
    property string startPath: ""

    property string currentPath: {
        var candidate = startPath.length > 0 ? startPath : rootPath
        if (MySettings.isDirectory(candidate))
            return candidate
        if (MySettings.isDirectory(rootPath))
            return rootPath
        return MySettings.getHomeLocation()
    }

    signal selected(string path)

    function pathToUrl(path) {
        return "file://" + String(path).split("/").map(encodeURIComponent).join("/")
    }

    function goUp() {
        var idx = currentPath.lastIndexOf("/")
        if (idx > 0 && currentPath !== rootPath)
            currentPath = currentPath.substring(0, idx)
        else
            pageStack.pop()
    }

    function applySelection() {
        var path = currentPath
        if (target && propertyName.length > 0)
            target[propertyName] = path
        else if (settingName === "folderMusic")
            launchermodular.settings.folderMusic = path
        else if (settingName === "folderVideo")
            launchermodular.settings.folderVideo = path
        else
            launchermodular.settings.folderImage = path
        selected(path)
        pageStack.pop()
    }

    function enterCurrent() {
        if (listView.currentIndex < 0)
            return
        var item = listView.currentItem
        if (item && item.entryPath)
            currentPath = item.entryPath
    }

    // Only folders are listed: choosing an image or a music file as the
    // "folder" made no sense and left the page empty.
    FolderListModel {
        id: folderModel
        folder: folderPicker.pathToUrl(currentPath)
        showDirs: true
        showFiles: false
    }

    header: PageHeader {
        title: currentPath
        leadingActionBar.actions: [
            Action {
                iconName: "back"
                text: i18n.tr("Back")
                onTriggered: folderPicker.goUp()
            }
        ]
        trailingActionBar.actions: [
            Action {
                iconName: "tick"
                text: i18n.tr("Select")
                onTriggered: folderPicker.applySelection()
            }
        ]
    }

    Rectangle {
        id: folderPickerBackground
        color: "#111111"
        anchors {
            fill: parent
            topMargin: units.gu(6)
        }

        ListView {
            id: listView
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                bottom: selectButton.top
                bottomMargin: units.gu(1)
            }
            model: folderModel
            focus: true
            activeFocusOnTab: true
            currentIndex: count > 0 ? 0 : -1
            clip: true

            Keys.onUpPressed: if (currentIndex > 0) currentIndex--
            Keys.onDownPressed: if (currentIndex < count - 1) currentIndex++
            Keys.onReturnPressed: folderPicker.enterCurrent()
            Keys.onEnterPressed: folderPicker.enterCurrent()

            onCountChanged: {
                if (currentIndex < 0 && count > 0)
                    currentIndex = 0
            }

            delegate: Item {
                width: ListView.view.width
                height: units.gu(5)
                property string entryPath: filePath

                Rectangle {
                    anchors.fill: parent
                    color: ListView.isCurrentItem ? "#26E95420" : "transparent"
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: units.gu(2)
                    spacing: units.gu(1)

                    Icon {
                        name: "folder-symbolic"
                        height: units.gu(3)
                        width: height
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Label {
                        text: fileName
                        color: "#FFFFFF"
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        listView.currentIndex = index
                        folderPicker.currentPath = model.filePath
                    }
                }
            }
        }

        Button {
            id: selectButton
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                leftMargin: units.gu(2)
                rightMargin: units.gu(2)
                bottomMargin: units.gu(2)
            }
            height: units.gu(4.5)
            text: i18n.tr("Select this folder")
            activeFocusOnTab: true
            onClicked: folderPicker.applySelection()
        }

        Label {
            anchors.centerIn: parent
            width: parent.width - units.gu(4)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#FFFFFF"
            visible: folderModel.status === FolderListModel.Ready && folderModel.count === 0
            text: i18n.tr("This folder contains no sub-folder.")
        }
    }

    Keys.onBackPressed: folderPicker.goUp()
}
