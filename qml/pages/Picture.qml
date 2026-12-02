import QtQuick 2.12
import QtQuick.Layouts 1.12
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

    Image {
        id: img
        source:  selectedImageFilePath;
        visible: selectedImageFilePath !== ""
        fillMode: Image.PreserveAspectFit
        anchors.fill: parent

        sourceSize {
            width: parent.width
            height: parent.height
        }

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

    // Empty state: the configured folder holds no image, or does not exist.
    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: "#FFFFFF"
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

                Image {
                    id: imgIcons
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: parent.height
                    source: picture.imageSource(filePath)
                    sourceSize {
                        width: parent.width
                        height: parent.height
                    }
                    visible: true
                    fillMode: Image.PreserveAspectCrop
                    smooth: !gview.moving
                    asynchronous: true
                    cache: true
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
