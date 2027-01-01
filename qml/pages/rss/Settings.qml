import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItemHeader
import MySettings 1.0
import NetworkHelper 1.0
import "../../components"

// Settings of the news feeds page. The frame, the sections and the cards come
// from the shared components (docs/SETTINGS_UI.md); the page used to draw its
// own dark rectangle and an HTML coloured header.
SettingsPage {
    id: rssSettings

    // Injected by Pagemanagement: the settings entry of a page knows which
    // page it configures (pageIndex is kept for compatibility, pageUid is the
    // stable identifier used by the per-page configuration).
    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""

    property string rssPageName: i18n.tr("rss") // do not remove, use pour Po files

    // One request at a time for the reachability check: "add" uses the top
    // field, "edit" uses the card opened from a feed row.
    property string pendingAction: ""
    property string pendingUrl: ""
    property int pendingEditIndex: -1
    property int editingFeedIndex: -1

    headerTitle: i18n.tr("News feeds settings")

    function isValidFeedUrl(url) {
        // Light sanity check only; NetworkHelper does the real validation.
        return /^https?:\/\/[^\s\/]+\.[^\s]+$/i.test(url)
    }

    function beginEditFeed(index) {
        if (index < 0 || index >= RssModel.itemModel.count)
            return
        editingFeedIndex = index
        editFeedField.text = RssModel.itemModel.get(index).rss_uri
        editFeedError.text = ""
        editFeedDialog.open()
    }

    function submitEditFeed() {
        var url = editFeedField.text.trim()
        if (!isValidFeedUrl(url)) {
            editFeedError.text = i18n.tr("Invalid URL format")
            return
        }
        editFeedError.text = ""
        pendingUrl = url
        pendingEditIndex = editingFeedIndex
        pendingAction = "edit"
        NetworkHelper.checkUrlReachable(url)
    }

    Component.onCompleted: RssModel.dbInit()

    // In-page card for editing a feed address: stays above the settings and
    // does not rotate with the window overlay on desktop (see CardDialog).
    overlay: CardDialog {
        id: editFeedDialog
        title: i18n.tr("Edit feed")

        onVisibleChanged: {
            if (!visible && rssSettings.pendingAction === "edit") {
                rssSettings.pendingAction = ""
                rssSettings.pendingUrl = ""
                rssSettings.pendingEditIndex = -1
            }
            if (!visible)
                rssSettings.editingFeedIndex = -1
        }

        LauncherTextField {
            id: editFeedField

            width: parent.width
            inputMethodHints: Qt.ImhNoPredictiveText
            maximumLength: 100
            placeholderText: i18n.tr("ex: https://omgubuntu.co.uk/feed")
            Accessible.name: i18n.tr("Feed address")
            Accessible.description: i18n.tr("Change the address of this RSS feed.")
            onAccepted: rssSettings.submitEditFeed()
        }

        Label {
            id: editFeedError

            width: parent.width
            visible: text.length > 0
            color: "#FF8F7A"
            font.pixelSize: units.gu(1.4)
            wrapMode: Text.WordWrap
            Accessible.name: text
            Accessible.role: Accessible.StaticText
        }

        buttons: [
            Button {
                text: i18n.tr("Save")
                color: "#0E8420"
                enabled: rssSettings.pendingAction !== "edit"
                onClicked: rssSettings.submitEditFeed()
            },
            Button {
                text: i18n.tr("Cancel")
                onClicked: editFeedDialog.close()
            }
        ]
    }

    SettingsSection {
        title: i18n.tr("Feeds")
        description: i18n.tr("Addresses read by the news feeds page. "
                             + "Type an address and press Enter or Add.")

        SettingsCard {
            RowLayout {
                width: parent.width
                spacing: units.gu(1)

                Icon {
                    source: "assets/icon.svg"
                    width: units.gu(3)
                    height: units.gu(3)
                    Layout.alignment: Qt.AlignVCenter
                    // Decoration: the section title says what this is for.
                    Accessible.ignored: true
                }

                LauncherTextField {
                    id: rssField

                    Layout.fillWidth: true
                    inputMethodHints: Qt.ImhNoPredictiveText
                    placeholderText: i18n.tr("ex: https://omgubuntu.co.uk/feed")
                    Accessible.name: i18n.tr("Feed address")
                    Accessible.description: i18n.tr("Type the address of an RSS "
                                                    + "feed and press Enter to add it.")
                    maximumLength: 100

                    // One entry point for the two ways of adding a feed: the
                    // Enter key and the "Add" button next to the field. On a
                    // desktop keyboard the Return key does not always reach
                    // accepted(), so the button is the only way (maintainer
                    // report on 20.04).
                    function submit() {
                        var url = text.trim()

                        if (!rssSettings.isValidFeedUrl(url)) {
                            errorLine.text = i18n.tr("Invalid URL format")
                            return
                        }

                        errorLine.text = ""
                        rssSettings.pendingUrl = url
                        rssSettings.pendingEditIndex = -1
                        rssSettings.pendingAction = "add"
                        NetworkHelper.checkUrlReachable(url)
                    }

                    // The field itself reports the Return/Enter key through
                    // accepted(); the attached Keys handler is bypassed as
                    // soon as the field consumes the key event.
                    onAccepted: submit()
                }

                Button {
                    text: i18n.tr("Add")
                    // Same green as the other "add" buttons of the settings.
                    color: "#0E8420"
                    enabled: rssField.text.trim().length > 0
                    Layout.alignment: Qt.AlignVCenter
                    Accessible.name: i18n.tr("Add this feed")
                    Accessible.description: i18n.tr("Checks the address and adds "
                                                    + "the feed to the list.")
                    onClicked: rssField.submit()
                }
            }

            Label {
                id: errorLine

                width: parent.width
                visible: text.length > 0
                color: "#FF8F7A"
                font.pixelSize: units.gu(1.4)
                wrapMode: Text.WordWrap
                // The message is a name, not only a colour: read by a screen
                // reader, and readable without seeing the red.
                Accessible.name: text
                Accessible.role: Accessible.StaticText
            }

            Connections {
                target: NetworkHelper

                onUrlCheckCompleted: {
                    var action = rssSettings.pendingAction
                    if (action === "")
                        return
                    var url = rssSettings.pendingUrl
                    var editIndex = rssSettings.pendingEditIndex
                    rssSettings.pendingAction = ""
                    rssSettings.pendingUrl = ""
                    rssSettings.pendingEditIndex = -1

                    if (action === "edit") {
                        if (reachable && isRssFeed) {
                            if (DEBUG_MODE)
                                console.log("URL " + url + " is a valid RSS feed")
                            if (RssModel.update(editIndex, url)) {
                                editFeedDialog.close()
                                launchermodular.settings.rssFeedChanged = true
                            } else {
                                editFeedError.text =
                                        i18n.tr("That address could not be saved")
                            }
                        } else if (reachable) {
                            editFeedError.text = i18n.tr("That address is reachable but is not an RSS feed")
                        } else {
                            editFeedError.text = i18n.tr("That address is not reachable")
                        }
                    } else if (reachable && isRssFeed) {
                        if (DEBUG_MODE)
                            console.log("URL " + url + " is a valid RSS feed")

                        // The guard of RssModel.save is the last one on this
                        // path (the reachability test above already refused a
                        // malformed address), so reaching the refusal line
                        // means the two checks disagree: the user is told, and
                        // the field keeps what was typed.
                        if (RssModel.save(url)) {
                            rssField.text = ""
                            errorLine.text = ""
                            launchermodular.settings.rssFeedChanged = true
                        } else {
                            errorLine.text =
                                    i18n.tr("That address could not be saved")
                        }
                    } else if (reachable) {
                        if (DEBUG_MODE)
                            console.log("URL is reachable but not a valid RSS feed")

                        errorLine.text = i18n.tr("That address is reachable but is not an RSS feed")
                    } else {
                        if (DEBUG_MODE)
                            console.log("URL not reachable")

                        errorLine.text = i18n.tr("That address is not reachable")
                    }
                }
            }
        }

        SettingsCard {
            Label {
                visible: RssModel.itemModel.count === 0
                width: parent.width
                text: i18n.tr("No feed added yet.")
                color: "#AEA79F"
                font.pixelSize: units.gu(1.4)
                wrapMode: Text.WordWrap
            }

            ListView {
                id: rssList

                width: parent.width
                // The card has to size itself: the list is not scrollable, it
                // grows with the feeds, and the page scrolls as a whole.
                height: Math.max(contentHeight, units.gu(2))
                model: RssModel.itemModel
                interactive: false
                spacing: units.gu(0.5)

                delegate: RowLayout {
                    width: rssList.width
                    height: units.gu(4.5)
                    spacing: units.gu(1)

                    Label {
                        text: model.rss_uri
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        elide: Text.ElideMiddle
                        Accessible.name: model.rss_uri
                    }

                    // Edit and trash icons, not full Lomiri Buttons: the buttons
                    // with their labels ate the whole row width and the address
                    // disappeared (maintainer report). Same compact pattern as
                    // the delete of the page management.
                    Item {
                        id: feedEdit

                        Layout.preferredWidth: units.gu(3)
                        Layout.preferredHeight: units.gu(3)
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight

                        ThemedIcon {
                            anchors.centerIn: parent
                            width: units.gu(2)
                            height: width
                            themeName: "edit"
                            fallbackAsset: "edit"
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: units.gu(-1)
                            Accessible.name: i18n.tr("Edit this feed")
                            Accessible.description: i18n.tr("Change the address of %1.").arg(model.rss_uri)
                            onClicked: rssSettings.beginEditFeed(index)
                        }
                    }

                    Item {
                        id: feedDelete

                        Layout.preferredWidth: units.gu(3)
                        Layout.preferredHeight: units.gu(3)
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight

                        Icon {
                            anchors.centerIn: parent
                            width: units.gu(2)
                            height: units.gu(2)
                            name: "edit-delete"
                            color: "#C7162B"
                        }

                        MouseArea {
                            anchors.fill: parent
                            // Touch target up to gu(5) without moving the
                            // icon (audit U5).
                            anchors.margins: units.gu(-1)
                            Accessible.name: i18n.tr("Delete this feed")
                            Accessible.description: i18n.tr("%1 will no longer be read.").arg(model.rss_uri)
                            onClicked: {
                                // remove() takes the row index, not the database id:
                                // the former call passed rssList.model.id, which is
                                // nothing, so nothing was ever deleted.
                                RssModel.remove(index)
                                // Tell the page one feed is gone: without the flag it
                                // keeps showing the articles of the removed feed.
                                launchermodular.settings.rssFeedChanged = true
                            }
                        }
                    }
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Articles")
        description: i18n.tr("Maximum number of articles loaded from each feed.")

        SettingsCard {
            ListItemHeader.ItemSelector {
                id: itemsSelector
                width: parent.width
                model: [
                    { name: "3", value: 3 },
                    { name: "5", value: 5 },
                    { name: "7", value: 7 },
                    { name: "10", value: 10 },
                    { name: "20", value: 20 }
                ]
                delegate: OptionSelectorDelegate {
                    property var item: model.modelData ? model.modelData : model
                    text: item.name
                }
                onSelectedIndexChanged: {
                    if (selectedIndex >= 0 && selectedIndex < model.length)
                        launchermodular.settings.itemsToLoadPerChannel = model[selectedIndex].value
                }
                Component.onCompleted: {
                    for (var i = 0; i < model.length; i++) {
                        if (model[i].value === launchermodular.settings.itemsToLoadPerChannel) {
                            selectedIndex = i
                            break
                        }
                    }
                }
            }
        }
    }
}
