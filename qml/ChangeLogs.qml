import QtQuick 2.12
import QtQuick.Layouts 1.12
import QtGraphicalEffects 1.12
import Qt.labs.settings 1.0
import QtQuick.Controls 2.2
import Lomiri.Components 1.3
import "pages"

Page {
    id: changeLogPage

    header: PageHeader {
        id: changeLogPageHeader
        title: i18n.tr("Change Log");
        leadingActionBar.actions:
            Action {
                iconName: "back"
                text: i18n.tr("Back")
                onTriggered: {
                    pageStack.pop();
                }
            }
    }

    Rectangle {
        id: changeLogPageTopBorder
        height: units.gu(0.1)
        anchors.left: parent.left
        anchors.right: parent.right
        color: "#E95420"
    }

    SwipeView {
        id: changeLogAboutView
        anchors.fill: parent
        currentIndex: 0

        // Tab 1: Change Log
        Item {
            id: page1

            property string emptyDescription:""
            // 2.6.0
            property string details82: i18n.tr("Help page: shared layout with the guided tour button, tips and the diagnostic card for bug reports")
            property string details81: i18n.tr("Desktop builds: .deb, AppImage and RPM packages; the window keeps its size and position")
            property string details80: i18n.tr("New Today page: agenda, hour-by-hour weather, alarms, calls and messages for the day you choose, with sections to turn on and reorder")
            property string details79: i18n.tr("New Hi-Fi page: remote control of Frontier Silicon network radios, with volume, sources and stored stations")
            property string details78: i18n.tr("New Kodi page: remote control with keypad, volume and what is playing, plus the TV guide and channel grid, for several Kodi servers")
            property string details77: i18n.tr("New TV guide page: programme grid from an XMLTV file and an IPTV playlist, with the channels you follow")
            property string details76: i18n.tr("New TVHeadend page: programme grid and recordings list, schedule and delete recordings")
            property string details75: i18n.tr("New Notes page: Markdown notes with preview and Nextcloud synchronisation")
            property string details74: i18n.tr("New Nextcloud calendar page: day, week, month and year views, create, edit and delete events; its events join the agenda of Home and Today without duplicates")
            property string details73: i18n.tr("Guided tour of the launcher on first start, available again at any time from the Help page")
            property string details72: i18n.tr("First start: choose the pages to add and complete the settings of pages that need a Nextcloud account")
            property string details71: i18n.tr("Home settings: group applications by type, show only applications with an icon, and organise options into Applications, Search, Appearance, Widgets, Advanced and Remote data")
            property string details70: i18n.tr("Appearance: wallpaper, colour or default background with live preview and reset, plus a light overlay that switches page text to dark")
            property string details69: i18n.tr("Settings: new shared page layout on most settings pages, 12-hour clock and per-feed article count switches, old global settings page removed")
            property string details68: i18n.tr("Bottom bar: page icons turn in a circle when they do not all fit, and the current page icon stays centred")
            property string details67: i18n.tr("Manage pages: pages keep their settings when moved, can be added, removed and reordered, and each page settings opens from its row")
            property string details66: i18n.tr("Online data: one periodic refresh with cache and snapshots, a refresh period setting in Home settings for calendar, files, news and weather, and a 30-second network timeout")
            property string details65: i18n.tr("Clock: full screen hides the header and draws a black background")
            property string details64: i18n.tr("Music: playback continues while you change page, and cached tracks are linked instead of copied")
            property string details63: i18n.tr("News feeds and tasks: fixed editing, add a feed from its address field, reload after adding or removing a feed, compact delete button and empty state")
            property string details62: i18n.tr("Pictures, files and videos: loading, empty and unreadable-file states; the picture viewer decodes in the background and works on desktop without Thumbnailer")
            property string details61: i18n.tr("Light theme: clock, Nextcloud calendar and TV guides stay readable on light backgrounds; dialogs follow the theme and no longer rotate on desktop")
            property string details60: i18n.tr("Security and privacy: passwords and access codes are encrypted on the device, addresses are checked before use, terminal commands are restricted, and personal data stays out of logs and documentation")

            // 2.5.0
            property string details59: i18n.tr("Remove utilities pages from the page selector")
            property string details58: i18n.tr("Add folder page")
            property string details57: i18n.tr("Fix adding RSS feeds not working")
            property string details56: i18n.tr("Change weblate repo")
            property string description56:i18n.tr("Use now https://hosted.weblate.org/projects/ubports/launcher-modular/")

            // 2.4.9
            property string details55: i18n.tr("Toggle Image full screen on clic")
            property string details54: i18n.tr("Add option 'Open image on external application' on Picture settings page")

            // 2.4.8
            property string details53: i18n.tr("Add Nexctloud page")
            property string details52: i18n.tr("Fix page selection showing more than real pages")

            // 2.4.7
            property string details51: i18n.tr("Update Readme file to explain how user can create there own page")
            property string description51:i18n.tr("Please, visit https://github.com/lutin11/launcher-modular")
            property string details50: i18n.tr("Fix favorite applications not being launched after update")
            property string details49: i18n.tr("Music page as integrated player")
            property string description49:i18n.tr("Play your selected musics, create and play Playlists")
            property string details48: i18n.tr("It's now possible to choose your calendar on widget and calendar page")
            property string details47: i18n.tr("Prepare for QT6 migration")

            // 2.4.6
            property string details46: i18n.tr("update German translation")
            property string details45: i18n.tr("Fix numeric clock not refresh")
            property string details44: i18n.tr("Fix app not available on launcher")
            property string description44: i18n.tr("Tanks marcellotogg for bug reports.")

            property string details43: i18n.tr("Add desc or asc sorting picture choice")
            property string details42: i18n.tr("Add sorting picture choice")
            property string details41: i18n.tr("Added a file browser for selecting the image folder")
            // 2.4.5
            property string details40: i18n.tr("Fix background settings")
            property string details39: i18n.tr("Add Clock Page")
            // 2.4.4
            property string details38: i18n.tr("Fix themes not well manage")
            // 2.4.3
            property string details37: i18n.tr("The calendar limit of days is not settable")
            // 2.4.2
            property string details36: i18n.tr("Fix superimposed pages at start up")
            // 2.4.1
            property string details35: i18n.tr("Change framework to 24.04")
            // 2.4.0
            property string details34: i18n.tr("Change framework to 22.04")
            // 2.3.9
            property string details33: i18n.tr("Fix issue '#5 Valid RSS Feeds not accepted'")
            // 2.3.8
            property string details32: i18n.tr("Add 'Music' page")
            property string details31: i18n.tr("Add 'Video' page")
            property string details30: i18n.tr("Corrected display of contact names")
            property string details29: i18n.tr("Added filter on received messages")
            property string details28: i18n.tr("Correction of home setting not displayed")
            property string details27: i18n.tr("Add Tamil translations thanks to தமிழ்நேரம்")
            property string details26: i18n.tr("Update Arabic translations thanks to Salah Khani")
            // 2.3.7
            property string description25:i18n.tr("This is a hotfix release, as 'Page management' did not work anymore. Please feel free to report any issues throw https://github.com/lutin11/launcher-modular/issues or on Ubports forum")
            property string details25: i18n.tr("Fix page management issue")
            // 2.3.6.1
            property string details24: i18n.tr("Fix launching Libertine applications")
            property string details23: i18n.tr("Fix launching favorite applications")
            property string details22: i18n.tr("Update weather on refreshing home page")
            property string details21: i18n.tr("Added the ability to run a calculation from the search bar")
            property string details20: i18n.tr("Update translations")
            // 2.3.6
            property string details19: i18n.tr("Display contact name if exists on message and call widget")
            property string details18: i18n.tr("Improved 'Picture' page display performance")
            property string details17: i18n.tr("Update translations")
            // 2.3.5
            property string description16: i18n.tr("On Rss setting page, you can add a list of RSS feeds")
            property string details16: i18n.tr("Addition of a new page for RSS feeds")
            property string details15: i18n.tr("Update translations")
            property string details14: i18n.tr("Improved 'Picture' page display performance")
            // 2.3.4
            property string description13: i18n.tr("To do this, long press on the widget to access its configuration page.")
            property string details13: i18n.tr("Set how many calls to display!")
            property string description12: i18n.tr("To do this, long press on the widget to access its configuration page.")
            property string details12: i18n.tr("Set how many messages to display!")
            property string description11: i18n.tr("To do this, long press on the widget to access its configuration page.")
            property string details11: i18n.tr("Set how many events to display!")
            property string description10: i18n.tr("On call settings, set the option for 'When clicked' to 'Open the dialer with number'")
            property string details10: i18n.tr("Call redirection to phone app works!")
            property string description9: i18n.tr("On message settings, set the option for 'When clicked' to 'Open the application with message'")
            property string details9: i18n.tr("Message redirection to messaging app works!")
            property string details8: i18n.tr("Force the event list to refresh by double-clicking on the event widget!")
            property string details7: i18n.tr("The event list shows event from current day!")
            property string details6: i18n.tr("Clicking on the 'Alarm' widget opens the clock!")
            property string details5: i18n.tr("Open the photo by clicking on it!")
            // 2.3.3
            property string description4: i18n.tr("Swipe up to configure the launcher, and click on 'Autostart")
            property string details4: i18n.tr("Enable Autostart")
            property string details3: i18n.tr("Correction for background display.")
            property string details2: i18n.tr("Fix up 'Run a command in a terminal'")
            // 2.3.2
            property string description1: i18n.tr("This is the first release of Launcher Modular based on <a href='https://github.com/ruditimmermans/launcher-modular'>Ruditimmermans</a> ones, It contains, libraries updates and some fixes.")
            property string details1: i18n.tr("Resumption of the application.")
            // 2.3.1

            ListModel {
                id: changeLogModel
            }

            Component.onCompleted: {
                changeLogModel.append({ version: "2.6.0", date: "2027-01-01", details: details82, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details81, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details80, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details79, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details78, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details77, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details76, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details75, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details74, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details73, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details72, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details71, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details70, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details69, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details68, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details67, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details66, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details65, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details64, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details63, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details62, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details61, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details60, description: emptyDescription});
                changeLogModel.append({ version: "2.5.0", date: "2026-08-24", details: details59, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details58, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details57, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details56, description: description56});
                changeLogModel.append({ version: "2.4.9", date: "2026-08-14", details: details55, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details54, description: emptyDescription});
                changeLogModel.append({ version: "2.4.8", date: "2026-08-13", details: details53, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details52, description: emptyDescription});
                changeLogModel.append({ version: "2.4.7", date: "2026-08-10", details: details51, description: description51});
                changeLogModel.append({ version: "", date: "", details: details50, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details49, description: description49});
                changeLogModel.append({ version: "", date: "", details: details48, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details47, description: emptyDescription});
                changeLogModel.append({ version: "2.4.6", date: "", details: details44, description: description44});
                changeLogModel.append({ version: "", date: "", details: details46, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details45, description: emptyDescription});
                changeLogModel.append({ version: "2.4.5", date: "2025-11-17", details: details43, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details42, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details41, description: emptyDescription});
                changeLogModel.append({ version: "2.4.4", date: "2025-10-31", details: details40, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details39, description: emptyDescription});
                changeLogModel.append({ version: "2.4.3", date: "2025-10-18", details: details38, description: emptyDescription});
                changeLogModel.append({ version: "2.4.2", date: "2025-10-15", details: details37, description: emptyDescription});
                changeLogModel.append({ version: "2.4.1", date: "2025-09-19", details: details36, description: emptyDescription});
                changeLogModel.append({ version: "2.4.0", date: "2025-09-18", details: details35, description: emptyDescription});
                changeLogModel.append({ version: "2.3.9", date: "2025-05-09", details: details34, description: emptyDescription});
                changeLogModel.append({ version: "2.3.8", date: "2025-05-09", details: details33, description: emptyDescription});
                changeLogModel.append({ version: "2.3.7", date: "2025-01-13", details: details32, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details31, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details30, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details29, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details28, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details27, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details26, description: emptyDescription});
                changeLogModel.append({ version: "2.3.6.1", date: "2024-11-19", details: details25, description: description25});
                changeLogModel.append({ version: "2.3.6", date: "2024-11-17", details: details24, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details23, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details22, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details21, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details20, description: emptyDescription});
                changeLogModel.append({ version: "2.3.5", date: "2024-11-03", details: details19, description: emptyDescription });
                changeLogModel.append({ version: "", date: "", details: details18, description: emptyDescription });
                changeLogModel.append({ version: "", date: "", details: details17, description: emptyDescription });
                changeLogModel.append({ version: "2.3.4", date: "2024-10-31", details: details16, description: description16 });
                changeLogModel.append({ version: "", date: "", details: details15, description: emptyDescription });
                changeLogModel.append({ version: "", date: "", details: details14, description: emptyDescription });
                changeLogModel.append({ version: "2.3.3", date: "2024-10-24", details: details13, description: description13 });
                changeLogModel.append({ version: "", date: "", details: details12, description: description12});
                changeLogModel.append({ version: "", date: "", details: details11, description: description11});
                changeLogModel.append({ version: "", date: "", details: details10, description: description10});
                changeLogModel.append({ version: "", date: "", details: details9, description: description9});
                changeLogModel.append({ version: "", date: "", details: details8, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details7, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details6, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details5, description: emptyDescription});
                changeLogModel.append({ version: "2.3.2", date: "2024-09-29", details: details4, description: description4});
                changeLogModel.append({ version: "", date: "", details: details3, description: emptyDescription});
                changeLogModel.append({ version: "", date: "", details: details2, description: emptyDescription});
                changeLogModel.append({ version: "2.3.1", date: "2024-09-23", details: details1, description: description1});
            }

            Rectangle {

                id: rectChangeLog
                color: "#111111"
                anchors {
                    fill: parent
                    topMargin: units.gu(6)
                }

                ListView {
                    id: changeLogModelListView
                    anchors.topMargin: units.gu(1)
                    anchors.fill: parent
                    model: changeLogModel
                    spacing: units.gu(1)
                    anchors.leftMargin: units.gu(1)  // Adjust this value for left space
                    anchors.rightMargin: units.gu(1) // Adjust this value for right space

                    delegate: Item {
                        id: changeLogContainer
                        width: parent == null ? rectChangeLog.width : parent.width
                        height: versionLine.height + textDetail.implicitHeight + textDescription.implicitHeight + endLine.height
                        Rectangle {
                            id: changeLogItem
                            height: versionLine.height + textDetail.implicitHeight + textDescription.implicitHeight + endLine.height
                            width: parent.width
                            opacity: 0.9
                            color: "#111111"

                            Column {
                                //spacing: 5

                                Row {
                                    id: versionLine

                                    Text {
                                        text: i18n.tr("Version: ") + version
                                        visible: version.length > 0
                                        font.bold: true
                                        color: "#E95420"
                                    }
                                    Text {
                                        text: i18n.tr(" | Date: ") + date
                                        visible: date.length > 0
                                        color: "#888888"
                                    }
                                }

                                Text {
                                    id: textDetail
                                    text: details
                                    color: "#FFFFFF"
                                    wrapMode: Text.WordWrap
                                    width: changeLogContainer.width
                                }
                                Text {
                                    id: textDescription
                                    text: description
                                    color: "#888888"
                                    visible: description.length > 1
                                    wrapMode: Text.WordWrap
                                    width: changeLogContainer.width
                                    font.pixelSize: units.gu(1.2);
                                    onLinkActivated: Qt.openUrlExternally(link)
                                }
                                Rectangle {
                                    id: endLine
                                    width: changeLogContainer.width
                                    height: 1
                                    color: (index < changeLogModel.count - 1 && changeLogModel.get(index + 1).version.length > 0) ? "#FFFFFF" : "#111111"
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                            }
                        }
                    }
                }
            }
        }


        // Tab 2: About
        Item {
            Rectangle {
                id:rectAbout
                color: "#111111"
                anchors {
                    fill: parent
                    topMargin: units.gu(6)
                }

                Flickable {
                    id: aboutListItems
                    anchors.fill: parent
                    contentHeight: columnListItems.height
                    flickableDirection: Flickable.VerticalFlick
                    clip: true

                    Column {
                        id: columnListItems
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            topMargin: units.gu(1)
                        }

                        Item {
                            width: parent.width
                            height: units.gu(5)
                            Label {
                                text: "Modular Launcher"
                                anchors.horizontalCenter: parent.horizontalCenter
                                fontSize: "x-large"
                                color: "#ffffff"
                            }
                        }

                        Item {
                            width: parent.width
                            height: units.gu(14)

                            LomiriShape {
                                radius: "medium"
                                source: Image {
                                    source: Qt.resolvedUrl("../assets/logo.svg");
                                }
                                height: units.gu(12);
                                width: height;
                                anchors.horizontalCenter: parent.horizontalCenter;
                            }
                        }

                        Item {
                            width: parent.width
                            height: units.gu(4)
                            Label {
                                text: ("v"+launchermodular.appVersion)
                                fontSize: "large"
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: "#ffffff"
                            }
                        }

                        Item {
                            width: parent.width
                            height: units.gu(2)
                        }

                        Item{
                            width: parent.width
                            height: units.gu(2)

                            // No anchors on the children: a Row lays them out
                            // side by side (anchoring them inside a Row disables
                            // the Row, see the runtime warning this fixes).
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: units.gu(1)
                                // No verticalAlignment: a Row has no such
                                // property (Qt logs
                                // “Cannot assign to non-existent property
                                // ‘verticalAlignment’”, which is what this line
                                // used to be), and its children are laid out on
                                // one line of the Row's own height.

                                LomiriShape {
                                    id: thumbupLeft
                                    radius: "medium"
                                    source: Image {
                                        source: Qt.resolvedUrl("../assets/thumbup-full.svg");
                                    }
                                    height: units.gu(2);
                                    width: units.gu(2);
                                }

                                Label {
                                    id: thumbupText
                                    text: i18n.tr("If you like this app, please rank it on OpenStore")
                                    color: "#ffffff"
                                }

                                LomiriShape {
                                    radius: "medium"
                                    source: Image {
                                        source: Qt.resolvedUrl("../assets/thumbup-full.svg");
                                    }
                                    height: units.gu(2);
                                    width: units.gu(2);
                                }
                            }
                        }

                        Item {
                            width: parent.width
                            height: units.gu(2)
                        }

                        Item {
                            width: parent.width
                            height: appLabel.height + units.gu(2)
                            Label {
                                id: appLabel
                                text: i18n.tr("A modular launcher for Ubuntu Touch")
                                anchors.horizontalCenter: parent.horizontalCenter
                                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                horizontalAlignment: Text.AlignHCenter
                                width: parent.width
                                color: "#ffffff"
                            }
                        }

                        Item {
                            width: parent.width
                            height: licenceLabel.height + units.gu(2)
                            Label {
                                id: licenceLabel
                                text: i18n.tr("This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the <a href='https://www.gnu.org/licenses/gpl-3.0.en.html'>GNU General Public License</a> for more details.")
                                onLinkActivated: Qt.openUrlExternally(link)
                                anchors.horizontalCenter: parent.horizontalCenter
                                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                horizontalAlignment: Text.AlignHCenter
                                width: parent.width
                                color: "#ffffff"
                            }
                        }

                        Item {
                            width: parent.width
                            height: sourceLabel.height + units.gu(2)
                            Label {
                                id: sourceLabel
                                text: "<a href='https://github.com/lutin11/launcher-modular'>" + i18n.tr("SOURCE") + "</a> | <a href='https://github.com/lutin11/launcher-modular/issues'>" + i18n.tr("ISSUES") + "</a>"
                                onLinkActivated: Qt.openUrlExternally(link)
                                anchors.horizontalCenter: parent.horizontalCenter
                                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                horizontalAlignment: Text.AlignHCenter
                                width: parent.width
                                color: "#ffffff"
                            }
                        }

                        Item {
                            width: parent.width
                            height: maintainerLabel.height + units.gu(2)
                            Label {
                                id: maintainerLabel
                                text: i18n.tr("Maintainer") + " © 2024 David Cossé <a href='mailto:saveurlinux@disroot.org'>saveurlinux@disroot.org</a>"
                                anchors.horizontalCenter: parent.horizontalCenter
                                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                horizontalAlignment: Text.AlignHCenter
                                width: parent.width
                                color: "#ffffff"
                            }
                        }

                        Item {
                            width: parent.width
                            height: previousMaintainerLabel.height + units.gu(2)
                            Label {
                                id: previousMaintainerLabel
                                text: i18n.tr("Copyright") + " © 2024 David Cossé"
                                anchors.horizontalCenter: parent.horizontalCenter
                                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                horizontalAlignment: Text.AlignHCenter
                                width: parent.width
                                color: "#ffffff"
                            }
                        }

                        Item {
                            width: parent.width
                            height: translatorsLabel.height + units.gu(2)
                            Label {
                                id: translatorsLabel
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: i18n.tr("<a href='LAUNCHER MODULAR TRANSLATORS'>Modular Launcher-translators</a>")
                                anchors.verticalCenter: parent.verticalCenter
                                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                                horizontalAlignment: Text.AlignHCenter
                                width: parent.width
                                color: "#ffffff"

                                onLinkActivated: pageStack.push(Qt.resolvedUrl("Translators.qml"))
                            }
                        }
                    }
                }
            }
        }
    }

    Button {
        id: swipeHintButtonNext
        visible: changeLogAboutView.currentIndex == 0
        width: units.gu(2)
        height: units.gu(2)
        anchors.right: parent.right
        anchors.rightMargin: units.gu(3)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        color:"transparent"

        Icon {
            id: swipeHintButtonNextIcon
            name: "go-next"
            width: units.gu(2)
            height: units.gu(2)
            color: "#E95420"
        }

        onClicked: {
            changeLogAboutView.currentIndex = 1;
        }
    }

    Button {
        id: swipeHintButtonPrevious
        visible: changeLogAboutView.currentIndex == 1
        width: units.gu(2)
        height: units.gu(2)
        anchors.left: parent.left
        anchors.leftMargin: units.gu(3)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        color:"transparent"

        Icon {
            id: swipeHintButtonPreviousIcon
            name: "go-previous"
            width: units.gu(2)
            height: units.gu(2)
            color: "#E95420"
        }

        onClicked: {
            changeLogAboutView.currentIndex = 0;
        }
    }
}
