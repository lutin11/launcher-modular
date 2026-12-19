import QtQuick 2.12
import QtGraphicalEffects 1.12
import Lomiri.Components 1.3

// Common frame for the page settings: same background as the launcher pages
// (wallpaper, blur and colour veil), scrollable content, section spacing and
// a back action. A page can override backHandler when it has to persist its
// fields before leaving.
Page {
    id: settingsPage

    property alias headerTitle: pageHeader.title
    property var backHandler: null
    default property alias content: contentColumn.data

    // Non-scrolling layer above the content, for modal cards (CardDialog):
    // a card placed in `content` would scroll with the settings instead of
    // covering them.
    Item {
        id: settingsOverlayLayer
        anchors.fill: parent
        z: 100
    }
    property alias overlay: settingsOverlayLayer.data

    header: PageHeader {
        id: pageHeader
        leadingActionBar.actions: [
            Action {
                iconName: "back"
                text: i18n.tr("Back")
                onTriggered: {
                    if (typeof settingsPage.backHandler === "function")
                        settingsPage.backHandler()
                    else
                        pageStack.pop()
                }
            }
        ]
    }

    // Static backdrop, identical to the one behind Home (Main.qml): either
    // the sharp wallpaper, either its blur, then the colour veil. The cards
    // above it stay self-supporting (#1A1A1A), so readability does not
    // depend on the picture behind.
    Rectangle {
        id: settingsBackdrop
        anchors.fill: parent
        anchors.topMargin: units.gu(6)
        // Same base as Home: the black of the MainView under the picture.
        color: "#000000"

        Image {
            id: backdropWallpaper
            anchors.fill: parent
            source: launchermodular.backgroundImageSource
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            opacity: launchermodular.settings.backgroundImageOpacity
            visible: launchermodular.settings.backgroundBlur <= 0
                     && launchermodular.backgroundImageSource !== ""
            sourceSize.width: width >= height ? width : 0
            sourceSize.height: height > width ? height : 0
        }

        FastBlur {
            anchors.fill: backdropWallpaper
            source: backdropWallpaper
            radius: launchermodular.settings.backgroundBlur
            opacity: launchermodular.settings.backgroundImageOpacity
            visible: launchermodular.settings.backgroundBlur > 0
                     && launchermodular.backgroundImageSource !== ""
        }

        Rectangle {
            anchors.fill: parent
            color: launchermodular.backgroundOverlayColor
            opacity: launchermodular.settings.backgroundOpacity
        }

        Flickable {
            id: settingsFlickable
            anchors.fill: parent
            contentWidth: width
            contentHeight: contentColumn.height + units.gu(4)
            flickableDirection: Flickable.VerticalFlick
            clip: true

            Column {
                id: contentColumn
                width: parent.width
                y: units.gu(2)
                spacing: units.gu(2)
            }
        }
    }
}
