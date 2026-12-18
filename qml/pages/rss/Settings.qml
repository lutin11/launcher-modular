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

    headerTitle: i18n.tr("News feeds settings")

    // Values offered next to the "Auto refresh" switch. 15 minutes is the
    // default declared in the Settings block of Main.qml; a stored value that
    // is not proposed (an older release, an edited profile) falls back on it.
    readonly property var refreshOptions: [
        { value: 5, label: i18n.tr("5 minutes") },
        { value: 15, label: i18n.tr("15 minutes") },
        { value: 30, label: i18n.tr("30 minutes") },
        { value: 60, label: i18n.tr("1 hour") }
    ]
    property int refreshOptionIndex: 1

    Component.onCompleted: {
        RssModel.dbInit()

        var stored = launchermodular.settings.rssRefreshMinutes
        var index = refreshOptions.findIndex(function(option) {
            return option.value === stored
        })
        refreshOptionIndex = index === -1 ? 1 : index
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

                    property string urlToSave: ""

                    function isValidUrl(url) {
                        // Light sanity check only; QUrl and the reachability
                        // test in NetworkHelper do the real validation. The
                        // former pattern refused ports, query strings and
                        // uppercase letters, i.e. many valid feeds.
                        var pattern = /^https?:\/\/[^\s\/]+\.[^\s]+$/i;
                        return pattern.test(url);
                    }

                    // One entry point for the two ways of adding a feed: the
                    // Enter key and the "Add" button next to the field. On a
                    // desktop keyboard the Return key does not always reach
                    // accepted(), so the button is the only way (maintainer
                    // report on 20.04).
                    function submit() {
                        var url = text.trim()

                        if (!isValidUrl(url)) {
                            errorLine.text = i18n.tr("Invalid URL format")
                            return
                        }

                        errorLine.text = ""
                        urlToSave = url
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
                    if (reachable && isRssFeed) {
                        if (DEBUG_MODE)
                            console.log("URL " + rssField.urlToSave + " is a valid RSS feed")

                        RssModel.save(rssField.urlToSave)
                        rssField.text = ""
                        errorLine.text = ""
                        launchermodular.settings.rssFeedChanged = true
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

                    // Trash icon only, not a full Lomiri Button: the button
                    // with its "Delete" label ate the whole row width and the
                    // address disappeared (maintainer report). Same compact
                    // pattern as the delete of the page management.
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
        title: i18n.tr("Refresh")
        description: i18n.tr("How the page gets new articles.")

        SettingsCard {
            RowLayout {
                // gu(4.5) is the touch height; the two lines of text decide
                // when they are longer than the switch.
                width: parent.width
                height: Math.max(units.gu(4.5), autoRefreshText.height)
                spacing: units.gu(1)

                Column {
                    id: autoRefreshText

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 0

                    Label {
                        width: parent.width
                        text: i18n.tr("Auto refresh")
                        color: "#FFFFFF"
                        wrapMode: Text.WordWrap
                    }

                    // The state is written, not only switched: the sentence says
                    // what will happen, in the list of controls as well as on
                    // the screen.
                    Label {
                        width: parent.width
                        text: autoRefreshSwitch.checked
                            ? i18n.tr("New articles are loaded on a timer.")
                            : i18n.tr("Articles are loaded only when you reload the page.")
                        color: "#AEA79F"
                        font.pixelSize: units.gu(1.4)
                        wrapMode: Text.WordWrap
                    }
                }

                Switch {
                    id: autoRefreshSwitch

                    checked: launchermodular.settings.rssAutoRefresh
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    Accessible.name: i18n.tr("Auto refresh")
                    Accessible.description: i18n.tr("Loads new articles every so often. "
                                                    + "When off, only the reload button of the "
                                                    + "news feeds page fetches anything.")
                    activeFocusOnTab: true

                    onClicked: launchermodular.settings.rssAutoRefresh = checked
                }
            }

            Column {
                width: parent.width
                spacing: units.gu(0.5)
                // Dimmed and disabled, never hidden: the setting stays
                // discoverable, and the reason is given next to it.
                opacity: autoRefreshSwitch.checked ? 1.0 : 0.4

                Label {
                    width: parent.width
                    text: i18n.tr("Every")
                    color: autoRefreshSwitch.checked ? "#FFFFFF" : "#AEA79F"
                    wrapMode: Text.WordWrap
                }

                ListItemHeader.ItemSelector {
                    id: intervalSelector

                    width: parent.width
                    enabled: autoRefreshSwitch.checked
                    model: rssSettings.refreshOptions
                    selectedIndex: rssSettings.refreshOptionIndex
                    Accessible.name: i18n.tr("Refresh interval")
                    Accessible.description: intervalSelector.enabled
                        ? i18n.tr("How often the news feeds page loads new articles.")
                        : i18n.tr("Available when Auto refresh is on.")
                    activeFocusOnTab: intervalSelector.enabled

                    delegate: OptionSelectorDelegate {
                        property var item: model.modelData ? model.modelData : model
                        text: item.label
                    }

                    onSelectedIndexChanged: {
                        rssSettings.refreshOptionIndex = selectedIndex
                        launchermodular.settings.rssRefreshMinutes =
                            rssSettings.refreshOptions[selectedIndex].value
                    }
                }
            }
        }
    }
}
