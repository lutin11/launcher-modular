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
        color: "#FFFFFF"
        font.pixelSize: units.gu(2.2)
        font.bold: true
        wrapMode: Text.WordWrap
    }

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        text: section.description
        visible: text.length > 0
        color: "#AEA79F"
        font.pixelSize: units.gu(1.4)
        wrapMode: Text.WordWrap
    }

    Column {
        id: sectionContent
        width: parent.width
        spacing: units.gu(1.5)
    }
}
