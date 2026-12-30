import QtQuick 2.12
import Lomiri.Components 1.3
import QtQuick.XmlListModel 2.12
import QtGraphicalEffects 1.12
import "../../helpers/WeatherRules.js" as WeatherRules
import "TodayRules.js" as TodayRules

// The weather section of the « Aujourd'hui » page: the day as a table, or the
// week as a list.
//
// It is a view, not a source. The two models, the city/key rules and the
// subscription to the weather key belong to the single shared source
// (qml/helpers/WeatherSource.qml), reached through `launchermodular`: attaching
// here is what makes the weather show with the home widget turned off, and
// detaching is what stops the service being queried when this section goes
// away. This file builds no request of its own.
//
// Everything that decides — which slots belong to the day, how a day is cut
// into slices, what a column holds, how a week is grouped — is in
// qml/helpers/WeatherRules.js, under test in tools/tests/run.mjs. This file
// feeds those rules and draws what comes back, and nothing else: no
// `Qt.formatTime` on an unconverted instant (the service stamps UTC with no `Z`
// and this engine would apply the device zone a second time, design §7), no
// average computed here, no day walked here.
//
// The shape follows what the maintainer asked on the device (29 December): the
// city once, in the header of the table — not written again in every column;
// the hour as the header row; in each column the icon, the temperature, the
// wind (its force and its direction) and the humidity; a small icon at the end
// of the section title to flip the day to a week (today, then the six next
// days); the column of the hour the day is living through picked out. And when
// the columns would not be legible in the available width, the same rows are
// laid out vertically inside a vertical scroll — the maintainer named that
// fallback, and a row running past the screen is a defect no compile probe can
// see (measured 29 December in the demo container).
//
// The icons are the widget's own files, so the section and the widget never
// disagree about what a code looks like — and they are tinted with
// `ColorOverlay`, exactly as `qml/widgets/Weather.qml:144` does: those SVGs
// carry black ink (30 occurrences of `#000000` over 18 files), which on a dark
// theme drew nothing at all. `launchermodular.settings.textColor` is the theme's
// own readable ink, so the drawing follows the theme instead of the file.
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

    // The day this section shows, injected by the page (qml/pages/Today.qml): 0
    // is today, 1 is tomorrow, -1 yesterday. The weather half of the page is the
    // same day as the agenda half, so moving in time moves both.
    property int dayOffset: 0

    // The readable readings of the day being shown, as
    // WeatherRules.daySlots returns them (converted, sorted). A plain
    // array: the rules are pure and under test, and a QML model is not
    // something they can take.
    property var daySlotsList: []

    // When the last answer was read, in real milliseconds. The slicing
    // rule needs it to say which slice is over; a Date.now() inside a
    // binding is never filled in again, so the instant is a property
    // reload() refreshes.
    property real readAt: 0

    // The columns of the day view: the day, cut according to the three
    // settings of the page. A binding, not a call inside reload():
    // changing the number of slices or the hours shown redraws at once,
    // without waiting for an answer from the service — what a user who
    // has just moved a selector expects.
    readonly property var slicesList: WeatherRules.sliceDay(
        weatherSection.daySlotsList,
        launchermodular.settings.todayWeatherSlices,
        launchermodular.settings.todayWeatherStartHour,
        launchermodular.settings.todayWeatherEndHour,
        weatherSection.readAt)

    // The rows of the week view (WeatherRules.weekDays).
    property var weekList: []

    // The first row of the `current` model, or nothing while it has not
    // answered: an empty tile would read as a broken icon rather than as a
    // question still out.
    property var nowRow: null

    // Day or week. The setting, not a local flag: the choice survives the page
    // being rebuilt, which is what a user who came here for the week expects.
    readonly property bool weekly: launchermodular.settings.todayWeatherWeekly

    // Which column the day is living through: the first slice that is not past
    // (TodayRules.nowSlotIndex, under test). -1 when the whole day is behind us,
    // late in the evening: highlighting a finished column would lie, and the row
    // then simply shows its hours.
    readonly property int nowIndex: TodayRules.nowSlotIndex(weatherSection.slicesList)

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

        var entries = []
        if (forecastModel) {
            for (var index = 0; index < forecastModel.count; index++) {
                var row = forecastModel.get(index)
                if (!row)
                    continue
                entries.push({ timefrom: row.timefrom, icon: row.icon,
                               iconnext: row.iconnext, desc: row.desc, temp: row.temp,
                               windspeed: row.windspeed, winddir: row.winddir,
                               humidityvalue: row.humidityvalue })
            }
        }
        var offset = new Date().getTimezoneOffset()
        var now = Date.now()
        // The guided tour reads the bundled sample, whose dates stay fixed in
        // 2030 so they never expire: « today » would match none of them, and the
        // tour would show no weather instead of the sample it ships.
        weatherSection.readAt = now
        weatherSection.daySlotsList = entries.length === 0 ? []
                : weather.weatherDemo
                  ? WeatherRules.firstDaySlots(entries, offset)
                  : WeatherRules.daySlots(entries, now, offset, dayOffset)
        // The week only exists on a real answer: the sample of the guided
        // tour is dated 2030 and covers one day, so the rule would find
        // nothing there to group.
        weatherSection.weekList = weather.weatherDemo
                ? [] : WeatherRules.weekDays(entries, now, offset, dayOffset, 7)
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

    // The page moved back or forward in time: the slicing follows, but
    // the readings of the new day come from the answer already read —
    // not from a new request (the service only answers what it already
    // answered).
    onDayOffsetChanged: weatherSection.reload()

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

    // The narrowest a column may get and still be read: the hour ("14:00") and
    // a temperature ("-4°") set that floor, the wind being the longest line.
    // Below it the day is laid out as rows and scrolled vertically instead —
    // named by the maintainer, and the reason a 24-column day is possible on a
    // phone at all.
    readonly property real minColumnWidth: units.gu(3.4)

    // The width each column would have in the day view, and whether it
    // is legible: that is the decision between the horizontal table and
    // the vertical list.
    readonly property real columnWidth: {
        var n = Math.max(weatherSection.slicesList.length, 1)
        return (weatherSection.width - units.gu(0.2) * (n - 1)) / n
    }
    readonly property bool horizontalFits:
            weatherSection.slicesList.length === 0
            || weatherSection.columnWidth >= weatherSection.minColumnWidth

    // The height of a list view: every row when they fit in gu(16), a
    // vertical scroll otherwise. An explicit height is what lets the
    // page measure the section (qml/pages/Today.qml takes the height of
    // the Loader): a Flickable taking the height of its content would
    // push the following sections off the screen.
    function listHeight(rows, rowHeight) {
        return Math.min(rows * (rowHeight + units.gu(0.3)), units.gu(16))
    }

    // The name of a weekday, built from the true instant the rule
    // returned (`dayUtcMs`): its own UTC fields hold the local hour,
    // but `Qt.formatDateTime` wants a real instant, and this is one.
    function dayName(dayMs) {
        if (typeof dayMs !== "number" || isNaN(dayMs))
            return ""
        return Qt.formatDateTime(new Date(dayMs), "ddd d")
    }

    Column {
        id: flow
        width: parent.width
        spacing: units.gu(0.5)

        // -----------------------------------------------------------------
        // The title of the section: the city once, the word about the
        // sky, and the day/week toggle at the end of the row (asked for
        // on 29 December).
        //
        // Anchors, not a Row: the toggle must touch the right edge, and
        // the text in the middle must shorten rather than push the
        // toggle off the page — a header running past the screen is the
        // defect this page already had on 29 December.
        // -----------------------------------------------------------------
        Item {
            id: titleRow
            width: parent.width
            height: Math.max(units.gu(2), cityTitle.height)

            Image {
                id: titleIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: units.gu(2)
                height: units.gu(2)
                smooth: true
                source: "../../widgets/weather/assets/"
                        + (weatherSection.nowRow ? weatherSection.nowRow.icon : "03d") + ".svg"
            }

            // The service's SVGs carry black ink (measured 29 December:
            // 30 occurrences of #000000 over 18 files). On a dark theme
            // they drew nothing. The same ColorOverlay as the widget
            // (qml/widgets/Weather.qml:144), with the same colour: the
            // theme's own readable ink.
            ColorOverlay {
                anchors.fill: titleIcon
                source: titleIcon
                color: launchermodular.settings.textColor
            }

            Icon {
                id: modeToggle
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: units.gu(2)
                height: units.gu(2)
                // The name says where the tap goes: a calendar while the
                // day is shown, a clock while it is the week. Both exist
                // in the image's theme (verified 29 December:
                // Humanity/apps/calendar.svg and Humanity/apps/clock.svg).
                name: weatherSection.weekly ? "clock" : "calendar"
                color: launchermodular.settings.textColor
            }

            // A touch target around a gu(2) icon: a tap next to the
            // glyph must toggle too instead of doing nothing without
            // explanation.
            MouseArea {
                anchors.fill: modeToggle
                anchors.margins: -units.gu(0.6)
                onClicked: launchermodular.settings.todayWeatherWeekly =
                           !weatherSection.weekly
            }

            // The city once, here: it is what says which sky every
            // column is about, and writing it in every column would only
            // eat the room the numbers need.
            Label {
                id: cityTitle
                anchors.left: titleIcon.right
                anchors.leftMargin: units.gu(0.5)
                anchors.verticalCenter: parent.verticalCenter
                text: weather.cityLabel.length > 0 ? weather.cityLabel : i18n.tr("Weather")
                color: launchermodular.settings.textColor
                font.pixelSize: units.gu(1.6)
                font.bold: true
            }

            Label {
                anchors.left: cityTitle.right
                anchors.right: modeToggle.left
                anchors.leftMargin: units.gu(0.5)
                anchors.rightMargin: units.gu(0.5)
                anchors.verticalCenter: parent.verticalCenter
                visible: weatherSection.nowRow !== null
                text: weatherSection.nowRow
                      ? String(weatherSection.nowRow.temp).split(".")[0]
                        + weatherSection.unitSuffix + " · " + weatherSection.nowRow.desc
                      : ""
                color: launchermodular.settings.textColor
                opacity: 0.65
                font.pixelSize: units.gu(1.1)
                elide: Text.ElideRight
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
                if (weatherSection.nowRow === null
                        && weatherSection.slicesList.length === 0) {
                    if (weather.current.status === XmlListModel.Loading)
                        return i18n.tr("Loading the weather…")
                    if (weather.current.status === XmlListModel.Error)
                        return i18n.tr("The weather service did not answer.")
                    return i18n.tr("No weather yet for %1.").arg(weather.cityLabel)
                }
                // A day asked for outside the answer (yesterday, or five
                // days ahead): the service did not state it, and that is
                // said — an empty row would read as the page breaking.
                if (weatherSection.nowRow !== null
                        && weatherSection.slicesList.length === 0
                        && weatherSection.weekList.length === 0)
                    return i18n.tr("The forecast does not cover that day.")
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

        // -----------------------------------------------------------------
        // Day view — table: the hour as the header, one column per
        // slice. When the columns would not be legible, the same day
        // becomes a vertical list with a vertical scroll.
        // -----------------------------------------------------------------

        // The horizontal table.
        Flickable {
            id: dayGrid
            visible: !weatherSection.weekly && weatherSection.slicesList.length > 0
                     && weatherSection.horizontalFits
            width: parent.width
            height: units.gu(8)
            contentWidth: gridRow.width
            contentHeight: height
            flickableDirection: Flickable.HorizontalFlick
            clip: true

            Row {
                id: gridRow
                spacing: units.gu(0.2)

                Repeater {
                    model: weatherSection.slicesList

                    delegate: Rectangle {
                        // The column of the hour being lived through is
                        // picked out, like the « now » column of the TV
                        // guide: an accent-coloured background, and the
                        // hour in bold. A past slice stays visible and
                        // dimmed — "it rained this morning" is
                        // information.
                        width: weatherSection.columnWidth
                        height: units.gu(8)
                        radius: units.gu(0.4)
                        color: index === weatherSection.nowIndex ? "#26E95420" : "transparent"
                        border.width: index === weatherSection.nowIndex ? 1 : 0
                        border.color: "#E95420"
                        opacity: modelData.past ? 0.45 : 1.0

                        Column {
                            anchors.centerIn: parent
                            spacing: units.gu(0.2)

                            // The header of the table: the hour. It comes
                            // from the fields the rule converted, written
                            // by hand: `Qt.formatTime` on `localMs` would
                            // apply the device zone a second time.
                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                font.pixelSize: units.gu(1)
                                font.bold: index === weatherSection.nowIndex
                                color: launchermodular.settings.textColor
                                text: (modelData.hour < 10 ? "0" : "") + modelData.hour + ":"
                                      + (modelData.minute < 10 ? "0" : "") + modelData.minute
                            }

                            // The icon and its overlay travel as one Item.
                            // Anchoring the overlay with `fill` directly
                            // inside a Row or Column makes Qt refuse to lay
                            // the whole row out and print "Row will not
                            // function" (measured 30 December in the image:
                            // three sites, every delegate of the table and
                            // of both lists).
                            Item {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: units.gu(2.5)
                                height: units.gu(2.5)

                                Image {
                                    id: sliceIcon
                                    anchors.fill: parent
                                    smooth: true
                                    source: "../../widgets/weather/assets/"
                                            + modelData.icon + ".svg"
                                }

                                ColorOverlay {
                                    anchors.fill: parent
                                    source: sliceIcon
                                    color: launchermodular.settings.textColor
                                }
                            }

                            Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                font.pixelSize: units.gu(1.2)
                                font.bold: true
                                color: launchermodular.settings.textColor
                                text: modelData.temp.length > 0
                                      ? modelData.temp + "°" : "-"
                            }

                            // The wind: its force and its direction, on
                            // one line. The direction is the service's
                            // code (N, NE, E...), short and universal;
                            // the widget's long word ("from the
                            // north-north-east") does not fit in a
                            // column — and the number is the one the
                            // widget shows, in the same unit.
                            Label {
                                visible: text.length > 0
                                anchors.horizontalCenter: parent.horizontalCenter
                                font.pixelSize: units.gu(0.9)
                                color: launchermodular.settings.textColor
                                opacity: 0.75
                                text: modelData.windSpeed.length > 0
                                      ? modelData.windDir + " " + modelData.windSpeed : ""
                            }

                            Label {
                                visible: text.length > 0
                                anchors.horizontalCenter: parent.horizontalCenter
                                font.pixelSize: units.gu(0.9)
                                color: launchermodular.settings.textColor
                                opacity: 0.75
                                text: modelData.humidity.length > 0
                                      ? modelData.humidity + "%" : ""
                            }
                        }
                    }
                }
            }
        }

        // The day as a vertical list: the same columns, stacked as rows,
        // with a vertical scroll. That is the asked-for fallback when
        // the width is not enough — and the only way to read 24 slices
        // on a phone.
        Flickable {
            id: dayList
            visible: !weatherSection.weekly && weatherSection.slicesList.length > 0
                     && !weatherSection.horizontalFits
            width: parent.width
            height: weatherSection.listHeight(weatherSection.slicesList.length,
                                              units.gu(2.2))
            contentHeight: listColumn.height
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Column {
                id: listColumn
                width: parent.width
                spacing: units.gu(0.3)

                Repeater {
                    model: weatherSection.slicesList

                    delegate: Rectangle {
                        width: parent.width
                        height: units.gu(2.2)
                        radius: units.gu(0.4)
                        color: index === weatherSection.nowIndex ? "#26E95420" : "transparent"
                        border.width: index === weatherSection.nowIndex ? 1 : 0
                        border.color: "#E95420"
                        opacity: modelData.past ? 0.45 : 1.0

                        Row {
                            anchors { fill: parent; leftMargin: units.gu(0.6);
                                      rightMargin: units.gu(0.6) }
                            spacing: units.gu(0.5)

                            Label {
                                width: units.gu(3.4)
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: units.gu(1.1)
                                font.bold: index === weatherSection.nowIndex
                                color: launchermodular.settings.textColor
                                text: (modelData.hour < 10 ? "0" : "") + modelData.hour + ":"
                                      + (modelData.minute < 10 ? "0" : "") + modelData.minute
                            }

                            Item {
                                width: units.gu(2)
                                height: units.gu(2)
                                anchors.verticalCenter: parent.verticalCenter

                                Image {
                                    id: rowIcon
                                    anchors.fill: parent
                                    smooth: true
                                    source: "../../widgets/weather/assets/"
                                            + modelData.icon + ".svg"
                                }

                                ColorOverlay {
                                    anchors.fill: parent
                                    source: rowIcon
                                    color: launchermodular.settings.textColor
                                }
                            }

                            Label {
                                width: units.gu(2.6)
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: units.gu(1.2)
                                font.bold: true
                                color: launchermodular.settings.textColor
                                text: modelData.temp.length > 0
                                      ? modelData.temp + "°" : "-"
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: units.gu(1.1)
                                color: launchermodular.settings.textColor
                                opacity: 0.75
                                text: modelData.windSpeed.length > 0
                                      ? modelData.windDir + " " + modelData.windSpeed : ""
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: units.gu(1.1)
                                color: launchermodular.settings.textColor
                                opacity: 0.75
                                text: modelData.humidity.length > 0
                                      ? modelData.humidity + "%" : ""
                            }
                        }
                    }
                }
            }
        }

        // -----------------------------------------------------------------
        // Week view: the day the page shows, then the six next, as the
        // left column; the same measures as the day view, one row per
        // day.
        // -----------------------------------------------------------------
        Flickable {
            id: weekList
            visible: weatherSection.weekly && weatherSection.weekList.length > 0
            width: parent.width
            height: weatherSection.listHeight(weatherSection.weekList.length,
                                              units.gu(2.2))
            contentHeight: weekColumn.height
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Column {
                id: weekColumn
                width: parent.width
                spacing: units.gu(0.3)

                Repeater {
                    model: weatherSection.weekList

                    delegate: Rectangle {
                        width: parent.width
                        height: units.gu(2.2)
                        // The day the page is living through is picked
                        // out, like the « now » column of the day view.
                        color: index === 0 ? "#26E95420" : "transparent"
                        border.width: index === 0 ? 1 : 0
                        border.color: "#E95420"

                        Row {
                            anchors { fill: parent; leftMargin: units.gu(0.6);
                                      rightMargin: units.gu(0.6) }
                            spacing: units.gu(0.5)

                            // The left column: the day.
                            Label {
                                width: units.gu(5)
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: units.gu(1.1)
                                font.bold: index === 0
                                color: launchermodular.settings.textColor
                                text: weatherSection.dayName(modelData.dayUtcMs)
                            }

                            Item {
                                width: units.gu(2)
                                height: units.gu(2)
                                anchors.verticalCenter: parent.verticalCenter

                                Image {
                                    id: weekIcon
                                    anchors.fill: parent
                                    smooth: true
                                    source: "../../widgets/weather/assets/"
                                            + modelData.icon + ".svg"
                                }

                                ColorOverlay {
                                    anchors.fill: parent
                                    source: weekIcon
                                    color: launchermodular.settings.textColor
                                }
                            }

                            Label {
                                width: units.gu(4.6)
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: units.gu(1.2)
                                font.bold: true
                                color: launchermodular.settings.textColor
                                text: modelData.tempMin + "° / " + modelData.tempMax + "°"
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: units.gu(1.1)
                                color: launchermodular.settings.textColor
                                opacity: 0.75
                                text: modelData.windSpeed.length > 0
                                      ? modelData.windDir + " " + modelData.windSpeed : ""
                            }

                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                font.pixelSize: units.gu(1.1)
                                color: launchermodular.settings.textColor
                                opacity: 0.75
                                text: modelData.humidity.length > 0
                                      ? modelData.humidity + "%" : ""
                            }
                        }
                    }
                }
            }
        }
    }
}
