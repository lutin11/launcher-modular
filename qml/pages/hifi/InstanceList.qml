import QtQuick 2.12
import Lomiri.Components 1.3
import "../../components"

// One row per Hi-Fi device of the page, before any control is opened: the name
// the user chose, its address, and what the device was doing the last time the
// page saw it. A device nobody can reach keeps its row and says so — losing the
// entry would lose the only place where the wrong address can be corrected.
Column {
    id: instanceList

    width: parent ? parent.width : 0
    spacing: units.gu(1)

    // Array of { id, name, host, password }. Assign a fresh array to rebind:
    // a QML array does not notify on in-place edits.
    property var instances: []
    // Id of the device the controls act on, "" when none.
    property string activeId: ""
    // Word used for a device the user did not name ("Radio 192.168.1.13").
    property string unnamedLabel: ""
    // Last known state per device id, as one short sentence already translated
    // (« DAB+ · France Inter », « Unreachable »). A plain object: the page
    // replaces the whole map when a reading changes, it never edits a key.
    property var stateOf: ({})

    signal activated(string instanceId)
    signal editRequested(string instanceId)
    signal removeRequested(string instanceId)

    Repeater {
        model: instanceList.instances

        delegate: Rectangle {
            width: instanceList.width
            height: units.gu(9)
            radius: units.gu(0.6)
            color: modelData.id === instanceList.activeId ? "#40E95420" : "#26E95420"
            border.color: modelData.id === instanceList.activeId ? "#E95420" : "#33E95420"
            border.width: units.dp(1)
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: (modelData.name.length > 0 ? modelData.name
                                                        : instanceList.unnamedLabel)
                             + " " + modelData.host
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
                    text: modelData.name.length > 0 ? modelData.name
                                                    : instanceList.unnamedLabel + " " + modelData.host
                    color: "#E95420"
                    font.pixelSize: units.gu(2)
                    font.bold: true
                    elide: Text.ElideRight
                }
                Label {
                    width: parent.width
                    // The address first, then what the device was doing: on the
                    // second launch of the evening that sentence is the whole
                    // answer to « is it still on the station I left? ».
                    text: {
                        var known = instanceList.stateOf[modelData.id]
                        return known && known.length > 0
                               ? modelData.host + " · " + known
                               : modelData.host
                    }
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.6)
                    elide: Text.ElideRight
                }
            }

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
