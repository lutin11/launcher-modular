import QtQuick 2.12
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import NetworkHelper 1.0
import SecureStore 1.0
import "../../components"
import "../../helpers/UrlGuard.js" as UrlGuard
import "../../helpers/HttpAuth.js" as HttpAuth

// Settings of one TVHeadend page. Passwords are encrypted by SecureStore when
// setPageConfig() writes the page configuration.
SettingsPage {
    id: pageSettings

    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string tvheadendPageName: i18n.tr("tvheadend")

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
        // Le repli « avant les uid » est resolu par identite : une page
        // deplacee ou decalee doit relire ses donnees a elle.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        if (data && typeof data === "object")
            return data
        return ({})
    }

    function loadConfig() {
        var config = pageConfig()
        serverField.text = config.tvheadendUrl || ""
        userField.text = config.tvheadendUser || ""
        passwordField.text = config.tvheadendPassword || ""
        hoursField.text = String(config.tvheadendHours || 6)
        channelsField.text = String(config.tvheadendChannels || 12)
    }

    function saveConfig() {
        var hours = Math.max(1, Math.min(48, parseInt(hoursField.text) || 6))
        var channels = Math.max(1, Math.min(200, parseInt(channelsField.text) || 12))
        // Without a usable encryption key, keep the previously stored password
        // rather than writing a plain-text one (see the Kodi settings).
        if (passwordField.text.length > 0 && !SecureStore.keyReady()) {
            statusText = i18n.tr("Secrets cannot be encrypted on this device. The password was not saved.")
            statusIsError = true
            launchermodular.setPageConfig(pageUid, {
                "tvheadendUrl": serverField.text.trim().replace(/\/+$/, ""),
                "tvheadendUser": userField.text,
                "tvheadendPassword": pageConfig().tvheadendPassword || "",
                "tvheadendHours": hours,
                "tvheadendChannels": channels
            })
            return
        }
        launchermodular.setPageConfig(pageUid, {
            "tvheadendUrl": serverField.text.trim().replace(/\/+$/, ""),
            "tvheadendUser": userField.text,
            "tvheadendPassword": passwordField.text,
            "tvheadendHours": hours,
            "tvheadendChannels": channels
        })
    }

    function testConnection() {
        if (testing)
            return
        testing = true
        statusText = i18n.tr("Testing…")
        statusIsError = false
        testCounter++
        var tag = "tvheadend-test-" + testCounter
        testCallbacks[tag] = function (status, body) {
            testing = false
            if (status === 200)
                statusText = i18n.tr("Connection successful")
            else if (status === 401)
                statusText = i18n.tr("Authentication failed")
            else if (status === 0)
                statusText = i18n.tr("Network error")
            else
                statusText = i18n.tr("Server answered HTTP %1").arg(status)
            statusIsError = status !== 200
        }
        var headers = ""
        if (userField.text.length > 0 || passwordField.text.length > 0)
            headers = HttpAuth.authLine(userField.text, passwordField.text)
        NetworkHelper.sendRequest(tag, "GET",
            serverField.text.trim().replace(/\/+$/, "") + "/api/serverinfo", "", headers)
    }

    Connections {
        target: NetworkHelper
        onRequestFinished: {
            if (testCallbacks[tag]) {
                var callback = testCallbacks[tag]
                delete testCallbacks[tag]
                callback(status, body)
            }
        }
    }

    headerTitle: i18n.tr("TVHeadend settings")
    backHandler: function() {
        saveConfig()
        pageStack.pop()
    }

    Component.onCompleted: loadConfig()

    SettingsSection {
        title: i18n.tr("TVHeadend 4.3")
        description: i18n.tr("Server URL and EPG window. The guide uses /api/epg/events/grid; recordings use the DVR API.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.2)

                Label { text: i18n.tr("Server URL"); color: "#FFFFFF" }
                LauncherTextField {
                    id: serverField
                    width: parent.width
                    placeholderText: "http://tvheadend:9981"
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
                    rightPadding: units.gu(4)
                    // The eye (inside the field, right) toggles clear text.
                    echoMode: passwordReveal.shown ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                    PasswordReveal { id: passwordReveal }
                }

                Label {
                    width: parent.width
                    visible: pageSettings.insecureCredentials
                    wrapMode: Text.WordWrap
                    color: "#E95420"
                    text: i18n.tr("Credentials would be sent unencrypted. Use an https address, or a password dedicated to this device.")
                }

                Label { text: i18n.tr("Hours shown"); color: "#FFFFFF" }
                LauncherTextField {
                    id: hoursField
                    width: parent.width
                    inputMethodHints: Qt.ImhDigitsOnly
                }

                Label { text: i18n.tr("Maximum channels"); color: "#FFFFFF" }
                LauncherTextField {
                    id: channelsField
                    width: parent.width
                    inputMethodHints: Qt.ImhDigitsOnly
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
