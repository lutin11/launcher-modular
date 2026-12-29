import QtQuick 2.12
import QtGraphicalEffects 1.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import "../components"
import Qt.labs.settings 1.0
import Lomiri.History 0.1
import Lomiri.Contacts 0.1
import ContactHelper 1.0

Item {
    id: widgetLastMessage
    width: listColumn.width/2
    height: message.height + (listMessage.count > 0 ? listMessage.contentHeight : emptyLabel.height) + units.gu(1)
        
    property ListModel messageList:  ListModel {}

    // How many messages the widget shows, read the same way as the calls
    // (qml/pages/Today.qml, the bilan of the day).
    readonly property int count: messageList.count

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
                        text: timestamp.toLocaleString(Qt.locale(), Locale.ShortFormat)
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
            text: i18n.tr("No recent messages")
            color: launchermodular.settings.textColor
        }
    }
}