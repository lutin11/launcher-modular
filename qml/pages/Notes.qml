import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import "../components"
import "notes"
import "notes/markdown.js" as Markdown

// List of the notes stored on the device. Tapping a note opens the editor
// (notes/NoteEditor.qml); the first row creates a new one.
Item {
    id: notesPage
    anchors.fill: parent
    property var model: NotesModel.itemModel
    // Injected by Main.qml: the settings of this page (Nextcloud export) are
    // stored by stable uid.
    property int pageIndex: -1
    property string pageUid: ""
    // Nextcloud export, triggered by the sync button or a downward pull.
    property bool syncing: false
    property string syncStatus: ""
    property bool syncError: false
    property bool pullTriggered: false
    // The Markdown help is opened once automatically, then from the "?" in the
    // top bar. The flag is global so it survives every Notes page instance.
    property bool markdownHelpOpen: false
    property var markdownHelpObject: null

    NextcloudNotes { id: nextcloud }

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

    function showSyncStatus(message, isError) {
        syncStatus = message
        syncError = isError === true
        // During a transfer the banner must stay: the timer only starts once
        // the synchronisation is over.
        if (!syncing)
            statusTimer.restart()
    }

    // Two-way synchronisation with the destination chosen in the settings:
    // newer remote files are received, newer local notes are sent.
    function syncAll() {
        if (syncing)
            return
        var config = pageConfig()
        var account = nextcloud.accountFor(config)
        if (!account) {
            showSyncStatus(i18n.tr("Choose a Nextcloud destination in the settings of the Notes page."), true)
            return
        }
        syncing = true
        showSyncStatus(i18n.tr("Synchronising…"), false)
        nextcloud.syncAll(account, config, function (phase, done, total) {
            notesPage.showSyncStatus(phase === "download"
                    ? i18n.tr("Downloading %1/%2…").arg(done).arg(total)
                    : i18n.tr("Uploading %1/%2…").arg(done).arg(total), false)
        }, function (ok, summary) {
            notesPage.syncing = false
            if (ok)
                notesPage.showSyncStatus(i18n.tr("%1 note(s) received, %2 sent")
                                                 .arg(summary.downloaded).arg(summary.uploaded), false)
            else
                notesPage.showSyncStatus(nextcloud.errorText(summary.status), true)
        })
    }

    // First setup of a Notes page: a sample note demonstrates every style
    // supported by the editor. It is a normal note, so the user can delete it;
    // the global flag prevents it from being recreated afterwards.
    function sampleNoteBody() {
        return [
            "# Le Markdown",
            "",
            "Lorem ipsum **dolor sit amet**, *consectetur adipiscing elit*, sed do `eiusmod tempor` incididunt ut labore.",
            "",
            "## Un exemple complet",
            "",
            "### Texte",
            "",
            "Lorem ipsum dolor sit amet, **consectetur adipiscing elit**, *sed do eiusmod tempor* et `incididunt ut labore`.",
            "",
            "Lorem ipsum ~~dolor sit amet~~, consectetur adipiscing elit.",
            "",
            "### Listes",
            "",
            "- Lorem ipsum dolor sit amet",
            "- **Consectetur** adipiscing elit",
            "- *Sed do eiusmod tempor*",
            "",
            "1. Lorem ipsum dolor sit amet",
            "2. Consectetur adipiscing elit",
            "3. Sed do eiusmod tempor",
            "",
            "### Citation et lien",
            "",
            "> Lorem ipsum dolor sit amet, consectetur adipiscing elit.",
            "",
            "[Lorem ipsum](https://example.com) dolor sit amet.",
            "",
            "### Tableau",
            "",
            "| Lorem | Ipsum |",
            "| --- | --- |",
            "| Dolor | Sit |",
            "| Amet | Consectetur |",
            "",
            "---",
            "",
            "```",
            "Lorem ipsum dolor sit amet",
            "consectetur adipiscing elit",
            "```"
        ].join("\n")
    }

    function createSampleNoteIfNeeded() {
        if (launchermodular.settings.launcher_notes_sample)
            return
        // Existing users already have their own notes: do not add a sample.
        launchermodular.settings.launcher_notes_sample = true
        if (NotesModel.itemModel.count > 0)
            return
        NotesModel.save(0, i18n.tr("Le Markdown"), sampleNoteBody())
        NotesModel.buildModel()
    }

    Component.onCompleted: {
        NotesModel.dbInit()
        NotesModel.buildModel()
        createSampleNoteIfNeeded()
        Qt.callLater(notesPage.maybeShowMarkdownHelp)
    }

    // A page can be preloaded while it is not shown, so the automatic help is
    // checked when it really becomes visible. The explicit "?" button does not
    // depend on the flag.
    onVisibleChanged: Qt.callLater(notesPage.maybeShowMarkdownHelp)

    function maybeShowMarkdownHelp() {
        if (visible && !launchermodular.settings.launcher_markdown_help
                && !markdownHelpOpen)
            openMarkdownHelp()
    }

    function openMarkdownHelp() {
        if (markdownHelpOpen)
            return
        markdownHelpOpen = true
        markdownHelpObject = PopupUtils.open(markdownHelpComponent)
    }

    function closeMarkdownHelp() {
        launchermodular.settings.launcher_markdown_help = true
        markdownHelpOpen = false
        if (markdownHelpObject) {
            PopupUtils.close(markdownHelpObject)
            markdownHelpObject = null
        }
    }

    // Called when the dialog is dismissed by the user (outside tap or another
    // close path) rather than by closeMarkdownHelp().
    function markdownHelpClosed() {
        if (!markdownHelpOpen)
            return
        markdownHelpOpen = false
        markdownHelpObject = null
        launchermodular.settings.launcher_markdown_help = true
    }

    // The text shown in the preview at the bottom of the help. It deliberately
    // exercises every supported element.
    readonly property var markdownExamples: [
        // The order follows the elements used most often in a note. The
        // heading levels share one card: one syntax block, one rendering.
        {
            syntax: "# " + i18n.tr("Title") + "\n## " + i18n.tr("Subheading")
                    + "\n### " + i18n.tr("Section"),
            example: "# " + i18n.tr("Title") + "\n\n## " + i18n.tr("Subheading")
                     + "\n\n### " + i18n.tr("Section")
        },
        {
            syntax: "**" + i18n.tr("text") + "**",
            example: "**" + i18n.tr("bold text") + "**"
        },
        {
            syntax: "*" + i18n.tr("text") + "*",
            example: "*" + i18n.tr("italic text") + "*"
        },
        {
            syntax: "- " + i18n.tr("item"),
            example: "- " + i18n.tr("First bullet") + "\n- " + i18n.tr("Second bullet")
        },
        {
            syntax: "1. " + i18n.tr("item"),
            example: "1. " + i18n.tr("First item") + "\n2. " + i18n.tr("Second item")
        },
        {
            syntax: "[" + i18n.tr("text") + "](https://…)",
            example: "[" + i18n.tr("link") + "](https://example.com)"
        },
        {
            syntax: "> " + i18n.tr("quote"),
            example: "> " + i18n.tr("A quotation")
        },
        {
            syntax: "| " + i18n.tr("A") + " | " + i18n.tr("B") + " |",
            example: "| " + i18n.tr("Column 1") + " | " + i18n.tr("Column 2") + " |\n"
                     + "| --- | --- |\n"
                     + "| " + i18n.tr("A") + " | " + i18n.tr("B") + " |"
        },
        {
            syntax: "~~" + i18n.tr("text") + "~~",
            example: "~~" + i18n.tr("struck text") + "~~"
        },
        {
            syntax: "---",
            example: "---"
        },
        // Code is kept last, as requested, even though it is supported both
        // inline and as a fenced block.
        {
            syntax: "`" + i18n.tr("code") + "`" + "\n``` " + i18n.tr("code") + " ```",
            example: "`" + i18n.tr("inline code") + "`" + "\n\n```\n"
                     + i18n.tr("code block") + "\n```"
        }
    ]

    function openNote(noteId) {
        // An existing note opens rendered (read only); a new one opens in the
        // editor. The header action switches between the two modes.
        pageStack.push(Qt.resolvedUrl("notes/NoteEditor.qml"),
                       { noteId: noteId, startInPreview: noteId > 0,
                         pageIndex: notesPage.pageIndex, pageUid: notesPage.pageUid })
    }

    function openSettings() {
        pageStack.push(Qt.resolvedUrl("notes/Settings.qml"),
                       { pageIndex: notesPage.pageIndex, pageName: "Notes.qml",
                         pageUid: notesPage.pageUid })
    }

    // Slim top bar: title, refresh, new note, page settings and Markdown help.
    // The four actions use the same touch width so the title keeps a stable
    // share of the bar on narrow screens.
    Item {
        id: notesHeader
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: units.gu(6)
        z: 2

        Rectangle {
            anchors.fill: parent
            color: "#111111"
        }

        Label {
            anchors {
                left: parent.left
                right: headerActions.left
                leftMargin: units.gu(2)
                rightMargin: units.gu(1)
                verticalCenter: parent.verticalCenter
            }
            text: i18n.tr("Notes")
            color: launchermodular.settings.textColor
            font.pixelSize: units.gu(2.2)
            font.bold: true
            elide: Text.ElideRight
        }

        Row {
            id: headerActions
            anchors {
                right: parent.right
                rightMargin: units.gu(1)
                verticalCenter: parent.verticalCenter
            }
            height: parent.height
            spacing: 0

            Rectangle {
                width: units.gu(5)
                height: parent.height
                color: "transparent"

                Icon {
                    anchors.centerIn: parent
                    width: units.gu(2.5)
                    height: width
                    name: "reload"
                    color: notesPage.syncing ? "#AEA79F" : "#E95420"
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !notesPage.syncing
                    onClicked: notesPage.syncAll()
                }
            }

            Rectangle {
                width: units.gu(5)
                height: parent.height
                color: "transparent"

                Icon {
                    anchors.centerIn: parent
                    width: units.gu(2.5)
                    height: width
                    name: "add"
                    color: launchermodular.settings.textColor
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: notesPage.openNote(0)
                }
            }

            Rectangle {
                width: units.gu(5)
                height: parent.height
                color: "transparent"

                Icon {
                    anchors.centerIn: parent
                    width: units.gu(2.5)
                    height: width
                    name: "system-settings-symbolic"
                    color: launchermodular.settings.textColor
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: notesPage.openSettings()
                }
            }

            Rectangle {
                id: helpButton
                width: units.gu(5)
                height: parent.height
                color: "transparent"

                Rectangle {
                    anchors.centerIn: parent
                    width: units.gu(4)
                    height: width
                    radius: width / 2
                    color: helpArea.pressed ? "#33FFFFFF" : "transparent"
                    border.width: units.dp(1)
                    border.color: "#66FFFFFF"

                    Label {
                        anchors.centerIn: parent
                        text: "?"
                        color: launchermodular.settings.textColor
                        font.pixelSize: units.gu(2.2)
                        font.bold: true
                    }
                }

                MouseArea {
                    id: helpArea
                    anchors.fill: parent
                    onClicked: notesPage.openMarkdownHelp()
                }
            }
        }
    }

    ListView {
        id: notesList
        anchors.fill: parent
        anchors {
            leftMargin: units.gu(2)
            rightMargin: units.gu(2)
            topMargin: notesHeader.height + units.gu(1)
        }
        clip: true
        spacing: units.gu(1)
        model: notesPage.model
        // A downward pull at the top starts the Nextcloud synchronisation.
        // The drag is handled by the list itself, so scrolling stays intact.
        boundsBehavior: Flickable.DragAndOvershootBounds
        onContentYChanged: {
            if (dragging && contentY < -units.gu(5) && !notesPage.pullTriggered) {
                notesPage.pullTriggered = true
                notesPage.syncAll()
            }
        }
        onMovementEnded: notesPage.pullTriggered = false

        // One card per note: title and a short preview of its Markdown body.
        delegate: Item {
            width: notesList.width
            height: noteCard.height + units.gu(1)
            // Keyboard: Enter opens the note, like a tap on the card.
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: model.title.length > 0 ? model.title : i18n.tr("Untitled")
            Keys.onReturnPressed: notesPage.openNote(model.id)
            Keys.onSpacePressed: notesPage.openNote(model.id)

            Rectangle {
                id: noteCard
                width: parent.width
                height: noteContent.height + units.gu(2)
                radius: units.gu(0.6)
                // Same row surface as the highlighted lines of the Nextcloud
                // calendar settings: orange tint, thin orange border.
                color: "#26E95420"
                border.width: units.dp(1)
                border.color: "#33E95420"

                Column {
                    id: noteContent
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: units.gu(1)
                    }
                    spacing: units.gu(0.5)

                    Label {
                        width: parent.width
                        text: model.title.length > 0 ? model.title : i18n.tr("Untitled")
                        // Orange title, like the instance rows of Kodi and
                        // the highlighted lines of the calendar settings.
                        color: "#E95420"
                        font.pixelSize: units.gu(1.8)
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Label {
                        width: parent.width
                        visible: text.length > 0
                        text: model.summary.replace(/[#*_`>-]/g, " ").replace(/\s+/g, " ").trim()
                        color: "#AEA79F"
                        font.pixelSize: units.gu(1.4)
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: notesPage.openNote(model.id)
            }

            FocusFrame {
                target: noteCard
            }
        }
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: notesPage.model.count === 0
        text: i18n.tr("No notes yet. Tap 'New note' to write one.")
        color: launchermodular.settings.textColor
    }

    // Sync status banner.
    Rectangle {
        id: syncBanner
        anchors.top: parent.top
        anchors.topMargin: notesHeader.height + units.gu(1.5)
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(notesPage.width - units.gu(4), units.gu(32))
        height: syncBannerLabel.height + units.gu(1.2)
        radius: units.gu(0.5)
        color: "#E0111111"
        visible: notesPage.syncStatus.length > 0
        z: 3

        Label {
            id: syncBannerLabel
            anchors.centerIn: parent
            width: parent.width - units.gu(2)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: notesPage.syncStatus
            color: notesPage.syncError ? "#ED3146" : "#FFFFFF"
        }
    }

    // The Markdown syntax lightbox. A Dialog rather than a page: it must stay
    // above the notes list, and the same instance can be reopened with "?".
    Component {
        id: markdownHelpComponent

        Dialog {
            id: markdownHelpDialog
            title: i18n.tr("Markdown syntax")
            width: Math.min(notesPage.width - units.gu(4), units.gu(46))
            // Keep the dialog modal, but do not paint the large grey dim
            // layer around the black help card.
            __dimBackgroundColor: "transparent"

            onVisibleChanged: {
                if (!visible)
                    notesPage.markdownHelpClosed()
            }

            ListView {
                id: helpList
                width: parent.width
                height: Math.min(notesPage.height - units.gu(14), units.gu(40))
                clip: true
                spacing: units.gu(1)
                boundsBehavior: Flickable.StopAtBounds
                model: notesPage.markdownExamples

                header: Item {
                    width: helpList.width
                    height: introLabel.height + units.gu(1)

                    Label {
                        id: introLabel
                        width: parent.width
                        text: i18n.tr("Write notes in Markdown. Each block shows the Markdown on top and its rendering below:")
                        color: "#FFFFFF"
                        wrapMode: Text.WordWrap
                    }
                }

                delegate: Rectangle {
                    width: helpList.width
                    height: exampleColumn.height + units.gu(2)
                    radius: units.gu(0.6)
                    color: "#151515"
                    border.width: units.dp(1)
                    border.color: "#33FFFFFF"

                    Column {
                        id: exampleColumn
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: units.gu(1)
                        }
                        spacing: units.gu(0.8)

                        Label {
                            width: parent.width
                            text: modelData.syntax
                            color: "#E95420"
                            font.family: "monospace"
                            font.pixelSize: units.gu(1.4)
                            wrapMode: Text.WrapAnywhere
                        }

                        Text {
                            width: parent.width
                            textFormat: Text.RichText
                            text: Markdown.toRichText(modelData.example)
                            color: launchermodular.settings.textColor
                            wrapMode: Text.Wrap
                            font.pixelSize: units.gu(1.5)
                            onLinkActivated: {
                                if (/^(https?|mailto):/i.test(link))
                                    Qt.openUrlExternally(link)
                            }
                        }
                    }
                }
            }

            Button {
                text: i18n.tr("Close")
                color: "#0E8420"
                onClicked: notesPage.closeMarkdownHelp()
            }
        }
    }

    Timer {
        id: statusTimer
        interval: 5000
        running: notesPage.syncStatus.length > 0 && !notesPage.syncing
        onTriggered: notesPage.syncStatus = ""
    }
}
