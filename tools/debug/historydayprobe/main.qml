import QtQuick 2.12
import Lomiri.History 0.1
import "TodayRules.js" as TodayRules
import "cases.js" as Cases

// Sonde des sections « appels » et « messages » de la page Aujourd'hui: est-ce
// que le filtre de jour, tel que l'ecrivent qml/widgets/Lastcall.qml et
// qml/widgets/Lastmessage.qml, ne rend bien que le jour choisi ?
//
// Pourquoi une sonde et pas seulement une lecture du code: la comparaison des
// horodatages se fait dans le daemon d'historique, sur des chaines. Ce que ces
// chaines veulent dire (heure locale, pas UTC), si la borne basse est incluse,
// si la minuit du lendemain est exclue, si remetre a jour les bornes relit
// vraiment le modele — rien de tout cela ne se voit dans le fichier.
//
// Le module Lomiri.History ne lit pas le fichier SQLite lui-meme: il parle au
// daemon (liblomirihistoryservice.so, /usr/libexec/lomiri-history-daemon sur
// 24.04, /usr/libexec/history-daemon sur 20.04). C'est donc le daemon qui
// repond, avec la base qu'il a ouverte, et la sonde doit tourner dans un
// container ou ce daemon vit (les containers de demo). See
// tools/debug/history-day-check.sh.
Item {
    id: sonde
    width: 100
    height: 100

    property int checks: 0
    property int failures: 0

    function check(nom, ok, detail) {
        checks++
        if (!ok)
            failures++
        console.log("CHECK", nom, ok ? "PASS" : "FAIL", detail || "")
    }

    // Les bornes que le widget presente au modele. Elles sont reaffectees a
    // chaque jour teste, comme la page le fait quand les fleches deplacent le
    // jour: la sonde prouve au passage qu'un modele deja lit se relit.
    property string borneBasse: ""
    property string borneHaute: ""

    function formater(value) {
        function deux(n) { return n < 10 ? "0" + n : "" + n }
        return value.getFullYear() + "-" + deux(value.getMonth() + 1)
                + "-" + deux(value.getDate()) + " " + deux(value.getHours())
                + ":" + deux(value.getMinutes()) + ":" + deux(value.getSeconds())
    }

    function cachets(model) {
        var out = []
        for (var i = 0; i < model.count; i++)
            out.push(formater(model.get(i).timestamp))
        out.sort()
        return out.join(",")
    }

    function toutDansLeJour(cachets_, jour) {
        var lignes = cachets_.length === 0 ? [] : cachets_.split(",")
        for (var i = 0; i < lignes.length; i++)
            if (lignes[i].indexOf(jour) !== 0)
                return false
        return true
    }

    HistoryEventModel {
        id: messages
        type: HistoryEventModel.EventTypeText
        filter: HistoryIntersectionFilter {
            filters: [
                HistoryFilter {
                    filterProperty: "timestamp"
                    filterValue: sonde.borneBasse
                    matchFlags: HistoryFilter.MatchGreaterOrEquals
                },
                HistoryFilter {
                    filterProperty: "timestamp"
                    filterValue: sonde.borneHaute
                    matchFlags: HistoryFilter.MatchLess
                }
            ]
        }
        sort: HistorySort { sortField: "timestamp"; sortOrder: HistorySort.DescendingOrder }
    }

    HistoryEventModel {
        id: appels
        type: HistoryEventModel.EventTypeVoice
        filter: HistoryIntersectionFilter {
            filters: [
                HistoryFilter {
                    filterProperty: "timestamp"
                    filterValue: sonde.borneBasse
                    matchFlags: HistoryFilter.MatchGreaterOrEquals
                },
                HistoryFilter {
                    filterProperty: "timestamp"
                    filterValue: sonde.borneHaute
                    matchFlags: HistoryFilter.MatchLess
                }
            ]
        }
        sort: HistorySort { sortField: "timestamp"; sortOrder: HistorySort.DescendingOrder }
    }

    // Le filtre vide des modeles de conversations des widgets d'accueil
    // (HistoryFilter {}). Sur le modele d'evenements il ne rend RIEN: mesure du
    // 30 decembre 2026 dans les deux containers, la ou un filtre avec une valeur
    // rend les lignes. C'est ce qui oblige les widgets a garder leur modele de
    // conversations non filtre quand la page ne reclame pas de jour.
    HistoryEventModel {
        id: messagesFiltreVide
        type: HistoryEventModel.EventTypeText
        filter: HistoryFilter {}
    }

    // Toutes les lignes du journal, et toutes les conversations: les widgets
    // melangent les deux (l'evenement donne le jour et le texte, la conversation
    // donne le contact). Si un evenement de jour ne se retrouvait plus dans le
    // modele de conversations, la ligne s'afficherait sans nom.
    HistoryEventModel {
        id: tousMessages
        type: HistoryEventModel.EventTypeText
        filter: HistoryIntersectionFilter {
            filters: [
                HistoryFilter {
                    filterProperty: "timestamp"
                    filterValue: "2000-01-01 00:00:00"
                    matchFlags: HistoryFilter.MatchGreaterOrEquals
                }
            ]
        }
    }

    HistoryThreadModel {
        id: conversationsMessages
        type: HistoryThreadModel.EventTypeText
        filter: HistoryFilter {}
    }

    // Les jours a verifier, avec ce que SQL y compte: les attendus viennent de
    // tools/debug/history-day-check.sh, pas d'une hypothese sur la fixture.
    readonly property var cas: Cases.cas()
    property int index: 0
    property int joursFiltres: 0

    function verifierJour() {
        var c = cas[index]
        var maintenant = new Date(c.maintenant[0], c.maintenant[1], c.maintenant[2],
                                  c.maintenant[3], c.maintenant[4], c.maintenant[5])
        var plage = TodayRules.historyDayRange(maintenant, c.decalage)

        check("jour-" + c.jour + "-bornes",
              plage.start === c.jour + " 00:00:00" && plage.end === c.lendemain + " 00:00:00",
              "debut=" + plage.start + " fin=" + plage.end + " attendu=" + c.jour
              + " 00:00:00 / " + c.lendemain + " 00:00:00")

        var cachetsMessages = cachets(messages)
        var cachetsAppels = cachets(appels)
        check("jour-" + c.jour + "-messages", messages.count === c.messages
              && toutDansLeJour(cachetsMessages, c.jour),
              "n=" + messages.count + " attendu=" + c.messages + " " + cachetsMessages)
        check("jour-" + c.jour + "-appels", appels.count === c.appels
              && toutDansLeJour(cachetsAppels, c.jour),
              "n=" + appels.count + " attendu=" + c.appels + " " + cachetsAppels)

        // Le controle qui dit que le filtre a vraiment filtre: au moins un jour
        // doit rendre moins que le total, sinon la sonde ne prouverait rien.
        if (messages.count + appels.count < c.total)
            joursFiltres++

        index++
        if (index < cas.length)
            presenterJour()
        else
            terminer()
    }

    function presenterJour() {
        var c = cas[index]
        var maintenant = new Date(c.maintenant[0], c.maintenant[1], c.maintenant[2],
                                  c.maintenant[3], c.maintenant[4], c.maintenant[5])
        var plage = TodayRules.historyDayRange(maintenant, c.decalage)
        borneBasse = plage.start
        borneHaute = plage.end
        temporisation.restart()
    }

    function terminer() {
        check("filtre-vide-sans-correspondance", messagesFiltreVide.count === 0,
              "n=" + messagesFiltreVide.count)
        check("le-filtre-a-filtre", joursFiltres > 0,
              "jours=" + joursFiltres + " sur " + cas.length)
        attendreJointure()
    }

    // Les modeles repondent quand le daemon veut bien: on attend qu'ils soient
    // la, sans quoi « aucun orphelin » serait rendu par un modele vide et ne
    // prouverait rien (la regle des autres sondes: un vert doit etre mesure).
    property int essaisJointure: 0

    function attendreJointure() {
        if (tousMessages.count > 0 && conversationsMessages.count > 0) {
            var ids = ({})
            for (var t = 0; t < conversationsMessages.count; t++)
                ids[String(conversationsMessages.get(t).threadId)] = true
            var orphelins = 0
            for (var e = 0; e < tousMessages.count; e++)
                if (ids[String(tousMessages.get(e).threadId)] !== true)
                    orphelins++
            check("rattachement-conversations", orphelins === 0,
                  "evenements=" + tousMessages.count
                  + " conversations=" + conversationsMessages.count
                  + " orphelins=" + orphelins)
            console.log("SUMMARY checks=" + checks + " failures=" + failures)
            Qt.quit()
            return
        }
        if (essaisJointure >= 15) {
            check("rattachement-conversations", false,
                  "les modeles n'ont pas repondu: evenements=" + tousMessages.count
                  + " conversations=" + conversationsMessages.count)
            console.log("SUMMARY checks=" + checks + " failures=" + failures)
            Qt.quit()
            return
        }
        essaisJointure++
        rappelJointure.restart()
    }

    Timer {
        id: rappelJointure
        interval: 400
        repeat: false
        onTriggered: sonde.attendreJointure()
    }

    Timer {
        id: temporisation
        interval: 900
        repeat: false
        onTriggered: sonde.verifierJour()
    }

    Component.onCompleted: {
        if (cas.length === 0) {
            console.log("CHECK aucun-jour FAIL la liste des jours est vide")
            console.log("SUMMARY checks=1 failures=1")
            Qt.quit()
            return
        }
        presenterJour()
    }
}
