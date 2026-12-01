import QtQuick 2.12
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import NetworkHelper 1.0
import SecureStore 1.0
import "../../components"
import "../../helpers/UrlGuard.js" as UrlGuard

// Settings of one Kodi remote page. The JSON-RPC endpoint is normally
// /jsonrpc on Kodi's web server.
SettingsPage {
    id: pageSettings

    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string kodiPageName: i18n.tr("kodi")

    property string statusText: ""
    property bool statusIsError: false
    property bool testing: false
    property int testCounter: 0
    property var testCallbacks: ({})

    // Credentials over plain http to a machine outside the local network are
    // readable in transit: warn the user where they type them.
    property bool insecureCredentials:
            serverField.text.trim().toLowerCase().indexOf("http://") === 0
            && (userField.text.length > 0 || passwordField.text.length > 0)
            && !UrlGuard.isLocalHostUrl(serverField.text.trim())

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        if (pageIndex >= 0 && pageIndex < launchermodular.pageModel.count) {
            var data = launchermodular.pageModel.get(pageIndex).data
            if (data && typeof data === "object")
                return data
        }
        return ({})
    }

    function endpoint() {
        var value = serverField.text.trim().replace(/\/+$/, "")
        if (value.length > 0 && !/\/jsonrpc$/i.test(value))
            value += "/jsonrpc"
        return value
    }

    function loadConfig() {
        var config = pageConfig()
        serverField.text = config.kodiUrl || ""
        userField.text = config.kodiUser || ""
        passwordField.text = config.kodiPassword || ""
    }

    function saveConfig() {
        // The password is encrypted by setPageConfig. Without a usable key
        // SecureStore refuses to encrypt: keep the previously stored password
        // instead of writing a plain-text one, and say so.
        if (passwordField.text.length > 0 && !SecureStore.keyReady()) {
            statusText = i18n.tr("Secrets cannot be encrypted on this device. The password was not saved.")
            statusIsError = true
            launchermodular.setPageConfig(pageUid, {
                "kodiUrl": serverField.text.trim().replace(/\/+$/, ""),
                "kodiUser": userField.text,
                "kodiPassword": pageConfig().kodiPassword || ""
            })
            return
        }
        var config = {
            "kodiUrl": serverField.text.trim().replace(/\/+$/, ""),
            "kodiUser": userField.text,
            "kodiPassword": passwordField.text
        }
        launchermodular.setPageConfig(pageUid, config)
    }

    function testConnection() {
        if (testing)
            return
        testing = true
        statusText = i18n.tr("Testing…")
        statusIsError = false
        testCounter++
        var tag = "kodi-test-" + testCounter
        testCallbacks[tag] = function (status, body) {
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
        if (userField.text.length > 0 || passwordField.text.length > 0)
            headers += "\nAuthorization: Basic " + Qt.btoa(userField.text + ":" + passwordField.text)
        NetworkHelper.sendRequest(tag, "POST", endpoint(),
            JSON.stringify({ jsonrpc: "2.0", id: 1, method: "JSONRPC.Ping", params: {} }),
            headers)
    }

    Connections {
        target: NetworkHelper
        function onRequestFinished(tag, status, body) {
            if (testCallbacks[tag]) {
                var callback = testCallbacks[tag]
                delete testCallbacks[tag]
                callback(status, body)
            }
        }
    }

    headerTitle: i18n.tr("Kodi settings")
    backHandler: function() {
        saveConfig()
        pageStack.pop()
    }

    Component.onCompleted: loadConfig()

    SettingsSection {
        title: i18n.tr("Kodi web server")
        description: i18n.tr("Kodi must allow remote control through its web server. The address usually ends with :8080; /jsonrpc is appended automatically.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.2)

                Label { text: i18n.tr("Server URL"); color: "#FFFFFF" }
                LauncherTextField {
                    id: serverField
                    width: parent.width
                    placeholderText: "http://kodi:8080"
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText
                }

                Label { text: i18n.tr("Username (optional)"); color: "#FFFFFF" }
                LauncherTextField {
                    id: userField
                    width: parent.width
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                }

                Label { text: i18n.tr("Password (optional)"); color: "#FFFFFF" }
                LauncherTextField {
                    id: passwordField
                    width: parent.width
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                }

                Label {
                    width: parent.width
                    visible: pageSettings.insecureCredentials
                    wrapMode: Text.WordWrap
                    color: "#E95420"
                    text: i18n.tr("Credentials would be sent unencrypted. Use an https address, or a password dedicated to this device.")
                }

                Row {
                    width: parent.width
                    spacing: units.gu(1)
                    Button {
                        width: (parent.width - units.gu(1)) / 2
                        text: i18n.tr("Test connection")
                        color: "#0E8420"
                        enabled: !testing
                        onClicked: pageSettings.testConnection()
                    }
                    Button {
                        width: (parent.width - units.gu(1)) / 2
                        text: i18n.tr("Save")
                        onClicked: {
                            pageSettings.saveConfig()
                            pageSettings.statusText = i18n.tr("Saved")
                            pageSettings.statusIsError = false
                        }
                    }
                }

                Label {
                    width: parent.width
                    visible: text.length > 0
                    wrapMode: Text.WordWrap
                    color: pageSettings.statusIsError ? "#E95420" : "#AEA79F"
                    text: pageSettings.statusText
                }
            }
        }
    }
}
