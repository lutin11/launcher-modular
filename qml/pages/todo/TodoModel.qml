pragma Singleton
import QtQuick 2.12
import QtQuick.LocalStorage 2.0

QtObject {
    property  var db: LocalStorage.openDatabaseSync("todos-scope", "1.0", "Todos", 1000000)
    property ListModel itemModel : ListModel {}
    function dbInit()
    {

        try {
            db.transaction(function (tx) {
                tx.executeSql('CREATE TABLE IF NOT EXISTS todo (todo_id INTEGER  PRIMARY KEY, name TEXT, done INTEGER, created_date INTEGER);')

                //clean datas, don't keep old todos, may be configuratble in settings
                //tx.executeSql('DELETE FROM todo where todo_id < (SELECT MAX(todo_id)-20 FROM todo)')


            })
        } catch (err) {
            console.warn("Error creating table in database: " + err)
        };
    }


    function buildModel()
    {
        itemModel.clear()
        db.transaction(function (tx) {
            var results = tx.executeSql('SELECT * FROM todo ORDER BY created_date DESC')
            for (var i = 0; i < results.rows.length; i++) {
                if (DEBUG_MODE) console.log(results.rows.item(i).name)
                var todo = {
                    id: results.rows.item(i).todo_id,
                    name: results.rows.item(i).name,
                    done: results.rows.item(i).done,
                    createdDate: results.rows.item(i).created_date,
                }
                itemModel.append(todo)
                if (DEBUG_MODE) console.log(JSON.stringify(todo))
            }
        })

    }

    function count(){
        var count = 0
        db.transaction(function (tx) {
            var result = tx.executeSql('SELECT count(*) as nb FROM todo')
             // The count is a row, not a field of the result: `result.nb` is
             // undefined (measured in both images, see
             // tools/debug/localstorage-capabilities-check.sh), which used to
             // hand NaN back to whoever called this.
             count = parseInt(result.rows.item(0).nb)
        })

        return count
    }


    function save(name)
    {
        var rowid = 0;
        db.transaction(function (tx) {
            tx.executeSql('INSERT INTO todo(name, done, created_date) VALUES(?, 0, strftime(\'%s\',\'now\'))', [name])
            // The rowid is asked for by name; see the same line in
            // rss/RssModel.qml for why reading `result.insertId` here is a
            // dependency on behaviour the WebSQL rule does not promise, and
            // what a wrong id would cost in silence.
            var result = tx.executeSql('SELECT last_insert_rowid() AS id')
            rowid = parseInt(result.rows.item(0).id)
        })
        var todo = {
            id: rowid,
            name: name,
            done: 0,
            createdDate: Date.now()
        }

        itemModel.insert(0, todo)
    }



    function update(index, name)
    {
        if (index < 0 || index >= itemModel.count)
            return false
        var value = String(name || "").trim()
        if (value.length === 0)
            return false
        var data = itemModel.get(index)
        var updated = false
        db.transaction(function (tx) {
            var result = tx.executeSql(
                        'update todo set name=? where todo_id = ?', [value, data.id])
            // A wrong row id stays silent (rowsAffected = 0), so only report
            // success after the row was really touched.
            updated = result.rowsAffected > 0
        })
        if (!updated)
            return false
        data.name = value
        return true
    }

    function done(index , done)
    {
        var data = itemModel.get(index)

        db.transaction(function (tx) {
            tx.executeSql('update todo set done=? where todo_id = ?', [done, data.id])
        })

        data.done = done

    }

    function remove(index)
    {
        var data = itemModel.get(index)
        db.transaction(function (tx) {
            if (DEBUG_MODE) console.log("delete rowid:" + data.id)
            tx.executeSql('delete from todo where todo_id = ?', [data.id])
        })

        itemModel.remove(index, 1)
    }



    Component.onCompleted:{
        dbInit()
        buildModel()
    }
}
