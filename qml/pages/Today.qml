import QtQuick 2.12
import Lomiri.Components 1.3
import Platform 1.0
import "../components"
import "today/TodayRules.js" as TodayRules

// « Aujourd'hui »: the day's summary, in four sections the user turns on and
// orders (docs/work/page-aujourdhui). The page adds nothing but the
// aggregation: the agenda is the shared feed of the Event widget
// (qml/components/AgendaFeed.qml), the weather is one more view of the shared
// source (qml/helpers/WeatherSource.qml), and the three other sections are the
// home widgets themselves.
//
// Three rules the page is built around:
//   - it never borrows an instance of the home page and never reads a
//     `widgetVisible*` flag: a user who turned every widget off must still see
//     their day (maintainer, 29 December);
//   - a section that is not shown is not created at all (`Loader.active` is
//     false, decision Q2): it attaches to nothing, subscribes to nothing and
//     refreshes nothing, while what its source had already cached stays on disk;
//   - the optional modules are reached through a `Loader` with a source URL. A
//     static import of a section file would import the module it needs
//     (QtOrganizer, Lomiri.History) into this page, and the whole page would
//     fail to compile where that module is missing (AGENTS.md rule 7). A section
//     whose module is missing therefore drops out of the composition instead.
//
// Never `asynchronous: true` on a Loader: deadlocked measured on the N10.
Item {
    id: todayPage
    anchors.fill: parent
    anchors {
        rightMargin: units.gu(2)
        leftMargin: units.gu(2)
        // Shared header: the first section starts under it, as on the other
        // pages.
        topMargin: launchermodular.pageHeaderHeight
    }
    clip: true

    // Injected by Main.qml when the pager loads a page (Loader.onLoaded), and
    // by `openPageSettings` when the gear opens the settings of this page.
    property int pageIndex: -1
    property string pageName: ""
    property string pageUid: ""

    // Shared header contract (see Main.qml): without `headerTitle` the header
    // would show the file name, untranslated.
    readonly property string headerTitle: i18n.tr("Today")
    readonly property var headerActions: [
        { icon: "reload", name: i18n.tr("Reload"),
          enabled: launchermodular.dataSync.activity(launchermodular.dataSync.calendarKey) !== "forced",
          action: function() { todayPage.reloadAll() } }
    ]

    // What each section needs from the machine. A false here takes the section
    // out of the page. It is a capability of the device, not a choice of the
    // user, so it gets no message: the user cannot install a Qt module from
    // here.
    readonly property var sectionAvailability: ({
        "agenda": Platform.hasOrganizerModule,
        "weather": Platform.hasXmlListModelModule,
        "calls": Platform.hasHistoryModule && Platform.hasContactsModule,
        "messages": Platform.hasHistoryModule && Platform.hasContactsModule
    })

    // What the user asked for — the settings of this page, never those of the
    // home widgets.
    readonly property var sectionVisibility: ({
        "agenda": launchermodular.settings.todayShowAgenda,
        "weather": launchermodular.settings.todayShowWeather,
        "calls": launchermodular.settings.todayShowCalls,
        "messages": launchermodular.settings.todayShowMessages
    })

    // The sections to compose, in the user's order. The decision is a pure
    // function under test (tools/tests/todayrules.test.mjs).
    readonly property var sections: TodayRules.visibleSections(
            launchermodular.settings.todaySectionOrder,
            todayPage.sectionVisibility, todayPage.sectionAvailability)

    // The card currently showing one of the sections, null when that section is
    // not composed (turned off, or missing a module of the device).
    function sectionCard(name) {
        for (var index = 0; index < sectionRepeater.count; index++) {
            var card = sectionRepeater.itemAt(index)
            if (card && card.sectionName === name)
                return card
        }
        return null
    }

    /*
     * Elements the guided tour (qml/components/Tutorial.qml) points at. A page
     * may expose such a map by name; a step whose elements nobody offers is
     * skipped, so a user who turned the weather off simply never gets the step
     * about the columns.
     *
     * The two reads at the top are the dependencies of this binding, not
     * decoration. `sections` decides which names have a card at all, and the
     * Repeater count is what rebuilds the map when a card is built or destroyed:
     * sectionCard() reaches the Repeater inside a function call, which binds
     * nothing. Without the count the map would keep the cards of the moment it
     * was first evaluated, including nulls for a section just turned on.
     */
    readonly property var tutorialTargets: {
        var composed = todayPage.sections
        var built = sectionRepeater.count
        if (composed.length === 0 || built === 0)
            return ({})
        return ({
            "day": dayHeader,
            "agenda": sectionCard("agenda"),
            "weather": sectionCard("weather")
        })
    }

    // Whether the pager has told this page anything about its visibility. The
    // pager forces `visible` to false before binding it (Main.qml:1877), so the
    // first signal is the first trustworthy one: before it the page is still
    // being built and `visible` holds the default true. Measured on 29 December
    // in the demo container, where the sections of this page claimed the calendar
    // key and attached the weather at every launch, while the home page was on
    // the screen: a binding to `visible` alone reads true during creation.
    property bool visibilityTold: false

    // What the sections are told: they hold a subscription, and a page that is
    // not the entry on the screen must leave the services alone.
    readonly property bool pageOnScreen: visibilityTold && visible

    // ---------------------------------------------------------------------
    // The day the page tells.
    //
    // The page opens on today (0) and the arrows of its header move it:
    // -1 yesterday, 1 tomorrow. All four sections follow that move: the
    // agenda reads the chosen day through its feed, the weather re-cuts the
    // same answer for that day, and the calls and messages are switched to
    // their day-scoped mode (the home widgets keep their recent history
    // when that mode is off). Nothing on this page describes another day
    // than the one written in the header (maintainer, 30 December 2026).
    // ---------------------------------------------------------------------
    property int dayOffset: 0

    // The shown day, as a real instant: setDate is what survives a
    // daylight-saving change (a day of 23 or 25 hours), not an addition
    // of milliseconds. It is also the only object Qt.formatDateTime
    // accepts.
    readonly property var shownDay: {
        var day = new Date()
        day.setDate(day.getDate() + todayPage.dayOffset)
        return day
    }

    readonly property string shownDayLabel: {
        if (todayPage.dayOffset === 0)
            return i18n.tr("Today")
        if (todayPage.dayOffset === -1)
            return i18n.tr("Yesterday")
        if (todayPage.dayOffset === 1)
            return i18n.tr("Tomorrow")
        return Qt.formatDateTime(todayPage.shownDay, "dddd d MMMM")
    }

    function moveDay(step) {
        todayPage.dayOffset += step
    }

    onVisibleChanged: visibilityTold = true

    // Loaded by URL, never by type — see the header. The two sections this page
    // writes own their file; the two others are widgets of the home page, which
    // is the point: same data, same rendering, no second implementation.
    //
    // The favourites left the page on 29 December (maintainer): the home page
    // already is a grid of the same shortcuts, and a section of a day's summary
    // that launches an application says nothing about the day. The name therefore
    // answers no file, and TodayRules.normaliseOrder ignores unknown names, so a
    // stored order written by an earlier release simply loses it.
    function sectionSource(name) {
        if (name === "agenda")
            return "today/AgendaSection.qml"
        if (name === "weather")
            return "today/WeatherSection.qml"
        if (name === "calls")
            return "../widgets/Lastcall.qml"
        if (name === "messages")
            return "../widgets/Lastmessage.qml"
        return ""
    }

    // --- the zero bilan (decision Q3) ---------------------------------------
    //
    // A day with nothing in it says « 0 events, 0 calls, 0 messages » instead of
    // a « free day »: only a number tells the user the sections did read
    // something and found none. A section which reports no count (the weather,
    // or a section not loaded) is left out of the sentence; a section reporting
    // 0 stays in it.
    property var agendaCount: undefined
    property var callsCount: undefined
    property var messagesCount: undefined

    // A section answers its count through `setSectionCount`; the weather does
    // not, which is what `bilanParts` is for.
    function setSectionCount(name, count) {
        if (name === "agenda")
            todayPage.agendaCount = count
        else if (name === "calls")
            todayPage.callsCount = count
        else if (name === "messages")
            todayPage.messagesCount = count
    }

    readonly property var bilan: TodayRules.bilanParts(
            todayPage.sections,
            { "agenda": todayPage.agendaCount,
              "calls": todayPage.callsCount,
              "messages": todayPage.messagesCount })

    // The sentence stands only for a day with nothing anywhere: as soon as one
    // section has something, its own list says more than the bilan.
    readonly property bool showBilan: {
        if (bilan.length === 0)
            return false
        for (var index = 0; index < bilan.length; index++)
            if (bilan[index].count > 0)
                return false
        return true
    }

    function bilanPartText(section, count) {
        if (section === "agenda")
            return i18n.tr("%1 events").arg(count)
        if (section === "calls")
            return i18n.tr("%1 calls").arg(count)
        if (section === "messages")
            return i18n.tr("%1 messages").arg(count)
        return ""
    }

    // The header button asks the two remote halves of the day through the
    // engine, so the period and the gap that apply to every other page still
    // apply here. The calls, the messages and the favourites are local reads.
    function reloadAll() {
        launchermodular.dataSync.now(launchermodular.dataSync.calendarKey)
        launchermodular.dataSync.now(launchermodular.dataSync.weatherKey)
    }

    // The call and message widgets size themselves on `listColumn.width`, the id
    // of the column of the page that creates them (qml/pages/Home.qml). This
    // page owns one so that binding resolves; each section is then given the
    // full width below.
    Item {
        id: listColumn
        width: todayPage.width
        height: 0
        visible: false
    }

    Flickable {
        anchors.fill: parent
        contentHeight: sectionColumn.height
        flickableDirection: Flickable.VerticalFlick
        clip: true
        interactive: contentHeight > height

        Column {
            id: sectionColumn
            width: parent.width
            spacing: units.gu(2)

            // The day header: the date, and the means to step back or
            // forward. The title of the page does not move in the shared bar:
            // the day is named here, because this is where it is read.
            //
            // An Item with anchors, not a Row, and exactly one line of the date
            // tall: the « today » action used to be a text Button, one line
            // taller than the date, which appeared on a day change and pushed
            // the whole page down (reported on the device on 30 December). It
            // is now a bare icon at the right end, and the date stays on one
            // line and elides rather than wrapping — so no gesture on the day
            // moves the page any more.
            Item {
                id: dayHeader
                width: parent.width
                height: dayLabel.implicitHeight

                Icon {
                    id: dayPrevious
                    width: units.gu(2)
                    height: units.gu(2)
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    name: "go-previous"
                    color: launchermodular.settings.textColor
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -units.gu(0.6)
                        onClicked: todayPage.moveDay(-1)
                    }
                }

                Label {
                    id: dayLabel
                    anchors.left: dayPrevious.right
                    anchors.leftMargin: units.gu(0.5)
                    anchors.right: dayNext.left
                    anchors.rightMargin: units.gu(0.5)
                    anchors.verticalCenter: parent.verticalCenter
                    // The full date, not just "today": whoever stepped
                    // back three days must see which day the list is
                    // about.
                    text: todayPage.shownDayLabel + " · "
                          + Qt.formatDateTime(todayPage.shownDay, "dd MMM yyyy")
                    color: launchermodular.settings.textColor
                    font.pixelSize: units.gu(1.8)
                    font.bold: true
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Icon {
                    id: dayNext
                    width: units.gu(2)
                    height: units.gu(2)
                    anchors.right: dayToday.left
                    // 1.2gu, not 0.5: each icon's MouseArea reaches 0.6gu past
                    // its drawing, so the two touch zones must not overlap.
                    anchors.rightMargin: units.gu(1.2)
                    anchors.verticalCenter: parent.verticalCenter
                    name: "go-next"
                    color: launchermodular.settings.textColor
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -units.gu(0.6)
                        onClicked: todayPage.moveDay(1)
                    }
                }

                // One tap back to the current day: whoever walked to Friday
                // must not have to count again. An icon, always in the line
                // (hidden rather than removed) so the date and the arrows do
                // not move when the day changes.
                Icon {
                    id: dayToday
                    width: units.gu(2)
                    height: units.gu(2)
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    name: "calendar-today"
                    color: launchermodular.settings.textColor
                    visible: todayPage.dayOffset !== 0
                    activeFocusOnTab: visible
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n.tr("Back to today")
                    Keys.onReturnPressed: todayPage.dayOffset = 0
                    Keys.onSpacePressed: todayPage.dayOffset = 0

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -units.gu(0.6)
                        onClicked: todayPage.dayOffset = 0
                    }

                    FocusFrame {
                        target: dayToday
                    }
                }
            }

            // Nothing on the page at all: every section is off. Said once, here,
            // because five absent sections say nothing.
            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                visible: todayPage.sections.length === 0
                text: i18n.tr("Every section of this page is turned off. Turn one on in the settings, behind the gear.")
                color: launchermodular.settings.textColor
            }

            // The bilan of an empty day, above the sections it describes.
            Label {
                width: parent.width
                visible: todayPage.showBilan
                wrapMode: Text.WordWrap
                color: launchermodular.settings.textColor
                text: {
                    var parts = []
                    for (var index = 0; index < todayPage.bilan.length; index++) {
                        var text = todayPage.bilanPartText(todayPage.bilan[index].section,
                                                           todayPage.bilan[index].count)
                        if (text.length > 0)
                            parts.push(text)
                    }
                    return parts.join(", ")
                }
            }

            Repeater {
                id: sectionRepeater
                model: todayPage.sections

                delegate: Rectangle {
                    id: sectionHost
                    width: sectionColumn.width

                    // One card per section, like the cards of the
                    // calendar settings page (qml/pages/
                    // nextcloudcalendar/Settings.qml:410): light
                    // background, rounded corners, orange outline. The
                    // title stays inside the section: every file knows
                    // its own, and the home widgets already show theirs.
                    //
                    // The height is read off the Loader, never the other
                    // way round. The content-height / anchors cycle made
                    // the sections print over each other on the device
                    // on 29 December: the host took its height from the
                    // loaded item while the anchors imposed the host's
                    // height onto that item. A Loader that anchors
                    // nothing reports the height of what it loaded, and
                    // that is the only measure this card needs.
                    height: sectionLoader.height + 2 * sectionHost.padding

                    readonly property int padding: units.gu(1)

                    property string sectionName: modelData

                    radius: units.gu(0.6)
                    color: "#14FFFFFF"
                    border.width: 1
                    border.color: "#E95420"

                    Loader {
                        id: sectionLoader
                        x: sectionHost.padding
                        y: sectionHost.padding
                        source: todayPage.sectionSource(sectionHost.sectionName)

                        // A section announces how much it shows through a
                        // `count` property (the agenda, the calls, the messages).
                        // The guard is not decoration: the weather answers no such
                        // property, and reaching for a signal that is not there is
                        // exactly the case where QML prints nothing and carries on
                        // with a wrong value (AGENTS.md,
                        // docs/KNOWN_ISSUES.md §2.21). A connection to a signal of
                        // the loaded item dies with that item.
                        //
                        // The width is re-bound here: the widgets of the home page
                        // size themselves on a half column (see `listColumn`
                        // above), and a binding — not an assignment, which would
                        // freeze the value — replaces that rule with the full width
                        // of this page, so a rotation still resizes the section.
                        onLoaded: {
                            item.width = Qt.binding(function() {
                                return sectionColumn.width - 2 * sectionHost.padding
                            })
                            // Sections holding a subscription (agenda, weather)
                            // take `pageOnScreen`, not their own `visible`: the
                            // pager builds a page while it is only a neighbour of
                            // the current entry, and a hidden page must not keep a
                            // key nor attach a view. A binding, not an assignment:
                            // the page takes over and leaves many times without
                            // being loaded again. Sections with no subscription
                            // declare no `viewActive`, and reaching for a property
                            // that is not there is exactly what prints nothing and
                            // carries on with a wrong value (AGENTS.md rule,
                            // docs/KNOWN_ISSUES.md §2.21).
                            if (item.viewActive !== undefined)
                                item.viewActive = Qt.binding(function() {
                                    return todayPage.pageOnScreen
                                })
                            // The shown day travels to the sections
                            // that declare it (agenda, weather, calls,
                            // messages). The home widgets have no such
                            // property, and that has to be checked
                            // before writing: reaching a missing
                            // property raises nothing, and the page
                            // would go on with a wrong value
                            // (docs/KNOWN_ISSUES.md §2.21). The calls
                            // and messages also learn that on this page
                            // they are day-scoped; the home page leaves
                            // that switch off and keeps its recent
                            // history.
                            if (item.dayOffset !== undefined)
                                item.dayOffset = Qt.binding(function() {
                                    return todayPage.dayOffset
                                })
                            if (item.dayScoped !== undefined)
                                item.dayScoped = true
                            if (item.count === undefined)
                                return
                            todayPage.setSectionCount(sectionHost.sectionName, item.count)
                            item.countChanged.connect(function() {
                                todayPage.setSectionCount(sectionHost.sectionName,
                                                          sectionLoader.item.count)
                            })
                        }
                    }
                }
            }

            // Bottom room, so the last section is not glued to the edge.
            Item {
                width: parent.width
                height: units.gu(2)
            }
        }
    }
}
