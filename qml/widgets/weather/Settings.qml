import QtQuick 2.12
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import Qt.labs.settings 1.0
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItem
import SecureStore 1.0
import "../../components"

Page {
    id: widgetSettingsWeather

    header: PageHeader {
        id: headerSettings
        title: i18n.tr("Settings for weather widget");
        leadingActionBar.actions: [
            Action {
                iconName: "back"
                text: i18n.tr("Back")
                onTriggered: {
                    pageStack.pop();
                }
            }
        ]
   }

    Rectangle {
        id:mainsettings
        anchors.fill: parent
        color: "#111111"
        anchors.topMargin: units.gu(6)

        Flickable {
            id: flickableSettings
            anchors.fill: parent
            contentHeight: settingsColumn.height
            flickableDirection: Flickable.VerticalFlick
            clip: true


            Column {
                id: settingsColumn
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    rightMargin: units.gu(2)
                    leftMargin: units.gu(2)
                }

                Item {
                    id: templateRow
                    width: parent.width
                    anchors.top: parent.top
                    height: units.gu(4)
                    anchors.topMargin: units.gu(2)

                    Label {
                        id: label
                        text: i18n.tr("API Key")
                        color:  "#FFFFFF"
                        width: templateRow.titleWidth
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        font.weight: Font.Light
                    }

                    Row {
                        id: contentRow
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: label.right
                        anchors.leftMargin: units.gu(2)
                        anchors.right: parent.right
                        spacing: units.gu(2)

                        LauncherTextField {
                            id: apiKeyField
                            objectName: "textfield_standard"
                            placeholderText: i18n.tr("OpenWeatherMap API")
                            width: parent.width
                            // The key is stored encrypted; show the decrypted
                            // value, like the other secret fields.
                            text: launchermodular.secretValue(launchermodular.settings.apiOpenWeatherMap)
                            onTextChanged: {
                                if (text.length === 0) {
                                    launchermodular.settings.apiOpenWeatherMap = ""
                                    apiKeyError.text = ""
                                } else if (!launchermodular.canStoreSecrets()) {
                                    // No encryption key: refuse the value
                                    // instead of keeping it in plain text.
                                    apiKeyError.text = i18n.tr("Secrets cannot be encrypted on this device. The API key was not saved.")
                                } else {
                                    var saved = SecureStore.encrypt(text)
                                    if (saved.length > 0) {
                                        launchermodular.settings.apiOpenWeatherMap = saved
                                        apiKeyError.text = ""
                                    } else {
                                        apiKeyError.text = i18n.tr("Secrets cannot be encrypted on this device. The API key was not saved.")
                                    }
                                }
                            }
                            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                        }
                    }

                    Label {
                        id: apiKeyError
                        width: parent.width
                        visible: text.length > 0
                        wrapMode: Text.WordWrap
                        color: "#E95420"
                        anchors.top: parent.bottom
                        text: ""
                    }
                }
                Label {
                    id: textAPI
                    anchors.topMargin: units.gu(2)
                    anchors.top: apiKeyError.visible ? apiKeyError.bottom : templateRow.bottom
                    text: i18n.tr("Click to sign up for an API key")
                    color: "yellow"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: Qt.openUrlExternally('https://openweathermap.org/appid')
                    }
                }

                Item {
                    id: templateRow2
                    width: parent.width
                    anchors.top: textAPI.bottom
                    height: units.gu(4)
                    anchors.topMargin: units.gu(2)

                    Label {
                        id: labelCity
                        text: i18n.tr("City name")
                        color:  "#FFFFFF"
                        width: templateRow2.titleWidth
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        font.weight: Font.Light
                    }

                    Row {
                        id: contentRow2
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: labelCity.right
                        anchors.leftMargin: units.gu(2)
                        anchors.right: parent.right
                        spacing: units.gu(2)

                        LauncherTextField {
                            objectName: "textfield_standard"
                            placeholderText: "London,uk "+i18n.tr("or")+" Paris,fr "+i18n.tr("or")+" New York,us …"
                            width: parent.width
                            text: launchermodular.settings.cityName
                            onTextChanged: { launchermodular.settings.cityName = text }
                        }
                    }
                }

                ListItem.ItemSelector {
                    id: list
                    anchors.top: templateRow2.bottom
                    anchors.topMargin: units.gu(2)
                    model: customModel
                    delegate: selectorDelegate
                    onSelectedIndexChanged:  {
                        launchermodular.settings.unitsFormat = model.get(selectedIndex).url
                    }
                    Component.onCompleted: {
                        while (model.get(selectedIndex).url !== launchermodular.settings.unitsFormat && selectedIndex < model.count)
                            selectedIndex = selectedIndex+1
                    }
                }

                Component {
                    id: selectorDelegate
                    OptionSelectorDelegate { text: name; subText: description}
                }

                ListModel {
                    id: customModel
                    ListElement { name: "°F"; description: "Fahrenheit"; url:"&units=imperial" }
                    ListElement { name: "°C"; description: "Celsius"; url:"&units=metric" }
                }
            } // column
        } //flickable
    } //rectangle settings

}
