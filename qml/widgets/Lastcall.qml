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
    id: widgetLastCall
    width: listColumn.width/2
    height: rectLastCallTitle.height + (listCall.count > 0 ? listCall.contentHeight : emptyLabel.height) + units.gu(1)

    property ListModel callList:  ListModel {}

    // How many calls the widget shows. The « Aujourd'hui » page reads it for the
    // bilan of the day (qml/pages/Today.qml); nothing here depends on it.
    readonly property int count: callList.count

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
        if (widgetLastCall.filling) {
            // A pass is already reading the daemon (the contact lookups block on
            // D-Bus, and a blocking call lets Qt deliver the signals waiting for
            // it — countChanged among them). Note the request and let the pass in
            // progress run it again when it is over: clearing the list from under
            // a running pass is what duplicated the rows.
            widgetLastCall.refillWanted = true
            return
        }
        widgetLastCall.filling = true
        widgetLastCall.refillWanted = false

        var numberOfVisibleItems = launchermodular.settings.numberOfCallWidget;
        var count = Math.min(historyCallModel.count, numberOfVisibleItems);

        // Build the rows first: the visible list is only touched by the
        // clear + append below, which no other pass can interrupt.
        var rows = [];
        for (let i = 0; i < count; i++) {
            var event = historyCallModel.get(i);
            let contactId = event.properties.participants[0].contactId;
            var contactFullName = fetchContactById(contactId);
            var participants = event.participants;
            var participantsString = participants.toString();

            rows.push({
                participants: participantsString,
                contactFullName: contactFullName,
                timestamp: event.timestamp
            });
        }

        callList.clear();
        for (let i = 0; i < rows.length; i++) {
            callList.append(rows[i]);
        }

        widgetLastCall.filling = false;
        if (widgetLastCall.refillWanted) {
            refresh();
        }
    }

    function updateListViewHeight() {
      // force view to refresh
    }

    /* Filling the list reads the address book over D-Bus, blocking, once per
     * displayed row. Started from Component.onCompleted it would keep the widget
     * "in a signal handler" for the whole duration of those calls: if its page is
     * destroyed meanwhile, Qt stops on
     * qFatal("Object ... destroyed while one of its QML signal handlers is in
     * progress"). Qt.callLater runs the fill after the object is created, drops
     * the call when the widget dies first, and merges repeated requests into one
     * pass. */
    function refresh() {
        Qt.callLater(updateFilteredModel)
    }

    property var updateFilteredModelFunction: refresh

    /* Re-entrancy guard of the pass, see updateFilteredModel(). */
    property bool filling: false
    property bool refillWanted: false

    Rectangle {
        id: call
        width: parent.width

        Rectangle{
            id: rectLastCallTitle
            height: units.gu(2.5)
            color: "transparent"
            Icon {
               id: iconLastCall
                width: units.gu(2)
                height: units.gu(2)
                name: "call-start"
                // Hidden: the theme may provide a colour icon whose own
                // colours would ignore the text colour below. The
                // ColorOverlay paints the shape in the same colour as the
                // other widget headers (same pattern as the bottom bar).
                visible: false
            }
            ColorOverlay {
                anchors.fill: iconLastCall
                source: iconLastCall
                color: launchermodular.settings.textColor
            }
            Label {
                id: titleLastCall
                anchors.left: iconLastCall.right
                anchors.leftMargin: units.gu(1)
                text: callList.count > 1 ? i18n.tr("Last Calls") : i18n.tr("Last Call")
                color: launchermodular.settings.textColor
            }
        }

        Component.onCompleted: {
            widgetLastCall.refresh();
        }

        // Watch for changes to the numberOfCallWidget parameter
        Connections {
            target: launchermodular.settings
            onNumberOfCallWidgetChanged: {
                widgetLastCall.updateFilteredModelFunction();
            }
        }

        HistoryThreadModel {
            id: historyCallModel
            filter: HistoryFilter {}
            type: HistoryThreadModel.EventTypeVoice
            sort: HistorySort {
                sortField: "lastEventTimestamp"
                sortOrder: HistorySort.DescendingOrder
            }
            // The list follows the daemon instead of waiting for a manual
            // refresh: HistoryThreadModel answers when the service replies, and
            // countChanged is the only signal it gives. refresh() merges the
            // requests, so a burst of rows fills the list once.
            onCountChanged: widgetLastCall.refresh()
        }

        ListView {
            id: listCall
            anchors.top: rectLastCallTitle.bottom
            height: contentHeight
            model: callList
            width:parent.width
            interactive: false
            spacing: 0
            clip: true

            delegate: Item {
                id: listCallItel
                width: ListView.view.width
                height: visibleContent.height+units.gu(2)
                MouseArea {
                    id: itemMouseArea
                    anchors.fill: parent
                    onClicked: {
                        if ("default" == launchermodular.settings.widgetCallClick){Qt.openUrlExternally("application:///dialer-app.desktop");}
                        if ("dial" == launchermodular.settings.widgetCallClick){Qt.openUrlExternally("tel:///"+participants);}
                    }
                    onPressAndHold: pageStack.push(Qt.resolvedUrl("lastcall/Settings.qml"))
                }
                Column {
                    id: visibleContent
                    width: parent.width
                    spacing: 0

                    Text {
                        text: contactFullName.length > 0 ? contactFullName : participants;
                        color: launchermodular.settings.textColor;
                        font.pixelSize: units.gu(1.2);
                    }
                    Text {
                        text: timestamp.toLocaleString(Qt.locale(), Locale.ShortFormat);
                        color: "#AEA79F";
                        font.pixelSize: units.gu(1);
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
            anchors.top: rectLastCallTitle.bottom
            visible: listCall.count == 0
            height: units.gu(3)
            text: i18n.tr("No recent calls")
            color: launchermodular.settings.textColor
        }
    }
}
