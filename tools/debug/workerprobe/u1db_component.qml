import QtQuick 2.12
import U1db 1.0 as U1db

// Un module QML (U1db) instanciable: temoin au fil principal, cible au fil du
// worker. Ce fichier ne contient volontairement aucune decision: s'il charge
// ici et pas la, c'est le contexte qui parle, pas le fichier.
QtObject {
    property string marque: "u1db_component"
    property U1db.Database base: U1db.Database {
        path: "/tmp/sonde-worker-u1db"
    }
}
