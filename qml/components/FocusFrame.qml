import QtQuick 2.12
import Lomiri.Components 1.3

// Visible focus ring for keyboard navigation (audit: navigation clavier).
// Drop it as a sibling with `target: <focusable item>`; it draws an orange
// outline while that item has keyboard focus. Items already drawing their own
// focus border (LauncherTextField/LauncherTextArea) do not need it.
Rectangle {
    id: frame

    property Item target
    property real radiusGu: 0.6

    anchors.fill: target
    color: "transparent"
    radius: units.gu(radiusGu)
    border.width: units.gu(0.25)
    border.color: "#FF8C4A"
    visible: target !== null && target.activeFocus
    z: 20
}
