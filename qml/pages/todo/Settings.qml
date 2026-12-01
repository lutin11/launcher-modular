import QtQuick 2.12
import Lomiri.Components 1.3
import "../../components"

SettingsPage {
    id: pageSettingsTodo

    // Injected by Pagemanagement: the settings entry of a page knows which
    // page it configures (pageIndex is kept for compatibility, pageUid is the
    // stable identifier used by the per-page configuration).
    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string todoPageName: i18n.tr("todo") // do not remove, use pour Po files

    headerTitle: i18n.tr("Todo settings")

    SettingsSection {
        title: i18n.tr("Todo")
        description: i18n.tr("This page has no settings.")

        SettingsCard {
            Label {
                width: parent.width
                text: i18n.tr("There is nothing to configure on the Todo page.")
                color: "#AEA79F"
                font.pixelSize: units.gu(1.4)
                wrapMode: Text.WordWrap
            }
        }
    }
}
