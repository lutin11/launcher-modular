pragma Singleton
import QtQuick 2.12
import QtQuick.LocalStorage 2.0

import "../../helpers/UrlGuard.js" as UrlGuard

QtObject {
    property var db: LocalStorage.openDatabaseSync("rsss-scope", "1.0", "Rsss", 1000000)
    property ListModel itemModel : ListModel {id: rssModel}

    signal dbInitialized

    function dbInit()
    {

        try {
            db.transaction(function (tx) {
                tx.executeSql('CREATE TABLE IF NOT EXISTS rss (rss_id INTEGER PRIMARY KEY, rss_uri TEXT);')
            })
            dbInitialized()
        } catch (err) {
            console.log("Error creating table in database: " + err)
        };
    }

    function populateModel(targetModel) {
        if (DEBUG_MODE) console.log("Populating model")
        targetModel.clear()
        db.transaction(function (tx) {
            var results = tx.executeSql('SELECT rss_id, rss_uri FROM rss ORDER BY rss_id DESC;')
            for (var i = 0; i < results.rows.length; i++) {
                let rss = {
                    id: results.rows.item(i).rss_id,
                    rss_uri: results.rows.item(i).rss_uri
                }
                targetModel.append(rss)
                if (DEBUG_MODE) console.log("Append:", JSON.stringify(rss))
            }
        })
    }

    function buildModel()
    {
        if (DEBUG_MODE) console.log("Model building");
        itemModel.clear()
        db.transaction(function (tx) {
            var results = tx.executeSql('SELECT rss_id, rss_uri FROM rss ORDER BY rss_id DESC;')
            for (var i = 0; i < results.rows.length; i++) {
                if (DEBUG_MODE) console.log(results.rows.item(i).rss_uri)
                let rss = {
                    id: results.rows.item(i).rss_id,
                    rss_uri: results.rows.item(i).rss_uri
                }
                itemModel.append(rss)
                if (DEBUG_MODE) console.log("Append:" + JSON.stringify(rss))
            }
        })

    }

    function count()
    {
        var count = 0
        db.transaction(function (tx) {
            var result = tx.executeSql('SELECT count(*) as nb FROM rss')
            // The value is read from the row, not from the result: a SELECT
            // result carries no column of its own, and `result.nb` is
            // undefined - measured in both images of the toolchain on
            // 27 December 2026 (tools/debug/localstorage-capabilities-check.sh).
            // As written before, this returned NaN to its caller.
            count = parseInt(result.rows.item(0).nb)
        })

        return count
    }


    // The live writer of rss_uri refuses an address that names no host (3.9).
    // The column is TEXT with no constraint (dbInit above) and older builds
    // wrote what the field held, so a row can already be empty in a profile
    // this build reads; what is guarded here is that a new one is never added.
    // An empty row costs more than a refusal: the page counts every row of
    // this model as a request it expects an answer for
    // (qml/pages/Rss.qml, updateFeed).
    function save(rss_uri_)
    {
        if (!UrlGuard.hasHttpHost(rss_uri_)) {
            // Not DEBUG-gated: a caller that reaches this line skipped the
            // check the settings page does, which is worth seeing in a log.
            console.log("RssModel: refused a feed without a host:",
                        JSON.stringify(rss_uri_))
            return false
        }

        if (DEBUG_MODE) console.log("will save:" + JSON.stringify(rss_uri_))
        var rowid = 0;
        db.transaction(function (tx) {
            tx.executeSql('INSERT INTO rss(rss_uri) VALUES(?)', [rss_uri_])
            // The rowid is asked for by name. `result.insertId` would answer
            // the same here (measured: Qt reports the connection's last rowid on
            // any statement), but the WebSQL rule is that insertId is 0 for a
            // statement that does not insert - and a 0 would be silent, because
            // an UPDATE or a DELETE on a wrong id touches nothing and reports
            // no error (same probe). Reading the column cannot depend on that.
            var result = tx.executeSql('SELECT last_insert_rowid() AS id')
            rowid = parseInt(result.rows.item(0).id)
        })
        var rss = {
            id: rowid,
            rss_uri: rss_uri_
        }

        itemModel.insert(0, rss)
        return true
    }

    // Deliberately without the guard above: this function throws before it
    // could ever reach one (docs/KNOWN_ISSUES.md §4.11 — its SQL parameters
    // are built from a `rss` name that does not exist in this scope), and no
    // caller exists. Guarding it would add a line no path runs.
    function update(index, rss_uri_)
    {
        var data = itemModel.get(index)

        db.transaction(function (tx) {
            tx.executeSql('update rss set rss_uri=? where rss_id = ?', [rss_uri_, rss.id])
        })

        data.rss_uri = rss_uri_

    }

    function remove(index)
    {
        var data = itemModel.get(index)
        db.transaction(function (tx) {
            if (DEBUG_MODE) console.log("delete rowid:" + data.id)
            tx.executeSql('delete from rss where rss_id = ?', [data.id])
        })

        itemModel.remove(index, 1)
    }

    Component.onCompleted:{
        RssModel.dbInit()
        RssModel.buildModel()
        if (DEBUG_MODE) console.log("nb itemModel:", RssModel.itemModel.count)
    }
}
