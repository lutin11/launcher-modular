import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import Qt.labs.folderlistmodel 2.12
import MySettings 1.0
import Platform 1.0
import "../helpers/PageRequirements.js" as PageRequirements

// Modal opened by the three-dot button of the bottom bar: manage the pages
// (reorder, remove, add) without leaving the launcher. It works on the same
// page model as the page management page, so the changes apply live; they
// are stored when the modal closes, like when leaving that page.
Rectangle {
    id: pagesModal

    anchors.fill: parent
    color: "#80000000"
    visible: false

    function openModal() {
        visible = true
        refreshPageSettings()
        refreshAvailable()
    }

    // Rows show the settings gear only when the page has a Settings.qml.
    // Recomputed when the modal opens, keyed by the stable page uid so a
    // reorder keeps the right gear. Reassigning the object notifies the
    // delegates' bindings.
    property var pageSettingsAvailable: ({})

    function refreshPageSettings() {
        var map = {}
        for (var index = 0; index < launchermodular.pageModel.count; index++) {
            var page = launchermodular.pageModel.get(index)
            map[page.uid] = launchermodular.pageHasSettings(index)
        }
        pageSettingsAvailable = map
    }

    function closeModal() {
        launchermodular.settings.page = launchermodular.getPageArray()
        visible = false
    }

    function isHome(name) {
        return name.split(".")[0].toLowerCase() === "home"
    }

    // A Home page is required: the last one is not removable, same rule as
    // in the page management page.
    function homeCount() {
        var count = 0
        for (var index = 0; index < launchermodular.pageModel.count; index++) {
            if (isHome(launchermodular.pageModel.get(index).name))
                count++
        }
        return count
    }

    function addPage(fileName, baseName, directory, icon) {
        // A second Home makes no sense: it is always required and never
        // removable.
        if (fileName === "Home.qml" && homeCount() > 0)
            return
        launchermodular.pageModel.append({
            "name": fileName,
            "icon": icon,
            "data": {},
            "directory": directory,
            "uid": launchermodular.newPageUid()
        })
        refreshAvailable()
    }

    function removePage(index) {
        if (index < 0 || index >= launchermodular.pageModel.count)
            return
        if (isHome(launchermodular.pageModel.get(index).name) && homeCount() <= 1)
            return
        launchermodular.pageModel.remove(index)
        refreshAvailable()
    }

    // Move a page one slot up (-1) or down (+1): ListModel.move swaps the two
    // entries and keeps the order of the rest.
    //
    // The model is read into a variable instead of being called as
    // `launchermodular.pageModel.move(...)`: measured on Qt 5.15, a move()
    // invoked straight on the `pageModel` property of another object returns
    // without changing anything, while the same call made on the same model
    // held in a variable - or after a single get() on that property - does move
    // the page. The chevrons of this dialog were therefore inert: the click
    // reached the function, the model never changed (measured with a trace,
    // move(4, 3, 1) left Home, Calendar, Music, Picture, Clock).
    function movePage(index, delta) {
        var target = index + delta
        var pages = launchermodular.pageModel
        if (target < 0 || target >= pages.count)
            return
        pages.move(index, target, 1)
        // Le deplacement est fait pour l'utilisateur qui regarde une autre
        // page : la vue doit suivre l'identite de sa page, pas un numero.
        launchermodular.pageReordered()
    }

    // The icons stored in the page model are relative to qml/ (the folder of
    // Main.qml); this component lives in qml/components/, so rebase them.
    // Absolute paths and file:// URLs are already usable as they are. An empty
    // icon means a page nothing was found for: the same "?" as everywhere else.
    function iconUrl(icon) {
        if (!icon || icon.length === 0)
            return Qt.resolvedUrl("../" + launchermodular.defaultPageIcon)
        if (icon.indexOf("file://") === 0 || icon.charAt(0) === "/")
            return icon
        return Qt.resolvedUrl("../" + icon)
    }

    /* **************************** pages disponibles **************************** */

    property string customPagesFolder: MySettings.getHomeLocation() + "/.launchermodular/pages/"

    // Pages offered by the launcher or the personal folder, not yet added,
    // and whose external requirements are met on this machine (personal
    // pages are never filtered).
    ListModel {
        id: availableModel
    }

    FolderListModel {
        id: builtinFolder
        nameFilters: ["*.qml"]
        folder: Qt.resolvedUrl("../pages/")
        showDirs: false
        onCountChanged: pagesModal.refreshAvailable()
    }

    FolderListModel {
        id: customFolder
        nameFilters: ["*.qml"]
        folder: pagesModal.customPagesFolder
        showDirs: false
        onCountChanged: pagesModal.refreshAvailable()
    }

    function refreshAvailable() {
        var added = []
        for (var index = 0; index < launchermodular.pageModel.count; index++)
            added.push(launchermodular.pageModel.get(index).name)

        availableModel.clear()
        for (var b = 0; b < builtinFolder.count; b++) {
            var builtinFile = builtinFolder.get(b, "fileName")
            if (added.indexOf(builtinFile) !== -1)
                continue
            if (!PageRequirements.isAvailable(Platform, builtinFile))
                continue
            availableModel.append({
                "fileName": builtinFile,
                "baseName": builtinFile.replace(".qml", ""),
                "directory": "pages/",
                "iconSource": "pages/" + builtinFile.replace(".qml", "").toLowerCase() + "/assets/icon.svg",
                "custom": false
            })
        }
        for (var c = 0; c < customFolder.count; c++) {
            var customFile = customFolder.get(c, "fileName")
            if (added.indexOf(customFile) !== -1)
                continue
            availableModel.append({
                "fileName": customFile,
                "baseName": customFile.replace(".qml", ""),
                "directory": pagesModal.customPagesFolder,
                "iconSource": pagesModal.customPagesFolder + customFile.replace(".qml", "").toLowerCase() + "/assets/icon.svg",
                "custom": true
            })
        }
    }

    // Confirmation before adding a personal page: a third-party QML file is
    // executed, not data (same warning as in the page management page).
    Component {
        id: customPageConfirmDialog
        Dialog {
            id: customPageConfirmDialogue
            property string pageFileName: ""
            property string pageDirectory: ""
            property string pageIcon: ""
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
                        pagesModal.addPage(pageFileName, pageFileName.replace(".qml", ""),
                                           pageDirectory, pageIcon)
                        launchermodular.logCustomImport("page", pageFileName, "")
                        PopupUtils.close(customPageConfirmDialogue)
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

    // Gear of a row whose page has no Settings.qml: nothing to open, so the
    // touch tells why and how a configuration can be added (see
    // components/NoSettingsDialog, also used by the shared page header).
    Component {
        id: noSettingsDialog
        NoSettingsDialog {}
    }

    // Deleting a page is destructive: ask first, in the guide's format (the
    // destructive button first, semantic negative colour; Cancel grey).
    // The index is captured when the dialog opens, the list can be rebuilt
    // while the dialog is up.
    property int pendingDeleteIndex: -1

    Component {
        id: deletePageDialog
        Dialog {
            id: deletePageDialogue
            title: i18n.tr("Delete page")
            text: pagesModal.pendingDeleteIndex >= 0
                  && pagesModal.pendingDeleteIndex < launchermodular.pageModel.count
                  ? i18n.tr("Remove %1 from the launcher?").arg(
                        i18n.tr(launchermodular.pageModel.get(pagesModal.pendingDeleteIndex)
                            .name.split(".")[0]))
                  : i18n.tr("Remove this page from the launcher?")

            // Buttons wrapped in an Item: the Dialog's implicit Column
            // refuses anchored children ("Column will not function"), which
            // broke the hit-testing of the buttons.
            Item {
                width: parent.width
                height: units.gu(4)

                Button {
                    anchors.left: parent.left
                    height: units.gu(4)
                    width: (parent.width/2)-units.gu(2)
                    text: i18n.tr("Delete")
                    // Lomiri Button.color takes a colour value: the semantic
                    // negative colour of the guide (audit U7).
                    color: Theme.palette.normal.negative
                    onClicked: {
                        pagesModal.removePage(pagesModal.pendingDeleteIndex)
                        pagesModal.pendingDeleteIndex = -1
                        PopupUtils.close(deletePageDialogue)
                    }
                }
                Button {
                    anchors.right: parent.right
                    height: units.gu(4)
                    width: (parent.width/2)-units.gu(2)
                    text: i18n.tr("Cancel")
                    onClicked: {
                        pagesModal.pendingDeleteIndex = -1
                        PopupUtils.close(deletePageDialogue)
                    }
                }
            }
        }
    }

    /* **************************** contenu **************************** */

    // Dim backdrop: a click outside the panel closes the modal.
    MouseArea {
        anchors.fill: parent
        onClicked: pagesModal.closeModal()
    }

    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: parent.width - units.gu(6)
        height: parent.height - units.gu(8)
        radius: units.gu(2)
        color: "#2B2B33"

        // Keep the clicks inside the panel from reaching the backdrop.
        MouseArea {
            anchors.fill: parent
        }

        Label {
            id: modalTitle
            anchors {
                top: parent.top
                left: parent.left
                margins: units.gu(2)
            }
            text: i18n.tr("Manage pages")
            color: "#FFFFFF"
            font.pixelSize: units.gu(3)
        }

        Label {
            id: closeButton
            anchors {
                bottom: parent.bottom
                right: parent.right
                margins: units.gu(2)
            }
            text: i18n.tr("Close")
            color: "#E95420"
            font.pixelSize: units.gu(2)

            // Enlarge the touch target beyond the text.
            MouseArea {
                anchors.fill: parent
                anchors.margins: -units.gu(1)
                onClicked: pagesModal.closeModal()
            }
        }

        Flickable {
            id: modalFlick
            anchors {
                top: modalTitle.bottom
                bottom: closeButton.top
                left: parent.left
                right: parent.right
                margins: units.gu(2)
            }
            contentHeight: modalColumn.height
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Column {
                id: modalColumn
                width: parent.width

                Repeater {
                    model: launchermodular.pageModel

                    delegate: RowLayout {
                        width: modalColumn.width
                        height: units.gu(5)
                        spacing: units.gu(1)

                        // The reorder chevrons sit in a nested Repeater whose
                        // own index shadows the page index: remember it.
                        readonly property int pageIndex: index
                        // Settings gear of this row, left of the bin: opens the
                        // page configuration, or nothing when the page has no
                        // Settings.qml.
                        // ListModel.get() returns undefined for an index which
                        // no longer exists, and a row can still be alive for
                        // one binding evaluation while the list changes
                        // (removal, reorder): read the uid defensively instead
                        // of logging "TypeError: Value is undefined".
                        readonly property string pageUid: {
                            var page = launchermodular.pageModel.get(index)
                            return (page && page.uid) ? page.uid : ""
                        }

                        Image {
                            source: pagesModal.iconUrl(launchermodular.pageIcon(launchermodular.pageModel.get(index)))
                            sourceSize.width: units.gu(3)
                            sourceSize.height: units.gu(3)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            Layout.preferredWidth: units.gu(4)
                            Layout.preferredHeight: units.gu(3)
                        }

                        Label {
                            text: i18n.tr(name.split(".")[0])
                            color: "#FFFFFF"
                            font.pixelSize: units.gu(2)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Repeater {
                            // The two reorder chevrons; each one is dimmed and
                            // inert at the end of the list it cannot reach.
                            model: [-1, 1]
                            delegate: Rectangle {
                                width: units.gu(4)
                                height: units.gu(4)
                                color: "transparent"
                                Layout.alignment: Qt.AlignVCenter

                                property bool enabledMove: (modelData === -1) ? pageIndex > 0
                                                                               : pageIndex < launchermodular.pageModel.count - 1

                                Icon {
                                    anchors.centerIn: parent
                                    name: modelData === -1 ? "go-up" : "go-down"
                                    color: "#FFFFFF"
                                    width: units.gu(2)
                                    height: units.gu(2)
                                }
                                opacity: enabledMove ? 1 : 0.3

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: parent.enabledMove
                                    onClicked: pagesModal.movePage(pageIndex, modelData)
                                }

                                // Keyboard: Tab reaches each chevron, Enter or
                                // Space moves the page like a click.
                                activeFocusOnTab: enabledMove
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData === -1 ? i18n.tr("Move up")
                                                                  : i18n.tr("Move down")
                                Keys.onReturnPressed: pagesModal.movePage(pageIndex, modelData)
                                Keys.onSpacePressed: pagesModal.movePage(pageIndex, modelData)
                                FocusFrame {
                                    target: parent
                                    radiusGu: 0.5
                                }
                            }
                        }

                        // Page settings: same gear as the shared page header,
                        // left of the bin. When the page has no Settings.qml the
                        // gear is dimmed and opens a message instead: the user
                        // is told why nothing can be configured and how to add it.
                        Rectangle {
                            width: units.gu(4)
                            height: units.gu(4)
                            color: "transparent"
                            Layout.alignment: Qt.AlignVCenter
                            readonly property bool configurable:
                                    pagesModal.pageSettingsAvailable[pageUid] === true
                            opacity: configurable ? 1 : 0.35
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: i18n.tr("Page settings")
                            Accessible.description: configurable
                                                    ? i18n.tr("Open the configuration of this page")
                                                    : i18n.tr("This page has no configuration yet")

                            function openThisPageSettings() {
                                if (!configurable) {
                                    PopupUtils.open(noSettingsDialog, pagesModal, {
                                        "pageDirectory": directory,
                                        "pageFileName": name
                                    })
                                    return
                                }
                                // Close first: the settings page is pushed on
                                // top of the launcher, below this modal.
                                pagesModal.closeModal()
                                launchermodular.openPageSettings(pageIndex)
                            }

                            Icon {
                                anchors.centerIn: parent
                                name: "system-settings-symbolic"
                                color: "#FFFFFF"
                                width: units.gu(2)
                                height: units.gu(2)
                            }

                            MouseArea {
                                anchors.fill: parent
                                // Touch target gu(6), like the bin.
                                anchors.margins: units.gu(-1)
                                onClicked: parent.openThisPageSettings()
                            }

                            Keys.onReturnPressed: openThisPageSettings()
                            Keys.onSpacePressed: openThisPageSettings()
                            FocusFrame {
                                target: parent
                                radiusGu: 0.5
                            }
                        }

                        Rectangle {
                            width: units.gu(4)
                            height: units.gu(4)
                            color: "transparent"
                            Layout.alignment: Qt.AlignVCenter
                            // The last Home cannot be removed: no button.
                            visible: !pagesModal.isHome(name) || pagesModal.homeCount() > 1

                            Icon {
                                anchors.centerIn: parent
                                name: "delete"
                                color: "#FFFFFF"
                                width: units.gu(2)
                                height: units.gu(2)
                            }

                            function requestDelete() {
                                pagesModal.pendingDeleteIndex = index
                                // Parented to the modal: opened on the
                                // default layer the dialog would sit
                                // behind the modal panel.
                                PopupUtils.open(deletePageDialog, pagesModal)
                            }

                            MouseArea {
                                anchors.fill: parent
                                // Touch target gu(6) (audit U5).
                                anchors.margins: units.gu(-1)
                                onClicked: parent.requestDelete()
                            }

                            // Keyboard: Enter on this stop opens the same
                            // confirmation as the click.
                            activeFocusOnTab: visible
                            Accessible.role: Accessible.Button
                            Accessible.name: i18n.tr("Delete page")
                            Keys.onReturnPressed: requestDelete()
                            Keys.onSpacePressed: requestDelete()
                            FocusFrame {
                                target: parent
                                radiusGu: 0.5
                            }
                        }
                    }
                }

                Item {
                    // spacer (Lomiri Label has no topPadding)
                    width: parent.width
                    height: units.gu(2)
                    visible: availableModel.count > 0
                }

                Label {
                    visible: availableModel.count > 0
                    text: i18n.tr("Available pages")
                    color: "#E95420"
                    font.pixelSize: units.gu(2)
                }

                Repeater {
                    model: availableModel

                    delegate: Item {
                        width: modalColumn.width
                        height: units.gu(5)

                        function addThisPage() {
                            if (custom) {
                                // Parented to the modal, like the delete
                                // confirmation: the default layer is behind it.
                                PopupUtils.open(customPageConfirmDialog, pagesModal, {
                                    "pageFileName": fileName,
                                    "pageDirectory": directory,
                                    "pageIcon": iconSource
                                })
                            } else {
                                pagesModal.addPage(fileName, baseName, directory, iconSource)
                            }
                        }

                        // The whole row adds the page, not only the small
                        // affordance on its right: a click anywhere on the
                        // line used to do nothing, which read as a dead
                        // control.
                        MouseArea {
                            anchors.fill: parent
                            onClicked: parent.addThisPage()
                        }

                        // Keyboard: Tab stops on the row, Enter or Space adds
                        // the page.
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: i18n.tr(baseName)
                        Keys.onReturnPressed: addThisPage()
                        Keys.onSpacePressed: addThisPage()
                        FocusFrame {
                            target: parent
                            radiusGu: 0.5
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: units.gu(1)

                            Image {
                                // Through pageIcon(): a personal page ships no
                                // icon most of the time and shows the "?" of a
                                // page nothing was found for.
                                source: pagesModal.iconUrl(
                                            launchermodular.pageIcon({
                                                "icon": iconSource,
                                                "name": fileName
                                            }))
                                sourceSize.width: units.gu(3)
                                sourceSize.height: units.gu(3)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                Layout.preferredWidth: units.gu(4)
                                Layout.preferredHeight: units.gu(3)
                            }

                            Label {
                                text: i18n.tr(baseName)
                                color: "#FFFFFF"
                                font.pixelSize: units.gu(2)
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            // Orange plus: adds the page to the launcher. A
                            // chevron read as a navigation affordance and
                            // gave the impression the row was inert.
                            Rectangle {
                                width: units.gu(4)
                                height: units.gu(4)
                                color: "transparent"
                                Layout.alignment: Qt.AlignVCenter

                                Icon {
                                    anchors.centerIn: parent
                                    name: "list-add"
                                    color: "#E95420"
                                    width: units.gu(2)
                                    height: units.gu(2)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
