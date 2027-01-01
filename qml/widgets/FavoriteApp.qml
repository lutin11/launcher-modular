import QtQuick 2.12
import QtQuick.Window 2.12
import Lomiri.Components 1.3
import QtGraphicalEffects 1.12
import MySettings 1.0
import AppHandler 1.0
import QtQuick.Controls 2.2
import Lomiri.Components.Popups 1.3

Column {
    id: widgetFavoriteApps
    // Hidden while the page's search is active. A page without a search field
    // (the « Aujourd'hui » page) keeps the default and shows the widget.
    property bool searchActive: false
    visible: !searchActive

    // `count` is a number: compared strictly with the string "0" it never
    // matched, so the header and the grid reserved their rows even without
    // a single favorite. Compare with the number.
    Item {
        id: titleFavoriteApp
        height: if(launchermodular.favoriteAppsModel.count !== 0){ units.gu(5) } else {units.gu(0)}
        visible: if(launchermodular.favoriteAppsModel.count !== 0){ true } else { false }
        width: parent.width
        anchors {
            left: parent.left
            leftMargin: units.gu(2)
        }

        Icon {
            id: iconFavoriteApp
            width: units.gu(2)
            height: units.gu(2)
            name: "starred"
            color: launchermodular.settings.textColor
        }

        Label {
            anchors.left: iconFavoriteApp.right
            anchors.leftMargin: units.gu(1)
            text: i18n.tr("Favorite Apps")
            color: launchermodular.settings.textColor
        }

        Icon {
            id: iconFavoriteAppState
            anchors.right: parent.right
            anchors.rightMargin: units.gu(3)
            width: units.gu(2)
            height: units.gu(2)
            name: appFavoriteView.typegrid == "horizontal" ? "go-next" : "go-down";
            color: launchermodular.settings.textColor
        }

        MouseArea {
            anchors.fill: parent
            anchors.bottomMargin: units.gu(2)
            onClicked: {
                appFavoriteView.typegrid = appFavoriteView.typegrid == "horizontal" ? "vertical" : "horizontal";
            }
        }

    }

    GridView {
        id: appFavoriteView

        property var typegrid: "horizontal"
        // One row has the same pitch in both orientations (see cellHeight):
        // unfolding with the chevron only changes how many rows are shown,
        // never the height of a single row. The old fold reserved
        // gu(13)×iconSize while the unfolded cell was gu(10)×iconSize+gu(5),
        // so the widget grew by the difference and pushed the application
        // list down even when all favorites already fitted on one row.
        property var heightgrid: (launchermodular.favoriteAppsModel.count !== 0) ? units.gu(13)*launchermodular.iconScale : units.gu(0)

        model: launchermodular.favoriteAppsModel

        anchors {
            left: parent.left
            leftMargin: units.gu(2)
            right: parent.right
            rightMargin: units.gu(2)
        }

        // Row pitch, shared by the folded and unfolded orientations: the
        // icon tile (gu(10)×iconSize) plus the room of its label. The label
        // (gu(1) margin, at most two wrapped lines) fits within the gu(3)
        // left under the 13×iconSize pitch down to iconSize ≈ 0.5.
        cellHeight: units.gu(13)*launchermodular.iconScale
        property real iconbasesize: units.gu(10)*launchermodular.iconScale
        cellWidth: Math.floor(width/Math.floor(width/iconbasesize))

        flickableDirection: appFavoriteView.typegrid == "horizontal" ? Flickable.HorizontalFlick : GridView.FlowLeftToRight;
        flow: appFavoriteView.typegrid == "horizontal" ? GridView.FlowTopToBottom : Flickable.AutoFlickDirection;

        width:  appFavoriteView.typegrid == "horizontal" ? contentHeight : widgetFavoriteApps.width;
        // Math.max(0, …): an empty GridView reports contentHeight -1, which
        // must not become a negative height when the widget is unfolded.
        height: appFavoriteView.typegrid == "horizontal" ? appFavoriteView.heightgrid : Math.max(0, appFavoriteView.contentHeight);

        delegate: Item{
            width: appFavoriteView.cellWidth
            height: appFavoriteView.iconbasesize

            Image {
                id: screenshotAppFavorite
                anchors.horizontalCenter: parent.horizontalCenter
                width: units.gu(8)*launchermodular.iconScale
                height: units.gu(8)*launchermodular.iconScale
                asynchronous: true
                // See the icon grid of Home: decode at device resolution, and
                // filter when the source size does not match the tile.
                sourceSize.width: width * Screen.devicePixelRatio
                sourceSize.height: height * Screen.devicePixelRatio
                smooth: true
                mipmap: true
                // A favorite keeps the icon path it had when it was added. An
                // application which is later moved, uninstalled or updated to
                // another location leaves that path dangling, and Qt then only
                // logs "Cannot open" while the tile stays empty: show the
                // placeholder of the applications without an icon, and name the
                // file which is gone.
                property string placeholder: "../../assets/placeholder-app-icon.svg"
                // A stored placeholder is written relative to another file and
                // would not resolve from here: the copy next to this one is
                // used for it, as for the missing files.
                source: (icon && icon.indexOf("placeholder-app-icon.svg") < 0
                         && launchermodular.pageIconExists(icon)) ? icon : placeholder
                onStatusChanged:
                    if (status === Image.Error)
                        if (DEBUG_MODE)
                            console.log("FavoriteApps: icon not readable " + icon)
                visible: if (launchermodular.settings.iconStyle == "none") { true;}else{ false;}
            }

            OpacityMask {
                anchors.fill: screenshotAppFavorite
                source: screenshotAppFavorite
                maskSource: Rectangle {
                    width: screenshotAppFavorite.width
                    height: screenshotAppFavorite.height
                    radius: units.gu(8)
                    color: if (launchermodular.settings.iconStyle == "rounded") { "";}else{ "transparent";}
                    visible: if (launchermodular.settings.iconStyle == "rounded") { false;}else{ true;}
                }
            }

            LomiriShape {
                source: screenshotAppFavorite
                anchors.horizontalCenter: parent.horizontalCenter
                aspect: LomiriShape.Flat
                width: if (launchermodular.settings.iconStyle == "default") { units.gu(8)*launchermodular.iconScale;}else{ units.gu(0);}
                height: if (launchermodular.settings.iconStyle == "default") { units.gu(8)*launchermodular.iconScale;}else{ units.gu(0);}
                radius : "medium"
           }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    Haptics.play();
                    if(typeof container == 'undefined') {
                        container = "";
                    }
                    listColumnApps.doLaunchAction(action, container)
                }
            }

            Text{
                anchors.top: screenshotAppFavorite.bottom
                horizontalAlignment: Text.AlignHCenter
                anchors.topMargin: units.gu(1)
                width: parent.width
                font.pixelSize: units.gu(1.5)
                wrapMode: Text.Wrap
                // A favorite saved without a name must not log "Unable to
                // assign [undefined] to QString": show no label instead.
                text: (name !== undefined && name !== null) ? name : ""
                color: launchermodular.settings.textColor
            }
        }

    }
                

                
}
