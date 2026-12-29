import QtQuick 2.12
import QtQuick.Window 2.12
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import Qt.labs.settings 1.0
import Lomiri.Components 1.3
import AppHandler 1.0
import "../widgets"
import QtQuick.Controls 2.2
import Lomiri.Components.Popups 1.3
import Terminalaccess 1.0
import LibertineLauncher 1.0
import CalculatorHelper 1.0
import Platform 1.0
import MySettings 1.0
import Lomiri.Components.ListItems 1.3 as ListItem
import Lomiri.Components.Themes 1.3
import "./music/"
import "../components"
import "../helpers/UrlGuard.js" as UrlGuard

Item {
    id: home

    Component {
        id: authenticationDialog
        Dialog {
            id: authentDialogue
            title: i18n.tr("Authentication needed")
            width: parent.width

            LauncherTextField {
                id:inp
                placeholderText: i18n.tr("Enter password")
                rightPadding: units.gu(4)
                // Eye inside the field, like every other password here.
                echoMode: sudoPasswordReveal.shown ? TextInput.Normal : TextInput.Password
                PasswordReveal { id: sudoPasswordReveal }
            }
            Item {
                height: units.gu(5)
                width: parent.width
                Button {
                    height: units.gu(4)
                    width: (parent.width/2)-units.gu(2)
                    anchors.left: parent.left
                    id: okButton
                    text: i18n.tr("ok")
                    background: Rectangle {
                        radius: units.gu(1.5)
                        color: "#0E8420"
                    }
                    onClicked: {Terminalaccess.inputLine(inp.text, false);PopupUtils.close(authentDialogue)}
                }
                Button {
                    anchors.right: parent.right
                    id: cancelButton
                    height: units.gu(4)
                    width: (parent.width/2)-units.gu(2)
                    background: Rectangle {
                        radius: units.gu(1.5)
                        color: Theme.palette.normal.overlaySecondaryText
                    }
                    text: i18n.tr("Cancel")
                    onClicked: PopupUtils.close(authentDialogue)
                }
            }
        }
    }

    Timer {
        id:refreshafteruninstall
        interval: 500; running: false; repeat: false
        onTriggered: {home.refreshHomePage();}
    }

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

    function blockedActionMessage(kind) {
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

    Connections {
        target: Terminalaccess
        onNeedSudoPassword: { PopupUtils.open(authenticationDialog) }
        onFinished: {
            PopupUtils.close(authenticationDialog);
            refreshafteruninstall.restart()
        }
    }

    property bool reloading: false

    // The app grid can hide entries whose icon could not be resolved to a
    // real file. The inventory contains many such entries on desktop.
    property bool onlyIconApps: launchermodular.settings.showOnlyIconApps
    // Optional display mode (maintainer request): instead of one grid with
    // every application, one grid per application type. Declared in the
    // Settings block of Main.qml and switched in the Home settings.
    property bool groupedApps: launchermodular.settings.homeAppsGrouped
    // Original indexes into AppHandler.appsinfo, so the grid model stays a
    // simple array of integers rather than QObject pointers.
    property var visibleAppIndexes: []
    // Grouped view: [{ title, indexes }] in display order, without the
    // empty types.
    property var appSections: []

    // The "Categories" key of the .desktop files (semicolon separated,
    // freedesktop names) mapped to the sections of the grid. One list for
    // the display order and for the matching: an application joins the
    // first section whose keyword appears, so the noisy generic keywords
    // (Utility, System, Settings…) are tested last. Without a known
    // category — the custom icons of the settings included — the
    // application falls into "Other".
    readonly property var appSectionsDef: [
        { title: i18n.tr("Internet"),
          keys: ["Network", "WebBrowser", "Email", "News", "Chat",
                 "InstantMessaging", "FileTransfer", "Feed", "Dialup",
                 "RemoteAccess", "WebConference", "WebTV"] },
        { title: i18n.tr("Office"),
          keys: ["Office", "WordProcessor", "Spreadsheet", "Presentation",
                 "Database", "Finance", "Calendar", "ContactManagement",
                 "ProjectManagement", "Publishing", "Agenda", "Dictionary"] },
        { title: i18n.tr("Graphics"),
          keys: ["Graphics", "2DGraphics", "3DGraphics", "VectorGraphics",
                 "RasterGraphics", "Photography", "3DModeling", "Viewer",
                 "Scan"] },
        { title: i18n.tr("Sound & Video"),
          keys: ["AudioVideo", "Audio", "Music", "Video", "Player",
                 "Recording", "Sequencer", "Midi", "Tuner",
                 "AudioVideoEditing", "DJ"] },
        { title: i18n.tr("Development"),
          keys: ["Development", "IDE", "Debugger", "Compiler",
                 "VersionControl", "RevisionControl", "GUIDesigner",
                 "Profiling", "Translation"] },
        { title: i18n.tr("Science"),
          keys: ["Science", "Math", "DataVisualization",
                 "ArtificialIntelligence", "Astronomy", "Biology",
                 "Chemistry", "Geography", "Geoscience", "Physics",
                 "Electricity", "Electronics", "Medicine"] },
        { title: i18n.tr("Education"),
          keys: ["Education", "Teaching", "Student"] },
        { title: i18n.tr("Documentation"),
          keys: ["Documentation", "Help", "Guides", "Manpages"] },
        { title: i18n.tr("Utilities"),
          keys: ["Utility", "Utilities", "System", "Settings", "FileTools",
                 "FileManager", "TextEditor", "Archiving", "Compression",
                 "TerminalEmulator", "Calculator", "Clock", "Monitor",
                 "Security", "Accessibility"] },
        { title: i18n.tr("Other"), keys: [] }
    ]

    function hasUsableIcon(app) {
        if (!app || !app.icon)
            return false
        return app.icon.charAt(0) === "/"
                && (app.icon.endsWith(".png") || app.icon.endsWith(".svg"))
    }

    // Index in appSectionsDef of the section an application belongs to.
    function sectionForApp(app) {
        if (!app)
            return home.appSectionsDef.length - 1
        var cats = ";" + (app.getProp("Categories") || "") + ";"
        for (var s = 0; s < home.appSectionsDef.length; s++) {
            var keys = home.appSectionsDef[s].keys
            for (var k = 0; k < keys.length; k++) {
                if (cats.indexOf(";" + keys[k] + ";") !== -1)
                    return s
            }
        }
        return home.appSectionsDef.length - 1
    }

    function refreshVisibleApps() {
        var indexes = []
        for (var appIndex = 0; appIndex < AppHandler.appsinfo.length; appIndex++) {
            var app = AppHandler.appsinfo[appIndex]
            if (!onlyIconApps || hasUsableIcon(app))
                indexes.push(appIndex)
        }
        visibleAppIndexes = indexes
        refreshAppSections(indexes)
    }

    // Rebuilt with the visible indexes each time the inventory changes: the
    // search temp-filter removes entries from AppHandler.appsinfo and fires
    // appinfoChanged, so a type emptied by the search disappears with it.
    function refreshAppSections(indexes) {
        if (!groupedApps) {
            appSections = []
            return
        }
        var buckets = ({})
        for (var i = 0; i < indexes.length; i++) {
            var bucket = sectionForApp(AppHandler.appsinfo[indexes[i]])
            if (!buckets[bucket])
                buckets[bucket] = []
            buckets[bucket].push(indexes[i])
        }
        var sections = []
        for (var s = 0; s < appSectionsDef.length; s++) {
            if (buckets[s] && buckets[s].length > 0)
                sections.push({ "title": appSectionsDef[s].title,
                                "indexes": buckets[s] })
        }
        appSections = sections
    }

    onOnlyIconAppsChanged: refreshVisibleApps()
    onGroupedAppsChanged: refreshVisibleApps()

    Connections {
        target: AppHandler
        onAppinfoChanged: { home.refreshVisibleApps() }
    }

    // Elements the guided tour (qml/components/Tutorial.qml) points at. A page
    // may expose such a map by name; the tour skips the steps of a page which
    // offers none.
    property var tutorialTargets: ({
        "search": search,
        "widgets": rowWidgets,
        "widgetsMore": rowWidgetsM,
        "favorites": favoriteAppWidget,
        "apps": listColumnApps
    })

    function refreshFavorites() {
        var favCount = launchermodular.favoriteAppsModel.count;
        for (var i = favCount - 1; i >= 0; i--) {
            var fav = launchermodular.favoriteAppsModel.get(i);
            if (!fav.action || !fav.action.startsWith("application:///")) continue;

            var desktopId = fav.action.replace("application:///", "");
            var found = false;
            var j = 0;
            var app = null;

            for (j = 0; j < AppHandler.appsinfo.length; j++) {
                app = AppHandler.appsinfo[j];
                if (app.action === fav.action) {
                    found = true;
                    break;
                }
            }
            if (found) continue;

            for (j = 0; j < AppHandler.appsinfo.length; j++) {
                app = AppHandler.appsinfo[j];
                var pkgName = app.getProp("package_name");
                if (pkgName && (pkgName + ".desktop") === desktopId) {
                    launchermodular.favoriteAppsModel.setProperty(i, "action", app.action);
                    launchermodular.favoriteAppsModel.setProperty(i, "icon", app.icon);
                    found = true;
                    if (DEBUG_MODE) console.log("refreshFavorites: updated action for " + fav.name);
                    break;
                }
            }
            if (found) continue;

            for (j = 0; j < AppHandler.appsinfo.length; j++) {
                app = AppHandler.appsinfo[j];
                if (app.name === fav.name) {
                    launchermodular.favoriteAppsModel.setProperty(i, "action", app.action);
                    launchermodular.favoriteAppsModel.setProperty(i, "icon", app.icon);
                    found = true;
                    if (DEBUG_MODE) console.log("refreshFavorites: matched by name for " + fav.name);
                    break;
                }
            }
        }
    }

    // The music player belongs to Music.qml, which owns the running Audio
    // object and is kept alive by Main.qml while another page is shown. Home
    // used to create a second, unused player at startup: QtMultimedia then
    // initialised GStreamer and its cache directory before the first frame.

    // Filters applied to the application inventory. Shared by the two places
    // that load it: page refresh and first completion.
    function applyAppFilters() {
        AppHandler.permaFilter()
        AppHandler.permaFilter("NoDisplay", "^(?!true$).*$") // keep the entries without NoDisplay=true
        AppHandler.permaFilter("package_name", "^(?!launchermodular.lut11_).*$")
        // On Ubuntu Touch only entries with a real icon file are listed: the
        // launcher relies on absolute icon paths. On a desktop the themed icon
        // names are turned into files, and an entry without a usable icon must
        // still be shown instead of disappearing from the list.
        if (Platform.isTouch) {
            AppHandler.permaFilter("Icon", "/.*$")
        } else {
            AppHandler.resolveThemedIcons()
        }
    }

    function refreshHomePage() {
        home.reloading = true
        AppHandler.reload()
        applyAppFilters()
        listCustomIcon.model = ""
        listCustomIcon.model = launchermodular.customIconModel
        AppHandler.sort()
        home.refreshVisibleApps()
        refreshFavorites()
        if (launchermodular.settings.widgetVisibleWeather && weatherWidget.item) {
            // The pull is a request of the user: it goes through the engine, so
            // the weather and its stamp move together.
            launchermodular.dataSync.now(launchermodular.dataSync.weatherKey)
        }
        if (launchermodular.settings.widgetVisibleLastmessage && widgetLastMessage.item) {
            widgetLastMessage.item.updateFilteredModelFunction();
        }
        if (launchermodular.settings.widgetVisibleLastcall && widgetLastCall.item) {
            widgetLastCall.item.updateFilteredModelFunction();
        }

        if (launchermodular.settings.widgetVisibleEvent && widgetEvent.item) {
            widgetEvent.item.updateModel();
        }


        home.reloading = false
    }

    Flickable {
        id: homeFlickable
        anchors.fill: parent
        contentHeight: listColumn.childrenRect.height+units.gu(2)
        flickableDirection: Flickable.VerticalFlick
        clip: true
        maximumFlickVelocity : units.gu(10)*100
        flickDeceleration: 2500

        Behavior on contentY {
            NumberAnimation {
                duration: 1000
                easing.type: Easing.OutBounce
            }
        }

        PullToRefresh {
            parent: homeFlickable
            refreshing: home.reloading
            onRefresh: home.refreshHomePage();
        }

        Column {
            id: listColumn
            anchors.fill: parent
            anchors {
                topMargin: units.gu(2)
            }
            spacing: units.gu(2)

            Rectangle {
                id: search
                height: launchermodular.entryBarHeight
                width: parent.width
                color: "transparent"

                anchors {
                    left: parent.left
                    right: parent.right
                    leftMargin: units.gu(2)
                    // The settings gear sits at the right end of this row
                    // (homeSettingsGear), beside the bar rather than in the
                    // header corner: it follows the bar when the page scrolls.
                    // No corner is reserved above this row.
                    rightMargin: units.gu(2)
                }

                // Same surface as every other entry bar (see the entryBar*
                // properties in Main.qml): a translucent wash of the page
                // background colour, no outline, one shared radius. The solid
                // near-black pill it replaces hid the wallpaper of Home.
                // The pill stops where the gear begins (maintainer request):
                // the gear is beside the bar, not inside it.
                Rectangle {
                    id: searchBackground
                    color: launchermodular.surfaceColor
                    opacity: launchermodular.entryBarWashOpacity
                    radius: launchermodular.entryBarRadius
                    anchors {
                        left: parent.left
                        top: parent.top
                        bottom: parent.bottom
                        right: homeSettingsGear.left
                        rightMargin: units.gu(1)
                    }
                }
                ThemedIcon {
                    id: iconSearch
                    anchors {
                        left: search.left
                        rightMargin: units.gu(1)
                        leftMargin: units.gu(1)
                    }
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height*0.5
                    width: height
                    // ThemedIcon, not Icon: a desktop session whose icon theme
                    // knows neither name (RPM, AppImage) would leave this slot
                    // blank, and a search field without its magnifier reads as
                    // a dead control. assets/ carries both glyphs.
                    themeName: {
                        if (searchField.text.length > 0) {
                            "edit-clear"
                        } else {
                            "find"
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked:{
                            if(searchField.text.length > 0){
                               searchField.text = ""
                               searchField.focus = false
                               CalculatorHelper.processInput(searchField.text);// to force reset
                            }
                        }
                    }
                }
                LauncherTextField {
                    id: searchField
                    focus: false
                    anchors {
                        left: iconSearch.right
                        right: iconWebSearch.left
                    }
                    height: search.height
                    color: launchermodular.settings.textColor
                    background: Rectangle {
                      height: parent.height
                      color: "transparent"
                    }

                    placeholderText: ""
                    // Custom placeholder. Elided: a long translation must
                    // truncate with "…" inside the pill, never overflow over
                    // its rounded end or over the settings gear.
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: units.gu(2)
                        anchors.rightMargin: units.gu(1)
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                        color: launchermodular.entryBarPlaceholderColor
                        text: i18n.tr("Search your phone and online sources")
                        visible: searchField.text.length == 0
                        font.pixelSize: launchermodular.entryBarFontSize
                    }
                    inputMethodHints: Qt.ImhNoPredictiveText
                    onTextChanged: {
                        AppHandler.resetTempFilter()
                        if(text.length > 0) {
                            iconWebSearch.visible = true
                            AppHandler.tempFilter("Name;Name[];package_name", text)
                            rowWidgets.visible = false
                            rowWidgetsM.visible = false
                            CalculatorHelper.processInput(text)
                        } else {
                            iconWebSearch.visible = false
                            AppHandler.resetTempFilter()
                            AppHandler.sort()
                            rowWidgets.visible = true
                            rowWidgetsM.visible = true
                        }
                    }
                }

                Icon {
                    id: iconWebSearch
                    visible: false
                    anchors {
                        right: homeSettingsGear.left
                        rightMargin: units.gu(1)
                        leftMargin: units.gu(1)
                    }
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height*0.5
                    width: height
                    source: "home/assets/websearch.svg"
                    MouseArea {
                        anchors.fill: parent
                        onClicked:{
                            if (searchField.text.toLowerCase().startsWith("http://") || searchField.text.toLowerCase().startsWith("https://")) {
                                Qt.openUrlExternally( searchField.text.toLowerCase() );
                            } else {
                                Qt.openUrlExternally( launchermodular.settings.searchEngine + encodeURIComponent(searchField.text.toLowerCase()) +"&t=h_&ia=web" );
                            }

                        }
                    }
                }

                // Settings gear of the Home page, at the right end of the
                // search bar row but outside the bar itself (maintainer
                // request): the bar is shortened up to the gear. It still
                // scrolls with the row instead of floating alone in the
                // header corner. Home always ships a Settings.qml, so the
                // gear is always active; the header keeps its gear for the
                // other pages (Main.qml hides it on Home).
                Item {
                    id: homeSettingsGear
                    anchors {
                        right: parent.right
                        rightMargin: units.gu(1)
                        verticalCenter: parent.verticalCenter
                    }
                    width: units.gu(3)
                    height: width
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n.tr("Page settings")
                    Accessible.description: i18n.tr("Open the configuration of this page")

                    Icon {
                        anchors.fill: parent
                        name: "system-settings-symbolic"
                        color: launchermodular.settings.textColor
                    }

                    MouseArea {
                        anchors.fill: parent
                        // Touch target around gu(5) inside the gu(5) bar.
                        anchors.margins: units.gu(-1)
                        onClicked: launchermodular.openCurrentPageSettings()
                    }
                }

            }


            Row{
                id: rowWidgets
                width: childrenRect.width
                height: search.contentHeight
                anchors.horizontalCenter: parent.horizontalCenter

                // Widgets are loaded only when they are enabled. Their light
                // animation is immediate. They are deliberately not created
                // with `asynchronous` Loaders: incubating them on a worker
                // thread deadlocks the GUI thread on at least one phone
                // platform (see docs/ARCHITECTURE.md §6.5).
                Loader {
                    id: clockWidget
                    active: launchermodular.settings.widgetVisibleClock
                    source: "../widgets/Clock.qml"
                    width: launchermodular.settings.widgetVisibleWeather
                           && Platform.hasXmlListModelModule ? listColumn.width/2 : listColumn.width
                    height: active ? units.gu(24) : 0
                    // The root of these widgets sizes itself with the id
                    // `listColumn`, which is not visible from its own file.
                    // The inline instance of the old Home overrode that with
                    // an explicit width; a Loader sizes only its own hole, so
                    // give the loaded item the width of the Loader. Without
                    // it the clock collapses to zero width and its dial,
                    // horizontally centred on nothing, sticks to the left
                    // instead of centring in the free space.
                    onLoaded: if (item)
                        item.width = Qt.binding(function() { return clockWidget.width })
                }
                Loader {
                    id: weatherWidget
                    active: launchermodular.settings.widgetVisibleWeather
                            && Platform.hasXmlListModelModule
                    source: "../widgets/Weather.qml"
                    width: active ? listColumn.width/2 : 0
                    height: active ? units.gu(24) : 0
                    onLoaded: if (item)
                        item.width = Qt.binding(function() { return weatherWidget.width })
                }

            }

            Row{
                id: rowWidgetsM
                width: parent.width
                height: search.contentHeight
                anchors {
                    right: parent.right
                    rightMargin: units.gu(2)
                    left: parent.left
                    leftMargin: units.gu(2)
                }

                Column{
                    id: widgetLM
                    spacing: units.gu(1)
                    width: search.contentWidth
                    Loader {
                        id: widgetAlarm
                        active: launchermodular.settings.widgetVisibleAlarm
                        visible: active
                        width: listColumn.width/2
                        height: item ? item.height : 0
                        source: "../widgets/Alarm.qml"
                    }
                    // Last call and last messages need Lomiri.History and
                    // Lomiri.Contacts, which are not installed everywhere. The
                    // components are therefore created on demand, only when the
                    // widget is enabled, and leave the space empty when a
                    // module is missing.
                    Loader {
                        id: widgetLastCall
                        active: launchermodular.settings.widgetVisibleLastcall
                                && Platform.hasHistoryModule && Platform.hasContactsModule
                        visible: active
                        source: "../widgets/Lastcall.qml"
                    }
                    Loader {
                        id: widgetLastMessage
                        active: launchermodular.settings.widgetVisibleLastmessage
                                && Platform.hasHistoryModule && Platform.hasContactsModule
                        visible: active
                        source: "../widgets/Lastmessage.qml"
                    }

                }

                // The event widget needs the QtOrganizer module. A system
                // calendar provider only adds the agenda events: without one
                // the widget still lists the Nextcloud events.
                Loader {
                  id: widgetEvent
                  active: launchermodular.settings.widgetVisibleEvent && Platform.hasOrganizerModule
                  visible: active
                  source: "../widgets/Event.qml"
                }

            }

            Calculator {
                id: calculatorAppWidget
                width: parent.width
            }

            // Contact search needs the QtContacts module and a usable provider;
            // hasContactsFeature keeps the widget on Ubuntu Touch, where the
            // provider cannot be probed from here.
            Loader {
                id: searchContactWidget
                width: parent.width
                active: Platform.hasQtContactsModule && Platform.hasContactsFeature
                source: "../widgets/SearchContact.qml"
            }

            FavoriteApp {
                id: favoriteAppWidget
                width: parent.width
            }

            Loader {
                id: favoriteContactWidget
                width: parent.width
                active: Platform.hasQtContactsModule && Platform.hasContactsFeature
                source: "../widgets/FavoriteContact.qml"
            }

            Item {
                id: listColumnApps
                height: home.groupedApps ? groupedAppsColumn.height
                                         : gview.contentHeight
                width: parent.width
                anchors {
                    left: parent.left
                    leftMargin: units.gu(2)
                    right: parent.right
                    rightMargin: units.gu(2)
                }

                function doAction(app) {
                    doLaunchAction(app.action, app.container);
                }

                function doLaunchAction(action, container) {
                    if (DEBUG_MODE) console.log("app:", JSON.stringify(action));
                    if(container.length > 0) {
                        // A Libertine container application can only be started
                        // through lomiri-app-launch. Without it nothing would
                        // happen, so the console says so instead of leaving the
                        // user clicking on nothing.
                        if (Platform.canLaunchLibertine) {
                            LibertineLauncher.launchLibertineApp(container, action);
                        } else {
                            console.log("Libertine launch skipped: lomiri-app-launch or container missing")
                            PopupUtils.open(launchFailedDialog,
                                            {"failedText": i18n.tr("This application runs in a Libertine container. lomiri-app-launch or the container is not available on this system.")})
                        }
                    } else if(action.startsWith("application:///")) {
                        // On Ubuntu Touch the application:/// scheme is handled
                        // by Lomiri. On a desktop the same call goes through
                        // xdg-open, which rejects it: start the desktop entry
                        // through gio instead.
                        if (Platform.isTouch) {
                            Qt.openUrlExternally(action);
                        } else if (!AppHandler.launchApp(action)) {
                            console.log("Launch failed for " + action);
                            PopupUtils.open(launchFailedDialog,
                                            {"failedText": i18n.tr("The application could not be started.")})
                        }
                    } else if(action.startsWith("terminal:///")) {
                        var actionterm = action.replace(/^terminal:\/\/\//, "")
                        var actionsudo = actionterm.replace(/^sudo /, "sudo -S ")
                        // Icon actions are persisted and can come from an
                        // imported collection: without developer mode only the
                        // simple allow-listed commands are run.
                        if (!launchermodular.settings.developerModeEnabled
                                && !Terminalaccess.isCommandAllowed(actionsudo)) {
                            console.log("Terminal action refused: " + actionsudo)
                            PopupUtils.open(actionBlockedDialog,
                                            {"blockedText": home.blockedActionMessage("command")})
                        } else {
                            Terminalaccess.run(actionsudo);
                        }
                    } else if(action.startsWith("browser:///")) {
                        var actionUrl = action.replace(/^browser:\/\/\//, "")
                        if (UrlGuard.isHttpUrl(actionUrl)) {
                            Qt.openUrlExternally(actionUrl);
                        } else {
                            console.log("Browser action refused: " + actionUrl)
                            PopupUtils.open(actionBlockedDialog,
                                            {"blockedText": home.blockedActionMessage("url")})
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
                                internalUrl = Qt.resolvedUrl(internalName)
                            else if (Terminalaccess.fileExists(MySettings.getHomeLocation()
                                        + "/.launchermodular/pages/" + internalName))
                                internalUrl = "file://" + MySettings.getHomeLocation()
                                        + "/.launchermodular/pages/" + internalName
                        }
                        if (internalUrl.length > 0) {
                            pageStack.push(internalUrl)
                        } else {
                            console.log("Internal action refused: " + internalPath)
                            PopupUtils.open(actionBlockedDialog,
                                            {"blockedText": home.blockedActionMessage("internal")})
                        }
                    }
                }

                // Shared cell metrics: the flat grid and the grids of the
                // grouped view lay the icons out identically.
                property real iconbasesize: units.gu(10)*launchermodular.iconScale
                readonly property real cellW: Math.floor(width/Math.floor(width/iconbasesize))

                // One application cell (icon, shape, dialogs, labels), used
                // as the delegate of the flat grid and of every section grid
                // of the grouped view.
                Component {
                    id: appCell
                    Item {
                        width: listColumnApps.cellW
                        height: listColumnApps.iconbasesize
                        property int appIndex: modelData
                        property var app: AppHandler.appsinfo[appIndex]

                        Item {
                            id: itemApp
                            width: units.gu(8)*launchermodular.iconScale
                            height: units.gu(8)*launchermodular.iconScale
                            anchors.horizontalCenter: parent.horizontalCenter

                            Image {
                                id: imgIcons
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: parent.height
                                // The grid can hold many entries. Decode off
                                // the GUI thread and only at the displayed
                                // size instead of keeping every source icon at
                                // its full resolution in memory.
                                asynchronous: true
                                // Decode at the resolution which is really shown
                                // (device pixels), not the logical size: on a
                                // dense screen « width » asks for half of it.
                                sourceSize.width: width * Screen.devicePixelRatio
                                sourceSize.height: height * Screen.devicePixelRatio
                                smooth: true
                                source: app && app.icon && (app.icon.endsWith(".png") || app.icon.endsWith(".svg"))
                                        ? app.icon
                                        : "../../assets/placeholder-app-icon.svg"
                                visible: if (launchermodular.settings.iconStyle == "none") { true;}else{ false;}
                            }

                            OpacityMask {
                                anchors.fill: imgIcons
                                source: launchermodular.settings.iconStyle == "rounded" ? imgIcons : undefined
                                maskSource: Rectangle {
                                    width: imgIcons.width
                                    height: imgIcons.height
                                    radius: units.gu(8)
                                    color: if (launchermodular.settings.iconStyle == "rounded") { "";} else { "transparent";}
                                    visible: if (launchermodular.settings.iconStyle == "rounded") { false;} else { true;}
                                }
                            }

                            LomiriShape {
                                source: imgIcons
                                aspect: LomiriShape.Flat
                                width: if (launchermodular.settings.iconStyle == "default") { parent.width;}else{ units.gu(0);}
                                height: if (launchermodular.settings.iconStyle == "default") { parent.height;}else{ units.gu(0);}
                                radius : "medium"
                            }

                            Component {
                                id: appsDialog
                                Dialog {
                                    id: appsDialogue

                                    title: app ? app.name : ""
                                    text: app ? app.getProp("Comment") : ""

                                    Item {
                                        height: units.gu(5)
                                        width: parent.width
                                        Button {
                                            anchors.left: parent.left
                                            id: uninstallButton
                                            text: app && app.getProp("package_name") ? i18n.tr("Uninstall") : i18n.tr("Remove")
                                            height: units.gu(4)
                                            width: (parent.width/2)-units.gu(2)
                                            contentItem: Text {
                                                text: uninstallButton.text
                                                font: uninstallButton.font
                                                color: "#ffffff"
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                elide: Text.ElideRight
                                            }

                                            background: Rectangle {
                                                radius: units.gu(1.5)
                                                color: "#0E8420"
                                            }
                                            onClicked: {
                                                if (!app)
                                                    return
                                                PopupUtils.close(appsDialogue);

                                                if (app.getProp("package_name")){
                                                    // Uninstalling a click package runs
                                                    // "sudo -S click unregister". Outside Ubuntu
                                                    // Touch the command does not exist and the
                                                    // password would be asked for nothing.
                                                    if (Platform.canUninstallApps) {
                                                        // The package name comes from a
                                                        // .desktop file: shell metacharacters
                                                        // in it must never reach the command.
                                                        var packageName = app.getProp("package_name").split("_")[0]
                                                        if (/^[A-Za-z0-9._+-]+$/.test(packageName)) {
                                                            Terminalaccess.run("sudo -S click unregister --user=phablet " + packageName)
                                                        } else {
                                                            console.log("Uninstall refused for invalid package name")
                                                            PopupUtils.open(launchFailedDialog,
                                                                            {"failedTitle": i18n.tr("Cannot uninstall"),
                                                                             "failedText": i18n.tr("The package name of this application is invalid, uninstalling it was refused.")})
                                                        }
                                                    } else {
                                                        console.log("Uninstall skipped: click tool not available")
                                                        PopupUtils.open(launchFailedDialog,
                                                                        {"failedTitle": i18n.tr("Cannot uninstall"),
                                                                         "failedText": i18n.tr("Uninstalling applications is only possible on Ubuntu Touch (the click tool is not available here).")})
                                                    }

                                                } else {
                                                    for (var i = 0; i < launchermodular.customIconModel.count; i++) {
                                                        if (app.name == launchermodular.customIconModel.get(i).name) {
                                                            launchermodular.customIconModel.remove(i)
                                                            launchermodular.getCustomIconArray()

                                                        }
                                                    }

                                                    launchermodular.settings.customIcon = launchermodular.getCustomIconArray();
                                                }

                                                home.refreshHomePage()

                                            }
                                        }
                                        Button{
                                            anchors.right: parent.right
                                            text: i18n.tr("Cancel")
                                            height: units.gu(4)
                                            width: (parent.width/2)-units.gu(2)
                                            background: Rectangle {
                                                radius: units.gu(1.5)
                                                color: Theme.palette.normal.overlaySecondaryText
                                            }
                                            onClicked: PopupUtils.close(appsDialogue)
                                        }


                                    }

                                }
                            } // application:///$(app_id).desktop

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    Haptics.play();
                                    if (app)
                                        listColumnApps.doAction(app)
                                }
                                onPressAndHold: {
                                    Haptics.play();
                                    PopupUtils.open(appsDialog);
                                }
                            }

                        } // Item

                        Text{
                            anchors.top: itemApp.bottom
                            horizontalAlignment: Text.AlignHCenter
                            anchors.topMargin: units.gu(1)
                            width: parent.width
                            font.pixelSize: units.gu(1.5)
                            wrapMode: Text.Wrap
                            text: app ? app.name : "";
                            color: launchermodular.settings.textColor
                         }

                    }// appCell
                }

                // Flat mode: every visible application in one grid.
                GridView {
                    id: gview
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }
                    height: contentHeight
                    visible: !home.groupedApps

                    cellHeight: listColumnApps.iconbasesize+units.gu(5)
                    cellWidth: listColumnApps.cellW

                    focus: true
                    model: home.visibleAppIndexes
                    interactive: false
                    delegate: appCell
                }

                // Grouped mode: one title and one grid per application type
                // (maintainer request). The model only carries the non-empty
                // types, rebuilt with the visible indexes, so a type emptied
                // by the search disappears together with it.
                Column {
                    id: groupedAppsColumn
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }
                    visible: home.groupedApps
                    spacing: units.gu(1.5)

                    Repeater {
                        model: home.appSections

                        Column {
                            width: groupedAppsColumn.width
                            spacing: units.gu(0.5)

                            Label {
                                text: modelData.title
                                color: launchermodular.settings.textColor
                                font.pixelSize: units.gu(1.8)
                                font.bold: true
                            }

                            GridView {
                                width: parent.width
                                height: contentHeight
                                cellHeight: listColumnApps.iconbasesize+units.gu(5)
                                cellWidth: listColumnApps.cellW
                                model: modelData.indexes
                                interactive: false
                                delegate: appCell
                            }
                        }
                    }
                }

                Repeater {
                    id: listCustomIcon
                    model: launchermodular.customIconModel
                    Loader {

                        AppInfo {
                            id: customButton
                            name: model.name
                            action: model.action
                            icon: model.icon == "../assets/placeholder-app-icon.svg" ? "../../assets/placeholder-app-icon.svg" : model.icon
                            Component.onCompleted:AppHandler.appsinfo.push(customButton)
                        }

                    }

                }

                Component.onCompleted: {
                    home.applyAppFilters()

                    //AppHandler.appsinfo.push(settingsButton)

                    AppHandler.sort()
                    home.refreshVisibleApps()
                    refreshFavorites()
                    if (DEBUG_MODE) {
                        console.log(AppHandler.appsinfo[0].name);
                        console.log(AppHandler.appsinfo[0].getProp("package_name"));
                        console.log(AppHandler.appsinfo[0].getProp("Icon"));
                        console.log(Qt.locale().name);
                    }

                }
            }

        }//Column
    } //Flickable
}
