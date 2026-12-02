import QtQuick 2.12
import Lomiri.Components 1.3
import "../../components"

// List of the Kodi instances configured for a page. Reuses the row style of
// the Nextcloud calendar accounts list (settings of the calendar page):
// rounded card, translucent surface, the selected row tinted orange. The
// instance name is the orange title, the host:port its grey sub-line, and
// the row actions (settings, delete) sit at its right.
Column {
    id: instanceList

    width: parent ? parent.width : 0
    spacing: units.gu(1)

    // Array of { id, name, host, port, https, user, password }. Assign a
    // fresh array to rebind (QML arrays do not notify on in-place edits).
    property var instances: []
    // Id of the instance the controls act on, "" when none.
    property string activeId: ""
    // Placeholder of the name line for instances without a name.
    property string unnamedLabel: ""

    signal activated(string instanceId)
    signal editRequested(string instanceId)
    signal removeRequested(string instanceId)

    Repeater {
        model: instanceList.instances

        delegate: Rectangle {
            width: instanceList.width
            height: units.gu(9)
            radius: units.gu(0.6)
            // Orange row surface, like the highlighted lines of the Nextcloud
            // calendar settings; the instance the controls act on is tinted
            // stronger and outlined.
            color: modelData.id === instanceList.activeId ? "#40E95420" : "#26E95420"
            border.color: modelData.id === instanceList.activeId ? "#E95420" : "#33E95420"
            border.width: units.dp(1)
            // Keyboard: Enter on the row connects and opens the controls,
            // exactly like a click on it.
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: (modelData.name.length > 0 ? modelData.name
                                                        : instanceList.unnamedLabel)
                             + " " + modelData.host + ":" + modelData.port
            Keys.onReturnPressed: instanceList.activated(modelData.id)
            Keys.onSpacePressed: instanceList.activated(modelData.id)

            FocusFrame {
                target: parent
            }

            Row {
                id: rowActions
                anchors {
                    right: parent.right
                    rightMargin: units.gu(1)
                    verticalCenter: parent.verticalCenter
                }
                spacing: units.gu(0.5)

                // gu(6) squares: touch targets, the icon inside stays gu(2.5).
                Rectangle {
                    width: units.gu(6)
                    height: units.gu(6)
                    color: "transparent"
                    activeFocusOnTab: true

                    Icon {
                        anchors.centerIn: parent
                        width: units.gu(2.5)
                        height: width
                        name: "system-settings-symbolic"
                        color: launchermodular.settings.textColor
                        Accessible.name: i18n.tr("Edit")
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: instanceList.editRequested(modelData.id)
                    }
                    Keys.onReturnPressed: instanceList.editRequested(modelData.id)
                    Keys.onSpacePressed: instanceList.editRequested(modelData.id)
                    FocusFrame {
                        target: parent
                        radiusGu: 0.4
                    }
                }

                Rectangle {
                    width: units.gu(6)
                    height: units.gu(6)
                    color: "transparent"
                    activeFocusOnTab: true

                    Icon {
                        anchors.centerIn: parent
                        width: units.gu(2.5)
                        height: width
                        name: "delete"
                        color: launchermodular.settings.textColor
                        Accessible.name: i18n.tr("Delete")
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: instanceList.removeRequested(modelData.id)
                    }
                    Keys.onReturnPressed: instanceList.removeRequested(modelData.id)
                    Keys.onSpacePressed: instanceList.removeRequested(modelData.id)
                    FocusFrame {
                        target: parent
                        radiusGu: 0.4
                    }
                }
            }

            Column {
                anchors {
                    left: parent.left
                    leftMargin: units.gu(2)
                    right: rowActions.left
                    rightMargin: units.gu(1)
                    verticalCenter: parent.verticalCenter
                }
                spacing: units.gu(0.3)

                Label {
                    width: parent.width
                    text: modelData.name.length > 0 ? modelData.name : instanceList.unnamedLabel
                    color: "#E95420"
                    font.pixelSize: units.gu(2)
                    font.bold: true
                    elide: Text.ElideRight
                }
                Label {
                    width: parent.width
                    text: modelData.host + ":" + modelData.port
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.6)
                    elide: Text.ElideRight
                }
            }

            // The remaining width of the row opens the controls of the
            // instance; the action squares above keep their own clicks.
            MouseArea {
                anchors {
                    left: parent.left
                    right: rowActions.left
                    top: parent.top
                    bottom: parent.bottom
                }
                onClicked: instanceList.activated(modelData.id)
            }
        }
    }
}
