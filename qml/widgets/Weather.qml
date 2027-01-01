import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItem
import "../components"
import Qt.labs.settings 1.0
import QtQuick.XmlListModel 2.12
import QtQuick.Window 2.12
import QtGraphicalEffects 1.12

Item {
    width: listColumn.width/2
    height: units.gu(24)
    id: weatherItem

    // One view of a single source (qml/helpers/WeatherSource.qml). The two
    // models, the configure/demo rules and the subscription to the weather key
    // all live there now, so that a second view of the weather — the
    // « Aujourd'hui » page — cannot quietly take the refreshes away from this
    // one (the engine wakes one subscriber per key, see DataSync.qml). What is
    // read here is the same data, under the same names, so the delegates below
    // are untouched.
    readonly property var modelWeather: launchermodular.weatherSource.current
    readonly property var modelWeatherNext: launchermodular.weatherSource.forecast
    readonly property bool weatherDemo: launchermodular.weatherSource.weatherDemo
    readonly property string cityLabel: launchermodular.weatherSource.cityLabel

    Component.onCompleted: launchermodular.weatherSource.attach(weatherItem)

    // The engine and the models outlive this widget on purpose: the source
    // stops asking the service when the last view is gone, not when this one is.
    Component.onDestruction: launchermodular.weatherSource.detach(weatherItem)

    Rectangle {
        id: weather
        anchors.horizontalCenter: parent.horizontalCenter
        width: units.gu(16)
        height: units.gu(20)
        color: "transparent"

        Text{
            id: configure
            visible: if (weatherItem.weatherDemo) { false; }else if (launchermodular.settings.cityName && launchermodular.settings.apiOpenWeatherMap) { false;}else{ true;}
            text: i18n.tr("Please long press here to configure")
            width: units.gu(16)
            color: launchermodular.settings.textColor
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            wrapMode: Text.WordWrap
        }

        ActivityIndicator {
            anchors.centerIn: parent
            running:  if ( modelWeather.status == XmlListModel.Loading && configure.visible == false) { true;}else{ false;}
        }

        // Was a repeating timer of 20 minutes, running whether the widget was
        // on screen or not. The weather now follows the period of every remote
        // source (qml/helpers/DataSync.qml, settings.dataRefreshMinutes). The
        // model itself is the shared one: this widget only reads it.
        ListView {
            id: listViewWeather
            width: units.gu(16)
            height: units.gu(20)
            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter

            model: modelWeather

            delegate: Component {
                Rectangle {
                    color: "transparent"
                    width: units.gu(16)
                    height: units.gu(20)
                    visible: index == 0

                    Image {
                            id: iconWeather
                            source: "weather/assets/"+icon+".svg"
                            width: units.gu(16)
                            height: units.gu(16)
                            // sourceSize is in device pixels, width in logical
                            // units: asking for « width » rasterises the SVG at
                            // half its size on a dense screen, and the result is
                            // then stretched back. The glyph is only 43 px wide
                            // in the file, so it also has to be told to scale
                            // smoothly up to the widget.
                            sourceSize.width: width * Screen.devicePixelRatio
                            sourceSize.height: height * Screen.devicePixelRatio
                            smooth: true
                            mipmap: true
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.horizontalCenter: parent.horizontalCenter
                    }

                    ColorOverlay{
                        anchors.fill: iconWeather
                        source: iconWeather
                        color: launchermodular.settings.textColor
                    }

                    Text {
                        anchors.top: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: "#E95420"
                        text: if (launchermodular.settings.unitsFormat == "&units=imperial") { "<font color=\""+launchermodular.settings.textColor+"\">"+weatherItem.cityLabel+"</font> "+temp.split(".")[0]+"°F";}else{ "<font color=\""+launchermodular.settings.textColor+"\">"+weatherItem.cityLabel+"</font> "+temp.split(".")[0]+"°C";}
                    }
                }

            }

        }

        ListView {
            id: listViewDetailWeather
            visible: false
            width: units.gu(16)
            height: units.gu(20)
            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter

            model: modelWeather

            delegate: Component {
                Rectangle {
                    color: "transparent"
                    width: units.gu(16)
                    height: units.gu(20)
                    visible: index == 0

                    Image {
                            id: iconDetailWeather
                            anchors.top: parent.top
                            source: "weather/assets/"+icon+".svg"
                            width: units.gu(10)
                            height: units.gu(10)
                            // See iconWeather: rasterise at device resolution.
                            sourceSize.width: width * Screen.devicePixelRatio
                            sourceSize.height: height * Screen.devicePixelRatio
                            smooth: true
                            mipmap: true
                            anchors.horizontalCenter: parent.horizontalCenter
                    }

                    ColorOverlay{
                        anchors.fill: iconDetailWeather
                        source: iconDetailWeather
                        color: launchermodular.settings.textColor
                    }

                    Text {
                        id: cityDetailWeather
                        anchors.top: iconDetailWeather.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: "#E95420"

                        text: if (launchermodular.settings.unitsFormat == "&units=imperial") { weatherItem.cityLabel+" "+temp.split(".")[0]+"°F";}else{ weatherItem.cityLabel+" "+temp.split(".")[0]+"°C";}

                    }
                    Text {
                        id: descDetailWeather
                        anchors.top: cityDetailWeather.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: launchermodular.settings.textColor

                        text: desc
                    }
                    Text {
                        id: windDetailWeather
                        anchors.top: descDetailWeather.bottom
                        color: launchermodular.settings.textColor
                        anchors.horizontalCenter: parent.horizontalCenter

                        text: {
                            // OpenWeatherMap omits the whole <wind> element when
                            // the air is calm, so the role can be missing; and
                            // the steps below leave gaps (0.21 to 0.29 for
                            // instance). Without an answer the binding returns
                            // undefined, which Qt reports as
                            // “Unable to assign [undefined] to QString”, and the
                            // line stays empty anyway: no wind, no sentence.
                            if (!(windspeed >= 0))
                                return "";
                            if (launchermodular.settings.unitsFormat == "&units=imperial"){
                                if (windspeed >= 0 && windspeed <= 0.2) {
                                    return i18n.tr("Calm")+" "+windspeed+" mph";
                                } else if (windspeed >= 0.3 && windspeed <= 1.59) {
                                    return i18n.tr("Light Air")+" "+windspeed+" mph";
                                } else if (windspeed >= 1.6 && windspeed <= 3.39) {
                                    return i18n.tr("Light Breeze")+" "+windspeed+" mph";
                                } else if (windspeed >= 3.4 && windspeed <= 5.49) {
                                    return i18n.tr("Gentle Breeze")+" "+windspeed+" mph";
                                } else if (windspeed >= 5.5 && windspeed <= 7.99) {
                                    return i18n.tr("Moderate Breeze")+" "+windspeed+" mph";
                                } else if (windspeed >= 8.0 && windspeed <= 10.79) {
                                    return i18n.tr("Fresh Breeze")+" "+windspeed+" mph";
                                } else if (windspeed >= 10.8 && windspeed <= 13.89) {
                                    return i18n.tr("Strong Breeze")+" "+windspeed+" mph";
                                } else if (windspeed >= 13.9 && windspeed <= 17.19) {
                                    return i18n.tr("Near Gale")+" "+windspeed+" mph";
                                } else if (windspeed >= 17.2 && windspeed <= 20.79) {
                                    return i18n.tr("Gale")+" "+windspeed+" mph";
                                } else if (windspeed >= 20.8 && windspeed <= 24.49) {
                                    return i18n.tr("Severe Gale")+" "+windspeed+" mph";
                                } else if (windspeed >= 24.5 && windspeed <= 28.49) {
                                    return i18n.tr("Storm")+" "+windspeed+" mph";
                                } else if (windspeed >= 28.5 && windspeed <= 32.69) {
                                    return i18n.tr("Violent Storm")+" "+windspeed+" mph";
                                } else if (windspeed >= 32.7) {
                                    return i18n.tr("Hurricane")+" "+windspeed+" mph";
                                }
                            }else{
                                if (windspeed >= 0 && windspeed <= 1) {
                                    return i18n.tr("Calm")+" "+windspeed+" km/h";
                                } else if (windspeed >= 1 && windspeed <= 3) {
                                    return i18n.tr("Light Air")+" "+windspeed+" km/h";
                                } else if (windspeed >= 3.1 && windspeed <= 7) {
                                    return i18n.tr("Light Breeze")+" "+windspeed+" km/h";
                                } else if (windspeed >= 7.1 && windspeed <= 12) {
                                    return i18n.tr("Gentle Breeze")+" "+windspeed+" km/h";
                                } else if (windspeed >= 12.1 && windspeed <= 17) {
                                    return i18n.tr("Moderate Breeze")+" "+windspeed+" km/h";
                                } else if (windspeed >= 17.1 && windspeed <= 24) {
                                    return i18n.tr("Fresh Breeze")+" "+windspeed+" km/h";
                                } else if (windspeed >= 24.1 && windspeed <= 30) {
                                    return i18n.tr("Strong Breeze")+" "+windspeed+" km/h";
                                } else if (windspeed >= 30.1 && windspeed <= 38) {
                                    return i18n.tr("Near Gale")+" "+windspeed+" km/h";
                                } else if (windspeed >= 38.1 && windspeed <= 46) {
                                    return i18n.tr("Gale")+" "+windspeed+" km/h";
                                } else if (windspeed >= 46.1 && windspeed <= 54) {
                                    return i18n.tr("Severe Gale")+" "+windspeed+" km/h";
                                } else if (windspeed >= 54.1 && windspeed <= 63) {
                                    return i18n.tr("Storm")+" "+windspeed+" km/h";
                                } else if (windspeed >= 63.1 && windspeed <= 73) {
                                    return i18n.tr("Violent Storm")+" "+windspeed+" km/h";
                                } else if (windspeed >= 73.1) {
                                    return i18n.tr("Hurricane")+" "+windspeed+" km/h";
                                }
                            }
                            return ""
                        }
                    }
                    Text {
                        id: winddirDetailWeather
                        anchors.top: windDetailWeather.bottom
                        color: launchermodular.settings.textColor
                        anchors.horizontalCenter: parent.horizontalCenter

                        text: {
                        if (winddir == "N") {
                            return i18n.tr("of")+" "+i18n.tr("North");
                        } else if (winddir == "NNE") {
                            return i18n.tr("of")+" "+i18n.tr("North-Northeast");
                        } else if (winddir == "NE") {
                            return i18n.tr("of")+" "+i18n.tr("Northeast");
                        } else if (winddir == "ENE") {
                            return i18n.tr("of")+" "+i18n.tr("East-Northeast");
                        } else if (winddir == "E") {
                            return i18n.tr("of")+" "+i18n.tr("East");
                        } else if (winddir == "ESE") {
                            return i18n.tr("of")+" "+i18n.tr("East-Southeast");
                        } else if (winddir == "SE") {
                            return i18n.tr("of")+" "+i18n.tr("Southeast");
                        } else if (winddir == "SSE") {
                            return i18n.tr("of")+" "+i18n.tr("South-Southeast");
                        } else if (winddir == "S") {
                            return i18n.tr("of")+" "+i18n.tr("South");
                        } else if (winddir == "SSW") {
                            return i18n.tr("of")+" "+i18n.tr("South-Southwest");
                        } else if (winddir == "SW") {
                            return i18n.tr("of")+" "+i18n.tr("Southwest");
                        } else if (winddir == "WSW") {
                            return i18n.tr("of")+" "+i18n.tr("West-Southwest");
                        } else if (winddir == "W") {
                            return i18n.tr("of")+" "+i18n.tr("West");
                        } else if (winddir == "WNW") {
                            return i18n.tr("of")+" "+i18n.tr("West-Northwest");
                        } else if (winddir == "NW") {
                            return i18n.tr("of")+" "+i18n.tr("Northwest");
                        } else if (winddir == "NNW") {
                            return i18n.tr("of")+" "+i18n.tr("North-Northwest");
                        } else if (winddir == "") {
                            return "";
                        }
                      }
                    }
                    Text {
                        id: humidityDetailWeather
                        anchors.top: winddirDetailWeather.bottom
                        color: launchermodular.settings.textColor
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: humidityvalue+humidityunit+" "+i18n.tr("humidity")
                    }
                }
            }
        }
    }

    ListView {
        id: nextWeather
        model: weatherItem.modelWeatherNext
        visible: false
        anchors.bottom: parent.bottom
        anchors.bottomMargin: units.gu(2)
        anchors.horizontalCenter: parent.horizontalCenter
        height: units.gu(2)
        width: contentWidth
        orientation: ListView.Horizontal
        delegate: Rectangle {
            color: "transparent"
            height: units.gu(2)
            visible: if (Qt.formatDateTime(new Date(), "d M yyyy" ) != Qt.formatDateTime(timefrom, "d M yyyy" ) && "12:00" == Qt.formatDateTime(timefrom, "HH:mm")){true}else{false}
            width: if (visible){units.gu(2)}else{units.gu(0)}

            Image {
                    id: iconWeather
                    source: "weather/assets/"+iconnext+".svg"
                    width: parent.width
                    height: parent.height
                    // See iconWeather: rasterise at device resolution.
                    sourceSize.width: width * Screen.devicePixelRatio
                    sourceSize.height: height * Screen.devicePixelRatio
                    smooth: true
                    mipmap: true
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.horizontalCenter: parent.horizontalCenter
            }

            ColorOverlay{
                anchors.fill: iconWeather
                source: iconWeather
                color: launchermodular.settings.textColor
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked:{
            if (listViewWeather.visible == true){
                listViewDetailWeather.visible = true;
                listViewWeather.visible = false;
                modelWeatherNext.reload();
                nextWeather.visible = true;
            } else {
                listViewDetailWeather.visible = false;
                nextWeather.visible = false;
                listViewWeather.visible = true;
            }
        }
        onPressAndHold: {
            pageStack.push(Qt.resolvedUrl("weather/Settings.qml"))
        } // pressAndHold
    }
}
