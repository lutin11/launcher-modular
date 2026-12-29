# Spécifications — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · **Chantier d'origine** :
`refacto-qualite`, décision **D3.4 acceptée le 27 décembre** (§11.3 du design de
ce chantier) · **Statut** : documentation ouverte, **aucune ligne de code écrite**.

Ce fichier dit **ce que la page fait pour l'utilisateur**. Aucun choix
technique n'y figure : ils sont dans `design-page-aujourdhui.md`.

## 1. Le besoin

Le lanceur sait déjà beaucoup de choses sur la journée de l'utilisateur : ce
qu'il a à faire (agenda), le temps qu'il fait, qui l'a appelé, ce qu'il a reçu,
les applications qu'il ouvre tous les jours. Aujourd'hui, ce savoir est
**réparti** : l'agenda vit dans une page Nextcloud ou dans un widget de l'accueil,
la météo dans un widget de l'accueil, les appels et les messages dans deux
widgets distincts. Pour « savoir ce que j'ai aujourd'hui », l'utilisateur ouvre
trois ou quatre endroits.

La page « Aujourd'hui » réunit ces informations **au même endroit, dans le
ordre où l'utilisateur les lit**, sans qu'aucune d'elles ait à être re-demandée
à un serveur.

## 2. Ce que la page montre

Une seule page du lanceur, dans l'ordre choisi par l'utilisateur (voir §4),
composée de sections :

| Section | Contenu attendu | Ce qu'elle ne contient pas |
|---|---|---|
| **Agenda du jour** | les rendez-vous du jour, à l'heure locale, **mélangés et triés** quelle que soit leur origine : agendas du téléphone et agendas Nextcloud. Un rendez-vous déjà passé reste visible, en aspect atténué : « ce que j'ai fait » fait partie de « aujourd'hui ». | les jours suivants, sauf si l'utilisateur a réglé une fenêtre plus large ; les anniversaires et les jours fériés masqués dans les réglages des agendas |
| **Météo du jour** | la température actuelle et **le déroulé de la journée par créneaux de trois heures** (huit créneaux), avec l'heure de chaque créneau | l'heure par heure au sens strict (24 points) : la donnée disponible ne le permet pas, et l'exiger imposerait à tous de ressaisir une clé API (voir §7) |
| **Derniers appels** | les deux ou trois derniers appels, dans le même format que le widget existant | un historique complet, une interface d'appel |
| **Derniers messages** | les deux ou trois derniers messages reçus, même format que le widget existant | la lecture ou la réponse : la page **ouvre** l'application concernée |
| **Favoris** | les applications favorites de l'utilisateur, dans l'ordre qu'il a choisi | les suggestions : la page ne choisit pas à la place de l'utilisateur |

## 3. Comportements attendus (critères d'acceptation)

1. **La page s'ouvre sans attendre le réseau.** Elle affiche immédiatement ce
   qu'elle sait déjà (la copie de la dernière réponse, les favoris, les appels
   et messages locaux), puis complète ce qui arrive. Aucun écran blanc, aucune
   roue qui tourne pendant des secondes.
2. **Une section sans origine n'est pas une section en erreur.** Pas de compte
   Nextcloud configuré → la section agenda ne demande rien et, si le téléphone
   a des agendas, elle montre ceux-là. Aucune origine d'agenda (ni téléphone, ni
   Nextcloud) → la section explique ce qui manque et comment l'obtenir, en une
   phrase, avec un accès direct au réglage concerné.
3. **Une section en retard le dit.** Les données dont l'âge dépasse ce que le
   lanceur accepte d'afficher comme « aujourd'hui » sont marquées comme
   anciennes (« copie de 14:05 »), jamais présentées comme la situation
   présente. Un échec de rafraîchissement est visible dans la section
   concernée, pas seulement dans un journal.
4. **Un geste suffit pour la suite.** Toucher un rendez-vous ouvre la page
   agenda, toucher un message ouvre la conversation, toucher un favori lance
   l'application. La page ne duplique aucune fonction d'une autre page.
5. **Rien n'est écrit par la page.** Elle ne crée ni rendez-vous, ni note, ni
   préférence d'une autre page. Elle lit.
6. **Le glissement vers les pages voisines reste fluide.** La page ne se charge
   que si elle est à portée d'un geste, et la quitter ne casse ni la musique en
   cours, ni la page voisine.
7. **Traduction.** Tout ce qui est visible passe par la traduction ; les noms de
   modules ou de serveurs ne sont pas traduits (convention du projet).

## 4. Réglages de la page

La page a ses propres réglages, accessibles par la roue dentée de son en-tête,
comme les autres pages :

| Réglage | Comportement |
|---|---|
| **Sections affichées** | chaque section (agenda, météo, appels, messages, favoris) est **indépendamment visible ou masquée**. Masquer une section ne supprime aucun réglage d'origine : les agendas cochés, la ville météo et les favoris restent ce qu'ils sont pour les autres pages et widgets |
| **Agendas affichés** | la liste des agendas **du téléphone** (ce que contient le réglage commun `selectedCalendarIds`, celui du widget Agenda de l'accueil : la sélection est partagée, pas dupliquée) et la liste des **agendas Nextcloud** configurés dans la page Calendrier Nextcloud. Une case par agenda, avec le nom de son origine. Rien ici crée de compte : la page renvoie aux réglages de la page Calendrier Nextcloud pour en ajouter |
| **Fenêtre de l'agenda** | le nombre de jours couverts, par défaut le jour courant ; les mêmes bornes que le widget Agenda (mêmes réglages, même effet) |
| **Ordre des sections** | l'ordre de lecture, si l'assemblage des sections le permet sans surprendre (à trancher au design : sinon l'ordre est fixe, et ce réglage n'existe pas) |

## 5. Qui l'utilise, et avec quoi

- **Profil nu** (aucun compte) : la page sert la météo si une ville est réglée,
  les appels, les messages et les favoris. C'est déjà une page utile.
- **Profil Nextcloud** : l'agenda s'ajoute, avec les agendas cochés.
- **Téléphone sans fournisseur d'agenda** (cas mesuré sur les images de
  compilation : le module QML existe mais le fournisseur système peut manquer) :
  la section agenda n'utilise que Nextcloud et le dit si rien n'est possible.
- **Cibles** : 24.04 et 20.04, téléphone et bureau. Ce qui n'est pas disponible
  sur une cible est **retiré de la composition** de la page, pas caché après
  coup (règle du projet).

## 6. Hors sujet pour cette version

- créer ou modifier un rendez-vous ;
- l'agenda hebdomadaire ou mensuel (la page Calendrier le fait déjà) ;
- les notifications, le badge d'appels manqués, les alarmes ;
- la météo sur plusieurs jours (le widget Météo a sa propre échelle de jours) ;
- choisir **quelle** application favorite apparaît (géré par l'accueil) ;
- toute donnée nouvelle : la page n'introduit **aucun** accès qui n'existe déjà
  dans le lanceur.

## 7. Contrainte héritée de la décision D3.4 (rappel, non négociable ici)

« Heure par heure » au sens strict (24 points) **n'est pas possible** avec la
clé OpenWeatherMap dont disposent les utilisateurs actuels : il faudrait un
autre point d'entrée, une souscription distincte et une **ressaisie de clé pour
tous les comptes existants**. La voie retenue est donc **huit créneaux de trois
heures du jour courant**, obtenus depuis la réponse déjà téléchargée aujourd'hui
par le widget Météo. La page n'ajoute donc **aucune** requête réseau pour la
météo.

## 8. Questions ouvertes

| # | Question | Pourquoi elle change le résultat |
|---|---|---|
| Q1 | L'ordre des sections est-il réglable par l'utilisateur, ou fixé par la page ? | Un réglage d'ordre suppose un conteneur de sections reordered, ce qui n'est pas la même architecture que quatre sections empilées |
| Q2 | Une section masquée doit-elle quand même se rafraîchir (pour être prête si on la rouvre) ? | C'est ce qui décide si la page peut réveiller le moteur de rafraîchissement pour des données qu'elle ne montre pas |
| Q3 | Qu'affiche la page quand la journée est vide (aucun rendez-vous, appels et messages masqués) ? | « Journée libre » est une affirmation ; « rien à afficher, voici ce que tu peux activer » en est une autre |
