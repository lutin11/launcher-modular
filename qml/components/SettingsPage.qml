import QtQuick 2.12
import Lomiri.Components 1.3

// Common frame for the page settings: dark background, scrollable content,
// section spacing and a back action. A page can override backHandler when it
// has to persist its fields before leaving.
Page {
    id: settingsPage

    property alias headerTitle: pageHeader.title
    property var backHandler: null
    default property alias content: contentColumn.data

    header: PageHeader {
        id: pageHeader
        leadingActionBar.actions: [
            Action {
                iconName: "back"
                text: i18n.tr("Back")
                onTriggered: {
                    if (typeof settingsPage.backHandler === "function")
                        settingsPage.backHandler()
                    else
                        pageStack.pop()
                }
            }
        ]
    }

    Rectangle {
        anchors.fill: parent
        color: "#111111"
        anchors.topMargin: units.gu(6)

        Flickable {
            id: settingsFlickable
            anchors.fill: parent
            contentWidth: width
            contentHeight: contentColumn.height + units.gu(4)
            flickableDirection: Flickable.VerticalFlick
            clip: true

            Column {
                id: contentColumn
                width: parent.width
                y: units.gu(2)
                spacing: units.gu(2)
            }
        }
    }
}
