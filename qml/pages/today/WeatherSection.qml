import QtQuick 2.12
import Lomiri.Components 1.3
import QtQuick.XmlListModel 2.12
import "../../components"
import "../../helpers/WeatherRules.js" as WeatherRules
import "TodayRules.js" as TodayRules

// The weather section of the « Aujourd'hui » page: the current conditions and
// the three-hourly slots of the day.
//
// It is a view, not a source. The two models, the city/key rules and the
// subscription to the weather key belong to the single shared source
// (qml/helpers/WeatherSource.qml), reached through `launchermodular`: attaching
// here is what makes the weather show with the home widget turned off, and
// detaching is what stops the service being queried when this section goes
// away. This file builds no request of its own.
//
// The hours are converted, and that is the point of this file. The service
// answers three-hourly slots stamped in UTC with no `Z` and no offset (measured
// on the device on 29 December, design §7), and `new Date(text)` in this engine
// reads such a string as local time — printing it would shift every hour by the
// device offset a second time. `WeatherRules.daySlots` does the conversion,
// under test in tools/tests/weatherrules.test.mjs; this file feeds it and shows
// what comes back. A slot is therefore formatted from the fields the rule
// returns, never from `Qt.formatTime` on an unconverted instant.
//
// The parts are laid out in a Column rather than anchored to each other: a
// Column takes no room for a child that is not shown, which is most of what
// this section has (no message, or no reading, or no slots), and the height of
// the section is then simply the height of the column.
//
// This file may import QtQuick.XmlListModel because the page loads it through a
// `Loader` with a source URL, gated on `Platform.hasXmlListModelModule`: a
// target without the module never compiles it (AGENTS.md rule 7).
Item {
    id: weatherSection

    height: flow.height

    readonly property var weather: launchermodular.weatherSource
    readonly property var currentModel: weather.current
    readonly property var forecastModel: weather.forecast

    // The first row of the `current` model, or nothing while it has not
    // answered: an empty tile would read as a broken icon rather than as a
    // question still out.
    property var nowRow: null

    // The slots of today, converted and sorted, as WeatherRules returns them.
    property var slotsList: []

    // Which tile of the row is named « Now » instead of being numbered: the first
    // slot that is not past (TodayRules.nowSlotIndex, under test). -1 when every
    // slot of the day is behind us, late in the evening: « Now » over a reading
    // six hours old would lie, and the row then simply shows its hours.
    readonly property int nowIndex: TodayRules.nowSlotIndex(weatherSection.slotsList)

    // The unit follows the format the request asked for, like the widget: the
    // service answers in the system the query named, so the degree cannot be
    // guessed from the number. A property, not a function: a binding that only
    // called a function would not watch the setting, and a user switching to
    // Fahrenheit would keep reading degrees Celsius until the next answer.
    readonly property string unitSuffix:
            launchermodular.settings.unitsFormat === "&units=imperial" ? "°F" : "°C"

    // The model is read into a plain array: the conversion is a pure function
    // under test, and a QML model is not something it can take.
    function reload() {
        nowRow = currentModel && currentModel.count > 0 ? currentModel.get(0) : null

        if (!forecastModel || forecastModel.count === 0) {
            slotsList = []
            return
        }
        var entries = []
        for (var index = 0; index < forecastModel.count; index++) {
            var row = forecastModel.get(index)
            if (!row)
                continue
            entries.push({ timefrom: row.timefrom, icon: row.icon, iconnext: row.iconnext,
                           desc: row.desc, temp: row.temp })
        }
        var offset = new Date().getTimezoneOffset()
        // The guided tour reads the bundled sample, whose dates stay fixed in
        // 2030 so they never expire: « today » would match none of them, and
        // the tour would show no weather instead of the sample it ships.
        slotsList = weather.weatherDemo
                ? WeatherRules.firstDaySlots(entries, offset)
                : WeatherRules.daySlots(entries, Date.now(), offset)
    }

    // An answer of either model is the only thing that changes what is shown.
    // No timer: the day rolls over on the next visit, and a section that is not
    // on screen must not wake anything (decision Q2).
    Connections {
        target: weatherSection.forecastModel
        onCountChanged: weatherSection.reload()
        onStatusChanged: weatherSection.reload()
    }

    Connections {
        target: weatherSection.currentModel
        onCountChanged: weatherSection.reload()
        onStatusChanged: weatherSection.reload()
    }

    onVisibleChanged: if (visible) weatherSection.reload()

    // Whether the page hosting this section is the entry on the screen; the page
    // injects it (qml/pages/Today.qml). Attaching at creation instead was wrong:
    // the pager instantiates the neighbours of the current entry (Main.qml:1829),
    // so a launcher opening on the home page with the Today page next to it
    // attached this view and queried the service for a page nobody was looking
    // at (measured 29 December in the demo container). `attach` and `detach` are
    // both per view, so flipping is safe.
    //
    // Starts false on purpose: Main.qml only binds the page's `visible` after the
    // page and its children have been built, so a default of true would attach
    // for one instant at creation and hand the key straight back — with the models
    // already told to load, which is the request this property exists to avoid.
    // The page always injects the binding, so nothing stays hidden forever.
    property bool viewActive: false

    onViewActiveChanged: syncAttach()

    function syncAttach() {
        if (viewActive) {
            launchermodular.weatherSource.attach(weatherSection)
            weatherSection.reload()
        } else
            launchermodular.weatherSource.detach(weatherSection)
    }

    Component.onCompleted: syncAttach()

    // The source outlives this section on purpose: it stops asking the service
    // when its last view is gone, not when this one is.
    Component.onDestruction: launchermodular.weatherSource.detach(weatherSection)

    Column {
        id: flow
        width: parent.width
        spacing: units.gu(0.5)

        Row {
            width: parent.width
            spacing: units.gu(1)

            // The icon of the moment when there is one, an overcast sky while
            // the service has not answered: the same files as the widget, so the
            // section and the widget never disagree about what a code looks like.
            Image {
                width: units.gu(2)
                height: units.gu(2)
                anchors.verticalCenter: parent.verticalCenter
                smooth: true
                source: "../../widgets/weather/assets/"
                        + (weatherSection.nowRow ? weatherSection.nowRow.icon : "03d") + ".svg"
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: i18n.tr("Weather")
                color: launchermodular.settings.textColor
                font.pixelSize: units.gu(1.6)
            }
        }

        // Why there is no weather: not configured, asked and not answered yet,
        // or answered with nothing usable. One line, never a dialog.
        Label {
            width: parent.width
            wrapMode: Text.WordWrap
            font.pixelSize: units.gu(1.2)
            color: launchermodular.settings.textColor
            opacity: 0.65
            visible: text.length > 0
            text: {
                if (!weather.weatherConfigured && !weather.weatherDemo)
                    return i18n.tr("Set a city and an OpenWeatherMap key to see the weather here.")
                if (weatherSection.nowRow === null && weatherSection.slotsList.length === 0) {
                    if (weather.current.status === XmlListModel.Loading)
                        return i18n.tr("Loading the weather…")
                    if (weather.current.status === XmlListModel.Error)
                        return i18n.tr("The weather service did not answer.")
                    return i18n.tr("No weather yet for %1.").arg(weather.cityLabel)
                }
                return ""
            }
        }

        // The only way to the city and the key used to be a press-hold on the
        // weather widget — and this page exists for the user who turned that
        // widget off (maintainer, 29 December: the day must be readable with
        // every widget hidden). Telling them to open the settings of a widget
        // that is no longer there would be a road with no end, so the page opens
        // those settings itself. They are a plain page of the stack
        // (qml/widgets/Weather.qml:352 pushes the same file).
        Button {
            visible: !weather.weatherConfigured && !weather.weatherDemo
            text: i18n.tr("Open the weather settings")
            onClicked: pageStack.push(Qt.resolvedUrl("../../widgets/weather/Settings.qml"))
        }

        // The current conditions: the icon, then the temperature and the words
        // the service sends.
        Row {
            visible: weatherSection.nowRow !== null
            spacing: units.gu(1)

            Image {
                width: units.gu(4)
                height: units.gu(4)
                anchors.verticalCenter: parent.verticalCenter
                smooth: true
                source: weatherSection.nowRow
                        ? "../../widgets/weather/assets/" + weatherSection.nowRow.icon + ".svg"
                        : ""
            }

            Column {
                spacing: 0

                Label {
                    text: weatherSection.nowRow
                          ? weatherSection.nowRow.city + " "
                            + String(weatherSection.nowRow.temp).split(".")[0]
                            + weatherSection.unitSuffix
                          : ""
                    color: launchermodular.settings.textColor
                    font.pixelSize: units.gu(1.5)
                }

                Label {
                    visible: text.length > 0
                    text: weatherSection.nowRow ? weatherSection.nowRow.desc : ""
                    color: launchermodular.settings.textColor
                    opacity: 0.65
                    font.pixelSize: units.gu(1.1)
                }
            }
        }

        // The day, three hours at a time. A slot already past stays visible and
        // dimmed: « it rained this morning » is information, and a hole in the
        // row would read as a missing answer.
        Row {
            id: slotsRow
            visible: weatherSection.slotsList.length > 0
            spacing: units.gu(0.5)
            width: parent.width

            Repeater {
                model: weatherSection.slotsList

                delegate: Column {
                    // A tile of gu(4), shrunk only when the day does not fit:
                    // eight slots would otherwise run past the column on a
                    // phone, and an overflowing row is a defect no compile probe
                    // can see. Sharing the width out whatever the count would
                    // have been the other mistake — measured on 29 December in
                    // the demo container, where the day was ending and showed
                    // three slots: each tile took a third of the page and the
                    // row read as three disconnected numbers.
                    width: Math.min(units.gu(4),
                                    (slotsRow.width
                                     - slotsRow.spacing * Math.max(weatherSection.slotsList.length - 1, 0))
                                    / Math.max(weatherSection.slotsList.length, 1))
                    spacing: units.gu(0.2)
                    opacity: modelData.past ? 0.45 : 1.0

                    // The drawing first, then the hour, then the temperature: what
                    // the eye follows across the row is the sky, and the numbers
                    // become a scale under it (the layout the maintainer asked
                    // for on 29 December). The drawings stay the widget's own
                    // files, so the section and the widget never disagree about
                    // what a code looks like.
                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: units.gu(2.5)
                        height: units.gu(2.5)
                        smooth: true
                        source: "../../widgets/weather/assets/" + modelData.icon + ".svg"
                    }

                    // The hour comes from the fields the rule converted,
                    // written out by hand: `Qt.formatTime` on `localMs` would
                    // apply the device zone a second time. The slot the day is
                    // living through is named instead of numbered: it is also
                    // what tells the row apart from a table of numbers.
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: units.gu(1)
                        color: launchermodular.settings.textColor
                        text: index === weatherSection.nowIndex ? i18n.tr("Now")
                              : (modelData.hour < 10 ? "0" : "") + modelData.hour + ":"
                                + (modelData.minute < 10 ? "0" : "") + modelData.minute
                    }

                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: units.gu(1)
                        color: launchermodular.settings.textColor
                        text: String(modelData.temp).split(".")[0] + "°"
                    }
                }
            }
        }
    }
}
