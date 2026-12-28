import QtQuick 2.12
import Qt.labs.folderlistmodel 2.12

// Shared search engine of the Files, Music and Videos pages: the
// FolderListModel, the copy of the current folder into the ListModel shown by
// the view, the recursive index of the files and the 200 ms debounce before a
// search runs.
//
// Two modes:
//  - eager (Music, Videos): one FolderListModel lists the current folder and
//    walks the tree once when the page loads; searches filter the index.
//  - lazy (Files): the listing has its own FolderListModel; the index model is
//    created and walks the tree only when the first non-empty search runs. A
//    search typed during the walk is replayed when it completes.
//
// The page owns the two ListModels (resultsModel for what the view shows,
// indexModel for every indexed file) so its ListView and empty-state bindings
// keep their ids. `folder` and `parentFolder` expose the listing model, used
// by the page to navigate.
Item {
    id: search
    visible: false
    width: 0
    height: 0

    property string rootFolder: ""
    // The caller checks the configured folder with MySettings.isDirectory(): the
    // component stays free of the plugin. A missing root makes FolderListModel
    // silently list the process working directory, so nothing is parsed or
    // copied while this is false.
    property bool rootAvailable: true
    property var nameFilters: ["*"]
    property bool lazy: false
    property bool debugMode: false
    property var resultsModel: null
    property var indexModel: null

    // The folder listed by the page (files and folders of the current folder).
    property alias folder: folderModel.folder
    readonly property url parentFolder: folderModel.parentFolder

    // True while the page has nothing to show yet: the listing loads, or the
    // eager walk is still running.
    readonly property bool loading: rootAvailable
            && (folderModel.status === FolderListModel.Loading
                || (!lazy && !initialParsingDone))
    // True while the lazy search index walks the tree after a search.
    readonly property bool indexing: lazy && searchIndexing
    // Path shown to the user for the current folder (or for the missing root).
    readonly property string currentFolderPath: {
        if (!rootAvailable)
            return rootFolder
        var url = String(folderModel.folder)
        if (url.indexOf("file://") === 0)
            url = url.substring(7)
        try {
            return decodeURIComponent(url)
        } catch (error) {
            return url
        }
    }

    property string searchTerm: ""
    property string pendingSearch: ""
    property var folders: []
    property var scannedFolders: []
    property bool initialParsingDone: false
    property bool searchIndexing: false
    property bool searchIndexStarted: false

    onRootFolderChanged: reloadRoot()
    onRootAvailableChanged: {
        if (rootAvailable)
            reloadRoot()
        else
            resetRootState()
    }

    FolderListModel {
        id: folderModel
        folder: search.rootFolder
        rootFolder: search.rootFolder
        nameFilters: search.nameFilters
        showDotAndDotDot: false
        showDirsFirst: true
        showDirs: true
        showFiles: true

        onFolderChanged: {
            if (!String(folder).startsWith("file://" + search.rootFolder)) {
                folder = search.rootFolder
            }
        }

        onStatusChanged: {
            if (status !== FolderListModel.Ready)
                return
            if (!search.rootAvailable)
                return
            if (search.lazy) {
                search.initSearchModel()
            } else if (!search.initialParsingDone) {
                search.parseForder()
            } else {
                search.initSearchModel()
            }
        }
    }

    // Built only when the first search starts (lazy mode): a FolderListModel
    // created at page load lists the process working directory and, through
    // its Ready status, would start a walk nobody asked for.
    Loader {
        id: indexLoader
        active: false
        sourceComponent: Component {
            FolderListModel {
                folder: search.rootFolder
                showDotAndDotDot: false
                showDirs: true
                showFiles: true

                onStatusChanged: search.handleIndexStatusChanged(status)
            }
        }
    }

    Timer {
        id: searchDebounce
        interval: 200
        repeat: false
        onTriggered: search.runSearch(search.pendingSearch)
    }

    // A Null status can occur while the lazy index moves from one folder to
    // the next, or when a folder cannot be loaded: wait one event-loop cycle
    // before moving on.
    Timer {
        id: nextFolderTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (search.debugMode)
                console.log("### CONTINUE AFTER NULL")
            search.parseNextFolder()
        }
    }

    Timer {
        id: resumeNudgeTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (search.searchIndexing) {
                if (search.debugMode) {
                    console.log("### INDEX STILL STUCK AFTER RESUME, NUDGING TO NEXT FOLDER")
                }
                search.parseNextFolder()
            }
        }
    }

    Connections {
        target: Qt.application
        onStateChanged: {
            if (search.lazy && search.searchIndexing
                    && Qt.application.state === Qt.ApplicationActive) {
                if (search.debugMode) {
                    console.log("### APP RESUMED WHILE INDEXING, WAITING TO SEE IF IT RECOVERS ON ITS OWN")
                }
                resumeNudgeTimer.restart()
            }
        }
    }

    function handleIndexStatusChanged(status) {
        if (!lazy)
            return
        if (debugMode) {
            console.log("### STATUS CHANGED:", status,
                        "folder:", indexLoader.item ? indexLoader.item.folder : "",
                        "count:", indexLoader.item ? indexLoader.item.count : 0)
        }
        if (status === FolderListModel.Ready) {
            nextFolderTimer.stop()
            resumeNudgeTimer.stop()
            parseForder()
        } else if (status === FolderListModel.Null) {
            if (debugMode) {
                console.log("### NULL FOLDER, WILL SKIP")
            }
            nextFolderTimer.restart()
        }
    }

    function resetRootState() {
        var hadSearchIndex = lazy && searchIndexStarted
        initialParsingDone = false
        folders = []
        scannedFolders = []
        pendingSearch = ""
        searchTerm = ""
        searchIndexing = false
        searchIndexStarted = false
        searchDebounce.stop()
        if (hadSearchIndex)
            indexLoader.active = false
        if (resultsModel)
            resultsModel.clear()
        if (indexModel)
            indexModel.clear()
    }

    function reloadRoot() {
        resetRootState()
        if (!rootFolder)
            return
        folderModel.folder = rootFolder
    }

    function scheduleSearch(term) {
        pendingSearch = term
        searchDebounce.restart()
    }

    function cancelSearch() {
        searchDebounce.stop()
        pendingSearch = ""
        searchTerm = ""
    }

    function initSearchModel() {
        if (!resultsModel)
            return
        resultsModel.clear()
        if (!rootAvailable)
            return
        for (var i = 0; i < folderModel.count; i++) {
            resultsModel.append({
                filePath: folderModel.get(i, "filePath"),
                fileName: folderModel.get(i, "fileName"),
                fileIsDir: folderModel.get(i, "fileIsDir")
            })
        }
    }

    function startSearchIndex() {
        if (!rootAvailable)
            return
        if (searchIndexing) {
            if (debugMode)
                console.log("### INDEX ALREADY RUNNING")
            return
        }
        if (!indexModel)
            return
        if (debugMode)
            console.log("### START SEARCH INDEX")
        indexModel.clear()
        folders = []
        scannedFolders = []
        initialParsingDone = false
        searchIndexing = true
        searchIndexStarted = true
        indexLoader.active = true
    }

    function parseForder() {
        if (!rootAvailable)
            return
        var model = lazy ? indexLoader.item : folderModel
        if (!model)
            return
        if (lazy) {
            if (model.status !== FolderListModel.Ready) {
                if (debugMode) {
                    console.log("### parseForder ignored, status:", model.status)
                }
                return
            }
            var currentFolder = String(model.folder)
            if (debugMode) {
                console.log("### PARSE FOLDER:", currentFolder,
                            "COUNT:", model.count)
            }
            // Avoid parsing the same folder twice.
            if (scannedFolders.indexOf(currentFolder) !== -1) {
                if (debugMode) {
                    console.log("### FOLDER ALREADY SCANNED:", currentFolder)
                }
                parseNextFolder()
                return
            }
            scannedFolders.push(currentFolder)
        }
        if (!indexModel)
            return
        for (var i = 0; i < model.count; i++) {
            var filePath = model.get(i, "filePath")
            var fileName = model.get(i, "fileName")
            var fileIsDir = model.get(i, "fileIsDir")
            if (lazy) {
                if (fileIsDir) {
                    if (folders.indexOf(filePath) === -1
                            && scannedFolders.indexOf(filePath) === -1) {
                        folders.push(filePath)
                        if (debugMode) {
                            console.log("### QUEUE FOLDER:", filePath,
                                        "remaining:", folders.length)
                        }
                    }
                } else {
                    indexModel.append({
                        filePath: filePath,
                        fileName: fileName,
                        fileIsDir: false
                    })
                }
            } else if (fileIsDir) {
                folders.push(filePath)
            } else {
                indexModel.append({
                    filePath: filePath,
                    fileName: fileName,
                    fileIsDir: false
                })
            }
        }
        parseNextFolder()
    }

    function parseNextFolder() {
        if (folders.length === 0) {
            if (lazy) {
                searchIndexing = false
                initialParsingDone = true
                if (debugMode) {
                    console.log("### SEARCH INDEX COMPLETE",
                                "files:", indexModel ? indexModel.count : 0,
                                "folders:", scannedFolders.length)
                }
                if (pendingSearch.length > 0) {
                    var searchToExecute = pendingSearch
                    pendingSearch = ""
                    if (debugMode) {
                        console.log("### EXECUTE PENDING SEARCH:",
                                    searchToExecute)
                    }
                    runSearch(searchToExecute)
                }
                return
            }
            initialParsingDone = true
            if (debugMode)
                console.log("searching model complet")
            // Compare URLs without trailing slashes: a configured root folder
            // may carry one, which FolderListModel drops.
            var rootUrl = "file://" + rootFolder.replace(/\/+$/, "")
            var currentUrl = String(folderModel.folder).replace(/\/+$/, "")
            folderModel.folder = rootFolder
            if (currentUrl === rootUrl)
                initSearchModel()
            return
        }
        var nextFolder = folders.pop()
        if (lazy) {
            if (debugMode) {
                console.log("### SCAN NEXT FOLDER:", nextFolder,
                            "remaining:", folders.length)
            }
            if (indexLoader.item)
                indexLoader.item.folder = nextFolder
        } else {
            folderModel.folder = nextFolder
        }
    }

    function runSearch(term) {
        searchTerm = term
        if (!rootAvailable) {
            if (resultsModel)
                resultsModel.clear()
            return
        }
        if (lazy) {
            if (debugMode)
                console.log("### NEW SEARCH FUNCTION ###", term)
            if (!term || term.length === 0) {
                if (resultsModel)
                    resultsModel.clear()
                return
            }
            if (!searchIndexStarted)
                startSearchIndex()
            if (!initialParsingDone) {
                pendingSearch = term
                if (debugMode) {
                    console.log("### SEARCH ON PARTIAL INDEX:", term,
                                "indexed files so far:",
                                indexModel ? indexModel.count : 0)
                }
            }
        } else {
            if (debugMode)
                console.log("### SEARCH:", term)
        }
        if (!indexModel || !resultsModel)
            return
        if (debugMode) {
            console.log("### SEARCH START:", term,
                        "indexed files:", indexModel.count)
        }
        var termLower = term.toLowerCase()
        var results = []
        for (var i = 0; i < indexModel.count; i++) {
            var item = indexModel.get(i)
            if (!item.fileName)
                continue
            if (item.fileName.toLowerCase().indexOf(termLower) !== -1) {
                if (lazy && debugMode) {
                    console.log("### SEARCH MATCH:", item.fileName,
                                item.filePath)
                }
                results.push({
                    filePath: item.filePath,
                    fileName: item.fileName,
                    fileIsDir: item.fileIsDir
                })
            }
        }
        resultsModel.clear()
        for (var j = 0; j < results.length; j++)
            resultsModel.append(results[j])
        if (debugMode) {
            console.log("### SEARCH COMPLETE:", term,
                        "results:", results.length)
        }
    }
}
