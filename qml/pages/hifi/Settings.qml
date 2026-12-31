import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import NetworkHelper 1.0
import SecureStore 1.0
import "../../components"
import "FsApi.js" as FsApi
import "HiFiConfig.js" as HiFiConfig

// Settings of a Hi-Fi page: the devices it can control (add, edit, delete).
// Same shape as the Kodi settings — the list of the configurations, then the
// connection card of the one being edited — because that is the contract the
// page management and the header gear open: pages/hifi/Settings.qml.
//
// Three fields, and each has a measured reason:
//
//   * the address is typed, never discovered: UPnP is closed and SSDP silent on
//     both radios (design §1.4), so nothing announces them on the network;
//   * the code is the device's own « web remote » code. It is saved under the
//     key named "password", which is the one the launcher encrypts;
//   * « Test » says which of the two things is wrong. A radio that is asleep is
//     still reachable, a radio whose code is refused answers, and only a wrong
//     cable answers nothing — three different remedies, so three messages.
SettingsPage {
    id: pageSettings

    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""

    property var instances: []
    property string activeId: ""
    property string pendingDeleteId: ""
    property string statusText: ""
    property bool statusIsError: false

    // Inline edition: formOpen drives the connection card, formInstance is the
    // device revealed in it (null when adding one).
    property bool formOpen: false
    property var formInstance: null
    // Set by the Hi-Fi page when it asks to open the form directly (its
    // « Add a device » button and the pencil of a row lead here).
    property bool requestAdd: false
    property string requestEditId: ""

    // The test walks two requests (the description document, then one reading
    // with the code), one at a time: same reason as the page's queue.
    property bool testing: false
    property int requestCounter: 0
    property var requestCallbacks: ({})

    function pageConfig() {
        if (pageUid.length > 0) {
            var stored = launchermodular.getPageConfig(pageUid)
            if (stored && typeof stored === "object")
                return stored
        }
        // Data is keyed by uid: a page moved in the list must reread its own
        // data, not the data of whatever now sits at its old position.
        var data = launchermodular.pageDataFor(pageUid, pageIndex)
        if (data && typeof data === "object")
            return data
        return ({})
    }

    function reloadInstances() {
        var loaded = HiFiConfig.fromConfig(pageConfig())
        instances = loaded.instances
        activeId = loaded.activeId
    }

    function persistInstances() {
        if (pageUid.length === 0)
            return
        launchermodular.setPageConfig(pageUid, HiFiConfig.toConfig(instances, activeId))
    }

    // Saves one device. The code only ever reaches the configuration if it can
    // be encrypted: with no key, the previous code is kept (an edit of the name
    // must not quietly erase a working code) and the user is told why.
    function saveInstance(payload) {
        var list = instances.slice()
        var found = false
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === payload.id) {
                var code = payload.password
                if (code.length > 0 && !SecureStore.keyReady()) {
                    code = list[i].password || ""
                    statusText = i18n.tr("Secrets cannot be encrypted on this device. The code was not saved.")
                    statusIsError = true
                }
                list[i] = {
                    "id": list[i].id,
                    "name": payload.name,
                    "host": payload.host,
                    "password": code
                }
                found = true
                break
            }
        }
        if (!found) {
            list.push({
                "id": HiFiConfig.newId(),
                "name": payload.name,
                "host": payload.host,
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

    /* ------------------------------------------------------------------ the form ------------------------------------------------------------------ */

    function openForm(instanceOrNull) {
        formInstance = instanceOrNull
        if (instanceOrNull) {
            formNameField.text = instanceOrNull.name || ""
            formHostField.text = instanceOrNull.host || ""
            formPasswordField.text = instanceOrNull.password || ""
        } else {
            formNameField.text = ""
            formHostField.text = ""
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
            "password": formPasswordField.text
        }
    }

    // True when the fields can be used; sets the status line otherwise. The
    // address is checked by the same function that builds the URLs, so a value
    // accepted here cannot be refused later by the protocol layer.
    function validate(payload) {
        if (payload.name.length === 0) {
            statusText = i18n.tr("Give this device a name.")
            statusIsError = true
            return false
        }
        if (payload.host.length === 0) {
            statusText = i18n.tr("Enter the address of the radio, such as 192.168.1.32.")
            statusIsError = true
            return false
        }
        if (!FsApi.isHost(payload.host)) {
            statusText = i18n.tr("The address holds characters a radio address cannot hold. "
                                 + "Write only the number or the name of the device, without http://.")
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

    /* ------------------------------------------------------------------ the test ------------------------------------------------------------------ */

    // Two requests, in order, and a different sentence for each way they can
    // fail. The second one carries the code, so it is only asked once the first
    // has proved the address belongs to a radio: a wrong address must not send
    // the code somewhere else on the network.
    function testConnection() {
        if (testing)
            return
        var payload = currentPayload()
        if (!validate(payload))
            return
        testing = true
        statusText = i18n.tr("Testing…")
        statusIsError = false
        ask(FsApi.deviceUrl(payload.host), function (status, body) {
            if (status === 0) {
                say(i18n.tr("Nothing answers at that address. Check it is on the same network."), true)
                return
            }
            var base = FsApi.endpointFromDevice(body, payload.host)
            if (base.length === 0) {
                say(i18n.tr("That address answers, but not as a controllable radio."), true)
                return
            }
            ask(FsApi.readUrl(base, FsApi.NODE.version, payload.password), function (codeStatus, codeBody) {
                if (FsApi.isAuthFailure(codeStatus)) {
                    say(i18n.tr("The radio refuses this code."), true)
                    return
                }
                if (codeStatus !== 200) {
                    say(i18n.tr("The radio answered %1 to a command.").arg(codeStatus), true)
                    return
                }
                var answer = FsApi.parse(codeBody)
                if (!answer.ok) {
                    say(i18n.tr("The radio does not accept commands: %1").arg(answer.status), true)
                    return
                }
                // The firmware string is long and technical (ir-cui-FS2340-…);
                // it is shown because it is what identifies the model when
                // asking for help, not because the length is useful.
                say(i18n.tr("This radio accepts commands. Firmware %1.")
                    .arg(FsApi.trimDeviceText(answer.value)), false)
            })
        })
    }

    function say(message, isError) {
        testing = false
        statusText = message
        statusIsError = isError
    }

    function ask(url, onAnswer) {
        if (url.length === 0) {
            say(i18n.tr("This address cannot be used."), true)
            return
        }
        requestCounter++
        var tag = "hifi-settings-" + requestCounter
        requestCallbacks[tag] = function (status, body) {
            onAnswer(status, body)
        }
        NetworkHelper.sendRequest(tag, "GET", url, "", "")
    }

    Connections {
        target: NetworkHelper
        // Qt 5.12 form: writing `function onRequestFinished()` here connects to
        // nothing and prints nothing under Qt 5.12 (tools/debug/connections-syntax-check.sh).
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
            title: i18n.tr("Delete device")
            text: {
                var inst = HiFiConfig.byId(pageSettings.instances, pageSettings.pendingDeleteId)
                return inst && inst.name.length > 0
                       ? i18n.tr("Remove %1?").arg(inst.name)
                       : i18n.tr("Remove this device?")
            }

            // Buttons wrapped in an Item: the Dialog's implicit Column refuses
            // anchored children, which broke their hit-testing (Kodi page).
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

    headerTitle: i18n.tr("Hi-Fi settings")

    // What the page tells about itself, opened from the row at the bottom of
    // the device list. It stays here rather than in `docs/` because that is
    // where a user of the packaged application reads it (docs/README.md §2).
    // It deliberately says nothing about presets: they are not in this page.
    overlay: CardDialog {
        id: aboutDialog
        title: i18n.tr("About this page")
        text: i18n.tr("This page sends commands to a radio on your local network: power, volume, mute, and the source the radio itself lists.")
              + "\n\n" + i18n.tr("While the page is on screen it also reads the radio back, so a change made with the radio's own remote appears here without pressing anything.")
              + "\n\n" + i18n.tr("The code you store here is the code the radio asks for remote control. It is encrypted before it is saved, and it is sent only to that address.")

        buttons: Button {
            text: i18n.tr("Close")
            color: "#E95420"
            onClicked: aboutDialog.close()
        }
    }

    Component.onCompleted: {
        reloadInstances()
        if (requestEditId.length > 0) {
            var target = HiFiConfig.byId(instances, requestEditId)
            if (target)
                openForm(target)
        } else if (requestAdd) {
            openForm(null)
        }
    }

    /* --------------------------------------------------------------- list of devices --------------------------------------------------------------- */

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        text: i18n.tr("Devices")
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
        text: i18n.tr("Radios this page can control. Choose one to edit its "
                      + "address or its code, or add a new one.")
    }

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        wrapMode: Text.WordWrap
        color: "#AEA79F"
        font.pixelSize: units.gu(1.4)
        // What the code is, without claiming a menu path nobody measured: the
        // two radios of the maintainer were probed with a code already set, and
        // the screens that set it were never opened from here.
        text: i18n.tr("The radio answers commands from the network only when it "
                      + "allows them, and the code is the one it asks for that. "
                      + "Nothing here can read it off the radio: type what the "
                      + "radio shows, or what you chose for it.")
    }

    Label {
        width: parent.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        wrapMode: Text.WordWrap
        visible: pageSettings.instances.length === 0 && !pageSettings.formOpen
        color: "#FFFFFF"
        text: i18n.tr("No radio configured yet. Add one to control it from this page.")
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
                id: hifiRowIcon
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
                anchors.left: hifiRowIcon.right
                anchors.leftMargin: units.gu(1.5)
                anchors.right: hifiRowChevron.left
                anchors.rightMargin: units.gu(1)
                anchors.verticalCenter: parent.verticalCenter
                spacing: units.gu(0.2)

                Label {
                    width: parent.width
                    elide: Text.ElideRight
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.6)
                    text: (modelData.name && modelData.name.length > 0)
                          ? modelData.name : i18n.tr("Radio")
                }
                Label {
                    width: parent.width
                    elide: Text.ElideRight
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.2)
                    text: modelData.host
                          + (modelData.id === pageSettings.activeId
                             ? " — " + i18n.tr("active") : "")
                }
            }

            Icon {
                id: hifiRowChevron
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
        text: i18n.tr("Add a device")
        onClicked: {
            if (pageSettings.formOpen)
                pageSettings.closeForm()
            pageSettings.openForm(null)
        }
    }

    // What this page reads and writes, for whoever opens the settings and
    // wonders what a code does to the radio. Same row as the « Aujourd'hui »
    // page: a bare icon and its label, nothing that looks like a command.
    //
    // An Item wrapper, not the Row itself, holding the click surface: an
    // anchored child inside a positioner loses its hit-testing here (the same
    // reason the dialog buttons of this file sit in an Item). A Row, not a
    // RowLayout: this file imports no QtQuick.Layouts.
    Item {
        width: pageSettings.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        height: units.gu(4)

        Row {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: units.gu(1)

            Icon {
                width: units.gu(3)
                height: units.gu(3)
                anchors.verticalCenter: parent.verticalCenter
                name: "help"
                color: "#AEA79F"
                // The label next to it says the same thing.
                Accessible.ignored: true
            }

            Label {
                width: parent.width - units.gu(4)
                anchors.verticalCenter: parent.verticalCenter
                text: i18n.tr("About this page")
                color: "#AEA79F"
                font.pixelSize: units.gu(1.4)
                wrapMode: Text.WordWrap
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: aboutDialog.open()
        }
    }

    /* --------------------------------------------------------- connection card --------------------------------------------------------- */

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
                          ? i18n.tr("Hi-Fi settings") : i18n.tr("New radio")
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
                placeholderText: i18n.tr("Salon")
                inputMethodHints: Qt.ImhNoPredictiveText
            }

            Label {
                text: i18n.tr("Address of the radio")
                color: "#FFFFFF"
                font.pixelSize: units.gu(1.4)
            }
            LauncherTextField {
                id: formHostField
                width: parent.width
                placeholderText: "192.168.1.32"
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            }

            Label {
                text: i18n.tr("Code of the web remote")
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
                // What was measured on the two radios (design §1.1): a request
                // with no code and a request with a wrong one are refused the
                // same way, by HTTP 403. So a radio nobody ever gave a code to
                // is indistinguishable, from here, from a wrong code — this
                // sentence tells the user to try empty once, and nothing more.
                text: i18n.tr("A radio that was never given a code answers the "
                              + "same way as a wrong one. If you are sure this "
                              + "radio has no code, leave the field empty and "
                              + "test again.")
            }

            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: !SecureStore.keyReady()
                color: "#AEA79F"
                font.pixelSize: units.gu(1.2)
                text: i18n.tr("Secrets cannot be encrypted on this device: leave the code empty.")
            }

            // Result of the test, or the last validation message.
            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: text.length > 0
                color: pageSettings.statusIsError ? "#E95420" : "#8AE95420"
                text: pageSettings.statusText
            }

            Button {
                width: parent.width
                height: units.gu(4.5)
                text: i18n.tr("Test")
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
                    // Saving a code that cannot be encrypted is refused: it
                    // would land in the settings file in clear text.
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

    // Delete of the device being edited (removing stays a dialog: it is
    // destructive, and the calendar settings ask the same way).
    Button {
        width: pageSettings.width - units.gu(4)
        anchors.horizontalCenter: parent.horizontalCenter
        height: units.gu(4)
        color: "#C7162B"
        text: i18n.tr("Remove this device")
        visible: pageSettings.formOpen && pageSettings.formInstance !== null
        onClicked: {
            pageSettings.pendingDeleteId = pageSettings.formInstance.id
            PopupUtils.open(deleteInstanceDialog)
        }
    }
}
