import QtQuick 2.12
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import MySettings 1.0
import "../../components"

SettingsPage {
    id: videoSettingsPicture

    // Injected by Pagemanagement: the settings entry of a page knows which
    // page it configures (pageIndex is kept for compatibility, pageUid is the
    // stable identifier used by the per-page configuration).
    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string videosPageName: i18n.tr("videos") // do not remove, use pour Po files

    headerTitle: i18n.tr("Video settings")

    SettingsSection {
        title: i18n.tr("Folder")
        description: i18n.tr("Folder scanned for video files.")

        SettingsCard {
            SettingsPathField {
                label: i18n.tr("Video folder")
                text: launchermodular.settings.folderVideo
                placeholderText: i18n.tr("Folder containing the videos")
                defaultPath: MySettings.getVideoLocation()
                settingName: "folderVideo"
                onEdited: launchermodular.settings.folderVideo = value
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Appearance")
        description: i18n.tr("Text style of the video page.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: i18n.tr("Example")
                    font.pixelSize: units.gu(launchermodular.settings.videoFontSize)
                    color: launchermodular.settings.videoFontColor
                }

                Label {
                    text: i18n.tr("Font size")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                Slider {
                    id: sliderFontSize
                    width: parent.width
                    value: launchermodular.settings.videoFontSize
                    maximumValue: 5.0
                    minimumValue: 1.0
                    live: true
                    onValueChanged: launchermodular.settings.videoFontSize = value
                }

                Label {
                    text: i18n.tr("Colour")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                Grid {
                    spacing: units.gu(1)
                    columns: 7
                    rows: 1

                    Repeater {
                        model: ["#FFFFFF", "#111111", "#5D5D5D", "#888888", "#19B6EE", "#0E8420", "#E95420"]
                        Button {
                            width: units.gu(5)
                            height: width
                            text: ""
                            color: modelData
                            onClicked: launchermodular.settings.videoFontColor = modelData
                        }
                    }
                }
            }
        }
    }
}
