import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtQuick.Window 2.12
import QtGraphicalEffects 1.12
import Qt.labs.settings 1.0
import Qt.labs.folderlistmodel 2.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItem
import MySettings 1.0
import AppHandler 1.0
import "pages"
import "components"
import QtQuick.Controls 2.2
import Lomiri.Components.Popups 1.3
import Lomiri.Components.Themes 1.3
import Platform 1.0
import SecureStore 1.0
import Terminalaccess 1.0
import Lomiri.Connectivity 1.0
import QtSystemInfo 5.0 // for screen saver
import "components"
import "helpers/PageRequirements.js" as PageRequirements
import "helpers/UrlGuard.js" as UrlGuard
import "helpers/Versions.js" as Versions
import "helpers" as Helpers

MainView {
    id: launchermodular
    // Bounds behavior of the pager (stop at the content edges, no
    // rubber-band past the two clones). Resolved once here because the
    // qtdeclarative of the target registers this flag under the name
    // Flickable.StopAtBounds only (Flickable.StopAtEdges evaluates to
    // undefined, see also the shared modal lists that use the same name),
    // and because inside the pager the name Flickable resolves to the
    // attached object (pressDelay), which hides the type.
    readonly property int pagerBoundsBehavior: Flickable.StopAtBounds
    // Set by a page control that needs a horizontal drag for itself (the
    // Kodi volume slider): the pager stops reacting while it is held, so
    // the gesture cannot be stolen mid-drag. Flickable.preventStealing is
    // not usable here (the target engine rejects the attached property in
    // a loaded page).
    property bool pagerSwipeLocked: false
    // Debug logging. The pages and widgets guard their traces with
    // « if (DEBUG_MODE) console.log(...) »; DEBUG_MODE is a context property of
    // main.cpp, not a property of this file, because QML refuses a declared
    // property whose name starts with an upper case letter and because the name
    // belongs to the page contract (third-party pages under
    // ~/.launchermodular/pages read it). DebugFlags is the object that lets the
    // value change at run time: the switch below pushes the stored value into
    // it, and every later trace of any page follows, on a device as well.
    Binding {
        target: DebugFlags
        property: "enabled"
        value: launchermodular.settings.debugLoggingEnabled === true
    }
    objectName: 'mainView'
    applicationName: 'launchermodular.lut11'
    automaticOrientation: true
    // The application is designed on dark backgrounds. MainView derives the
    // Lomiri theme from this colour: a light colour selects Ambiance and makes
    // the labels dark on the dark settings pages, a dark colour selects
    // SuruDark and keeps them readable. The transparent mode only exists on
    // desktop; on Ubuntu Touch the window stays opaque.
    backgroundColor: launchermodular.effectiveBackgroundMode === "none"
                     && !Platform.isTouch ? "transparent" : "#000000"

    width: units.gu(45)
    height: units.gu(75)

    property string appVersion : "2.6.0"
    property ListModel customIconModel :  ListModel { id: customIconModel }
    property ListModel pageModel :  ListModel { id: pageModel }
    // Page components already compiled, keyed by QML file. Compiling is
    // deferred until a page first becomes active, then shared by its two
    // circular-paging entries so a page is never parsed twice.
    property var pageComponents: ({})
    property ListModel favoriteAppsModel :  ListModel { id: favoriteAppsModel }
    property variant datenow: new Date()
    property string iconCustomUrl: "../assets/placeholder-app-icon.svg"
    /// Set by the help page to replay the guided tour once back on the launcher
    property bool tutorialRequested: false
    /// Bumped when a page configuration is saved, so a live page can reload
    /// its settings without being recreated.
    property int pageConfigRevision: 0


    function getCustomIconArray() {
        var customIcon = [], hMI_l = launchermodular.customIconModel.count;
        for (var i=0; i<hMI_l; i++){
            var itemIcon = launchermodular.customIconModel.get(i);
            customIcon.push({"name": itemIcon.name, "icon": itemIcon.icon, "action": itemIcon.action});
        }

        if (DEBUG_MODE) console.log("customIconModel to array, size : "+customIcon.length);
        return customIcon;
    }

    // Stable identifier of a page, used to store its configuration in
    // settings.pageConfigsJson. Generated once and kept with the page.
    function newPageUid() {
        // "p" + horodatage en base 36 + alea (jusqu'a 4 caracteres en base 36).
        // Deux pages creees dans la meme milliseconde n'ont que l'alea pour les
        // distinguer, et l'alea peut se repeter : un uid designant la
        // configuration d'une page, deux pages identiques en partageraient les
        // reglages. On recommence donc tant que l'uid est deja pris.
        var uid;
        do {
            uid = "p" + Date.now().toString(36)
                    + Math.floor(Math.random() * 1679616).toString(36);
        } while (pageUidExists(uid));
        return uid;
    }

    function pageUidExists(uid) {
        for (var i = 0; i < pageModel.count; i++) {
            var page = pageModel.get(i)
            if (page && page.uid === uid)
                return true
        }
        return false;
    }

    // Credentials at rest. SecureStore encrypts the strings before they enter
    // Qt.labs.Settings; legacy plain strings are still accepted.
    //
    // Explicit list of the sensitive setting keys: the key name containing
    // "password" is kept for backward compatibility, plus the API keys that
    // must not be stored in plain text either.
    function isSensitiveKey(key) {
        if (!key)
            return false
        var lower = key.toLowerCase()
        if (lower.indexOf("password") !== -1)
            return true
        return lower === "apiopenweathermap"
    }

    // Whether a secret can safely be stored right now. UI pages must refuse a
    // password entry when this is false: SecureStore no longer falls back to
    // plain text, so the value could not be persisted anyway.
    function canStoreSecrets() {
        return SecureStore.keyReady()
    }

    // Local trace of the third-party content the launcher will execute: a
    // personal page added through the page management or a custom icon with
    // an action. A third-party page or icon runs with the rights of the app;
    // the log tells the user what was added and when.
    function logCustomImport(kind, name, action) {
        var line = Qt.formatDateTime(new Date(), "yyyy-MM-dd hh:mm:ss") + " "
                + kind + " " + name + (action ? " [" + action + "]" : "")
        Terminalaccess.appendLine(MySettings.getHomeLocation()
                                  + "/.launchermodular/imports.log", line)
    }

    function protectSecrets(value, key) {
        if (value === null || value === undefined)
            return value;
        if (typeof value === "string") {
            if (launchermodular.isSensitiveKey(key))
                return SecureStore.encrypt(value);
            if (key === "nextcloudAccountsJson") {
                try {
                    var accounts = JSON.parse(value);
                    for (var index = 0; index < accounts.length; index++) {
                        if (accounts[index] && accounts[index].password)
                            accounts[index].password = SecureStore.encrypt(accounts[index].password)
                    }
                    return JSON.stringify(accounts);
                } catch (error) { return value; }
            }
            return value;
        }
        if (Array.isArray(value)) {
            var list = [];
            for (var item = 0; item < value.length; item++)
                list.push(protectSecrets(value[item], key));
            return list;
        }
        if (typeof value === "object") {
            var copy = {};
            for (var name in value)
                copy[name] = protectSecrets(value[name], name);
            return copy;
        }
        return value;
    }

    function revealSecrets(value, key) {
        if (value === null || value === undefined)
            return value;
        if (typeof value === "string") {
            if (launchermodular.isSensitiveKey(key))
                return SecureStore.decrypt(value);
            if (key === "nextcloudAccountsJson") {
                try {
                    var accounts = JSON.parse(value);
                    for (var index = 0; index < accounts.length; index++) {
                        if (accounts[index] && accounts[index].password)
                            accounts[index].password = SecureStore.decrypt(accounts[index].password)
                    }
                    return JSON.stringify(accounts);
                } catch (error) { return value; }
            }
            return value;
        }
        if (Array.isArray(value)) {
            var list = [];
            for (var item = 0; item < value.length; item++)
                list.push(revealSecrets(value[item], key));
            return list;
        }
        if (typeof value === "object") {
            var copy = {};
            for (var name in value)
                copy[name] = revealSecrets(value[name], name);
            return copy;
        }
        return value;
    }

    function getNextcloudPassword() {
        return SecureStore.decrypt(launchermodular.settings.nextcloudPassword)
    }

    function setNextcloudPassword(value) {
        launchermodular.settings.nextcloudPassword = SecureStore.encrypt(value)
    }

    function secretValue(value) {
        return SecureStore.decrypt(value)
    }

    // Encrypt credentials already stored in clear text by older versions.
    // The legacy page data is migrated too; readers reveal both forms.
    function migrateCredentials() {
        // Without a persisted key, encryption is refused (no plain-text
        // fallback): leave the stored values untouched rather than replacing
        // them by nothing.
        if (!SecureStore.keyReady()) {
            console.warn("Credential migration skipped: encryption key unavailable")
            return
        }
        var password = launchermodular.settings.nextcloudPassword
        if (password.length > 0 && password.indexOf("enc:v1:") !== 0)
            setNextcloudPassword(getNextcloudPassword())
        var accounts = launchermodular.settings.nextcloudAccountsJson
        if (accounts.length > 0 && accounts.indexOf("enc:v1:") !== 0)
            setNextcloudAccountsJson(getNextcloudAccountsJson())
        // The weather API key is a secret too: encrypt the value entered by
        // older versions on first start.
        var apiKey = launchermodular.settings.apiOpenWeatherMap
        if (apiKey.length > 0 && apiKey.indexOf("enc:v1:") !== 0) {
            var encryptedApiKey = SecureStore.encrypt(apiKey)
            if (encryptedApiKey.length > 0)
                launchermodular.settings.apiOpenWeatherMap = encryptedApiKey
        }
        var all
        try { all = JSON.parse(launchermodular.settings.pageConfigsJson || "{}") } catch (error) { all = {} }
        if (!all || typeof all !== "object")
            all = {}
        var changed = false
        for (var uid in all) {
            var protectedConfig = protectSecrets(all[uid])
            if (JSON.stringify(protectedConfig) !== JSON.stringify(all[uid])) {
                all[uid] = protectedConfig
                changed = true
            }
        }
        if (changed)
            launchermodular.settings.pageConfigsJson = JSON.stringify(all)
        // Legacy page data (before the stable uid) can also contain an
        // account password. Encrypt it once; readers reveal it through
        // revealSecrets().
        for (var pageIndex = 0; pageIndex < launchermodular.pageModel.count; pageIndex++) {
            var data = launchermodular.pageModel.get(pageIndex).data
            if (!data || typeof data !== "object")
                continue
            var protectedData = protectSecrets(data, "data")
            if (JSON.stringify(protectedData) !== JSON.stringify(data))
                launchermodular.pageModel.setProperty(pageIndex, "data", protectedData)
        }
    }

    function getNextcloudAccountsJson() {
        return revealSecrets(launchermodular.settings.nextcloudAccountsJson,
                             "nextcloudAccountsJson")
    }

    function setNextcloudAccountsJson(value) {
        launchermodular.settings.nextcloudAccountsJson =
                protectSecrets(value || "", "nextcloudAccountsJson")
    }

    function getPageConfig(uid) {
        if (!uid) return ({});
        var all;
        try { all = JSON.parse(launchermodular.settings.pageConfigsJson || "{}"); } catch (error) { all = {}; }
        if (!all || typeof all !== "object")
            all = {};
        var config = all[uid];
        return (config && typeof config === "object") ? revealSecrets(config) : ({});
    }

    function setPageConfig(uid, config) {
        if (!uid) return;
        var all;
        try { all = JSON.parse(launchermodular.settings.pageConfigsJson || "{}"); } catch (error) { all = {}; }
        if (!all || typeof all !== "object")
            all = {};
        all[uid] = protectSecrets(config);
        launchermodular.settings.pageConfigsJson = JSON.stringify(all);
        launchermodular.pageConfigRevision++
    }

    function getPageArray() {
        var page = [], hM_l = launchermodular.pageModel.count;
        for (var i=0; i<hM_l; i++){
            var item = launchermodular.pageModel.get(i);
            page.push({"name": item.name, "icon": item.icon, "data":item.data, "directory":item.directory, "uid": item.uid});
        }

        if (DEBUG_MODE) console.log("pageModel to array, size : "+page.length);
        return page;
    }

    function getFavoriteAppsArray() {
        var favoriteApps = [], favAppsCount = launchermodular.favoriteAppsModel.count;
        for (var favAppIndex=0; favAppIndex<favAppsCount; favAppIndex++) {
            var itemApps = launchermodular.favoriteAppsModel.get(favAppIndex);
            // Rows the guided tour added for its favorites step (see
            // Tutorial.startDemo) are not the user's choices: never save them.
            if (itemApps.demo === true)
                continue;
            favoriteApps.push({"name": itemApps.name, "icon": itemApps.icon, "action": itemApps.action, "container": itemApps.container});
        }

        if (DEBUG_MODE) console.log("favoriteAppsModel to array, size : "+favoriteApps.length);
        return favoriteApps;
    }

    readonly property int pageCount: launchermodular.pageModel.count

    // Incremented every time the page list changes order. A `ListModel.move()`
    // changes neither the count nor a role read by position, so nothing tells
    // the views built on a position to read the model again: after a reorder
    // the pager and the bottom bar kept showing the order they had been built
    // with (docs/KNOWN_ISSUES.md item 14). The bindings which turn a position
    // into a page read this counter, which is what makes them re-evaluate.
    property int pageModelRevision: 0

    // The page list just changed order: make every view read it again, and put
    // the pager back on the page being read (its position moved with it). The
    // single entry point of the two reorder paths, right after `move`.
    function pageReordered() {
        pageModelRevision++
        clampViewIndex()
    }

    // Configuration of a page, found by its uid. The position is only a
    // fallback for an entry which has none (a list saved before pages had a
    // uid): a page which was moved, or which outlived a deletion elsewhere in
    // the list, must keep its own data instead of reading what took its old
    // slot. Pages which declare `pageUid` should use this instead of
    // `pageModel.get(pageIndex).data`.
    function pageDataFor(uid, fallbackIndex) {
        if (uid && uid !== "") {
            for (var i = 0; i < pageModel.count; i++) {
                var page = pageModel.get(i)
                if (page && page.uid === uid)
                    return page.data
            }
            // The page is gone: nothing to read, and no other page's data.
            return null
        }
        if (fallbackIndex >= 0 && fallbackIndex < pageModel.count)
            return pageModel.get(fallbackIndex).data
        return null
    }

    // Height reserved at the top of every page but Home for the shared header
    // (see pageHeader below). Single source of truth: pages use this property
    // instead of repeating the value. Full screen removes the header and gives
    // its band back to the page, so the clock and a photo fill the whole screen.
    readonly property real pageHeaderHeight: launchermodular.settings.fullScreen
                                            ? 0 : units.gu(7)

    // Look of the inline entry bars (the search fields and the "new …" fields).
    // One spec for all of them: a translucent wash of the page background
    // colour, so the wallpaper set on Home keeps showing through, with one
    // height, one radius and one font size. Used by Home (search), Todo
    // ("New todo"), Folders, Music, Videos ("Search …") and the Music
    // playlists field. The wash is always a Rectangle *behind* the content:
    // setting the opacity on the bar itself would also dim its icons and text.
    readonly property real entryBarHeight: units.gu(5)
    readonly property real entryBarRadius: units.gu(1)
    readonly property real entryBarSideMargin: units.gu(2)
    readonly property real entryBarFontSize: units.gu(1.5)
    readonly property color entryBarPlaceholderColor: "#aaaaaa"
    readonly property real entryBarWashOpacity: 0.3
    // Formerly frozen settings (never written by any UI): kept as single
    // constants so the pages do not read a profile value that cannot change.
    readonly property color surfaceColor: "#000000"
    readonly property real iconScale: 0.866525720666956
    readonly property string clockFontFamily: "DSEG7Classic"
    // Height of the bottom bar of the launcher (bottomBarLayout below). The
    // page area is anchored above the bar, so pages never dock through it;
    // the Tutorial and the settings bar use this to stay clear of it.
    readonly property real bottomBarHeight: units.gu(5)

    // Whether the page being displayed has a Settings.qml; drives the state of
    // the header gear (active, or dimmed with a message when there is nothing
    // to configure). Qt.createComponent caches components by URL, so the check
    // loads each file at most once.
    property bool contextGearVisible: false
    // Current top-level page item (the loaded page of the current pager
    // entry). The shared
    // header reads the optional page contract from it:
    //   headerTitle   : translated title (fallback: the page file name)
    //   headerActions : array of { icon, name, action, enabled?, activeColor? }
    // A page that declares none of them still gets its derived title and the
    // settings gear, so third-party pages keep working unchanged.
    readonly property var currentPageItem: {
        return view && view.currentEntry ? view.currentEntry.item : null
    }
    readonly property bool currentPageIsHome: {
        var page = currentPage()
        return page !== null && page.name === "Home.qml"
    }
    readonly property string currentPageTitle: {
        var item = launchermodular.currentPageItem
        if (item && typeof item.headerTitle === "string" && item.headerTitle.length > 0)
            return item.headerTitle
        var page = currentPage()
        if (!page)
            return ""
        return page.name.replace(/\.qml$/, "")
    }
    readonly property var currentPageActions: {
        var item = launchermodular.currentPageItem
        if (item && item.headerActions !== undefined && item.headerActions !== null)
            return item.headerActions
        return []
    }
    // Overlay that currently owns the keyboard (the pages modal). While it is
    // set, the page-switch arrows of listApp are inert; Escape closes it.
    property var activeModal: null

    function currentPage() {
        if (pageModel.count === 0)
            return null
        var real = displayToReal(view.currentIndex)
        if (real < 0 || real >= pageModel.count)
            return null
        return pageModel.get(real)
    }

    // Settings page of a page (contract: <directory><name>/Settings.qml).
    function pageSettingsUrl(page) {
        if (!page)
            return ""
        return page.directory + page.name.split(".")[0].toLowerCase() + "/Settings.qml"
    }

    function currentPageSettingsUrl() {
        return pageSettingsUrl(currentPage())
    }

    // Settings pages compiled for the context gear, by url. Qt.createComponent
    // cannot always load synchronously (documents importing the C++ plugins
    // fall back to asynchronous loading and report Loading), so the component
    // is kept and the gear refreshed once its status is known.
    property var pageSettingsComponents: ({})

    // Whether the page at index has a Settings.qml. A missing file reports
    // Component.Error immediately; a page importing the C++ plugins can be
    // Loading and is still considered configurable. Used by "Manage pages" to
    // show the per-row gear only when it would open something.
    function pageHasSettings(index) {
        if (index < 0 || index >= pageModel.count)
            return false
        var url = pageSettingsUrl(pageModel.get(index))
        if (url === "")
            return false
        var cache = launchermodular.pageSettingsComponents
        var settingsComponent = cache[url]
        if (settingsComponent === undefined) {
            settingsComponent = Qt.createComponent(url)
            cache[url] = settingsComponent
        }
        return settingsComponent !== null && settingsComponent.status !== Component.Error
    }

    // Open the settings page of the page at index (used by "Manage pages").
    // The page receives the same parameters as the context gear.
    function openPageSettings(index) {
        if (index < 0 || index >= pageModel.count)
            return
        var page = pageModel.get(index)
        var url = pageSettingsUrl(page)
        if (url === "" || !pageHasSettings(index))
            return
        pageStack.push(Qt.resolvedUrl(url),
                       { pageIndex: index, pageName: page.name, pageUid: page.uid })
    }

    function refreshContextGear() {
        var url = currentPageSettingsUrl()
        if (url === "") {
            contextGearVisible = false
            return
        }
        var cache = launchermodular.pageSettingsComponents
        var settingsComponent = cache[url]
        if (settingsComponent === undefined) {
            settingsComponent = Qt.createComponent(url)
            cache[url] = settingsComponent
            settingsComponent.statusChanged.connect(function () {
                if (settingsComponent.status === Component.Error)
                    console.warn("Page settings failed to compile:", url,
                                 settingsComponent.errorString())
                // Re-evaluate the gear of the page this component belongs to.
                if (url === launchermodular.currentPageSettingsUrl())
                    launchermodular.refreshContextGear()
            })
        }
        // A still-loading settings page shows the gear: it almost always
        // ends Ready, and a later Error re-runs this function through
        // statusChanged and hides it again.
        contextGearVisible = settingsComponent.status === Component.Ready
                || settingsComponent.status === Component.Loading
    }

    // Debounce of the settings pushes. On desktop a double click of a gear
    // (or a second click landing while the page animates in) used to push
    // the same settings page twice: the copy underneath stays in the stack
    // and every later back step shows a settings page again.
    property real lastPageSettingsPushMs: 0

    function openCurrentPageSettings() {
        var page = currentPage()
        var url = currentPageSettingsUrl()
        var index = displayToReal(view.currentIndex)
        if (!page || url === "" || !pageHasSettings(index))
            return
        var now = Date.now()
        if (now - launchermodular.lastPageSettingsPushMs < 600)
            return
        launchermodular.lastPageSettingsPushMs = now
        pageStack.push(Qt.resolvedUrl(url),
                       { pageIndex: index, pageName: page.name, pageUid: page.uid })
    }

    // Background mode: "system" (desktop/AccountsService wallpaper),
    // "default" (wallpaper bundled with the launcher), "custom" (a file
    // chosen in the picker), "color" (a flat colour from the palette, no
    // image) or "none" (transparent on desktop). Empty means
    // the settings predate the mode: keep the old behaviour, where a custom
    // image was used when present and the system wallpaper otherwise.
    readonly property string effectiveBackgroundMode: {
        if (launchermodular.settings.backgroundMode !== "")
            return launchermodular.settings.backgroundMode
        return launchermodular.settings.backgroundImage === "" ? "system" : "custom"
    }

    // Colour of the layer drawn above the wallpaper. Dark by default; the Home
    // settings offer a light one. In "color" mode the layer is not an overlay
    // but the flat colour chosen in the palette.
    readonly property color backgroundOverlayColor:
        effectiveBackgroundMode === "color"
        ? settings.backgroundCustomColor
        : (settings.backgroundOverlayLight ? "#FFFFFF" : surfaceColor)

    // Text colour readable above that layer: dark when the layer, seen at its
    // own opacity, lifts the background enough, white otherwise. The layer is
    // translucent, so a light layer at 10 % over a dark wallpaper stays a dark
    // background and keeps white text; a flat light colour or the light layer
    // at working opacity flips the text to dark. Use this (or the persisted
    // settings.textColor, which the Home settings keep in step) for any text
    // drawn above the background, never a hard-coded white.
    readonly property color backgroundTextColor: {
        var layer = backgroundOverlayColor
        var luminance = (0.299 * layer.r + 0.587 * layer.g + 0.114 * layer.b)
                        * settings.backgroundOpacity
        return luminance > 0.28 ? "#111111" : "#FFFFFF"
    }

    // Wallpaper shown behind the pages. The custom path is stored as a
    // filesystem path; Image expects a URL.
    //
    // The result is always absolute (Qt.resolvedUrl). A relative string would
    // be resolved by each Image against its own file, and the pages do not all
    // sit next to Main.qml: the preview of the Home settings, three directories
    // deeper, showed a black rectangle instead of the bundled wallpaper.
    readonly property string backgroundImageSource: {
        var mode = launchermodular.effectiveBackgroundMode
        if (mode === "none" || mode === "color")
            return ""
        if (mode === "default")
            return Qt.resolvedUrl("../assets/wallpaper.png")

        var image = launchermodular.settings.backgroundImage
        if (mode === "system" || !image || image.length === 0)
            image = MySettings.getBackgroundFile()
        if (!image || image.length === 0)
            return ""
        if (image.indexOf("file://") === 0)
            return image
        // A relative path in the settings was always understood relative to
        // this file; resolving it keeps that meaning and stays usable deeper
        // in the page tree.
        if (image.charAt(0) !== "/")
            return Qt.resolvedUrl(image)
        return "file://" + String(image).split("/").map(encodeURIComponent).join("/")
    }

    // The page list is filled entry by entry at startup. Loading the pages
    // before it is complete re-created every Loader at each insertion (and
    // therefore reloaded the RSS feeds and other network pages several
    // times). The Repeater only builds the pages once the list is ready.
    property bool pagesReady: false

    // Circular paging. With more than one page the pager holds two extra
    // entries: a clone of the last page at index 0 and a clone of the first at
    // index pageCount+1. The real page of a display index:
    function displayToReal(display) {
        if (pageCount <= 1)
            return 0
        if (display === 0)
            return pageCount - 1
        if (display === pageCount + 1)
            return 0
        return display - 1
    }

    // Icon of a page. Profiles created before the icon was stored, or entries
    // added without one, get the icon of the page directory; a personal page
    // ships that icon only by convention, and a file can be deleted after the
    // page was added, so the existence is checked here and everything that
    // draws a page icon goes through this function: an unknown page shows a
    // neutral "?" instead of an empty slot.
    readonly property string defaultPageIcon: "../assets/default-page-icon.svg"

    // Does an icon path point at a real file? The paths stored in the page
    // model are relative to qml/ (the folder of this file); absolute paths and
    // file:// URLs, the ones of personal pages, are used as they are. The
    // check goes through Terminalaccess.fileExists (a plain QFile::exists, no
    // process): this engine has no Qt.file.
    function toLocalFile(url) {
        var text = url.toString()
        if (text.indexOf("file://") === 0)
            text = text.substring("file://".length)
        return decodeURIComponent(text)
    }

    function pageIconExists(icon) {
        if (!icon || icon.length === 0)
            return false
        var path = (icon.charAt(0) === "/" || icon.indexOf("://") !== -1)
                ? icon : Qt.resolvedUrl(icon)
        return Terminalaccess.fileExists(launchermodular.toLocalFile(path))
    }

    function pageIcon(page) {
        if (page && launchermodular.pageIconExists(page.icon))
            return page.icon
        if (page && page.name) {
            var own = "pages/" + page.name.replace(".qml", "").toLowerCase()
                    + "/assets/icon.svg"
            if (launchermodular.pageIconExists(own))
                return own
        }
        return launchermodular.defaultPageIcon
    }

    function realToDisplay(real) {
        return pageCount <= 1 ? 0 : real + 1
    }

    // Select a real page from the bottom bar (mouse click or keyboard Enter).
    function gotoRealPage(real) {
        if (real === displayToReal(view.currentIndex))
            return
        view.goToDisplay(realToDisplay(real))
    }

    // The pager resets its currentIndex when its content model changes
    // (a page added or removed), and the very first fill of the model leaves it
    // on index 0. Remember the real page the user is on and put it back once
    // the layout has settled, so the circular jump and the bottom-bar icons
    // always point at a real page. Without this the index could become out of
    // range (no orange icon, no swipe).
    property int lastRealIndex: 0
    // Which page that number stands for. Removing or adding a page in "Manage
    // pages" shifts every index from the change on, so the remembered number
    // no longer names the page being read: the launcher moved one page ahead
    // and the header gear offered the configuration of that other page (seen
    // on desktop: on Clock, deleting Calendar landed the launcher on Pictures).
    // The uid of a page survives the shuffle, so the index is resolved from it
    // and the user keeps the page they were on.
    property string lastRealUid: ""
    property bool pageCountChanging: false
    // Set with the model: until a real page is current again, index 0 is the
    // parking place of the ListView, not the end of the list (see
    // rememberRealIndex).
    property bool ignoreCloneIndex: false

    // Where the remembered page is now. Its identity decides; its number is the
    // fallback for what the identity cannot answer: a page list saved before
    // pages had a uid, or the page itself, just removed by the user.
    function rememberedRealIndex() {
        var found = -1;
        if (lastRealUid !== "") {
            for (var i = 0; i < pageModel.count; i++) {
                var page = pageModel.get(i)
                if (page && page.uid === lastRealUid) {
                    found = i
                    break
                }
            }
        }
        if (found < 0)
            found = lastRealIndex
        return Math.max(0, Math.min(pageCount - 1, found))
    }

    // Keeps the two faces of the anchor in step: the number the view works
    // with, and the uid which says what that number means.
    function rememberReal(real) {
        lastRealIndex = real
        var page = real >= 0 && real < pageModel.count ? pageModel.get(real) : null
        lastRealUid = (page && page.uid) ? page.uid : ""
    }

    function rememberRealIndex() {
        if (!view || pageCount <= 0 || pageCountChanging)
            return;
        var total = pageCount > 1 ? pageCount + 2 : pageCount;
        var index = view.currentIndex;
        if (index < 0 || index >= total)
            return;
        // The two clone entries of the circular paging duplicate the first and
        // the last page. A swipe is the only gesture that should end there, so
        // remembering the page they stand for is what lets the view jump to
        // the real page and wrap again. While the page list is being (re)built
        // it is different: the ListView parks its index on 0, which is the
        // clone of the last page, and remembering it opened the launcher on the
        // last page instead of Home (report on 20.04). The view is on a real
        // page again as soon as the delegates exist, which clears the guard.
        var onClone = pageCount > 1
                && (index === 0 || index === pageCount + 1)
        if (onClone && ignoreCloneIndex)
            return;
        var real = displayToReal(index);
        if (real >= 0 && real < pageCount) {
            rememberReal(real);
            ignoreCloneIndex = false;
        }
    }

    function clampViewIndex() {
        if (!view || pageCount <= 0)
            return;
        // Called after the page list changed: look the remembered page up by
        // its identity, so removing a page anywhere in the list leaves the user
        // on the page they were reading instead of one page further.
        rememberReal(rememberedRealIndex());
        // The jump from a clone to the page it duplicates must be invisible.
        view.goToDisplay(realToDisplay(lastRealIndex), true);
    }

    // Settling after an index change. Which page the jump goes to depends on
    // how the clone was reached: a swipe that ends on a clone means the user
    // wants the page the clone stands for, while the index the ListView parks
    // on while the page list is (re)built says nothing and goes back to the
    // remembered page. `ignoreCloneIndex` cannot tell the two apart: it stays
    // armed until a real page has been current once, so a launch without any
    // page change also swallowed the first swipe onto a clone (the view slid
    // to the clone and jumped back to the first page on release).
    property bool cloneReachedBySwipe: false
    property int settleTargetEntry: -1
    property int settleAttempt: 0

    function settleViewIndex() {
        if (!view || pageCount <= 0)
            return;
        var index = view.currentIndex;
        var onClone = pageCount > 1 && (index === 0 || index === pageCount + 1);
        if (onClone && (view.moving || view.dragging)) {
            // Le saut se fait au repos. Ecrire contentX pendant la deceleration
            // du flick, c'est ecrire avant une animation qui tient encore la
            // valeur et qui continue apres nous : la vue finit sa course n'importe
            // ou, donc sur le fond de la fenetre (constate sur telephone avec un
            // balayage court, le balayage long passant sans deceleration).
            // Rester un instant sur le clone ne se voit pas : il montre la meme
            // page que sa destination. C'est movementEnded qui rejoue la fonction
            // quand le mouvement est fini.
            return;
        }
        if (!onClone) {
            if (index < 0 || index >= pageCount + 2) {
                // The model shrank under the view: go back to a real page.
                cloneReachedBySwipe = false;
                clampViewIndex();
            }
            settleTargetEntry = -1;
            settleAttempt = 0;
            return;
        }
        var real = cloneReachedBySwipe ? displayToReal(index) : rememberedRealIndex();
        var target = realToDisplay(real);
        var entry = view.entryAt(target);
        if ((!entry || !entry.item) && settleAttempt < 5) {
            // The real page an end clone stands for is not a neighbour of that
            // clone (its neighbours are the pages at the other end of the
            // list), so its Loader is asleep: wake it up and settle once it
            // has been created. Jumping before that showed the window
            // background until the page was built, which a phone makes long
            // enough to see. The clone keeps being painted meanwhile, and the
            // destination page is built hidden.
            settleTargetEntry = target;
            settleAttempt += 1;
            Qt.callLater(settleViewIndex);
            return;
        }
        settleTargetEntry = -1;
        settleAttempt = 0;
        cloneReachedBySwipe = false;
        rememberReal(real);
        ignoreCloneIndex = false;
        view.goToDisplay(target, true);
    }

    onPageCountChanged: {
        pageCountChanging = true;
        ignoreCloneIndex = true;
        Qt.callLater(function() {
            clampViewIndex();
            refreshContextGear();
            pageCountChanging = false;
        });
    }

    // Kept as a method of the launchermodular id: custom pages under
    // ~/.launchermodular/pages/ may call it. The rules live in
    // qml/helpers/Versions.js, where tools/tests/versions.test.mjs can reach
    // them (CI only compiles QML).
    function compareVersions(v1, v2) {
        return Versions.compare(v1, v2);
    }

    // persistent app settings:
    property var settings: Settings {
        id:appSettings

        property bool firstRun: true
        property bool firstRunNew: true
        property bool tutorialSeen: false
        property bool developerModeEnabled: false
        // Console logging of the pages, driven from the Home settings.
        property bool debugLoggingEnabled: false
        property string version: '0'

        property string apiOpenWeatherMap: ''
        property string unitsFormat: '&units=metric'
        property string cityName: 'Paris'

        property string backgroundAnalogHours: ''

        property string iconStyle: 'rounded'

        property color textColor: '#FFFFFF'
        // Empty means the setting predates the explicit mode; Main.qml then
        // derives it from backgroundImage.
        property string backgroundMode: ''
        property string backgroundImage: ''
        // Colour used when backgroundMode is "color" (flat colour instead of
        // a wallpaper). Chosen from a predefined palette in the Home settings.
        // Initial colour of the palette in the Home settings: the palette
        // entry point is there (see qml/pages/home/Settings.qml).
        property color backgroundCustomColor: '#1B2A41'
        // Transparency of the wallpaper picture itself, distinct from
        // backgroundOpacity (the colour layer above it). In "color" mode the
        // picture is gone and backgroundOpacity applies to the flat colour
        // instead, so this one plays no role there and stays at its default.
        property real backgroundImageOpacity: 1.0
        property real backgroundOpacity: 0.7
        property int backgroundBlur: 0
        // The colour layer above the wallpaper is dark by default (the app is
        // designed on dark backgrounds). The Home settings can switch it to
        // white; the text of the widgets follows, see backgroundOverlayColor.
        property bool backgroundOverlayLight: false

        property string folderImage: Platform.isTouch ? MySettings.getPicturesLocation()
                                              : Platform.picturesLocation()
        property bool reverseImagesSort: false
        property int imageSelectedSorting: FolderListModel.Time
        property bool openImageExternally: false
        // Hide desktop entries whose Icon could not be resolved to a real
        // image file (the app grid would otherwise show generic placeholders).
        property bool showOnlyIconApps: false
        // Home application grid: false lists every application in one grid,
        // true groups them by application type (Internet, Office, Graphics…).
        property bool homeAppsGrouped: false

        property string folderMusic: MySettings.getMusicLocation()
        property string folderVideo: MySettings.getVideoLocation()
        property real videoFontSize: 2.0
        property real musicFontSize: 2.0
        property real folderFontSize: 2.0

        property color musicFontColor: "#E95420"
        property color videoFontColor: "#E95420"
        property color folderFontColor: "#E95420"

        property string clockFontColor: "#E95420"
        property bool clockFontItalic: false
        property int clockFontWeight: Font.Normal
        property bool clockHHMMSS: true

        property string clockFontSize: "48"
        property string formatHours: '24h'

        property string searchEngine: "https://duckduckgo.com/?q="

        property int limiteDaysCalendar: 31
        property int limiteDaysWidgetEvent: 31
        property int limiteItemWidgetEvent: 6

        property var page: []
        property var customIcon: []
        property var favoriteApps: []

        property string widgetMessageClick: 'message'
        property bool widgetMessageSummary: true
        property bool widgetMessageFilterOnReceivedMessages: true
        property int numberOfCallWidget: 3
        property int numberOfMessageWidget: 3
        property string widgetCallClick: 'dial'
        property string widgetFavoriteContactClick: 'tel'

        property bool widgetVisibleClock: true
        property bool widgetVisibleWeather: false
        property bool widgetVisibleAlarm: true
        property bool widgetVisibleLastcall: true
        property bool widgetVisibleLastmessage: true
        property bool widgetVisibleEvent: true
        property int itemsToLoadPerChannel: 7
        property var selectedCalendarIds: []
        property var selectedCalendarPageIds: []

        // « Aujourd'hui » page (qml/pages/Today.qml, docs/work/page-aujourdhui):
        // its own settings, never the home widgets' (widgetVisible* stays the
        // home page's, selectedCalendarIds the Event widget's). Sections are
        // independent; the order is a list of section names; the two calendar
        // selections are page-owned (phone calendars ids, Nextcloud "url|href"
        // keys, empty = all configured) and the window defaults to the day.
        property bool todayShowAgenda: true
        property bool todayShowWeather: true
        // The alarms of the phone clock that ring on the shown day
        // (qml/pages/today/AlarmsSection.qml, maintainer 30 December). It reads
        // Lomiri.Components' AlarmModel and writes nothing.
        property bool todayShowAlarms: true
        property bool todayShowCalls: true
        property bool todayShowMessages: true
        property var todaySectionOrder: []
        property var todayCalendarIds: []
        property var todayNextcloudCalendars: []
        // The day, cut into slices (qml/pages/today/WeatherSection.qml).
        // The number proposed follows the precision the service really
        // answered with (WeatherRules.allowedSliceCounts): columns finer
        // than the data would draw a reading as if it covered a window it
        // does not cover. Eight slices of three hours, the step of the
        // free service, by default; midnight to midnight, the whole day.
        property int todayWeatherSlices: 8
        property int todayWeatherStartHour: 0
        property int todayWeatherEndHour: 24
        // Day/week toggle of that same section, kept between visits:
        // somebody who came looking for the week must not have to click
        // it again.
        property bool todayWeatherWeekly: false

        property bool fullScreen: false

        property string nextcloudUser: ''
        property string nextcloudPassword: ''
        property string nextcloudUrl: ''
        property string nextcloudBasePath: '/'
        // Accounts of the Nextcloud calendar page(s), as JSON: nested lists in
        // the page data are not serialised by the settings backend.
        property string nextcloudAccountsJson: ''
        // Last events fetched from Nextcloud. The copy is kept outside this file
        // since 29 December (qml/helpers/SnapshotStore.qml); the property is what
        // a profile of an older release still carries, read once and taken back
        // out by qml/pages/NextcloudCalendar.qml. Keep it declared: an
        // undeclared settings property fails at runtime (AGENTS.md rule 1).
        property string nextcloudCalendarCacheJson: ''
        // Snapshot of the last Nextcloud folder that was listed, same idea as the
        // calendar snapshot above: kept by qml/pages/NextcloudFolders.qml in the
        // snapshot store, and read here only to be taken out of a profile that
        // still holds one.
        property string nextcloudFoldersCacheJson: ''
        // Written by the feed settings when a feed is added or removed, read
        // by the news feeds page, which reloads once and clears it.
        property bool rssFeedChanged: false
        // Per-page configurations, indexed by the stable page uid and stored as
        // JSON because the settings backend does not serialise nested maps.
        property string pageConfigsJson: '{}'
        // Set once the Markdown help of the Notes page has been closed: the
        // lightbox then only opens from the "?" button.
        property bool launcher_markdown_help: false
        // Set when the Notes page is first set up, so the "Le Markdown" sample
        // note is created once and never recreated after the user deletes it.
        property bool launcher_notes_sample: false
        // How often the launcher asks a server for new data at most (agenda
        // Nextcloud, dossiers, actualites, meteo, guides TV): the engine is
        // qml/helpers/DataSync.qml, the choice is on the home page settings
        // (qml/pages/home/Settings.qml), and 0 means "never" - only the reload
        // buttons of the pages then fetch anything. Showing a page never does.
        property int dataRefreshMinutes: 60

    }//settings

    // Scheduling of every server fetch, so that turning to a page cannot wait
    // for a network round trip (docs/work/rafraichissement-periodique/).
    readonly property var dataSync: dataRefresher
    Helpers.DataSync {
        id: dataRefresher

        settings: launchermodular.settings
    }

    // The copies of a server answer that a page shows before the network has
    // answered (agenda, folder listing). They used to live in the settings file
    // above, where QSettings rewrote all of them for any preference saved; they
    // are one row each now (qml/helpers/SnapshotStore.qml).
    readonly property var snapshotStore: snapshotStoreRef
    Helpers.SnapshotStore {
        id: snapshotStoreRef
    }

    // The weather, read once for the whole launcher, in
    // qml/helpers/WeatherSource.qml. It sits here rather than inside the widget
    // because the home page is not the only view of it any more, and the refresh
    // engine wakes a single subscriber per key: two views subscribing would mean
    // one of them silently stopping. Idle until a view attaches, so nothing here
    // touches the network on an installation that shows no weather.
    readonly property var weatherSource: weatherSourceRef
    Helpers.WeatherSource {
        id: weatherSourceRef
    }

    // Launches the actions of application shortcuts and favourite apps with
    // the same rules and messages from the home page and the « Aujourd'hui »
    // page (qml/components/ActionLauncher.qml). It sits in the window root so
    // the PopupUtils dialogs it opens have a window to attach to.
    readonly property var actionLauncher: actionLauncherRef
    ActionLauncher {
        id: actionLauncherRef
    }

    // One cached-HTTP helper for the whole launcher, reached by the news page
    // through launchermodular.feedCache: each instance carries a self-cleaning
    // timer over one store, so an enrolling swipe - which keeps two news pages
    // alive - used to put two sweeps on one store, and the responses that were
    // being written were the first they deleted.
    //
    // This is what the user asked for on 27 December. It is worth having on its
    // own, but it is **not** what was logging "u1db: Failed to get document
    // [object Object]: No document": that was this helper reading a document by
    // its contents instead of by its docId (qml/helpers/CachedHttpRequest.qml,
    // retrieveFromCache). The same measure showed the cached answers were never
    // read back at all - every visit went to the network.
    //
    // The configuration lives here because the news page is the only consumer
    // of the store; the window of freshness follows the refresh period. A
    // refresh the user asks for does not touch this window: it passes
    // bypassCache to send() for its own requests (qml/pages/Rss.qml,
    // updateFeed), so that it cannot leave the other pages without a cache.
    readonly property var feedCache: feedCacheInstance
    Helpers.CachedHttpRequest {
        id: feedCacheInstance

        isResultJSON: false
        isLoggingEnabled: false
        // An offline page still falls back on the stored response rather than
        // answering nothing (see onlyReturnFreshCache in the helper).
        onlyReturnFreshCache: Connectivity.status !== NetworkingStatus.Offline
        // The former value, appSettings.feedCacheTimeout, was never declared in
        // this file and read as NaN (docs/KNOWN_ISSUES.md §2.4).
        cachingTimeMiliSec: dataRefresher.periodMs
        recachingFactor: 0.25
        cachedResponseIsEnough: true
    }

    // Screen blanking is inhibited only in full screen (clock or photo): back
    // in windowed mode the system must be able to turn the screen off again.
    // Music.qml keeps its own instance while a track is playing.
    ScreenSaver {
        id: fullScreenScreenSaver
        screenSaverEnabled: !launchermodular.settings.fullScreen
    }

    Timer {
        id: clockUpdater
        interval: Math.max(0, 60000-(launchermodular.datenow.getSeconds()*1000))
        running: true
        repeat: true
        onTriggered: {
            if (clockUpdater.interval !== 60000) { clockUpdater.interval = 60000 }
            launchermodular.datenow = new Date()
        }
    }

    PageStack {
        id: pageStack
        // Keyboard navigation for the whole launcher (audit: navigation
        // 100 % clavier). Key events that no focused child consumes (text
        // fields keep their arrows for the cursor) bubble up here from the
        // focus scope of the launcher page (see listApp):
        //   Left/Right : previous/next page (launcher pages only)
        //   Up/Down    : open/close the settings bar
        //   Escape     : close modal, then settings bar, then pushed page
        Keys.onPressed: {
            if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                // The launcher shows the root page: depth 0 in Lomiri's
                // PageStack, the pushed pages start at 1.
                if (launchermodular.activeModal || pageStack.depth > 0)
                    return
                if (event.key === Qt.Key_Left)
                    view.goToDisplay(view.currentIndex - 1)
                else
                    view.goToDisplay(view.currentIndex + 1)
                event.accepted = true
            } else if (event.key === Qt.Key_Escape) {
                if (launchermodular.activeModal) {
                    launchermodular.activeModal.closeModal()
                    event.accepted = true
                } else if (bottomBarSettings.position > 0) {
                    bottomBarSettings.close()
                    event.accepted = true
                } else if (pageStack.depth > 0) {
                    pageStack.pop()
                    event.accepted = true
                }
            }
        }
        // When a pushed page pops back to the launcher, its focus scope is
        // destroyed with it and the arrows would die: give the focus back to
        // the launcher page.
        onDepthChanged: if (depth === 0)
            Qt.callLater(function () { listApp.forceActiveFocus() })

        // The desktop title bar takes its height from the window, so that the
        // pages are never covered by it. On Ubuntu Touch it is invisible.
        anchors.topMargin: desktopTitleBar.visible ? desktopTitleBar.height : 0
        Page {
            id: pageLauncher
            anchors.fill: parent

            // Creates the component of a page from the stable context of this
            // Page, not from the context of a Loader delegate: the page model
            // can grow or shrink while the launcher runs, and a component
            // created in a delegate context becomes invalid when the Repeater
            // recreates its delegates. Components are cached by QML file and
            // shared by the circular-paging entries.
            function pageComponent(page) {
                var key = page.directory + page.name
                if (launchermodular.pageComponents[key])
                    return launchermodular.pageComponents[key]

                var comp
                if (page.directory === "pages/"
                        && !PageRequirements.isAvailable(Platform, page.name)) {
                    comp = pageUnavailableComponent
                } else {
                    comp = Qt.createComponent(page.directory + page.name)
                    if (comp.status === Component.Error) {
                        console.error("Failed to load component: " + page.directory + page.name + ", error: " + comp.errorString())
                        comp = pageUnavailableComponent
                    }
                }
                launchermodular.pageComponents[key] = comp
                return comp
            }

            // Shown instead of a page that cannot be loaded, most of the time
            // because an external module is missing. Kept at the Page level so
            // pageComponent() can return it from its stable context.
            Component {
                id: pageUnavailableComponent
                PageUnavailable { }
            }

            Component.onCompleted: {

                launchermodular.settings.fullScreen = false

                // A corrupted settings file can store a colour property as
                // an empty QColor variant ("@Variant(\0\0\0\x43)" with no
                // payload in the .conf). It loads as a fully transparent
                // colour, which makes every text bound to it invisible: the
                // centred status messages (EmptyStateMessage) and the header
                // simply rendered nothing. Restore the default instead of
                // shipping an unreadable launcher.
                if (launchermodular.settings.textColor.a <= 0)
                    launchermodular.settings.textColor = "#FFFFFF"

                // A desktop package must not keep the pablet paths of the
                // click build: they do not exist and the pages stayed empty.
                if (!Platform.isTouch) {
                    if (launchermodular.settings.folderImage.indexOf("/home/phablet") === 0)
                        launchermodular.settings.folderImage = Platform.picturesLocation()
                    if (launchermodular.settings.folderMusic.indexOf("/home/phablet") === 0)
                        launchermodular.settings.folderMusic = MySettings.getMusicLocation()
                    if (launchermodular.settings.folderVideo.indexOf("/home/phablet") === 0)
                        launchermodular.settings.folderVideo = MySettings.getVideoLocation()
                }

                if(launchermodular.settings.firstRunNew){
                    launchermodular.settings.page = undefined
                    launchermodular.settings.firstRunNew = false
                }

                if(Versions.isOlder(launchermodular.settings.version, appVersion)) {
                    pageStack.push(Qt.resolvedUrl("ChangeLogs.qml"))
                    launchermodular.settings.version = appVersion;
                }

                // show the guided tour once, after the launcher has settled
                if (!launchermodular.settings.tutorialSeen) {
                    tutorialStart.start()
                }

                if (DEBUG_MODE) console.log("###### on Component completion #####")

                if (typeof launchermodular.settings.customIcon === 'undefined') {
                     launchermodular.settings.customIcon = [];
                }
                if (DEBUG_MODE) console.log("Retrieve custom icon with : "+ launchermodular.settings.customIcon.length +" elements");
                var customIcon_l = launchermodular.settings.customIcon.length
                for (var i=0; i<customIcon_l; i++){
                    var customIcon = launchermodular.settings.customIcon[i];
                    launchermodular.customIconModel.insert(i,{"name": customIcon.name, "icon": customIcon.icon, "action": customIcon.action})
                }

                if (typeof launchermodular.settings.favoriteApps === 'undefined') {
                     launchermodular.settings.favoriteApps = [];
                }
                if (DEBUG_MODE) console.log("Retrieve Favorite Apps with : "+ launchermodular.settings.favoriteApps.length +" elements");
                var favoriteApps_l = launchermodular.settings.favoriteApps.length
                for (var f=0; f<favoriteApps_l; f++){
                    var itemApps = launchermodular.settings.favoriteApps[f];
                    if (DEBUG_MODE) console.log("Insert Favorite Apps with : ", JSON.stringify(itemApps));
                    // A favorite saved without a name must not reach the model
                    // as undefined (FavoriteApp would log an assignment error).
                    launchermodular.favoriteAppsModel.insert(f,{"name": (itemApps.name !== undefined && itemApps.name !== null) ? itemApps.name : "", "icon": itemApps.icon, "action": itemApps.action, "container" : itemApps.container})
                }

                // An empty list (corrupted save, interrupted first run) must
                // not leave the launcher without any page: Home is required.
                if (typeof launchermodular.settings.page === 'undefined'
                        || !launchermodular.settings.page
                        || launchermodular.settings.page.length === 0) {
                    if (DEBUG_MODE) console.log("page is undefined or empty, let's create a new one");
                    launchermodular.settings.page = [{"name": "Home.qml", "icon": "pages/home/assets/icon.svg","data":{}, "directory": "pages/"}];
                }

                if (DEBUG_MODE) console.log("Retrieve page with : "+ launchermodular.settings.page.length +" elements");
                var page_l = launchermodular.settings.page.length
                for (var p=0; p<page_l; p++){
                    var itemPage = launchermodular.settings.page[p];
                    // Pages created before the uid existed get one now; it is
                    // written back with the page list on the next save.
                    var pageUid = (itemPage.uid && itemPage.uid.length > 0) ? itemPage.uid : newPageUid();
                    launchermodular.pageModel.insert(p,{"name": itemPage.name, "icon": itemPage.icon, "data":itemPage.data, "directory":itemPage.directory, "uid": pageUid})
                }

                // Store the identifiers now: a uid generated for a page created
                // before they existed must be the same on the next run, or the
                // configuration stored for it would be lost.
                launchermodular.settings.page = getPageArray();

                migrateCredentials()

                // The list is complete: the pages can be instantiated once.
                launchermodular.pagesReady = true;
            }

            Component.onDestruction: {
                if (DEBUG_MODE) console.log("####### On component destruction ###### ");
                launchermodular.settings.page = getPageArray();
                if (DEBUG_MODE) console.log("Store page with : "+ launchermodular.settings.page.length +" elements");

                launchermodular.settings.customIcon = getCustomIconArray();
                if (DEBUG_MODE) console.log("Store customIcon with : "+ launchermodular.settings.customIcon.length +" elements");

                launchermodular.settings.favoriteApps = getFavoriteAppsArray();
                if (DEBUG_MODE) console.log("Store favoriteApps with : "+ launchermodular.settings.favoriteApps.length +" elements");
            }

            header: PageHeader {
                id: header
                visible: false
            }

            Rectangle {
                id: topBorder
                height: units.gu(0.1)
                anchors.left: parent.left
                anchors.right: parent.right
                color: "#E95420"
                visible: !launchermodular.settings.fullScreen
            }

            Rectangle {
                id: background
                anchors {
                    left: parent.left
                    right: parent.right
                    top: topBorder.bottom
                    bottom: launchermodular.settings.fullScreen ? bottomBarLayout.bottom : bottomBarLayout.top
                }
                // A Rectangle with no colour is white, and this one is what the
                // wallpaper and the colour veil are composited over. The
                // settings screens (components/SettingsPage.qml) and the
                // preview card of the Home settings both lay the same three
                // layers over black, and backgroundTextColor computes the ink
                // from a dark background - so every reading of the sliders
                // differed between the settings and the pages, and a light veil
                // at low opacity could put white text on a page washed to white
                // (maintainer report, 27 December).
                color: "#000000"

                Image {
                    id: backgroundblur
                    anchors.fill: parent;
                    source: launchermodular.backgroundImageSource
                    smooth: true
                    fillMode: Image.PreserveAspectCrop
                    // Decoding is done off the GUI thread and at the size of
                    // the window: the 4K wallpaper of a desktop no longer
                    // becomes a full-resolution texture on a phone. Keep one
                    // dimension free so the source aspect ratio is preserved;
                    // PreserveAspectCrop does the rest.
                    asynchronous: true
                    sourceSize.width: width >= height ? width : 0
                    sourceSize.height: height > width ? height : 0
                    // At radius 0 the blur effect would still run a shader for
                    // nothing: show the image directly in that case.
                    visible: launchermodular.settings.backgroundBlur <= 0
                             && launchermodular.backgroundImageSource !== ""
                    opacity: launchermodular.settings.backgroundImageOpacity
                }

                FastBlur {
                    anchors.fill: backgroundblur
                    source: backgroundblur
                    radius: launchermodular.settings.backgroundBlur
                    opacity: launchermodular.settings.backgroundImageOpacity
                    visible: launchermodular.settings.backgroundBlur > 0
                             && launchermodular.backgroundImageSource !== ""
                }

                Rectangle {
                    id: listAppBackground
                    anchors.fill: parent
                    color: launchermodular.backgroundOverlayColor
                    opacity: launchermodular.settings.backgroundOpacity

                    // This colour layer is the overlay above a wallpaper, or
                    // the only application background when no image is
                    // selected. Its opacity therefore stays adjustable in
                    // every mode: it controls readability and how much of the
                    // desktop shows through. In "color" mode it shows the
                    // palette colour instead of the overlay colour.
                }

                Rectangle {
                    id: listApp
                    anchors.fill: parent
                    color: "transparent"
                    // Holds the focus while nothing else needs it, so the key
                    // handling of pageStack is reachable from the very first
                    // key press (unhandled keys bubble up to it). The binding
                    // lets Qt restore it when the window is (re)activated;
                    // the explicit request covers the very first start.
                    focus: true
                    // Up/Down open and close the settings bar. Handled here,
                    // on the focused item itself: the Lomiri Page above
                    // consumes the vertical arrows before they bubble up.
                    Keys.onUpPressed: {
                        if (!launchermodular.activeModal && pageStack.depth === 0
                                && !launchermodular.settings.fullScreen) {
                            bottomBarSettings.open()
                            event.accepted = true
                        }
                    }
                    Keys.onDownPressed: {
                        if (!launchermodular.activeModal
                                && bottomBarSettings.position > 0) {
                            bottomBarSettings.close()
                            event.accepted = true
                        }
                    }
                    Component.onCompleted: Qt.callLater(function () {
                        listApp.forceActiveFocus()
                    })
                    // The pages of the stack are focus scopes that reset
                    // their child focus when they load; the launcher arrows
                    // and Tab would then reach nothing. Take the focus back
                    // whenever the window has no focused item at all (never
                    // steal it from a field the user is typing in).
                    onActiveFocusChanged: {
                        if (!activeFocus) {
                            Qt.callLater(function () {
                                var wnd = listApp.Window.window
                                if (wnd && wnd.activeFocusItem === null
                                        && !launchermodular.activeModal
                                        && pageStack.depth === 0)
                                    listApp.forceActiveFocus()
                            })
                        }
                    }

                    /* ******************************** LES PAGES COMMENCE ICI ******************************** */
                    // Gear of a page without Settings.qml: explains where a
                    // configuration can be added (see components/NoSettingsDialog).
                    Component {
                        id: noPageSettingsDialog
                        NoSettingsDialog {}
                    }

                    // Shared header of the launcher pages. A single instance
                    // guarantees the same title style, the same action order
                    // and the same gear position on every page. Pages provide
                    // their title and actions through the optional contract
                    // (headerTitle / headerActions); otherwise the title is
                    // derived from the file name and only the gear is shown.
                    // Home is the exception: its search bar carries the gear
                    // at its right end, so the header shows nothing there.
                    Item {
                        id: pageHeader
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                        }
                        // gu(2) top margin + gu(5) gear = gu(7): the content of
                        // the pages starts exactly below this bar.
                        height: launchermodular.pageHeaderHeight
                        visible: !launchermodular.settings.fullScreen
                        z: 3

                        Label {
                            id: pageHeaderTitle
                            anchors {
                                left: parent.left
                                leftMargin: units.gu(2)
                                right: pageHeaderActions.left
                                rightMargin: units.gu(1)
                                verticalCenter: pageGearButton.verticalCenter
                            }
                            visible: !launchermodular.currentPageIsHome
                            text: launchermodular.currentPageTitle
                            color: launchermodular.settings.textColor
                            font.pixelSize: units.gu(2.2)
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        // Page actions, in the order given by the page
                        // contract, always to the left of the gear.
                        Row {
                            id: pageHeaderActions
                            anchors {
                                right: pageGearButton.left
                                rightMargin: units.gu(1)
                                verticalCenter: pageGearButton.verticalCenter
                            }
                            height: pageGearButton.height
                            spacing: 0

                            Repeater {
                                model: launchermodular.currentPageActions

                                delegate: Rectangle {
                                    // The Repeater copies its model items into
                                    // QVariantMaps: a member that is a FUNCTION
                                    // (the contract's "action") becomes
                                    // undefined there, the key surviving — the
                                    // header buttons silently did nothing.
                                    // Read the fields from the page's own array
                                    // instead (a var property read returns the
                                    // JavaScript values unchanged), everywhere
                                    // this delegate needs them.
                                    property var actionData: launchermodular.currentPageActions[index]

                                    // gu(5) wide keeps room for the longest
                                    // titles ("Nextcloud calendar"); the touch
                                    // target is widened vertically instead (see
                                    // the MouseArea below).
                                    width: units.gu(5)
                                    height: pageHeaderActions.height
                                    color: "transparent"
                                    activeFocusOnTab: actionData !== undefined
                                                      && actionData.enabled !== false
                                    Accessible.role: Accessible.Button
                                    Accessible.name: actionData && actionData.name ? actionData.name : ""
                                    Accessible.description: actionData && actionData.description
                                                          ? actionData.description : ""
                                    Keys.onReturnPressed: {
                                        if (actionData && actionData.enabled !== false
                                                && actionData.action)
                                            actionData.action()
                                    }
                                    Keys.onSpacePressed: {
                                        if (actionData && actionData.enabled !== false
                                                && actionData.action)
                                            actionData.action()
                                    }

                                    Icon {
                                        anchors.centerIn: parent
                                        visible: !actionData.text
                                        width: units.gu(2.5)
                                        height: width
                                        name: actionData.icon ? actionData.icon : ""
                                        color: actionData.enabled === false
                                               ? "#80AEA79F"
                                               : (actionData.activeColor
                                                  ? actionData.activeColor
                                                  : launchermodular.settings.textColor)
                                    }

                                    // Optional glyph fallback for actions whose
                                    // themed icon is not guaranteed on every
                                    // target (e.g. the help "?").
                                    Label {
                                        anchors.centerIn: parent
                                        visible: !!actionData.text
                                        text: actionData.text ? actionData.text : ""
                                        color: actionData.enabled === false
                                               ? "#80AEA79F"
                                               : launchermodular.settings.textColor
                                        font.pixelSize: units.gu(2.2)
                                        font.bold: true
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        // The glyph cell is gu(5) tall; reaching
                                        // the top of the reserved band adds
                                        // gu(2) to the touch height without
                                        // stealing clicks from the page below.
                                        anchors.topMargin: -units.gu(2)
                                        enabled: actionData.enabled !== false
                                        onClicked: {
                                            if (actionData.action)
                                                actionData.action()
                                        }
                                    }

                                    FocusFrame { target: parent; radiusGu: 0.4 }
                                }
                            }
                        }

                        // Settings gear of the current page. Fixed slot on
                        // every page: topMargin gu(2), size gu(5), rightMargin
                        // gu(2). It is always there, so the position never
                        // changes; a page without Settings.qml dims it and
                        // opens a message explaining how to add a
                        // configuration instead of a settings page. Home has
                        // its own gear, docked at the right of its search bar
                        // (qml/pages/Home.qml), so the header hides this one
                        // there: one gear per screen, always the same gesture.
                        Rectangle {
                            id: pageGearButton
                            anchors {
                                right: parent.right
                                rightMargin: units.gu(2)
                                top: parent.top
                                topMargin: units.gu(2)
                            }
                            width: units.gu(5)
                            height: units.gu(5)
                            color: "transparent"
                            visible: launchermodular.pagesReady
                                     && !launchermodular.currentPageIsHome
                            opacity: launchermodular.contextGearVisible ? 1 : 0.4
                            activeFocusOnTab: visible
                            Accessible.role: Accessible.Button
                            Accessible.name: i18n.tr("Page settings")
                            Accessible.description: launchermodular.contextGearVisible
                                                    ? i18n.tr("Open the configuration of this page")
                                                    : i18n.tr("This page has no configuration yet")

                            function openSettings() {
                                if (launchermodular.contextGearVisible) {
                                    launchermodular.openCurrentPageSettings()
                                    return
                                }
                                var page = launchermodular.currentPage()
                                if (!page)
                                    return
                                PopupUtils.open(noPageSettingsDialog, pageHeader, {
                                    "pageDirectory": page.directory,
                                    "pageFileName": page.name
                                })
                            }

                            Icon {
                                anchors.centerIn: parent
                                name: "system-settings-symbolic"
                                color: launchermodular.settings.textColor
                                width: units.gu(2.5)
                                height: units.gu(2.5)
                            }

                            MouseArea {
                                anchors.fill: parent
                                // Same as the page actions: the touch target
                                // covers the whole reserved band (gu(7) tall)
                                // and reaches the window edge, while the icon
                                // stays at its fixed spot.
                                anchors.topMargin: -units.gu(2)
                                anchors.rightMargin: -units.gu(1)
                                onClicked: pageGearButton.openSettings()
                            }

                            Keys.onReturnPressed: openSettings()
                            Keys.onSpacePressed: openSettings()

                            FocusFrame {
                                target: pageGearButton
                                radiusGu: 1
                            }

                            // Initial state of the first displayed page: the
                            // gear exists once the view is set up, but no
                            // index change has fired yet.
                            Component.onCompleted: Qt.callLater(launchermodular.refreshContextGear)
                        }
                    }

                    // Pager. A horizontal ListView is used instead of a
                    // SwipeView: when currentIndex is jumped from one of the
                    // two clones back to the real entry it duplicates, the
                    // SwipeView of this Qt version keeps its internal pan
                    // position where it was. Every further swipe then settles
                    // back onto the clone and the view oscillates between the
                    // clone and the real page until it reanchors (symptom of
                    // the reported wrap-around bug). A ListView exposes its
                    // position, so the invisible jump below controls it.
                    ListView {
                        id: view
                        anchors.fill: parent
                        orientation: Qt.Horizontal
                        snapMode: ListView.SnapOneItem
                        boundsBehavior: launchermodular.pagerBoundsBehavior
                        highlightRangeMode: ListView.StrictlyEnforceRange
                        highlightMoveDuration: 200
                        // The keyboard arrows belong to the launcher (see the
                        // Keys handler of the PageStack).
                        keyNavigationWraps: false
                        // The delegate holding the Music page must never be
                        // destroyed: its Audio object is what keeps a playing
                        // track alive across page changes, and the ListView
                        // destroys every delegate leaving the cached range
                        // (a `persistItems` property would do this for one
                        // delegate only, but it exists from Qt 6.3 while the
                        // project targets Qt 5.15). The cache therefore spans
                        // the whole list, which keeps every delegate alive as
                        // an almost empty shell: the page content below is
                        // still built lazily by the Loader, only the current
                        // page, its neighbours and the kept-alive pages have
                        // an instantiated item.
                        cacheBuffer: width * (launchermodular.pageCount + 2)
                        // Full height: the shared header floats above the
                        // pages (transparent background), and every page but
                        // Home reserves its height at the top of its root.
                        // Home keeps its search bar at the very top and docks
                        // its settings gear inside that bar, so nothing jumps
                        // when paging.
                        interactive: !launchermodular.settings.fullScreen
                                     && !launchermodular.pagerSwipeLocked
                        // Display order: [clone of the last page, real pages…,
                        // clone of the first page]; starting at 1 shows the
                        // first real page.
                        currentIndex: 1

                        // Entry delegate shown at a display index. Read from
                        // the instantiated children instead of
                        // ListView.itemAtIndex(), which does not exist before
                        // Qt 5.13 (the target framework of 20.04 is 5.12).
                        property var currentEntry: null

                        function entryAt(displayIndex) {
                            if (!contentItem)
                                return null
                            var children = contentItem.children
                            for (var childIndex = 0; childIndex < children.length; childIndex++) {
                                var child = children[childIndex]
                                if (child && child.displayIndex === displayIndex)
                                    return child
                            }
                            return null
                        }

                        function refreshCurrentEntry() {
                            currentEntry = entryAt(currentIndex)
                        }

                        // Select a display index. immediate skips the slide:
                        // it is how the clone-to-real jump stays invisible,
                        // and how the view is realigned after the page list
                        // changed.
                        function goToDisplay(index, immediate) {
                            if (count <= 0 || index < 0 || index >= count)
                                return
                            cancelFlick()
                            highlightMoveDuration = immediate ? 0 : 200
                            currentIndex = index
                            if (immediate) {
                                // The resting position of that entry, read on
                                // the delegate itself. `index * width` is only
                                // right while the row starts at 0 with no gap:
                                // when the window is resized (the device gives
                                // the app its real size just after the launch),
                                // the ListView shifts its whole layout, and
                                // writing `index * width` parked the view in the
                                // empty space in front of the first page — the
                                // window background, i.e. a blank page (measured
                                // on a OnePlus N10: entry at x=3240, jump wrote
                                // 1080, contentWidth 16200 for 13 pages).
                                var resting = entryAt(index)
                                if (resting)
                                    contentX = resting.x
                                else
                                    positionViewAtIndex(index, ListView.Beginning)
                            } else {
                                positionViewAtIndex(index, ListView.Beginning)
                            }
                        }

                        Component.onCompleted: currentIndex = launchermodular.pageCount > 1 ? 1 : 0

                        // The jump is deferred while the pager is moving (see
                        // settleViewIndex): this is where it gets replayed once
                        // the flick has really stopped.
                        onMovementEnded: Qt.callLater(launchermodular.settleViewIndex)

                        // Once settled on a clone, jump to the real page it
                        // duplicates: the content is identical, so the switch
                        // is invisible and the swipe can wrap again.
                        onCurrentIndexChanged: {
                            refreshCurrentEntry()
                            launchermodular.rememberRealIndex()
                            launchermodular.refreshContextGear()
                            if (launchermodular.pageCount <= 1)
                                return
                            // Only a moving view can have been dragged onto a
                            // clone; the index the ListView sets on its own
                            // (model rebuilt, jump from the bar) is not a wish.
                            var onClone = currentIndex === 0
                                    || currentIndex === launchermodular.pageCount + 1
                            launchermodular.cloneReachedBySwipe = onClone
                                    && (view.moving || view.dragging)
                            // Defer the jump: changing currentIndex while the
                            // content model is being updated left the view on
                            // an out-of-range index.
                            if (currentIndex < 0
                                    || currentIndex >= launchermodular.pageCount + 2
                                    || onClone)
                                Qt.callLater(launchermodular.settleViewIndex)
                        }

                        // Two extra entries for the circular paging. Unlike
                        // the Repeater this replaces, view.count follows the
                        // model and never the instantiated delegates: distant
                        // pages that are not built yet cannot shrink the view
                        // below pageCount + 2 and put currentIndex
                        // out of range any more.
                        model: launchermodular.pagesReady
                               ? (launchermodular.pageCount > 1 ? launchermodular.pageCount + 2
                                                                : launchermodular.pageCount)
                               : 0
                        delegate: Item {
                            // one page per screen
                            width: view.width
                            height: view.height
                            // Exposed so the ListView can find a delegate
                            // without itemAtIndex() (Qt 5.13+).
                            property int displayIndex: index
                            // The loaded page, reachable the way the old
                            // Loader delegate exposed it: Main and Tutorial
                            // read `.item` on the current entry.
                            property var item: pageLoader.item

                            Loader {
                                id: pageLoader
                                anchors.fill: parent
                                property int realIndex: launchermodular.displayToReal(index)
                                // The page and its two neighbours are created;
                                // the others wait until they come close. Every
                                // page used to be built at startup, which
                                // delayed the first frame. The circular paging
                                // makes the first and last pages neighbours.
                                readonly property int displayDistance: {
                                    if (launchermodular.pageCount <= 1)
                                        return index === view.currentIndex ? 0 : 1
                                    var total = launchermodular.pageCount + 2
                                    var distance = Math.abs(index - view.currentIndex)
                                    return Math.min(distance, total - distance)
                                }
                                // Home stays alive, but only its real entry, not
                                // the circular clone: two active Home instances
                                // drew their widgets twice. Music keeps the
                                // running Audio object alive.
                                readonly property bool keepAlive: {
                                    // La garde (Home, Music) depend de la page assise a
                                    // cette entree. Un deplacement change cette page sans
                                    // toucher realIndex : pageModelRevision est lu ici
                                    // pour que la liaison se refasse quand l'ordre bouge.
                                    if (launchermodular.pageModelRevision < 0
                                            || realIndex < 0 || realIndex >= launchermodular.pageModel.count)
                                        return false
                                    var name = launchermodular.pageModel.get(realIndex).name
                                    if (name === "Music.qml")
                                        return true
                                    if (name !== "Home.qml")
                                        return false
                                    var homeIndex = -1
                                    for (var pageIndex = 0; pageIndex < launchermodular.pageModel.count; pageIndex++) {
                                        if (launchermodular.pageModel.get(pageIndex).name === "Home.qml") {
                                            homeIndex = pageIndex
                                            break
                                        }
                                    }
                                    return homeIndex === realIndex
                                            && index === launchermodular.realToDisplay(homeIndex)
                                }
                                active: displayDistance <= 1 || keepAlive
                                        || index === launchermodular.settleTargetEntry
                                onStatusChanged: if (status === Loader.Error)
                                    console.warn("Page failed to load:", index,
                                                 realIndex, error)
                                // No `asynchronous` here: incubating a Loader
                                // on a worker thread deadlocks the GUI thread
                                // on at least one phone platform, which makes
                                // the whole application unresponsive to touch
                                // (see docs/ARCHITECTURE.md §6.5). Pages are
                                // built on the GUI thread, and the
                                // pageComponents cache below keeps each page
                                // parsed only once.
                                // The Loader stays painted while the page is a
                                // neighbour, so swipes never show a gap; the
                                // page itself sees `visible` only while it is
                                // the current entry, as with the old
                                // SwipeView delegate, so every page's
                                // onVisibleChanged still fires when it takes
                                // over (reload hooks rely on it).
                                visible: displayDistance <= 1
                                onLoaded: {
                                    if (item) {
                                        var page = launchermodular.pageModel.get(realIndex)
                                        // Empty state: hand it what it must display
                                        if (typeof item.dependencies !== "undefined") {
                                            item.pageName = page.name
                                            item.dependencies = PageRequirements.missingModules(Platform, page.name)
                                        }
                                        // Injecte the data used for the curent page
                                        if (typeof item.pageData !== "undefined") {
                                            item.pageData = page.data
                                        }
                                        // Per-page settings need to find their own
                                        // entry in the page model.
                                        if (typeof item.pageIndex !== "undefined") {
                                            item.pageIndex = realIndex
                                        }
                                        // Per-page configuration is stored by
                                        // the stable uid, not by position: a
                                        // moved or reordered page keeps it.
                                        if (typeof item.pageUid !== "undefined") {
                                            item.pageUid = page.uid
                                        }
                                        // Inject everything before making the
                                        // page visible: onVisibleChanged reads
                                        // pageUid/pageIndex.
                                        //
                                        // Start from hidden. A page created
                                        // while it is already the current one
                                        // (a jump from the bottom bar, or a
                                        // swipe that beats the background
                                        // build) would otherwise go straight
                                        // from the default "true" to a binding
                                        // that also evaluates true: no signal,
                                        // so the reload hooks of onVisibleChanged
                                        // never ran and the page kept the
                                        // account it had read before pageUid
                                        // existed. Writing false first makes
                                        // the binding emit the change the page
                                        // expects, for every entry that takes
                                        // over.
                                        item.visible = false
                                        item.visible = Qt.binding(function() {
                                            return pageLoader.parent.displayIndex === view.currentIndex
                                        })
                                        view.refreshCurrentEntry()
                                    }
                                }
                                // The component is compiled the first time the
                                // page becomes active, then kept: an inactive
                                // Loader does not instantiate it, and paging
                                // back does not parse the page again.
                                sourceComponent: {
                                    // pageModelRevision n'influence pas le resultat :
                                    // il est lu pour la dependance. Un deplacement de
                                    // page ne change ni realIndex ni un role, donc sans
                                    // cette lecture l'entree garderait la page chargee
                                    // avant le deplacement (KNOWN_ISSUES.md item 14).
                                    if (launchermodular.pageModelRevision < 0
                                            || realIndex < 0 || realIndex >= launchermodular.pageModel.count)
                                        return null
                                    var page = launchermodular.pageModel.get(realIndex)
                                    var key = page.directory + page.name
                                    if (launchermodular.pageComponents[key])
                                        return launchermodular.pageComponents[key]
                                    if (!active)
                                        return null
                                    return pageLauncher.pageComponent(page)
                                }
                            }
                        }
                    }
                    /* ******************************** FIN DES PAGES ******************************** */
                }
            }

            /* ******************************** DEBUT DE LA BARRE EN BAS ******************************** */

            Rectangle {
                id: bottomBarLayout
                color: "#111111"
                height: launchermodular.bottomBarHeight
                visible: !launchermodular.settings.fullScreen

                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }

                Rectangle {
                    id: borderTop
                    height: units.gu(0.1)
                    anchors.left: parent.left
                    anchors.right: parent.right
                    color: "#E95420"
                    // Drawn above the opaque three-dots button, which would
                    // otherwise cut the accent line 5gu before the right edge.
                    // It has no MouseArea: input still goes to the button.
                    z: 2
                }

                MouseArea {
                    anchors.fill: parent
                    property real startMouseX
                    property real startMouseY
                    // Press origin, untouched by the scroll: the tap that
                    // selects a page is measured from there.
                    property real pressMouseX
                    property real pressMouseY
                    // Set when the gesture already meant something else (open
                    // the panel, change page, scroll the icons): the release of
                    // such a gesture must not also read as a tap.
                    property bool gestureHandled
                    onPressed: {
                       startMouseX = mouseX
                       startMouseY = mouseY
                       pressMouseX = mouseX
                       pressMouseY = mouseY
                       gestureHandled = false
                    }
                    onPositionChanged: {
                        // Only while the button is held: a MouseArea also
                        // reports hover moves, and crossing the bar with the
                        // mouse wheel (or a pointer on a desktop) flipped a
                        // page without anyone pressing anything.
                        if (!pressed)
                            return
                        var dx = mouseX - startMouseX
                        var dy = startMouseY - mouseY
                        if (dy > units.gu(2) && dy > Math.abs(dx)) {
                            // upward swipe: open the settings bar
                            bottomBarSettings.open()
                        } else if (iconsViewport.overflowing) {
                            // The row of icons is wider than the window: a
                            // horizontal swipe scrolls the icons themselves,
                            // circularly (see iconsViewport), and never
                            // changes the page: the page is chosen by
                            // tapping an icon, measured onReleased.
                            if (dx !== 0) {
                                iconsViewport.dragging = true
                                iconsViewport.shiftBy(dx)
                            }
                            startMouseX = mouseX
                        } else if (dx > units.gu(4)) {
                            gestureHandled = true
                            var nextReal = (launchermodular.displayToReal(view.currentIndex) + 1) % launchermodular.pageCount
                            view.goToDisplay(launchermodular.realToDisplay(nextReal))
                            startMouseX += units.gu(4)
                        } else if (-dx > units.gu(4)) {
                            gestureHandled = true
                            var previousReal = (launchermodular.displayToReal(view.currentIndex) - 1 + launchermodular.pageCount) % launchermodular.pageCount
                            view.goToDisplay(launchermodular.realToDisplay(previousReal))
                            startMouseX -= units.gu(4)
                        }
                    }

                    onReleased: {
                        var wasScrolling = iconsViewport.dragging
                        if (wasScrolling) {
                            // End of a carousel scroll: park the row on the
                            // nearest icon, without touching the selection.
                            iconsViewport.dragging = false
                            iconsViewport.snap()
                        }
                        // A press that did not travel and started on the row
                        // of icons selects that page. This was the delegate
                        // MouseArea's job; measuring it here keeps taps and
                        // scrolls apart (the delegates no longer intercept the
                        // press, so they never see a release of a scroll).
                        if (!gestureHandled && !wasScrolling
                                && Math.abs(mouseX - pressMouseX) <= units.gu(1)
                                && Math.abs(mouseY - pressMouseY) <= units.gu(1)
                                && mouseX < iconsViewport.width) {
                            var tappedReal = iconsViewport.realIndexAt(pressMouseX)
                            if (tappedReal >= 0
                                    && tappedReal !== launchermodular.displayToReal(view.currentIndex)) {
                                // The row must not stir: say the selection came
                                // from a tap, so the visibility restore keeps
                                // the icons where they are.
                                iconsViewport.selectionFromTap = true
                                view.goToDisplay(launchermodular.realToDisplay(tappedReal))
                                iconsViewport.selectionFromTap = false
                            }
                        }
                    }

                    // A gesture taken away by something else (a popup, a lost
                    // grab) must leave the carousel parked, not mid-scroll: a
                    // stuck `dragging` would swallow the next tap.
                    onCanceled: {
                        if (iconsViewport.dragging) {
                            iconsViewport.dragging = false
                            iconsViewport.snap()
                        }
                    }
                }

                // Window through which the page icons are seen: from the left
                // edge of the bar to the opaque three-dots button. While the
                // row of icons fits in the window, it floats centred on the
                // whole bar. Once it is wider, the bar turns into a circular
                // carousel: the row is drawn twice and its shift is kept by
                // whole periods, so turning never exposes a gap. Only a finger
                // moves it — a horizontal swipe on the bar scrolls the icons
                // and never changes the page (the page is chosen by tapping an
                // icon), and a swipe on a page carries the row one step per
                // page while the finger holds it, so that the pages and their
                // icons travel together and the current icon keeps its place.
                // Choosing a page leaves the icons where they are. The row is
                // never recentred: it only travels just enough to bring back a
                // current icon that left the window. (Audit U10 note: the
                // delegates remain keyboard and screen-reader reachable;
                // the carousel's duplicate row is deliberately not.)
                Item {
                    id: iconsViewport
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: pagesMenuButton.left
                    clip: true

                    // Geometry shared by the row, its carousel and the taps.
                    readonly property real iconWidth: units.gu(3)
                    readonly property real iconGap: units.gu(2)
                    // One icon plus the space after it.
                    readonly property real pitch: iconWidth + iconGap
                    // Full width of the row of icons (the trailing spacing
                    // after the last icon is not part of it).
                    readonly property real rowWidth: launchermodular.pageCount > 0
                                                     ? launchermodular.pageCount * pitch - iconGap : 0
                    // Width after which the row repeats itself identically.
                    readonly property real period: launchermodular.pageCount * pitch
                    readonly property bool overflowing: launchermodular.pageCount > 1
                                                       && rowWidth > width
                    // Centring shift while the row fits the window. It is
                    // centred on the whole bar (the screen), not on the
                    // window left of the three-dots button, so the icons
                    // sit in the middle of the display. The min() keeps
                    // the row's right edge out of the opaque button: as
                    // the row grows past what can be screen-centred, that
                    // edge parks against the button, then the shift falls
                    // to 0 (Home on the left edge) once the row is wider
                    // than the window — all without a jump.
                    readonly property real centerOffset:
                        Math.max(0, Math.min((bottomBarLayout.width - rowWidth) / 2,
                                             width - rowWidth))
                    // Legacy shift while the row fits (see keepCurrentVisible).
                    property real scrollX: 0
                    // Shift of the row while overflowing, kept inside
                    // (-period, 0]; the duplicate row covers the wrap, so no
                    // gap is ever shown. Nothing moves it but something under
                    // a finger — a swipe on the bar, or the pager itself
                    // travelling — never the choice of a page: tapping an icon
                    // leaves every icon exactly where it is.
                    property real carouselX: 0
                    // Where the pager is, in pages. The leading clone of the
                    // circular paging holds index 0, so 1 is the first real
                    // page.
                    readonly property real pageProgress: view && view.width > 0
                                                       ? view.contentX / view.width : 0
                    // True while a finger scrolls the carousel: the animated
                    // shift must then follow without lag or spring-back.
                    property bool dragging: false

                    // Same position expressed inside (-period, 0]: the picture
                    // repeats every period, so any shift is equivalent to one
                    // of that interval.
                    function wrapped(v) {
                        if (period <= 0)
                            return 0
                        var inside = v % period
                        if (inside > 0)
                            inside = inside - period
                        return inside === 0 ? 0 : inside
                    }

                    // Scroll the carousel by a finger delta (bar pixels).
                    function shiftBy(dx) {
                        if (period <= 0)
                            return
                        carouselX = wrapped(carouselX + dx)
                    }

                    // Place the row at a shift (used when a current icon has
                    // to be brought back into sight).
                    function scrollTo(v) {
                        carouselX = wrapped(v)
                    }

                    // Park the row on the nearest icon at the end of a
                    // scroll (the shift never moves more than half a pitch,
                    // so the wrap point is never swept across the screen).
                    function snap() {
                        if (period <= 0)
                            return
                        // Rounding can land on -period, the same picture as 0:
                        // wrapped() keeps the shift inside (-period, 0].
                        scrollTo(wrapped(Math.round(carouselX / pitch) * pitch))
                    }

                    // Watch the pager the same way `rememberRealIndex` does:
                    // while the page list is (re)built the ListView parks its
                    // index on 0, the clone of the last page, which is not the
                    // page on screen. Acting on that transient would scroll the
                    // row to the last page at startup.
                    readonly property bool pagerSettled: launchermodular.pagesReady
                                                         && !launchermodular.pageCountChanging
                                                         && !launchermodular.ignoreCloneIndex
                    // Bring the current icon back fully into the window with
                    // the smallest travel — never changes the selection.
                    // While the row fits, clamps the legacy shift (the icons
                    // do not move at all when the row fits the window).
                    function keepCurrentVisible() {
                        if (!pagerSettled)
                            return
                        var current = launchermodular.displayToReal(view.currentIndex)
                        if (current < 0)
                            return
                        if (!overflowing) {
                            var min = current * pitch + iconWidth - width
                            var max = current * pitch
                            scrollX = Math.min(Math.max(scrollX, min), max)
                            return
                        }
                        var left = -current * pitch
                        var right = left + (width - iconWidth)
                        var c = carouselX
                        // The current page is drawn twice, one period apart (the
                        // row and its copy): it is on screen when the shift puts
                        // either copy inside the window.
                        if ((c >= left && c <= right)
                                || (c >= left - period && c <= right - period))
                            return
                        // The current copy is out of the window: travel to the
                        // nearest position that brings it fully inside *and*
                        // leaves the row aligned on an icon — the icons never
                        // rest between two steps, edge of the window included.
                        // Such positions are the multiples of `pitch` between
                        // `left` and `right`, for each of the two copies; the
                        // window is wider than one pitch, so each range holds
                        // several of them. Distance is measured the short way
                        // round, the positions being periodic.
                        var aligned = [
                            Math.min(Math.max(Math.round(c / pitch) * pitch,
                                              Math.ceil(left / pitch) * pitch),
                                     Math.floor(right / pitch) * pitch),
                            Math.min(Math.max(Math.round(c / pitch) * pitch,
                                              Math.ceil((left - period) / pitch) * pitch),
                                     Math.floor((right - period) / pitch) * pitch)
                        ]
                        var best = c
                        var bestDistance = -1
                        for (var i = 0; i < aligned.length; i++) {
                            var candidate = wrapped(aligned[i])
                            var distance = Math.min(Math.abs(candidate - c),
                                                    period - Math.abs(candidate - c))
                            if (bestDistance < 0 || distance < bestDistance) {
                                bestDistance = distance
                                best = candidate
                            }
                        }
                        scrollTo(best)
                    }

                    // Real page index of the icon under a bar x coordinate
                    // of a press, or -1 (outside the drawn rows). The whole
                    // step belongs to the icon — gap included — so the touch
                    // target is `pitch` wide, not the gu(3) glyph.
                    function realIndexAt(barX) {
                        if (launchermodular.pageCount <= 0)
                            return -1
                        var shift = overflowing ? carouselX : centerOffset
                        var cell = Math.floor((barX - shift) / pitch)
                        if (cell < 0 || cell >= launchermodular.pageCount * (overflowing ? 2 : 1))
                            return -1
                        return cell % launchermodular.pageCount
                    }

                    // Watch the current page from here: the pager is declared
                    // earlier in this file, and one of its signal handlers
                    // cannot name this id before it exists.
                    //
                    // Tapping an icon is exempt from the travel below: the
                    // icons were under the finger, they stay there — even the
                    // one that is only partly inside the window. Restoring
                    // visibility is left to the gestures that move the pager
                    // themselves, to the keyboard, and to a change of width.
                    readonly property int currentReal: launchermodular.displayToReal(view.currentIndex)
                    property bool selectionFromTap: false
                    onCurrentRealChanged: {
                        if (selectionFromTap) {
                            selectionFromTap = false
                            return
                        }
                        keepCurrentVisible()
                    }
                    onPagerSettledChanged: {
                        if (pagerSettled)
                            keepCurrentVisible()
                    }

                    // The row turns with a page the finger drags: while the
                    // pager travels under a finger it carries the icons one
                    // step per page, so the current icon keeps its place. The
                    // travel is measured from where the row stood when the
                    // finger took the pager, which keeps following through the
                    // inertial slide after the release, and cancels exactly
                    // when a swipe gives up and returns to its page. Choosing
                    // a page any other way — tapping an icon, a key, a jump to
                    // a clone — moves the pager alone and leaves every icon
                    // where it is.
                    property bool followingPager: false
                    property real gestureBaseX: 0
                    property real gestureBaseProgress: 0

                    // NOT written `function onDragStarted()`. Measured on 27
                    // December in the two images of the toolchain, with a probe
                    // that emits one signal and watches which handler runs:
                    //   Qt 5.15.13 -> inline fires, classic fires, and the
                    //                  classic form prints a deprecation warning
                    //   Qt 5.12.8  -> inline fires NEVER, classic fires, and
                    //                  nothing is reported anywhere
                    // So the inline form is a silent no-op on ubuntu-sdk-20.04:
                    // the row would simply stop following a finger dragged
                    // across the pager, on the target alone, with no clue in the
                    // logs. The classic form connects on both versions; the
                    // warning it earns on 24.04 is the price decision D8 agreed
                    // to (docs/work/refacto-qualite/design-refacto-qualite.md
                    // §13). Qt 6 removes that form, which is recorded as a
                    // blocker in docs/QT6.md.
                    Connections {
                        target: view
                        onDragStarted: {
                            if (!iconsViewport.pagerSettled || !iconsViewport.overflowing)
                                return
                            iconsViewport.followingPager = true
                            iconsViewport.gestureBaseX = iconsViewport.carouselX
                            iconsViewport.gestureBaseProgress = iconsViewport.pageProgress
                        }
                        onMovementEnded: {
                            if (!iconsViewport.followingPager)
                                return
                            iconsViewport.followingPager = false
                            // The pager has come to rest: park the row on an
                            // icon, the icons never rest between two steps.
                            iconsViewport.snap()
                        }
                    }

                    onPageProgressChanged: {
                        if (!followingPager)
                            return
                        // A jump from a clone to the page it duplicates is
                        // `pageCount` pages away, a whole period: wrapped()
                        // turns it into no movement at all, as it must be.
                        carouselX = wrapped(gestureBaseX
                                            - (pageProgress - gestureBaseProgress) * pitch)
                    }

                    onWidthChanged: keepCurrentVisible()
                    onRowWidthChanged: keepCurrentVisible()
                    onOverflowingChanged: keepCurrentVisible()

                    Row {
                        id: iconsRow
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: iconsViewport.iconGap
                        // The icons, laid out one pitch apart (padding zero
                        // like the PageIndicator this replaces). While the
                        // row overflows the window, a second copy of it is
                        // drawn right after, so the wrapped carousel shift
                        // never shows an empty stretch.
                        Repeater {
                            model: launchermodular.pageCount
                                   * (iconsViewport.overflowing ? 2 : 1)
                            delegate: Rectangle {
                                // Page this cell shows: the duplicate half
                                // of the carousel repeats the first one.
                                readonly property int realIndex:
                                    index % launchermodular.pageCount
                                height: units.gu(4)
                                width: iconsViewport.iconWidth
                                color: "transparent"
                                // Keyboard: Tab reaches the page icons, Enter or
                                // Space selects the page. The duplicate half of
                                // the carousel is not reachable: a page must be
                                // found once, not twice.
                                activeFocusOnTab: index < launchermodular.pageCount
                                Accessible.role: Accessible.PageTab
                                Accessible.ignored: index >= launchermodular.pageCount
                                // L'entree du modele que cette cellule dessine.
                                // pageModelRevision est lu pour la dependance : un
                                // deplacement de page ne change ni realIndex ni un
                                // role, donc sans cette lecture l'icone resterait
                                // celle d'avant le deplacement (item 14).
                                readonly property var pageEntry:
                                    launchermodular.pageModelRevision >= 0
                                    && realIndex >= 0 && realIndex < launchermodular.pageModel.count
                                    ? launchermodular.pageModel.get(realIndex) : null
                                Accessible.name: pageEntry
                                                 ? pageEntry.name.split(".")[0] : ""
                                Keys.onReturnPressed: launchermodular.gotoRealPage(realIndex)
                                Keys.onSpacePressed: launchermodular.gotoRealPage(realIndex)
                                FocusFrame {
                                    target: parent
                                    radiusGu: 0.5
                                }
                                Icon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: pageEntry ? launchermodular.pageIcon(pageEntry)
                                                      : launchermodular.defaultPageIcon
                                    height: units.gu(2)
                                    width: units.gu(2)
                                    color: realIndex === launchermodular.displayToReal(view.currentIndex) ? "#E95420" : "#FFFFFF"
                                    id: iconBottomBar
                                    antialiasing: true
                                    visible: false
                                }
                                ColorOverlay{
                                    anchors.fill: iconBottomBar
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: iconBottomBar
                                    color: realIndex === launchermodular.displayToReal(view.currentIndex) ? "#E95420" : "#FFFFFF"
                                    antialiasing: true
                                }
                            }
                        }
                        transform: Translate {
                            x: iconsViewport.overflowing
                               ? iconsViewport.carouselX
                               : iconsViewport.centerOffset - iconsViewport.scrollX
                            Behavior on x {
                                // Disabled while a finger scrolls the row, and
                                // while the pager itself moves: in both cases
                                // the row must follow without lag.
                                enabled: !iconsViewport.dragging && !view.moving
                                NumberAnimation { duration: 150 }
                            }
                        }
                    }
                }
                // first time running
                Rectangle {
                    id: tutorialConfig
                    // the guided tour explains the same gesture, and a launcher
                    // the user has already composed does not need the hint: it
                    // covers the bar, so its mask would keep the page icons out
                    // of sight. Only the single default page counts as not yet
                    // configured. Adding a page dismisses it for good (see the
                    // Connections near the end of this file), as does opening
                    // the configuration bar once.
                    visible: launchermodular.settings.firstRun && !launchermodular.tutorialRequested
                             && launchermodular.pageCount <= 1
                    color:"#111111"
                    height: units.gu(5)

                    anchors {
                        top: bottomBarLayout.top
                        topMargin: 2
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }

                    Icon {
                        anchors.right: staticText.left
                        anchors.rightMargin: units.gu(1)
                        anchors.verticalCenter: parent.verticalCenter
                        width: units.gu(2)
                        height: units.gu(2)
                        name: "up"
                        visible: Platform.isTouch
                    }

                    Text {
                        id:staticText
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: "darkgray"
                        text: Platform.isTouch
                              ? i18n.tr("Swipe up to configure the launcher")
                              : i18n.tr("Drag up on the bottom bar to configure the launcher")
                    }

                    Icon {
                        anchors.left: staticText.right
                        anchors.leftMargin: units.gu(1)
                        anchors.verticalCenter: parent.verticalCenter
                        width: units.gu(2)
                        height: units.gu(2)
                        name: "up"
                        visible: Platform.isTouch
                    }

                }

                // Page management button: three dots opening the pages modal
                // (reorder, remove, add). The dots are drawn rather than taken
                // from an icon theme: a "more vertical" symbolic icon is not
                // guaranteed on every target.
                Rectangle {
                    id: pagesMenuButton
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: units.gu(5)
                    // Same opaque surface as the bar: nothing may remain
                    // visible under the dots, and it sits above the page
                    // icons in the stacking order.
                    color: "#111111"
                    z: 1
                    // Plain Rectangle: expose it to assistive technologies
                    // like the button it is (audit U10).
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n.tr("Manage pages")

                    Column {
                        anchors.centerIn: parent
                        spacing: units.gu(0.2)
                        Repeater {
                            model: 3
                            Rectangle {
                                // Condensed dots: clearly smaller than the
                                // gu(2) page icons, so the button reads as a
                                // menu affordance, not as another page.
                                width: units.gu(0.6)
                                height: width
                                radius: width / 2
                                color: "#FFFFFF"
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: pagesModal.openModal()
                    }
                }

                transform: Translate {
                    y: -(bottomBarSettings.position * bottomBarSettings.height)
                }

            }

            // Dim + dismiss layer of the settings bar (replaces the modal
            // behaviour of the former Drawer).
            Rectangle {
                anchors.fill: parent
                visible: bottomBarSettings.position > 0
                color: "#40000000"

                MouseArea {
                    anchors.fill: parent
                    onClicked: bottomBarSettings.close()
                }
            }

            // Full screen hides the bottom bar: keep a thin edge strip so the
            // settings bar can still be opened.
            MouseArea {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: units.gu(1.5)
                visible: launchermodular.settings.fullScreen
                property real startX: 0
                property real startY: 0
                onPressed: {
                    startX = mouseX
                    startY = mouseY
                }
                onPositionChanged: {
                    var dy = startY - mouseY
                    if (dy > units.gu(1.5) && dy > Math.abs(mouseX - startX)) {
                        bottomBarSettings.open()
                    }
                }
                // With the bar hidden, a plain click on the strip also opens
                // it (no swipe needed with a mouse).
                onClicked: bottomBarSettings.open()
            }

            // Settings bar of the bottom edge. A plain item and not a
            // QtQuick.Controls Drawer: the Drawer is reparented into the window
            // overlay, which rotates its popups by 90° when the window is wider
            // than tall (QQuickOverlay + contentOrientation). The page content is
            // not rotated, so the bar showed up as a vertical strip along the
            // left edge and left a grey band at the bottom after a desktop
            // window resize. An item follows the page geometry.
            Item {
                id: bottomBarSettings
                anchors {
                    left: parent.left
                    right: parent.right
                }
                height: units.gu(9)
                // 0 = closed (below the page edge), 1 = fully open.
                property real position: 0
                y: parent.height - position * height

                function open() {
                    position = 1
                    launchermodular.settings.firstRun = false
                }

                function close() {
                    position = 0
                }

                Behavior on position {
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }

                // Same dark surface as the rest of the launcher (the former
                // white background made the bar unreadable in the dark theme).
                Rectangle {
                    anchors.fill: parent
                    color: "#111111"
                }

                // Swipe down on an empty part of the bar closes it; the entry
                // items have their own MouseArea and keep priority.
                MouseArea {
                    anchors.fill: parent
                    property real startY: 0
                    onPressed: startY = mouseY
                    onPositionChanged: {
                        if (mouseY - startY > units.gu(2)) {
                            bottomBarSettings.close()
                        }
                    }
                }

                RowLayout {
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    height: units.gu(8)

                    Rectangle {
                        height: parent.height
                        Layout.fillWidth: true
                        Layout.minimumWidth:units.gu(3)
                        color: "transparent"
                        id: recAddIcon
                        Icon {
                            id: iconWidget
                            anchors.horizontalCenter: recAddIcon.horizontalCenter
                            anchors.top: recAddIcon.top
                            anchors.topMargin: 1
                            name: "view-expand"
                            height: units.gu(3)
                            width: units.gu(3)
                        }

                        Text {
                            anchors.top: iconWidget.bottom
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width
                            text: i18n.tr("Add custom icon")
                            color: "#FFFFFF"
                            font.pixelSize: units.gu(1)
                            wrapMode:Text.WordWrap
                        }

                        MouseArea {
                            anchors.fill: parent
                            onPressed: {
                                customIconDialogue.visible = true
                                bottomBarSettings.close()
                            }
                        }
                    }

                    Rectangle {
                        height: parent.height
                        Layout.fillWidth: true
                        Layout.minimumWidth:units.gu(3)
                        color: "transparent"
                        id: recPage
                        Icon {
                            id: iconPage
                            anchors.horizontalCenter: recPage.horizontalCenter
                            anchors.top: recPage.top
                            anchors.topMargin: 6
                            name: "browser-tabs"
                            height: units.gu(3)
                            width: units.gu(3)
                        }

                        Text {
                            anchors.top: iconPage.bottom
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width
                            text: i18n.tr("Manage pages")
                            color: "#FFFFFF"
                            font.pixelSize: units.gu(1)
                            wrapMode:Text.WordWrap
                        }

                        MouseArea {
                            anchors.fill: parent
                            onPressed: {
                                pageStack.push(Qt.resolvedUrl("Pagemanagement.qml"))
                                bottomBarSettings.close()
                            }
                        }
                    }

                    // No "Configure Launcher" entry any more: the global
                    // Settings.qml page was removed. Developer mode moved to
                    // the Home settings, and the "Dark background" switch was
                    // dropped (it conflicted with the wallpaper and colour
                    // background settings).

                    Rectangle {
                        height: parent.height
                        Layout.fillWidth: true
                        Layout.minimumWidth:units.gu(3)
                        color: "transparent"
                        id: recFlashAuto
                        Icon {
                            id: iconAuto
                            anchors.horizontalCenter: recFlashAuto.horizontalCenter
                            anchors.top: recFlashAuto.top
                            anchors.topMargin: 6
                            name: "flash-auto"
                            height: units.gu(3)
                            width: units.gu(3)
                        }

                        Text {
                            anchors.top: iconAuto.bottom
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width
                            text: i18n.tr("Autostart")
                            color: "#FFFFFF"
                            font.pixelSize: units.gu(1)
                            wrapMode:Text.WordWrap
                        }

                        MouseArea {
                            anchors.fill: parent
                            onPressed: {
                                pageStack.push(Qt.resolvedUrl("Autostart.qml"))
                                bottomBarSettings.close()
                            }
                        }
                    }

                    Rectangle {
                        height: parent.height
                        Layout.fillWidth: true
                        Layout.minimumWidth:units.gu(3)
                        color: "transparent"
                        id: recHelp
                        Icon {
                            id: iconHelp
                            anchors.horizontalCenter: recHelp.horizontalCenter
                            anchors.top: recHelp.top
                            anchors.topMargin: 6
                            name: "help"
                            height: units.gu(3)
                            width: units.gu(3)
                        }

                        Text {
                            anchors.top: iconHelp.bottom
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width
                            text: i18n.tr("Help")
                            color: "#FFFFFF"
                            font.pixelSize: units.gu(1)
                            wrapMode:Text.WordWrap
                        }

                        MouseArea {
                            anchors.fill: parent
                            onPressed: {
                                pageStack.push(Qt.resolvedUrl("Help.qml"))
                                bottomBarSettings.close()
                            }
                        }
                    }

                    Rectangle {
                        height: parent.height
                        Layout.fillWidth: true
                        Layout.minimumWidth:units.gu(3)
                        color: "transparent"
                        id: recInfo
                        Icon {
                            id: iconAbout
                            anchors.horizontalCenter: recInfo.horizontalCenter
                            anchors.top: recInfo.top
                            anchors.topMargin: 6
                            name: "info"
                            height: units.gu(3)
                            width: units.gu(3)
                        }

                        Text {
                            anchors.top: iconAbout.bottom
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width
                            text: i18n.tr("About")
                            color: "#FFFFFF"
                            font.pixelSize: units.gu(1)
                            wrapMode:Text.WordWrap
                        }

                        MouseArea {
                            anchors.fill: parent
                            onPressed: {
                                pageStack.push(Qt.resolvedUrl("ChangeLogs.qml"))
                                bottomBarSettings.close()
                            }
                        }
                    }

                }
            }

            /* ******************************** FIN DE LA BARRE EN BAS ******************************** */

            // Modal de gestion des pages (bouton 3 points de la barre du bas).
            // Déclaré après la barre de réglages pour la recouvrir.
            PagesModal {
                id: pagesModal
                // Keyboard: while the modal is open it owns the focus, Escape
                // closes it, and the global page-switch arrows stay inert.
                focus: visible
                Keys.onEscapePressed: {
                    pagesModal.closeModal()
                    event.accepted = true
                }
                onVisibleChanged: {
                    launchermodular.activeModal = visible ? pagesModal : null
                    // Give the focus back to the launcher so the arrows work
                    // again after the modal closes.
                    if (!visible)
                        listApp.forceActiveFocus()
                }
            }

            Rectangle {
                id: customIconDialogue
                anchors.fill: parent
                opacity: 0.9
                color: Theme.palette.normal.overlay
                visible: false
                MouseArea {
                    anchors.fill: parent
                    onClicked: customIconDialogue.visible = false
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width*0.75
                    height: parent.height*0.65
                    radius: units.gu(2)
                    color: Theme.palette.normal.background
                    MouseArea {
                        anchors.fill: parent
                    }

                    Flickable {
                        id: flickable
                        anchors.fill: parent
                        anchors.topMargin: units.gu(2)
                        contentHeight: customIconColumn.height+units.gu(2)
                        flickableDirection: Flickable.VerticalFlick
                        clip: true
                        maximumFlickVelocity : units.gu(10)*100
                        flickDeceleration: 2500

                        Column {
                            id: customIconColumn
                            width: parent.width-units.gu(4)
                            spacing: units.gu(2)
                            anchors.horizontalCenter: parent.horizontalCenter
                            // Plain translated strings: the OptionSelector
                            // delegate paints them with the theme's own text
                            // colours. Wrapping them in <font color=…> froze a
                            // palette value at creation time and put HTML inside
                            // translatable strings.
                            property var modelCustom: [
                              { title: i18n.tr("Website"), descr: i18n.tr("Open this URL in the web browser"), style:"website" },
                              { title: i18n.tr("Terminal command"), descr: i18n.tr("Run a command in a terminal"), style:"terminal" },
                              { title: i18n.tr("Launch app"), descr: i18n.tr("Launch an app"), style:"appid" }
                            ]

                            Image {
                                id: imageSource
                                visible: false
                                source: launchermodular.iconCustomUrl
                            }

                            LomiriShape {
                                id: webAppIcon
                                source: imageSource
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: units.gu(15)
                                height: width
                                color: Theme.palette.normal.base
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        // Picking an image goes through the content hub
                                        // (Lomiri.Content). Without that module the page
                                        // cannot open, so the click would do nothing.
                                        if (Platform.hasContentModule) {
                                            pageStack.push(Qt.resolvedUrl("ImportPage.qml"));
                                        } else {
                                            console.warn("Icon picker unavailable: Lomiri.Content module missing")
                                        }
                                    }
                                }
                                Label {
                                    visible: imageSource.source === "../assets/placeholder-app-icon.svg"
                                    anchors.fill: parent
                                    anchors.margins: units.gu(1)
                                    anchors.topMargin: webAppIcon.height / 1.4
                                    text: i18n.tr("SVG or PNG icon. 1:1 ratio")
                                    wrapMode: Text.Wrap
                                }
                            }

                            // LauncherTextField, not a bare QtQuick.Controls
                            // TextField: the Controls style is light and does
                            // not follow the Lomiri theme, which made the text
                            // (white in the dark theme) invisible on the light
                            // field. The component carries its own dark surface,
                            // readable on a light card as well as a dark one.
                            LauncherTextField {
                                id: appTitle
                                width: parent.width
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                }
                                placeholderText: i18n.tr("The title to be shown in the app list")
                            }

                            ListItem.ItemSelector {
                                id: typeIconCustom
                                width: parent.width
                                model: customIconColumn.modelCustom
                                delegate: OptionSelectorDelegate {
                                    property var item: model.modelData ? model.modelData : model
                                    text: item.title
                                    subText: item.descr
                                }
                            }

                            LauncherTextField {
                                id: appAction
                                width: parent.width
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                }
                                inputMethodHints: Qt.ImhNoAutoUppercase
                                placeholderText: {
                                    if(typeIconCustom.model[typeIconCustom.selectedIndex].style === "website"){i18n.tr("Action, for example ")+"https://forums.ubports.com/"}
                                    else if(typeIconCustom.model[typeIconCustom.selectedIndex].style === "terminal"){i18n.tr("Action, for example ")+"sudo reboot"}
                                    else if(typeIconCustom.model[typeIconCustom.selectedIndex].style === "appid"){i18n.tr("Action, for example ")+"dialer-app.desktop"}
                                    else ""
                                }
                            }

                            // Explains why "Create icon" refused the action,
                            // in place instead of silently doing nothing.
                            Label {
                                id: customIconError
                                width: parent.width
                                visible: text.length > 0
                                wrapMode: Text.WordWrap
                                color: "#E95420"
                                text: ""
                            }

                            Item {
                                anchors.topMargin: units.gu(2)
                                anchors.top: parent.bottom
                                width: parent.width
                                Button {
                                    anchors.left: parent.left
                                    id: okButton
                                    text: i18n.tr("Create icon")
                                    height: units.gu(4)
                                    width: (parent.width/2)-units.gu(2)
                                    contentItem: Text {
                                        text: okButton.text
                                        font: okButton.font
                                        color: "#ffffff"
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                    }

                                    background: Rectangle {
                                        radius: units.gu(1.5)
                                        color: "#0E8420"
                                    }

                                    property string actionIcon: ""

                                    onClicked: {
                                        var style = typeIconCustom.model[typeIconCustom.selectedIndex].style
                                        customIconError.text = ""
                                        if (style === "website") {
                                            // Validate the scheme at creation:
                                            // a persisted action must never
                                            // carry an arbitrary protocol.
                                            if (!UrlGuard.isHttpUrl(appAction.text)) {
                                                customIconError.text = i18n.tr("Enter a web address starting with http:// or https://")
                                                return
                                            }
                                            okButton.actionIcon = "browser:///"+appAction.text
                                        }
                                        if (style === "terminal") {
                                            // Without developer mode, only the
                                            // allow-listed simple commands.
                                            if (!launchermodular.settings.developerModeEnabled
                                                    && !Terminalaccess.isCommandAllowed(appAction.text)) {
                                                customIconError.text = i18n.tr("Only simple commands are allowed without developer mode. Enable developer mode in the settings to run custom commands.")
                                                return
                                            }
                                            okButton.actionIcon = "terminal:///"+appAction.text
                                        }
                                        if (style === "appid"){ okButton.actionIcon = "application:///"+appAction.text  }
                                        launchermodular.customIconModel.append({"name": appTitle.text, "icon": launchermodular.iconCustomUrl, "action": okButton.actionIcon})
                                        launchermodular.settings.customIcon = launchermodular.getCustomIconArray()
                                        AppHandler.sort();
                                        if (style === "terminal")
                                            launchermodular.logCustomImport("icon", appTitle.text, okButton.actionIcon)

                                        launchermodular.iconCustomUrl = "../assets/placeholder-app-icon.svg"
                                        appTitle.text = ""
                                        okButton.actionIcon = ""
                                        appAction.text = ""

                                        customIconDialogue.visible = false

                                    }
                                }

                                Button{
                                    anchors.right: parent.right
                                    height: units.gu(4)
                                    width: (parent.width/2)-units.gu(2)
                                    contentItem: Text {
                                        text: i18n.tr("Cancel")
                                        font: okButton.font
                                        color: Theme.palette.normal.overlay
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                    }
                                    background: Rectangle {
                                        radius: units.gu(1.5)
                                        color: Theme.palette.normal.overlaySecondaryText
                                    }

                                    onClicked: {
                                        launchermodular.iconCustomUrl = "../assets/placeholder-app-icon.svg"
                                        appTitle.text = ""
                                        okButton.actionIcon = ""
                                        appAction.text = ""
                                        customIconDialogue.visible = false
                                    }

                                }
                            }
                        }
                    }
                }
            }

            /* ******************************** LE MASQUE PEDAGOGIQUE ******************************** */

            Tutorial {
                id: tutorial

                anchors.fill: parent

                // asked for at the first run (Main.qml) or from the help page
                // (Help.qml), and shown only once back on the launcher itself.
                // The page of the launcher is never pushed on the stack, so
                // whatever covers it is the current page, and there is none
                // while the launcher is the screen the user sees
                visible: launchermodular.tutorialRequested && !pageStack.currentPage

                bottomBar: bottomBarLayout
                pageView: view

                // the automatic tour is a one-off, from the first run on
                onVisibleChanged: {
                    if (visible) {
                        launchermodular.settings.tutorialSeen = true
                    }
                }

                onFinished: launchermodular.tutorialRequested = false

                // "Get started" does not just close the tour: it opens the
                // page chooser. The pages are added by PagesSetup.qml, which
                // also offers the settings of the Nextcloud pages.
                onSetupRequested: {
                    launchermodular.tutorialRequested = false
                    pageStack.push(Qt.resolvedUrl("PagesSetup.qml"))
                }
            }

            /* Gives the launcher the time to settle before the tour is asked
               for: a first run also opens the change log page, and the tour has
               to wait for it instead of flashing over it. The first page needs
               this time to load, as the tour points at its parts. */
            Timer {
                id: tutorialStart
                interval: 1500
                onTriggered: launchermodular.tutorialRequested = true
            }
        }
    }

    // The bottom-bar hint ("Drag up on the bottom bar to configure the
    // launcher") hides the page icons behind an opaque mask: it is meant for a
    // launcher the user has not composed yet. As soon as there is more than
    // the single default page, the user knows how to add one, so the hint is
    // dismissed and the choice is persisted: it does not come back on the next
    // starts. This also covers pages added by the guided tour's chooser
    // (PagesSetup.qml), which never opens the configuration bar itself.
    Connections {
        target: launchermodular.pageModel
        onCountChanged: {
            if (launchermodular.settings.firstRun && launchermodular.pageModel.count > 1)
                launchermodular.settings.firstRun = false
        }
    }

    /* ******************************** BARRE DE FENETRE (DESKTOP) ******************************** */

    // The desktop packages are frameless (see main.cpp). This slim internal bar
    // replaces the window manager decoration: drag it to move the window, use
    // the buttons to minimize or close it. It is hidden under Ubuntu Touch,
    // where Lomiri manages the window, and then the pages keep their full
    // height (anchors.topMargin of the PageStack above).
    Rectangle {
        id: desktopTitleBar
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: units.gu(2.6)
        color: "#111111"
        visible: WindowController !== null && WindowController.frameless
        z: 100

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onPressed: WindowController.beginMove()
            onDoubleClicked: WindowController.toggleFullScreen()
        }

        Text {
            anchors {
                left: parent.left
                leftMargin: units.gu(1)
                verticalCenter: parent.verticalCenter
            }
            text: i18n.tr("Launcher Modular")
            color: "#ffffff"
            opacity: 0.7
            font.pixelSize: units.dp(12)
        }

        Row {
            anchors {
                right: parent.right
                rightMargin: units.gu(0.6)
                verticalCenter: parent.verticalCenter
            }
            spacing: units.gu(0.4)

            Rectangle {
                width: units.gu(2.2)
                height: units.gu(2)
                radius: units.gu(0.2)
                color: minimizeArea.pressed ? "#333333" : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "–"
                    color: "#ffffff"
                    font.pixelSize: units.dp(14)
                }

                MouseArea {
                    id: minimizeArea
                    anchors.fill: parent
                    onClicked: WindowController.minimize()
                }
            }

            Rectangle {
                width: units.gu(2.2)
                height: units.gu(2)
                radius: units.gu(0.2)
                color: closeArea.pressed ? "#c7162b" : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "×"
                    color: "#ffffff"
                    font.pixelSize: units.dp(16)
                }

                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    onClicked: WindowController.closeWindow()
                }
            }
        }
    }

    // Resize handles of the frameless desktop window: four edges and four
    // corners. Each one starts a resize from the corresponding Qt::Edges mask
    // (TopEdge 1, LeftEdge 2, RightEdge 4, BottomEdge 8).
    Item {
        id: desktopResizeHandles
        anchors.fill: parent
        visible: WindowController !== null && WindowController.frameless
        z: 101

        MouseArea {
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: units.gu(0.4)
            cursorShape: Qt.SizeVerCursor
            onPressed: WindowController.beginResize(1)
        }
        MouseArea {
            anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
            height: units.gu(0.4)
            cursorShape: Qt.SizeVerCursor
            onPressed: WindowController.beginResize(8)
        }
        MouseArea {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: units.gu(0.4)
            cursorShape: Qt.SizeHorCursor
            onPressed: WindowController.beginResize(2)
        }
        MouseArea {
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: units.gu(0.4)
            cursorShape: Qt.SizeHorCursor
            onPressed: WindowController.beginResize(4)
        }
        MouseArea {
            anchors { top: parent.top; left: parent.left }
            width: units.gu(0.6)
            height: units.gu(0.6)
            cursorShape: Qt.SizeFDiagCursor
            onPressed: WindowController.beginResize(3)
        }
        MouseArea {
            anchors { top: parent.top; right: parent.right }
            width: units.gu(0.6)
            height: units.gu(0.6)
            cursorShape: Qt.SizeBDiagCursor
            onPressed: WindowController.beginResize(5)
        }
        MouseArea {
            anchors { bottom: parent.bottom; left: parent.left }
            width: units.gu(0.6)
            height: units.gu(0.6)
            cursorShape: Qt.SizeBDiagCursor
            onPressed: WindowController.beginResize(10)
        }
        MouseArea {
            anchors { bottom: parent.bottom; right: parent.right }
            width: units.gu(0.6)
            height: units.gu(0.6)
            cursorShape: Qt.SizeFDiagCursor
            onPressed: WindowController.beginResize(12)
        }
    }
}
