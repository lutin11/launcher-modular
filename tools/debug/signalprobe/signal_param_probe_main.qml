import QtQuick 2.12

// Sonde: que voit le gestionnaire d'un abonnement quand il lit un nom que le
// signal ne declare pas?
//
// Elle repond a une question mesuree, pas devinee. Dans qml/pages/Rss.qml, le
// gestionnaire de « responseDataUpdated(var response, var id) » lisait « data »,
// un nom que ni le signal ni le fichier ne declarent. Ce que « data » devient la
// est une regle de portee de Qt, et le projet a deja vu des intuitions sur Qt
// se tromper. Le rapport ci-dessous vient du moteur lui-meme, dans les deux
// images maintenues.
//
// Se lance par: sh tools/debug/signal-param-probe-check.sh
Item {
    id: racine
    width: 10
    height: 10

    // L'emetteur, avec le signal telel que dans CachedHttpRequest.qml, et sa
    // variante au parametre renomme: c'est la deuxieme forme que le correctif
    // peut adopter, et il faut savoir ce que le moteur en fait.
    Item {
        id: emetteur
        signal responseDataUpdated(var response, var id)
        signal requestRenamedUpdated(var response, var requestId)
    }

    // Ce que « data » n'est pas cense etre: un objet avec une cle url.
    property var objetAttendu: ({ "url": "http://exemple.org/flux.xml" })

    // Un nom que rien ne declare, dans un gestionnaire du signal a « id ».
    Connections {
        target: emetteur
        onResponseDataUpdated: {
            console.log("SONDE nom-fautif:data " + decrire(data))
        }
    }

    // Le nom tel que le signal le declare (« id »), forme la plus courte du
    // correctif. Le piege a verifier: « id » est aussi le nom reserve d'un
    // objet QML, donc rien ne dit que le gestionnaire voie le parametre.
    Connections {
        target: emetteur
        onResponseDataUpdated: {
            console.log("SONDE nom-declare:id " + decrire(id))
            console.log("SONDE id-est-emetteur:" + (id === emetteur)
                        + " id-est-racine:" + (id === racine))
        }
    }

    // Le nom renomme, forme la plus lisible du correctif.
    Connections {
        target: emetteur
        onRequestRenamedUpdated: {
            console.log("SONDE nom-declare:requestId " + decrire(requestId))
        }
    }

    // Ce que le deuxieme parametre doit rendre: la reponse, pas le contexte.
    Connections {
        target: emetteur
        onRequestRenamedUpdated: {
            console.log("SONDE parametre-reponse:"
                        + (response === "<rss/>" ? "reponse recue" : "PAS la reponse"))
        }
    }

    // Ce qu'un nom inconnu coute: une exception, ou rien? Toute la gravite du
    // defaut est la. Une ReferenceError aurait ete visible dans les journaux;
    // une resolution silencieuse ne l'est jamais.
    function decrire(valeur) {
        if (valeur === undefined)
            return "undefined"
        if (valeur === null)
            return "null"
        if (typeof valeur === "string")
            return "chaine \'" + valeur + "\'"
        if (typeof valeur !== "object")
            return typeof valeur + " " + valeur
        return "objet url=" + (valeur.url === undefined ? "absent" : "\'" + valeur.url + "\'")
               + (valeur.length !== undefined ? " length=" + valeur.length : "")
    }

    Component.onCompleted: {
        emetteur.responseDataUpdated("<rss/>", objetAttendu)
        emetteur.requestRenamedUpdated("<rss/>", objetAttendu)
        Qt.quit()
    }
}
