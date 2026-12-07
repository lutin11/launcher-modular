import QtQuick 2.12
import Lomiri.Components 1.3

// Section title, optional explanation and a group of settings rows.
Column {
    id: section

    property string title: ""
    property string description: ""
    default property alias content: sectionContent.data

    width: parent ? parent.width : 0
    spacing: units.gu(1.5)

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        text: section.title
        visible: text.length > 0
        // Follows the page ink (the backdrop is the launcher background,
        // light or dark), as on Home.
        color: launchermodular.backgroundTextColor
        font.pixelSize: units.gu(2.2)
        font.bold: true
        wrapMode: Text.WordWrap
    }

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        text: section.description
        visible: text.length > 0
        color: {
            var ink = launchermodular.backgroundTextColor
            Qt.rgba(ink.r, ink.g, ink.b, 0.65)
        }
        font.pixelSize: units.gu(1.4)
        wrapMode: Text.WordWrap
    }

    Column {
        id: sectionContent
        width: parent.width
        spacing: units.gu(1.5)
    }
}
