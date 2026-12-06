import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import Qt.labs.settings 1.0
    
Item {
    width: listColumn.width/2
    height: units.gu(24)
        
    Rectangle {
        id: rectClock
        width: parent.width
        height: units.gu(20)
        color: "transparent"

        Rectangle {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: units.gu(16)
            height: units.gu(16)
            color: "transparent"

            property int hours: clock.now.getHours()
            property int minutes: clock.now.getMinutes()
            property variant now: launchermodular.datenow

            onMinutesChanged: {
                clockNumeric.updateNow();
            }
            // The dial is a 600 px PNG, drawn in a circle of about 16 gu: the
            // widget only ever shrinks it. Linear filtering with mipmaps is
            // what makes the downscaled art smooth.
            //
            // The colour of the ring follows the ink of the widgets
            // (backgroundTextColor), not the raw background colour: with a
            // light overlay or a white background the dark face is the only
            // one the eye can see, and the former test on "#000000" picked
            // the white face on every background but the black one.
            Image {
                id: clockFace
                width: parent.width
                height: parent.height
                source: launchermodular.backgroundTextColor.r > 0.5
                        ? "clock/assets/white-face" + launchermodular.settings.backgroundAnalogHours + ".png"
                        : "clock/assets/black-face" + launchermodular.settings.backgroundAnalogHours + ".png"
                smooth: true
                mipmap: true
            }

            // The hands are plain colour strips: drawn as rectangles instead
            // of 10 x 300 px images, they carry no texture to pixelate when
            // shrunk and rotated, at any screen density.
            Rectangle {
                id: hourHand
                width: Math.max(units.dp(1.5), clock.width / 55)
                height: clock.height / 3.448275862
                x: (clock.width - width) / 2
                y: clock.height / 2 - height
                color: "#DC3B3B"
                transform: Rotation {
                    id: hourRotation
                    angle: (clock.hours * 30)+((clock.minutes * 6)/12)
                    origin.x: hourHand.width / 2
                    origin.y: hourHand.height

                    Behavior on angle {
                        SpringAnimation {
                            spring: 2
                            damping: 0.2
                            modulus: 360
                        }
                    }
                }
            }

            Rectangle {
                id: minuteHand
                width: Math.max(units.dp(1.5), clock.width / 55)
                height: clock.height / 2.714932127
                x: (clock.width - width) / 2
                y: clock.height / 2 - height
                color: "#DC3B3B"
                transform: Rotation {
                    id: minuteRotation
                    angle: clock.minutes * 6
                    origin.x: minuteHand.width / 2
                    origin.y: minuteHand.height
                    Behavior on angle {
                        SpringAnimation {
                            spring: 2
                            damping: 0.2
                            modulus: 360
                        }
                    }
                }
            }

            Rectangle {
                x: parent.width/2.105263158
                y: parent.height/2.054794521
                color: "#C7162B"
                width: parent.width/20
                height: parent.height/20
                radius: 50
            }
        }

        Rectangle {
            id: clockNumeric
            visible: false
            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: parent.horizontalCenter
            width: units.gu(16)
            height: units.gu(16)
            property variant now: if (launchermodular.settings.formatHours == "12h"){ Qt.formatTime(new Date(),"hh:mm a"); }else{ Qt.formatTime(new Date(),"hh:mm");}
            color: "transparent"

            function updateNow() {
                if (launchermodular.settings.formatHours == "12h"){
                    clockNumeric.now = Qt.formatTime(new Date(),"hh:mm a");
                } else {
                    clockNumeric.now = Qt.formatTime(new Date(),"hh:mm");
                }
            }

            Text {
                id: clockNumericText
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter

                font.pixelSize: units.gu(7)
                text:  clockNumeric.now.split(' ')[0]
                color: launchermodular.settings.textColor
            }

        }
    }

    Text {
        id: date
        anchors.top: rectClock.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        text: new Date(launchermodular.datenow).toLocaleDateString(Qt.locale())
        color: launchermodular.settings.textColor
    }

    MouseArea {
        anchors.fill: parent
        onClicked:{
            if (clock.visible == true){
                clockNumeric.visible = true;
                clock.visible = false;
            } else {
                clockNumeric.visible = false;
                clock.visible = true;
            }}
        onPressAndHold: {
            pageStack.push(Qt.resolvedUrl("clock/Settings.qml"))
        } // pressAndHold
    }
    
}
