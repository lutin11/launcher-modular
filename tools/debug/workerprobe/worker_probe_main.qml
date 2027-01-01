import QtQuick 2.12

// Sonde des capacites d'un WorkerScript. Se lance par
// sh tools/debug/worker-capabilities-check.sh (les deux images, avec les
// imports du systeme resolus).
//
// Deux temoins d'abord, sur le fil principal: si l'un echoue la, c'est la
// cible ou le module qui est en cause, pas le worker, et le rapport du worker
// ne veut plus rien dire.
Item {
    id: racine
    width: 10; height: 10

    property string cible: "file:///work/u1db_component.qml"

    WorkerScript {
        id: sonde
        source: "worker_probe.js"
        onMessage: {
            var r = messageObject
            var cle
            console.log("---- dans le worker ----")
            for (cle in r)
                console.log("   " + cle + " : " + r[cle])
            Qt.quit()
        }
    }

    function temoinPrincipal() {
        var comp = Qt.createComponent("u1db_component.qml")
        console.log("---- temoins, fil principal ----")
        console.log("   U1db : status " + comp.status
                    + (comp.status === 2 ? " erreur=" + comp.errorString() : ""))
        if (comp.status === 1) {
            var objet = comp.createObject()
            console.log("   U1db : " + (objet ? "instancie" : "createObject: null"))
            if (objet)
                objet.destroy()
        }

        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            console.log("   XMLHttpRequest : statut " + xhr.status
                        + ", " + xhr.responseText.length + " octets recus")
            sonde.sendMessage({ url: racine.cible })
        }
        xhr.open("GET", racine.cible, true)
        xhr.send()
    }

    Component.onCompleted: temoinPrincipal()
}
