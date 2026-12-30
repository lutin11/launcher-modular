import QtQuick 2.12
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import Platform 1.0
import "../../components"
import "TodayRules.js" as TodayRules
import "../../helpers/WeatherRules.js" as WeatherRules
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

    // ---------------------------------------------------------------------
    // The cut of the day (setting asked for by the maintainer on 29
    // December: "ask how many slices the day is cut into, and from what
    // hour to what hour it is shown").
    //
    // The slices offered are not an invented list: they are the ones the
    // precision of the service allows
    // (WeatherRules.allowedSliceCounts, under test). Three-hourly data
    // therefore never offers six columns of four hours — a column would
    // draw a reading as if it covered a window it does not cover.
    // ---------------------------------------------------------------------
    property int dataStepMinutes: 0
    readonly property var sliceCounts: WeatherRules.allowedSliceCounts(dataStepMinutes)

    // The real precision of the last answer: the smallest gap between two
    // stamps. Without an answer (city not configured, page never open),
    // the rule reads the step of the free service — the list is never
    // empty.
    function refreshDataStep() {
        var source = launchermodular.weatherSource
        var model = source ? source.forecast : null
        var stamps = []
        if (model) {
            for (var index = 0; index < model.count; index++) {
                var row = model.get(index)
                if (row)
                    stamps.push(row.timefrom)
            }
        }
        todaySettings.dataStepMinutes = WeatherRules.stepMinutes(stamps)
    }

    // The wording of a slice in the selector: what the setting writes,
    // and what the column covers. The service does not always answer
    // three hours at a time, so the duration is stated every time — it
    // is what the user looks at, not the bare number.
    function sliceLabel(count) {
        return i18n.tr("%1 columns").arg(count) + " · " + (24 / count) + " h"
    }

    function applySlices(textValue) {
        var value = parseInt(textValue)
        if (isNaN(value) || value < 1 || value > 24 || 24 % value !== 0)
            return false
        launchermodular.settings.todayWeatherSlices = value
        return true
    }

    function applyWeatherHourStart(textValue) {
        var value = parseInt(textValue)
        if (isNaN(value) || value < 0 || value > 23)
            return false
        launchermodular.settings.todayWeatherStartHour = value
        return true
    }

    function applyWeatherHourEnd(textValue) {
        var value = parseInt(textValue)
        if (isNaN(value) || value < 1 || value > 24)
            return false
        launchermodular.settings.todayWeatherEndHour = value
        return true
    }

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
            helpText = ""
        helpDialog.open()
    }

    // Why a day can show fewer columns than the window asks for: asked on the
    // device on 30 December, with the answer that the behaviour is right and a
    // « ? » should explain it. The window chooses which hours to show; it does
    // not invent a reading the service did not give.
    function weatherHoursHelp() {
        helpTitle = i18n.tr("Weather day")
        helpText = i18n.tr("The window chooses which hours of the day are shown. It does not invent a reading the weather service did not give.")
        helpText += "\n\n" + i18n.tr("The service answers only for the hours it covers, often every three hours starting at 06:00. An hour inside the window with no answer is not drawn, so a day may show fewer columns than the window asks for.")
        helpDialog.open()
    }

    /*
     * The user guide of the page, where whoever wonders why a section is
     * missing can ask it. It lives here rather than in a file of `docs/`
     * because that is where a user of the packaged application reads: the three
     * things asked of the user documentation (what the page shows, why a section
     * can be absent, and that it creates nothing) answer from the screen the
     * user is already on, next to the switches which turn the sections on.
     */
    function aboutPage() {
        helpTitle = i18n.tr("About this page")
        helpText = i18n.tr("This page only reads: it shows what your calendars, the weather service, the call log and the message log already hold. It never creates, sends or deletes anything.")
        helpText += "\n\n" + i18n.tr("A section missing from the list below is one this device cannot provide, because the module it needs is not installed. It is not one you turned off.")
        helpText += "\n\n" + i18n.tr("The agenda and the weather may be a copy of an earlier answer: they are refreshed at the refresh period you chose for the launcher, and an older copy stays on screen when nothing answers.")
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

    Component.onCompleted: {
        refreshNextcloudAccounts()
        refreshDataStep()
    }
    onVisibleChanged: {
        if (visible) {
            refreshNextcloudAccounts()
            refreshDataStep()
        }
    }

    // An answer from the service changes which slices make sense: the selector
    // has to follow, or the page would offer six columns to a service that only
    // answers three hours at a time.
    Connections {
        target: launchermodular.weatherSource
        onForecastChanged: todaySettings.refreshDataStep()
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

                // The page explaining itself, under the sections it is about:
                // what it reads, why one of them can be missing on a device, and
                // that what is on the screen may be a copy. A bare icon again,
                // like the help icons of the rows above.
                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)

                    Item {
                        width: units.gu(3)
                        height: units.gu(3)
                        Layout.alignment: Qt.AlignVCenter
                        Accessible.name: i18n.tr("About this page")

                        Icon {
                            anchors.centerIn: parent
                            name: "help"
                            width: units.gu(1.8)
                            height: units.gu(1.8)
                            color: appearanceInkDim
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: todaySettings.aboutPage()
                        }
                    }

                    Label {
                        text: i18n.tr("About this page")
                        color: appearanceInkDim
                        font.pixelSize: units.gu(1.4)
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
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
        title: i18n.tr("Weather day")
        description: i18n.tr("How the day is cut in the weather section, and from what hour to what hour it is shown.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                Label {
                    text: i18n.tr("Slices of the day")
                    color: appearanceInk
                }

                // The selector, not a free field: a slice must hold a
                // whole number of readings from the service, and that
                // number is not left to the user (sliceCounts comes from
                // the measured precision). The current choice is brought
                // back into the list when it is no longer there — a
                // setting inherited from a more precise installation must
                // not stay out of reach of the selector.
                OptionSelector {
                    id: slicesSelector
                    width: parent.width
                    model: todaySettings.sliceCounts
                    selectedIndex: Math.max(0, todaySettings.sliceCounts.indexOf(
                            launchermodular.settings.todayWeatherSlices))
                    delegate: OptionSelectorDelegate {
                        text: todaySettings.sliceLabel(modelData)
                    }
                    // `delegateClicked`, and nothing else, may write: the
                    // index is a binding, and the list itself changes when the
                    // service answers (sliceCounts follows the measured step).
                    // Writing from `onSelectedIndexChanged` therefore rewrote
                    // the setting on every visit to this page — measured
                    // 30 December: a stored 24 came back as 1, the first entry
                    // of the provisional list, without anyone touching the
                    // selector. The signal is named on the image's own file
                    // (/usr/lib/x86_64-linux-gnu/qt5/qml/Lomiri/Components/1.3/
                    // OptionSelector.qml:184); there is no `activated`.
                    onDelegateClicked: {
                        var value = todaySettings.sliceCounts[index]
                        if (value !== undefined)
                            launchermodular.settings.todayWeatherSlices = value
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.3)
                    // Says why the list is short when it is short:
                    // without that, a user seeing only 1, 2, 4, 8 thinks
                    // the page is limited.
                    text: dataStepMinutes > 0
                          ? i18n.tr("The weather service answers every %1 minutes, so a column covers at least that much.").arg(dataStepMinutes)
                          : i18n.tr("No weather answer yet: the usual three-hour precision is proposed.")
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)

                    Column {
                        Layout.fillWidth: true
                        spacing: units.gu(0.5)

                        Label {
                            text: i18n.tr("From hour")
                            color: appearanceInk
                        }

                        LauncherTextField {
                            width: parent.width
                            inputMethodHints: Qt.ImhDigitsOnly
                            text: launchermodular.settings.todayWeatherStartHour
                            Accessible.name: i18n.tr("From hour")
                            onEditingFinished: {
                                todaySettings.applyWeatherHourStart(text)
                                text = launchermodular.settings.todayWeatherStartHour
                            }
                            onAccepted: {
                                todaySettings.applyWeatherHourStart(text)
                                text = launchermodular.settings.todayWeatherStartHour
                            }
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: units.gu(0.5)

                        Label {
                            text: i18n.tr("To hour")
                            color: appearanceInk
                        }

                        LauncherTextField {
                            width: parent.width
                            inputMethodHints: Qt.ImhDigitsOnly
                            text: launchermodular.settings.todayWeatherEndHour
                            Accessible.name: i18n.tr("To hour")
                            onEditingFinished: {
                                todaySettings.applyWeatherHourEnd(text)
                                text = launchermodular.settings.todayWeatherEndHour
                            }
                            onAccepted: {
                                todaySettings.applyWeatherHourEnd(text)
                                text = launchermodular.settings.todayWeatherEndHour
                            }
                        }
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)

                    Label {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                        color: appearanceInkDim
                        font.pixelSize: units.gu(1.3)
                        // Dit deux choses, pas une : la fenetre coupe, et le service
                        // ne repond parfois pas de la journee entiere. Mesure sur
                        // l'appareil le 30 decembre (reglages 8 tranches, 3 a 21) :
                        // la journee dessinait 5 colonnes de 06:00 a 18:00, parce
                        // que la reponse en trois heures ne couvrait ni 03:00 ni
                        // 21:00. Sans cette phrase, le reglage se lit comme
                        // n'obeissant pas.
                        text: i18n.tr("From 0 to 24, midnight to midnight by default. Only the hours the service answers are drawn: an answer starting at 06:00 shows no column at 03:00.")
                    }

                    // The « ? » that says it at length: asked on the device on
                    // 30 December with the answer that the behaviour is right
                    // and a help icon should explain it. A bare icon, like the
                    // other help icons of this page.
                    Item {
                        width: units.gu(3)
                        height: units.gu(3)
                        Layout.alignment: Qt.AlignVCenter
                        Accessible.name: i18n.tr("Why some hours are not drawn")

                        Icon {
                            anchors.centerIn: parent
                            name: "help"
                            width: units.gu(1.8)
                            height: units.gu(1.8)
                            color: appearanceInkDim
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: todaySettings.weatherHoursHelp()
                        }
                    }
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
                    // implicitHeight, not height: the loaded file is a Column,
                    // and a positionner's own height stays 0 — its children are
                    // only counted into implicitHeight. Measured on the device
                    // on 30 December: the Loader was 0 tall, the check boxes
                    // still painted themselves over the Nextcloud section below,
                    // which is what « les calendriers se superposent » meant.
                    height: active && item ? item.implicitHeight : 0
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
                            /*
                             * Guarded for the same reason as the phone calendars
                             * beside it (qml/pages/today/PhoneCalendars.qml, the
                             * measurement of 30 December): `nextcloudEntries` is
                             * rebuilt from the setting a write changes, so an
                             * unguarded `onCheckedChanged` re-enters this binding
                             * (KNOWN_ISSUES §2.37).
                             */
                            onCheckedChanged: {
                                if (checked !== todaySettings.isNextcloudSelected(modelData.key))
                                    todaySettings.toggleNextcloudSelection(modelData.key, checked)
                            }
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
