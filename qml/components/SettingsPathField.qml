import QtQuick 2.12
import Lomiri.Components 1.3
import MySettings 1.0

// Editable folder path with a touch-friendly Browse button, an optional
// default value and keyboard support. The text field remains the source of
// truth: desktop users can type or paste a path, while mobile users can use
// the integrated folder picker.
Column {
    id: root

    property string label: ""
    property alias text: field.text
    property string placeholderText: ""
    property string defaultPath: ""
    // Legacy picker contract: the settings property to update.
    property string settingName: ""
    // New picker contract, for settings stored in a page configuration.
    property var target: null
    property string propertyName: ""
    property bool showError: false

    signal edited(string value)

    width: parent ? parent.width : 0
    spacing: units.gu(0.8)

    function validate() {
        if (root.text.length === 0) {
            root.showError = false
            return
        }
        root.showError = !MySettings.isDirectory(root.text)
    }

    function browse() {
        var picker = pageStack.push(Qt.resolvedUrl("../pages/picture/SelectFolderPage.qml"), {
            target: root.target,
            propertyName: root.propertyName,
            settingName: root.settingName,
            rootPath: MySettings.getHomeLocation(),
            startPath: root.text
        })
        if (picker)
            picker.selected.connect(function(path) {
                root.text = path
                root.edited(path)
                root.showError = false
            })
    }

    Label {
        width: parent.width
        text: root.label
        visible: text.length > 0
        color: "#FFFFFF"
        font.pixelSize: units.gu(1.4)
        wrapMode: Text.WordWrap
    }

    Row {
        width: parent.width
        height: units.gu(4.5)
        spacing: units.gu(1)

        LauncherTextField {
            id: field
            width: parent.width - browseButton.width - parent.spacing
            height: parent.height
            placeholderText: root.placeholderText
            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            selectByMouse: true
            activeFocusOnTab: true

            onTextEdited: {
                root.showError = false
                root.edited(text)
            }
            onEditingFinished: root.validate()
            Keys.onReturnPressed: {
                root.validate()
                event.accepted = true
            }
        }

        Button {
            id: browseButton
            width: units.gu(9)
            height: parent.height
            text: i18n.tr("Browse")
            activeFocusOnTab: true
            onClicked: root.browse()
        }
    }

    Row {
        width: parent.width
        spacing: units.gu(1)

        Button {
            id: defaultButton
            height: units.gu(4)
            text: i18n.tr("Use default")
            visible: root.defaultPath.length > 0
            activeFocusOnTab: visible
            onClicked: {
                field.text = root.defaultPath
                root.edited(root.defaultPath)
                root.showError = false
            }
        }

        Label {
            width: parent.width - (defaultButton.visible
                                   ? defaultButton.width + parent.spacing : 0)
            anchors.verticalCenter: parent.verticalCenter
            text: i18n.tr("Folder not found")
            visible: root.showError
            color: "#E95420"
            font.pixelSize: units.gu(1.2)
            wrapMode: Text.WordWrap
        }
    }
}
