import QtQuick 2.12
import Lomiri.Components 1.3
import QtQuick.Controls 2.2
import "todo"
import Qt.labs.settings 1.0
import "../components"

Item {
    id: todoPage
    anchors.fill: parent
    anchors {
        rightMargin: units.gu(2)
        leftMargin: units.gu(2)
        // Shared header: the field sits right below it, at the same height as
        // the search fields of the other pages.
        topMargin: launchermodular.pageHeaderHeight
    }

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("Tasks")

    // The delete Action must live outside the delegate, like the ListItemActions
    // container it belongs to: the Lomiri popover (context menu / swipe) keeps a
    // raw pointer to it and would dereference freed memory when a deletion
    // destroys the delegate (same crash as the favorites list, see
    // qml/pages/home/Settings.qml).
    Action {
        id: actionDelete
        text: i18n.tr("Delete")
        iconName: "edit-delete"
        // UCAction::trigger() emits triggered(value) with the row index the
        // action was triggered from; the popover stays clickable for a moment
        // while it hides, so a second trigger would remove the neighbour
        // shifted into the same index and is ignored (see the same guard in
        // qml/pages/home/Settings.qml).
        property real lastTriggerMs: 0
        onTriggered: {
            var now = Date.now()
            var target = -1
            if (now - lastTriggerMs >= 600
                    && typeof value === "number" && value >= 0
                    && value < TodoModel.itemModel.count) {
                target = value
            }
            if (target >= 0) {
                lastTriggerMs = now
                TodoModel.remove(target)
            } else {
                console.warn("delete task: no valid row index, ignored")
            }
        }
    }

    ListView{
        id:todoList
        anchors.fill: parent

        header:Rectangle {
            id: todo
            height: launchermodular.entryBarHeight
            width: parent.width
            color: "transparent"

            anchors {
                left: parent.left
                right: parent.right
            }

            // Translucent wash of the page background, behind the content (see
            // the entryBar* properties in Main.qml): opacity on this container
            // would dim the icon and the text as well.
            Rectangle {
                id: colortodo
                color: launchermodular.settings.backgroundColor
                radius: launchermodular.entryBarRadius
                opacity: launchermodular.entryBarWashOpacity
                anchors.fill: parent
            }
            Icon {
                id: iconNote
                anchors {
                    left: todo.left
                    rightMargin: units.gu(1)
                    leftMargin: units.gu(1)
                }
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height*0.5
                width: height
                name: "note"

                MouseArea {
                    anchors.fill: parent
                    onClicked:{
                        if(todoField.text.length > 0){
                           todoField.text = ""
                           todoField.focus = false
                        }
                    }
                }
            }

            LauncherTextField {
                id: todoField
                focus: false
                anchors {
                    left: iconNote.right
                    right: parent.right
                }
                height: todo.height
                color: launchermodular.settings.textColor
                // Same text size as the search fields (Home).
                font.pixelSize: launchermodular.entryBarFontSize
                background: Rectangle {
                    height: parent.height
                    color: "transparent"
                }
                placeholderText: ""
                // Custom placeholder
                Text {
                    anchors.fill: parent
                    anchors.leftMargin: units.gu(2)
                    anchors.rightMargin: units.gu(1)
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    color: launchermodular.entryBarPlaceholderColor
                    text: i18n.tr("New todo")
                    visible: todoField.text.length == 0
                    font.pixelSize: launchermodular.entryBarFontSize
                }
                inputMethodHints: Qt.ImhNoPredictiveText
                // accepted() is emitted by the field itself for Return/Enter,
                // including when the field consumes the key event.
                onAccepted: {
                    TodoModel.save(todoField.text)
                    todoField.text = ""
                }
                maximumLength: 25
            }
        }

        model:TodoModel.itemModel
        delegate:ListItem {
            height: layout.height + (divider.visible ? divider.height : 0)
            divider.visible: false
            ListItemLayout {
                id: layout
                title.text: name
                title.color: launchermodular.settings.textColor
                title.font.strikeout: checkbox.checked
                title.textSize: Label.Large

                CheckBox {
                    id: checkbox
                    SlotsLayout.position: SlotsLayout.Trailing
                    checked: done
                    indicator.width: units.gu(3)
                    indicator.height: units.gu(3)
                    onCheckedChanged: {
                        TodoModel.done(index, checked)
                    }
                }
            }

            leadingActions: ListItemActions {
                actions: [actionDelete]
            }

            MouseArea {
                anchors.fill: parent
                onClicked:{
                    checkbox.toggle()
                }
            }
        }
    }

    // Same format as the centred messages of the other pages: the list is
    // empty. The "New todo" field of the header is above, centring in the
    // page puts the sentence below it.
    EmptyStateMessage {
        visible: TodoModel.itemModel.count === 0
        text: i18n.tr("No todo yet. Write one in the field above.")
    }
}
