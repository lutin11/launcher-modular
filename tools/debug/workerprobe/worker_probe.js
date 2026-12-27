// Ce que le fil d'un WorkerScript peut atteindre, et ce qu'il ne peut pas.
// Mesure, pas souvenir: chaque ligne du rapport vient de typeof ou du message
// d'erreur reel du moteur. Le 27 decembre 2026, identique sous Qt 5.12.8
// (ubuntu-sdk-20.04) et Qt 5.15.13 (ubuntu-touch-24.04-1.x):
//
//   Qt                             objet
//   Qt.createComponent             ABSENT   -> aucun module QML atteignable du
//                                             worker, U1db compris
//   XMLHttpRequest               fonction, et la requete va jusqu'au bout
//
// Le mot « absent » est la reponse a la question du cache des flux: le STORE
// (U1db) ne peut pas sortir du fil graphique; le TRANSPORT, si.

var rapport = {}

rapport["Qt"] = typeof Qt
rapport["Qt.createComponent"] = (typeof Qt === "object" && Qt)
        ? typeof Qt.createComponent : "Qt absent"
rapport["XMLHttpRequest"] = typeof XMLHttpRequest

// Le seul chemin par lequel un module QML pourrait etre atteint d'un worker:
// creer un composant depuis un fichier qui, lui, fait « import U1db ».
try {
    if (typeof Qt === "object" && Qt && Qt.createComponent) {
        var comp = Qt.createComponent("u1db_component.qml")
        // Composant.Null = 0, Ready = 1, Error = 2, Loading = 3
        if (comp.status === 1) {
            var objet = comp.createObject()
            rapport["U1db dans le worker"] = objet ? "instancie" : "createObject: null"
            if (objet)
                objet.destroy()
        } else {
            rapport["U1db dans le worker"] = "status " + comp.status
            rapport["U1db erreur"] = comp.errorString()
        }
    } else {
        rapport["U1db dans le worker"] = "inatteignable: Qt.createComponent absent"
    }
} catch (e) {
    rapport["U1db erreur"] = "exception: " + e
}

// La requete est declenchee sur message, et le rapport part avec son resultat:
// un rapport envoye avant la reponse n'aurait rien prouve.
WorkerScript.onMessage = function (message) {
    try {
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            rapport["xhr dans le worker"] = "statut " + xhr.status
                    + ", " + xhr.responseText.length + " octets recus"
            WorkerScript.sendMessage(rapport)
        }
        xhr.onerror = function () {
            rapport["xhr dans le worker"] = "onerror, statut " + xhr.status
            WorkerScript.sendMessage(rapport)
        }
        xhr.open("GET", message.url, true)
        xhr.send()
    } catch (e) {
        rapport["xhr dans le worker"] = "exception: " + e
        WorkerScript.sendMessage(rapport)
    }
}
