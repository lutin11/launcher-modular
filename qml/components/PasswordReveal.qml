import QtQuick 2.12
import Lomiri.Components 1.3

// "Eye" button for a password field, placed inside the field. The field
// reserves room for it with rightPadding:
//
//     LauncherTextField {
//         rightPadding: units.gu(4)
//         echoMode: reveal.shown ? TextInput.Normal : TextInput.Password
//         PasswordReveal { id: reveal }
//     }
//
// Clicking the eye toggles `shown`; the field binds its echoMode to it so
// the password is displayed in clear text until the eye is clicked again.
// (Children of a Controls 2 TextField are inserted in its contentItem, so
// the padding cannot be set from here without fighting the style binding.)
//
// The glyph is a local SVG (qml/assets) rather than an icon-theme name: the
// themes shipped on the target (suru, Humanity, ubuntu-mobile) hold no
// eye/visibility symbolic icon, and an unverified icon name silently renders
// nothing (see the import rule in AGENTS.md). The white stroke matches the
// dark surface of LauncherTextField; on the light theme the whole field is
// addressed by the dark/light work (docs/LIGHT_DARK_WORK.md).
Item {
    id: reveal

    // Whether the password behind this eye is currently shown.
    property bool shown: false

    width: units.gu(2)
    height: width

    // Stuck to the right edge of the field it is a child of.
    anchors {
        right: parent.right
        rightMargin: units.gu(1)
        verticalCenter: parent.verticalCenter
    }

    Image {
        anchors.fill: parent
        source: reveal.shown ? "../assets/eye-off.svg" : "../assets/eye.svg"
        sourceSize.width: units.gu(4)
        fillMode: Image.PreserveAspectFit
    }

    MouseArea {
        anchors.fill: parent
        // Touch target larger than the glyph, without capturing the text.
        anchors.margins: -units.gu(1)
        onClicked: reveal.shown = !reveal.shown
    }
}
