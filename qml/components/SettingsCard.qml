import QtQuick 2.12
import Lomiri.Components 1.3

// Dark card used by the settings pages for a coherent grouping of fields.
Rectangle {
    id: card

    default property alias content: cardContent.data

    width: parent ? parent.width - units.gu(4) : 0
    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
    height: cardContent.height + units.gu(3)
    radius: units.gu(0.6)
    color: "#1A1A1A"
    border.width: 1
    border.color: "#33FFFFFF"

    Column {
        id: cardContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: units.gu(1.5)
        spacing: units.gu(1.2)
    }
}
