import QtQuick 2.12
import QtQuick.Layouts 1.12
import Qt.labs.folderlistmodel 2.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItemHeader
import MySettings 1.0
import Platform 1.0
import "../../components"

SettingsPage {
    id: picturePageSettingsPicture

    // Injected by Pagemanagement: the settings entry of a page knows which
    // page it configures (pageIndex is kept for compatibility, pageUid is the
    // stable identifier used by the per-page configuration).
    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string picturePageName: i18n.tr("picture") // do not remove, use pour Po files

    readonly property string defaultPictureFolder:
        Platform.isTouch ? MySettings.getPicturesLocation() : Platform.picturesLocation()

    property var sortOptions: [
        { value: FolderListModel.Unsorted, label: i18n.tr("Unsorted") },
        { value: FolderListModel.Name,     label: i18n.tr("Name") },
        { value: FolderListModel.Time,     label: i18n.tr("Time") },
        { value: FolderListModel.Size,     label: i18n.tr("Size") },
        { value: FolderListModel.Type,     label: i18n.tr("Type") }
    ]
    property int selectedSortIndex: 0

    headerTitle: i18n.tr("Picture settings")

    Component.onCompleted: {
        selectedSortIndex = sortOptions.findIndex(function(option) {
            return option.value === launchermodular.settings.imageSelectedSorting
        })
        if (selectedSortIndex === -1)
            selectedSortIndex = 0
    }

    SettingsSection {
        title: i18n.tr("Gallery")
        description: i18n.tr("Choose the folder shown by the picture page.")

        SettingsCard {
            SettingsPathField {
                label: i18n.tr("Image folder")
                text: launchermodular.settings.folderImage
                placeholderText: i18n.tr("Folder containing the pictures")
                defaultPath: picturePageSettingsPicture.defaultPictureFolder
                settingName: "folderImage"
                onEdited: launchermodular.settings.folderImage = value
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Sorting")
        description: i18n.tr("Order of the pictures in the gallery.")

        SettingsCard {
            ListItemHeader.ItemSelector {
                id: sortSelector
                width: parent.width
                model: picturePageSettingsPicture.sortOptions
                selectedIndex: picturePageSettingsPicture.selectedSortIndex
                delegate: OptionSelectorDelegate {
                    property var item: model.modelData ? model.modelData : model
                    text: item.label
                }
                onSelectedIndexChanged: {
                    picturePageSettingsPicture.selectedSortIndex = selectedIndex
                    launchermodular.settings.imageSelectedSorting =
                        picturePageSettingsPicture.sortOptions[selectedIndex].value
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Behaviour")
        description: i18n.tr("Actions available from the picture page.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                RowLayout {
                    width: parent.width
                    height: units.gu(4.5)
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("Reverse sort")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }

                    Switch {
                        checked: launchermodular.settings.reverseImagesSort
                        onClicked: launchermodular.settings.reverseImagesSort = checked
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    }
                }

                RowLayout {
                    width: parent.width
                    height: units.gu(4.5)
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("Open image in an external application")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }

                    Switch {
                        checked: launchermodular.settings.openImageExternally
                        onClicked: launchermodular.settings.openImageExternally = checked
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    }
                }
            }
        }
    }
}
