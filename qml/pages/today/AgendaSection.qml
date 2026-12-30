import QtQuick 2.12
import Lomiri.Components 1.3
import Platform 1.0
import "../../components"
import "../nextcloudcalendar"
import "TodayRules.js" as TodayRules

// The agenda section of the « Aujourd'hui » page: one list, both origins in it.
//
// The list itself is the shared feed (qml/components/AgendaFeed.qml), which
// also boots the Nextcloud model for this view: that is what makes the page
// independent from the home widget (docs/work/page-aujourdhui §2). What this
// file owns is the window and the selections of the page, and what the user
// sees: the day, the hour, the label.
//
// `dedupe` is on here (maintainer, 29 December): the same event can be on the
// phone and on Nextcloud, and listing it twice on the day's list says nothing
// more. The origin is never displayed either: no text, no badge, no colour
// tells a phone event from a Nextcloud one; only the settings separate them.
Item {
    id: agendaSection

    height: header.height + (stateLine.visible ? stateLine.height : 0)
            + units.gu(0.5)
            + (list.count > 0 ? list.height : emptyLine.height)

    readonly property int count: feed.count

    // The clock this section compares the saved copy to. `Date.now()` written
    // inside the binding would freeze the comparison at the moment that binding
    // last ran, and the page starts no timer on purpose (decision Q2: a section
    // which is not on screen wakes nothing). Read through this property, the line
    // is recomputed for every visit, which is the moment the question matters.
    property var clockTick: Date.now()

    onVisibleChanged: if (visible) agendaSection.clockTick = Date.now()

    // Whether the page that hosts this section is the entry on the screen; the
    // page injects it (qml/pages/Today.qml). The feed claims the calendar key
    // only while it is true: the pager builds a page while it is still a
    // neighbour, and a hidden page must leave the server alone. False until the
    // page says otherwise, for the reason given in WeatherSection.qml.
    property bool viewActive: false

    // The day the list opens on, injected by the page: 0 is today, -1 yesterday,
    // 2 the day after tomorrow (the « Aujourd'hui » page walks in time). The
    // phone half and the Nextcloud half both start there, through the feed.
    property int dayOffset: 0

    AgendaFeed {
        id: feed
        viewActive: agendaSection.viewActive
        dayOffset: agendaSection.dayOffset
        calendarIds: launchermodular.settings.todayCalendarIds
        nextcloudFilter: launchermodular.settings.todayNextcloudCalendars
        // One day only: the page shows the day written in its header, never
        // the following ones (maintainer, 30 December 2026). The window and
        // its setting left with this rule; the home Event widget still has
        // its own.
        days: 1
        // The widget of the home page caps its list (`limiteItemWidgetEvent`);
        // this page scrolls, so it shows the whole day. The number only keeps
        // a runaway calendar from building a list of thousands of rows.
        maxItems: 50
        dedupe: true
    }

    Row {
        id: header
        width: parent.width
        spacing: units.gu(1)

        Icon {
            width: units.gu(2)
            height: units.gu(2)
            anchors.verticalCenter: parent.verticalCenter
            // The icon of the Event widget, so the same thing looks the same on
            // both screens (`event` is a theme icon the widget already uses).
            name: "event"
            color: launchermodular.settings.textColor
        }

        // The title in bold, at the size of the titles of the calendar
        // settings page (qml/pages/nextcloudcalendar/Settings.qml:391):
        // every section is a card now, and the title of a card reads the
        // same way from one section to the next.
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: i18n.tr("Agenda")
            color: launchermodular.settings.textColor
            font.pixelSize: units.gu(2)
            font.bold: true
        }
    }

    // What the last exchange with the server cost, or what it is still worth.
    // One line under the header: the list is what the user came for.
    //
    // `copyState` is the shared vocabulary of the launcher (none / fresh /
    // stale). A stale copy is not an error and is not hidden: an offline phone
    // still has a day to read, and it must be told the hour of that copy.
    Label {
        id: stateLine
        anchors.top: header.bottom
        width: parent.width
        elide: Text.ElideRight
        font.pixelSize: units.gu(1.1)
        color: launchermodular.settings.textColor
        opacity: 0.65
        text: {
            if (NextcloudCalendarModel.syncing)
                return i18n.tr("Refreshing the calendars…")
            if (NextcloudCalendarModel.lastError.length > 0)
                return NextcloudCalendarModel.lastError
            var stamp = NextcloudCalendarModel.cachedAt
            if (TodayRules.copyState(stamp, agendaSection.clockTick,
                        launchermodular.dataSync.periodMs) === "stale")
                return i18n.tr("Calendars last answered at %1")
                        .arg(Qt.formatDateTime(new Date(stamp), "hh:mm"))
            return ""
        }
        visible: text.length > 0
    }

    ListView {
        id: list
        anchors.top: stateLine.visible ? stateLine.bottom : header.bottom
        anchors.topMargin: units.gu(0.5)
        width: parent.width
        height: contentHeight
        model: feed.model
        interactive: false
        spacing: units.gu(0.5)

        // One row per event: the day when it changes, then the hour and the
        // label. `model.source` is deliberately not read (see the header).
        delegate: Row {
            spacing: units.gu(0.7)

            Column {
                width: units.gu(6)
                spacing: 0

                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: units.gu(1.1)
                    color: launchermodular.settings.textColor
                    opacity: 0.65
                    text: {
                        var current = new Date(model.start)
                        if (index !== 0) {
                            var previous = feed.model.get(index - 1)
                            if (previous && Qt.formatDateTime(current, "yyyy-MM-dd")
                                    === Qt.formatDateTime(new Date(previous.start), "yyyy-MM-dd"))
                                return ""
                        }
                        return Qt.formatDateTime(current, "MMM d")
                    }
                    visible: text.length > 0
                }

                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: units.gu(1.2)
                    color: launchermodular.settings.textColor
                    text: model.allDay ? i18n.tr("All day")
                                       : Qt.formatDateTime(new Date(model.start), "hh:mm")
                }
            }

            Rectangle {
                height: parent.height
                width: units.gu(0.1)
                color: "#E95420"
            }

            Column {
                width: agendaSection.width - units.gu(7)
                spacing: 0

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.pixelSize: units.gu(1.3)
                    color: launchermodular.settings.textColor
                    text: model.label.length > 0 ? model.label : i18n.tr("(untitled event)")
                }

                Label {
                    width: parent.width
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    visible: text.length > 0
                    font.pixelSize: units.gu(1.1)
                    color: launchermodular.settings.textColor
                    opacity: 0.65
                    text: model.description
                }
            }
        }
    }

    // An empty day with its cause: nothing set up anywhere is not the same
    // thing as a clear day (specifications §3, « vide avec la cause »). A
    // phone without a QtOrganizer provider reading only Nextcloud is normal,
    // so the first message is reserved for a device with neither half.
    Label {
        id: emptyLine
        anchors.top: stateLine.visible ? stateLine.bottom : header.bottom
        anchors.topMargin: units.gu(0.5)
        width: parent.width
        wrapMode: Text.WordWrap
        visible: list.count === 0
        font.pixelSize: units.gu(1.2)
        color: launchermodular.settings.textColor
        text: {
            if (!Platform.hasCalendarFeature && !NextcloudCalendarModel.configured)
                return i18n.tr("No calendar is set up: add one on the phone, or a Nextcloud account in the settings of the Nextcloud calendar page.")
            return i18n.tr("Nothing scheduled on this day.")
        }
    }
}
