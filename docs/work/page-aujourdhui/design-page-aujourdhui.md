# Design — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · Specifications :
`specifications-page-aujourdhui.md` · **Statut** : conception, **aucun code écrit**.

Ce design est écrit contre le code du dépôt à `34038ef` (29 décembre), et les
numéros de ligne cités ont été relus sur cet arbre.

## 1. Contrainte de cadre

La page agrège **ce que le lanceur sait déjà** (décision D3.4). Concrètement :

- **aucun accès nouveau** : pas de nouvelle API, pas de nouveau serveur, pas de
  nouveau module C++, pas de nouveau secret ;
- **aucune écriture** d'une donnée qui appartient à une autre page ;
- **une page ne bloque pas** quand la donnée n'est pas là : la page s'affiche,
  chaque section a son état ;
- les modules optionnels sont **retirés de la composition** (`Loader { active: … }`),
  jamais cachés après coup ;
- le pager n'est pas touché, et **jamais** `Loader { asynchronous: true }`
  (deadlock mesuré sur le N10).

## 2. D'où vient chaque section

| Section | Source réelle dans le code | Modules requis | Repli si absent |
|---|---|---|---|
| Agenda | `NextcloudCalendarModel.upcoming(days, from)` (`qml/pages/nextcloudcalendar/NextcloudCalendarModel.qml:404`), `configured` (`:42`) pour la moitié Nextcloud ; `OrganizerModel` du système pour la moitié téléphone, déjà monté et filtré par `qml/widgets/Event.qml:20` (`CollectionFilter`) et `:30` (`active: Platform.hasCalendarFeature`) | `QtOrganizer` (`Platform.hasOrganizerModule`), `Lomiri.*` non requis | section agenda retirée si `QtOrganizer` manque ; moitié Nextcloud seule si le système n'a pas de fournisseur (`Platform.hasCalendarFeature`) |
| Météo (actuel + 8 créneaux de 3 h) | les deux `XmlListModel` depuis le lot M1 : `modelWeather` (`qml/helpers/WeatherSource.qml:194`) et `modelWeatherNext` (`:209`), exposés en alias `current` (`:29`) et `forecast` (`:30`) par la source partagée ; le rôle `timefrom` (`:215`) porte l'heure de chaque créneau | `QtQuick.XmlListModel` (`Platform.hasXmlListModelModule`) | la section disparaît (pas de texte d'erreur sur un module absent : c'est une capacité de la machine, pas un réglage de l'utilisateur) |
| Derniers appels | `qml/widgets/Lastcall.qml` | `Lomiri.History`, `Lomiri.Contacts` (`Platform.hasHistoryModule`, `hasContactsModule`) | section retirée, comme `qml/pages/Home.qml:648-652` le fait déjà pour le widget |
| Derniers messages | `qml/widgets/Lastmessage.qml` | idem | idem (`Home.qml:657-659`) |
| Favoris | `qml/widgets/FavoriteApp.qml` (liste `settings.favoriteApps`) | aucun | liste vide = section retirée |

Aucune de ces sources n'est nouvelle : **la page n'ajoute pas une voie de
chargement, elle montre cinq voies qui existent déjà.** C'est ce qui la rend
peu chère et peu risquée — à l'exception d'une seule, la météo (§3).

## 3. Le vrai travail : une source météo partagée

**État mesuré avant le lot, état actuel.** Quand ce design a été écrit,
`qml/widgets/Weather.qml` possédait ses deux modèles, qui se chargeaient
**eux-mêmes** dès que `weatherReady && weatherConfigured` était vrai, et
s'abonnait à la clé météo. **Le lot M1 est fait** : les deux modèles, la
souscription et les règles « ville/clé/mode démo » vivent maintenant dans
`qml/helpers/WeatherSource.qml` (les modèles à `:194` et `:209`, la souscription
à `:95`), et le widget de l'accueil (`qml/widgets/Weather.qml`) n'en est qu'une
**vue** : il s'`attach` à la source et lit `current`/`forecast`. C'est l'option A
du tableau ci-dessous, implémentée comme décrite.

**Le piège, mesuré et documenté.** Le moteur de rafraîchissement garde tous les
abonnés d'une clé mais **ne réveille que le dernier**
(`qml/helpers/DataSync.qml:415`, `subscriber()`). Si « Aujourd'hui »
s'abonne à `weatherKey` comme le widget, l'un des deux ne sera plus jamais
rafraîchi silencieusement, sans erreur au journal. La règle du projet est déjà
écrite : **une vue qui garde ses données pour elle ne réclame pas la clé, elle
écoute `synced(key)`** (`qml/helpers/DataSync.qml:28`, émis pour la clé, donc
entendu par toutes les connexions).

**Trois options.**

| Option | Description | Coût | Risque |
|---|---|---|---|
| **A — source unique partagée (recommandée)** | extraire les deux `XmlListModel` et la logique `weatherReady` / `weatherConfigured` / mode démo dans `qml/helpers/WeatherSource.qml`, instancié par un `Loader` dans `Main.qml` **actif tant qu'au moins une vue est attachée** (`attach()` / `detach()` comptés par la source). Le widget devient une **vue** de cette source ; « Aujourd'hui » en est une autre, qui écoute `synced(weatherKey)` | 4 fichiers (`WeatherSource.qml` nouveau, `Weather.qml`, `Main.qml`, `Today.qml`) | c'est le widget Météo de l'accueil qui est modifié : régression possible sur un écran que tous les utilisateurs voient. À couvrir par le scénario météo de l'outillage de démo **et** un coup d'œil appareil |
| B — la page héberge le widget tel quel | coût quasi nul | deux instances = deux abonnements = **le piège ci-dessus**, plus un format de widget d'accueil (demi-largeur, hauteur fixe `units.gu(24)`) qui ne convient pas à une section de page | **écartée** : elle achète le défaut contre le gain |
| C — la page affiche l'actuel seulement | 1 fichier | contredit D3.4 (l'exigence du mainteneur est le déroulé de la journée) | écartée sauf désaccord |

**Garde à implémenter avec A, sans exception** : la source partagée ne doit pas
télécharger pour personne. Le widget actuel ne vit que dans l'unique page
d'accueil ; déplacée dans `Main.qml`, la source se chargerait à chaque lancement
même sans météo affichée. D'où `attach`/`detach` : `source` des modèles reste
`""` tant qu'aucune vue n'est attachée, et redevient `""` au dernier `detach()`.

**Deux écarts assumés à l'implémentation (M1, 29 décembre), consignés ici pour
que le design et le code disent la même chose :**

- la source est **instanciée directement** dans `qml/Main.qml` (comme
  `snapshotStore`), et non derrière un `Loader` « actif sur la présence d'une
  vue » : un `Loader` ne peut pas dépendre de `attach()` puisque c'est la source
  qui tient les attaches — il faudrait déjà un objet vivant pour les compter. Le
  coût d'un `Item` et de deux modèles vides est négligeable, et ce qui coûtait
  vraiment (la requête) est gardé par la source vide ;
- les décisions sont sorties dans `qml/helpers/WeatherRules.js`
  (`.pragma library`) : construction de l'URL, découpe de la langue, « ce qu'un
  modèle a le droit de lire », ajout/retrait d'une vue. C'est la règle du
  chantier (les décisions pures sont testées par `tools/tests/run.mjs`, que CI
  ne court pas mais qu'aucun appareil ne remplace pour elles), et le test
  `tools/tests/weatherrules.test.mjs` prouve que l'URL rendue est **identique** à
  l'expression inline du widget sur une matrice de villes, unités et locales.

**Ce qui ne change pas** : le mode démo (`launchermodular.tutorialRequested`),
l'unité, la langue (`Qt.locale()`), la clé chiffrée
(`launchermodular.secretValue(...)`) et la clé `weatherKey` restent les mêmes ;
la source ne fait que **déplacer** ces lectures, elle n'en invente aucune.

## 4. Agenda : réutiliser la fusion qui existe déjà

`qml/widgets/Event.qml` fait déjà, et bien, ce que la page demande : il
configure les comptes Nextcloud (`:197`), s'abonne à `calendarKey` (`:201`),
lit le modèle du système sous `Loader` gated (`:30`), et **fusionne** les deux
moitiés en un `ListModel` trié avec les rôles `label` / `description` /
`start` / `allDay` / `source` (`:84`, `rebuildWidgetEventModel`).

**Recommandation : extraire cette fusion, pas la réécrire.**

- `qml/components/AgendaFeed.qml` : un `QtObject` **sans visuel** — le `Loader`
  de l'`OrganizerModel`, la construction des comptes, la fusion, le tri, le
  `ListModel` résultat, l'abonnement `calendarKey`. Précédent dans le dépôt : la
  factorisation du triplet « FolderListModel + copie + debounce » en
  `qml/components/FolderSearch.qml` (tâche 3.4 du chantier `refacto-qualite`),
  validée par sa propre sonde.
- `qml/widgets/Event.qml` devient une **vue** de `AgendaFeed` (ses delegates et
  son `EmptyStateMessage` restent les siens).
- `qml/pages/Today.qml` est une autre vue, avec une fenêtre par défaut « le jour
  courant » et l'affichage atténué des événements passés.

**Deux conséquences à accepter et à écrire** :

1. la **sélection des agendas système** (`settings.selectedCalendarIds`,
   `qml/Main.qml:949`) est **commune** au widget et à la page : c'est un seul
   réglage, pas deux (sinon l'utilisateur coche deux fois la même chose et ne
   comprend pas laquelle obéit) ;
2. la **sélection côté Nextcloud n'existe pas** aujourd'hui : le modèle
   fonctionne avec un `href` par entrée configurée dans les réglages de la page
   Calendrier Nextcloud. Tenir la promesse « une case par agenda Nextcloud »
   (spec §4) se fait **sans toucher au serveur ni au modèle** : un filtre
   additionnel `todayNextcloudCalendars` (liste de clés `url|href`) appliqué à
   la moitié Nextcloud de la fusion. Une clé de plus, déclarée dans `Main.qml`,
   et un filtre de dix lignes. **Question ouverte Q4** : vaut-il mieux ce filtre
   que « ce qui est configuré est affiché » ? Le filtre est plus fidèle à la
   spec ; « configuré = affiché » est plus simple et sans nouveau réglage.

**Le point qui bloquait la page est levé** : `Event.qml` prouve dans le code
qu'une vue **sans page calendrier** peut configurer le modèle partagé
(`:197`) et s'inscrire (`:201`) ; `Component.onCompleted` (`:214`) le fait déjà
pour le widget. Il n'y a donc pas de « profil Aujourd'hui condamné à un agenda
vide », contrairement à ce que le §11.3 du design `refacto-qualite` notait le
27 décembre. Ce point est à corriger dans ce §11.3 lors du premier lot de code.

## 5. Réglages de la page

`qml/pages/today/Settings.qml`, sur le modèle des réglages existants
(`SettingsPage.qml`, `SettingsSection.qml`, `SettingsCard.qml`). Clés nouvelles,
**toutes déclarées dans le bloc `settings` de `Main.qml`** (`:853-990`, règle 1
d'`AGENTS.md`) :

| Clé | Type | Écrit par | Defaut |
|---|---|---|---|
| `todayShowAgenda` | bool | réglages de la page | `true` |
| `todayShowWeather` | bool | réglages de la page | `true` |
| `todayShowCalls` | bool | réglages de la page | `true` |
| `todayShowMessages` | bool | réglages de la page | `true` |
| `todayShowFavorites` | bool | réglages de la page | `true` |
| `todayNextcloudCalendars` | var (liste de `url\|href`) | réglages de la page | `[]` = tout ce qui est configuré (si Q4 tranche pour le filtre) |

La fenêtre de jours **n'est pas** une nouvelle clé : la page réutilise
`limiteDaysWidgetEvent` et `limiteItemWidgetEvent` (les réglages du widget
Agenda), pour que « aujourd'hui » veuille dire la même chose partout. Si ce
partage est jugé trompeur, c'est une clé de plus, pas un modèle de plus.

## 6. Étals, catalogue, capacités

| Endroit | Ce qui s'y ajoute |
|---|---|
| `qml/pages/Today.qml` + `qml/pages/today/Settings.qml` | convention du projet (`pages/NamePage.qml` + `pages/namepage/Settings.qml` + `assets/`) ; la page voit `launchermodular` et `DEBUG_MODE` comme les autres |
| `qml/PagesSetup.qml:37` (`catalog`) | une entrée « Today » avec titre, description et `needsSetup: false` |
| `qml/helpers/PageRequirements.js:16` (`PAGES`) | `Today.qml` ne dépend **d'aucun module bloquant** si les sections à module sont chargées par URL sous `Loader` (le cas d'`Event.qml` et `Lastcall.qml` aujourd'hui) ; la table sert à retirer une page du catalogue quand son import casse — ici la page doit survivre sans module, donc **pas d'entrée bloquante**, et chaque `Loader` porte sa propre condition (`hasOrganizerModule`, `hasHistoryModule`, `hasXmlListModelModule`) |
| `property var tutorialTargets` | la page participe à la visite guidée (convention du projet) : au minimum l'en-tête et la section agenda |
| États vides | `qml/components/EmptyStateMessage.qml` pour « rien aujourd'hui », `qml/components/PageUnavailable.qml` n'est pas utilisé ici (la page, elle, est chargeable) |

## 7. Mesure à faire avant d'afficher l'échelle horaire

Les attributs `from` de la réponse forecast portent-ils l'heure **UTC** ou
l'heure **locale de la ville** ? Le code ne le dit pas, et une erreur là est un
décalage de plusieurs heures affiché en clair. Méthode, sans aucun secret dans
le journal :

1. en `DEBUG_MODE`, imprimer **les trois premières valeurs `timefrom`** du
   modèle (et rien d'autre — jamais l'URL, qui contient la clé) ;
2. comparer l'heure du premier créneau avec `Date.now()` arrondi au créneau de
   3 h : un décalage égal au décalage UTC de la ville prouve l'UTC ;
3. vérifier sur l'appareil **et** dans le conteneur de démonstration (le fixture
   `qml/widgets/weather/assets/demo-forecast.xml` donne un cas connu, sans clé).

Tant que cette mesure n'existe pas, la page affiche les créneaux **sans
heure affichée** (icône + température), ce qui reste utile et ne ment pas.

## 8. Coût, classe, réversibilité

| Fichier | Nature | Lignes (ordre de grandeur) |
|---|---|---|
| `qml/helpers/WeatherSource.qml` | nouveau | ~90 |
| `qml/widgets/Weather.qml` | vue sur la source (suppression des deux modèles, ajout de la lecture commune) | ~-60/+30 |
| `qml/Main.qml` | `Loader` de la source + 6 clés de réglages | ~+40 |
| `qml/components/AgendaFeed.qml` | nouveau (fusion extraite d'`Event.qml`) | ~110 |
| `qml/widgets/Event.qml` | vue sur `AgendaFeed` | ~-90/+20 |
| `qml/pages/Today.qml` | nouveau | ~260 |
| `qml/pages/today/Settings.qml` | nouveau | ~120 |
| `qml/PagesSetup.qml` | une entrée de catalogue | ~+6 |

Classe **B** (quatre fichiers existants touchés dont deux très visibles :
l'accueil et son widget Météo). Réversibilité : chaque section est derrière un
`Loader` et un booléen ; retirer la page du catalogue la fait disparaître sans
rien casser d'autre. Le lot météo (A) est **réversible séparément** : il peut
être livré et validé avant que la page existe.

## 9. Découpage proposé (dans l'ordre)

1. **M1 — source météo partagée**, sans page nouvelle : le widget doit se
   comporter exactement comme avant (scénario météo de l'outillage de démo, puis
   coup d'œil appareil). C'est le seul lot qui touche un écran existant.
2. **M2 — `AgendaFeed` extrait**, widget Agenda inchangé à l'œil.
3. **M3 — page + réglages**, avec les sections déjà disponibles une par une
   (agenda, puis appels/messages/favoris, puis météo horaire quand §7 est mesuré).
4. **M4 — catalogue, visite guidée, traduction, documentation utilisateur.**

## 10. Questions ouvertes (à trancher par le mainteneur)

| # | Question | Ce que ça change |
|---|---|---|
| Q1 | Ordre des sections réglable, ou fixé ? | un conteneur ordonnançable ou quatre sections empilées |
| Q2 | Une section masquée doit-elle se rafraîchir quand même ? | décide si la page peut réveiller le moteur pour des données qu'elle ne montre pas (et donc consommer pour rien) |
| Q3 | Que dit la page quand la journée est vide ? | « Journée libre » est une affirmation ; proposer d'activer des sections en est une autre |
| Q4 | Filtre `todayNextcloudCalendars` (une case par agenda Nextcloud) ou « ce qui est configuré est affiché » ? | une clé et dix lignes de filtre en plus, contre une promesse de la spec non tenue |

**Réponse reçue le 29 décembre** : l'utilisateur doit pouvoir « choisir parmi
les agendas d'Ubuntu Touch et ceux de la page Nextcloud Calendar », et gérer les
abonnements **dans la page de réglages de l'Aujourd'hui**, dont chaque élément
(Agenda, Météo…) est optionnel. Ce design est donc écrit avec une sélection
portée par les réglages de la page. **Il en découle un choix de sémantique à
trancher avant M3**, parce que deux lectures existent et que le code ne les
distingue pas (consigné en `Q5` ci-dessous) :

- **Q5 — la sélection des agendas du téléphone est-elle commune au widget
  Agenda de l'accueil ou propre à la page ?** Le réglage existant
  (`Main.qml:949 selectedCalendarIds`) est **unique** et sert au widget
  (`qml/widgets/Event.qml:110`). Cocher dans les réglages d'Aujourd'hui écrit
  donc dans ce réglage-là, et **change aussi ce que voit le widget** — ce que
  la spec §3.5 exclut pour « les réglages d'une autre page », à moins qu'on
  considère que ce réglage n'est pas à l'accueil mais au lanceur entier.
  **Position proposée** : sélection **commune**, avec une ligne visible dans les
  réglages (« cette sélection est partagée avec le widget Agenda ») — un seul
  état, pas de copie à resynchroniser, et l'utilisateur n'a qu'une liste
  d'agendas du téléphone en tête. La variante (liste propre à la page) ajoute
  un réglage et une divergence silencieuse entre deux vues des mêmes événements.
  Pour le **Nextcloud**, aucune sélection n'existant aujourd'hui, la case est
  créée ici et **s'applique dans le modèle** (`NextcloudCalendarModel`), sinon
  deux vues filtreraient différemment les mêmes agendas.

## 11. Vérifications prévues (les quatre niveaux, jamais confondus)

- **Compilation** : les deux frameworks (`ubuntu-touch-24.04-1.x`, cible 20.04),
  amd64 et arm64, puis `tools/debug/qml-compile-check.sh` (les imports sont
  résolus par cette sonde, c'est elle qui voit un module absent avant l'appareil).
- **Tests** : `node tools/tests/run.mjs` (les décisions pures — fusion, tri,
  filtre de fenêtre, filtre de calendars — vont dans une bibliothèque `.pragma
  library` et sont testées là, pas dans la page) ; `tests/run.sh` inchangé (aucun
  C++ touché) ; `tools/debug/connections-syntax-check.sh` (les handlers
  `Connections` en forme Qt 5.12).
- **Sonde** : `tools/debug/agenda-feed-check.sh` (nouvelle) — la fusion rend les
  entrées attendues avec un modèle Nextcloud fictif, survit à `configured` faux,
  et ne s'inscrit pas deux fois à `calendarKey`. La moitié `QtOrganizer` ne peut
  pas être testée dans l'image (pas de fournisseur) : ce sera dit comme tel.
- **Desktop** : les scénarios météo (04) et Nextcloud (03/09) de l'outillage de
  démo, plus une page « Aujourd'hui » ajoutée au profil de démonstration.
- **Appareil** : les sections une à une, le glissement (aucune perte de
  fluidité, aucune page voisine cassée), l'affichage hors ligne (mode avion), et
  la mesure du §7.
