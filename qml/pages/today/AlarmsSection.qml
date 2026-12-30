import QtQuick 2.12
import Lomiri.Components 1.3
import "TodayRules.js" as TodayRules

// The alarms section of the « Aujourd'hui » page: the alarms of the phone that
// ring on the day written in the header (maintainer, 30 December 2026).
//
// The rows come from `AlarmModel` of Lomiri.Components, the model the Alarm
// widget of the home page already reads (qml/widgets/Alarm.qml). The launcher
// owns no alarm store and writes none: like the rest of this page it only
// reads what the device holds (see « About this page » in the settings).
//
// What this file owns is which alarms belong to the shown day — a bit decision
// on `daysOfWeek`, so it lives in TodayRules.alarmRingsOnDay, under test — the
// order of the day, which lives in TodayRules.sortAlarmRows for the same reason,
// and how a row reads.
Item {
    id: alarmsSection

    height: header.height + units.gu(0.5)
            + (list.height > 0 ? list.height : emptyLine.height)

    // The day the page is showing, injected by qml/pages/Today.qml: 0 today,
    // -1 yesterday. An alarm rings on a day, so it follows the arrows like the
    // agenda does.
    property int dayOffset: 0

    // How many alarms ring on that day, for the bilan of the page. A disabled
    // alarm is not counted: it will not ring.
    readonly property int count: dayAlarms.length

    // A plain array of { at, time, message }, in the order of the day (the
    // service answers in the order its alarms were written). Reassigned whole,
    // never pushed into: `.push()` on a property notifies no binding
    // (AGENTS.md rule 4).
    property var dayAlarms: []

    /*
     * The day the rows must describe, as a real instant: `setDate` is what
     * survives a daylight saving change, and it is the same rule as the page's
     * own `shownDay`.
     *
     * A function, never a property. A handler of `dayOffsetChanged` which reads
     * a property **derived** from `dayOffset` sees the day one step back: the
     * engine re-evaluates that binding only after the handler has run. Measured
     * on 30 December in both maintained images
     * (tools/debug/derived-property-lag-check.sh) — writing `dayOffset = 1`
     * printed the old day inside the handler and the new one outside it. A
     * `shownDay` property here made the card of tomorrow list the alarms of
     * today; the container screenshot caught what the reading of the code had
     * not (docs/KNOWN_ISSUES.md §2.41).
     */
    function dayToRead() {
        var day = new Date()
        day.setDate(day.getDate() + alarmsSection.dayOffset)
        return day
    }

    /*
     * Reads the service again and keeps the alarms of the shown day.
     *
     * `get(index)` hands back an `Alarm` object (measured in plugins.qmltypes
     * of both maintained images: enabled, message, date, type, daysOfWeek). It
     * is copied into a plain object on the way to the rule, so the rule is the
     * same one the Node tests run against, and so a row does not keep a
     * reference to the service's object alive.
     */
    function readAlarms() {
        var day = alarmsSection.dayToRead()
        var rows = []
        for (var index = 0; index < alarmModel.count; index++) {
            var alarm = alarmModel.get(index)
            if (!alarm)
                continue
            if (!TodayRules.alarmRingsOnDay({
                        enabled: alarm.enabled,
                        type: alarm.type,
                        daysOfWeek: alarm.daysOfWeek,
                        date: alarm.date }, day))
                continue
            // The hour is read off `date`, which is what the service stamps as
            // the next occurrence (measured: a daily 04:00 written on the 30th
            // came back dated the 31st, at 04:00). `at` is the same hour as
            // minutes, for the order of the day; a row without a readable date
            // keeps an empty hour rather than a wrong one.
            var ringsAt = alarm.date ? new Date(alarm.date) : null
            var readable = ringsAt !== null && !isNaN(ringsAt.getTime())
            rows.push({
                at: readable ? ringsAt.getHours() * 60 + ringsAt.getMinutes() : 0,
                time: readable ? Qt.formatDateTime(ringsAt, "hh:mm") : "",
                message: alarm.message
            })
        }
        alarmsSection.dayAlarms = TodayRules.sortAlarmRows(rows)
    }

    AlarmModel {
        id: alarmModel

        // The service tells the model when an alarm is added, edited or
        // removed; the list follows.
        onCountChanged: alarmsSection.readAlarms()
    }

    onDayOffsetChanged: alarmsSection.readAlarms()
    Component.onCompleted: alarmsSection.readAlarms()

    // Asked again on every visit: an alarm created in the clock app while this
    // page was only a neighbour of the entry must be here when the user comes
    // back. `refresh` is on the model of both maintained images; the guard
    // stays because reaching a method which is not there raises nothing and
    // would leave the section showing a stale list (docs/KNOWN_ISSUES.md §2.21).
    onVisibleChanged: {
        if (!visible)
            return
        if (alarmModel.refresh !== undefined)
            alarmModel.refresh()
        alarmsSection.readAlarms()
    }

    Row {
        id: header
        width: parent.width
        spacing: units.gu(1)

        Icon {
            width: units.gu(2)
            height: units.gu(2)
            anchors.verticalCenter: parent.verticalCenter
            // The icon of the Alarm widget of the home page, so the same thing
            // looks the same on both screens.
            name: "alarm"
            color: launchermodular.settings.textColor
        }

        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: i18n.tr("Alarms")
            color: launchermodular.settings.textColor
            font.pixelSize: units.gu(2)
            font.bold: true
        }
    }

    Column {
        id: list
        anchors.top: header.bottom
        anchors.topMargin: units.gu(0.5)
        width: parent.width
        spacing: units.gu(0.5)

        Repeater {
            model: alarmsSection.dayAlarms

            // One row: the hour the phone will ring at, then what the user
            // named the alarm. Same shape as a row of the agenda beside it.
            delegate: Row {
                width: parent.width
                spacing: units.gu(0.7)

                Label {
                    width: units.gu(6)
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: units.gu(1.2)
                    color: launchermodular.settings.textColor
                    text: modelData.time
                }

                Rectangle {
                    height: parent.height
                    width: units.gu(0.1)
                    color: "#E95420"
                }

                Label {
                    width: alarmsSection.width - units.gu(7.5)
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.pixelSize: units.gu(1.3)
                    color: launchermodular.settings.textColor
                    text: modelData.message ? modelData.message
                                            : i18n.tr("Alarm")
                }
            }
        }
    }

    // Two empties, not one: a phone with no alarm at all is not a day without
    // an alarm (the settings ask the same difference of the agenda, §3).
    Label {
        id: emptyLine
        anchors.top: header.bottom
        anchors.topMargin: units.gu(0.5)
        width: parent.width
        wrapMode: Text.WordWrap
        visible: list.height === 0
        font.pixelSize: units.gu(1.2)
        color: launchermodular.settings.textColor
        text: alarmModel.count === 0
              ? i18n.tr("No alarm is set on this phone.")
              : i18n.tr("No alarm rings on this day.")
    }
}
