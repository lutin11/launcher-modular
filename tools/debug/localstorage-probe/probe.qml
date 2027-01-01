import QtQuick 2.12
import QtQuick.LocalStorage 2.0

// What QtQuick.LocalStorage hands back, measured instead of remembered.
//
// Why this exists: three of the four models that store user data read a value
// off an executeSql() result the way they read it off another one
// (`result.insertId` on a SELECT, `result.nb` on a SELECT count), and the
// consequence is a row the application believes it owns and cannot address
// again. CI does not run QML, and node cannot open a LocalStorage database:
// this probe is the only device that reaches that boundary. Run it with
// sh tools/debug/localstorage-capabilities-check.sh (both images).
//
// Each step records what it observed and nothing is concluded here: the numbers
// below come from the engine of the framework being tested, and they are not
// necessarily the same on the other one - which is the whole reason for running
// it twice.
Item {
    id: probe
    width: 10; height: 10

    property var lignes: []
    property var db: null

    // Le chemin d'ecriture des modeles passe par un ListModel: RssModel.update,
    // TodoModel.update et TodoModel.done font « data = itemModel.get(index) »
    // puis ecrivent dans data. Le modele voit-il la modification ? La reponse
    // est mesuree ci-dessous (etape 7), pas supposee.
    property ListModel modele: ListModel {
        ListElement {
            nom: "un"
            nb: 0
        }
    }

    function note(texte) {
        probe.lignes = probe.lignes.concat([texte])
    }

    // Une instruction isolee: ce qui casse ne doit pas cacher les mesures
    // suivantes, et une exception avalee ici serait exactement le defaut que
    // cette sonde cherche a documenter.
    function etape(nom, corps) {
        try {
            corps()
        } catch (e) {
            note(nom + " : EXCEPTION " + e)
        }
    }

    function run() {
        // La base est propre a la sonde: aucune donnee de l'application n'est
        // touchee, et un chemin deja utilise n'apporterait rien.
        etape("openDatabaseSync", function () {
            probe.db = LocalStorage.openDatabaseSync("localstorage-sonde", "1.0",
                                                     "sonde", 1000000)
            note("openDatabaseSync : " + (probe.db ? "objet" : "null"))
        })

        if (!probe.db) {
            rapport()
            return
        }

        etape("CREATE TABLE", function () {
            probe.db.transaction(function (tx) {
                tx.executeSql("DROP TABLE IF EXISTS sonde")
                tx.executeSql("CREATE TABLE sonde (id INTEGER PRIMARY KEY, nom TEXT)")
            })
            note("CREATE TABLE : ok")
        })

        // 1. Ce que renvoie un INSERT.
        var resultatInsertion = null
        etape("INSERT", function () {
            probe.db.transaction(function (tx) {
                resultatInsertion = tx.executeSql("INSERT INTO sonde(nom) VALUES(?)", ["premier"])
            })
            note("INSERT -> typeof insertId = " + typeof resultatInsertion.insertId
                 + ", insertId = " + resultatInsertion.insertId)
            note("INSERT -> typeof rowsAffected = " + typeof resultatInsertion.rowsAffected
                 + ", rowsAffected = " + resultatInsertion.rowsAffected)
            note("INSERT -> rows.length = " + resultatInsertion.rows.length)
        })

        // 2. Ce que renvoie « SELECT last_insert_rowid() » SANS alias: la forme
        // utilisee par RssModel.save et TodoModel.save.
        etape("SELECT last_insert_rowid() (sans alias)", function () {
            probe.db.transaction(function (tx) {
                var r = tx.executeSql("SELECT last_insert_rowid()")
                note("SELECT last_insert_rowid() -> insertId = " + r.insertId
                     + " (typeof " + typeof r.insertId + ")")
                note("SELECT last_insert_rowid() -> rows.length = " + r.rows.length)
                var ligne = r.rows.item(0)
                var cles = []
                for (var cle in ligne)
                    cles.push(cle + "=" + ligne[cle])
                note("SELECT last_insert_rowid() -> item(0) : " + cles.join(", "))
                note("SELECT last_insert_rowid() -> item(0).insertId = " + ligne.insertId)
            })
        })

        // 3. La meme avec un alias: la forme de NotesModel.save.
        etape("SELECT last_insert_rowid() AS id", function () {
            probe.db.transaction(function (tx) {
                var r = tx.executeSql("SELECT last_insert_rowid() AS id")
                note("AS id -> rows.length = " + r.rows.length
                     + ", item(0).id = " + r.rows.item(0).id
                     + ", insertId du resultat = " + r.insertId)
            })
        })

        // 4. Le count(*) des quatre modeles.
        etape("SELECT count(*) as nb", function () {
            probe.db.transaction(function (tx) {
                var r = tx.executeSql("SELECT count(*) as nb FROM sonde")
                note("count(*) -> result.nb = " + r.nb + " (typeof " + typeof r.nb + ")")
                note("count(*) -> rows.item(0).nb = " + r.rows.item(0).nb)
            })
        })

        // 5. L'adresse qu'un modele croit avoir: id = 0 (ou NaN) apres un save.
        //    C'est la mesure qui dit si « un flux ajoute ne peut pas etre
        //    supprime » est vrai, et avec quelle valeur.
        etape("UPDATE ... WHERE id = 0", function () {
            probe.db.transaction(function (tx) {
                var r = tx.executeSql("UPDATE sonde SET nom=? WHERE id=?", ["perdu", 0])
                note("UPDATE avec id 0 -> rowsAffected = " + r.rowsAffected
                     + " (0 = aucune ligne touchée)")
            })
        })

        etape("UPDATE ... WHERE id = NaN", function () {
            probe.db.transaction(function (tx) {
                var r = tx.executeSql("UPDATE sonde SET nom=? WHERE id=?", ["perdu", NaN])
                note("UPDATE avec NaN -> rowsAffected = " + r.rowsAffected)
            })
        })

        etape("DELETE ... WHERE id = 0", function () {
            probe.db.transaction(function (tx) {
                var r = tx.executeSql("DELETE FROM sonde WHERE id=?", [0])
                note("DELETE avec id 0 -> rowsAffected = " + r.rowsAffected)
            })
            probe.db.transaction(function (tx) {
                var r = tx.executeSql("SELECT count(*) as nb FROM sonde")
                note("apres ce DELETE -> nb = " + r.rows.item(0).nb
                     + " (1 = la ligne est toujours la)")
            })
        })

        // 6. Ce qui se passe quand le corps d'une transaction casse en plein
        //    vol (le cas de RssModel.update et TodoModel.update, qui nomment une
        //    variable inexistante): l'erreur remonte-t-elle a l'appelant, ce qui
        //    a ete ecrit avant est-il garde, et la fonction appelee voit-elle la
        //    suite de son propre code ? PlaylistManager depend de la reponse (il
        //    ecrit dans deux tables d'une seule transaction sans try/catch).
        var apresLaLecture = false
        etape("transaction qui casse apres une ecriture", function () {
            probe.db.transaction(function (tx) {
                tx.executeSql("INSERT INTO sonde(nom) VALUES(?)", ["garde-ou-perdu"])
                note("6a. insertion executee, avant la lecture fautive")
                note("6b. valeur lue : " + objetInexistant.id)
                apresLaLecture = true
            })
            note("6c. db.transaction a rendu la main sans lever")
        })
        note("6d. le code apres la lecture fautive a-t-il tourne ? "
             + (apresLaLecture ? "oui" : "non"))

        probe.db.transaction(function (tx) {
            var r = tx.executeSql("SELECT nom FROM sonde WHERE id=2")
            note("6e. apres la transaction qui casse, nb de lignes id=2 = " + r.rows.length
                 + " (0 = retour arriere, 1 = la premiere ecriture a survecu)")
        })

        // 7. Le chemin d'ecriture des modeles: RssModel.update, TodoModel.update
        //    et TodoModel.done font « data = itemModel.get(index) » puis ecrivent
        //    dans data. Le modele voit-il la modification ? Si non, l'ecran
        //    garde une valeur que la base ne contient plus (ou l'inverse), et
        //    seul un rechargement de la page le montre.
        etape("ListModel.get puis ecriture dans l'objet rendu", function () {
            var data = probe.modele.get(0)
            data.nb = 42
            note("7a. apres ecriture dans l'objet rendu par get(0) : "
                 + "modele.get(0).nb = " + probe.modele.get(0).nb
                 + " (42 = la modification est remontee, 0 = elle est perdue)")
            probe.modele.setProperty(0, "nb", 7)
            note("7b. apres setProperty(0, nb, 7) : modele.get(0).nb = "
                 + probe.modele.get(0).nb + " (temoin: la voie qui marche, 7 = attendu)")
        })

        // 8. Le chemin complet d'un modele, avant et apres: inserer, retenir
        //    l'identifiant, puis adresser la ligne. Les deux formes sont mesurees
        //    parce que la premiere est celle du code actuel (RssModel.save,
        //    TodoModel.save) et que la seconde est celle qui va etre ecrite.
        //    8c est la raison de ce changement: ce qui se passerait si Qt se
        //    conformait a la specification WebSQL (insertId = 0 pour une
        //    instruction qui n'insere pas).
        etape("8a. forme actuelle: parseInt(result.insertId) sur un SELECT", function () {
            probe.db.transaction(function (tx) {
                tx.executeSql("INSERT INTO sonde(nom) VALUES(?)", ["forme-actuelle"])
                var r = tx.executeSql("SELECT last_insert_rowid()")
                var id = parseInt(r.insertId)
                var u = tx.executeSql("UPDATE sonde SET nom=? WHERE id=?", ["adresse", id])
                note("8a. identifiant retenu = " + id + ", UPDATE rowsAffected = "
                     + u.rowsAffected + " (1 = la ligne est bien adressable)")
            })
        })

        etape("8b. forme explicite: SELECT last_insert_rowid() AS id", function () {
            probe.db.transaction(function (tx) {
                tx.executeSql("INSERT INTO sonde(nom) VALUES(?)", ["forme-explicite"])
                var r = tx.executeSql("SELECT last_insert_rowid() AS id")
                var id = r.rows.item(0).id
                var u = tx.executeSql("UPDATE sonde SET nom=? WHERE id=?", ["adresse", id])
                note("8b. identifiant retenu = " + id + ", UPDATE rowsAffected = "
                     + u.rowsAffected + " (1 = la ligne est bien adressable)")
            })
        })

        etape("8c. consequence d'un identifiant faux (le cas 0)", function () {
            probe.db.transaction(function (tx) {
                var u = tx.executeSql("UPDATE sonde SET nom=? WHERE id=?", ["perdu", 0])
                var d = tx.executeSql("DELETE FROM sonde WHERE id=?", [0])
                var c = tx.executeSql("SELECT count(*) as nb FROM sonde")
                note("8c. UPDATE rowsAffected = " + u.rowsAffected + ", DELETE rowsAffected = "
                     + d.rowsAffected + ", lignes restantes = " + c.rows.item(0).nb
                     + " -> aucune erreur, et la ligne survit: un identifiant faux ne dit rien")
            })
        })

        rapport()
    }

    function rapport() {
        console.log("===== LOCALSTORAGE SONDE =====")
        // Rattache le rapport a la version du moteur qui l'a produit: les faits
        // ci-dessous ne sont pas necessairement les memes d'une cible a l'autre.
        console.log("   moteur : coreVersion = "
                    + (typeof Qt.coreVersion === "undefined" ? "absent" : Qt.coreVersion))
        for (var i = 0; i < probe.lignes.length; i++)
            console.log("   " + probe.lignes[i])
        console.log("===== FIN =====")
        Qt.quit()
    }

    Component.onCompleted: run()
}
