import QtQuick 2.12
import QtQuick.Controls 2.2
import Qt.labs.settings 1.0
import Qt.labs.folderlistmodel 2.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItemHeader
import Lomiri.Components.Themes 1.3
import QtQuick.Layouts 1.12
import SecureStore 1.0
import "../../components"
import "../../helpers/UrlGuard.js" as UrlGuard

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

    function davUrl() {
        var base = serverUrlField.text.replace(/\/+$/, "")
        return base + "/remote.php/dav/files/" + encodeURIComponent(usernameField.text) + "/"
    }

    function testConnexion() {
        loading = true
        testSucced = ""
        errorMessage = ""

        var xhr = new XMLHttpRequest()
        xhr.open("PROPFIND", davUrl())
        xhr.setRequestHeader("Depth", "1")
        xhr.setRequestHeader("Content-Type", "application/xml; charset=utf-8")
        xhr.setRequestHeader("Authorization", "Basic " + Qt.btoa(usernameField.text + ":" + appPasswordField.text))

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            // The settings page is pushed on the pageStack and destroyed on
            // pop: a test still in flight when the user leaves must stop here
            // (Qt 5.12: "TypeError: Value is null and could not be converted
            // to an object" writing through a destroyed id).
            if (!pageSettingsNextcloudFolders) return
            pageSettingsNextcloudFolders.loading = false

            if (xhr.status === 207) {
                pageSettingsNextcloudFolders.testSucced = i18n.tr("Success !")
            } else if (xhr.status === 401) {
                pageSettingsNextcloudFolders.errorMessage = i18n.tr("Authentication failed. Check username/app password.")
            } else if (xhr.status === 0) {
                pageSettingsNextcloudFolders.errorMessage = i18n.tr("Network error. Check server URL and connectivity.")
            } else {
                pageSettingsNextcloudFolders.errorMessage = i18n.tr("Error %1 while loading folder.").arg(xhr.status)
            }
            if (pageSettingsNextcloudFolders.errorMessage !== "") {
                pageSettingsNextcloudFolders.testSucced = i18n.tr("Failed")
                if (DEBUG_MODE) console.log(pageSettingsNextcloudFolders.errorMessage)
            }
        }

        var body = '<?xml version="1.0" encoding="utf-8" ?>' +
            '<d:propfind xmlns:d="DAV:">' +
            '<d:prop><d:resourcetype/><d:displayname/></d:prop>' +
            '</d:propfind>'
        xhr.send(body)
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
