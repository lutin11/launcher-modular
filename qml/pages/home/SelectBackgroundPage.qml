import QtQuick 2.12
import Lomiri.Components 1.3
import Qt.labs.folderlistmodel 2.12
import MySettings 1.0
import Platform 1.0

// Wallpaper picker used by the Home settings. It starts in the Pictures folder
// and can walk up to the home folder. It offers the launcher's bundled
// wallpaper, the system/desktop wallpaper, no wallpaper, or a custom image.
Page {
    id: backgroundPicker

    property string rootPath: MySettings.getHomeLocation()
    property string currentPath: {
        var pictures = Platform.picturesLocation()
        if (pictures.length > 0 && pictures.indexOf(rootPath) === 0)
            return pictures
        return rootPath
    }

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

    function chooseMode(mode) {
        launchermodular.settings.backgroundMode = mode
        pageStack.pop()
    }

    function choose(path) {
        launchermodular.settings.backgroundMode = "custom"
        launchermodular.settings.backgroundImage = path
        pageStack.pop()
    }

    header: PageHeader {
        title: backgroundPicker.currentPath
        leadingActionBar.actions: [
            Action {
                iconName: "back"
                text: i18n.tr("Back")
                onTriggered: backgroundPicker.goUp()
            }
        ]
    }

    Rectangle {
        anchors.fill: parent
        color: "#111111"
        anchors.topMargin: units.gu(6)

        Column {
            anchors.fill: parent

            Column {
                id: fixedOptions
                width: parent.width

                ListItem {
                    id: defaultWallpaperItem
                    width: parent.width
                    height: defaultWallpaperLayout.height + (divider.visible ? divider.height : 0)
                    divider.visible: false

                    ListItemLayout {
                        id: defaultWallpaperLayout
                        title.text: i18n.tr("Default wallpaper")
                        subtitle.text: i18n.tr("Bundled with the launcher")
                        title.color: "#ffffff"
                        subtitle.color: "#AEA79F"

                        LomiriShape {
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(5)
                            height: width
                            radius: "medium"
                            source: Image {
                                source: Qt.resolvedUrl("../../../assets/wallpaper.png")
                                sourceSize.width: units.gu(5)
                                sourceSize.height: units.gu(5)
                                asynchronous: true
                            }
                        }

                        Icon {
                            name: "tick"
                            visible: launchermodular.effectiveBackgroundMode === "default"
                            SlotsLayout.position: SlotsLayout.Trailing
                            width: units.gu(2)
                            height: width
                        }
                    }

                    onClicked: backgroundPicker.chooseMode("default")
                }

                ListItem {
                    id: systemWallpaperItem
                    width: parent.width
                    height: systemWallpaperLayout.height + (divider.visible ? divider.height : 0)
                    divider.visible: false

                    ListItemLayout {
                        id: systemWallpaperLayout
                        title.text: i18n.tr("System wallpaper")
                        title.color: "#ffffff"

                        Icon {
                            name: "tick"
                            visible: launchermodular.effectiveBackgroundMode === "system"
                            SlotsLayout.position: SlotsLayout.Trailing
                            width: units.gu(2)
                            height: width
                        }
                    }

                    onClicked: backgroundPicker.chooseMode("system")
                }

                // No "Solid colour" entry here: the colour palette lives
                // directly in the Home settings (see home/Settings.qml), so
                // this page only selects the image (or none).
                ListItem {
                    id: noWallpaperItem
                    width: parent.width
                    height: noWallpaperLayout.height + (divider.visible ? divider.height : 0)
                    divider.visible: false

                    ListItemLayout {
                        id: noWallpaperLayout
                        title.text: i18n.tr("No wallpaper")
                        subtitle.text: i18n.tr("The background opacity applies")
                        title.color: "#ffffff"
                        subtitle.color: "#AEA79F"

                        Icon {
                            name: "tick"
                            visible: launchermodular.effectiveBackgroundMode === "none"
                            SlotsLayout.position: SlotsLayout.Trailing
                            width: units.gu(2)
                            height: width
                        }
                    }

                    onClicked: backgroundPicker.chooseMode("none")
                }

                // Report of the maintainer: picking the default wallpaper
                // looked like nothing happened. The mode is applied and the
                // image loads, but the colour layer drawn above it (the
                // «Overlay opacity» slider of the Home settings, 70 % of black
                // by default) hides it to a few RGB units, and this page pops
                // straight back. So the picker says where the knob is; it does
                // not touch the setting, which belongs to the user.
                //
                // Inside fixedOptions on purpose: the file list below sizes
                // itself from fixedOptions.height.
                Label {
                    width: parent.width - units.gu(4)
                    x: units.gu(2)
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.4)
                    visible: launchermodular.effectiveBackgroundMode !== "none"
                             && launchermodular.effectiveBackgroundMode !== "color"
                    text: i18n.tr("A colour layer is drawn over the wallpaper. If the image stays hard to see, lower 'Overlay opacity' in the Home settings.")
                }
            }

            FolderListModel {
                id: folderModel
                folder: backgroundPicker.pathToUrl(backgroundPicker.currentPath)
                showDirs: true
                showFiles: true
                showDirsFirst: true
                sortField: FolderListModel.Name
                nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp",
                              "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"]
            }

            ListView {
                id: fileList
                width: parent.width
                height: parent.height - fixedOptions.height
                clip: true
                model: folderModel

                delegate: ListItem {
                    width: ListView.view.width
                    height: units.gu(7)
                    divider.visible: false

                    Image {
                        id: thumbnail
                        source: fileIsDir ? "" : fileURL
                        sourceSize.width: units.gu(10)
                        sourceSize.height: units.gu(10)
                        asynchronous: true
                        cache: true
                        visible: false
                    }

                    ListItemLayout {
                        title.text: fileName
                        title.color: "#ffffff"
                        title.elide: Text.ElideRight

                        Item {
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(5)
                            height: width

                            LomiriShape {
                                anchors.fill: parent
                                radius: "medium"
                                source: thumbnail
                                visible: !fileIsDir
                            }

                            Icon {
                                anchors.centerIn: parent
                                name: "folder-symbolic"
                                width: units.gu(3)
                                height: width
                                visible: fileIsDir
                            }
                        }
                    }

                    onClicked: {
                        if (fileIsDir)
                            backgroundPicker.currentPath = filePath
                        else
                            backgroundPicker.choose(filePath)
                    }
                }
            }
        }

        Label {
            anchors.centerIn: parent
            width: parent.width - units.gu(4)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#AEA79F"
            visible: folderModel.status === FolderListModel.Ready && folderModel.count === 0
            text: i18n.tr("This folder contains no image.")
        }

        Label {
            anchors.centerIn: parent
            width: parent.width - units.gu(4)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#AEA79F"
            visible: folderModel.status === FolderListModel.Error
            text: i18n.tr("This folder cannot be read.")
        }
    }

    Keys.onBackPressed: backgroundPicker.goUp()
}
