import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import Qt.labs.settings 1.0
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import "pages"
import Lomiri.Components.Popups 1.3
import Lomiri.Components.Themes 1.3
import Qt.labs.folderlistmodel 2.12
import MySettings 1.0
import Platform 1.0
import "helpers/PageRequirements.js" as PageRequirements

Page {
    id: pageSettings

    // A Home page is required; a duplicate Home (created by an older version)
    // can still be removed as long as one remains.
    function homeCount() {
        var count = 0
        for (var index = 0; index < launchermodular.pageModel.count; index++) {
            if (launchermodular.pageModel.get(index).name.split(".")[0].toLowerCase() === "home")
                count++
        }
        return count
    }

    header: PageHeader {
        id: headerSettings
        title: i18n.tr("Page management");

        leadingActionBar.actions: [
            Action {
                iconName: "back"
                text: i18n.tr("Back")
                onTriggered: {
                    launchermodular.settings.page = launchermodular.getPageArray();
                    pageStack.pop();
                }
            }
        ]
        trailingActionBar {
            actions: [
                Action {
                    iconName: "add"
                    text: i18n.tr("Add")
                    onTriggered: {
                        PopupUtils.open(listPageDialog);
                    }
                }
           ]
           numberOfSlots: 2
        }
    }

    Component {
        id: listPageDialog
        Dialog {
            id: listPageDialogue
            text: i18n.tr("Choose a page")

            Flickable {
                id: flickableFolder
                height: units.gu(22)
                contentHeight: customPageFolder.height+pageFolder.height
                flickableDirection: Flickable.VerticalFlick
                clip: true

                ScrollBar.vertical: ScrollBar {
                    active: true;

                    onActiveChanged: {
                        if (!active)
                            active = true;
                    }
                }

                ListView {
                    id: customPageFolder
                    model: folderModelCustom
                    interactive: false
                    height: contentHeight
                    width: parent.width

                    FolderListModel {
                        id: folderModelCustom
                        nameFilters: ["*.qml"]
                        folder: MySettings.getHomeLocation()+"/.launchermodular/pages/"
                        showDirs: false
                    }

                    delegate: ListItem {
                        ListItemLayout {
                            height: modelLayout2.height + (divider.visible ? divider.height : 0)
                            id: modelLayout2
                            title.text: i18n.tr(fileBaseName)
                            LomiriShape {
                                source: Image {
                                    id: customPageImage
                                    // Personal pages keep their icon beside
                                    // themselves; when they ship none, the
                                    // "?" of an unknown page is shown.
                                    source: launchermodular.pageIcon({
                                        "icon": MySettings.getHomeLocation()
                                                + "/.launchermodular/pages/"
                                                + fileBaseName.toLowerCase()
                                                + "/assets/icon.svg",
                                        "name": fileName
                                    })
                                    sourceSize.width: units.gu(4)
                                    sourceSize.height: units.gu(4)
                                    asynchronous: true
                                    smooth: true
                                }
                                SlotsLayout.position: SlotsLayout.Leading;
                                width: units.gu(4)
                                height: width
                                radius : "medium"
                            }
                        }
                        divider.visible: false
                        onClicked: {
                            // A second Home makes no sense: a Home page is
                            // always required and it is not removable. Only a
                            // Home entry is refused; the other pages are added
                            // normally.
                            if (fileName === "Home.qml") {
                                for (var pageIndex = 0; pageIndex < launchermodular.pageModel.count; pageIndex++) {
                                    if (launchermodular.pageModel.get(pageIndex).name === "Home.qml")
                                        return
                                }
                            }
                            // A personal page is code that runs with the
                            // rights of the launcher: confirm before adding.
                            PopupUtils.open(customPageConfirmDialog, pageSettings, {
                                "pageFileName": fileName,
                                "pageBaseName": fileBaseName
                            })
                        }
                    }
                }

                // Confirmation before adding a page of ~/.launchermodular/
                // pages: a third-party QML file is executed, not data.
                Component {
                    id: customPageConfirmDialog
                    Dialog {
                        id: customPageConfirmDialogue
                        property string pageFileName: ""
                        property string pageBaseName: ""
                        title: i18n.tr("Add this page?")
                        text: i18n.tr("A personal page is a program: it runs with the same rights as the launcher and can do anything the launcher can do. Only add pages you trust.")

                        Item {
                            height: units.gu(5)
                            width: parent.width
                            Button {
                                anchors.left: parent.left
                                height: units.gu(4)
                                width: (parent.width/2)-units.gu(2)
                                text: i18n.tr("Add")
                                color: "#0E8420"
                                onClicked: {
                                    launchermodular.pageModel.append({
                                        "name": pageFileName,
                                        "icon": MySettings.getHomeLocation() + "/.launchermodular/pages/" + pageBaseName.toLowerCase() + "/assets/icon.svg",
                                        "data": {},
                                        "directory": MySettings.getHomeLocation() + "/.launchermodular/pages/",
                                        "uid": launchermodular.newPageUid()
                                    })
                                    launchermodular.logCustomImport("page", pageFileName, "")
                                    PopupUtils.close(customPageConfirmDialogue)
                                    PopupUtils.close(listPageDialogue)
                                }
                            }
                            Button {
                                anchors.right: parent.right
                                height: units.gu(4)
                                width: (parent.width/2)-units.gu(2)
                                text: i18n.tr("Cancel")
                                onClicked: PopupUtils.close(customPageConfirmDialogue)
                            }
                        }
                    }
                }

                ListView {
                    id: pageFolder
                    model: folderModel
                    interactive: false
                    anchors.top: customPageFolder.bottom
                    height: contentHeight
                    width: parent.width

                    FolderListModel {
                        id: folderModel
                        nameFilters: ["*.qml"]
                        folder: "pages/"
                        showDirs: false
                    }

                    delegate: ListItem {
                        // Pages that need an external module missing from this machine
                        // cannot be added, so they are not offered. Personal pages are
                        // never filtered. Qt.labs.folderlistmodel has no pattern property
                        // to drop them from the model, so the row is collapsed and made
                        // inert instead: an invisible item receives no click.
                        property bool usable: PageRequirements.isAvailable(Platform, fileName)
                        visible: usable
                        height: usable ? (modelLayout3.height + (divider.visible ? divider.height : 0)) : 0

                        ListItemLayout {
                            height: modelLayout3.height + (divider.visible ? divider.height : 0)
                            id: modelLayout3
                            title.text: i18n.tr(fileBaseName)
                            LomiriShape {
                                source: Image {
                                    id: pageImage
                                    // Same rule as everywhere: the icon of the
                                    // page directory, or the "?" of a page that
                                    // has none.
                                    source: launchermodular.pageIcon({
                                        "icon": "pages/"
                                                + fileBaseName.toLowerCase()
                                                + "/assets/icon.svg",
                                        "name": fileName
                                    })
                                    sourceSize.width: units.gu(4)
                                    sourceSize.height: units.gu(4)
                                    asynchronous: true
                                    smooth: true
                                }
                                SlotsLayout.position: SlotsLayout.Leading;
                                width: units.gu(4)
                                height: width
                                radius : "medium"
                            }
                        }
                        divider.visible: false
                        onClicked: {
                            // A second Home makes no sense: a Home page is
                            // always required and it is not removable. Only a
                            // Home entry is refused; the other pages are added
                            // normally.
                            if (fileName === "Home.qml") {
                                for (var pageIndex = 0; pageIndex < launchermodular.pageModel.count; pageIndex++) {
                                    if (launchermodular.pageModel.get(pageIndex).name === "Home.qml")
                                        return
                                }
                            }
                            launchermodular.pageModel.append({
                                "name": fileName,
                                "icon": "pages/" + fileBaseName.toLowerCase() + "/assets/icon.svg",
                                "data": {},
                                "directory": "pages/",
                                "uid": launchermodular.newPageUid()
                            })
                            PopupUtils.close(listPageDialogue)
                        }
                    }
                }
            }

            Button {
                text: i18n.tr("Cancel")
                color: Theme.palette.normal.overlaySecondaryText
                onClicked: PopupUtils.close(listPageDialogue)
            }
        }
    }

    // Index of the page waiting for the deletion confirmation, -1 when none.
    // The index is captured when the dialog opens because grid delegates can
    // be recycled while the dialog is up.
    property int pendingDeleteIndex: -1

    // Guide format for destructive actions (audit U7): the destructive button
    // carries the semantic negative colour and comes first, the secondary
    // "Cancel" stays grey.
    Component {
        id: deletePageDialog
        Dialog {
            id: deletePageDialogue
            title: i18n.tr("Delete page")
            text: pageSettings.pendingDeleteIndex >= 0
                  && pageSettings.pendingDeleteIndex < launchermodular.pageModel.count
                  ? i18n.tr("Remove %1 from the launcher?").arg(
                        i18n.tr(launchermodular.pageModel.get(pageSettings.pendingDeleteIndex)
                            .name.split(".")[0]))
                  : i18n.tr("Remove this page from the launcher?")

            Button {
                text: i18n.tr("Delete")
                // Lomiri Button.color takes a colour value: the semantic
                // negative colour of the guide (audit U7).
                color: Theme.palette.normal.negative
                onClicked: {
                    var index = pageSettings.pendingDeleteIndex
                    pageSettings.pendingDeleteIndex = -1
                    PopupUtils.close(deletePageDialogue)
                    if (index < 0 || index >= launchermodular.pageModel.count)
                        return
                    // A Home page is required: never delete the last one.
                    if (launchermodular.pageModel.get(index).name.split(".")[0].toLowerCase() === "home"
                            && pageSettings.homeCount() <= 1)
                        return
                    if (index === pageSettings.selectedIndex)
                        pageSettings.selectedIndex = -1
                    else if (index < pageSettings.selectedIndex)
                        pageSettings.selectedIndex--
                    launchermodular.pageModel.remove(index)
                }
            }

            Button {
                text: i18n.tr("Cancel")
                color: Theme.palette.normal.overlaySecondaryText
                onClicked: {
                    pageSettings.pendingDeleteIndex = -1
                    PopupUtils.close(deletePageDialogue)
                }
            }
        }
    }

    // Index of the page selected for reordering, -1 when none. A long press
    // selects a page; the arrows above the list then move it.
    property int selectedIndex: -1

    readonly property bool hasSelectedPage: selectedIndex >= 0
                                            && selectedIndex < launchermodular.pageModel.count
    readonly property bool canMoveLeft: hasSelectedPage && selectedIndex > 0
    readonly property bool canMoveRight: hasSelectedPage
                                         && selectedIndex < launchermodular.pageModel.count - 1

    // ListModel.move() shifts the other entries, which swaps two adjacent
    // pages and keeps the order of the rest.
    function moveSelectedPage(delta) {
        if (!hasSelectedPage)
            return
        var target = selectedIndex + delta
        if (target < 0 || target >= launchermodular.pageModel.count)
            return
        launchermodular.pageModel.move(selectedIndex, target, 1)
        selectedIndex = target
        pageFavoriteView.positionViewAtIndex(target, ListView.Contain)
    }

    Rectangle {
        id:mainsettings
        anchors.fill: parent
        color: "#111111"
        anchors.topMargin: units.gu(6)

        Column {
            anchors.centerIn: parent
            width: parent.width
            spacing: units.gu(1)

            // Reordering toolbar: the arrows replace the hint once a long
            // press has selected a page. Its height is always reserved so the
            // list does not jump when the selection appears.
            Item {
                id: reorderBar
                width: parent.width
                height: units.gu(6)

                Label {
                    anchors.centerIn: parent
                    visible: !pageSettings.hasSelectedPage
                    text: i18n.tr("Long press a page to move it")
                    color: "#AEA79F"
                }

                Icon {
                    id: moveLeftIcon
                    name: "go-previous"
                    width: units.gu(4)
                    height: width
                    anchors.left: parent.left
                    anchors.leftMargin: units.gu(2)
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pageSettings.hasSelectedPage
                    // Disabled state is conveyed by opacity alone (audit U6:
                    // no hard-coded grey on themed icons).
                    opacity: pageSettings.canMoveLeft ? 1 : 0.5
                    Accessible.name: i18n.tr("Move page left")

                    MouseArea {
                        anchors.fill: parent
                        // Touch target gu(6) (audit U5), negative margins grow
                        // the MouseArea beyond the icon.
                        anchors.margins: units.gu(-1)
                        enabled: pageSettings.canMoveLeft
                        onClicked: pageSettings.moveSelectedPage(-1)
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: pageSettings.hasSelectedPage
                    text: i18n.tr("Move page")
                    color: "#ffffff"
                }

                Icon {
                    id: moveRightIcon
                    name: "go-next"
                    width: units.gu(4)
                    height: width
                    anchors.right: parent.right
                    anchors.rightMargin: units.gu(2)
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pageSettings.hasSelectedPage
                    // Disabled state is conveyed by opacity alone (audit U6).
                    opacity: pageSettings.canMoveRight ? 1 : 0.5
                    Accessible.name: i18n.tr("Move page right")

                    MouseArea {
                        anchors.fill: parent
                        // Touch target gu(6) (audit U5), negative margins grow
                        // the MouseArea beyond the icon.
                        anchors.margins: units.gu(-1)
                        enabled: pageSettings.canMoveRight
                        onClicked: pageSettings.moveSelectedPage(1)
                    }
                }
            }

            ListView {
                id: pageFavoriteView
                width: parent.width
                height: units.gu(37)
                clip: true
                orientation: ListView.Horizontal
                flickableDirection: Flickable.HorizontalFlick

                model: launchermodular.pageModel

                delegate: ListItem {
                    width: units.gu(20)
                    height: units.gu(37)
                    divider.visible: false

                    Image {
                        id: imgIcons
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.topMargin: units.gu(6)
                        width: parent.width-units.gu(2)
                        height: parent.height-units.gu(6)
                        source: launchermodular.backgroundImageSource
                        fillMode: Image.PreserveAspectCrop
                        visible: false
                    }

                    LomiriShape {
                        id: pagePreview
                        source: imgIcons
                        anchors.topMargin: units.gu(6)
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width-units.gu(2)
                        height: parent.height-units.gu(6)
                        radius : "medium"
                        sourceFillMode: LomiriShape.PreserveAspectCrop

                        Rectangle {
                            anchors.fill: parent
                            color: launchermodular.settings.backgroundColor
                            opacity: launchermodular.settings.backgroundOpacity
                        }

                        Image {
                            id: background
                            anchors.fill: parent
                            source: "pages/"+name.split(".")[0].toLowerCase()+"/assets/page.png"
                        }


                    }

                    // Orange frame marking the page the arrows act on.
                    Rectangle {
                        anchors.fill: pagePreview
                        anchors.margins: -units.gu(0.5)
                        color: "transparent"
                        border.color: "#E95420"
                        border.width: units.dp(2)
                        radius: units.gu(2)
                        visible: index === pageSettings.selectedIndex
                    }

                    Rectangle {
                        width: imgIcons.width;
                        height: namePage.contentHeight+units.gu(2)
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: imgIcons.bottom
                        opacity: 0.8
                        radius: 8

                        Text{
                            id: namePage
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width;
                            text : name.split(".")[0]
                            wrapMode:Text.WordWrap
                        }
                    }

                    Rectangle {
                        id: actionDelete
                        width: units.gu(4)
                        height: units.gu(4)
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: units.gu(1)
                        radius: units.gu(4)
                        visible: false

                        Icon {
                            name: "delete"
                            anchors.horizontalCenter: parent.horizontalCenter; anchors.verticalCenter: parent.verticalCenter;
                            width: units.gu(2)
                            height: units.gu(2)
                            color: "#ED3146"
                        }

                        MouseArea {
                            anchors.fill: parent
                            // Enlarge the touch target from gu(4) to gu(6)
                            // without moving the icon (audit U5): negative
                            // margins grow the MouseArea beyond the icon.
                            anchors.margins: units.gu(-1)
                            onClicked: {
                                if (name.split(".")[0].toLowerCase() === "home"
                                        && pageSettings.homeCount() <= 1)
                                    return
                                // Deleting a page is destructive: ask first
                                // (audit U7).
                                pageSettings.pendingDeleteIndex = index
                                PopupUtils.open(deletePageDialog)
                            }
                        }

                    }

                    Component.onCompleted: {
                        if (name.split(".")[0].toLowerCase() !== "home") {
                            actionDelete.visible = true
                        } else {
                            actionDelete.visible = pageSettings.homeCount() > 1
                        }
                    }
                    onPressAndHold: pageSettings.selectedIndex = index

                    onClicked: {
                        // The settings page of a page can read and write its own
                        // configuration in the page model (per-page settings).
                        pageStack.push(Qt.resolvedUrl(directory+name.split(".")[0].toLowerCase()+"/Settings.qml"),
                                       { pageIndex: index, pageName: name,
                                         pageUid: launchermodular.pageModel.get(index).uid });
                    }


                } // Item
            }
        }
    } //rectangle settings
}
