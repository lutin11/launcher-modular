# Spécifications — Rafraîchissement périodique des données à distance

Statut : **validées par l'utilisateur le 26 décembre 2026** (réponses notées au fil du texte).
Périmètre : **tout ce qui demande une synchronisation** avec un serveur.

## 1. Le problème

Pour afficher son contenu, le lanceur interroge des serveurs : agenda et
dossiers Nextcloud, flux d'actualités, guide TV. Ces interrogations partaient
**à chaque fois que l'on posait l'écran sur une page**. Or :

- une page d'agenda demande huit mois d'événements, par compte configuré ;
- passer de page en page est un geste que l'on fait vingt fois par jour ;
- le résultat affiché ne change pas entre deux visites rapprochées.

Le geste le plus banal de l'application déclenchait donc le travail le plus
lourd, sans bénéfice visible, sur batterie et parfois sur données mobiles.

## 2. Ce que fait la fonctionnalité

### 2.1 Naviguer ne synchronise rien

Arriver sur une page affiche **la dernière copie connue**, immédiatement.
Quitter et revenir sur une page ne lance aucune interrogation du serveur. Le
passage de page à page ne doit jamais attendre le réseau, quel que soit l'état
de la connexion.

Une page visitée **pour la première fois** (page que l'on vient d'ajouter, ou
première utilisation) n'a pas de copie : elle se synchronise une fois, puis
suit la règle ci-dessous.

### 2.2 Une mise à jour automatique, espacée d'une heure par défaut

Chaque source à distance est mise à jour au plus souvent **toutes les heures**.
Le lanceur le fait sans qu'on lui demande, y compris si la page n'est pas à
l'écran.

Le délai est **choisible dans les réglages de la page d'accueil** :

| Choix | Comportement |
|---|---|
| 15 minutes | mise à jour au moins toutes les 15 minutes |
| 30 minutes | idem |
| **1 heure** *(défaut)* | idem |
| 3 heures / 6 heures | idem |
| Jamais | aucune mise à jour automatique ; seul le geste de l'utilisateur synchronise |

Le réglage est **unique pour toutes les sources à distance** : un seul endroit
où l'on explique à l'application à quelle fréquence la tenir informée.

**Conséquence acceptée par l'utilisateur (choix « a » du 26/12/2026)** : le
réglage propre aux flux d'actualités — l'interrupteur « Actualiser
automatiquement » et le choix d'une période de 5 à 60 minutes, dans les réglages
de cette page — est **retiré**. Il n'existe plus deux endroits où régler la
même chose. Les personnes qui mettaient leurs actualités à jour toutes les
5 minutes règlent la période globale sur 15 minutes.

### 2.3 Une mise à jour immédiate quand on la demande

Le bouton de rechargement d'une page, et les gestes qui modifient une donnée
(ajouter, modifier, supprimer un événement ; changer un flux ; changer un
compte ou un dossier) déclenchent **toujours** une mise à jour sur-le-champ,
sans attendre l'échéance et sans se soucier du réglage. Un utilisateur qui
demande quelque chose doit le voir aboutir.

### 2.4 Les mises à jour ne partent pas toutes en même temps

Quand plusieurs sources sont en retard, elles sont mises à jour **l'une après
l'autre, espacées**, et jamais en rafale : une interrogation par fenêtre, puis
la suivante un peu plus tard. Un lanceur qui démarre après deux jours hors
ligne ne doit pas envoyer cinq requêtes lourdes simultanément ni geler l'écran.

### 2.5 Après un échec : on le dit, puis on attend

Si une mise à jour échoue (pas de réseau, serveur injoignable, mot de passe
refusé) :

- la page **affiche le message** — ce qui n'a pas marché, et depuis quand la
  dernière copie date ;
- la copie précédente reste affichée, la page n'est jamais vidée par un échec ;
- le lanceur **retente à l'échéance suivante**, pas à chaque fois que l'on
  passe sur la page ;
- un appui sur le bouton de rechargement tente immédiatement, même après un
  échec.

Un échec ne compte donc pas comme une mise à jour réussie, mais il ne provoque
pas non plus de nouvelle tentative avant l'échéance : c'est ce qui évite de
rejouer une requête perdante à chaque changement de page.

### 2.6 Redémarrer l'application doit être rapide

La dernière copie de chaque source est **conservée** avec l'heure de sa
réussite, et rechargée au démarrage : les pages s'affichent avec leur contenu
avant toute interrogation du réseau. Si l'heure n'est pas écoulée au démarrage,
aucune mise à jour automatique n'est lancée.

## 3. Ce que la fonctionnalité ne change pas

- Les contenus **locaux** (liste des applications, horloge, musique, photos et
  vidéos de l'appareil, contacts, liste de tâches) gardent leur comportement :
  ils ne viennent d'aucun serveur.
- Les **notes** se synchronisent comme aujourd'hui : **uniquement quand on le
  demande**. Leur ajouter une mise à jour automatique aurait été envoyer des
  données que personne n'a demandées.
- Les aperçus TV (Kodi, TvHeadend) gardent leur rafraîchissement en continu :
  une image d'il y a une heure ne montrerait plus l'état de l'appareil.
- L'apparence des pages, la navigation, les gestes ne changent pas.
- Aucun contenu nouveau n'est ajouté, aucune donnée nouvelle n'est envoyée à un
  serveur : ce sont les mêmes interrogations, moins souvent.

## 3.1 Ce que la fonctionnalité change en passant

| Contenu | Aujourd'hui | Après |
|---|---|---|
| Agenda Nextcloud | à chaque arrivée sur la page | à l'échéance, ou sur demande |
| Dossiers Nextcloud | à chaque arrivée sur la page | à l'échéance, ou sur demande |
| Flux d'actualités | à chaque arrivée + minuteure de 15 minutes | à l'échéance, ou sur demande |
| **Météo du widget** | **toutes les 20 minutes, même quand on ne la regarde pas** | **à l'échéance** |
| **Guide TV** | **liste des chaînes re-téléchargée à chaque ouverture, programme gardé 6 heures** | **à l'échéance** |

Deux réglages existants deviennent sans objet et sont retirés : l'interrupteur
« Actualiser automatiquement » et la période de 5 à 60 minutes de la page des
flux.

## 4. À qui cela s'adresse

Aux personnes qui utilisent le lanceur comme écran d'accueil : elles ouvrent
beaucoup, attendent une réponse immédiate au toucher, et veulent que l'agenda
soit juste sans avoir à y penser.

## 5. Ce qui sera vérifié

1. Poser l'écran cinq fois de suite sur la page d'agenda : aucune interrogation
   du serveur après la première.
2. Le bouton de rechargement de chaque page concernée synchronise
   immédiatement, y compris juste après un échec.
3. Période réglée à 15 minutes : la mise à jour a lieu sans intervention.
4. Mode « Jamais » : plus aucune requête tant que l'on n'appuie pas sur
   rechargement.
5. Avion (hors ligne) puis réveil : message d'échec visible, copie précédente
   conservée, pas de rafale de requêtes, pas de gel du passage de page.
6. Redémarrage avec l'heure non écoulée : contenu affiché tout de suite, aucune
   requête.
7. Redémarrage après un long arrêt : les sources se mettent à jour une par
   une, espacées, l'écran reste maniable pendant ce temps.
8. Un geste qui modifie une donnée (événement ajouté, modifié, supprimé) est
   visible tout de suite.

## 6. Limites assumées

- Entre deux mises à jour, une donnée venue d'ailleurs (un rendez-vous ajouté
  sur un autre téléphone) n'apparaît qu'à la mise à jour suivante, ou quand on
  appuie sur rechargement. C'est le prix du calme réseau, et il est réglable.
- L'heure écoulée est mesurée avec l'horloge de l'appareil ; un appareil dont
  l'heure change peut donc avancer ou retarder la prochaine tentative.
- Le contenu déjà en mémoire d'une page vivante reste affiché tel quel : la
  période règle les interrogations du serveur, pas le rafraîchissement de
  l'écran.
