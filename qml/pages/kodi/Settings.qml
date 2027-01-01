import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0
import SecureStore 1.0
import "../../components"
import "../../helpers/HttpAuth.js" as HttpAuth
import "."
import "KodiConfig.js" as KodiConfig

// Settings of a Kodi page: management of the instances it can control
// (create, edit, delete). The editor used to be a modal dialog; its content
// now lives on this page, in the same look as the Nextcloud calendar
// settings: the list of the configurations, then the connection card of the
// selected one. The page itself shows the same list and connects to an
// instance on demand; this page is also what the page management and the
// context gear open (contract: pages/kodi/Settings.qml).
SettingsPage {
    id: pageSettings

    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string kodiPageName: i18n.tr("kodi")

    property var instances: []
    property string activeId: ""
    property string pendingDeleteId: ""
    property string statusText: ""
    property bool statusIsError: false

    // Inline edition of one instance: formOpen drives the connection card,
    // formInstance is the revealed instance (null when adding a new one).
    property bool formOpen: false
    property var formInstance: null
    // Set by the Kodi page when it asks to open the form directly
    // (its "+ Add a configuration" button and the edit of a row lead here).
    property bool requestAdd: false
    property string requestEditId: ""

    // Connection test (same exchange as the former dialog: one JSONRPC.Ping).
    property bool testing: false
    property int requestCounter: 0
    property var requestCallbacks: ({})

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        // Le repli « avant les uid » est resolu par identite : une page
        // deplacee ou decalee doit relire ses donnees a elle.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        if (data && typeof data === "object")
            return data
        return ({})
    }

    function reloadInstances() {
        var loaded = KodiConfig.fromConfig(pageConfig())
        instances = loaded.instances
        activeId = loaded.activeId
    }

    function persistInstances() {
        if (pageUid.length === 0)
            return
        launchermodular.setPageConfig(pageUid,
            KodiConfig.toConfig(instances, activeId))
    }

    function saveInstance(payload) {
        var list = instances.slice()
        var found = false
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === payload.id) {
                // Without a usable encryption key the password cannot be
                // stored: keep the one already saved for this instance.
                var password = payload.password
                if (password.length > 0 && !SecureStore.keyReady()) {
                    password = list[i].password || ""
                    statusText = i18n.tr("Secrets cannot be encrypted on this device. The password was not saved.")
                    statusIsError = true
                }
                list[i] = {
                    "id": list[i].id,
                    "name": payload.name,
                    "host": payload.host,
                    "port": payload.port,
                    "https": payload.https,
                    "user": payload.user,
                    "password": password
                }
                found = true
                break
            }
        }
        if (!found) {
            list.push({
                "id": KodiConfig.newId(),
                "name": payload.name,
                "host": payload.host,
                "port": payload.port,
                "https": payload.https,
                "user": payload.user,
                "password": SecureStore.keyReady() ? payload.password : ""
            })
        }
        instances = list
        if (activeId.length === 0)
            activeId = list[list.length - 1].id
        persistInstances()
    }

    function deleteInstance(id) {
        var list = []
        for (var i = 0; i < instances.length; i++) {
            if (instances[i].id !== id)
                list.push(instances[i])
        }
        instances = list
        if (activeId === id)
            activeId = list.length > 0 ? list[0].id : ""
        persistInstances()
    }

    // ------------------------------------------------------------------
    // Inline editor: filling, validating and saving the connection card
    // ------------------------------------------------------------------

    function openForm(instanceOrNull) {
        formInstance = instanceOrNull
        if (instanceOrNull) {
            formNameField.text = instanceOrNull.name || ""
            formHostField.text = instanceOrNull.host || ""
            formPortField.text = instanceOrNull.port || "8080"
            formHttpsSwitch.checked = instanceOrNull.https === true
            formUserField.text = instanceOrNull.user || ""
            formPasswordField.text = instanceOrNull.password || ""
        } else {
            formNameField.text = ""
            formHostField.text = ""
            formPortField.text = "8080"
            formHttpsSwitch.checked = false
            formUserField.text = ""
            formPasswordField.text = ""
        }
        statusText = ""
        statusIsError = false
        formOpen = true
    }

    function closeForm() {
        formOpen = false
        formInstance = null
    }

    function currentPayload() {
        return {
            "id": pageSettings.formInstance ? pageSettings.formInstance.id : "",
            "name": formNameField.text.trim(),
            "host": formHostField.text.trim(),
            "port": formPortField.text.trim(),
            "https": formHttpsSwitch.checked,
            "user": formUserField.text,
            "password": formPasswordField.text
        }
    }

    // Returns true when the fields can be used; sets the status otherwise.
    function validate(payload) {
        if (payload.name.length === 0) {
            statusText = i18n.tr("Enter a name for this Kodi.")
            statusIsError = true
            return false
        }
        if (payload.host.length === 0) {
            statusText = i18n.tr("Enter the address or IP of Kodi.")
            statusIsError = true
            return false
        }
        if (payload.port.length === 0 || isNaN(Number(payload.port))
                || Number(payload.port) < 1 || Number(payload.port) > 65535) {
            statusText = i18n.tr("The port must be a number between 1 and 65535.")
            statusIsError = true
            return false
        }
        return true
    }

    function saveForm() {
        var payload = currentPayload()
        if (!validate(payload))
            return
        saveInstance(payload)
        closeForm()
    }

    function endpoint() {
        var payload = currentPayload()
        var scheme = payload.https ? "https://" : "http://"
        return scheme + payload.host + ":" +
               (payload.port.length > 0 ? payload.port : (payload.https ? "443" : "8080")) +
               "/jsonrpc"
    }

    function testConnection() {
        if (testing)
            return
        var payload = currentPayload()
        if (payload.host.length === 0) {
            statusText = i18n.tr("Enter the address or IP of Kodi.")
            statusIsError = true
            return
        }
        testing = true
        statusText = i18n.tr("Testing…")
        statusIsError = false
        requestCounter++
        var tag = "kodi-settings-" + requestCounter
        requestCallbacks[tag] = function (status, body) {
            testing = false
            var parsed = null
            try { parsed = JSON.parse(body) } catch (error) { parsed = null }
            if (status === 200 && parsed && !parsed.error)
                statusText = i18n.tr("Connection successful")
            else if (status === 401)
                statusText = i18n.tr("Authentication failed")
            else if (status === 0)
                statusText = i18n.tr("Network error")
            else if (parsed && parsed.error)
                statusText = parsed.error.message || i18n.tr("Kodi refused the request")
            else
                statusText = i18n.tr("Server answered HTTP %1").arg(status)
            statusIsError = !(status === 200 && parsed && !parsed.error)
        }
        var headers = "Content-Type: application/json"
        if (payload.user.length > 0 || payload.password.length > 0)
            headers += "\n" + HttpAuth.authLine(payload.user, payload.password)
        NetworkHelper.sendRequest(tag, "POST", endpoint(),
            JSON.stringify({ jsonrpc: "2.0", id: 1, method: "JSONRPC.Ping", params: {} }),
            headers)
    }

    Connections {
        target: NetworkHelper
        onRequestFinished: {
            if (pageSettings.requestCallbacks[tag]) {
                var callback = pageSettings.requestCallbacks[tag]
                delete pageSettings.requestCallbacks[tag]
                callback(status, body)
            }
        }
    }

    Component {
        id: deleteInstanceDialog
        Dialog {
            id: deleteInstanceDialogue
            title: i18n.tr("Delete configuration")
            text: {
                var inst = KodiConfig.byId(pageSettings.instances, pageSettings.pendingDeleteId)
                return inst && inst.name.length > 0
                       ? i18n.tr("Remove %1?").arg(inst.name)
                       : i18n.tr("Remove this Kodi configuration?")
            }

            // Buttons wrapped in an Item: the Dialog's implicit Column
            // refuses anchored children, which broke their hit-testing.
            Item {
                width: parent.width
                height: units.gu(4)

                Button {
                    anchors.left: parent.left
                    height: units.gu(4)
                    width: (parent.width/2)-units.gu(2)
                    text: i18n.tr("Delete")
                    color: Theme.palette.normal.negative
                    onClicked: {
                        pageSettings.deleteInstance(pageSettings.pendingDeleteId)
                        pageSettings.pendingDeleteId = ""
                        if (pageSettings.formOpen)
                            pageSettings.closeForm()
                        PopupUtils.close(deleteInstanceDialogue)
                    }
                }
                Button {
                    anchors.right: parent.right
                    height: units.gu(4)
                    width: (parent.width/2)-units.gu(2)
                    text: i18n.tr("Cancel")
                    onClicked: {
                        pageSettings.pendingDeleteId = ""
                        PopupUtils.close(deleteInstanceDialogue)
                    }
                }
            }
        }
    }

    headerTitle: i18n.tr("Kodi settings")

    Component.onCompleted: {
        reloadInstances()
        // The Kodi page can ask to open the form directly (add a new
        // configuration, or edit one of its rows).
        if (requestEditId.length > 0) {
            var target = KodiConfig.byId(instances, requestEditId)
            if (target)
                openForm(target)
        } else if (requestAdd) {
            openForm(null)
        }
    }

    // ---------------------------------------------------------------
    // Configurations list (same cards as the calendar accounts)
    // ---------------------------------------------------------------
    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        text: i18n.tr("Configurations")
        color: "#FFFFFF"
        font.pixelSize: units.gu(2.2)
        font.bold: true
    }

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        wrapMode: Text.WordWrap
        color: "#AEA79F"
        font.pixelSize: units.gu(1.4)
        text: i18n.tr("Kodi this page can control. Choose a configuration to "
                      + "edit its connection, or add a new one.")
    }

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        wrapMode: Text.WordWrap
        color: "#AEA79F"
        font.pixelSize: units.gu(1.4)
        text: i18n.tr("In Kodi, enable Settings → Services → Control → "
                      + "Allow remote control via HTTP.")
    }

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        wrapMode: Text.WordWrap
        visible: pageSettings.instances.length === 0 && !pageSettings.formOpen
        color: "#FFFFFF"
        text: i18n.tr("No Kodi configured yet. Add one to control it from this page.")
    }

    Repeater {
        model: pageSettings.instances
        Rectangle {
            width: pageSettings.width - units.gu(4)
            anchors.horizontalCenter: parent.horizontalCenter
            height: units.gu(7)
            radius: units.gu(0.6)
            color: pageSettings.formOpen
                   && pageSettings.formInstance
                   && pageSettings.formInstance.id === modelData.id
                   ? "#26E95420" : "#14FFFFFF"
            border.width: 1
            border.color: pageSettings.formOpen
                          && pageSettings.formInstance
                          && pageSettings.formInstance.id === modelData.id
                          ? "#E95420" : "#26FFFFFF"

            Icon {
                id: kodiRowIcon
                anchors.left: parent.left
                anchors.leftMargin: units.gu(1.5)
                anchors.verticalCenter: parent.verticalCenter
                width: units.gu(2.5)
                height: width
                source: "assets/icon.svg"
                // Decoration: the row text says what this is.
                Accessible.ignored: true
            }

            Column {
                anchors.left: kodiRowIcon.right
                anchors.leftMargin: units.gu(1.5)
                anchors.right: kodiRowChevron.left
                anchors.rightMargin: units.gu(1)
                anchors.verticalCenter: parent.verticalCenter
                spacing: units.gu(0.2)

                Label {
                    width: parent.width
                    elide: Text.ElideRight
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.6)
                    text: (modelData.name && modelData.name.length > 0)
                          ? modelData.name : i18n.tr("Kodi")
                }
                Label {
                    width: parent.width
                    elide: Text.ElideRight
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.2)
                    text: modelData.host + ":" + modelData.port
                          + (modelData.https ? " (HTTPS)" : "")
                          + (modelData.id === pageSettings.activeId
                             ? " — " + i18n.tr("active") : "")
                }
            }

            Icon {
                id: kodiRowChevron
                anchors.right: parent.right
                anchors.rightMargin: units.gu(1.5)
                anchors.verticalCenter: parent.verticalCenter
                width: units.gu(2)
                height: width
                name: "go-next"
                color: "#AEA79F"
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (pageSettings.formOpen && pageSettings.formInstance
                            && pageSettings.formInstance.id === modelData.id)
                        pageSettings.closeForm()
                    else
                        pageSettings.openForm(modelData)
                }
            }
        }
    }

    Button {
        width: pageSettings.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        height: units.gu(4.5)
        text: i18n.tr("Add a configuration")
        onClicked: {
            if (pageSettings.formOpen)
                pageSettings.closeForm()
            pageSettings.openForm(null)
        }
    }

    // ---------------------------------------------------------------
    // Connection card of the selected configuration (editor content)
    // ---------------------------------------------------------------
    Rectangle {
        width: pageSettings.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        visible: pageSettings.formOpen
        height: connectionColumn.height + units.gu(3)
        radius: units.gu(0.6)
        color: "#1A1A1A"
        border.width: 1
        border.color: "#33FFFFFF"

        Column {
            id: connectionColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: units.gu(1.5)
            spacing: units.gu(1.2)

            Item {
                width: parent.width
                height: units.gu(4)

                Label {
                    anchors.left: parent.left
                    anchors.right: closeFormIcon.left
                    anchors.rightMargin: units.gu(1)
                    anchors.verticalCenter: parent.verticalCenter
                    text: pageSettings.formInstance
                          ? i18n.tr("Kodi settings") : i18n.tr("New Kodi configuration")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.7)
                    font.bold: true
                    elide: Text.ElideRight
                }

                Icon {
                    id: closeFormIcon
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: units.gu(2.5)
                    height: width
                    name: "close"
                    color: "#AEA79F"
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: units.gu(-1)
                        onClicked: pageSettings.closeForm()
                    }
                }
            }

            Label {
                text: i18n.tr("Name")
                color: "#FFFFFF"
                font.pixelSize: units.gu(1.4)
            }
            LauncherTextField {
                id: formNameField
                width: parent.width
                placeholderText: i18n.tr("Living room")
                inputMethodHints: Qt.ImhNoPredictiveText
            }

            Label {
                text: i18n.tr("Host or IP address")
                color: "#FFFFFF"
                font.pixelSize: units.gu(1.4)
            }
            LauncherTextField {
                id: formHostField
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
                        id: formPortField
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
                        id: formHttpsSwitch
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
                text: i18n.tr("Username")
                color: "#FFFFFF"
                font.pixelSize: units.gu(1.4)
            }
            LauncherTextField {
                id: formUserField
                width: parent.width
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            }

            Label {
                text: i18n.tr("Password")
                color: "#FFFFFF"
                font.pixelSize: units.gu(1.4)
            }
            LauncherTextField {
                id: formPasswordField
                width: parent.width
                rightPadding: units.gu(4)
                // The eye (inside the field, right) toggles clear text, like
                // every password field of the app.
                echoMode: formPasswordReveal.shown ? TextInput.Normal : TextInput.Password
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase
                PasswordReveal { id: formPasswordReveal }
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                color: "#AEA79F"
                font.pixelSize: units.gu(1.2)
                visible: !formHttpsSwitch.checked
                text: i18n.tr("The HTTP connection is not encrypted. Use it only on your local network.")
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: !SecureStore.keyReady()
                color: "#AEA79F"
                font.pixelSize: units.gu(1.2)
                text: i18n.tr("Secrets cannot be encrypted on this device: leave the password empty.")
            }

            // Result of the connection test, or the last validation message.
            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: text.length > 0
                color: pageSettings.statusIsError ? "#E95420" : "#AEA79F"
                text: pageSettings.statusText
            }

            Button {
                width: parent.width
                height: units.gu(4.5)
                text: i18n.tr("Test connection")
                color: "#E95420"
                enabled: !pageSettings.testing
                onClicked: pageSettings.testConnection()
            }

            Row {
                width: parent.width
                height: units.gu(4.5)
                spacing: units.gu(1)

                Button {
                    width: (parent.width - units.gu(1)) / 2
                    height: parent.height
                    color: "#0E8420"
                    text: i18n.tr("Save")
                    enabled: SecureStore.keyReady()
                           || formPasswordField.text.length === 0
                    onClicked: pageSettings.saveForm()
                }
                Button {
                    width: (parent.width - units.gu(1)) / 2
                    height: parent.height
                    text: i18n.tr("Close")
                    onClicked: pageSettings.closeForm()
                }
            }
        }
    }

    // Delete of the configuration being edited (the dialog stays: removing
    // is destructive and the calendar settings ask the same way).
    Button {
        width: pageSettings.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        height: units.gu(4)
        color: "#C7162B"
        text: i18n.tr("Remove this configuration")
        visible: pageSettings.formOpen && pageSettings.formInstance !== null
        onClicked: {
            pageSettings.pendingDeleteId = pageSettings.formInstance.id
            PopupUtils.open(deleteInstanceDialog)
        }
    }
}
