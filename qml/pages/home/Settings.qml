import QtQuick 2.12
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.12
import QtQuick.Window 2.12
import QtGraphicalEffects 1.12
import Lomiri.Components 1.3
import Lomiri.Components.ListItems 1.3 as ListItemHeader
import AppHandler 1.0
import Lomiri.Components.Themes 1.3
import Platform 1.0
import "../../components"

SettingsPage {
    id: pageSettingsHome

    // Injected by Pagemanagement: the settings entry of a page knows which
    // page it configures (pageIndex is kept for compatibility, pageUid is the
    // stable identifier used by the per-page configuration).
    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""
    property string homePage: i18n.tr("home")

    property var iconStyleModel: [
        { title: i18n.tr("None"), descr: i18n.tr("Unstyled icons"), style: "none" },
        { title: i18n.tr("Rounded"), descr: i18n.tr("Rounded icons"), style: "rounded" }
    ]

    property var searchEngineModel: [
        { name: "Duckduckgo", value: "https://duckduckgo.com/?q=" },
        { name: "Ecosia", value: "https://www.ecosia.org/search?q=" },
        { name: "Qwant", value: "https://www.qwant.com/?q=" },
        { name: "Bing", value: "https://www.bing.com/search?q=" },
        { name: "Yahoo", value: "https://search.yahoo.com/search?p=" },
        { name: "Google", value: "https://www.google.com/search?q=" }
    ]

    // Text colours of the Appearance card: the card now paints the live
    // background, so its labels follow it instead of being hard-coded white
    // (see launchermodular.backgroundTextColor).
    readonly property color appearanceInk: launchermodular.backgroundTextColor
    readonly property color appearanceInkDim:
        Qt.rgba(appearanceInk.r, appearanceInk.g, appearanceInk.b, 0.72)

    // The favourite picker follows the Home grid's filter: entries whose icon
    // could not be resolved to a real file are left out when "Only show
    // applications with an icon" is on. Same rule as Home.qml hasUsableIcon.
    property var pickerAppIndexes: []

    // Periods offered for the data that comes from a server; 0 means "only when
    // I ask" (docs/work/rafraichissement-periodique/). 60 minutes is the default
    // declared in the Settings block of Main.qml; a stored value that is not
    // proposed (an older release, an edited profile) falls back on it.
    readonly property var refreshModel: [
        { value: 15, name: i18n.tr("15 minutes") },
        { value: 30, name: i18n.tr("30 minutes") },
        { value: 60, name: i18n.tr("1 hour") },
        { value: 180, name: i18n.tr("3 hours") },
        { value: 360, name: i18n.tr("6 hours") },
        { value: 0, name: i18n.tr("Never") }
    ]
    property int refreshIndex: 2

    function refreshIndexOf(minutes) {
        for (var index = 0; index < refreshModel.length; index++) {
            if (refreshModel[index].value === minutes)
                return index
        }
        return 2
    }

    // How long ago the launcher last heard from a server, in words.
    function ago(ms) {
        if (ms < 0)
            return i18n.tr("never")
        var minutes = Math.round(ms / 60000)
        if (minutes < 1)
            return i18n.tr("less than a minute ago")
        if (minutes < 60)
            return i18n.tr("%1 minutes ago").arg(minutes)
        return i18n.tr("%1 hours ago").arg(Math.round(minutes / 60))
    }

    // What the refresh engine holds for the sources configured here, so that an
    // old piece of data is explained instead of looked at with doubt. Read by
    // function, never bound: the state of the engine is a map in a "var"
    // property, which notifies no binding (AGENTS.md rule 4).
    function refreshStatusText() {
        var engine = launchermodular.dataSync
        var sources = [
            { key: engine.calendarKey, label: i18n.tr("Calendar") },
            { key: engine.newsKey, label: i18n.tr("News") },
            { key: engine.weatherKey, label: i18n.tr("Weather") }
        ]
        var lines = []
        for (var index = 0; index < sources.length; index++) {
            var failure = engine.error(sources[index].key)
            var age = engine.age(sources[index].key)
            if (failure.length === 0 && age < 0)
                continue
            lines.push(sources[index].label + ": "
                       + (failure.length > 0 ? failure : ago(age)))
        }
        if (lines.length === 0)
            return i18n.tr("Nothing has been fetched since the launcher started.")
        return lines.join("\n")
    }

    function hasUsableIconPath(iconPath) {
        return !!iconPath && iconPath.charAt(0) === "/"
                && (iconPath.endsWith(".png") || iconPath.endsWith(".svg"))
    }

    function hasUsableIcon(app) {
        return !!app && hasUsableIconPath(app.icon)
    }

    function refreshPickerApps() {
        var indexes = []
        for (var appIndex = 0; appIndex < AppHandler.appsinfo.length; appIndex++) {
            var app = AppHandler.appsinfo[appIndex]
            if (!launchermodular.settings.showOnlyIconApps || hasUsableIcon(app))
                indexes.push(appIndex)
        }
        pickerAppIndexes = indexes
    }

    Connections {
        target: AppHandler
        onAppinfoChanged: pageSettingsHome.refreshPickerApps()
    }

    headerTitle: i18n.tr("Home settings")

    backHandler: function() {
        launchermodular.settings.favoriteApps = launchermodular.getFavoriteAppsArray()
        pageStack.pop()
    }

    // Save on leaving through any path: Escape or the system back pop the page
    // straight from the stack (Main.qml Keys.onPressed), which never runs the
    // backHandler above, and the additions then survived only until the app
    // exited cleanly — a crash lost them (KNOWN_ISSUES §2.6).
    Component.onDestruction: launchermodular.settings.favoriteApps = launchermodular.getFavoriteAppsArray()

    // The delete Action must live outside the delegate, like the ListItemActions
    // container it belongs to. Lomiri's ListItemPopover (context menu opened by
    // right click, or ActionSelectionPopover used for swipe on some paths) keeps
    // a raw pointer to the Action of each row: when the delegate is destroyed by
    // a deletion, the Action owned by the delegate dies with it and a further
    // click in the still visible popover dereferences the freed object
    // (SIGSEGV in libLomiriToolkit, UCListItem mouse release path).
    Action {
        id: actionDeleteFavorit
        text: i18n.tr("Delete")
        iconName: "edit-delete"
        // UCAction::trigger() emits triggered(value) with the index of the row
        // the action was triggered from (ListItemPopover sets action.value to
        // the caller index, the ListItem swipe sets it to the delegate index).
        // The popover stays clickable for a moment while it hides: a second
        // click would remove the neighbour shifted into the same index, so a
        // trigger arriving right after one that already removed a row is
        // ignored. Re-opening a popover for the next favorite takes longer
        // than this guard.
        property real lastTriggerMs: 0
        onTriggered: {
            var now = Date.now()
            var target = -1
            if (now - lastTriggerMs >= 600
                    && typeof value === "number" && value >= 0
                    && value < launchermodular.favoriteAppsModel.count) {
                target = value
            }
            if (target >= 0) {
                lastTriggerMs = now
                launchermodular.favoriteAppsModel.remove(target)
            } else {
                console.warn("delete favorite: no valid row index, ignored")
            }
        }
    }

    // In-page card: a Dialog opened through PopupUtils would be painted by
    // the window Overlay and rotated by 90° on desktop (see CardDialog).
    // Declared in the SettingsPage overlay so it does not scroll with the
    // settings.
    overlay: CardDialog {
        id: listAppDialog
        // Time the picker was shown. The second click of a double click
        // on the Add button lands on this card ~120 ms later, at a
        // position the user never saw (the card covers the button):
        // rows clicked that early are ignored, so one double click can
        // only ever add the app of a later, deliberate row click.
        property real shownMs: 0
        onVisibleChanged: {
            if (visible)
                shownMs = Date.now()
        }

        ListView {
            model: pageSettingsHome.pickerAppIndexes
            // Without an explicit width the list collapsed to nothing and
            // the picker showed no row at all.
            width: parent.width
            height: Math.min(pageSettingsHome.height * 0.65, units.gu(40))
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            delegate: ListItem {
                property var elem: AppHandler.appsinfo[modelData]

                ListItemLayout {
                    id: homeListItemLayout
                    height: homeListItemLayout.height + (divider.visible ? divider.height : 0)
                    title.text: elem.name
                    LomiriShape {
                        source: Image {
                            id: screenshotAppFavorite
                            source: pageSettingsHome.hasUsableIcon(elem)
                                    ? elem.icon
                                    : "../../../assets/placeholder-app-icon.svg"
                            smooth: true
                            asynchronous: true
                            // One independent expression per axis: making the
                            // height depend on its sibling grouped property
                            // re-enters the sourceSize update and Qt reports a
                            // binding loop ("Binding loop detected for property
                            // sourceSize.height").
                            sourceSize.width: units.gu(4) * Screen.devicePixelRatio
                            sourceSize.height: units.gu(4) * Screen.devicePixelRatio
                        }
                        SlotsLayout.position: SlotsLayout.Leading
                        width: units.gu(4)
                        height: width
                        radius: "medium"
                    }
                }
                divider.visible: false
                onClicked: {
                    // Ignore the second click of a double click on the
                    // Add button, which lands on this row while the user
                    // has not seen the card yet (shownMs above).
                    if (Date.now() - listAppDialog.shownMs < 600)
                        return
                    if (DEBUG_MODE) console.log("add fav app:", JSON.stringify(elem))
                    launchermodular.favoriteAppsModel.append({
                        "name": elem.name,
                        "icon": elem.icon,
                        "action": elem.action,
                        "container": elem.container
                    })
                    listAppDialog.close()
                }
            }
        }

        buttons: Button {
            text: i18n.tr("Cancel")
            color: Theme.palette.normal.overlaySecondaryText
            onClicked: listAppDialog.close()
        }
    }

    SettingsSection {
        title: i18n.tr("Applications")
        description: i18n.tr("Favorites and visibility of the application grid.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                Button {
                    width: parent.width
                    text: i18n.tr("Add a favorite application")
                    // On desktop a double click used to open the picker twice:
                    // the second dialog lingers invisibly under the first and
                    // a later click meant for another control then lands on one
                    // of its rows (an app is added, or Cancel is pressed,
                    // without an apparent cause). Ignore re-triggers for a
                    // moment so one double click cannot open two dialogs.
                    property real lastOpenMs: 0
                    color: "#0E8420"
                    iconName: "add"
                    onClicked: {
                        var now = Date.now()
                        if (now - lastOpenMs < 600)
                            return
                        lastOpenMs = now
                        pageSettingsHome.refreshPickerApps()
                        listAppDialog.open()
                    }
                }

                ListView {
                    id: homeListAppFavAdded
                    model: launchermodular.favoriteAppsModel
                    width: parent.width
                    height: contentHeight
                    clip: true

                    delegate: ListItem {
                        divider.visible: false
                        height: modelLayout.height + (divider.visible ? divider.height : 0)

                        ListItemLayout {
                            id: modelLayout
                            title.text: name
                            title.color: "#FFFFFF"

                            LomiriShape {
                                source: Image {
                                    id: screenshotAppFavorite
                                    // A theme name is not a file path: an app
                                    // without a usable icon keeps the
                                    // placeholder here too, as on Home.
                                    source: pageSettingsHome.hasUsableIconPath(icon)
                                            ? icon
                                            : "../../../assets/placeholder-app-icon.svg"
                                    smooth: true
                                }
                                SlotsLayout.position: SlotsLayout.Leading
                                width: units.gu(4)
                                height: width
                                radius: "medium"
                            }

                            // Visible trash at the end of the row (maintainer
                            // request): it deletes this row directly, without
                            // the swipe popover, the shared Action or its
                            // double-click guard. The index comes from the
                            // delegate, which is rebuilt on every model change.
                            Item {
                                SlotsLayout.position: SlotsLayout.Trailing
                                width: units.gu(5)
                                height: units.gu(5)
                                Accessible.name: i18n.tr("Delete")
                                Accessible.role: Accessible.Button

                                ThemedIcon {
                                    id: trashFavoritIcon
                                    anchors.centerIn: parent
                                    width: units.gu(2.5)
                                    height: width
                                    themeName: "edit-delete"
                                }

                                ColorOverlay {
                                    anchors.fill: trashFavoritIcon
                                    source: trashFavoritIcon
                                    // A delete is not a neutral action: the
                                    // trash of the feed list uses the same red.
                                    color: "#C7162B"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: launchermodular.favoriteAppsModel.remove(index)
                                }
                            }
                        }

                        leadingActions: ListItemActions {
                            actions: [actionDeleteFavorit]
                        }
                        onPressAndHold: {
                            ListView.view.ViewItems.dragMode = !ListView.view.ViewItems.dragMode
                        }
                    }

                    ViewItems.onDragUpdated: {
                        if (event.status == ListItemDrag.Moving)
                            model.move(event.from, event.to, 1)
                    }

                    moveDisplaced: Transition {
                        LomiriNumberAnimation { property: "y" }
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("Only show applications with an icon")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }

                    Switch {
                        checked: launchermodular.settings.showOnlyIconApps
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.showOnlyIconApps =
                                   !launchermodular.settings.showOnlyIconApps
                    }
                }

                // Second display mode of the application grid (maintainer
                // request): one list of every application, or one section per
                // application type. Empty types are not shown.
                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)

                    Label {
                        text: i18n.tr("Group applications by type")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }

                    Switch {
                        checked: launchermodular.settings.homeAppsGrouped
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.homeAppsGrouped =
                                   !launchermodular.settings.homeAppsGrouped
                    }
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Search")
        description: i18n.tr("Search engine used by the Home page.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                Label {
                    text: i18n.tr("Search engine")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                ListItemHeader.ItemSelector {
                    id: searchEngineList
                    width: parent.width
                    model: pageSettingsHome.searchEngineModel
                    delegate: OptionSelectorDelegate {
                        property var item: model.modelData ? model.modelData : model
                        text: item.name
                    }
                    onSelectedIndexChanged: {
                        launchermodular.settings.searchEngine = model[selectedIndex].value
                    }
                    Component.onCompleted: {
                        if ("https://duckduckgo.com/?q=" == launchermodular.settings.searchEngine) selectedIndex = 0
                        else if ("https://www.ecosia.org/search?q=" == launchermodular.settings.searchEngine) selectedIndex = 1
                        else if ("https://www.qwant.com/?q=" == launchermodular.settings.searchEngine) selectedIndex = 2
                        else if ("https://www.bing.com/search?q=" == launchermodular.settings.searchEngine) selectedIndex = 3
                        else if ("https://search.yahoo.com/search?p=" == launchermodular.settings.searchEngine) selectedIndex = 4
                        else if ("https://www.google.com/search?q=" == launchermodular.settings.searchEngine) selectedIndex = 5
                    }
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Appearance")
        description: i18n.tr("Icon style, wallpaper and overlay.")

        SettingsCard {
            id: appearanceCard

            // What this card changes, it shows: the whole card wears the
            // background stack (wallpaper at its opacity and blur, colour
            // layer at its opacity) instead of the flat card colour, so the
            // effect of a slider stays under the finger even on a phone
            // screen where the preview row is scrolled out of view.
            color: "transparent"

            Rectangle {
                // Re-parented onto the card itself: children declared in a
                // SettingsCard land in its content column, which would lay
                // this layer out as if it were a field. Do it on completion:
                // declared in the same breath as anchors.fill, the anchor
                // would resolve while the item is still in the column and
                // fail with « Cannot anchor to an item that isn't a parent
                // or sibling », which stopped the whole page from loading.
                z: -1
                radius: appearanceCard.radius
                border.width: appearanceCard.border.width
                border.color: appearanceCard.border.color
                clip: true
                Accessible.ignored: true
                color: "#000000"
                Component.onCompleted: {
                    parent = appearanceCard
                    anchors.fill = appearanceCard
                }

                Image {
                    id: cardWallpaper
                    anchors.fill: parent
                    source: launchermodular.backgroundImageSource
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    mipmap: true
                    opacity: launchermodular.settings.backgroundImageOpacity
                    // Same rule as the page itself: either the sharp image,
                    // either its blur.
                    visible: launchermodular.settings.backgroundBlur <= 0
                             && launchermodular.backgroundImageSource !== ""
                    sourceSize.width: width * Screen.devicePixelRatio
                    sourceSize.height: height * Screen.devicePixelRatio
                }

                FastBlur {
                    anchors.fill: cardWallpaper
                    source: cardWallpaper
                    // The radius of the setting is expressed in pixels of a
                    // full page; the card is a little narrower, so the ratio
                    // is applied too, otherwise the card would look blurrier
                    // than the screens it stands for.
                    radius: Math.max(0, launchermodular.settings.backgroundBlur
                                     * cardWallpaper.width / pageSettingsHome.width)
                    opacity: launchermodular.settings.backgroundImageOpacity
                    visible: launchermodular.settings.backgroundBlur > 0
                             && launchermodular.backgroundImageSource !== ""
                }

                Rectangle {
                    anchors.fill: parent
                    color: launchermodular.backgroundOverlayColor
                    opacity: launchermodular.settings.backgroundOpacity
                }

                // The icon the preview shapes mask, declared the way
                // Pagemanagement.qml does it: LomiriShape takes an existing
                // item, it does not paint an Image created inline. Hidden
                // here because the content column would lay it out.
                Image {
                    id: previewAppIcon
                    width: units.gu(5)
                    height: width
                    source: "../../../assets/placeholder-app-icon.svg"
                    asynchronous: true
                    smooth: true
                    visible: false
                }
            }

            Column {
                width: parent.width
                spacing: units.gu(1.5)

                // Two tiles and the application name: the icon style and the
                // colour of the text, which nothing else on the card shows.
                Label {
                    text: i18n.tr("Preview")
                    color: appearanceInk
                    font.pixelSize: units.gu(1.4)
                }

                Row {
                    spacing: units.gu(1.5)

                    Repeater {
                        model: 2

                        delegate: LomiriShape {
                            width: units.gu(5)
                            height: width
                            // The two styles offered just below.
                            radius: launchermodular.settings.iconStyle === "rounded"
                                    ? "full" : "none"
                            sourceFillMode: LomiriShape.PreserveAspectCrop
                            source: previewAppIcon
                        }
                    }

                    Label {
                        // Not translated: the name of the application, which
                        // is here to show the colour of the text.
                        text: "Launcher Modular"
                        color: launchermodular.settings.textColor
                        font.pixelSize: units.gu(1.6)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // Spacer (see above: no topPadding on Lomiri Labels).
                Item { width: parent.width; height: units.gu(0.5) }

                Label {
                    text: i18n.tr("Icon style")
                    color: appearanceInk
                    font.pixelSize: units.gu(1.4)
                }

                ListItemHeader.ItemSelector {
                    id: styleIconList
                    width: parent.width
                    model: pageSettingsHome.iconStyleModel
                    delegate: OptionSelectorDelegate {
                        property var item: model.modelData ? model.modelData : model
                        text: item.title
                        subText: item.descr
                    }
                    onSelectedIndexChanged: {
                        launchermodular.settings.iconStyle = model[selectedIndex].style
                    }
                    Component.onCompleted: {
                        if ("rounded" == launchermodular.settings.iconStyle) selectedIndex = 1
                        if ("none" == launchermodular.settings.iconStyle) selectedIndex = 0
                    }
                }

                // Background section (see the mockup): a short description,
                // two direct actions (choose an image / delete), and the
                // colour palette always visible: picking a swatch switches
                // the background to that flat colour, which keeps the page
                // readable (no free picker).
                Label {
                    text: i18n.tr("Wallpaper")
                    color: appearanceInk
                    font.pixelSize: units.gu(1.4)
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("Photo, colour or default theme, applied to all screens.")
                }

                Row {
                    spacing: units.gu(3)

                    Label {
                        color: "#E95420"
                        font.pixelSize: units.gu(1.8)
                        text: i18n.tr("Choose an image")

                        MouseArea {
                            anchors.fill: parent
                            onClicked: pageStack.push(Qt.resolvedUrl("SelectBackgroundPage.qml"))
                        }
                    }

                    Label {
                        color: "#E95420"
                        font.pixelSize: units.gu(1.8)
                        text: i18n.tr("Delete")

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                launchermodular.settings.backgroundImage = ""
                                launchermodular.settings.backgroundMode = "system"
                            }
                        }
                    }
                }

                // Lomiri Label has no topPadding: spacer item instead.
                Item { width: parent.width; height: units.gu(0.5) }

                Label {
                    text: i18n.tr("Colour")
                    color: appearanceInk
                    font.pixelSize: units.gu(1.4)
                }

                Flow {
                    width: parent.width
                    spacing: units.gu(1.5)

                    Repeater {
                        model: ["#111111", "#000000", "#1B2A41", "#263238",
                                "#2E1F3A", "#143D2B", "#3A1F1F", "#4A3B2A",
                                "#E95420", "#ECEFF1"]

                        delegate: Rectangle {
                            id: colourSwatch
                            width: units.gu(4.5)
                            height: width
                            radius: width / 2
                            color: modelData
                            border.width: units.gu(0.15)
                            border.color: "#6F6F6F"
                            property bool selected: launchermodular.effectiveBackgroundMode === "color"
                                    && Qt.colorEqual(launchermodular.settings.backgroundCustomColor, modelData)

                            // Orange ring separated from the swatch, like the
                            // mockup, so the selection stays visible on dark
                            // colours.
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width + units.gu(0.9)
                                height: width
                                radius: width / 2
                                color: "transparent"
                                border.width: units.gu(0.3)
                                border.color: "#E95420"
                                visible: colourSwatch.selected
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    launchermodular.settings.backgroundCustomColor = modelData
                                    launchermodular.settings.backgroundMode = "color"
                                }
                            }
                        }
                    }
                }

                // Spacer (see above: no topPadding on Lomiri Labels).
                Item { width: parent.width; height: units.gu(0.5) }

                // One set of sliders for every background, and no disabled
                // control: the user reported that « Wallpaper opacity » froze
                // once a colour was chosen, and asked what distinguishes it
                // from the overlay. What the mode decides is which sliders
                // exist, not whether they answer:
                //  - wallpaper (default, custom or system): the picture has
                //    its own opacity, its blur, and the dark/light layer above
                //    it has one too — three distinct sliders;
                //  - flat colour: the colour IS the background, one slider
                //    (« Colour opacity ») drives its transparency; a second
                //    one on the same value, as before, only made the two
                //    sliders fight;
                //  - no wallpaper: one slider (« Background opacity ») drives
                //    how much of the desktop shows through the colour.
                // There is therefore no setting hidden behind a dead slider.
                Label {
                    text: launchermodular.effectiveBackgroundMode === "color"
                          ? i18n.tr("Colour opacity")
                          : i18n.tr("Wallpaper opacity")
                    color: appearanceInk
                    font.pixelSize: units.gu(1.4)
                }

                Slider {
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 100
                    live: true
                    // In the image modes the opacity of the picture; in the
                    // colour mode that of the colour (Main.qml applies
                    // backgroundOpacity to the palette colour there).
                    value: launchermodular.effectiveBackgroundMode === "color"
                           ? launchermodular.settings.backgroundOpacity * 100
                           : launchermodular.settings.backgroundImageOpacity * 100
                    onValueChanged: {
                        if (launchermodular.effectiveBackgroundMode === "color")
                            launchermodular.settings.backgroundOpacity = value / 100
                        else
                            launchermodular.settings.backgroundImageOpacity = value / 100
                    }
                }

                Label {
                    text: i18n.tr("Wallpaper blur")
                    color: appearanceInk
                    font.pixelSize: units.gu(1.4)
                    // Nothing to soften on a flat colour or on the desktop.
                    visible: launchermodular.effectiveBackgroundMode !== "color"
                             && launchermodular.effectiveBackgroundMode !== "none"
                }

                Slider {
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 64
                    live: true
                    visible: launchermodular.effectiveBackgroundMode !== "color"
                             && launchermodular.effectiveBackgroundMode !== "none"
                    value: launchermodular.settings.backgroundBlur
                    onValueChanged: launchermodular.settings.backgroundBlur = Math.round(value)
                }

                Label {
                    text: launchermodular.effectiveBackgroundMode === "none"
                          ? i18n.tr("Background opacity")
                          : i18n.tr("Overlay opacity")
                    color: appearanceInk
                    font.pixelSize: units.gu(1.4)
                    // In "color" mode this value is the one of the slider
                    // above, which took the name « Colour opacity ».
                    visible: launchermodular.effectiveBackgroundMode !== "color"
                }

                Slider {
                    id: overlaySlider
                    width: parent.width
                    minimumValue: 0
                    maximumValue: 100
                    live: true
                    visible: launchermodular.effectiveBackgroundMode !== "color"
                    value: launchermodular.settings.backgroundOpacity * 100
                    onValueChanged: launchermodular.settings.backgroundOpacity = value / 100
                }

                Label {
                    // The answer to « what is the difference between the two
                    // opacity sliders », next to them.
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.2)
                    visible: launchermodular.effectiveBackgroundMode !== "color"
                    text: launchermodular.effectiveBackgroundMode === "none"
                          ? i18n.tr("How much of the desktop shows through the colour.")
                          : i18n.tr("Wallpaper opacity fades the picture itself, overlay opacity the colour layer above it.")
                }

                // Spacer (see above: no topPadding on Lomiri Labels).
                Item { width: parent.width; height: units.gu(0.5) }

                Row {
                    id: overlayLightRow
                    width: parent.width
                    spacing: units.gu(1.5)

                    Column {
                        width: overlayLightRow.width - overlayLightSwitch.width
                               - overlayLightRow.spacing
                        spacing: units.gu(0.3)

                        Label {
                            text: i18n.tr("Light overlay")
                            color: appearanceInk
                            font.pixelSize: units.gu(1.4)
                        }

                        Label {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            color: appearanceInkDim
                            font.pixelSize: units.gu(1.3)
                            text: i18n.tr("Draws a light colour layer over the wallpaper instead of a dark one, and switches the text to dark.")
                        }
                    }

                    Switch {
                        id: overlayLightSwitch
                        anchors.verticalCenter: parent.verticalCenter
                        activeFocusOnTab: true
                        Accessible.name: i18n.tr("Light overlay")
                        Accessible.description: checked
                                ? i18n.tr("The layer above the wallpaper is white and the text of the pages is dark.")
                                : i18n.tr("The layer above the wallpaper is dark and the text of the pages is white.")
                        checked: launchermodular.settings.backgroundOverlayLight
                        onCheckedChanged: {
                            launchermodular.settings.backgroundOverlayLight = checked
                            // A light layer and a white text cannot be read
                            // together, so the text of the widgets follows the
                            // mode. Pages which paint their own white text are
                            // not affected yet (see docs/SETTINGS_UI.md).
                            launchermodular.settings.textColor = checked
                                                                 ? "#111111" : "#FFFFFF"
                        }
                    }
                }

                // Spacer (see above: no topPadding on Lomiri Labels).
                Item { width: parent.width; height: units.gu(0.5) }

                Button {
                    width: parent.width
                    text: i18n.tr("Reset appearance")
                    iconName: "revert"
                    activeFocusOnTab: true
                    Accessible.name: i18n.tr("Reset appearance")
                    Accessible.description: i18n.tr("Restores the default wallpaper, the blur at 50 and the overlay at 10 %.")
                    onClicked: {
                        launchermodular.settings.backgroundMode = "default"
                        launchermodular.settings.backgroundBlur = 50
                        launchermodular.settings.backgroundOpacity = 0.1
                        // The reset is also the way back out of the light mode:
                        // leaving a light layer with a dark text would be hard
                        // to read.
                        launchermodular.settings.backgroundOverlayLight = false
                        launchermodular.settings.textColor = "#FFFFFF"
                        // The user's own click replaced the switch's binding
                        // by its hand-set value: without this line the switch
                        // would stay green over a setting that is false.
                        overlayLightSwitch.checked = false
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: appearanceInkDim
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("Default wallpaper, blur 50, overlay 10 %.")
                }
            }
        }
    }

    SettingsSection {
        title: i18n.tr("Widgets")
        description: i18n.tr("Widgets shown on the Home page.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1.5)

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Show clock")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleClock
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleClock =
                                   !launchermodular.settings.widgetVisibleClock
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Show weather")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleWeather
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleWeather =
                                   !launchermodular.settings.widgetVisibleWeather
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Show alarms")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleAlarm
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleAlarm =
                                   !launchermodular.settings.widgetVisibleAlarm
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    visible: Platform.hasHistoryModule && Platform.hasContactsModule
                    Label {
                        text: i18n.tr("Show last calls")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleLastcall
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleLastcall =
                                   !launchermodular.settings.widgetVisibleLastcall
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    visible: Platform.hasHistoryModule && Platform.hasContactsModule
                    Label {
                        text: i18n.tr("Show last message")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleLastmessage
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleLastmessage =
                                   !launchermodular.settings.widgetVisibleLastmessage
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    visible: Platform.hasOrganizerModule
                    Label {
                        text: i18n.tr("Show last events")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.widgetVisibleEvent
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.widgetVisibleEvent =
                                   !launchermodular.settings.widgetVisibleEvent
                    }
                }
            }
        }
    }

    // Section inherited from the removed global Settings page: the switch
    // that lets custom icons run terminal commands, with its warning.
    SettingsSection {
        title: i18n.tr("Advanced")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Developer mode")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.developerModeEnabled
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.developerModeEnabled = checked
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("Allows custom icons to run any terminal command. Only enable this for commands you trust.")
                }
            }
        }

        // Debug logging: the same console.log calls the developer build turns
        // on at compile time, live. Reported logs go to the application output
        // (clickable logs on a device), never to the screen.
        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                RowLayout {
                    width: parent.width
                    spacing: units.gu(1)
                    Label {
                        text: i18n.tr("Debug logging")
                        color: "#FFFFFF"
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        wrapMode: Text.WordWrap
                    }
                    Switch {
                        checked: launchermodular.settings.debugLoggingEnabled
                        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                        onClicked: launchermodular.settings.debugLoggingEnabled = checked
                    }
                }

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: i18n.tr("Writes what the pages do to the application log. Stays on until it is switched off again, and can slow the pages down.")
                }
            }
        }
    }

    // When the launcher asks a server by itself. One period for everything that
    // comes from a server, chosen here rather than page by page, because the
    // cost is the same for the device whichever page asked
    // (docs/work/rafraichissement-periodique/).
    SettingsSection {
        title: i18n.tr("Remote data")
        description: i18n.tr("Calendar, files, news and weather come from a server. "
                             + "Turning to a page never asks for anything: this says "
                             + "how often the launcher asks by itself.")

        SettingsCard {
            Column {
                width: parent.width
                spacing: units.gu(1)

                Label {
                    text: i18n.tr("Update at most every")
                    color: "#FFFFFF"
                    font.pixelSize: units.gu(1.4)
                }

                ListItemHeader.ItemSelector {
                    id: refreshList

                    width: parent.width
                    model: pageSettingsHome.refreshModel
                    selectedIndex: pageSettingsHome.refreshIndex
                    activeFocusOnTab: true
                    Accessible.name: i18n.tr("Update period")
                    Accessible.description: i18n.tr("How often the launcher asks a server for new data by itself.")

                    delegate: OptionSelectorDelegate {
                        property var item: model.modelData ? model.modelData : model
                        text: item.name
                    }

                    onSelectedIndexChanged: {
                        pageSettingsHome.refreshIndex = selectedIndex
                        launchermodular.settings.dataRefreshMinutes =
                            pageSettingsHome.refreshModel[selectedIndex].value
                        refreshStatus.text = pageSettingsHome.refreshStatusText()
                    }
                }

                Label {
                    id: refreshStatus

                    width: parent.width
                    wrapMode: Text.WordWrap
                    color: "#AEA79F"
                    font.pixelSize: units.gu(1.3)
                    text: pageSettingsHome.refreshStatusText()
                }
            }
        }
    }

    Component.onCompleted: {
        pageSettingsHome.refreshIndex =
            pageSettingsHome.refreshIndexOf(
                launchermodular.settings.dataRefreshMinutes)
        AppHandler.permaFilter()
        AppHandler.permaFilter("NoDisplay", "^(?!true$).*$")
        if (Platform.isTouch) {
            AppHandler.permaFilter("Icon", "/.*$")
        } else {
            AppHandler.resolveThemedIcons()
        }
        AppHandler.sort()
        refreshPickerApps()
    }
}
