import QtQuick 2.12

// Sonde: ce que le moteur de synchronisation decide quand une cle lui arrive
// vide, et ce que rendent ses trois fabricants de cles.
//
// Pourquoi une sonde. La regle du 28 decembre (decision D11) est qu'une page sans
// uid n'a PAS de cle: les fabricants rendent une chaine vide et register(),
// unregister() et now() refusent une cle vide. Deux choses se verifient ici et
// aucune ne se lit dans le code:
//
//   1. que la chaine vide ne cree AUCUN etat dans le moteur — ni abonnement, ni
//      entree dans "keys", ni file. C'est ce qui reste de la cle plate
//      « tvheadend: » mesuree sur l'appareil: une page sans uid qui s'inscrivait
//      sous un nom partageable, reveillee pour la donnee d'une autre;
//   2. que la refusee est DITE. Un refus muet ferait perdre une demande de
//      l'utilisateur, donc desynchroniserait la page — c'est exactement ce que la
//      consigne du mainteneur interdit. Les deux logs ne sont pas gardes par
//      DEBUG_MODE: la cible « arbre », lancee sans la propriete de contexte, le
//      prouve d'elle-meme (elles y passent).
//
// Ce que la cible mutante ajoute: DEBUG_MODE remplace par false, ce qui rend le
// chemin d'une souscription valide atteignable (sans cela, « if (DEBUG_MODE) »
// leve une ReferenceError au milieu de register() — un fait deja mesure, voir
// tools/debug/rss-model-guard-check.sh pour la meme raison). La cible mutante
// prouve donc que la garde n'a pas casse ce qui marchait: inscription d'une cle
// valide, passage du drapeau "forced", horodatage de la reponse.
//
// Chaque appel est seul dans son try: une exception qui remonte emporte le reste
// du rapport, et « rien ne vient » n'est pas un diagnostic.
//
// Se lance par: sh tools/debug/datasync-key-check.sh
Item {
    id: racine
    width: 10
    height: 10

    // La copie de qml/helpers/DataSync.qml posee par le script, a cote de ce
    // fichier. Elle est chargee telle quelle: ce que la sonde juge est le fichier
    // que le build livre, pas une reecriture.
    Engine {
        id: moteur
        settings: null
    }

    // Un proprietaire quelconque: le moteur compare des objets entre eux, il n'en
    // attend rien d'autre.
    QtObject {
        id: proprietaire
    }

    property var appelee: []

    // Reproduit l'ordre de mise a jour d'une page quand Main.qml injecte son
    // uid: a l'interieur de onPageUidChanged, la liaison readonly syncKey lit
    // encore l'ancienne valeur vide (mesure), alors qu'une fonction qui relit
    // pageUid rend deja la cle. Les pages appellent currentSyncKey() dans
    // subscribe() pour cette raison.
    property string pageUid: ""
    readonly property string syncKey: currentSyncKey()
    property string handlerSyncKey: ""
    property string handlerCurrentKey: ""
    function currentSyncKey() {
        return pageUid ? "tvheadend:" + pageUid : ""
    }
    onPageUidChanged: {
        handlerSyncKey = syncKey
        handlerCurrentKey = currentSyncKey()
    }

    // Une propriete « var » contenant une fermeture, et non une fonction declaree:
    // la premiere sonde passait « moteur.refreshStub » (fonction declaree sur
    // l'objet) et le moteur la traitait comme absente — register() sortait sur
    // « !refresh », et le rapport ne disait que « les cles ne viennent pas »,
    // masquant le vrai probleme. Un « typeof » rendu rend ce mode d'echec
    // impossible a confondre avec une decision du moteur.
    property var refreshStub: function (finir, forced) {
        appelee.push(forced === true ? "force" : "auto")
        finir(true, "")
    }

    function rendre(nom, valeur) {
        console.log("SONDE " + nom + ":" + valeur)
    }

    // Un appel, sa ligne, et rien d'autre. Une levee est rendue sous son nom.
    function sonde(nom, fonction) {
        try {
            rendre(nom, fonction())
        } catch (exception) {
            rendre(nom, "LEVEE " + exception)
        }
    }

    Component.onCompleted: {
        // Le harnais d'abord: si le gestionnaire passe pour absent, le moteur ne
        // decide rien et le rapport entier est a jeter.
        sonde("stub-appelable", function () {
            return typeof racine.refreshStub
        })

        // 1. Les trois fabricants, uid present puis absent.
        sonde("cle-dossiers-uid", function () {
            return moteur.foldersKey("abc")
        })
        sonde("cle-dossiers-vide", function () {
            return "'" + moteur.foldersKey("") + "'"
        })
        sonde("cle-guide-uid", function () {
            return moteur.tvGuideKey("abc")
        })
        sonde("cle-guide-vide", function () {
            return "'" + moteur.tvGuideKey("") + "'"
        })
        sonde("cle-tete-uid", function () {
            return moteur.tvHeadendKey("abc")
        })
        sonde("cle-tete-vide", function () {
            return "'" + moteur.tvHeadendKey("") + "'"
        })
        // null et undefined sont des absents eux aussi: une page lit parfois
        // pageUid avant qu'on le lui pose, et "undefined" ne doit pas devenir un
        // nom de cle.
        sonde("cle-guide-indefini", function () {
            return "'" + moteur.tvGuideKey(undefined) + "'"
        })

        // 2. Une cle vide ne doit rien ecrire nulle part dans le moteur.
        sonde("register-vide-cles", function () {
            moteur.register("", proprietaire, racine.refreshStub, 0)
            return moteur.keys.length
        })
        sonde("register-vide-abonnes", function () {
            var liste = moteur.subscribers[""]
            return liste === undefined ? "absent" : liste.length
        })
        sonde("now-vide-busy", function () {
            moteur.now("")
            return moteur.busy
        })
        sonde("now-vide-running", function () {
            return "'" + moteur.running + "'"
        })
        sonde("now-vide-file", function () {
            return moteur.queued.length
        })
        sonde("unregister-vide-cles", function () {
            moteur.unregister("", proprietaire)
            return moteur.keys.length
        })
        // Lire l'etat d'une cle vide ne doit pas non plus lever: les pages le
        // font sans condition (activity(syncKey) dans NextcloudFolders.qml).
        sonde("age-vide", function () {
            return moteur.age("")
        })
        sonde("activite-vide", function () {
            return moteur.activity("")
        })
        sonde("erreur-vide", function () {
            return "'" + moteur.error("") + "'"
        })

        // 3. Une cle valide traverse toujours le moteur de bout en bout.
        sonde("register-valide-cles", function () {
            moteur.register("tvguide:abc", proprietaire, racine.refreshStub, 0)
            return moteur.keys.length
        })
        sonde("cle-plate-absente", function () {
            return moteur.keys.indexOf("tvguide:") === -1 ? "oui" : "non"
        })
        sonde("now-valide", function () {
            moteur.now("tvguide:abc")
            return racine.appelee.join(",")
        })
        sonde("reponse-horodatee", function () {
            var entree = moteur.state["tvguide:abc"]
            if (!entree)
                return "aucune entree"
            return entree.success > 0 ? "horodate" : "success=" + entree.success
        })
        sonde("reponse-erreur", function () {
            return "'" + moteur.error("tvguide:abc") + "'"
        })
        sonde("desabonnement", function () {
            moteur.unregister("tvguide:abc", proprietaire)
            return moteur.keys.length
        })

        // 4. Ordre de la liaison syncKey dans onPageUidChanged.
        pageUid = "abc"
        sonde("handler-syncKey-vide", function () {
            return handlerSyncKey.length === 0
        })
        sonde("handler-key-fraiche", function () {
            return handlerCurrentKey
        })
        sonde("binding-apres", function () {
            return syncKey
        })

        Qt.quit()
    }
}
