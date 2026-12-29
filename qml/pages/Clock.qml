import QtQuick 2.12
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import QtQuick.Window 2.12
import QtSensors 5.12


Item {
    id: clock
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("Clock")

    property real targetFontSize: launchermodular.settings.clockFontSize
    property int pixelDensityFactor: Screen.pixelDensity.toFixed(2) / 5.51

    // Font size in pixels that fits the current page. The setting is the
    // maximum; the window dimensions reduce it when the page is smaller, so
    // resizing the desktop window (or rotating the phone) resizes the clock
    // through the binding.
    readonly property real fittedFontSize: {
        var wanted = Math.max(10, targetFontSize * pixelDensityFactor)
        var byWidth = width > 0 ? width / 4.8 : wanted
        var byHeight = height > 0 ? height * 0.6 : wanted
        return Math.max(10, Math.min(wanted, byWidth, byHeight))
    }

    function updateTime() {
        const date = new Date();
        let hours = date.getHours();
        let minutes = date.getMinutes();
        let seconds = date.getSeconds();

        digitalClock.text = launchermodular.settings.clockHHMMSS
                ? `${hours.toString().padStart(2, '0')}:${minutes.toString().padStart(2, '0')}:${seconds.toString().padStart(2, '0')}`
                : `${hours.toString().padStart(2, '0')}:${minutes.toString().padStart(2, '0')}`;
    }

    onVisibleChanged: {
        if (visible)
            updateTime()
    }

    function randomTimeHHMM() {
        const h = Math.floor(Math.random() * 24)
        const m = Math.floor(Math.random() * 60)
        return `${h.toString().padStart(2, '0')}:${m.toString().padStart(2, '0')}`
    }

    Timer {
        id: pageClockTimer
        interval: Math.max(0, launchermodular.settings.clockHHMMSS ? 1000 : 60000)
        running: clock.visible
        repeat: true
        // Nothing else prints here, so this is the only way to see on a device
        // that the timer really stops when the page is not the current entry
        // (task 4.2 of docs/work/refacto-qualite). DEBUG_MODE only.
        onRunningChanged: if (DEBUG_MODE)
            console.log("Clock: minuteur de l'heure " + (running ? "demarre" : "arrete"))
        onTriggered: {
            updateTime()
        }
    }

    // In normal mode the launcher background chosen for Home shows behind the
    // clock; in full screen the clock keeps a black background like master,
    // which saves battery on OLED screens.
    Rectangle {
        anchors.fill: parent
        color: launchermodular.settings.fullScreen ? "#000000" : "transparent"

        Text {
            id: digitalClock
            anchors.centerIn: parent
            anchors.leftMargin: units.gu(1)
            anchors.rightMargin: units.gu(1)
            width:parent.width
            font.family: launchermodular.clockFontFamily
            font.pixelSize: clock.fittedFontSize
            font.italic: launchermodular.settings.clockFontItalic
            font.weight: launchermodular.settings.clockFontWeight
            color: launchermodular.settings.clockFontColor
            text: if(launchermodular.settings.clockHHMMSS) {"88:88:88"} else {"88:88"}
            maximumLineCount: 1
            elide: Text.ElideMiddle
            wrapMode: Text.WrapAnywhere
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            Behavior on font.pixelSize {
                NumberAnimation {
                    duration: 300
                    easing.type: Easing.InOutQuad
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            onDoubleClicked: {
                Haptics.play();
                launchermodular.settings.fullScreen = !launchermodular.settings.fullScreen;
                WindowController.toggleFullScreen();
                Haptics.play();
            }
            onClicked: Haptics.play()
        }

    }
}
