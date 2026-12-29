import QtQuick 2.12
import QtQuick.LocalStorage 2.0
import "CachePolicy.js" as CachePolicy

// Copies of a server answer, kept outside the settings file.
//
// A listing that is worth showing before the network answers — the events of the
// calendar, the contents of a Nextcloud folder — is a snapshot: not a preference,
// the copy of what a server said, rewritten every time that answer arrives. Held
// in Qt.labs.settings it had become the heaviest part of a measured profile
// (14 930 of 35 559 bytes, docs/work/refacto-qualite/design §8.1), and QSettings
// writes the whole file for one value: saving any preference rewrote the
// snapshot, and every calendar pass rewrote the profile. One row per snapshot
// makes a write touch that row and nothing else.
//
// What this storage is made of was measured, not assumed (AGENTS.md rule 11, both
// images of the toolchain on 27 December 2026,
// tools/debug/localstorage-capabilities-check.sh): a column is read off the row, a
// wrong row id leaves rowsAffected at 0 without raising anything, and a throw
// inside a transaction body does not undo what that body already wrote. None of
// the statements below depends on a rollback: each transaction holds one
// statement.
//
// Three behaviours are part of the contract, and tools/debug/snapshot-store-check.sh
// asserts them in both images:
//  - a copy older than maxAgeMs is dropped by the read that finds it, which is
//    also the only sweep: the launcher has no reason to wake up for it;
//  - a body over the ceiling of CachePolicy is refused and the row it would have
//    replaced is kept, so a pathological answer cannot destroy a usable copy;
//  - read() adopts a copy that an older release left in the settings file, which
//    is what lets the profile stop carrying it: the caller clears its own
//    property after the call.
//
// One object for the whole launcher, created by Main.qml and reached through
// launchermodular.snapshotStore, like the refresh engine (DataSync.qml). A page
// that gets an empty answer shows what the engine gives it and fetches: losing
// this store loses a comfort, never a page.
QtObject {
    id: snapshotStore

    // A copy of a server answer that is a week old is no longer a working copy:
    // the launcher would present as today's agenda a week of changes it never
    // saw. Such a copy is dropped rather than displayed, and the page asks again.
    readonly property real maxAgeMs: 7 * 24 * 60 * 60 * 1000

    // Quota of the whole database, not of one snapshot: a calendar snapshot
    // measured 14 930 bytes, and the ceiling of CachePolicy caps each body well
    // below what is left here.
    readonly property int quotaBytes: 8 * 1024 * 1024

    // Opened on first use, not at launch: a session that never shows a calendar
    // or a folder page should not touch the database at all. Opening is also the
    // one thing here that can fail on its own (no writable area, disk full), and
    // that must not take the launch of the launcher with it: the failure is
    // caught in open() and every function below reads a null database as "no
    // snapshot".
    property var db: null

    property bool tableReady: false

    function open() {
        try {
            return LocalStorage.openDatabaseSync("launchermodular-snapshots", "1.0",
                                                 "Page snapshots", snapshotStore.quotaBytes)
        } catch (error) {
            console.warn("SnapshotStore: base indisponible, les instantanes ne seront pas gardes: " + error)
            return null
        }
    }

    // The table is created on first use rather than at launch, and the database
    // with it: a session that never shows a calendar or a folder page never
    // touches either.
    function ensureTable() {
        if (snapshotStore.tableReady)
            return true
        if (!snapshotStore.db)
            snapshotStore.db = snapshotStore.open()
        if (!snapshotStore.db)
            return false
        try {
            snapshotStore.db.transaction(function (tx) {
                tx.executeSql('CREATE TABLE IF NOT EXISTS snapshot '
                              + '(name TEXT PRIMARY KEY, stamp REAL, body TEXT)')
            })
            snapshotStore.tableReady = true
        } catch (error) {
            console.warn("SnapshotStore: table impossible a creer: " + error)
            return false
        }
        return true
    }

    // The copy kept under `name`, as { stamp, body }; both empty when there is
    // none, when none is readable, and when it is past maxAgeMs.
    //
    // `legacyBody` is what an older release wrote in the settings file. It is
    // adopted the first time the store is asked and holds nothing, so upgrading
    // does not throw away the agenda a user can already read offline.
    function read(name, legacyBody) {
        var none = { stamp: 0, body: "" }
        if (!name)
            return none
        var found = snapshotStore.row(name)
        if (!found.body && legacyBody && legacyBody.length > 0) {
            // The date an older release wrote inside its copy decides whether
            // that copy is worth adopting: one past maxAgeMs would be written
            // and dropped by this same call. A copy with no date at all is read
            // as taken now, which is what write() does with a stamp of 0.
            var legacyStamp = snapshotStore.stampOf(legacyBody)
            var legacyAge = legacyStamp > 0 ? Date.now() - legacyStamp : 0
            if (CachePolicy.isFresh(legacyAge, snapshotStore.maxAgeMs)) {
                if (snapshotStore.write(name, legacyBody, legacyStamp)) {
                    if (DEBUG_MODE)
                        console.log("SnapshotStore: " + name + " repris du fichier de profil")
                    found = snapshotStore.row(name)
                }
            }
        }
        if (!found.body)
            return none
        // isFresh is the rule of the HTTP store and it asks the same question
        // here: may this copy stand for the network. A stamp from the future (a
        // clock that moved back) stays usable, which is what isFresh does with a
        // negative age.
        if (!CachePolicy.isFresh(Date.now() - found.stamp, snapshotStore.maxAgeMs)) {
            if (DEBUG_MODE)
                console.log("SnapshotStore: " + name + " perime, la page demandera a jour")
            snapshotStore.remove(name)
            return none
        }
        return found
    }

    // One row, read the way this storage must be read: the column comes from the
    // row, not from the result object, where it is undefined and becomes NaN.
    function row(name) {
        var found = { stamp: 0, body: "" }
        if (!snapshotStore.ensureTable())
            return found
        try {
            snapshotStore.db.transaction(function (tx) {
                var rows = tx.executeSql('SELECT stamp, body FROM snapshot WHERE name = ?',
                                         [name])
                if (rows.rows.length > 0) {
                    found.stamp = Number(rows.rows.item(0).stamp)
                    found.body = String(rows.rows.item(0).body)
                }
            })
        } catch (error) {
            console.warn("SnapshotStore: lecture impossible pour " + name + ": " + error)
        }
        return found
    }

    // Keeps `body` under `name` and says whether it did. `stamp` is the time the
    // copy was taken: the caller knows it (it writes it inside the body), and the
    // store would otherwise have to parse the body to know the age of a copy it
    // may be about to discard.
    //
    // An empty body means "there is nothing to keep", so it removes the row: a
    // page that listed an empty folder must not show the contents of the last
    // non-empty one.
    function write(name, body, stamp) {
        if (!name)
            return false
        if (!body || body.length === 0) {
            snapshotStore.remove(name)
            return false
        }
        // The ceiling of the HTTP store applies to the same reason there and
        // here: past it a document is a dump rather than a cache entry, and it
        // costs that space on the flash and again in memory when it is read back
        // on the GUI thread. The row already there is left alone: it is the last
        // usable copy of the source.
        if (!CachePolicy.shouldStore(body.length, CachePolicy.MAX_STORED_BODY_BYTES)) {
            console.warn("SnapshotStore: instantane refuse (" + body.length
                         + " caracteres): " + name)
            return false
        }
        if (!snapshotStore.ensureTable())
            return false
        var when = (stamp > 0 && isFinite(stamp)) ? stamp : Date.now()
        try {
            snapshotStore.db.transaction(function (tx) {
                tx.executeSql('INSERT OR REPLACE INTO snapshot(name, stamp, body) VALUES(?,?,?)',
                              [name, when, body])
            })
        } catch (error) {
            console.warn("SnapshotStore: ecriture refusee pour " + name + ": " + error)
            return false
        }
        return true
    }

    // Forgets the copy. The refusal of a delete is invisible the way every wrong
    // id is here (rowsAffected 0), so the count is what answers: a caller that
    // believes a snapshot was dropped has to be able to learn otherwise.
    function remove(name) {
        if (!name)
            return false
        if (!snapshotStore.ensureTable())
            return false
        var removed = 0
        try {
            snapshotStore.db.transaction(function (tx) {
                var result = tx.executeSql('DELETE FROM snapshot WHERE name = ?', [name])
                removed = result.rowsAffected
            })
        } catch (error) {
            console.warn("SnapshotStore: suppression impossible pour " + name + ": " + error)
            return false
        }
        return removed > 0
    }

    // The time an older release recorded inside its snapshot; 0 when the copy
    // carries none, which write() reads as "taken now".
    function stampOf(body) {
        try {
            var parsed = JSON.parse(body)
            return parsed && parsed.stamp > 0 ? Number(parsed.stamp) : 0
        } catch (error) {
            return 0
        }
    }
}
