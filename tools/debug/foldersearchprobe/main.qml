import QtQuick 2.12

// Probe for qml/components/FolderSearch.qml, driven by
// tools/debug/folder-search-check.sh. The fixtures are created by the script
// under /work/fixtures:
//   root/a.mp3, b.txt, sub/c.mp3, sub/d.txt, sub/deep/e.mp3, sub/deep/f.txt,
//   other/g.mp3, empty/
//   outside/z.mp3
//
// Two helpers exercise the two modes:
//  - eager (Music, Videos): walk once on load, search filters the index;
//  - lazy (Files): no index while idle, first non-empty search starts the
//    walk, a second search reuses it, a term typed during the walk is kept
//    as pendingSearch and replayed when the walk completes.
Item {
    id: root
    width: 100
    height: 100

    property int failures: 0
    property int checks: 0
    property int step: 0
    property int scannedAfterFirst: 0

    ListModel { id: eagerResults }
    ListModel { id: eagerIndex }
    ListModel { id: lazyResults }
    ListModel { id: lazyIndex }
    ListModel { id: lazyPendingResults }
    ListModel { id: lazyPendingIndex }
    ListModel { id: missingResults }
    ListModel { id: missingIndex }
    ListModel { id: lazyMissingResults }
    ListModel { id: lazyMissingIndex }
    ListModel { id: emptyResults }
    ListModel { id: emptyIndex }

    FolderSearch {
        id: eager
        rootFolder: "/work/fixtures/root"
        resultsModel: eagerResults
        indexModel: eagerIndex
    }

    FolderSearch {
        id: lazy
        rootFolder: "/work/fixtures/root"
        lazy: true
        resultsModel: lazyResults
        indexModel: lazyIndex
    }

    FolderSearch {
        id: lazyPending
        rootFolder: "/work/fixtures/root"
        lazy: true
        resultsModel: lazyPendingResults
        indexModel: lazyPendingIndex
    }

    // Racine absente: le FolderListModel seul retomberait sur le repertoire de
    // travail du processus (/work); la garde rootAvailable doit empecher tout
    // parcours et toute copie.
    FolderSearch {
        id: missingRoot
        rootFolder: "/work/fixtures/absent"
        rootAvailable: false
        resultsModel: missingResults
        indexModel: missingIndex
    }

    FolderSearch {
        id: lazyMissingRoot
        rootFolder: "/work/fixtures/absent"
        rootAvailable: false
        lazy: true
        resultsModel: lazyMissingResults
        indexModel: lazyMissingIndex
    }

    FolderSearch {
        id: emptyRoot
        rootFolder: "/work/fixtures/root/empty"
        resultsModel: emptyResults
        indexModel: emptyIndex
    }

    function check(name, cond, detail) {
        checks++
        if (cond)
            console.log("CHECK " + name + " PASS")
        else {
            failures++
            console.log("CHECK " + name + " FAIL " + (detail || ""))
        }
    }

    function names(model) {
        var list = []
        for (var i = 0; i < model.count; i++)
            list.push(model.get(i).fileName)
        return list.sort().join(",")
    }

    function checkNames(name, model, expected) {
        var got = names(model)
        check(name, got === expected, "got=" + got + " expected=" + expected)
    }

    Timer { id: stepTimer; repeat: false; onTriggered: root.runStep() }
    function next(ms) { stepTimer.interval = ms; stepTimer.restart() }

    function runStep() {
        if (step === 0) {
            check("eager-loading-done", eager.loading === false)
            check("eager-path", eager.currentFolderPath === "/work/fixtures/root",
                  "got=" + eager.currentFolderPath)
            check("missing-root-not-loading", missingRoot.loading === false)
            check("missing-root-results-empty", missingResults.count === 0,
                  "got=" + missingResults.count)
            check("missing-root-index-empty", missingIndex.count === 0,
                  "got=" + missingIndex.count + " [" + names(missingIndex) + "]")
            check("missing-root-path",
                  missingRoot.currentFolderPath === "/work/fixtures/absent",
                  "got=" + missingRoot.currentFolderPath)
            check("lazy-missing-root-not-loading",
                  lazyMissingRoot.loading === false)
            check("lazy-missing-root-index-empty",
                  lazyMissingIndex.count === 0,
                  "got=" + lazyMissingIndex.count + " [" + names(lazyMissingIndex) + "]")
            check("lazy-missing-root-results-empty",
                  lazyMissingResults.count === 0,
                  "got=" + lazyMissingResults.count)
            check("empty-root-not-loading", emptyRoot.loading === false)
            check("empty-root-results-empty", emptyResults.count === 0,
                  "got=" + emptyResults.count)
            check("empty-root-index-empty", emptyIndex.count === 0,
                  "got=" + emptyIndex.count)
            check("empty-root-path",
                  emptyRoot.currentFolderPath === "/work/fixtures/root/empty",
                  "got=" + emptyRoot.currentFolderPath)
            check("eager-walk-done", eager.initialParsingDone === true)
            check("eager-index-7", eagerIndex.count === 7,
                  "got=" + eagerIndex.count + " [" + names(eagerIndex) + "]")
            checkNames("eager-index-names", eagerIndex,
                       "a.mp3,b.txt,c.mp3,d.txt,e.mp3,f.txt,g.mp3")
            checkNames("eager-root-listing", eagerResults,
                       "a.mp3,b.txt,empty,other,sub")
            check("eager-search-term-empty", eager.searchTerm === "")
            // Guider hors racine, puis planifier une recherche: le debounce
            // de 200 ms ne doit pas avoir tire et le modele reste la liste.
            eager.folder = "/work/fixtures/outside"
            eager.scheduleSearch("mp3")
            check("eager-debounce-not-immediate", eagerResults.count === 5,
                  "got=" + eagerResults.count)
            check("eager-search-term-before-debounce", eager.searchTerm === "")
            next(400)
        } else if (step === 1) {
            check("eager-out-of-root-reset",
                  String(eager.folder) === "file:///work/fixtures/root",
                  "got=" + eager.folder)
            checkNames("eager-search-mp3", eagerResults,
                       "a.mp3,c.mp3,e.mp3,g.mp3")
            check("eager-search-term-mp3", eager.searchTerm === "mp3")
            check("eager-index-still-7", eagerIndex.count === 7)
            eager.folder = "/work/fixtures/root/sub"
            next(400)
        } else if (step === 2) {
            check("eager-nav-sub",
                  String(eager.folder) === "file:///work/fixtures/root/sub",
                  "got=" + eager.folder)
            checkNames("eager-sub-listing", eagerResults, "c.mp3,d.txt,deep")
            check("eager-parent-root",
                  String(eager.parentFolder) === "file:///work/fixtures/root",
                  "got=" + eager.parentFolder)
            eager.folder = eager.parentFolder
            next(400)
        } else if (step === 3) {
            checkNames("eager-back-root", eagerResults,
                       "a.mp3,b.txt,empty,other,sub")
            eager.cancelSearch()
            eager.initSearchModel()
            check("eager-cancel-term-empty", eager.searchTerm === "")
            checkNames("eager-cancel-init-folder", eagerResults,
                       "a.mp3,b.txt,empty,other,sub")
            // Mode paresseux: au repos, aucun index ne doit avoir demarre.
            check("lazy-idle-not-started", lazy.searchIndexStarted === false)
            check("lazy-idle-not-indexing", lazy.searchIndexing === false)
            check("lazy-idle-not-done", lazy.initialParsingDone === false)
            check("lazy-idle-index-empty", lazyIndex.count === 0,
                  "got=" + lazyIndex.count + " [" + names(lazyIndex) + "]")
            checkNames("lazy-idle-root-listing", lazyResults,
                       "a.mp3,b.txt,empty,other,sub")
            lazy.scheduleSearch("mp3")
            lazyMissingRoot.scheduleSearch("mp3")
            next(1000)
        } else if (step === 4) {
            check("lazy-missing-root-search-not-started",
                  lazyMissingRoot.searchIndexStarted === false)
            check("lazy-missing-root-search-not-indexing",
                  lazyMissingRoot.indexing === false)
            check("lazy-missing-root-search-index-empty",
                  lazyMissingIndex.count === 0,
                  "got=" + lazyMissingIndex.count)
            check("lazy-missing-root-search-results-empty",
                  lazyMissingResults.count === 0,
                  "got=" + lazyMissingResults.count)
            check("lazy-search-started", lazy.searchIndexStarted === true)
            check("lazy-walk-done", lazy.initialParsingDone === true)
            check("lazy-not-indexing", lazy.searchIndexing === false)
            check("lazy-index-7", lazyIndex.count === 7,
                  "got=" + lazyIndex.count + " [" + names(lazyIndex) + "]")
            checkNames("lazy-search-mp3", lazyResults,
                       "a.mp3,c.mp3,e.mp3,g.mp3")
            check("lazy-scanned-five-folders", lazy.scannedFolders.length === 5,
                  "got=" + lazy.scannedFolders.length)
            scannedAfterFirst = lazy.scannedFolders.length
            lazy.scheduleSearch("g")
            next(400)
        } else if (step === 5) {
            checkNames("lazy-second-search-g", lazyResults, "g.mp3")
            check("lazy-no-second-walk",
                  lazy.scannedFolders.length === scannedAfterFirst,
                  "got=" + lazy.scannedFolders.length
                  + " expected=" + scannedAfterFirst)
            check("lazy-index-kept", lazyIndex.count === 7)
            lazy.cancelSearch()
            lazy.initSearchModel()
            check("lazy-cancel-empty", lazy.searchTerm === "")
            checkNames("lazy-cancel-folder-listing", lazyResults,
                       "a.mp3,b.txt,empty,other,sub")
            lazy.folder = "/work/fixtures/root/sub"
            next(400)
        } else if (step === 6) {
            checkNames("lazy-nav-sub", lazyResults, "c.mp3,d.txt,deep")
            lazy.folder = "/work/fixtures/outside"
            next(400)
        } else if (step === 7) {
            check("lazy-out-of-root-reset",
                  String(lazy.folder) === "file:///work/fixtures/root",
                  "got=" + lazy.folder)
            // Terme tape pendant le balayage: garde puis rejoue a la fin.
            lazyPending.startSearchIndex()
            lazyPending.runSearch("f")
            check("pending-term-kept", lazyPending.pendingSearch === "f",
                  "got=" + lazyPending.pendingSearch)
            check("pending-walk-done-false",
                  lazyPending.initialParsingDone === false)
            next(1000)
        } else if (step === 8) {
            check("pending-walk-done", lazyPending.initialParsingDone === true)
            check("pending-cleared", lazyPending.pendingSearch === "",
                  "got=" + lazyPending.pendingSearch)
            check("pending-index-7", lazyPendingIndex.count === 7,
                  "got=" + lazyPendingIndex.count
                  + " [" + names(lazyPendingIndex) + "]")
            checkNames("pending-replayed-search", lazyPendingResults, "f.txt")
            console.log("SUMMARY checks=" + checks + " failures=" + failures)
            Qt.quit()
            return
        }
        step++
    }

    Component.onCompleted: {
        check("eager-loading-at-start", eager.loading === true)
        next(800)
    }
}
