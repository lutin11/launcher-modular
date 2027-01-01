import QtQuick 2.12
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import QtOrganizer 5.0
import Platform 1.0

// List of the phone calendars for the « Aujourd'hui » page settings. Loaded
// behind a Loader so a target without QtOrganizer never imports this file.
// Same rule as the Event widget: an empty todayCalendarIds means all calendars.
Column {
    id: phoneCalendars

    width: parent ? parent.width : 0
    spacing: units.gu(1)

    // Same page ink as the settings page hosting this list.
    readonly property color appearanceInkDim: Qt.rgba(
        launchermodular.backgroundTextColor.r,
        launchermodular.backgroundTextColor.g,
        launchermodular.backgroundTextColor.b, 0.72)

    OrganizerModel {
        id: calendarsModel
        manager: Platform.preferredOrganizerManager.length > 0
                 ? Platform.preferredOrganizerManager : "eds"
        autoUpdate: true
    }

    function allCalendarIds() {
        var ids = []
        for (var index = 0; index < calendarsModel.collections.length; index++)
            ids.push(calendarsModel.collections[index].collectionId)
        return ids
    }

    function isCalendarSelected(collectionId) {
        var current = launchermodular.settings.todayCalendarIds
        return !current || current.length === 0 || current.indexOf(collectionId) !== -1
    }

    function toggleCalendarSelection(collectionId, checked) {
        var allIds = allCalendarIds()
        var current = launchermodular.settings.todayCalendarIds
        var ids = []
        if (current && current.length > 0) {
            for (var currentIndex = 0; currentIndex < current.length; currentIndex++) {
                if (allIds.indexOf(current[currentIndex]) !== -1)
                    ids.push(current[currentIndex])
            }
        } else {
            ids = allIds.slice()
        }

        var index = ids.indexOf(collectionId)
        if (checked && index === -1)
            ids.push(collectionId)
        else if (!checked && index !== -1)
            ids.splice(index, 1)

        launchermodular.settings.todayCalendarIds =
                (ids.length === allIds.length) ? [] : ids
    }

    Label {
        visible: calendarsModel.collections.length === 0
        width: parent.width
        wrapMode: Text.WordWrap
        color: appearanceInkDim
        font.pixelSize: units.gu(1.3)
        text: i18n.tr("No calendar on this phone")
    }

    Repeater {
        model: calendarsModel.collections

        delegate: CheckBox {
            width: phoneCalendars.width
            text: modelData.name
            checked: phoneCalendars.isCalendarSelected(modelData.collectionId)
            /*
             * The guard is what keeps this list alive. `onCheckedChanged` also
             * fires when the binding above re-evaluates, and the phone model
             * re-reads its own collections (`autoUpdate`), which recreates these
             * delegates: an unguarded write to `todayCalendarIds` invalidates the
             * very binding that reads it. Measured on the device on 30 December:
             * "QML CheckBox: Binding loop detected for property checked" about
             * thirteen times a second while this list was on the screen, the
             * render thread at 45% CPU and the page unresponsive. Only a change
             * that disagrees with the setting may write, which is a user click and
             * nothing else (the same guard as qml/pages/tvguide/Settings.qml,
             * docs/SETTINGS_UI.md, KNOWN_ISSUES §2.37).
             */
            onCheckedChanged: {
                if (checked !== phoneCalendars.isCalendarSelected(modelData.collectionId))
                    phoneCalendars.toggleCalendarSelection(modelData.collectionId, checked)
            }
        }
    }
}
