import QtQuick 2.12
import Lomiri.Components 1.3
import "../../components"

// One key of the Kodi remote: the rectangle behind the navigation pad, the
// Home/Back line and the playback row (qml/pages/Kodi.qml). Three rows, one
// shape, so a key looks and behaves the same wherever it sits.
//
// The mute button of the page is deliberately not one of these: its background and
// border change with the mute state, which is not the shape of a pad key.
//
// A key does one thing, chosen in this order: send an `Input.*` command
// (`method`), jump inside what is playing (`seek`, one of the step names of
// Player.Seek), or run an action of `Input.ExecuteAction` (`action`). A key with
// none of the three — the empty cells that hold the pad's shape — draws nothing
// and takes no press.
//
// `handler` is the page, and `textColor` is the colour of the theme: a .qml file
// has its own context, so the ids of the file that instantiates it (`kodi`,
// `launchermodular`) are not visible here. Passing them in is how the other
// components of this directory do it (see kodi/InstanceList.qml).
Rectangle {
    id: key

    property string method: ""
    property string action: ""
    property string seek: ""
    property string icon: ""
    property string label: ""
    property string keyName: ""
    property bool empty: false
    property var handler: null
    property color textColor: "#FFFFFF"

    radius: units.gu(0.6)
    color: empty ? "transparent" : "#1A1A1A"
    border.width: empty ? 0 : units.dp(1)
    border.color: "#33FFFFFF"

    readonly property bool tappable: method.length > 0 || action.length > 0
                                     || seek.length > 0

    function tap() {
        if (!handler)
            return
        if (method.length > 0)
            handler.send(method, {})
        else if (seek.length > 0)
            handler.seek(seek)
        else if (action.length > 0)
            handler.action(action)
    }

    Icon {
        anchors.centerIn: parent
        visible: key.icon.length > 0
        width: units.gu(2.5)
        height: width
        name: key.icon
        color: key.textColor
    }

    Label {
        anchors.centerIn: parent
        visible: key.label.length > 0
        text: key.label
        color: key.textColor
        font.bold: true
        // A lone « < » at the default size reads as a speck; the glyphs and
        // « OK » share one size so a row looks like one row.
        font.pixelSize: units.gu(1.8)
    }

    MouseArea {
        anchors.fill: parent
        enabled: key.tappable
        onClicked: key.tap()
    }

    // Keyboard: Enter or Space does what a tap does. The two side arrows are
    // accepted only by the key carrying the matching Input.*, so a hardware
    // keyboard steers Kodi instead of turning the launcher's pages (same rule as
    // the volume slider of the page).
    activeFocusOnTab: !key.empty
    Accessible.role: Accessible.Button
    Accessible.name: key.keyName.length > 0 ? key.keyName
                   : key.label.length > 0 ? key.label
                                          : key.method
    Keys.onReturnPressed: key.tap()
    Keys.onSpacePressed: key.tap()
    Keys.onLeftPressed: {
        if (key.method === "Input.Left") {
            key.tap()
            event.accepted = true
        }
    }
    Keys.onRightPressed: {
        if (key.method === "Input.Right") {
            key.tap()
            event.accepted = true
        }
    }

    FocusFrame {
        // `key` and not `parent` : inside this file, parent is the Row or the Grid
        // that instantiates the key. A ring anchored to that would follow the whole
        // row and never show (the row never takes focus) — the keyboard focus would
        // silently lose its outline, which only a capture with Tab pressed shows.
        target: key
        radiusGu: 0.6
    }
}
