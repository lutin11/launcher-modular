import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import AppHandler 1.0
import LibertineLauncher 1.0
import Terminalaccess 1.0
import MySettings 1.0
import Platform 1.0
import "../helpers/UrlGuard.js" as UrlGuard

// Launches the actions of application shortcuts and favourite apps, with the
// rules and messages shared by the home page and the « Aujourd'hui » page.
//
// Instantiated once by Main.qml and reached through
// `launchermodular.actionLauncher`, like the refresh engine and the weather
// source. It relies on Main.qml's ids `launchermodular` and `pageStack` (a
// component instantiated in Main.qml sees them, as qml/helpers/WeatherSource.qml
// does), and it sits in the root item so the PopupUtils dialogs it opens have a
// window to attach to.
Item {
    id: actionLauncher
    width: 0
    height: 0
    visible: false

    // Shown when an icon tries to run a command that is not allowed without
    // developer mode, or to open an address or page with a refused scheme.
    Component {
        id: actionBlockedDialog
        Dialog {
            id: actionBlockedDialogue
            property string blockedText: ""
            title: i18n.tr("Action refused")
            width: parent.width
            text: blockedText

            Button {
                width: parent.width
                height: units.gu(4)
                text: i18n.tr("Close")
                onClicked: PopupUtils.close(actionBlockedDialogue)
            }
        }
    }

    function blockedMessage(kind) {
        if (kind === "command")
            return i18n.tr("This command is not allowed. Enable developer mode in the settings to run custom terminal commands.")
        if (kind === "url")
            return i18n.tr("This address uses an unsafe protocol. Only web addresses (http and https) can be opened.")
        return i18n.tr("This internal page cannot be opened. Only pages of this launcher and of the personal pages directory can be linked.")
    }

    // Shown when a shortcut cannot be started or an app cannot be uninstalled.
    // A console message alone leaves the user clicking on nothing (audit U8).
    Component {
        id: launchFailedDialog
        Dialog {
            id: launchFailedDialogue
            property string failedTitle: i18n.tr("Cannot start")
            property string failedText: ""
            title: failedTitle
            width: parent.width
            text: failedText

            Button {
                width: parent.width
                height: units.gu(4)
                text: i18n.tr("Close")
                onClicked: PopupUtils.close(launchFailedDialogue)
            }
        }
    }

    function failed(title, text) {
        PopupUtils.open(launchFailedDialog,
                        {"failedTitle": title, "failedText": text})
    }

    function launch(action, container) {
        if (DEBUG_MODE) console.log("app:", JSON.stringify(action));
        if(container.length > 0) {
            // A Libertine container application can only be started
            // through lomiri-app-launch. Without it nothing would
            // happen, so the console says so instead of leaving the
            // user clicking on nothing.
            if (Platform.canLaunchLibertine) {
                LibertineLauncher.launchLibertineApp(container, action);
            } else {
                console.warn("Libertine launch skipped: lomiri-app-launch or container missing")
                failed(i18n.tr("Cannot start"),
                       i18n.tr("This application runs in a Libertine container. lomiri-app-launch or the container is not available on this system."))
            }
        } else if(action.startsWith("application:///")) {
            // On Ubuntu Touch the application:/// scheme is handled
            // by Lomiri. On a desktop the same call goes through
            // xdg-open, which rejects it: start the desktop entry
            // through gio instead.
            if (Platform.isTouch) {
                Qt.openUrlExternally(action);
            } else if (!AppHandler.launchApp(action)) {
                console.warn("Launch failed for " + action);
                failed(i18n.tr("Cannot start"),
                       i18n.tr("The application could not be started."))
            }
        } else if(action.startsWith("terminal:///")) {
            var actionterm = action.replace(/^terminal:\/\/\//, "")
            var actionsudo = actionterm.replace(/^sudo /, "sudo -S ")
            // Icon actions are persisted and can come from an
            // imported collection: without developer mode only the
            // simple allow-listed commands are run.
            if (!launchermodular.settings.developerModeEnabled
                    && !Terminalaccess.isCommandAllowed(actionsudo)) {
                console.warn("Terminal action refused: " + actionsudo)
                PopupUtils.open(actionBlockedDialog,
                                {"blockedText": blockedMessage("command")})
            } else {
                Terminalaccess.run(actionsudo);
            }
        } else if(action.startsWith("browser:///")) {
            var actionUrl = action.replace(/^browser:\/\/\//, "")
            if (UrlGuard.isHttpUrl(actionUrl)) {
                Qt.openUrlExternally(actionUrl);
            } else {
                console.warn("Browser action refused: " + actionUrl)
                PopupUtils.open(actionBlockedDialog,
                                {"blockedText": blockedMessage("url")})
            }
        } else if(action.startsWith("internal:///")) {
            // Only a page shipped with the launcher or present in
            // the personal pages directory; never an arbitrary
            // local QML file named by the settings.
            var internalPath = action.replace(/^internal:\/\/\//, "")
            var internalName = UrlGuard.internalPageFileName(internalPath)
            var internalUrl = ""
            if (internalName.length > 0) {
                if (UrlGuard.isBundledPage(internalName))
                    // Resolved against this file, not the caller: Qt.resolvedUrl
                    // is relative to the component's own URL, and this component
                    // lives in qml/components/ while the pages are in qml/pages/.
                    internalUrl = Qt.resolvedUrl("../pages/" + internalName)
                else if (Terminalaccess.fileExists(MySettings.getHomeLocation()
                            + "/.launchermodular/pages/" + internalName))
                    internalUrl = "file://" + MySettings.getHomeLocation()
                            + "/.launchermodular/pages/" + internalName
            }
            if (internalUrl.length > 0) {
                pageStack.push(internalUrl)
            } else {
                console.warn("Internal action refused: " + internalPath)
                PopupUtils.open(actionBlockedDialog,
                                {"blockedText": blockedMessage("internal")})
            }
        }
    }
}
