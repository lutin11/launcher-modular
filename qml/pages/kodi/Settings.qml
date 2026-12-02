import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import SecureStore 1.0
import "../../components"
import "."
import "KodiConfig.js" as KodiConfig

// Settings of a Kodi page: management of the instances it can control
// (create, edit, delete). The page itself shows the same list and connects
// to an instance on demand; this page is also what the page management and
// the context gear open (contract: pages/kodi/Settings.qml).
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

    function openEditor(instanceOrNull) {
        PopupUtils.open(instanceEditorComponent, pageSettings, {
            "instance": instanceOrNull,
            "onSave": saveInstance
        })
    }

    Component {
        id: instanceEditorComponent
        InstanceEditor { }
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

    Component.onCompleted: reloadInstances()

    Label {
        width: parent.width - units.gu(4)
        x: units.gu(2)
        wrapMode: Text.WordWrap
        color: "#AEA79F"
        text: i18n.tr("In Kodi, enable Settings → Services → Control → Allow remote control via HTTP.")
    }

    Label {
        width: parent.width - units.gu(4)
        x: units.gu(2)
        wrapMode: Text.WordWrap
        visible: pageSettings.statusText.length > 0
        color: pageSettings.statusIsError ? "#E95420" : "#AEA79F"
        text: pageSettings.statusText
    }

    Label {
        width: parent.width - units.gu(4)
        x: units.gu(2)
        visible: pageSettings.instances.length === 0
        color: "#FFFFFF"
        text: i18n.tr("No Kodi configured yet. Add one to control it from this page.")
    }

    InstanceList {
        width: parent.width - units.gu(4)
        x: units.gu(2)
        instances: pageSettings.instances
        activeId: pageSettings.activeId
        unnamedLabel: i18n.tr("Kodi")
        // From here the rows only edit: connecting happens on the Kodi page.
        onActivated: pageSettings.openEditor(KodiConfig.byId(pageSettings.instances, instanceId))
        onEditRequested: pageSettings.openEditor(KodiConfig.byId(pageSettings.instances, instanceId))
        onRemoveRequested: {
            pageSettings.pendingDeleteId = instanceId
            PopupUtils.open(deleteInstanceDialog)
        }
    }

    Button {
        x: units.gu(2)
        width: parent.width - units.gu(4)
        text: i18n.tr("+ Add a configuration")
        color: "#E95420"
        onClicked: pageSettings.openEditor(null)
    }
}
