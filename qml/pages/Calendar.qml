import QtQuick 2.12
import Lomiri.Components 1.3
import QtOrganizer 5.0
import "../components"

Item {
    id: calendar
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("Calendar")

    property variant datenow: new Date()

    function getTodayBaseLine() {
        var lowerToday = new Date()
        lowerToday.setHours(0, 1, 0, 0)
        return lowerToday
    }

    // Empty table is for all calendar selected
    CollectionFilter {
        id: calendarCollectionFilter
        ids: launchermodular.settings.selectedCalendarPageIds
    }

    OrganizerModel {
        id: pageOrganizerModel

        function updateCalendarModel() {
            update()
        }

        startPeriod: {
            return getTodayBaseLine();
        }

        endPeriod: {
            var endPeriodDate = getTodayBaseLine();
            endPeriodDate.setDate(endPeriodDate.getDate() + launchermodular.settings.limiteDaysCalendar);
            return endPeriodDate
        }

        sortOrders: [
            SortOrder{
                id: calendarSortOrder
                blankPolicy: SortOrder.BlanksFirst
                detail: Detail.EventTime
                field: EventTime.FieldStartDateTime
                direction: Qt.AscendingOrder
            }
        ]

        filter: (launchermodular.settings.selectedCalendarPageIds && launchermodular.settings.selectedCalendarPageIds.length > 0)
            ? calendarCollectionFilter
            : null

        // Only load from backend details from selected calendar
        fetchHint: FetchHint {
            detailTypesHint: [Detail.EventTime, Detail.DisplayLabel, Detail.Description, Detail.Guid, Detail.ItemType]
            optimizationHints: FetchHint.NoBinaryBlobs
        }

        onModelChanged: Qt.callLater(rebuildCalendarPageModel)

        manager: "eds"
    }

    function rebuildCalendarPageModel() {
        calendarPageModel.clear();
        var items = pageOrganizerModel.items;
        var count = pageOrganizerModel.itemCount;
        var today = getTodayBaseLine();
        for ( var i = 0; i < count; i ++ ) {
            var item = items[i];
            var limitDown = item.startDateTime >= today
            if(item.itemType !== 505 && limitDown){
                calendarPageModel.append( {"item": item })
            }
        }
    }

    function updateModel() {
        pageOrganizerModel.updateCalendarModel()
    }

    ListModel {
        id: calendarPageModel
    }

    ListView {
        id: listCalendar
        anchors.fill: parent
        anchors.left: parent.left
        anchors.leftMargin: units.gu(2)
        width: parent.width
        height: contentHeight
        model: calendarPageModel

        header: Item {
            id: textCalendar
            height: units.gu(6)

            Icon {
               id: iconCalendar
                width: units.gu(2)
                height: units.gu(2)
                name: "event"
                color: launchermodular.settings.textColor
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {
                id: titleCalendar
                anchors.left: iconCalendar.right
                anchors.leftMargin: units.gu(1)
                text: i18n.tr("Agenda")
                color: launchermodular.settings.textColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        delegate: ListItem {
            height: layout.height + (divider.visible ? divider.height : 0)
            divider.visible: false
            ListItemLayout {
                id: layout
                title.text: item.displayLabel
                title.color: "#FFFFFF"
                subtitle.text: {
                    var evt_time = item.detail(Detail.EventTime)
                    var starttime = evt_time.startDateTime;
                    var endtime = evt_time.endDateTime;

                    return starttime.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)+" - "+endtime.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
                }
                subtitle.color: "#AEA79F"
                summary.text: item.description
                summary.color: "#AEA79F"
                Column {
                    id: timeEvent
                    SlotsLayout.position: SlotsLayout.Leading
                    Text{
                        text: {
                            var evt_time = item.detail(Detail.EventTime)
                            var starttime = evt_time.startDateTime;
                            return Qt.formatDateTime(starttime, "d" )
                        }
                        font.pixelSize: units.gu(2.2)
                        font.bold: true
                        color: "#ffffff"
                    }
                    Text{
                        text: {
                          var evt_time = item.detail(Detail.EventTime)
                          var starttime = evt_time.startDateTime;
                          return Qt.formatDateTime(starttime, "MMM" )
                        }
                        color: "#ffffff"
                    }
                }
                Item {
                    id: slot
                    width: secondLabel.width
                    anchors.right: parent.right
                    anchors.top: timeEvent.top
                    anchors.topMargin: units.gu(1)
                    Label {
                        id: secondLabel
                        text: item.location
                        color: "#AEA79F"
                        fontSize: "small"
                        y: layout.mainSlot.y + layout.summary.y
                           + layout.summary.baselineOffset - baselineOffset
                    }
                }

            }

            MouseArea {
                anchors.fill: parent
                onClicked:{
                    clickTimer.start();
                    var formatedDate = Qt.formatDateTime(item.detail(Detail.EventTime).startDateTime, "yyyy-MM-ddTHH:mm:ss");
                    Qt.openUrlExternally("calendar:///startdate="+formatedDate)
                    //the eventId does not work
                    //Qt.openUrlExternally("calendar:///eventId="+item.itemId)
                }
                onDoubleClicked: {clickTimer.stop(); updateModel();}
            }
            // Timer to delay the single-click action
            Timer {
                id: clickTimer
                interval: 250  // Adjust delay (in milliseconds) as needed
                repeat: false
                onTriggered: {
                    // Single-click action only happens after the timer completes
                    Qt.openUrlExternally("application:///calendar.ubports_calendar.desktop")
                }
            }
        }
    }

    // Same format as the centred messages of the other pages: no calendar
    // selected, or no event in the period shown.
    EmptyStateMessage {
        visible: calendarPageModel.count === 0
        text: launchermodular.settings.selectedCalendarPageIds.length === 0
              ? i18n.tr("No calendar selected. Open the settings to choose the calendars to show.")
              : i18n.tr("No event in the next days.")
    }
}
