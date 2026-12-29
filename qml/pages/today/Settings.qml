import QtQuick 2.12
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Platform 1.0
import "../../components"
import "TodayRules.js" as TodayRules
import "../nextcloudcalendar/AgendaMerge.js" as AgendaMerge

// Settings of the « Aujourd'hui » page. Everything written here is proper to
// the page: the home widgets and the other pages keep their own selections.
SettingsPage {
    id: todaySettings

    // Injected by Main.qml/Pagemanagement: the settings entry of a page knows
    // which page it configures.
    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""

    property string helpTitle: ""
    property string helpText: ""

    // Read-only view of the Nextcloud calendars configured in the
    // NextcloudCalendar pages, recomputed when the page becomes visible again
    // (the user may come back from those settings).
    property bool hasNextcloudCalendarPage: false
    property var nextcloudEntries: []

    headerTitle: i18n.tr("Today settings")

    // Page ink, same as the other settings pages (home/Settings.qml): the cards
    // sit on the launcher backdrop, which may be light or dark.
    readonly property color appearanceInk: launchermodular.backgroundTextColor
    readonly property color appearanceInkDim:
        Qt.rgba(appearanceInk.r, appearanceInk.g, appearanceInk.b, 0.72)

    function sectionTitle(name) {
        if (name === "agenda")
            return i18n.tr("Agenda")
        if (name === "weather")
            return i18n.tr("Weather")
        if (name === "calls")
            return i18n.tr("Last calls")
        if (name === "messages")
            return i18n.tr("Last messages")
        if (name === "favorites")
            return i18n.tr("Favorites")
        return name
    }

    function sectionHelp(title, name) {
        helpTitle = title
        if (name === "agenda")
            helpText = i18n.tr("Events from the phone calendars and Nextcloud calendars checked below. Nextcloud calendars follow the launcher refresh period.")
        else if (name === "weather")
            helpText = i18n.tr("The city and key already configured for the weather widget, refreshed at the launcher refresh period.")
        else if (name === "calls")
            helpText = i18n.tr("Your local call history, read on the device; no network.")
        else if (name === "messages")
            helpText = i18n.tr("Your local message history, read on the device; no network.")
        else
            helpText = i18n.tr("The favourite applications chosen in the home page settings; no network.")
        helpDialog.open()
    }

    function isSectionShown(name) {
        if (name === "agenda")
            return launchermodular.settings.todayShowAgenda
        if (name === "weather")
            return launchermodular.settings.todayShowWeather
        if (name === "calls")
            return launchermodular.settings.todayShowCalls
        if (name === "messages")
            return launchermodular.settings.todayShowMessages
        if (name === "favorites")
            return launchermodular.settings.todayShowFavorites
        return false
    }

    // Flips the setting itself, never the switch's own value: a Switch has
    // already toggled `checked` by the time `clicked` fires, so writing the
    // negation of `checked` writes back the value the user just left. Measured
    // on 29 December in the demo container: the Weather switch went dark and
    // the section stayed on the page. Same shape as the switches of
    // qml/pages/home/Settings.qml, which read the setting.
    function toggleSectionShown(name) {
        if (name === "agenda")
            launchermodular.settings.todayShowAgenda = !launchermodular.settings.todayShowAgenda
        else if (name === "weather")
            launchermodular.settings.todayShowWeather = !launchermodular.settings.todayShowWeather
        else if (name === "calls")
            launchermodular.settings.todayShowCalls = !launchermodular.settings.todayShowCalls
        else if (name === "messages")
            launchermodular.settings.todayShowMessages = !launchermodular.settings.todayShowMessages
        else if (name === "favorites")
            launchermodular.settings.todayShowFavorites = !launchermodular.settings.todayShowFavorites
    }

    // Move one section in the user order. normaliseOrder() returns a new
    // complete array: modify that copy and reassign (AGENTS.md rule 4).
    function moveSection(name, delta) {
        var order = TodayRules.normaliseOrder(launchermodular.settings.todaySectionOrder)
        var index = order.indexOf(name)
        var target = index + delta
        if (index < 0 || target < 0 || target >= order.length)
            return
        var moved = order[index]
        order[index] = order[target]
        order[target] = moved
        launchermodular.settings.todaySectionOrder = order
    }

    function applyAgendaDays(textValue) {
        var value = parseInt(textValue)
        if (isNaN(value))
            value = 1
        value = Math.max(1, Math.min(31, value))
        launchermodular.settings.todayAgendaDays = value
    }

    function isNextcloudSelected(key) {
        var current = launchermodular.settings.todayNextcloudCalendars
        return !current || current.length === 0 || current.indexOf(key) !== -1
    }

    function allNextcloudKeys() {
        var keys = []
        for (var index = 0; index < nextcloudEntries.length; index++)
            keys.push(nextcloudEntries[index].key)
        return keys
    }

    function toggleNextcloudSelection(key, checked) {
        var allKeys = allNextcloudKeys()
        var current = launchermodular.settings.todayNextcloudCalendars
        var keys = []
        if (current && current.length > 0) {
            for (var currentIndex = 0; currentIndex < current.length; currentIndex++) {
                if (allKeys.indexOf(current[currentIndex]) !== -1)
                    keys.push(current[currentIndex])
            }
        } else {
            keys = allKeys.slice()
        }

        var index = keys.indexOf(key)
        if (checked && index === -1)
            keys.push(key)
        else if (!checked && index !== -1)
            keys.splice(index, 1)

        launchermodular.settings.todayNextcloudCalendars =
                (keys.length === allKeys.length) ? [] : keys
    }

    function refreshNextcloudAccounts() {
        var pages = []
        var hasPage = false
        var model = launchermodular.pageModel
        for (var index = 0; index < model.count; index++) {
            var page = model.get(index)
            if (!page || page.name !== "NextcloudCalendar.qml")
                continue
            hasPage = true
            pages.push({
                data: launchermodular.revealSecrets(page.data || {}, "data"),
                config: (page.uid && page.uid.length > 0)
                        ? launchermodular.getPageConfig(page.uid) : ({})
            })
        }
        var stored = AgendaMerge.collectAccounts(pages, {
            globalAccountsJson: launchermodular.getNextcloudAccountsJson(),
            legacy: {
                url: launchermodular.settings.nextcloudUrl,
                user: launchermodular.settings.nextcloudUser,
                password: launchermodular.getNextcloudPassword()
            }
        })
        var list = AgendaMerge.expandAccounts(stored)
        var entries = []
        var seen = {}
        for (var entryIndex = 0; entryIndex < list.length; entryIndex++) {
            var entry = list[entryIndex]
            if (!entry)
                continue
            var key = AgendaMerge.accountKey(entry)
            if (seen[key] === true)
                continue
            seen[key] = true
            entries.push({
                key: key,
                name: entry.name || entry.href || entry.url || ""
            })
        }
        hasNextcloudCalendarPage = hasPage
        nextcloudEntries = entries
    }

    function openNextcloudCalendarSettings() {
        var model = launchermodular.pageModel
        for (var index = 0; index < model.count; index++) {
            var page = model.get(index)
            if (page && page.name === "NextcloudCalendar.qml") {
                launchermodular.openPageSettings(index)
                return
            }
        }
    }

    Component.onCompleted: refreshNextcloudAccounts()
    onVisibleChanged: {
        if (visible)
            refreshNextcloudAccounts()
    }

    overlay: CardDialog {
        id: helpDialog
        title: todaySettings.helpTitle
        text: todaySettings.helpText

        buttons: Button {
            text: i18n.tr("Close")
            color: "#E95420"
            onClicked: helpDialog.close()
        }
    }

    SettingsSection {
        title: i18n.tr("Sections")
        description: i18n.tr("Choose which sections are shown and in which order.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                Repeater {
                    model: TodayRules.normaliseOrder(launchermodular.settings.todaySectionOrder)

                    delegate: RowLayout {
                        width: parent.width
                        spacing: units.gu(1)

                        readonly property string sectionName: modelData
                        readonly property int sectionIndex: index

                        Label {
                            text: todaySettings.sectionTitle(sectionName)
                            color: appearanceInk
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            wrapMode: Text.WordWrap
                        }

                        // A bare icon, not a Button: measured on the demo
                        // screenshot of 29 December, a Lomiri Button here is a
                        // grey slab twice the height of the row, five of them in
                        // one card. The icon name is the one Main.qml already
                        // uses for its own help action.
                        Item {
                            width: units.gu(3)
                            height: units.gu(3)
                            Layout.alignment: Qt.AlignVCenter
                            Accessible.name: i18n.tr("Help about this section")

                            Icon {
                                anchors.centerIn: parent
                                name: "help"
                                width: units.gu(1.8)
                                height: units.gu(1.8)
                                color: appearanceInk
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: todaySettings.sectionHelp(
                                               todaySettings.sectionTitle(sectionName),
                                               sectionName)
                            }
                        }

                        Switch {
                            checked: todaySettings.isSectionShown(sectionName)
                            Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                            Accessible.name: i18n.tr("Show %1").arg(
                                                todaySettings.sectionTitle(sectionName))
                            onClicked: todaySettings.toggleSectionShown(sectionName)
                        }

                        // Reorder chevrons, same pattern as the page manager.
                        Item {
                            width: units.gu(4)
                            height: units.gu(4)
                            Layout.alignment: Qt.AlignVCenter
                            enabled: sectionIndex > 0
                            opacity: enabled ? 1 : 0.3

                            Icon {
                                anchors.centerIn: parent
                                name: "go-up"
                                color: appearanceInk
                                width: units.gu(2)
                                height: units.gu(2)
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: parent.enabled
                                onClicked: todaySettings.moveSection(sectionName, -1)
                            }
                            activeFocusOnTab: enabled
                            Accessible.role: Accessible.Button
                            Accessible.name: i18n.tr("Move up")
                            Keys.onReturnPressed: todaySettings.moveSection(sectionName, -1)
                            Keys.onSpacePressed: todaySettings.moveSection(sectionName, -1)
                            FocusFrame {
                                target: parent
                                radiusGu: 0.5
                            }
                        }

                        Item {
                            width: units.gu(4)
                            height: units.gu(4)
                            Layout.alignment: Qt.AlignVCenter
                            enabled: sectionIndex < TodayRules.normaliseOrder(
                                           launchermodular.settings.todaySectionOrder).length - 1
                            opacity: enabled ? 1 : 0.3

                            Icon {
                                anchors.centerIn: parent
                                name: "go-down"
                                color: appearanceInk
                                width: units.gu(2)
                                height: units.gu(2)
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: parent.enabled
                                onClicked: todaySettings.moveSection(sectionName, 1)
                            }
                            activeFocusOnTab: enabled
                            Accessible.role: Accessible.Button
                            Accessible.name: i18n.tr("Move down")
                            Keys.onReturnPressed: todaySettings.moveSection(sectionName, 1)
                            Keys.onSpacePressed: todaySettings.moveSection(sectionName, 1)
                            FocusFrame {
                                target: parent
                                radiusGu: 0.5
                            }
                        }
                    }
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Calendar window")
        description: i18n.tr("Number of days covered by the agenda section.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                Label {
                    text: i18n.tr("Days shown")
                    color: appearanceInk
                }

                LauncherTextField {
                    id: agendaDaysField
                    width: parent.width
                    inputMethodHints: Qt.ImhDigitsOnly
                    text: launchermodular.settings.todayAgendaDays
                    Accessible.name: i18n.tr("Days shown")
                    onTextChanged: {
                        var value = parseInt(text)
                        if (!isNaN(value) && value >= 1 && value <= 31)
                            launchermodular.settings.todayAgendaDays = value
                    }
                    onEditingFinished: {
                        todaySettings.applyAgendaDays(text)
                        text = String(launchermodular.settings.todayAgendaDays)
                    }
                    onAccepted: {
                        todaySettings.applyAgendaDays(text)
                        text = String(launchermodular.settings.todayAgendaDays)
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("From 1 to 31 days. 1 shows the current day only.")
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Calendars on the phone (Ubuntu Touch)")
        description: i18n.tr("Phone calendars read by the Today page. This selection is proper to the Today page and does not change the other pages or widgets.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                Loader {
                    id: phoneCalendarsLoader
                    width: parent.width
                    height: active && item ? item.height : 0
                    active: Platform.hasOrganizerModule
                    source: "PhoneCalendars.qml"
                }

                Label {
                    visible: !Platform.hasOrganizerModule
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("System calendars are not available on this device.")
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Nextcloud calendars")
        description: i18n.tr("Calendars configured in the Nextcloud calendar page, filtered here without changing what that page shows.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                Label {
                    visible: !todaySettings.hasNextcloudCalendarPage
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("No Nextcloud calendar page is added.")
                }

                Label {
                    visible: todaySettings.hasNextcloudCalendarPage
                             && todaySettings.nextcloudEntries.length === 0
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("No Nextcloud account is configured.")
                }

                Button {
                    visible: todaySettings.hasNextcloudCalendarPage
                             && todaySettings.nextcloudEntries.length === 0
                    text: i18n.tr("Open Nextcloud calendar settings")
                    onClicked: todaySettings.openNextcloudCalendarSettings()
                }

                Column {
                    width: parent.width
                    spacing: units.gu(0.5)
                    visible: todaySettings.nextcloudEntries.length > 0

                    Repeater {
                        model: todaySettings.nextcloudEntries

                        delegate: CheckBox {
                            width: parent.width
                            text: modelData.name
                            checked: todaySettings.isNextcloudSelected(modelData.key)
                            onCheckedChanged: todaySettings.toggleNextcloudSelection(
                                                  modelData.key, checked)
                        }
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("This selection is proper to the Today page and does not change the other pages or widgets.")
                }
            }
        }
    }
}
