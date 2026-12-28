import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtQuick.Window 2.12
import QtGraphicalEffects 1.12
import Lomiri.Components 1.3
import Qt.labs.folderlistmodel 2.12
import Lomiri.Thumbnailer 0.1
import Platform 1.0


Item {
    id: picture
    anchors.fill: parent
    // Leave room for the shared header (see Main.qml).
    anchors.topMargin: launchermodular.pageHeaderHeight

    // Shared header contract (see Main.qml).
    readonly property string headerTitle: i18n.tr("Pictures")

    property string selectedImageFilePath: ""
    property int selectedImageIndex: -1
    property real iconbasesize: units.gu(14)

    // Ubuntu Touch has the Thumbnailer service; desktops do not, and the
    // image://thumbnailer provider then fails with a D-Bus error. On desktop
    // the file is loaded directly, decoded at sourceSize by Qt.
    function imageSource(path) {
        if (!path)
            return ""
        if (Platform.isTouch)
            return "image://thumbnailer/" + path
        return "file://" + String(path).split("/").map(encodeURIComponent).join("/")
    }

    function showPreviousImage() {
        if (selectedImageIndex <= 0) return
        selectedImageIndex--
        selectedImageFilePath = imageSource(folderModel.get(selectedImageIndex, "filePath"))
    }

    function showNextImage() {
        if (selectedImageIndex < 0 || selectedImageIndex >= folderModel.count - 1) return
        selectedImageIndex++
        selectedImageFilePath = imageSource(folderModel.get(selectedImageIndex, "filePath"))
    }

    // Decode off the GUI thread and at the resolution which is really shown
    // (device pixels), same motif as Home.qml / Weather.qml: a 12 Mpx photo
    // must neither block the render thread nor occupy its full RGBA size for
    // a screen-sized frame.
    Image {
        id: img
        source:  selectedImageFilePath;
        visible: selectedImageFilePath !== ""
        fillMode: Image.PreserveAspectFit
        anchors.fill: parent
        asynchronous: true

        sourceSize.width: width * Screen.devicePixelRatio
        sourceSize.height: height * Screen.devicePixelRatio

        MouseArea {
            anchors.fill: parent
            onClicked: {
                selectedImageFilePath = ""
                selectedImageIndex = -1
                launchermodular.settings.fullScreen = !launchermodular.settings.fullScreen;
                WindowController.toggleFullScreen();
            }
        }
    }

    // Discreet loading state: asynchronous decoding leaves the frame empty
    // for a moment. Same component as the other pages (NextcloudFolders).
    ActivityIndicator {
        anchors.centerIn: parent
        running: selectedImageFilePath !== "" && img.status === Image.Loading
        visible: running
        z: 1
    }

    // A file can become unreadable between the grid and the viewer (deleted,
    // truncated): say so instead of an empty frame. Same string as the grid
    // tile, no new translatable text.
    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: launchermodular.settings.textColor
        visible: selectedImageFilePath !== "" && img.status === Image.Error
        text: i18n.tr("Picture unavailable")
        z: 1
    }

    // Themed navigation icons instead of the private back.svg/next.svg: the
    // Lomiri style renders go-previous/go-next as chevrons in the in-app icon
    // style. White keeps them readable over arbitrary photos.
    Icon {
        id: previousImageChevron
        anchors.left: parent.left
        anchors.leftMargin: units.gu(2)
        anchors.verticalCenter: parent.verticalCenter
        name: "go-previous"
        height: units.gu(4)
        width: units.gu(4)
        color: "#FFFFFF"
        antialiasing: true
        visible: selectedImageFilePath !== "" && selectedImageIndex > 0
        Accessible.name: i18n.tr("Previous image")
        z: 1

        MouseArea {
            anchors.fill: parent
            anchors.margins: units.gu(-2) // extend touch zone
            onClicked: showPreviousImage()
        }
    }

    Icon {
        id: nextImageChevron
        anchors.right: parent.right
        anchors.rightMargin: units.gu(2)
        anchors.verticalCenter: parent.verticalCenter
        name: "go-next"
        height: units.gu(4)
        width: units.gu(4)
        color: "#FFFFFF"
        antialiasing: true
        visible: selectedImageFilePath !== "" && selectedImageIndex < folderModel.count - 1
        Accessible.name: i18n.tr("Next image")
        z: 1

        MouseArea {
            anchors.fill: parent
            anchors.margins: units.gu(-2)
            onClicked: showNextImage()
        }
    }

    // The first listing of a folder leaves the grid empty for a moment:
    // show progress instead of a blank page (same indicator as other pages).
    ActivityIndicator {
        anchors.centerIn: parent
        running: selectedImageFilePath === ""
                 && folderModel.status === FolderListModel.Loading
        visible: running
        z: 1
    }

    // Empty state: the configured folder holds no image, or does not exist.
    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: launchermodular.settings.textColor
        visible: selectedImageFilePath === "" && folderModel.status === FolderListModel.Ready
                 && folderModel.count === 0
        text: i18n.tr("No images found in %1").arg(launchermodular.settings.folderImage)
    }

    GridView {
        id: gview
        visible: selectedImageFilePath === ""
        anchors.fill: parent
        anchors {
            rightMargin: units.gu(2)
            leftMargin: units.gu(2)
            topMargin: units.gu(2)
        }
        cellHeight: iconbasesize+units.gu(8)
        cellWidth: Math.floor(width/Math.floor(width/iconbasesize))
        clip: true
        cacheBuffer: height * 2
        flickDeceleration: 1500
        maximumFlickVelocity: 2500

        focus: true
        model: folderModel

        FolderListModel {
            id: folderModel
            nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp",
                          "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"]
            folder: launchermodular.settings.folderImage
            showDirs: false
            sortReversed: launchermodular.settings.reverseImagesSort
            sortField: launchermodular.settings.imageSelectedSorting
        }

        delegate: Rectangle {
            width: gview.cellWidth
            height: gview.iconbasesize
            color: "transparent"

            Item {
                width: units.gu(12)
                height: units.gu(20)
                anchors.horizontalCenter: parent.horizontalCenter

                // Neutral tile for a file that cannot be decoded. An image can
                // carry a supported extension and still not be an image: an
                // HTML error page or a truncated download saved as .png. Without
                // this the cell stayed blank and the only trace was a Qt message
                // in the log.
                Rectangle {
                    anchors.fill: parent
                    visible: imgIcons.status === Image.Error
                    radius: units.gu(1)
                    color: "#1A1A1A"

                    Label {
                        anchors.centerIn: parent
                        width: parent.width - units.gu(2)
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        font.pixelSize: units.gu(1.2)
                        color: "#AEA79F"
                        text: i18n.tr("Picture unavailable")
                    }
                }

                Image {
                    id: imgIcons
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: parent.height
                    source: picture.imageSource(filePath)
                    // Decoded at the LOGICAL size, on purpose — this is the one
                    // place where the motif used by Home.qml and by the viewer
                    // above must not be copied. The grid keeps about thirty
                    // tiles alive (cellWidth ≈ iconbasesize, cacheBuffer:
                    // height * 2), so a factor of devicePixelRatio (≈ 2,6 on a
                    // phone) multiplies the decoded bitmap by ≈ 6,8: a 180×180
                    // tile goes from ~130 Ko to ~875 Ko, which is about +22 Mo
                    // for the page. Blurry thumbnails are the accepted price;
                    // the viewer, which holds one image, keeps the physical
                    // size. To revisit only with a measurement: VmRSS of this
                    // page on the device (baseline, design §7), and a capped
                    // factor would be the middle ground.
                    sourceSize.width: width
                    sourceSize.height: height
                    visible: true
                    fillMode: Image.PreserveAspectCrop
                    smooth: !gview.moving
                    asynchronous: true
                    cache: true

                    // One diagnostic line per undecodable file, debug builds
                    // only: Qt also logs the failure, but without naming the
                    // file.
                    onStatusChanged:
                        if (status === Image.Error && DEBUG_MODE)
                            console.log("Picture: undecodable file " + filePath)
                }

                LomiriShape {
                    source: imgIcons
                    width: parent.width
                    height: parent.height
                    radius : "medium"
                    sourceFillMode: LomiriShape.PreserveAspectCrop
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        // An undecodable file would only open an empty viewer.
                        if (imgIcons.status === Image.Error)
                            return
                        if (launchermodular.settings.openImageExternally) {
                            Qt.openUrlExternally("photo://" + filePath)
                        } else {
                            launchermodular.settings.fullScreen = !launchermodular.settings.fullScreen;
                            WindowController.toggleFullScreen();
                            selectedImageFilePath = picture.imageSource(filePath)
                            selectedImageIndex = index
                        }
                    }
                }
            } // Item
        }// delegate Rectangle
    }
}
