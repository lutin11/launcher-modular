import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import Qt.labs.settings 1.0
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItem
import "components"
import Lomiri.Components.Themes 1.3
import Platform 1.0
import "pages"

Page {
    id: pageHelp

    header: PageHeader {
        id: helpPage
        title: i18n.tr("Modular Launcher Help");
        leadingActionBar.actions:
          Action {
              iconName: "back"
              text: i18n.tr("Back")
              onTriggered: {
                  pageStack.pop();
              }
        }
    }

    Rectangle {
        id:rect1
        color: "#111111"
        anchors {
            fill: parent
            topMargin: units.gu(6)
        }

        Item {
            width: parent.width
            height: parent.height

            Column {
                anchors {
                    left: parent.left
                    right: parent.right
                }

                Button {
                    id: howToUseButton
                    width: parent.width - units.gu(12)
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: i18n.tr("How to use")
                    onClicked: {
                        // the tour belongs to the launcher, so ask for it and go back to it
                        launchermodular.tutorialRequested = true
                        pageStack.pop()
                    }
                }

                Item {
                    width: parent.width
                    height: widgetSettingHelp.height + units.gu(2)
                    Label {
                        id: widgetSettingHelp
                        text: i18n.tr("<br><b>Click and hold the widget to change its settings.</b>")
                        anchors.centerIn: parent
                        wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                        horizontalAlignment: Text.AlignHCenter
                        width: parent.width - units.gu(12)
                        color: "#ffffff"
                    }
                }

                Item {
                    width: parent.width
                    height: addNewPageHelp.height + units.gu(2)
                    Label {
                        id: addNewPageHelp
                        text: i18n.tr("<br><b>To add a new page, go to 'Manage page' and click on the '+' on the top right.</b>")
                        anchors.centerIn: parent
                        wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                        horizontalAlignment: Text.AlignHCenter
                        width: parent.width - units.gu(12)
                        color: "#ffffff"
                    }
                }

                Item {
                    width: parent.width
                    height: pageSettingHelp.height + units.gu(2)
                    Label {
                        id: pageSettingHelp
                        text: i18n.tr("<br><b>To change page settings, go to 'Manage page' and click the page.</b>")
                        anchors.centerIn: parent
                        wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                        horizontalAlignment: Text.AlignHCenter
                        width: parent.width - units.gu(12)
                        color: "#ffffff"
                    }
                }

                Item {
                    width: parent.width
                    height: diagnosticButton.height + units.gu(2)

                    Button {
                        id: diagnosticButton
                        anchors.centerIn: parent
                        text: i18n.tr("Diagnostic")
                        onClicked: diagnosticDialogItem.open()
                    }
                }
            }
        }
    }

    // List of the dependencies really found on this machine. The content is
    // not translated: it is technical state, meant to be copied into a bug
    // report. In-page card: a Dialog through PopupUtils would be rotated by
    // 90° on desktop (see CardDialog).
    CardDialog {
        id: diagnosticDialogItem

        title: i18n.tr("Diagnostic")

        Flickable {
            width: parent.width
            height: units.gu(30)
            contentHeight: diagnosticText.height
            clip: true

            TextEdit {
                id: diagnosticText
                width: parent.width
                // A TextEdit does not size itself to its content: without
                // this binding the card opens empty (contentHeight stays 0).
                height: contentHeight
                readOnly: true
                selectByMouse: true
                text: Platform.diagnostics()
                color: Theme.palette.normal.backgroundText
                font.family: "Monospace"
                font.pixelSize: units.gu(1.6)
                wrapMode: Text.WordWrap
            }
        }

        buttons: Button {
            text: i18n.tr("Close")
            onClicked: diagnosticDialogItem.close()
        }
    }

    // Leaving the page with the card open would keep it visible in the stack
    // and show it again on the next visit: closing keeps each visit clean.
    onVisibleChanged: {
        if (!visible)
            diagnosticDialogItem.close()
    }
// HELP PAGE    
}

