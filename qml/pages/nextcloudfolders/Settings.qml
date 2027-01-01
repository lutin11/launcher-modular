import QtQuick 2.12
import QtQuick.Controls 2.2
import Qt.labs.settings 1.0
import Qt.labs.folderlistmodel 2.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItemHeader
import Lomiri.Components.Themes 1.3
import QtQuick.Layouts 1.12
import SecureStore 1.0
import NetworkHelper 1.0
import "../../components"
import "../../helpers/UrlGuard.js" as UrlGuard
import "../../helpers/HttpAuth.js" as HttpAuth
import "../../helpers/WebDav.js" as WebDav

// Settings of one "Nextcloud folders" page.
//
// The account is stored in the page data (pageIndex, injected by
// Pagemanagement), so two folder pages can use two different accounts. The
// global settings are only a fallback: a page without its own account keeps
// the historic behaviour.
Page {
    id: pageSettingsNextcloudFolders

    property string nextcloudPageName: i18n.tr("nextcloudFolders") // do not remove, use pour Po files
    property int pageIndex: -1
    // Stable page identifier (injected by Pagemanagement).
    property string pageUid: ""
    property string pageName: ""

    property string testSucced: i18n.tr("Test it !")
    property bool loading: false
    property string errorMessage: ""

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        // Legacy: pages created before the uid stored their account here.
        // Le repli « avant les uid » est resolu par identite : une page
        // deplacee ou decalee doit relire ses donnees a elle.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        data = launchermodular.revealSecrets(data, "data")
        if (data && typeof data === "object")
            return data
        return ({})
    }

    function loadConfig() {
        var config = pageConfig()
        serverUrlField.text = config.nextcloudUrl || launchermodular.settings.nextcloudUrl || ""
        usernameField.text = config.nextcloudUser || launchermodular.settings.nextcloudUser || ""
        appPasswordField.text = config.nextcloudPassword || launchermodular.getNextcloudPassword() || ""
        basePathField.text = config.nextcloudBasePath || launchermodular.settings.nextcloudBasePath || "/"
    }

    // Without a page context (never reached from Pagemanagement) the global
    // settings are updated, as before.
    function saveConfig() {
        // Without a usable encryption key, keep the previously stored password
        // rather than writing a plain-text one (see the Kodi settings).
        var password = appPasswordField.text
        if (password.length > 0 && !SecureStore.keyReady()) {
            errorMessage = i18n.tr("Secrets cannot be encrypted on this device. The password was not saved.")
            password = pageConfig().nextcloudPassword || launchermodular.getNextcloudPassword() || ""
        }
        var config = {
            "nextcloudUrl": serverUrlField.text,
            "nextcloudUser": usernameField.text,
            "nextcloudPassword": password,
            "nextcloudBasePath": basePathField.text.length > 0 ? basePathField.text : "/"
        }
        if (pageUid.length > 0) {
            launchermodular.setPageConfig(pageUid, config)
        } else if (pageIndex >= 0 && pageIndex < launchermodular.pageModel.count) {
            // No stable uid: keep the legacy page data for this page. The
            // password is encrypted before it is written.
            launchermodular.pageModel.setProperty(pageIndex, "data",
                launchermodular.protectSecrets(config, "data"))
        } else {
            launchermodular.settings.nextcloudUrl = serverUrlField.text
            launchermodular.settings.nextcloudUser = usernameField.text
            launchermodular.setNextcloudPassword(appPasswordField.text)
            launchermodular.settings.nextcloudBasePath = basePathField.text.length > 0 ? basePathField.text : "/"
        }
        // A configuration the user just wrote has to show its result: the page
        // no longer queries the server because it appeared (the engine decides),
        // so the save says so. The key is the one the page holds, which is why
        // the engine builds it rather than it being spelled out in two files.
        if (pageUid.length > 0)
            launchermodular.dataSync.now(launchermodular.dataSync.foldersKey(pageUid))
    }

    Component.onCompleted: loadConfig()

    // Callbacks of the NetworkHelper requests, by tag (same pattern as the
    // folder page and qml/pages/notes/NextcloudNotes.qml). The tag is
    // prefixed per instance so this test cannot collide with a request the
    // folder page or another settings page has in flight.
    property var callbacks: ({})
    property int requestCounter: 0
    property string instanceTag: Math.random().toString(36).substring(2, 8)

    // Written in the "onSignal:" style, not "function onSignal()": the
    // inline syntax exists only from Qt 5.15 and connects silently with no
    // effect under Qt 5.12 (ubuntu-sdk-20.04). The connection is a child of
    // this page: popped, it dies with it, and a test still in flight stops
    // there instead of writing through a destroyed id (the Qt 5.12 crash
    // "Value is null and could not be converted to an object" the old
    // XMLHttpRequest guard was there for).
    property var network: Connections {
        target: NetworkHelper
        onRequestFinished: {
            var callback = pageSettingsNextcloudFolders.callbacks[tag]
            if (callback) {
                delete pageSettingsNextcloudFolders.callbacks[tag]
                callback(status, body)
            }
        }
    }

    function davUrl() {
        return WebDav.davUrl(serverUrlField.text, usernameField.text, "/")
    }

    function testConnexion() {
        loading = true
        testSucced = ""
        errorMessage = ""

        var body = '<?xml version="1.0" encoding="utf-8" ?>' +
            '<d:propfind xmlns:d="DAV:">' +
            '<d:prop><d:resourcetype/><d:displayname/></d:prop>' +
            '</d:propfind>'
        // PROPFIND through NetworkHelper instead of XMLHttpRequest: bounded
        // by the plugin's 30 s deadline, and an unreachable server or a
        // timeout comes back as status 0. The plugin keeps the Basic header
        // off the wire and answers the server's challenge with it (see
        // plugins/NetworkHelper/networkhelper.cpp).
        pageSettingsNextcloudFolders.requestCounter++
        var tag = "nextcloud-folders-settings-" + pageSettingsNextcloudFolders.instanceTag
                + ":PROPFIND:" + pageSettingsNextcloudFolders.requestCounter
        pageSettingsNextcloudFolders.callbacks[tag] = function(status, text) {
            pageSettingsNextcloudFolders.loading = false

            if (status === 207 && WebDav.isMultistatus(text)) {
                pageSettingsNextcloudFolders.testSucced = i18n.tr("Success !")
            } else if (status === 207) {
                // 207 with no body, or one that is not a WebDAV multistatus:
                // the server answered, but not with something readable.
                pageSettingsNextcloudFolders.errorMessage = i18n.tr("The server sent an unreadable answer.")
            } else if (status === 401) {
                pageSettingsNextcloudFolders.errorMessage = i18n.tr("Authentication failed. Check username/app password.")
            } else if (status === 0) {
                pageSettingsNextcloudFolders.errorMessage = i18n.tr("Network error. Check server URL and connectivity.")
            } else {
                pageSettingsNextcloudFolders.errorMessage = i18n.tr("Error %1 while loading folder.").arg(status)
            }
            if (pageSettingsNextcloudFolders.errorMessage !== "") {
                pageSettingsNextcloudFolders.testSucced = i18n.tr("Failed")
                // Only the message is logged, never the credentials the
                // test was sent with (AGENTS.md, known sensitive points).
                if (DEBUG_MODE) console.log(pageSettingsNextcloudFolders.errorMessage)
            }
        }
        NetworkHelper.sendRequest(tag, "PROPFIND", pageSettingsNextcloudFolders.davUrl(), body,
                                  HttpAuth.authLine(usernameField.text, appPasswordField.text)
                                  + "\nDepth: 1\nContent-Type: application/xml; charset=utf-8")
    }

    header: PageHeader {
        id: headerNextcloudSettings
        title: i18n.tr("Settings Page")
        leadingActionBar.actions: [
            Action {
                iconName: "back"
                text: i18n.tr("Back")
                onTriggered: {
                    pageSettingsNextcloudFolders.saveConfig()
                    pageStack.pop()
                }
            }
        ]
    }

    Rectangle {
        id: nextcloudSettings
        anchors.fill: parent
        color: "#111111"
        anchors.topMargin: units.gu(6)
        height: units.gu(60)

        Flickable {
            id: nextcloudFlickableSettings
            anchors.fill: parent
            flickableDirection: Flickable.VerticalFlick
            clip: true

            Column {
                id: settingsColumn
                width: parent.width
                anchors.topMargin: units.gu(2)
                spacing: units.gu(2)

                ListItemHeader.Header {
                    width: parent.width
                    text: "<font color=\"#ffffff\">"
                          + i18n.tr("Settings for 'Nextcloud folders' page")
                          + "</font>"
                }

                Column {
                    width: parent.width - units.gu(4)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("Server URL")
                        color: "#FFFFFF"
                    }
                    LauncherTextField {
                        id: serverUrlField
                        width: parent.width
                        placeholderText: "https://cloud.example.com"
                        inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText
                    }
                }

                Column {
                    width: parent.width - units.gu(4)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("Username")
                        color: "#FFFFFF"
                    }
                    LauncherTextField {
                        id: usernameField
                        width: parent.width
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    }
                }

                Column {
                    width: parent.width - units.gu(4)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("App password")
                        color: "#FFFFFF"
                    }
                    LauncherTextField {
                        id: appPasswordField
                        width: parent.width
                        rightPadding: units.gu(4)
                        // The eye (inside the field, right) toggles clear text.
                        echoMode: appPasswordReveal.shown ? TextInput.Normal : TextInput.Password
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                        PasswordReveal { id: appPasswordReveal }
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        color: "#AEA79F"
                        text: i18n.tr("Use a dedicated app password (Nextcloud Settings → Security → Devices & sessions), not your main account password. It can be revoked independently at any time.")
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        color: "#E95420"
                        visible: serverUrlField.text.trim().toLowerCase().indexOf("http://") === 0
                                 && !UrlGuard.isLocalHostUrl(serverUrlField.text.trim())
                        text: i18n.tr("This server is reached over unencrypted http: the credentials and the files would be readable in transit. Use an https address.")
                    }
                }

                Column {
                    width: parent.width - units.gu(4)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("Starting folder")
                        color: "#FFFFFF"
                    }
                    LauncherTextField {
                        id: basePathField
                        width: parent.width
                        placeholderText: "/"
                        inputMethodHints: Qt.ImhNoPredictiveText
                    }
                }

                Row {
                    width: parent.width - units.gu(4)
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: units.gu(1)

                    Button {
                        id: testConnexionButton
                        height: units.gu(4)
                        width: (parent.width/2)-units.gu(2)
                        color: "#0E8420"
                        text: i18n.tr("Save and test")
                        onClicked: {
                            pageSettingsNextcloudFolders.saveConfig()
                            pageSettingsNextcloudFolders.testConnexion()
                        }
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        color: "#FFFFFF"
                        width: parent.width / 2
                        wrapMode: Text.WordWrap
                        text: pageSettingsNextcloudFolders.errorMessage.length > 0
                              ? pageSettingsNextcloudFolders.errorMessage
                              : pageSettingsNextcloudFolders.testSucced
                    }
                }
            }
        }

        ActivityIndicator {
            anchors.centerIn: parent
            running: pageSettingsNextcloudFolders.loading
            visible: pageSettingsNextcloudFolders.loading
        }
    }
}
