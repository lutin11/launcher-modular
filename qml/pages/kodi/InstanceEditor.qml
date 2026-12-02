import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0
import SecureStore 1.0
import "../../components"

// Create/edit dialog for one Kodi instance, laid out as the mock-up:
// name, host, port with its HTTPS switch, user, password with a reveal
// action, then test/cancel/save. Opened through PopupUtils; the caller
// receives the payload through onSave and owns the persistence.
Dialog {
    id: kodiInstanceEditor

    title: kodiInstanceEditor.editing ? i18n.tr("Kodi settings")
                                      : i18n.tr("New Kodi configuration")

    // Instance being edited (revealed, from the page config), null for a
    // new one.
    property var instance: null
    readonly property bool editing: instance !== null && instance !== undefined
    // function(payload) called on save; payload =
    // { id, name, host, port, https, user, password }.
    property var onSave: null

    property string statusText: ""
    property bool statusIsError: false
    property bool testing: false
    property int requestCounter: 0
    property var requestCallbacks: ({})

    onInstanceChanged: fillFields()

    function fillFields() {
        if (kodiInstanceEditor.editing) {
            nameField.text = instance.name || ""
            hostField.text = instance.host || ""
            portField.text = instance.port || "8080"
            httpsSwitch.checked = instance.https === true
            userField.text = instance.user || ""
            passwordField.text = instance.password || ""
        } else {
            nameField.text = ""
            hostField.text = ""
            portField.text = "8080"
            httpsSwitch.checked = false
            userField.text = ""
            passwordField.text = ""
        }
        kodiInstanceEditor.statusText = ""
        kodiInstanceEditor.statusIsError = false
    }

    function currentPayload() {
        return {
            "id": kodiInstanceEditor.editing ? instance.id : "",
            "name": nameField.text.trim(),
            "host": hostField.text.trim(),
            "port": portField.text.trim(),
            "https": httpsSwitch.checked,
            "user": userField.text,
            "password": passwordField.text
        }
    }

    // Returns true when the fields can be used; sets the status otherwise.
    function validate(payload) {
        if (payload.name.length === 0) {
            kodiInstanceEditor.statusText = i18n.tr("Enter a name for this Kodi.")
            kodiInstanceEditor.statusIsError = true
            return false
        }
        if (payload.host.length === 0) {
            kodiInstanceEditor.statusText = i18n.tr("Enter the address or IP of Kodi.")
            kodiInstanceEditor.statusIsError = true
            return false
        }
        if (payload.port.length === 0 || isNaN(Number(payload.port))
                || Number(payload.port) < 1 || Number(payload.port) > 65535) {
            kodiInstanceEditor.statusText = i18n.tr("The port must be a number between 1 and 65535.")
            kodiInstanceEditor.statusIsError = true
            return false
        }
        return true
    }

    function save() {
        var payload = currentPayload()
        if (!validate(payload))
            return
        if (typeof kodiInstanceEditor.onSave === "function")
            kodiInstanceEditor.onSave(payload)
        PopupUtils.close(kodiInstanceEditor)
    }

    function endpoint() {
        var payload = currentPayload()
        var scheme = payload.https ? "https://" : "http://"
        return scheme + payload.host + ":" +
               (payload.port.length > 0 ? payload.port : (payload.https ? "443" : "8080")) +
               "/jsonrpc"
    }

    function testConnection() {
        if (kodiInstanceEditor.testing)
            return
        var payload = currentPayload()
        if (payload.host.length === 0) {
            kodiInstanceEditor.statusText = i18n.tr("Enter the address or IP of Kodi.")
            kodiInstanceEditor.statusIsError = true
            return
        }
        kodiInstanceEditor.testing = true
        kodiInstanceEditor.statusText = i18n.tr("Testing…")
        kodiInstanceEditor.statusIsError = false
        kodiInstanceEditor.requestCounter++
        var tag = "kodi-editor-" + kodiInstanceEditor.requestCounter
        requestCallbacks[tag] = function (status, body) {
            kodiInstanceEditor.testing = false
            var parsed = null
            try { parsed = JSON.parse(body) } catch (error) { parsed = null }
            if (status === 200 && parsed && !parsed.error)
                kodiInstanceEditor.statusText = i18n.tr("Connection successful")
            else if (status === 401)
                kodiInstanceEditor.statusText = i18n.tr("Authentication failed")
            else if (status === 0)
                kodiInstanceEditor.statusText = i18n.tr("Network error")
            else if (parsed && parsed.error)
                kodiInstanceEditor.statusText = parsed.error.message || i18n.tr("Kodi refused the request")
            else
                kodiInstanceEditor.statusText = i18n.tr("Server answered HTTP %1").arg(status)
            kodiInstanceEditor.statusIsError = !(status === 200 && parsed && !parsed.error)
        }
        var headers = "Content-Type: application/json"
        if (payload.user.length > 0 || payload.password.length > 0)
            headers += "\nAuthorization: Basic " + Qt.btoa(payload.user + ":" + payload.password)
        NetworkHelper.sendRequest(tag, "POST", endpoint(),
            JSON.stringify({ jsonrpc: "2.0", id: 1, method: "JSONRPC.Ping", params: {} }),
            headers)
    }

    Connections {
        target: NetworkHelper
        function onRequestFinished(tag, status, body) {
            if (kodiInstanceEditor.requestCallbacks[tag]) {
                var callback = kodiInstanceEditor.requestCallbacks[tag]
                delete kodiInstanceEditor.requestCallbacks[tag]
                callback(status, body)
            }
        }
    }

    Component.onCompleted: fillFields()

    // NB: the Dialog places its children in a Column: vertical anchors
    // (anchors.fill, centerIn...) are forbidden there and collapse the
    // content. The scrollable area therefore gets an explicit size.
    Flickable {
        width: kodiInstanceEditor.width
        height: units.gu(30)
        contentHeight: editorColumn.height
        contentWidth: width
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: editorColumn
            width: parent.width
            spacing: units.gu(1)

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                color: "#AEA79F"
                font.pixelSize: units.gu(1.6)
                text: i18n.tr("In Kodi, enable Settings → Services → Control → Allow remote control via HTTP.")
            }

            Label {
                width: parent.width
                color: "#FFFFFF"
                text: i18n.tr("Name")
            }
            LauncherTextField {
                id: nameField
                width: parent.width
                placeholderText: i18n.tr("Living room")
                inputMethodHints: Qt.ImhNoPredictiveText
            }

            Label {
                width: parent.width
                color: "#FFFFFF"
                text: i18n.tr("Host or IP address")
            }
            LauncherTextField {
                id: hostField
                width: parent.width
                placeholderText: "192.168.1.10"
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            }

            Row {
                width: parent.width
                spacing: units.gu(1.5)

                Column {
                    // Port keeps most of the line; the switch block is its
                    // natural width, so both stay aligned with the fields
                    // above.
                    width: parent.width - httpsBlock.width - parent.spacing
                    spacing: units.gu(0.3)

                    Label { color: "#FFFFFF"; text: i18n.tr("Port") }
                    LauncherTextField {
                        id: portField
                        width: parent.width
                        text: "8080"
                        inputMethodHints: Qt.ImhDigitsOnly
                        validator: IntValidator { bottom: 1; top: 65535 }
                    }
                }

                Row {
                    id: httpsBlock
                    spacing: units.gu(0.5)
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: units.gu(0.8)

                    Switch {
                        id: httpsSwitch
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "HTTPS"
                        color: "#FFFFFF"
                    }
                }
            }

            Label {
                width: parent.width
                color: "#FFFFFF"
                text: i18n.tr("Username")
            }
            LauncherTextField {
                id: userField
                width: parent.width
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            }

            Item {
                width: parent.width
                height: passwordField.height

                LauncherTextField {
                    id: passwordField
                    anchors {
                        left: parent.left
                        right: revealButton.left
                        rightMargin: units.gu(1)
                    }
                    width: parent.width
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase
                }

                // Reveal action of the password field.
                Label {
                    id: revealButton
                    anchors {
                        right: parent.right
                        rightMargin: units.gu(1)
                        verticalCenter: parent.verticalCenter
                    }
                    text: passwordField.echoMode === TextInput.Password
                          ? i18n.tr("Show") : i18n.tr("Hide")
                    color: "#E95420"
                    font.pixelSize: units.gu(1.8)

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -units.gu(1)
                        onClicked: {
                            passwordField.echoMode =
                                passwordField.echoMode === TextInput.Password
                                ? TextInput.Normal : TextInput.Password
                        }
                    }
                }
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                color: "#AEA79F"
                font.pixelSize: units.gu(1.5)
                visible: !httpsSwitch.checked
                text: i18n.tr("The HTTP connection is not encrypted. Use it only on your local network.")
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: text.length > 0
                color: kodiInstanceEditor.statusIsError ? "#E95420" : "#AEA79F"
                text: kodiInstanceEditor.statusText
            }

            Item { width: parent.width; height: units.gu(0.5) }

            // Two rows: on a phone-width dialog the three buttons cannot
            // share one line ("Test connection" alone takes most of it).
            Button {
                width: parent.width
                text: i18n.tr("Test connection")
                color: "#E95420"
                enabled: !kodiInstanceEditor.testing
                onClicked: kodiInstanceEditor.testConnection()
            }

            Item {
                width: parent.width
                height: units.gu(4)

                Button {
                    anchors.left: parent.left
                    height: units.gu(4)
                    width: (parent.width - units.gu(1)) / 2
                    text: i18n.tr("Cancel")
                    color: Theme.palette.normal.overlaySecondaryText
                    onClicked: PopupUtils.close(kodiInstanceEditor)
                }
                Button {
                    anchors.right: parent.right
                    height: units.gu(4)
                    width: (parent.width - units.gu(1)) / 2
                    text: i18n.tr("Save")
                    enabled: SecureStore.keyReady()
                           || passwordField.text.length === 0
                    onClicked: kodiInstanceEditor.save()
                }
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: !SecureStore.keyReady()
                color: "#AEA79F"
                font.pixelSize: units.gu(1.5)
                text: i18n.tr("Secrets cannot be encrypted on this device: leave the password empty.")
            }

            Item { width: parent.width; height: units.gu(1) }
        }
    }
}
