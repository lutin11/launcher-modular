import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import Platform 1.0
import "components"
import "helpers/PageRequirements.js" as PageRequirements

// Onboarding screen shown by the last step of the guided tour ("Get started").
//
// It proposes the bundled pages that are not already in the launcher, appends
// the selected ones to the page model and saves the page list immediately.
// Pages which need an account (the two Nextcloud pages) are then listed again
// with a shortcut to their own settings. The catalog is deliberately explicit:
// a new bundled page must be added here to be proposed during onboarding;
// personal pages and pages missing a module are never offered.
SettingsPage {
    id: pageSetup

    // "select": choose pages to add. "configure": complete the Nextcloud
    // accounts of the pages which were just added.
    property string mode: "select"

    // Files selected in the catalog, and pages added during this session which
    // still need an account. Both are reassigned (never mutated in place) so
    // the bindings refresh.
    property var selectedFiles: []
    property var configPages: []
    // Bumped when a settings page returns, so the Nextcloud status labels are
    // evaluated again even though the list of pages did not change.
    property int configRevision: 0

    // Pages currently offered: the catalog minus the pages already present in
    // the launcher, and minus the pages whose QML modules are missing.
    property var availablePages: []

    readonly property var catalog: [
        {
            file: "Calendar.qml",
            title: i18n.tr("Calendar"),
            description: i18n.tr("Day, week and month views."),
            needsSetup: false
        },
        {
            file: "Clock.qml",
            title: i18n.tr("Clock"),
            description: i18n.tr("A large clock and full screen."),
            needsSetup: false
        },
        {
            file: "Picture.qml",
            title: i18n.tr("Pictures"),
            description: i18n.tr("Browse your pictures."),
            needsSetup: false
        },
        {
            file: "Music.qml",
            title: i18n.tr("Music"),
            description: i18n.tr("Play your music."),
            needsSetup: false
        },
        {
            file: "Videos.qml",
            title: i18n.tr("Videos"),
            description: i18n.tr("Play your videos."),
            needsSetup: false
        },
        {
            file: "Notes.qml",
            title: i18n.tr("Notes"),
            description: i18n.tr("Write and keep notes."),
            needsSetup: false
        },
        {
            file: "Todo.qml",
            title: i18n.tr("Tasks"),
            description: i18n.tr("Keep a list of tasks."),
            needsSetup: false
        },
        {
            file: "Today.qml",
            title: i18n.tr("Today"),
            description: i18n.tr("Agenda, weather, last calls and messages."),
            needsSetup: false
        },
        {
            file: "Rss.qml",
            title: i18n.tr("News feeds"),
            description: i18n.tr("Follow your news feeds."),
            needsSetup: false
        },
        {
            file: "Folders.qml",
            title: i18n.tr("Files"),
            description: i18n.tr("Browse your files."),
            needsSetup: false
        },
        {
            file: "TvGuide.qml",
            title: i18n.tr("TV guide"),
            description: i18n.tr("Internet TV guide from XMLTV and IPTV."),
            needsSetup: false
        },
        {
            file: "Kodi.qml",
            title: i18n.tr("Kodi"),
            description: i18n.tr("Kodi remote and PVR guide."),
            needsSetup: false
        },
        {
            file: "TvHeadend.qml",
            title: i18n.tr("TVHeadend"),
            description: i18n.tr("TVHeadend guide and recordings."),
            needsSetup: false
        },
        {
            // A page that needs an address typed by hand (the radios answer to
            // nobody on the network, design §1.4), but no account: needsSetup
            // is about the Nextcloud shortcut on the second screen.
            file: "HiFi.qml",
            title: i18n.tr("Hi-Fi"),
            description: i18n.tr("Control the radios of the room."),
            needsSetup: false
        },
        {
            file: "NextcloudFolders.qml",
            title: i18n.tr("Nextcloud files"),
            description: i18n.tr("Browse a Nextcloud account."),
            needsSetup: true
        },
        {
            file: "NextcloudCalendar.qml",
            title: i18n.tr("Nextcloud calendar"),
            description: i18n.tr("Events from Nextcloud calendars."),
            needsSetup: true
        }
    ]

    headerTitle: mode === "select" ? i18n.tr("Choose your pages")
                                   : i18n.tr("Configure your pages")

    backHandler: function() {
        pageStack.pop()
    }

    Component.onCompleted: refreshAvailablePages()

    // A settings page is pushed above this one. Refresh the account status
    // when the stack depth changes, whether the PageStack hides this page or
    // not.
    Connections {
        target: pageStack
        onDepthChanged: {
            if (pageSetup.mode === "configure")
                pageSetup.refreshConfigStatus()
        }
    }

    // Settings pages are pushed on top of this page. When one is popped, the
    // status of the Nextcloud rows must be read again.
    onVisibleChanged: {
        if (visible && mode === "configure")
            refreshConfigStatus()
    }

    function pageBase(file) {
        return file.split(".")[0].toLowerCase()
    }

    function pagePresent(file) {
        for (var index = 0; index < launchermodular.pageModel.count; index++) {
            if (launchermodular.pageModel.get(index).name === file)
                return true
        }
        return false
    }

    function refreshAvailablePages() {
        var list = []
        for (var index = 0; index < catalog.length; index++) {
            var page = catalog[index]
            if (!pagePresent(page.file)
                    && PageRequirements.isAvailable(Platform, page.file))
                list.push(page)
        }
        availablePages = list
        // Drop selections which are no longer offered.
        var kept = []
        for (var selected = 0; selected < selectedFiles.length; selected++) {
            for (var offered = 0; offered < list.length; offered++) {
                if (list[offered].file === selectedFiles[selected]) {
                    kept.push(selectedFiles[selected])
                    break
                }
            }
        }
        selectedFiles = kept
    }

    function selectedCount() {
        return selectedFiles.length
    }

    function isSelected(file) {
        return selectedFiles.indexOf(file) !== -1
    }

    function toggle(file) {
        var copy = selectedFiles.slice()
        var index = copy.indexOf(file)
        if (index === -1)
            copy.push(file)
        else
            copy.splice(index, 1)
        selectedFiles = copy
    }

    function addSelectedPages() {
        var added = []
        for (var index = 0; index < availablePages.length; index++) {
            var page = availablePages[index]
            if (!isSelected(page.file))
                continue

            var uid = launchermodular.newPageUid()
            launchermodular.pageModel.append({
                "name": page.file,
                "icon": "pages/" + pageBase(page.file) + "/assets/icon.svg",
                "data": {},
                "directory": "pages/",
                "uid": uid
            })
            added.push({
                file: page.file,
                title: page.title,
                uid: uid,
                needsSetup: page.needsSetup
            })
        }

        if (added.length === 0)
            return

        // Persist at once: the normal save happens when Main.qml is destroyed,
        // which would lose the choice if the user closes the window abruptly.
        launchermodular.settings.page = launchermodular.getPageArray()
        selectedFiles = []

        var newConfigPages = []
        for (var addedIndex = 0; addedIndex < added.length; addedIndex++) {
            if (added[addedIndex].needsSetup)
                newConfigPages.push(added[addedIndex])
        }
        if (newConfigPages.length > 0) {
            // Keep the pages added by a previous pass ("Add more pages").
            var merged = configPages.slice()
            for (var configIndex = 0; configIndex < newConfigPages.length; configIndex++)
                merged.push(newConfigPages[configIndex])
            configPages = merged
            mode = "configure"
            refreshConfigStatus()
        } else if (configPages.length > 0) {
            mode = "configure"
            refreshConfigStatus()
        } else {
            pageStack.pop()
        }
    }

    function openSettings(page) {
        var pageIndex = -1
        for (var index = 0; index < launchermodular.pageModel.count; index++) {
            if (launchermodular.pageModel.get(index).uid === page.uid) {
                pageIndex = index
                break
            }
        }
        if (pageIndex === -1)
            return
        launchermodular.openPageSettings(pageIndex)
    }

    function hasValue(value) {
        return value !== undefined && value !== null && String(value).trim().length > 0
    }

    function accountsConfigured(json) {
        if (!hasValue(json))
            return false
        try {
            var accounts = JSON.parse(json)
            for (var index = 0; index < accounts.length; index++) {
                var account = accounts[index]
                if (account && hasValue(account.url) && hasValue(account.user)
                        && hasValue(account.password))
                    return true
            }
        } catch (error) {
            // A malformed stored value is simply not a configured account.
        }
        return false
    }

    function nextcloudFoldersConfigured(uid) {
        var config = launchermodular.getPageConfig(uid)
        if (hasValue(config.nextcloudUrl) && hasValue(config.nextcloudUser)
                && hasValue(config.nextcloudPassword))
            return true
        // The settings page falls back to the global account when the page has
        // none of its own.
        return hasValue(launchermodular.settings.nextcloudUrl)
                && hasValue(launchermodular.settings.nextcloudUser)
                && hasValue(launchermodular.getNextcloudPassword())
    }

    function nextcloudCalendarConfigured(uid) {
        var config = launchermodular.getPageConfig(uid)
        if (accountsConfigured(config.nextcloudAccountsJson))
            return true
        if (hasValue(config.nextcloudUrl) && hasValue(config.nextcloudUser)
                && hasValue(config.nextcloudPassword))
            return true
        // Same global fallback as the calendar settings page.
        if (accountsConfigured(launchermodular.getNextcloudAccountsJson()))
            return true
        return hasValue(launchermodular.settings.nextcloudUrl)
                && hasValue(launchermodular.settings.nextcloudUser)
                && hasValue(launchermodular.getNextcloudPassword())
    }

    function isConfigured(page) {
        if (page.file === "NextcloudFolders.qml")
            return nextcloudFoldersConfigured(page.uid)
        if (page.file === "NextcloudCalendar.qml")
            return nextcloudCalendarConfigured(page.uid)
        return true
    }

    function refreshConfigStatus() {
        configRevision++
    }

    /* ************************************ CHOOSE PAGES ************************************ */

    SettingsSection {
        visible: pageSetup.mode === "select"
        title: i18n.tr("Your launcher, your pages")
        description: i18n.tr("Choose the pages to add now. You can change them at any time from Manage pages.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(0.5)

                Repeater {
                    model: pageSetup.availablePages

                    delegate: ListItem {
                        id: choiceItem
                        width: parent.width
                        height: choiceLayout.height + (divider.visible ? divider.height : 0)
                        divider.visible: false
                        property var page: modelData

                        ListItemLayout {
                            id: choiceLayout
                            title.text: page.title
                            title.color: "#FFFFFF"
                            subtitle.text: page.description
                            subtitle.color: "#AEA79F"

                            LomiriShape {
                                SlotsLayout.position: SlotsLayout.Leading
                                width: units.gu(4)
                                height: width
                                radius: "medium"
                                source: Image {
                                    source: "pages/" + pageSetup.pageBase(choiceItem.page.file) + "/assets/icon.svg"
                                    sourceSize.width: units.gu(4)
                                    sourceSize.height: units.gu(4)
                                    asynchronous: true
                                }
                            }

                            Icon {
                                name: pageSetup.isSelected(choiceItem.page.file) ? "tick" : "add"
                                color: pageSetup.isSelected(choiceItem.page.file) ? "#0E8420" : "#AEA79F"
                                SlotsLayout.position: SlotsLayout.Trailing
                                width: units.gu(2.5)
                                height: width
                            }
                        }

                        onClicked: pageSetup.toggle(choiceItem.page.file)
                    }
                }

                Label {
                    width: parent.width
                    visible: pageSetup.availablePages.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    text: i18n.tr("Every available page is already in your launcher.")
                }
            }
        }

        Column {
            width: parent.width - units.gu(4)
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: units.gu(1)

            Label {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                color: "#AEA79F"
                visible: pageSetup.availablePages.length > 0
                text: i18n.tr("%1 page(s) selected").arg(pageSetup.selectedCount())
            }

            Button {
                width: parent.width
                text: i18n.tr("Add selected pages")
                color: "#0E8420"
                enabled: pageSetup.selectedCount() > 0
                onClicked: pageSetup.addSelectedPages()
            }

            Button {
                width: parent.width
                text: pageSetup.availablePages.length > 0
                      ? i18n.tr("Not now")
                      : i18n.tr("Finish")
                onClicked: pageStack.pop()
            }
        }
    }

    /* ********************************** COMPLETE SETTINGS ********************************** */

    SettingsSection {
        visible: pageSetup.mode === "configure"
        title: i18n.tr("Complete the configuration")
        description: i18n.tr("These pages need a Nextcloud account before they can show their content. Touch a page to open its settings. You can also do this later from Manage pages.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(0.5)

                Repeater {
                    model: pageSetup.configPages

                    delegate: ListItem {
                        id: configItem
                        width: parent.width
                        height: configLayout.height + (divider.visible ? divider.height : 0)
                        divider.visible: false
                        property var page: modelData
                        property bool configured: pageSetup.configRevision >= 0
                                                 && pageSetup.isConfigured(configItem.page)

                        ListItemLayout {
                            id: configLayout
                            title.text: configItem.page.title
                            title.color: "#FFFFFF"
                            subtitle.text: configItem.configured
                                           ? i18n.tr("Configured")
                                           : i18n.tr("Nextcloud account required")
                            subtitle.color: configItem.configured ? "#0E8420" : "#E95420"

                            LomiriShape {
                                SlotsLayout.position: SlotsLayout.Leading
                                width: units.gu(4)
                                height: width
                                radius: "medium"
                                source: Image {
                                    source: "pages/" + pageSetup.pageBase(configItem.page.file) + "/assets/icon.svg"
                                    sourceSize.width: units.gu(4)
                                    sourceSize.height: units.gu(4)
                                    asynchronous: true
                                }
                            }

                            ProgressionSlot {}
                        }

                        onClicked: pageSetup.openSettings(configItem.page)
                    }
                }
            }
        }

        Column {
            width: parent.width - units.gu(4)
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: units.gu(1)

            Button {
                width: parent.width
                text: i18n.tr("Done")
                color: "#0E8420"
                onClicked: pageStack.pop()
            }

            Button {
                width: parent.width
                text: i18n.tr("Add more pages")
                onClicked: {
                    pageSetup.refreshAvailablePages()
                    pageSetup.selectedFiles = []
                    pageSetup.mode = "select"
                }
            }
        }
    }
}
