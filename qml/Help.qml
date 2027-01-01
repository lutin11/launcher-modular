import QtQuick 2.12
import Lomiri.Components 1.3
import Platform 1.0
import "components"

// Help page reached from the configuration bar ("Help").
//
// It uses the same frame as the settings pages (backdrop, scrolling, cards) so
// the tips, the diagnostic and the tour button stay readable on small screens
// and in long translations.
SettingsPage {
    id: pageHelp

    headerTitle: i18n.tr("Modular Launcher Help")

    SettingsSection {
        title: i18n.tr("Guided tour")
        description: i18n.tr("A short tour of the launcher: its pages, widgets, favourite applications and configuration bar.")

        SettingsCard {
            Button {
                id: howToUseButton
                width: parent.width
                text: i18n.tr("Start the guided tour")
                color: "#0E8420"
                onClicked: {
                    // The tour belongs to the launcher, so ask for it and go back to it.
                    launchermodular.tutorialRequested = true
                    pageStack.pop()
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Tips")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                Label {
                    width: parent.width
                    text: i18n.tr("Click and hold a widget to change its settings.")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                    wrapMode: Text.WordWrap
                }

                Label {
                    width: parent.width
                    text: i18n.tr("To add a new page, go to 'Manage page' and click the '+' at the top right.")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                    wrapMode: Text.WordWrap
                }

                Label {
                    width: parent.width
                    text: i18n.tr("To change a page's settings, go to 'Manage page' and click the page.")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Diagnostic")
        description: i18n.tr("List the components found on this device, to copy into a bug report.")

        SettingsCard {
            Button {
                id: diagnosticButton
                width: parent.width
                text: i18n.tr("Diagnostic")
                onClicked: diagnosticDialogItem.open()
            }
        }
    }

    // List of the dependencies really found on this machine. The content is
    // not translated: it is technical state, meant to be copied into a bug
    // report. In-page card: a Dialog through PopupUtils would be rotated by
    // 90° on desktop (see CardDialog). Declared in the SettingsPage overlay so
    // it does not scroll with the page.
    overlay: CardDialog {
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
}
