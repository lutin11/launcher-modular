import QtQuick 2.12
import QtQuick.Layouts 1.12
import Lomiri.Components 1.3
import "../../components"

SettingsPage {
    id: widgetSettingsClock

    headerTitle: i18n.tr("Clock widget settings")

    SettingsSection {
        title: i18n.tr("Clock")
        description: i18n.tr("Display options of the clock widget.")

        SettingsCard {
            RowLayout {
                width: parent.width
                height: units.gu(4.5)
                spacing: units.gu(1)

                Label {
                    text: i18n.tr("Show analog clock with digits")
                    color: "#FFFFFF"
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    wrapMode: Text.WordWrap
                }

                Switch {
                    id: backgroundHoursSwitch
                    checked: launchermodular.settings.backgroundAnalogHours == "num"
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    onClicked: {
                        if (launchermodular.settings.backgroundAnalogHours == "num")
                            launchermodular.settings.backgroundAnalogHours = ""
                        else
                            launchermodular.settings.backgroundAnalogHours = "num"
                    }
                }
            }

            RowLayout {
                width: parent.width
                height: units.gu(4.5)
                spacing: units.gu(1)

                Label {
                    text: i18n.tr("Use 12-hour clock")
                    color: "#FFFFFF"
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    wrapMode: Text.WordWrap
                }

                Switch {
                    checked: launchermodular.settings.formatHours == "12h"
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    onClicked: launchermodular.settings.formatHours =
                               checked ? "12h" : "24h"
                }
            }
        }
    }
}
