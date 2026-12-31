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
    id: widgetLastCall
    width: listColumn.width/2
    height: rectLastCallTitle.height + (listCall.count > 0 ? listCall.contentHeight : emptyLabel.height) + units.gu(1)

    property ListModel callList:  ListModel {}

    // How many calls the widget shows. The « Aujourd'hui » page reads it for the
    // bilan of the day (qml/pages/Today.qml); nothing here depends on it.
    readonly property int count: callList.count

    // The « Aujourd'hui » page sets dayScoped to true and injects its dayOffset
    // (0 today, -1 yesterday, 1 tomorrow): the list then holds only the calls
    // of that local day, read from the event model by timestamp. The home
    // widget leaves both untouched and keeps its recent history exactly as
    // before.
    property bool dayScoped: false
    property int dayOffset: 0

    // Today's bounds must be refreshed when the page is opened again, not
    // frozen at the widget's creation far from midnight.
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

        // Build the rows first: the visible list is only touched by the
        // clear + append below, which no other pass can interrupt.
        var rows = [];
        if (widgetLastCall.dayScoped) {
            var dayCount = Math.min(dayCallEvents.count, numberOfVisibleItems);
            for (let i = 0; i < dayCount; i++) {
                var callEvent = dayCallEvents.get(i);
                var callProps = callEvent.properties || {};
                var participantProps = callProps.participants
                        ? callProps.participants[0] : null;
                // A call event names its own thread (measured 30 December 2026
                // in both demo containers: the rows carry threadId, participants
                // and properties.participants[0].contactId).
                var callThread = findCallThread(callEvent.threadId
                                                || callProps.threadId || "");
                // The thread carries the participant list the home widget has
                // always shown (and the tel link the delegate builds); the
                // event carries the contact id and the same participant object
                // shape. Fall back to the event if the thread is not there.
                var participantSource = callThread && callThread.participants
                        ? callThread.participants : callEvent.participants;
                // Threads list their participants as bare numbers (measured:
                // ["442079460012"]), events name them "tel:+44..." — and the
                // delegate builds "tel:///" + participants. Normalise the event
                // fallback to the shape the delegate has always received.
                var participantString = participantSource
                        ? String(participantSource).replace(/tel:/g, "") : "";
                var contactId = participantProps ? participantProps.contactId : "";
                if (!contactId && callThread && callThread.properties
                        && callThread.properties.participants
                        && callThread.properties.participants[0])
                    contactId = callThread.properties.participants[0].contactId || "";
                rows.push({
                    participants: participantString,
                    contactFullName: fetchContactById(contactId),
                    timestamp: callEvent.timestamp
                });
            }
        } else {
            var count = Math.min(historyCallModel.count, numberOfVisibleItems);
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

    // A call event names its thread; the thread model still carries the
    // participant list and contact details the widget shows. Return null while
    // it has not answered yet.
    function findCallThread(threadId) {
        if (!threadId)
            return null;
        for (var index = 0; index < historyCallModel.count; index++) {
            var thread = historyCallModel.get(index);
            if (thread && thread.threadId === threadId)
                return thread;
        }
        return null;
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

        // Day-scoped calls of the « Aujourd'hui » page. A thread only knows its
        // last event: filtering threads by lastEventTimestamp would drop a
        // contact who called on the chosen day and again later, so the day is
        // applied to the events themselves. The thread model above stays as
        // the source of participant names and contact ids.
        HistoryEventModel {
            id: dayCallEvents
            type: HistoryEventModel.EventTypeVoice
            filter: HistoryIntersectionFilter {
                filters: [
                    // A bound that matches nothing while the widget is not day
                    // scoped ("timestamp" < "" is false for every row, measured
                    // 30 December 2026): the home page then asks the daemon for
                    // an empty set instead of a day nobody reads.
                    HistoryFilter {
                        filterProperty: "timestamp"
                        filterValue: widgetLastCall.dayScoped
                                     ? widgetLastCall.dayRange.start : ""
                        matchFlags: HistoryFilter.MatchGreaterOrEquals
                    },
                    HistoryFilter {
                        filterProperty: "timestamp"
                        filterValue: widgetLastCall.dayScoped
                                     ? widgetLastCall.dayRange.end : ""
                        matchFlags: HistoryFilter.MatchLess
                    }
                ]
            }
            sort: HistorySort {
                sortField: "timestamp"
                sortOrder: HistorySort.DescendingOrder
            }
            // Only the day-scoped list reads these rows: the home widget must
            // not run a fill pass (with its blocking contact lookups) for a
            // model it never shows.
            onCountChanged: if (widgetLastCall.dayScoped)
                                widgetLastCall.refresh()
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
                        // A real call row can carry no timestamp: measured on the
                        // maintainer's phone on 2026-12-30 (« Cannot call method
                        // 'toLocaleString' of undefined », once, that session being
                        // otherwise clean). A call whose caller is known still
                        // belongs to the list; it simply has no time to show.
                        text: timestamp
                                ? timestamp.toLocaleString(Qt.locale(), Locale.ShortFormat)
                                : ""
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
            text: widgetLastCall.dayScoped
                  ? i18n.tr("No calls on this day")
                  : i18n.tr("No recent calls")
            color: launchermodular.settings.textColor
        }
    }
}
