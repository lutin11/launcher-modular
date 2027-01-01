import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3
import Platform 1.0
import "../components"

Item {
    id: widgetEvent
    width: listColumn.width/2
    height: event.height+emptyLabel.height

    // The agenda itself (accounts, window, merge, subscription) lives in the
    // feed: the « Aujourd'hui » page shows the same one, with its own settings
    // (qml/components/AgendaFeed.qml).
    AgendaFeed {
        id: feed
        calendarIds: launchermodular.settings.selectedCalendarIds
        days: launchermodular.settings.limiteDaysWidgetEvent
        maxItems: launchermodular.settings.limiteItemWidgetEvent
    }

    // A pull on the home page (Home.qml) and the double tap below ask for it.
    function updateModel() {
        feed.updateModel()
    }

    Rectangle {
        id: event
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width
        height: rectEvent.height+listEvent.height
        color: "transparent"

        Rectangle{
            id: rectEvent
            height: units.gu(2.5)
            color: "transparent"
            Icon {
               id: iconEvent
                width: units.gu(2)
                height: units.gu(2)
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter
                name: "event"
                color: launchermodular.settings.textColor
            }
            Label {
                id: titleEvent
                anchors.left: iconEvent.right
                anchors.leftMargin: units.gu(1)
                text: i18n.tr("Events")
                color: launchermodular.settings.textColor
            }
        }

        Label {
            id: emptyLabel
            fontSize: "small"
            anchors.top: rectEvent.bottom
            visible: listEvent.count === 0
            text: i18n.tr("No events")
            color: launchermodular.settings.textColor
        }

        ListView {
            id: listEvent
            anchors.top: rectEvent.bottom
            height: contentHeight
            model: feed.model
            interactive: false
            delegate: Row {
                spacing: units.gu(0.7)
                Text {
                    text: {
                        var current = new Date(model.start)
                        if (index !== 0) {
                            var previous = feed.model.get(index - 1)
                            if (previous && Qt.formatDateTime(current, "MMM d")
                                    === Qt.formatDateTime(new Date(previous.start), "MMM d"))
                                return ""
                        }
                        return Qt.formatDateTime(current, "MMM d")
                    }
                    horizontalAlignment: Text.AlignRight
                    width: units.gu(4)
                    color: launchermodular.settings.textColor
                    font.pixelSize: units.gu(1.2)
                }
                Rectangle {
                    height: parent.height
                    width: units.gu(0.1)
                    color: "#E95420"
                }

                Column {
                    Text {
                        text: model.label
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                        width: event.width - units.gu(4)
                        color: launchermodular.settings.textColor
                        font.pixelSize: units.gu(1.2)
                    }
                    Text {
                        text: (model.allDay ? i18n.tr("All day")
                                            : Qt.formatDateTime(new Date(model.start), "hh:mm"))
                              + (model.description ? " " + model.description : "")
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        width: event.width - units.gu(4)
                        color: "#AEA79F"
                        font.pixelSize: units.gu(1)
                    }
                }
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        onClicked:{clickTimer.start();}
        onPressAndHold: {
            // The settings page lists the system calendars: it is only useful
            // when a QtOrganizer provider is available.
            if (Platform.hasCalendarFeature)
                pageStack.push(Qt.resolvedUrl("event/Settings.qml"))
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
