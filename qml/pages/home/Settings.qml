import QtQuick 2.12
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItemHeader
import AppHandler 1.0
import Lomiri.Components.Popups 1.3
import Lomiri.Components.Themes 1.3
import Platform 1.0
import "../../components"

SettingsPage {
    id: pageSettingsHome

    // Injected by Pagemanagement: the settings entry of a page knows which
    // page it configures (pageIndex is kept for compatibility, pageUid is the
    // stable identifier used by the per-page configuration).
    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string homePage: i18n.tr("home")

    property var iconStyleModel: [
        { title: i18n.tr("None"), descr: i18n.tr("Unstyled icons"), style: "none" },
        { title: i18n.tr("Rounded"), descr: i18n.tr("Rounded icons"), style: "rounded" }
    ]

    property var searchEngineModel: [
        { name: "Duckduckgo", value: "https://duckduckgo.com/?q=" },
        { name: "Ecosia", value: "https://www.ecosia.org/search?q=" },
        { name: "Qwant", value: "https://www.qwant.com/?q=" },
        { name: "Bing", value: "https://www.bing.com/search?q=" },
        { name: "Yahoo", value: "https://search.yahoo.com/search?p=" },
        { name: "Google", value: "https://www.google.com/search?q=" }
    ]

    headerTitle: i18n.tr("Home settings")

    backHandler: function() {
        launchermodular.settings.favoriteApps = launchermodular.getFavoriteAppsArray()
        pageStack.pop()
    }

    Component {
        id: listHomeAppDialog
        Dialog {
            id: listAppDialog
            ListView {
                model: AppHandler.appsinfo.length
                height: pageSettingsHome.height * 0.65

                delegate: ListItem {
                    property var elem: AppHandler.appsinfo[index]

                    ListItemLayout {
                        id: homeListItemLayout
                        height: homeListItemLayout.height + (divider.visible ? divider.height : 0)
                        title.text: elem.name
                        LomiriShape {
                            source: Image {
                                id: screenshotAppFavorite
                                source: elem.icon
                                smooth: true
                            }
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(4)
                            height: width
                            radius: "medium"
                        }
                    }
                    divider.visible: false
                    onClicked: {
                        if (DEBUG_MODE) console.log("add fav app:", JSON.stringify(elem))
                        launchermodular.favoriteAppsModel.append({
                            "name": elem.name,
                            "icon": elem.icon,
                            "action": elem.action,
                            "container": elem.container
                        })
                        PopupUtils.close(listAppDialog)
                    }
                }
            }

            Button {
                text: i18n.tr("Cancel")
                color: Theme.palette.normal.overlaySecondaryText
                onClicked: PopupUtils.close(listAppDialog)
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Applications")
        description: i18n.tr("Favorites and visibility of the application grid.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                Button {
                    width: parent.width
                    text: i18n.tr("Add a favorite application")
                    color: "#0E8420"
                    iconName: "add"
                    onClicked: PopupUtils.open(listHomeAppDialog)
                }

                ListView {
                    id: homeListAppFavAdded
                    model: launchermodular.favoriteAppsModel
                    width: parent.width
                    height: contentHeight
                    clip: true

                    delegate: ListItem {
                        divider.visible: false
                        height: modelLayout.height + (divider.visible ? divider.height : 0)

                        ListItemLayout {
                            id: modelLayout
                            title.text: name
                            title.color: "#FFFFFF"

                            LomiriShape {
                                source: Image {
                                    id: screenshotAppFavorite
                                    source: icon
                                    smooth: true
                                }
                                SlotsLayout.position: SlotsLayout.Leading
                                width: units.gu(4)
                                height: width
                                radius: "medium"
                            }
                        }

                        leadingActions: ListItemActions {
                            actions: [
                                Action {
                                    id: actionDeleteFavorit
                                    text: i18n.tr("Delete")
                                    iconName: "edit-delete"
                                    onTriggered: launchermodular.favoriteAppsModel.remove(index)
                                }
                            ]
                        }
                        onPressAndHold: {
                            ListView.view.ViewItems.dragMode = !ListView.view.ViewItems.dragMode
                        }
                    }

                    ViewItems.onDragUpdated: {
                        if (event.status == ListItemDrag.Moving)
                            model.move(event.from, event.to, 1)
                    }

                    moveDisplaced: Transition {
                        LomiriNumberAnimation { property: "y" }
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("Only show applications with an icon")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }

                    Switch {
                        checked: launchermodular.settings.showOnlyIconApps
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.showOnlyIconApps =
                                   !launchermodular.settings.showOnlyIconApps
                    }
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Search")
        description: i18n.tr("Search engine used by the Home page.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                Label {
                    text: i18n.tr("Search engine")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                ListItemHeader.ItemSelector {
                    id: searchEngineList
                    width: parent.width
                    model: pageSettingsHome.searchEngineModel
                    delegate: OptionSelectorDelegate {
                        property var item: model.modelData ? model.modelData : model
                        text: item.name
                    }
                    onSelectedIndexChanged: {
                        launchermodular.settings.searchEngine = model[selectedIndex].value
                    }
                    Component.onCompleted: {
                        if ("https://duckduckgo.com/?q=" == launchermodular.settings.searchEngine) selectedIndex = 0
                        else if ("https://www.ecosia.org/search?q=" == launchermodular.settings.searchEngine) selectedIndex = 1
                        else if ("https://www.qwant.com/?q=" == launchermodular.settings.searchEngine) selectedIndex = 2
                        else if ("https://www.bing.com/search?q=" == launchermodular.settings.searchEngine) selectedIndex = 3
                        else if ("https://search.yahoo.com/search?p=" == launchermodular.settings.searchEngine) selectedIndex = 4
                        else if ("https://www.google.com/search?q=" == launchermodular.settings.searchEngine) selectedIndex = 5
                    }
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Appearance")
        description: i18n.tr("Icon style, wallpaper and overlay.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                Label {
                    text: i18n.tr("Icon style")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                ListItemHeader.ItemSelector {
                    id: styleIconList
                    width: parent.width
                    model: pageSettingsHome.iconStyleModel
                    delegate: OptionSelectorDelegate {
                        property var item: model.modelData ? model.modelData : model
                        text: item.title
                        subText: item.descr
                    }
                    onSelectedIndexChanged: {
                        launchermodular.settings.iconStyle = model[selectedIndex].style
                    }
                    Component.onCompleted: {
                        if ("rounded" == launchermodular.settings.iconStyle) selectedIndex = 1
                        if ("none" == launchermodular.settings.iconStyle) selectedIndex = 0
                    }
                }

                // Background section (see the mockup): a short description,
                // two direct actions (choose an image / delete), and the
                // colour palette always visible: picking a swatch switches
                // the background to that flat colour, which keeps the page
                // readable (no free picker).
                Label {
                    text: i18n.tr("Wallpaper")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("Photo, colour or default theme, applied to all screens.")
                }

                Row {
                    spacing: units.gu(3)

                    Label {
                        color: "#E95420"
                        font.pixelSize: units.gu(1.8)
                        text: i18n.tr("Choose an image")

                        MouseArea {
                            anchors.fill: parent
                            onClicked: pageStack.push(Qt.resolvedUrl("SelectBackgroundPage.qml"))
                        }
                    }

                    Label {
                        color: "#E95420"
                        font.pixelSize: units.gu(1.8)
                        text: i18n.tr("Delete")

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                launchermodular.settings.backgroundImage = ""
                                launchermodular.settings.backgroundMode = "system"
                            }
                        }
                    }
                }

                // Lomiri Label has no topPadding: spacer item instead.
                Item { width: parent.width; height: units.gu(0.5) }

                Label {
                    text: i18n.tr("Colour")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                Flow {
                    width: parent.width
                    spacing: units.gu(1.5)

                    Repeater {
                        model: ["#111111", "#000000", "#1B2A41", "#263238",
                                "#2E1F3A", "#143D2B", "#3A1F1F", "#4A3B2A",
                                "#E95420", "#ECEFF1"]

                        delegate: Rectangle {
                            id: colourSwatch
                            width: units.gu(4.5)
                            height: width
                            radius: width / 2
                            color: modelData
                            border.width: units.gu(0.15)
                            border.color: "#6F6F6F"
                            property bool selected: launchermodular.effectiveBackgroundMode === "color"
                                    && Qt.colorEqual(launchermodular.settings.backgroundCustomColor, modelData)

                            // Orange ring separated from the swatch, like the
                            // mockup, so the selection stays visible on dark
                            // colours.
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width + units.gu(0.9)
                                height: width
                                radius: width / 2
                                color: "transparent"
                                border.width: units.gu(0.3)
                                border.color: "#E95420"
                                visible: colourSwatch.selected
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    launchermodular.settings.backgroundCustomColor = modelData
                                    launchermodular.settings.backgroundMode = "color"
                                }
                            }
                        }
                    }
                }

                // Spacer (see above: no topPadding on Lomiri Labels).
                Item { width: parent.width; height: units.gu(0.5) }

                Label {
                    text: i18n.tr("Wallpaper opacity")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                Slider {
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 100
                    live: true
                    enabled: launchermodular.effectiveBackgroundMode !== "none"
                             && launchermodular.effectiveBackgroundMode !== "color"
                    value: launchermodular.settings.backgroundImageOpacity * 100
                    onValueChanged: launchermodular.settings.backgroundImageOpacity = value / 100
                }

                Label {
                    text: i18n.tr("Wallpaper blur")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                Slider {
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 64
                    live: true
                    enabled: launchermodular.effectiveBackgroundMode !== "none"
                             && launchermodular.effectiveBackgroundMode !== "color"
                    value: launchermodular.settings.backgroundBlur
                    onValueChanged: launchermodular.settings.backgroundBlur = Math.round(value)
                }

                Label {
                    text: launchermodular.effectiveBackgroundMode === "none"
                          || launchermodular.effectiveBackgroundMode === "color"
                          ? i18n.tr("Background opacity")
                          : i18n.tr("Overlay opacity")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                Slider {
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 100
                    live: true
                    value: launchermodular.settings.backgroundOpacity * 100
                    onValueChanged: launchermodular.settings.backgroundOpacity = value / 100
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Widgets")
        description: i18n.tr("Widgets shown on the Home page.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Show clock")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleClock
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleClock =
                                   !launchermodular.settings.widgetVisibleClock
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Show weather")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleWeather
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleWeather =
                                   !launchermodular.settings.widgetVisibleWeather
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Show alarms")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleAlarm
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleAlarm =
                                   !launchermodular.settings.widgetVisibleAlarm
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    visible: Platform.hasHistoryModule && Platform.hasContactsModule
                    Label {
                        text: i18n.tr("Show last calls")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleLastcall
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleLastcall =
                                   !launchermodular.settings.widgetVisibleLastcall
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    visible: Platform.hasHistoryModule && Platform.hasContactsModule
                    Label {
                        text: i18n.tr("Show last message")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleLastmessage
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleLastmessage =
                                   !launchermodular.settings.widgetVisibleLastmessage
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    visible: Platform.hasOrganizerModule
                    Label {
                        text: i18n.tr("Show last events")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleEvent
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleEvent =
                                   !launchermodular.settings.widgetVisibleEvent
                    }
                }
            }
        }
    }

    // Section inherited from the removed global Settings page: the switch
    // that lets custom icons run terminal commands, with its warning.
    SettingsSection {
        title: i18n.tr("Advanced")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Developer mode")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.developerModeEnabled
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.developerModeEnabled = checked
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("Allows custom icons to run any terminal command. Only enable this for commands you trust.")
                }
            }
        }
    }

    Component.onCompleted: {
        AppHandler.permaFilter()
        AppHandler.permaFilter("NoDisplay", "^(?!true$).*$")
        if (Platform.isTouch) {
            AppHandler.permaFilter("Icon", "/.*$")
        } else {
            AppHandler.resolveThemedIcons()
        }
        AppHandler.sort()
    }
}
