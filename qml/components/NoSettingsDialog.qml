import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

// Shown when a page offers no configuration (no <page>/Settings.qml): the gear
// has nothing to open, so the user is told why and where a configuration can be
// added. Used by the shared page header and by "Manage pages".
Dialog {
    id: noSettingsDialog

    title: i18n.tr("No configuration")

    // Where the page lives ("pages/" for a built-in page, the absolute folder
    // for a personal one) and its file name ("Foo.qml").
    property string pageDirectory: "pages/"
    property string pageFileName: ""

    text: {
        var base = pageFileName.split(".")[0].toLowerCase()
        // Both folders already end with the directory the page lives in.
        var path = pageDirectory + base + "/Settings.qml"
        return i18n.tr("This page has no configuration yet: the settings gear "
                       + "has nothing to open. To give it one, add the file %1 "
                       + "in the folder of the page.").arg(path)
    }

    // Button wrapped in an Item: the Dialog's implicit Column refuses anchored
    // children ("Column will not function").
    Item {
        width: parent.width
        height: units.gu(4)

        Button {
            anchors.right: parent.right
            height: units.gu(4)
            width: units.gu(10)
            text: i18n.tr("Close")
            onClicked: PopupUtils.close(noSettingsDialog)
        }
    }
}
