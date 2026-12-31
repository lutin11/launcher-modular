# Spécifications — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · **Chantier d'origine** :
`refacto-qualite`, décision **D3.4 acceptée le 27 décembre** (§11.3 du design de
ce chantier) · **Statut** : documentation ouverte ; le lot **M1** (source météo
partagée) est écrit, la page elle-même reste à écrire.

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
| **Agenda du jour** | les rendez-vous du **jour affiché**, à l'heure locale, **mélangés et triés** quelle que soit leur origine : agendas du téléphone et agendas Nextcloud. **Un même rendez-vous présent dans deux calendriers (même heure de début, même nom) n'apparaît qu'une fois.** L'origine d'un rendez-vous (téléphone ou Nextcloud) **n'est pas indiquée** dans la liste. Un rendez-vous déjà passé reste visible, en aspect atténué : « ce que j'ai fait » fait partie de « aujourd'hui ». | les jours suivants : plus de fenêtre réglable depuis le 30 décembre 2026 (§3.15) ; les anniversaires et les jours fériés masqués dans les réglages des agendas |
| **Météo du jour** | la température actuelle et **le déroulé de la journée par créneaux de trois heures** (huit créneaux). Chaque créneau se lit **le dessin d'abord** (les mêmes fichiers que le widget Météo), **l'heure sous le dessin, la température sous l'heure** (disposition demandée par le mainteneur le 29 décembre) ; le créneau que la journée est en train de vivre est **nommé « Maintenant »** au lieu d'être numéroté — **seulement quand le jour affiché est celui de l'horloge** (§3.15) | l'heure par heure au sens strict (24 points) : la donnée disponible ne le permet pas, et l'exiger imposerait à tous de ressaisir une clé API (voir §7) |
| **Alarmes du jour affiché** | les alarmes de l'horloge du téléphone **qui sonnent le jour affiché** : l'heure de sonnerie et le nom que l'utilisateur lui a donné, **dans l'ordre des heures de la journée** (le service, lui, répond dans l'ordre où les alarmes ont été posées — mesure du 30 décembre 2026). Une alarme **désactivée n'est pas listée** (elle ne sonnera pas) ; une alarme ponctuelle n'apparaît que le jour qu'elle porte ; une alarme répétée apparaît les jours qu'elle nomme. Le contenu d'une ligne ne dépend d'aucun réglage d'origine : ce que l'horloge du téléphone contient, rien de plus (ajout du 30 décembre 2026) | créer, modifier, supprimer une alarme, ni même les afficher désactivées : la page **lit** |
| **Appels du jour affiché** | les appels **du jour affiché** dans le même format que le widget de l'accueil ; sur l'accueil, le widget reste l'historique récent (§3.15) | un historique complet, une interface d'appel |
| **Messages du jour affiché** | les messages **du jour affiché**, même format que le widget de l'accueil ; sur l'accueil, le widget reste l'historique récent (§3.15) | la lecture ou la réponse : la page **ouvre** l'application concernée |

**Les favoris ne font plus partie de la page** (décision du mainteneur,
29 décembre, après le premier lancement sur l'appareil) : l'accueil est déjà la
grille de ces raccourcis, et une section du résumé du jour dont le seul rôle est
de lancer une application ne dit rien du jour. La section avait été prévue ici et
codée au lot M3 ; elle est retirée, sans migration — un ordre de sections
enregistré par une version antérieure perd simplement ce nom.

## 3. Comportements attendus (critères d'acceptation)

1. **La page s'ouvre sans attendre le réseau.** Elle affiche immédiatement ce
   qu'elle sait déjà (la copie de la dernière réponse, les appels et messages
   locaux), puis complète ce qui arrive. Aucun écran blanc, aucune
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
   agenda, toucher un message ouvre la conversation. La page ne duplique aucune
   fonction d'une autre page.
5. **Rien n'est écrit par la page.** Elle ne crée ni rendez-vous, ni note, ni
   préférence d'une autre page. Elle lit.
6. **Le glissement vers les pages voisines reste fluide.** La page ne se charge
   que si elle est à portée d'un geste, et la quitter ne casse ni la musique en
   cours, ni la page voisine.
7. **Traduction.** Tout ce qui est visible passe par la traduction ; les noms de
   modules ou de serveurs ne sont pas traduits (convention du projet).
8. **Un événement en double n'apparaît qu'une fois, et son origine ne se voit
   pas.** Si le même rendez-vous arrive par deux calendriers (le téléphone et
   Nextcloud, ou deux comptes), avec la même heure de début et le même nom, la
   liste du jour n'en montre qu'un. Et un rendez-vous n'est jamais étiqueté
   « téléphone » ou « Nextcloud » : ni texte, ni badge, ni couleur d'origine
   (l'origine n'est séparée que dans les réglages). Précision du mainteneur,
   29 décembre 2026.
10. **La météo du jour se lit en colonnes, et bascule en liste quand elle ne
    tient plus.** Chaque colonne porte l'heure qui l'ouvre, le dessin du ciel, la
    température, la force du vent **avec son orientation**, et l'humidité. La
    colonne traversée est mise à part à l'écran. Quand les colonnes ne tiennent
    plus lisiblement — ce que seule la largeur réellement mesurée d'une colonne
    décide, jamais une taille d'écran inventée —, la même journée se lit en lignes
    verticales dans une carte de hauteur bornée, avec un défilement. Demande et
    critère du mainteneur, 30 décembre 2026.
11. **Le jour affiché se déplace, et l'écran le dit.** Les flèches de l'en-tête
    de la page changent le jour lu ; l'en-tête porte la date de ce jour et un moyen
    d'y revenir (« Aujourd'hui »). Se déplacer ne relance **aucune** requête : la
    réponse déjà téléchargée couvre plusieurs jours, et la page la relit.
    Précision du mainteneur, 30 décembre 2026.
12. **La page se lit sur fond sombre et sur fond clair.** L'interrupteur
    « Light overlay » des réglages de l'accueil (couche claire, texte sombre) ne
    rend illisible aucun élément de la page : l'encre des sections suit le thème, y
    compris les dessins du service, dont les fichiers portent leur propre encre
    noire. Précision du mainteneur, 30 décembre 2026.
13. **Le passage du jour à la semaine est un geste, et il est retenu.** Une
    petite icône en **fin de ligne de titre** de la section météo bascule entre la
    journée et les sept jours à partir du jour affiché ; elle dit où elle mène (un
    calendrier tant que le jour est affiché, une horloge tant que c'est la
    semaine), et le choix survit à la fermeture de la page. Demande du mainteneur,
    30 décembre 2026.

14. **La page ne dépend pas des widgets de l'accueil.** Tous les widgets de la
   page Home **désactivés**, la page Aujourd'hui montre quand même ses
   informations : chaque section ne dépend que des réglages de la page (ci-dessous),
   jamais des interrupteurs des widgets de l'accueil. La réciproque tient : une
   section masquée, ou une page jamais ouverte, ne demande rien au réseau.
   Précision du mainteneur, 29 décembre 2026.

15. **Rien sur la page ne décrit un autre jour que celui de l'en-tête.** Les
   quatre sections suivent le jour que les flèches ont choisi : l'agenda ne couvre
   que ce jour-là (le réglage « nombre de jours » est retiré avec cette règle), les
   appels et les messages sont ceux **enregistrés ce jour-là** — et non la dernière
   activité de chaque conversation, qui ferait disparaître un contact appelé le jour
   choisi et rappelé depuis. La météo, elle, ne met **aucune colonne en évidence**
   tant que le jour affiché n'est pas celui de l'horloge : un jour qu'on est allé
   chercher à gauche ou à droite n'a pas de « maintenant ». Les widgets de
   l'accueil gardent leur historique récent, la règle étant propre à la page.
   Demande du mainteneur, 30 décembre 2026.
16. **Le jour se lit par son nom.** L'en-tête nomme le jour affiché par le nom de
    son jour de semaine dans la langue du téléphone (« Mercredi · 30 déc. 2026 »),
    et non plus « Today » ou « Tomorrow ». Le jour de l'horloge reste marqué par
    l'icône de retour, qui n'apparaît que les autres jours, et par la colonne
    encadrée de la météo (critère 15). Demande du mainteneur, 30 décembre 2026.
17. **Les flèches se visent.** Chacune des trois commandes de l'en-tête (jour
    précédent, jour suivant, retour à aujourd'hui) occupe une **zone tactile de
    quatre unités de grille** sur toute la hauteur de la ligne, et non la surface
    du dessin ; l'écart entre la flèche suivante et l'icône de retour est
    double de cette zone, pour qu'un contact entre les deux réponde à la flèche.
    La hauteur de la ligne ne dépend d'aucun état : aucun geste sur le jour ne
    déplace la page (règle du 30 décembre). Demande du mainteneur, 30 décembre
    2026.
18. **Le bilan d'une journée vide se lit en icônes, et seulement aujourd'hui.**
    Une journée sans rien n'est pas dite « journée libre » : chaque section
    comptée pose **une icône et un nombre** (les icônes des cartes
    correspondantes), la phrase restant réservée à la lecture à voix haute. Cette
    ligne ne paraît **pas** sur un jour atteint avec les flèches (critère 15) :
    elle n'est la réponse à « ce jour est-il vide ? » que pour le jour de
    l'horloge. Demande du mainteneur, 30 décembre 2026.
19. **La journée liste les alarmes qui la concernent, dans l'ordre des
    heures.** Une alarme du téléphone apparaît si elle **sonne le jour affiché** : désactivée, jamais ; ponctuelle,
    le seul jour de sa date ; répétée, les jours qu'elle nomme (tous les jours
    quand elle les nomme tous). L'heure affichée est l'heure de sonnerie. La page
    ne crée, ne modifie et ne supprime aucune alarme, comme le rappelle le texte
    « cette page ne fait que lire » de ses réglages. Ajout du 30 décembre 2026.

## 4. Réglages de la page

La page a ses propres réglages, accessibles par la roue dentée de son en-tête,
comme les autres pages :

| Réglage | Comportement |
|---|---|
| **Sections affichées** | chaque section (agenda, météo, **alarmes**, appels, messages) est **indépendamment visible ou masquée**, par un interrupteur **propre à la page**. Masquer une section ne supprime aucun réglage d'origine : les agendas cochés et la ville météo restent ce qu'ils sont pour les autres pages et widgets. Ces interrupteurs ne touchent pas aux widgets de l'accueil et ne dépendent pas d'eux : des widgets tous désactivés sur l'accueil ne masquent aucune section ici |
| **Agendas affichés** | deux listes **propres à la page**, présentées dans **deux groupes distincts et nommés** : « Calendriers du téléphone (Ubuntu Touch) » (réglage de la page, distinct de celui du widget Agenda de l'accueil, qui n'est pas modifié) et « Calendriers Nextcloud » (ceux configurés dans la page Calendrier Nextcloud, filtrés ici sans changer ce que cette page affiche). Une case par agenda, avec le nom de son origine, et l'état propre du groupe quand il n'y a rien (aucun agenda sur ce téléphone ; aucun compte Nextcloud → renvoi aux réglages de la page Calendrier Nextcloud). Les réglages disent que cette sélection est propre à la page. **L'affichage, lui, ne sépare pas les origines** : les événements des calendriers cochés, des deux origines, sont mêlés dans une seule liste triée (et sans doublon, §3.8). Rien ici crée de compte |
| **Fenêtre de l'agenda** | **supprimé le 30 décembre 2026** : la page montre le jour de son en-tête, un seul jour, donc il n'y a plus de nombre de jours à régler (§3.15). La clé `todayAgendaDays` et son groupe ont été retirés ; le widget Agenda de l'accueil garde le sien (`limiteDaysWidgetEvent`) |
| **Alarmes du jour** | un seul interrupteur (§2). Aucun réglage d'origine à saisir : la section lit `AlarmModel` de `Lomiri.Components`, le modèle que lit déjà le widget Alarme de l'accueil, et la page **n'en écrit aucune**. Le texte d'aide de la ligne le dit, avec le renvoi à l'application Horloge pour en poser |
| **Ordre des sections** | **réglable par l'utilisateur** : l'ordre de lecture est une liste qu'il réordonne dans les réglages (geste repris de l'ordre des pages du lanceur). Depuis le 30 décembre 2026, la météo est **la première** de l'ordre par défaut, l'agenda ensuite : ce que le temps fait aujourd'hui se lit avant l'agenda. Les alarmes sont **troisième**, à côté de ce que la journée tient déjà en heures. Un ordre déjà enregistré garde sa séquence, l'application ne le réécrit pas — une installation existante reçoit donc les alarmes **à la fin** de sa liste |
| **Découpage de la journée** | le nombre de colonnes (ou de lignes) du jour : 1, 2, 3, 4, 6, 8, 12 ou 24. Ce ne sont pas des chiffres inventés : une tranche doit contenir un nombre **entier** de relevés du service, donc la liste proposée suit la précision mesurée dans la dernière réponse (8 par défaut avec la réponse gratuite à trois heures, 24 quand le service répond à l'heure). Un réglage hérité d'une installation plus précise reste atteignable par le sélecteur. Réglé par un seul geste sur une ligne de la liste, et **rien d'autre ne l'écrit** : la page ouverte sans y toucher ne change pas le réglage (défaut corrigé le 30 décembre, `docs/KNOWN_ISSUES.md` §2.37) |
| **Heure de début / heure de fin** | la fenêtre de la journée affichée, par heure entière de 0 à 23 et de 1 à 24, 0 et 24 par défaut (« toute la journée »). Une fenêtre dont la fin n'est pas après le début est refusée et la journée entière est dessinée. Si aucune tranche n'ouvre dans la fenêtre — le cas d'un découpage plus large qu'elle, p. ex. une seule colonne de 24 h demandée de 06:00 à 21:00 —, c'est la tranche qui **la traverse** qui est dessinée : une journée n'est jamais dessinée vide (`docs/KNOWN_ISSUES.md` §2.38) |
| **Jour ou semaine** | la bascule est dessinée par l'icône en fin de ligne de titre de la section météo (§3.13), et les réglages la montrent à l'identique : changer l'un change l'autre. Une ligne de liste, pas un second interrupteur, pour ne pas avoir deux commandes du même choix |

## 5. Qui l'utilise, et avec quoi

- **Profil nu** (aucun compte) : la page sert la météo si une ville est réglée,
  les appels et les messages. C'est déjà une page utile.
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
- créer une **deuxième** échelle de jours : la vue semaine de la section météo
  (§3.13, demandée le 30 décembre 2026) s'arrête aux sept jours à partir du jour
  affiché, sans défilement semaine par semaine et sans graphique ; l'agenda
  hebdomadaire ou mensuel reste hors sujet ;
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

## 8. Décisions reçues (29 décembre 2026)

Les questions Q1 à Q5 sont closes ; le détail et les conséquences techniques
sont au §10 du design. Ce que l'utilisateur en voit :

- **l'ordre des sections est réglable** ;
- **une section masquée ne se rafraîchit pas** (son cache reste) ;
- **une journée vide affiche un bilan chiffré** : « 0 rendez-vous, 0 appels,
  0 messages… » ;
- **les agendas affichés se choisissent dans les réglages de la page**, parmi
  ceux du téléphone et ceux de la page Calendrier Nextcloud, sans changer la
  sélection du widget Agenda de l'accueil ;
- **« gérer les abonnements » = activer / désactiver une section**, chaque ligne
  aidée d'un « ? » qui dit ce que la section lit, d'où vient la donnée et ce
  qu'elle coûte ; aucun compte ne se crée ici ;
- **la page ne dépend pas des widgets de l'accueil** (§3.9) ;
- **les réglages séparent les origines** (téléphone d'un côté, Nextcloud de l'autre) tandis que **la liste du jour les mêle**, sans doublon (même heure, même nom → une fois) et **sans dire de quelle origine vient un événement** ;
- **l'échelle horaire n'affiche une heure que si elle est juste** : la mesure du
  fuseau est faite (design §7), la page convertira.

Deux décisions du même jour, prises après le **premier lancement sur l'appareil**
(29 décembre, capture à l'appui) :

- **les favoris sortent de la page** (§2) ;
- **l'échelle horaire se lit dessin en tête**, l'heure dessous, la température
  dessous, le créneau traversé portant le mot « Maintenant » (inspiration d'une
  maquette fournie par le mainteneur ; les dessins restent ceux du widget).
