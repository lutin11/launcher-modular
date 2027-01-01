import QtQuick 2.12
import QtGraphicalEffects 1.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import "../components"
import Qt.labs.settings 1.0
import Lomiri.History 0.1
import Lomiri.Contacts 0.1
import ContactHelper 1.0
import "../pages/today/TodayRules.js" as TodayRules

Item {
    id: widgetLastMessage
    width: listColumn.width/2
    height: message.height + (listMessage.count > 0 ? listMessage.contentHeight : emptyLabel.height) + units.gu(1)
        
    property ListModel messageList:  ListModel {}

    // How many messages the widget shows, read the same way as the calls
    // (qml/pages/Today.qml, the bilan of the day).
    readonly property int count: messageList.count

    // Injected by the « Aujourd'hui » page like in Lastcall.qml: when
    // dayScoped is true the list holds only the messages of the chosen local
    // day. The home widget keeps its recent history untouched.
    property bool dayScoped: false
    property int dayOffset: 0
    property var clockTick: Date.now()
    onVisibleChanged: if (visible) clockTick = Date.now()
    onDayOffsetChanged: refresh()
    onDayScopedChanged: refresh()
    onClockTickChanged: refresh()

    readonly property var dayRange: TodayRules.historyDayRange(clockTick, dayOffset)
    onDayRangeChanged: refresh()

    ContactHelper {
        id: contactHelper
    }

    function fetchContactById(contactId) {
        var contactFullName = "";
        if (contactId) {
            let contact = contactHelper.getContactById(contactId);
            if (contact) {
                if (contact["firstName"]) {
                contactFullName  += contact["firstName"];
                }
                if (contact["lastName"]) {
                    contactFullName += " " + contact["lastName"];
                }
            }
        }
        return contactFullName;
    }

    function updateFilteredModel() {
        if (widgetLastMessage.filling) {
            // A pass is already reading the daemon: note the request and let that
            // pass do it once it is over, instead of clearing the list from under
            // it (that is what duplicated the rows).
            widgetLastMessage.refillWanted = true
            return
        }
        widgetLastMessage.filling = true
        widgetLastMessage.refillWanted = false

        var numberOfVisibleItems = launchermodular.settings.numberOfMessageWidget;

        // Build the rows first: the only touch on the visible list is the
        // clear + append below, which no other pass can interrupt.
        var rows = [];
        var visibleItemCount = 0; // Keep track of added items

        if (widgetLastMessage.dayScoped) {
            // A text event names its thread but carries no participant
            // details; the thread model (already read by the home page) gives
            // the contact name and the participant list the widget shows.
            for (let i = 0; i < dayMessageEvents.count
                    && visibleItemCount < numberOfVisibleItems; i++) {
                var dayEvent = dayMessageEvents.get(i);
                if (launchermodular.settings.widgetMessageFilterOnReceivedMessages
                        && dayEvent.senderId === "self")
                    continue;
                var dayProps = dayEvent.properties || {};
                // Measured 30 December 2026 in both demo containers: an SMS
                // event carries its text, its sender and its threadId, but no
                // participants — the contact id only comes from the thread.
                var thread = findMessageThread(dayEvent.threadId
                                               || dayProps.threadId || "");
                var dayParticipants = thread && thread.participants
                        ? thread.participants
                        : (dayEvent.senderId && dayEvent.senderId !== "self"
                           ? [String(dayEvent.senderId).replace(/^tel:/, "")] : []);
                var dayContactId = "";
                if (thread && thread.properties && thread.properties.participants
                        && thread.properties.participants[0])
                    dayContactId = thread.properties.participants[0].contactId || "";
                rows.push({
                    participants: dayParticipants.toString(),
                    contactFullName: fetchContactById(dayContactId),
                    timestamp: dayEvent.timestamp,
                    eventTextMessage: dayEvent.textMessage
                });
                visibleItemCount++;
            }
        } else {
            for (let i = 0; i < historyMessageModel.count && visibleItemCount < numberOfVisibleItems; i++) {
                var event = historyMessageModel.get(i);

                // Skip events where senderId is "self"
                if (launchermodular.settings.widgetMessageFilterOnReceivedMessages && event.eventSenderId === "self") {
                    continue;
                }

                var participants = event.participants;

                // Fetch contactId and full name
                let contactId = event.properties.participants[0] ? event.properties.participants[0].contactId : ""; // Use optional chaining to avoid errors
                var contactFullName = fetchContactById(contactId);
                var participantsString = participants.toString();

                // Collect the filtered event
                rows.push({
                    participants: participantsString,
                    contactFullName: contactFullName,
                    timestamp: event.timestamp,
                    eventTextMessage: event.eventTextMessage
                });

                visibleItemCount++;
            }
        }

        messageList.clear();
        for (let i = 0; i < rows.length; i++) {
            messageList.append(rows[i]);
        }

        widgetLastMessage.filling = false;
        if (widgetLastMessage.refillWanted) {
            refresh();
        }
    }

    function updateListViewHeight() {
      // force view to refresh
    }

    // The thread that owns a message event, for its participant/contact data.
    // Null until the thread model has answered; the next countChanged
    // refreshes the rows with the names.
    function findMessageThread(threadId) {
        if (!threadId)
            return null;
        for (var index = 0; index < historyMessageModel.count; index++) {
            var thread = historyMessageModel.get(index);
            if (thread && thread.threadId === threadId)
                return thread;
        }
        return null;
    }

    /* Same reason as in Lastcall.qml: the fill blocks on the address book, so it
     * must not run inside a signal handler of this widget. Qt.callLater also
     * merges the requests coming from the settings and from the model. */
    function refresh() {
        Qt.callLater(updateFilteredModel)
    }

    property var updateFilteredModelFunction: refresh

    /* See Lastcall.qml: the blocking contact lookups let Qt deliver other signals
     * while this runs, countChanged among them, so one pass may start while
     * another is still filling the list. */
    property bool filling: false
    property bool refillWanted: false

    Rectangle {
        id: message
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width

        Rectangle {
            id: rectLastMessageTitle
            height: units.gu(2.5)
            color: "transparent"
            Icon {
                id: iconLastMessage
                width: units.gu(2)
                height: units.gu(2)
                name: "message"
                // Hidden: the theme may provide a colour icon whose own
                // colours would ignore the text colour below. The
                // ColorOverlay paints the shape in the same colour as the
                // other widget headers (same pattern as the bottom bar).
                visible: false
            }
            ColorOverlay {
                anchors.fill: iconLastMessage
                source: iconLastMessage
                color: launchermodular.settings.textColor
            }
            Label {
                id: titleLastMessage
                anchors.left: iconLastMessage.right
                anchors.leftMargin: units.gu(1)
                text: listMessage.count > 1 ? i18n.tr("Last Messages") : i18n.tr("Last Message")
                color: launchermodular.settings.textColor
            }
        }

        Component.onCompleted: {
            widgetLastMessage.refresh();
        }

        // Watch for changes to the parameters
        Connections {
            target: launchermodular.settings
            onNumberOfMessageWidgetChanged: {
                widgetLastMessage.updateFilteredModelFunction();
            }
            onWidgetMessageSummaryChanged: {
                widgetLastMessage.updateFilteredModelFunction();
            }
            onWidgetMessageFilterOnReceivedMessagesChanged: {
                widgetLastMessage.updateFilteredModelFunction();
            }
        }

        HistoryThreadModel {
            id: historyMessageModel
            filter: HistoryFilter {}
            sort: HistorySort {
                sortField: "lastEventTimestamp"
                sortOrder: HistorySort.DescendingOrder
            }
            // See Lastcall.qml: the list follows the daemon instead of waiting
            // for a manual refresh.
            onCountChanged: widgetLastMessage.refresh()
        }

        // Day-scoped messages of the « Aujourd'hui » page: the events of the
        // chosen local day, not the last event of each thread (a conversation
        // active on another day must neither replace nor hide that day).
        HistoryEventModel {
            id: dayMessageEvents
            type: HistoryEventModel.EventTypeText
            filter: HistoryIntersectionFilter {
                filters: [
                    // Empty while the widget is not day scoped (see
                    // Lastcall.qml: "timestamp" < "" matches no row).
                    HistoryFilter {
                        filterProperty: "timestamp"
                        filterValue: widgetLastMessage.dayScoped
                                     ? widgetLastMessage.dayRange.start : ""
                        matchFlags: HistoryFilter.MatchGreaterOrEquals
                    },
                    HistoryFilter {
                        filterProperty: "timestamp"
                        filterValue: widgetLastMessage.dayScoped
                                     ? widgetLastMessage.dayRange.end : ""
                        matchFlags: HistoryFilter.MatchLess
                    }
                ]
            }
            sort: HistorySort {
                sortField: "timestamp"
                sortOrder: HistorySort.DescendingOrder
            }
            // Only the day-scoped list reads these rows (see Lastcall.qml).
            onCountChanged: if (widgetLastMessage.dayScoped)
                                widgetLastMessage.refresh()
        }

        ListView {
            id: listMessage
            anchors.top: rectLastMessageTitle.bottom
            height: contentHeight
            model: messageList
            width: parent.width
            interactive: false
            spacing: 0
            clip: true

            delegate: Item {
                id: listMessageItem
                width: parent ? parent.width : 0
                height: units.gu(3)

                MouseArea {
                    id: itemMouseArea
                    anchors.fill: parent
                    onClicked: {
                        if ("default" == launchermodular.settings.widgetMessageClick) {
                            Qt.openUrlExternally("application:///messaging-app.desktop");
                        }
                        if ("message" == launchermodular.settings.widgetMessageClick) {
                            Qt.openUrlExternally("message:///" + participants);
                        }
                    }
                    onPressAndHold: pageStack.push(Qt.resolvedUrl("lastmessage/Settings.qml"))
                }
                Column {
                    id: visibleContent
                    width: parent.width
                    spacing: 0

                    Text {
                        text: contactFullName.length > 0 ? contactFullName : participants
                        color: launchermodular.settings.textColor
                        font.pixelSize: units.gu(1.2)
                    }
                    Text {
                        // Same guard as qml/widgets/Lastcall.qml: a stored message
                        // without a timestamp must not raise on the delegate.
                        text: timestamp
                                ? timestamp.toLocaleString(Qt.locale(), Locale.ShortFormat)
                                : ""
                        color: "#AEA79F"
                        font.pixelSize: units.gu(1)
                    }
                    Text {
                        text: eventTextMessage
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        width: message.width
                        color: launchermodular.settings.textColor
                        font.pixelSize: units.gu(1.1)
                        visible: launchermodular.settings.widgetMessageSummary
                    }
                }
                Component.onCompleted: {
                    if (visibleContent.height+units.gu(3) !== units.gu(3)) {
                        height = visibleContent.height+units.gu(3);
                    }
                }
            }

            onCountChanged: {
                updateListViewHeight();  // Update height manually when count changes
            }
        }

        Label {
            id: emptyLabel
            fontSize: "small"
            anchors.top: rectLastMessageTitle.bottom
            visible: listMessage.count == 0
            height: units.gu(3)
            text: widgetLastMessage.dayScoped
                  ? i18n.tr("No messages on this day")
                  : i18n.tr("No recent messages")
            color: launchermodular.settings.textColor
        }
    }
}