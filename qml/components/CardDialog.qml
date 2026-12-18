import QtQuick 2.12
import Lomiri.Components 1.3

// Modal card shown inside the page that declares it, instead of through
// PopupUtils. Anything opened in the window Overlay comes out rotated by
// 90° when the desktop window is taller than wide (QQuickOverlay reacts to
// contentOrientation while the page content does not, see the comment of
// bottomBarSettings in Main.qml). A card that is a child of its page follows
// the page geometry, on desktop as on the phone.
//
// Usage:
//   CardDialog {
//       id: exampleDialog
//       title: i18n.tr("Title")          // optional bold first line
//       text: i18n.tr("Body paragraph")  // optional second line
//       Label { ... }                    // any number of content items
//       buttons: Button { ... }          // one button, or buttons: [ ... ]
//   }
//   exampleDialog.open() / exampleDialog.close()
Item {
    id: cardDialog

    anchors.fill: parent
    visible: false
    // Above everything the page draws, grid delegates included.
    z: 1000

    property alias title: cardTitle.text
    property alias text: cardText.text
    default property alias content: cardContent.data
    property alias buttons: cardButtons.data
    /// Whether a tap on the dark area around the card closes the card.
    property bool closeOnDismiss: true

    function open() {
        visible = true
    }

    function close() {
        visible = false
    }

    // Width of the text zone: two gutters around the card, capped to a
    // comfortable reading width on wide windows.
    readonly property real contentWidth: Math.min(width - units.gu(8), units.gu(40))

    Rectangle {
        anchors.fill: parent
        color: "#99000000"

        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (cardDialog.closeOnDismiss)
                    cardDialog.close()
            }
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: cardDialog.contentWidth + units.gu(4)
        height: cardOuter.height + units.gu(4)
        radius: units.gu(1)
        color: Theme.palette.normal.background
        border.width: units.dp(1)
        // Qt.alpha is not a function on this engine and the theme has no
        // lightGrey (only the palette.normal.* family): a translucent white
        // hairline on the card background, on the dark theme as designed.
        border.color: Qt.rgba(1, 1, 1, 0.25)

        Column {
            id: cardOuter
            x: units.gu(2)
            anchors.top: parent.top
            anchors.topMargin: units.gu(2)
            width: cardDialog.contentWidth
            spacing: units.gu(1)

            Label {
                id: cardTitle
                width: parent.width
                visible: text.length > 0
                font.bold: true
                font.pixelSize: units.gu(2.2)
                color: Theme.palette.normal.backgroundText
                wrapMode: Text.WordWrap
            }

            Label {
                id: cardText
                width: parent.width
                visible: text.length > 0
                color: Theme.palette.normal.backgroundText
                wrapMode: Text.WordWrap
            }

            Column {
                id: cardContent
                width: parent.width
                spacing: units.gu(0.8)
            }

            Row {
                id: cardButtons
                width: parent.width
                spacing: units.gu(1)
            }
        }
    }
}
