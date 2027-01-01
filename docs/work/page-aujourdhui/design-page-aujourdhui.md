# Design — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · Specifications :
`specifications-page-aujourdhui.md` · **Statut** : conception ; les lots **M1**
(source météo partagée) et **M2** (fusion d'agenda extraite) sont écrits, la
page reste à écrire.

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
| Agenda | `NextcloudCalendarModel.upcoming(days, from)` (`qml/pages/nextcloudcalendar/NextcloudCalendarModel.qml:404`), `configured` (`:42`) pour la moitié Nextcloud ; `OrganizerModel` du système monté sous `Loader` par `qml/components/AgendaFeed.qml:59` (`active: Platform.hasCalendarFeature`) et filtré par `CollectionFilter` (`:51`) ; la fusion des deux moitiés est `AgendaMerge.mergeEvents` (`qml/pages/nextcloudcalendar/AgendaMerge.js:155`) | `QtOrganizer` (`Platform.hasOrganizerModule`), `Lomiri.*` non requis | section agenda retirée si `QtOrganizer` manque ; moitié Nextcloud seule si le système n'a pas de fournisseur (`Platform.hasCalendarFeature`) |
| Météo (actuel + 8 créneaux de 3 h) | les deux `XmlListModel` depuis le lot M1 : `modelWeather` (`qml/helpers/WeatherSource.qml:202`) et `modelWeatherNext` (`:217`), exposés en alias `current` (`:29`) et `forecast` (`:30`) par la source partagée ; le rôle `timefrom` (`:222`) porte l'heure de chaque créneau | `QtQuick.XmlListModel` (`Platform.hasXmlListModelModule`) | la section disparaît (pas de texte d'erreur sur un module absent : c'est une capacité de la machine, pas un réglage de l'utilisateur) |
| Derniers appels | `qml/widgets/Lastcall.qml` | `Lomiri.History`, `Lomiri.Contacts` (`Platform.hasHistoryModule`, `hasContactsModule`) | section retirée, comme `qml/pages/Home.qml:596-600` le fait déjà pour le widget |
| Derniers messages | `qml/widgets/Lastmessage.qml` | idem | idem (`Home.qml:605-607`) |

Aucune de ces sources n'est nouvelle : **la page n'ajoute pas une voie de
chargement, elle montre quatre voies qui existent déjà.** C'est ce qui la rend
peu chère et peu risquée — à l'exception d'une seule, la météo (§3).

**Les favoris (cinquième ligne du tableau jusqu'au 29 décembre) ne sont plus une
section de la page** : `qml/widgets/FavoriteApp.qml` reste le widget de l'accueil,
`Today.qml` ne le monte plus et `TodayRules.DEFAULT_ORDER` ne le connaît plus, ce
qui fait disparaître le nom d'un ordre de sections enregistré par une version
antérieure (`normaliseOrder` ignore ce qu'il ne connaît pas — cas couvert par
`tools/tests/todayrules.test.mjs`). Le widget, lui, appelle toujours l'`ActionLauncher`
extrait au lot M3 pour l'accueil.

**Autonomie vis-à-vis de l'accueil (précision du mainteneur, 29 décembre).**
« L'utilisateur doit voir ses informations même si tous les widgets sont
désactivés sur la page Home. » Ce que le code impose, vérifié par lecture le
29 décembre :

- sur l'accueil, un widget n'existe que si son interrupteur est vrai
  (`qml/pages/Home.qml:538-617`, `Loader { active: settings.widgetVisibleX }`) :
  la page **n'emprunte donc pas** l'instance de l'accueil, chaque section monte
  son propre composant ;
- les composants de section ne lisent **aucun** `widgetVisible*` : le drapeau
  n'apparaît que dans `qml/Main.qml:942-947` (déclaration), `qml/pages/Home.qml`,
  ses réglages et la visite guidée (`qml/components/Tutorial.qml:107-126`).
  `Lastcall.qml` et `Lastmessage.qml` ne lisent que des réglages de contenu
  (`numberOfCallWidget`, `numberOfMessageWidget`), donc une section de la page
  les héberge sans rien changer ;
- la météo est déjà acquise par M1 : la source partagée s'active par **vue
  attachée** (`qml/helpers/WeatherSource.qml:58-59`, `:61-80`, URL à `:118-134`)
  et non par le widget d'accueil. Avec `widgetVisibleWeather=false`, c'est la
  vue de la page qui `attach()` et prend l'abonnement ; sans aucune vue, rien
  n'est demandé — le contrat « pas de vue, pas d'abonnement » reste entier ;
- **l'agenda dépendait du widget d'accueil** ; **corrigé par M2 le 29 décembre**.
  C'était `Component.onCompleted: loadNextcloudAccounts()` du widget
  `qml/widgets/Event.qml` qui appelait `NextcloudCalendarModel.configureAccounts`
  et inscrivait `calendarKey`, et la page Calendrier Nextcloud qui lisait et
  écrivait la copie d'événements. Widget désactivé et page Calendrier jamais
  ouverte → le modèle n'avait **ni comptes ni copie** (`configured` restait
  faux). Depuis M2, `qml/components/AgendaFeed.qml` porte ce démarrage pour
  toute vue d'agenda (`loadAccounts` `:160`, `configureAccounts` et
  `calendarKey` `:189`) et la copie passe par `qml/helpers/AgendaSnapshot.qml`
  (`body()` `:23`, `persist()` `:36`), partagé avec la page Calendrier
  (`qml/pages/NextcloudCalendar.qml:183`, `:218`). Vérifié par la sonde
  `agenda-feed-check.sh` (§11).

## 3. Le vrai travail : une source météo partagée

**État mesuré avant le lot, état actuel.** Quand ce design a été écrit,
`qml/widgets/Weather.qml` possédait ses deux modèles, qui se chargeaient
**eux-mêmes** dès que `weatherReady && weatherConfigured` était vrai, et
s'abonnait à la clé météo. **Le lot M1 est fait** : les deux modèles, la
souscription et les règles « ville/clé/mode démo » vivent maintenant dans
`qml/helpers/WeatherSource.qml` (les modèles à `qml/helpers/WeatherSource.qml:202` et `:217`, la souscription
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

**Extraction faite le 29 décembre (lot M2) : la fusion est extraite, pas
réécrite.**

- `qml/components/AgendaFeed.qml` : un composant **sans visuel** (un `Item`
  invisible, comme la source météo) — le `Loader` de l'`OrganizerModel` (`:59`,
  `active: Platform.hasCalendarFeature`), la construction des comptes (`:160`),
  la fusion par `AgendaMerge.mergeEvents`
  (`qml/pages/nextcloudcalendar/AgendaMerge.js:155`), le `ListModel` résultat
  (`:42`), l'abonnement `calendarKey` (`:189`). La copie d'événements passe par
  `qml/helpers/AgendaSnapshot.qml` (`body()` `:23`, `persist()` `:36`), partagé
  avec la page Calendrier Nextcloud qui faisait le même travail en double ; les
  comptes (collecte, développement en un calendrier par entrée) vivent dans
  `AgendaMerge.js` (`expandAccounts` `:20`, `collectAccounts` `:83`) et sont
  appelés par `AgendaFeed`, `qml/pages/NextcloudCalendar.qml:172-178` et
  `qml/pages/nextcloudcalendar/Settings.qml:228` — trois copies remplacées ;
- `qml/widgets/Event.qml` est une **vue** (le feed et `updateModel` relayé) :
  ses delegates, sa hauteur et son `EmptyStateMessage` n'ont pas bougé ;
- `qml/pages/Today.qml` sera une autre vue : `calendarIds: todayCalendarIds`,
  `days`, `maxItems`, `nextcloudFilter` (liste de clés `url|href`) ; les vues
  n'écrivent jamais `selectedCalendarIds` (Q5).

**Conséquences, après les décisions du 29 décembre** :

1. ~~la sélection des agendas système est commune au widget et à la page~~ :
   **Q5 l'a renversée** — la sélection est **propre à la page**
   (`todayCalendarIds`), `selectedCalendarIds` (`qml/Main.qml:949`) reste celui
   du widget de l'accueil et n'est pas écrit ici. Conséquence assumée : deux
   vues des mêmes événements peuvent différer ; les réglages le disent, pour que
   l'utilisateur ne croie pas avoir caché un agenda partout ;
2. la **sélection côté Nextcloud n'existe pas** aujourd'hui : le modèle
   fonctionne avec un `href` par entrée configurée dans les réglages de la page
   Calendrier Nextcloud. Tenir la promesse « une case par agenda Nextcloud »
   (spec §4) se fait **sans toucher au serveur ni au modèle** : un filtre
   additionnel `todayNextcloudCalendars` (liste de clés `url|href`) appliqué à
   la moitié Nextcloud de la fusion. Une clé de plus, déclarée dans `Main.qml`,
   et un filtre de dix lignes. **Q4 tranché le 29 décembre : le filtre est
   retenu**, et, comme Q5, il est **propre à la page et appliqué dans la page**
   — la page Calendrier Nextcloud continue d'afficher tout ce qui est configuré ;
3. **`AgendaFeed` porte le démarrage du modèle** (§2, autonomie) : liste de
   comptes, lecture de la copie d'événements dans `snapshotStore` et écriture au
   retour, `configureAccounts`, abonnement `calendarKey`. Sans cela, un profil
   dont le widget Agenda de l'accueil est désactivé et dont la page Calendrier
   n'a jamais été ouverte n'a **rien** à montrer. Deux vues qui démarrent le
   modèle ne se nuisent pas côté comptes : `configureAccounts` compare le JSON
   et ne fait rien si la liste est la même
   (`qml/pages/nextcloudcalendar/NextcloudCalendarModel.qml:78`) ;
4. **plusieurs inscriptions à `calendarKey` sont sans danger ici** (tranché en
   M2.3) : deux `register()` gardent tous les abonnés mais ne réveillent que le
   dernier (`qml/helpers/DataSync.qml:415`), ce qui **casse** une source dont le
   rafraîchissement n'écrit que dans le modèle du dernier (la météo avant M1,
   §3). Pour `calendarKey`, chaque abonné rafraîchit le **même**
   `NextcloudCalendarModel`, lu par toutes les vues (`docs/ARCHITECTURE.md` §8.1,
   `qml/helpers/DataSync.qml:77-88`) : l'abonné réveillé remplit l'état que tous
   lisent, et la page Calendrier + le widget vivaient déjà ainsi. Chaque
   `AgendaFeed` s'inscrit **une fois** pour lui-même (le moteur garde une entrée
   par propriétaire) et se désinscrit à sa destruction : la sonde
   `agenda-feed-check.sh` le mesure (1 abonné, 2 avec deux feeds, 0 après le
   dernier départ, la clé rendue) ;
5. **dédoublonnage à l'affichage** (précision du mainteneur, 29 décembre) : la
   liste du jour montre l'ensemble des événements des calendriers cochés, des
   deux origines, et **un événement de même heure de début et de même nom
   n'apparaît qu'une fois**, que le doublon vienne des deux moitiés ou de deux
   calendriers d'une même moitié. C'est une option de `AgendaMerge.mergeEvents`
   (`dedupe`, `qml/pages/nextcloudcalendar/AgendaMerge.js:155`) : le widget
   `Event.qml` la laisse à faux (sa liste ne change pas, il n'a pas été
   demandé de la changer), la page la passe à vrai. L'occurrence système (lue en
   premier) est gardée, et le dédoublonnage précède la limite pour qu'un doublon
   ne prenne pas une place. Six cas ajoutés le 29 décembre dans
   `tools/tests/agendamerge.test.mjs` (même début + même nom → une fois ; même
   nom à une autre heure ou même heure sous un autre nom → deux ; doublon dans
   une même moitié ; journée entière ; doublon puis limite ; filtre puis
   doublon) ;
6. **l'origine ne s'affiche pas** (précision du mainteneur, 29 décembre) : le
   rôle `source` reste dans le `ListModel` (le widget ne l'a jamais montré non
   plus), mais le delegate de la page ne le lit pas — ni texte, ni badge, ni
   couleur ne distinguent un événement du téléphone d'un événement Nextcloud.
   Seuls les réglages font la séparation (§5).

**Le point qui bloquait la page est levé, et le démarrage est porté par
`AgendaFeed`** : `Event.qml` a montré qu'une vue **sans page calendrier** pouvait
configurer le modèle partagé et s'inscrire ; mais ce démarrage n'avait lieu que
tant que le widget existait (widget désactivé et page jamais ouverte → agenda
vide sans le dire). Depuis M2, `AgendaFeed` le porte pour toute vue et
`AgendaSnapshot` lit et écrit la copie ; la page Calendrier fait de même par le
même code (`qml/pages/NextcloudCalendar.qml:183`, `:218`). Il n'y a donc pas de
« profil Aujourd'hui condamné à un agenda vide », et le §11.3 du design
`refacto-qualite` est corrigé dans le même lot.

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
| `todaySectionOrder` | var (liste de noms de sections) | réglages de la page | l'ordre proposé par le design (Q1 tranché : ordre réglable) |
| `todayCalendarIds` | var (liste d'identifiants d'agendas du téléphone) | réglages de la page | `[]` = tous les agendas configurés (Q5 tranché : sélection propre à la page, `selectedCalendarIds` du widget n'est pas écrite) |
| `todayNextcloudCalendars` | var (liste de `url\|href`) | réglages de la page | `[]` = tout ce qui est configuré (Q4 : filtre propre à la page, appliqué dans la page) |
| `todayWeatherSlices` | int | réglages de la page | 8, le pas du service gratuit ; le sélecteur n'offre que `WeatherRules.allowedSliceCounts` (la précision réellement répondue, §12) |
| `todayWeatherStartHour` / `todayWeatherEndHour` | int | réglages de la page | 0 et 24, la journée entière ; la plage affichée est bornée là, la donnée reste celle du jour |
| `todayWeatherWeekly` | bool | bascule jour/semaine de la section météo | `false` ; gardée entre deux visites, quelqu'un venu chercher la semaine ne la reclique pas |

**Deux groupes de calendriers, jamais mêlés dans les réglages** (précision du
mainteneur, 29 décembre) : « Calendriers du téléphone (Ubuntu Touch) » (cases de
`todayCalendarIds`, lues sur les agendas système) puis « Calendriers Nextcloud »
(cases de `todayNextcloudCalendars`, lues sur les calendriers des comptes
Nextcloud, une clé `url|href` par case via `AgendaMerge.accountKey`). Chaque
groupe a son propre état vide (« aucun agenda sur ce téléphone » ; « aucun
compte Nextcloud configuré » + renvoi aux réglages de la page Calendrier
Nextcloud). **L'affichage ne fait pas cette séparation** : la section Agenda est
une seule liste, fusion des deux moitiés par `AgendaFeed` (`dedupe: true`), triée
par heure ; seuls les calendriers cochés y entrent.

Une ligne d'aide (« ? ») accompagne chaque interrupteur (décision 5) : ce que la
section lit, d'où vient la donnée, ce qu'elle coûte. Elle ne crée et ne modifie
aucun compte.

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

## 7. Mesure de l'échelle horaire (faite le 29 décembre)

La question : les attributs `from` de la réponse forecast portent-ils l'heure
**UTC** ou l'heure **locale de la ville** ? Le code ne le disait pas, et une
erreur là est un décalage de plusieurs heures affiché en clair.

**Méthode** (aucun secret au journal) : une ligne `DEBUG_MODE` temporaire
imprimant **les trois premières valeurs `timefrom`**, l'heure UTC courante et le
décalage local, puis retrait de la sonde une fois la mesure consignée. Elle a
tourné sur le paquet arm64 installé (`72acb974`), avec la clé du mainteneur, et
n'a jamais imprimé l'URL.

**Mesure.** À 15:12:24 locale (Europe/Paris, décalage +60 min), l'appareil a
imprimé :

```text
WeatherSource: 3 premiers creneaux 2026-12-29T12:00:00 | 2026-12-29T15:00:00 |
2026-12-29T18:00:00 | maintenant UTC 2026-12-29T14:12:24.269Z | decalage local 60 min
```

**Ce que ça décide.**

1. **Les horodatages sont en UTC, sans `Z` ni décalage écrit.** Le premier
   créneau est le bloc de 3 h qui contient « maintenant » **en UTC** (14:12 →
   bloc 12:00–15:00). Si les heures étaient locales (15:12), le bloc contenant
   serait 15:00 et le premier créneau se lirait `15:00`. Un affichage d'heure
   doit donc **ajouter le décalage local de l'appareil** avant de formater ;
   `new Date("2026-12-29T12:00:00")` (JS) lit l'heure comme locale, ce qui la
   décale une deuxième fois — d'où la règle : convertir explicitement, ne pas
   laisser `Date` deviner.
2. **Le fixture de démonstration ne répondait pas à la question**, et ne peut
   pas y répondre : `qml/widgets/weather/assets/demo-forecast.xml` est un
   calendrier journalier figé (`from="2030-01-01 12:00:00"`, séparateur espace,
   un créneau par jour), alors que le service rend du 3 h en ISO avec `T`. Une
   maquette de l'échelle horaire validée sur ce fixture ne prouverait rien. La
   tâche M3 doit d'abord refaire un fixture à la **forme réelle** (3 h, `T`,
   heures UTC relatives à la génération) ;
3. **Une conséquence sur le code existant**, consignée au point **34** de
   `docs/KNOWN_ISSUES.md` et non corrigée ici : le séparateur de jours du widget
   compare `timefrom` à `new Date()` local (`qml/widgets/Weather.qml:312`, ligne
   de 2024, absente du lot M1). Il traite donc une heure UTC comme locale : le
   séparateur peut tomber sur le mauvais jour autour de minuit, à hauteur du
   décalage. Sa correction va avec l'échelle horaire de la page, pas en passant.

**Tant que la page n'a pas converti**, elle affiche les créneaux **sans heure
affichée** (icône + température) : c'est inutile de mentir, pas seulement
imprécis.

**Disposition de l'échelle (redessinée le 29 décembre, capture de l'appareil
à l'appui).** Le mainteneur a fourni une maquette (une rangée de tuiles, le ciel
en tête, l'heure sous le ciel, la température sous l'heure) et demandé de la
reprendre **avec les dessins du widget**. Ce que ça donne, et pourquoi :

| Choix | Détail |
|---|---|
| Ordre dans la tuile | dessin (`units.gu(2.5)`), puis l'heure, puis la température. Ce que l'œil balaie est le ciel ; les chiffres deviennent une échelle dessous |
| Dessins | les fichiers du widget, `qml/widgets/weather/assets/<code>.svg`, atteints par le même chemin relatif que lui : la page et le widget ne peuvent pas se contredire sur ce que vaut un code OWM. Aucune seconde bibliothèque d'icônes |
| Créneau traversé | nommé **« Maintenant »** à la place de son heure, par `TodayRules.nowSlotIndex` (le premier créneau non passé) ; `-1` quand la journée est derrière nous, tard le soir — écrire « Maintenant » sur une lecture de six heures serait un mensonge, la rangée garde alors ses heures. Réglage pur, donc testé (`tools/tests/todayrules.test.mjs`) |
| Heure écrite | depuis les champs convertis par `WeatherRules.daySlots`, écrite chiffre par chiffre : `Qt.formatTime` sur `localMs` appliquerait une deuxième fois le fuseau de l'appareil (§7.1) |
| Largeur | tuile de `units.gu(4)`, réduite seulement si la journée ne tient pas dans la colonne (mesuré le 29 décembre : partager la largeur quelle que soit la compte rendait trois créneaux en trois quarts de page) |

## 8. Coût, classe, réversibilité

| Fichier | Nature | Lot |
|---|---|---|
| `qml/helpers/WeatherSource.qml` | nouveau : les deux modèles et l'abonnement météo | M1 |
| `qml/helpers/WeatherRules.js` | nouveau : les décisions pures de la météo (testées par node) | M1 |
| `qml/widgets/Weather.qml` | vue sur la source | M1 |
| `qml/pages/nextcloudcalendar/AgendaMerge.js` | nouveau : comptes et fusion, bibliothèque pure testée par node | M2 |
| `qml/components/AgendaFeed.qml` | nouveau : la vue d'agenda partagée, sans visuel | M2 |
| `qml/helpers/AgendaSnapshot.qml` | nouveau : la copie d'événements, lue et écrite par la page et les feeds | M2 |
| `qml/widgets/Event.qml` | vue sur `AgendaFeed` (delegates inchangés) | M2 |
| `qml/pages/NextcloudCalendar.qml`, `qml/pages/nextcloudcalendar/Settings.qml` | appellent `AgendaMerge` et `AgendaSnapshot` (trois copies du même code retirées) | M2 |
| `qml/pages/nextcloudcalendar/NextcloudCalendarModel.qml` | `upcoming()` rend aussi le compte de l'événement, pour le filtre | M2 |
| `qml/Main.qml` | 6 clés de réglages | M3 |
| `qml/pages/Today.qml` | nouveau | M3 |
| `qml/pages/today/Settings.qml` | nouveau | M3 |
| `qml/PagesSetup.qml` | une entrée de catalogue | M4 |

Classe **B** (quatre fichiers existants touchés dont deux très visibles :
l'accueil et son widget Météo). Réversibilité : chaque section est derrière un
`Loader` et un booléen ; retirer la page du catalogue la fait disparaître sans
rien casser d'autre. Le lot météo (A) est **réversible séparément** : il peut
être livré et validé avant que la page existe.

## 9. Découpage proposé (dans l'ordre)

1. **M1 — source météo partagée — fait** (29 décembre), widget comporté comme
   avant (conteneur de démonstration + appareil).
2. **M2 — `AgendaFeed` extrait — fait** (29 décembre), widget Agenda inchangé à
   l'œil, sonde `agenda-feed-check.sh` verte dans les deux images.
3. **M3 — page + réglages**, avec les sections déjà disponibles une par une
   (agenda, puis appels/messages/favoris, puis météo horaire quand §7 est mesuré)
   — les favoris sont sortis de la page le 29 décembre, après le premier
   lancement sur l'appareil (§2).
4. **M4 — catalogue, visite guidée, traduction, documentation utilisateur.**

## 10. Questions et décisions du mainteneur

| # | Question | Ce que ça change |
|---|---|---|
| Q1 | Ordre des sections réglable, ou fixé ? | un conteneur ordonnançable ou quatre sections empilées |
| Q2 | Une section masquée doit-elle se rafraîchir quand même ? | décide si la page peut réveiller le moteur pour des données qu'elle ne montre pas (et donc consommer pour rien) |
| Q3 | Que dit la page quand la journée est vide ? | « Journée libre » est une affirmation ; proposer d'activer des sections en est une autre |
| Q4 | Filtre `todayNextcloudCalendars` (une case par agenda Nextcloud) ou « ce qui est configuré est affiché » ? | une clé et dix lignes de filtre en plus, contre une promesse de la spec non tenue |
| Q5 | La sélection des agendas du téléphone est-elle commune au widget Agenda de l'accueil ou propre à la page ? | un réglage partagé (un seul état) ou un réglage de plus (deux vues qui peuvent différer) |

**Réponse du 29 décembre à la première question posée** : l'utilisateur doit
pouvoir « choisir parmi les agendas d'Ubuntu Touch et ceux de la page Nextcloud
Calendar », et gérer les abonnements **dans la page de réglages de
l'Aujourd'hui**, dont chaque élément (Agenda, Météo…) est optionnel.

**Décisions reçues le 29 décembre (les questions sont closes)** :

| # | Décision | Ce que le design en tire |
|---|---|---|
| Q5 | **Réglage propre à la page.** La sélection des agendas du téléphone n'est **pas** `selectedCalendarIds` (`Main.qml:949`), qui reste le réglage du widget de l'accueil. | une clé nouvelle, `todayCalendarIds`, lue par la page ; `selectedCalendarIds` reste celui du widget. **Conséquence assumée** : deux vues des mêmes événements peuvent légitimement différer — ce n'est plus une « divergence silencieuse » puisque c'est le choix, mais les réglages doivent le dire (« cette sélection est propre à la page Aujourd'hui »), sinon l'utilisateur croira avoir caché un agenda partout. Le §10 proposait l'inverse ; la variante décrite ici est celle retenue |
| Q4 | Suit Q5 : le filtre Nextcloud est **lui aussi propre à la page** (`todayNextcloudCalendars`), appliqué **dans la page**, pas dans `NextcloudCalendarModel`. | la page Calendrier Nextcloud continue d'afficher tout ce qui est configuré ; l'énoncé du §4 (« la case s'applique dans le modèle ») ne tient plus, c'est cette ligne qui le remplace |
| Q1 | **Ordre réglable par l'utilisateur.** | une clé d'ordre (`todaySectionOrder`, liste de noms de sections) + une façon de réordonner dans les réglages ; la page lit l'ordre au lieu de l'écrire en dur. Le lanceur a déjà un réordonnancement de pages (`qml/Pagemanagement.qml`) : prendre le même geste plutôt qu'en inventer un |
| Q2 | **Une section masquée ne se rafraîchit pas**, mais son cache reste ; le cycle est celui par défaut des réglages de l'accueil (`settings.dataRefreshMinutes`), ou manuel. | la page ne `register` une clé que pour les sections affichées (même contrat que la source météo : pas de vue, pas d'abonnement, `docs/ARCHITECTURE.md` §8.1) ; « vider le cache » d'une section masquée reste possible |
| Q3 | **Une journée vide affiche le bilan** : « 0 rendez-vous, 0 appels, 0 messages… ». | la ligne de compteurs est permanente, pas un état vide : `EmptyStateMessage` ne sert que si **toutes** les sections sont masquées, et ne dit jamais « journée libre » |
| 5 | « Gérer les abonnements » = **activer / désactiver** chaque section, avec une aide **« ? »** par ligne. Pas de création ni d'édition de compte depuis cette page. | chaque ligne de réglage porte un bouton d'aide qui dit ce que la section lit, d'où vient la donnée (agenda du téléphone, Nextcloud, journal d'appels…), et ce qu'elle coûte (une requête à la période). Créer un compte Nextcloud reste dans les réglages de la page Calendrier Nextcloud |
| 3 | **Avoir une heure fiable** pour l'échelle horaire : la mesure du §7 est faite avant d'afficher des heures. | la sonde `DEBUG_MODE` du §7 a rendu (UTC sans `Z`, 29 décembre) et a été retirée ; la page convertit avant d'afficher et le test des pures reçoit le cas de la bascule de jour (M3.0) |
| 6 | **Autonomie vis-à-vis de l'accueil** (précision du 29 décembre) : tous les widgets de la page Home désactivés, la page montre quand même ses informations. | aucune section ne lit `widgetVisible*` ; la page monte ses propres composants ; `AgendaFeed` porte le démarrage du modèle (comptes, copie par `AgendaSnapshot`, abonnement) pour toute vue d'agenda ; chaque feed s'inscrit une fois et se désinscrit à sa destruction — plusieurs abonnés à `calendarKey` sont sans danger, tous rafraîchissent le même modèle partagé (§4 point 4). Mesuré par `agenda-feed-check.sh` ; vérifié à l'écran sur un profil sans widget au lot M3 (tâches M3.8, M5.6) |
| 7 | **Réglages par origine, affichage mêlé sans doublon et sans origine affichée** (précisions du 29 décembre) : les réglages distinguent les calendriers du téléphone de ceux de Nextcloud ; la liste du jour montre l'ensemble des événements de tous les calendriers cochés, un doublon (même heure, même nom) une seule fois, sans indiquer l'origine d'un événement. | §5 : deux groupes nommés dans les réglages, une seule liste à l'affichage (§4 points 5 et 6) ; `AgendaMerge.mergeEvents` reçoit `dedupe`, faux par défaut (widget inchangé), vrai pour la page ; testé par node. Le delegate de la page ne lit pas `source`. La sélection Q5/Q4 reste le seul filtre : « tous les calendriers » veut dire tous les calendriers **cochés**, des deux origines |

## 11. Vérifications prévues (les quatre niveaux, jamais confondus)

- **Compilation** : les deux frameworks (`ubuntu-touch-24.04-1.x`, cible 20.04),
  amd64 et arm64, puis `tools/debug/qml-compile-check.sh` (les imports sont
  résolus par cette sonde, c'est elle qui voit un module absent avant l'appareil).
- **Tests** : `node tools/tests/run.mjs` (les décisions pures — fusion, tri,
  filtre de fenêtre, filtre de calendars — vont dans une bibliothèque `.pragma
  library` et sont testées là, pas dans la page) ; `tests/run.sh` inchangé (aucun
  C++ touché) ; `tools/debug/connections-syntax-check.sh` (les handlers
  `Connections` en forme Qt 5.12).
- **Sonde** : `tools/debug/agenda-feed-check.sh` (**écrite au lot M2**, 24
  contrôles dans les deux images, mutant sans démarrage refusé) — avec un faux
  `NextcloudCalendarModel` et le vrai `DataSync`, elle vérifie que `AgendaFeed`
  collecte et développe les comptes, remet la copie au modèle avant les comptes,
  ne réécrit pas la copie relue, rend un modèle vide sans lever quand le modèle
  n'est pas configuré, et s'inscrit une fois à `calendarKey` (deux feeds → deux
  entrées, 0 et clé rendue au dernier départ). La moitié `QtOrganizer` n'est
  pas atteignable dans l'image (pas de fournisseur) : la sonde le dit dans son
  rapport.
- **Desktop** : les scénarios météo (04) et Nextcloud (03/09) de l'outillage de
  démo, plus une page « Aujourd'hui » ajoutée au profil de démonstration.
- **Autonomie vis-à-vis de l'accueil** (précision du 29 décembre) : un profil où
  **tous** les `widgetVisible*` sont faux — et, pour le cas le plus dur, la page
  Calendrier Nextcloud jamais ouverte — la page montre agenda, météo, appels et
  messages, et le journal montre l'abonnement météo pris par la vue
  de la page (une ligne) sans seconde inscription à `calendarKey`. La réciproque
  se vérifie aussi : page Aujourd'hui absente et widgets d'accueil désactivés →
  aucune ligne `DataSync: subscription weather`.
- **Capture de la page entière, obligatoire pour toute mise en page.** Aucune
  des vérifications ci-dessus ne voit deux sections qui se dessinent l'une sur
  l'autre : la sonde de compilation charge le fichier et ne pose rien à l'écran,
  `node tools/tests/run.mjs` ne connaît que les règles pures. Le lot M3 l'a payé
  le 29 décembre : `Today.qml` faisait dépendre la hauteur d'un hôte de
  `sectionLoader.item.height` **et** ancrait la `Loader` avec `anchors.fill` sur
  cet hôte, donc la hauteur de l'item venait de l'hôte qui venait de l'item ; le
  cycle s'installait sur des hauteurs partielles et l'appareil rendait agenda,
  météo et favoris empilés. La règle est maintenant écrite dans le fichier : un
  hôte prend `sectionLoader.height`, la `Loader` n'ancre rien, et la largeur est
  **re-liée** (`Qt.binding`) à la colonne, pas assignée (une assignation gèle la
  largeur et survit mal à une rotation).
- **Appareil** : les sections une à une, le glissement (aucune perte de
  fluidité, aucune page voisine cassée), l'affichage hors ligne (mode avion), et
  la mesure du §7.


## 12. Le jour en tableau, la semaine en liste (demande du 29 décembre au soir)

Le mainteneur a demandé, sur l'appareil : une icône, la température, **la force
du vent et son orientation, l'humidité** ; **l'heure en en-tête** ; **la ville une
seule fois** dans le titre ; **une petite icône à la fin du titre** pour basculer
la journée en semaine (le jour courant, puis les six suivants) ; **la colonne de
l'heure en cours plus marquée** ; et, **si la largeur ne suffit pas pour que ce
soit lisible, la météo a un scroll vertical**.

### 12.1 Où sont les décisions : toutes dans la bibliothèque pure

| Règle (`qml/helpers/WeatherRules.js`) | Ce qu'elle rend |
|---|---|
| `stepMinutes(stamps)` | le plus petit écart entre deux horodatages de la réponse, `0` si elle n'est pas mesurable. La précision **réelle** du service, pas une hypothèse de trois heures |
| `allowedSliceCounts(step)` | les découpages qui ont un sens : diviseurs de 24 dont la tranche contient un nombre entier de relevés. Des données de trois heures donnent 1, 2, 4, 8 — jamais six colonnes de quatre heures, qui dessineraient une lecture comme si elle couvrait une fenêtre qu'elle ne couvre pas |
| `sliceDay(slots, count, startHour, endHour, nowMs)` | une colonne par tranche : heure d'ouverture (`hour`/`minute` déjà convertis), température moyenne, **vent le plus fort avec son orientation**, humidité moyenne, icône et mot du relevé le plus près du milieu de la tranche, `count`, `past`. Les tranches sans relevé tombent ; `endHour <= startHour` retombe sur la journée entière ; un `count` invalide retombe sur 8 |
| `weekDays(entries, nowMs, tz, dayOffset, maxDays)` | une rangée par jour local : `dayUtcMs` (l'instant **réel** de minuit local), `tempMin`/`tempMax`, icône et mot du milieu du jour, vent le plus fort et son orientation, humidité moyenne, `count` |

**Un défaut trouvé par les tests, pas par la page.** `past` comparait un
`localMs` décalé (ses champs UTC portent l'heure locale) avec un `nowMs` réel :
hors UTC, une tranche s'atténuait **une heure trop tard**. La règle garde
maintenant **deux minuits** — `dayStartLocalMs` pour les étiquettes,
`dayStartUtcMs` pour `past`. Aucune capture en fuseau UTC n'aurait vu cela.

### 12.2 Le tableau du jour

Le titre porte la ville **une seule fois** (c'est elle qui dit de quel ciel
parlent les colonnes), puis le mot du ciel actuel, puis la bascule jour/semaine à
l'extrémité droite. Cette ligne est **ancrée**, pas une `Row` : le texte du milieu
doit se raccourcir (`elide`) plutôt que pousser la bascule hors de l'écran, et un
en-tête qui déborde est précisément le défaut que cette page a déjà payé le
29 décembre. L'icône de bascule dit vers quoi on va — `calendar` quand la journée
est affichée, `clock` quand c'est la semaine (les deux existent dans le thème de
l'image, vérifié le 29 décembre ; `view-calendar`, `view-daily` et
`clock-symbolic` **n'y sont pas**).

Chaque colonne est un `Rectangle` de `columnWidth` : l'heure en gras si c'est la
tranche traversée, le dessin, la température, le vent sous forme de **flèche** et de
force (`WindArrow.qml`, depuis le 30 décembre : « remplacer le texte de la direction
du vent par des fleches » — trois lettres dans une colonne de `gu(4)` se lisent en
traduisant, une flèche se lit d'un coup d'œil), l'humidité. La colonne traversée
reçoit le traitement de la colonne « maintenant » du guide TV
(`qml/pages/TvGuide.qml`) : fond `#26E95420`, liseré `#E95420`. Une tranche passée
reste **visible** et atténuée (`opacity: 0.45`) : « il a plu ce matin » est une
information.

Le dessin de la flèche est décidé par la règle pure `WeatherRules.windArrowRotation`
: le code du service dit **d'où** le vent vient, une flèche pointe **où va l'air**,
donc au cap à l'envers (`S` ne tourne pas, `N` fait demi-tour, `SW` part de 45
degrés à droite). Un code inconnu ou absent répond `null` et la vue ne dessine rien
: une direction inventée sur une colonne se lirait comme une relevée réussie. Le
fichier se dessine avec quatre `Rectangle` — pas un caractère `\u2191` (rien n'a
vérifié que la police des deux images porte ce codepoint), pas un `Canvas` (une
surface de peinture par colonne, 24 au réglage le plus large), pas un asset (il ne
pourrait pas suivre l'encre du thème, et les SVG du service portent leur `#000000`).

`TodayRules.nowSlotIndex` donne la colonne à mettre à part : le premier créneau
non passé, `-1` quand tout le jour est derrière nous — surligner une colonne finie
serait mentir, la rangée garde donc ses heures.

### 12.3 Une colonne ne descend jamais sous ce qui se lit : la journée déborde

`columnWidth` est la part qui revient à une colonne, **jamais moins que**
`minColumnWidth` (`gu(4)` depuis le 30 décembre : la ligne la plus longue d'une
colonne est le vent, flèche plus force, devant « 14:00 »). Quand les colonnes ne
tiennent plus dans la section, c'est la journée qui déborde et que le doigt **glisse**
horizontalement (`scrollsHorizontally`, `Flickable` borné) — ce que le mainteneur a
demandé sur l'appareil le 30 décembre : « il devrait y avoir un scroll horizontal
permis pour toutes les voir ».

Cela remplace le **repli vertical** décidé le 29 décembre par la même mesure : avec
un plancher, la largeur où les colonnes n'étaient pas lisibles n'existe plus, donc
la liste verticale n'avait plus où se déclencher. Le bloc n'est pas perdu — il
vivait dans le commit `6271c20`, avec ses contrôles. Un `Flickable` vertical dans
une page qui est déjà un défilement vertical est de plus un geste équivoque sous le
pouce : le jour se lit donc **uniquement** à l'horizontale. Seule la largeur
**mesurée** décide du glissement, jamais une taille d'écran ; deux tranches dans une
section de `gu(30)` ne glissent pas et prennent toute la place.

### 12.4 La semaine

Une rangée par jour, **le jour affiché en colonne de gauche** et mis à part comme
la colonne « maintenant » de la vue journalière ; les mêmes mesures que la
journée. La réponse gratuite couvre environ cinq jours : une semaine de sept
rangées est donc normalement **cinq** rangées. `weekDays` rend ce manque par
omission — jamais une journée inventée — et la page le dit quand le jour demandé
est hors de la réponse (« The forecast does not cover that day. »), une rangée
vide se lisant comme une panne.

### 12.5 Le jeu d'essai : 24 h lisibles

`qml/widgets/weather/assets/demo-forecast.xml` a été recoupé (générateur
`toolKit/demo/make-demo-forecast.py`, relisible et re-exécutable) : le premier jour
local de Paris y est répondu **à l'heure**, 24 entrées de `2029-12-31T23:00Z` à
`2030-01-01T22:00Z`, avec vent, orientation, humidité et ciel variés ; les quatre
jours suivants restent à trois heures, la forme réelle de la réponse gratuite, là
où la frise « prochains jours » du widget compte une entrée par jour. C'est le jeu
qui permet de montrer une journée montée **de 06:00 à 21:00** en 24 colonnes, et
le pas mesuré par `stepMinutes` y vaut 60 — donc `allowedSliceCounts` y propose
tous les découpages, alors qu'une réponse de trois heures n'en propose que quatre.

### 12.6 Contraste sur les deux thèmes

Les SVG du service sont à l'encre noire (mesure du 29 décembre : 30 occurrences de
`#000000` sur 18 fichiers) ; sur un thème sombre ils ne dessinaient rien. Le device
existe déjà dans le widget (`qml/widgets/Weather.qml:144`) : un `ColorOverlay` de
`launchermodular.settings.textColor`. Il est posé sur **chaque** dessin de la
section (titre, chaque colonne, chaque rangée), et tout le texte de la section et
de ses réglages utilise cette encre ou `launchermodular.backgroundTextColor` —
aucun noir codé en dur, donc les captures de validation se font sur les **deux**
thèmes.

### 12.7 Cadrage des sections

Les quatre sections sont des **cartes**, faites **une fois** dans le délégué de
`qml/pages/Today.qml` (`radius: units.gu(0.6)`, fond `#14FFFFFF`, liseré 1 px
`#E95420`), d'après `qml/pages/nextcloudcalendar/Settings.qml:388-420`. Le titre
reste dans chaque fichier de section (les widgets de l'accueil affichent déjà le
leur) et passe à `gu(2)` en gras, la taille des titres des réglages du calendrier.
La hauteur de la carte se lit sur la `Loader` (+ deux marges), **jamais
l'inverse** : la boucle hauteur-du-contenu / ancres est le défaut du 29 décembre,
et un cadrage fait avec `anchors.fill` l'aurait réintroduite.

### 12.8 L'en-tête de journée et le déplacement du temps

`qml/pages/Today.qml` porte `property int dayOffset` (0 aujourd'hui, −1 hier,
1 demain) et une ligne « flèche, date complète, flèche, icône `calendar-today`
au bout droit quand on n'est pas aujourd'hui ». C'est un `Item` avec ancres, pas
un `Row`, et **haut d'une seule ligne de date** (`dayLabel.implicitHeight`) :
le retour à *Today* était un `Button` textuel, plus haut que la date, qui
apparaissait au changement de jour et poussait toute la page vers le bas
(signalé sur l'appareil le 30 décembre). L'icône est là en permanence (masquée,
pas retirée) et la date reste sur une ligne, élidée (`elide`, `maximumLineCount: 1`)
plutôt que repliée : aucun geste sur le jour ne déplace plus la page. La date est
calculée avec `setDate`, seul chemin qui
traverse un changement d'heure d'été (un jour de 23 ou 25 heures) ; une addition de
millisecondes décalerait d'une heure un jour de transition.

`dayOffset` est **injecté** dans les sections qui déclarent la propriété (l'agenda
par `AgendaFeed.dayOffset`, la météo par `WeatherSection.dayOffset`, les appels et
les messages par `dayOffset` + `dayScoped`), et cette existence est vérifiée avant
d'écrire : atteindre une propriété absente ne lève rien et laisserait la page
travailler sur une valeur fausse (`docs/KNOWN_ISSUES.md` §2.21). Jusqu'au
30 décembre, les appels et les messages restaient l'historique récent de l'accueil
et le fichier le disait ; la demande du 30 décembre (§13) a supprimé cette
exception.

Ce qu'une fenêtre passée **peut** montrer est borné par les fournisseurs : le
téléphone et le cache Nextcloud n'ont été cherchés qu'à partir d'aujourd'hui, donc
un jour antérieur liste ce que les modèles tiennent déjà — c'est dit ici et dans
le fichier, pas masqué par un faux jour vide.

## 13. Rien sur la page ne décrit un autre jour que celui de l'en-tête (demande du 30 décembre)

Le mainteneur a demandé, après la livraison de l'en-tête : « L'agenda, les appels
et messages doivent être uniquement ceux du jour choisi. Si le jour choisi n'est
pas aujourd'hui alors dans l'encadré météo, il ne faut pas mettre en surbrillance
une colonne en particulier. » Deux règles, appliquées chacune là où la décision
se prend.

### 13.1 L'agenda ne couvre plus qu'un jour

`qml/pages/today/AgendaSection.qml` passe `days: 1` à son `AgendaFeed` : la page
montre la journée écrite dans son en-tête, jamais les suivantes. La clé
`todayAgendaDays` (réglée de 1 à 31) et son groupe « Calendar window / Days shown »
sont retirés avec cette règle, ainsi que la propriété dans le bloc `settings` de
`Main.qml` ; le texte vide ne dit plus « dans les %1 prochains jours » mais
« Nothing scheduled on this day. ». Le widget Event de l'accueil n'est pas touché :
il garde sa propre fenêtre (`limiteDaysWidgetEvent`).

Une borne est **commune au widget depuis toujours** et n'a pas été changée ici :
`AgendaMerge.dayBaseline` ouvre la fenêtre à **00:01** et `windowEnd` la ferme
24 h plus tard, donc un événement entre 00:00 et 00:01 du jour choisi manque, et
un événement posé exactement à 00:01 du lendemain y entre. Corriger la base
changerait la liste du widget d'accueil, ce que cette page ne décide pas ; c'est
signalé au mainteneur plutôt que corrigé en passant.

### 13.2 Les appels et les messages suivent le jour, par les événements

`qml/widgets/Lastcall.qml` et `qml/widgets/Lastmessage.qml` gagnent deux
propriétés : `dayScoped` (faux par défaut) et `dayOffset` (0). La page les met à
vrai et y injecte son décalage (`qml/pages/Today.qml`, même précaution sur
l'existence de la propriété) ; la page d'accueil ne dit rien et garde donc sa
liste récente, ligne pour ligne comme avant.

Quand `dayScoped` est vrai, la liste vient d'un `HistoryEventModel` filtré par
`HistoryIntersectionFilter` sur les bornes du jour (`TodayRules.historyDayRange`,
sous test dans `tools/tests/todayrules.test.mjs`) ; le `HistoryThreadModel`
d'origine reste vivant comme source des noms (un événement ne porte pas les
participants : mesure du 30 décembre dans le container de demo, `participants` y
est vide pour un SMS, et `senderId` vaut `self` ou un `tel:`). Les deux modèles ne
se ressemblent pas : un événement donne `threadId`, `senderId`, `textMessage` et le
`contactId` d'un appel, une conversation donne `threadId` et des participants en
**numéros nus** (`["33612345678"]`). Le délégué construit `tel:///…` et
`message:///…` avec cette chaîne : une ligne de jour prend donc ses participants à
la conversation, et le repli sur l'événement **retire `tel:`** — sinon le lien
deviendrait `tel:///tel:+…`.

**Pourquoi filtrer les événements et non les conversations** : une conversation ne
connaît que son dernier événement (`threads.lastEventTimestamp`), donc un contact
qui a appelé le jour choisi et a rappelé après n'apparaîtrait pas ce jour-là. La
sonde l'a mesuré (`tools/debug/history-day-check.sh`) : le même filtre posé sur le
modèle de conversations a rendu les lignes du surlendemain pour la veille, **comme
si le filtre n'avait jamais été appliqué** — un autre raison de ne pas le faire.

Deux mesures de bas étage comptent ici, toutes deux du 30 décembre dans les deux
images :

- les horodatages du journal sont comparés **en heures locales** (le daemon écrit
  l'heure locale, la comparaison est une comparaison de chaînes) : les bornes sont
  donc écrites `yyyy-MM-dd HH:mm:ss` avec les champs locaux, pas en UTC ;
- `HistoryFilter {}` — le filtre vide des widgets — **ne rend aucune ligne** sur un
  `HistoryEventModel`. C'est pour ça que les widgets gardent leur modèle de
  conversations non filtré quand la page ne réclame pas de jour, et que les bornes
  du modèle de jours sont vidées (`""`) tant que `dayScoped` est faux : la page
  d'accueil ne demande alors au daemon qu'un ensemble vide.

### 13.3 Pas de surbrillance sans « maintenant »

`TodayRules.highlightedIndex(index, dayOffset)` rend `-1` dès que `dayOffset` n'est
pas 0 (et pour tout index qui n'est pas un nombre positif). `WeatherSection` l'utilise
deux fois : `nowIndex` pour la colonne traversée (la vue jour) et `weekNowIndex`
pour la première rangée (la vue semaine, qui est le jour affiché). Le surlignage,
le liseré et le gras de la semaine ne comparent plus `index === 0` mais
`index === weekNowIndex` : un jour qu'on est allé chercher à gauche ou à droite de
l'horloge n'a pas de « maintenant », et écrire Maintenant sur une colonne déjà
vécue serait un mensonge — la journée garde simplement ses heures.

### 13.4 Ce qui vérifie ce lot

| Niveau | Ce qui tourne | Ce que ça prouve |
|---|---|---|
| Nœud (`node tools/tests/run.mjs`) | `todayrules.test.mjs` | `highlightedIndex` (0 seul surligné), `historyDayRange` (bornes locales, changement d'heure, date illisible) |
| Sonde QML (`tools/debug/weather-section-check.sh`) | 41 contrôles, six mutants | aucune colonne et aucune rangée surlignée un autre jour, et les deux règles refusées chacune par son mutant |
| Sonde QML (`tools/debug/history-day-check.sh`, nouveau) | 15 contrôles par image | ce que le filtre de jour rend vraiment, jour par jour, comparé à SQL, sur les deux cibles |
| Build | `clickable build --arch amd64` sur les deux frameworks, `qml-compile-check.sh` dans les deux images | les fichiers compilent avec les imports résolus |
| Container de demo (24.04) | `clickable_debut_tool_kit` + `driver/scenario.py` | les quatre sections suivent le jour choisi, aucune rangée marquée le 31, les trois textes vides un jour sans activité, l'accueil inchangé |
| Appareil | à faire | le même geste au doigt, un vrai journal, et le jugement de l'œil (cibles tactiles des flèches, colonne unique en vue jour) |

## 14. L'en-tête se vise à pouce, le jour se nomme, et la journée liste ses alarmes (retours du 30 décembre)

Quatre retours du mainteneur, le 30 décembre, après la tournée sur l'écran :

> rendre la zone sensible des chevron < > un peu plus large et augmenter l'écart
> à droite entre > et l'icône d'aujourd'hui. Indiquer le jour « Mercredi - 30
> déc. 2026 » à la place de « Today - 30 déc. 2026 », pareille pour
> « Tomorrow… ». Pour les jours autres que le jour actuel ne pas mettre la ligne
> nb event, nb calls, nb messages. Pour la date du jour revoir la ligne nb event,
> nb calls, nb messages en remplaçant le text par les icônes. Sur la page Today
> et dans les settings, ajouter la possibilité de lister les alarmes du jours.

### 14.1 Une zone, pas un dessin

Ce qui se touche n'était pas ce qui se voit : le MouseArea de chaque flèche
`remplissait l'icône` plus `0.6gu` tout autour, soit `gu(3.2)` de large sur une
ligne de date. Le correctif est structurel et non pas un réglage de marge :

```qml
Item {                       // la zone : gu(4) sur toute la hauteur de l'en-tête
    Icon { anchors.centerIn: parent }   // le dessin : gu(2), comme avant
    MouseArea { anchors.fill: parent }
}
```

C'est le patron déjà employé pour les chevrons de réordonnancement des réglages
(`pages/today/Settings.qml`), donc rien de neuf à apprendre ni à l'écran ni dans
le code. Trois conséquences écrites ici parce qu'elles sont des décisions :

* **la hauteur de l'en-tête devient `max(hauteur de la date, gu(3))`**, et elle
  reste constante. Le lot du 30 décembre avait enlevé un bouton qui faisait
  sauter la page ; cette hauteur nouvelle ne dépend d'aucun état, donc le geste
  ne déplace toujours rien ;
* **la zone « aujourd'hui » est masquée, jamais retirée** : sa largeur reste
  prise dans la ligne que le jour soit celui de l'horloge ou non, et l'écart de
  `gu(2)` d'avec la flèche `>` est le même dans les deux cas ;
* `gu(2)` d'écart, ce n'est pas un goût : les deux zones voisines font `gu(4)`
  chacune et se touchent par leurs bords, donc un contact entre les deux est
  attribué, et le mainteneur demande que ce soit à la flèche.

### 14.2 Le jour se nomme, il ne se compte plus

`shownDayLabel` rend `Qt.formatDateTime(shownDay, "dddd")`. Deux choses suivent :

* *Today / Yesterday / Tomorrow* sortent de la page. La ligne porte déjà la date
  complète (`dd MMM yyyy`), et le nom du jour dit où l'on est dans la semaine —
  ce que cherche un coup d'œil sur une journée. Le jour de l'horloge n'est pas
  pour autant sans marque : l'icône `calendar-today` n'apparaît que les autres
  jours, et la météo encadre la colonne traversée (`TodayRules.highlightedIndex`
  rend `-1` ailleurs, §13.3) ;
* `dddd` est écrit par Qt **dans la locale du système**, ce n'est pas une chaîne
  `i18n.tr` : « Mercredi » sur un téléphone réglé en français, sans rien
  déclarer à Weblate. En contrepartie, le nom du jour ne suit plus la langue du
  launcher quand les deux diffèrent — cas rare, et c'est la locale du téléphone
  qui gouverne toute l'heure affichée.

### 14.3 Le bilan d'une journée vide : des icônes, et seulement aujourd'hui

Deux décisions distinctes, toutes deux prises à l'écran :

* la ligne ne paraît que sur le **jour de l'horloge** (`showBilan` répond `false`
  dès que `dayOffset !== 0`). Un bilan, c'est la réponse à « ce jour est-il vide ? » ;
  posé sur un jour atteint avec les chevrons, il répond d'un jour que les cartes
  détaillent déjà trois lignes plus bas, et une rangée de zéros sur un jour
  ancien se lit comme une panne ;
* chaque partie devient **une icône et un nombre** (`event`, `alarm`,
  `call-start`, `message`), les mêmes que les titres des cartes sous la ligne :
  la ligne et les cartes parlent des mêmes quatre choses. Aucun nom d'icône
  nouveau n'est employé — tous sont déjà utilisés par ce fichier ou par
  `widgets/`. La phrase `i18n.tr` (`%1 events`, `%1 alarms`, …) survit dans
  `Accessible.name`, parce qu'une icône ne dit rien à une oreille.

### 14.4 La cinquième section : les alarmes du jour

`qml/pages/today/AlarmsSection.qml`, montée comme ses voisines (URL, carte,
`dayOffset` injecté, texte d'état vide) ; cinquième nom de
`TodayRules.DEFAULT_ORDER`, cinquième interrupteur des réglages, cinquième clé
`todayShowAlarms` du bloc `settings`.

* **ce qu'elle lit** : `AlarmModel` de `Lomiri.Components` — le modèle que lit
  déjà le widget `Alarm` de l'accueil (`widgets/Alarm.qml`), donc pas de deuxième
  implémentation et pas de dépendance nouvelle (`qml-module-lomiri-components`
  est déjà dans la liste des modules du paquet, `CMakeLists.txt:252`). Elle **n'écrit rien** : ni `save()`, ni `cancel()`
  hors des sondes de mesure ; la phrase « This page only reads » des réglages
  nomme maintenant l'horloge avec les calendriers et les journaux ;
* **ce qui décide si une alarme sonne le jour affiché** est pur, dans
  `TodayRules.alarmRingsOnDay`, et se lit en quatre règles : éteinte → jamais ;
  répétée dont le service a nommé des jours → le bit de ce jour (`lundi 1` …
  `dimanche 64`, `Daily 127`, valeurs des enums de l'image, vérifiées dans
  `plugins.qmltypes` des deux cibles) ; `AutoDetect` seul → tenu pour quotidien
  (hypothèse **écrite** : le service ne nomme rien, et cacher une sonnerie que le
  téléphone annoncera est plus grave qu'en lister une de trop) ; sinon —
  ponctuelle comprise — la date de l'alarme, au jour près ;
* **le `type` est regardé avant les bits**, et c'est une mesure qui l'a décidé :
  une alarme **ponctuelle** ressort du service avec `daysOfWeek` renseigné à son
  propre jour de semaine. Décider sur les bits seuls ferait sonner une ponctuelle
  toutes les semaines ;
* **l'heure affichée se lit sur `date`** : pour une répétée, le service y tient
  sa **prochaine occurrence** (mesure : une quotidienne de 04:00 posée le 30
  ressort datée du 31), donc l'heure de sonnerie est juste sans aucune
  réinterprétation ;
* **la liste d'une journée se lit du matin vers le soir**
  (`TodayRules.sortAlarmRows`). Le service répond dans l'ordre où les alarmes ont
  été écrites — mesure à l'écran : une carte lisait 18:30, 06:15, 09:25. Le tri
  se fait sur les **minutes locales**, non sur l'instant : la `date` d'une
  répétée est sa prochaine occurrence, parfois à une semaine, et ce que promet
  une ligne du jour, c'est la minute où le téléphone sonnera ce jour-là. Deux
  alarmes à la même minute sont départagées par le nom, pour que l'ordre ne
  dépende pas de la façon dont le service les a stockées ;
* **le jour lu est construit au moment de la lecture** (`dayToRead()`), jamais
  retenu dans une propriété dérivée : un gestionnaire `onDayOffsetChanged` qui
  lit une propriété calculée à partir de `dayOffset` voit le jour **d'avant**
  (mesuré dans les deux images, `tools/debug/derived-property-lag-check.sh`,
  `docs/KNOWN_ISSUES.md` §2.41). C'est ce qui faisait porter au jeudi les alarmes
  du mercredi ;
* la section **compte** pour le bilan de la page, comme l'agenda et les journaux :
  une alarme éteinte n'est pas comptée, elle ne sonnera pas.

### 14.5 Ce qui vérifie ce lot

| Niveau | Ce qui tourne | Ce que ça prouve |
|---|---|---|
| Nœud (`node tools/tests/run.mjs`) | `todayrules.test.mjs`, cinq cas nouveaux | `alarmRingsOnDay` sur les enums réels : eteinte, ponctuelle au jour près, répétée par bits (lundi / mercredi / dimanche / tous), `AutoDetect`, entrées sales ; et les cinq sections dans l'ordre, l'ordre enregistré qui reçoit les alarmes à sa fin |
| Mesure de couche (`docker exec` dans `lm-demo`) | quatre sondes ponctuelles | les valeurs des enums, le `daysOfWeek` d'une ponctuelle, `date` = prochaine occurrence, le refus d'une date passée, `refresh()` présent sur les deux images |
| Build / sonde QML | builds amd64 des deux frameworks, `qml-compile-check.sh` dans les deux images | la section nouvelle compile avec `AlarmModel` résolu, même contrôle sur les fichiers touchés |
| Mesure de moteur (`tools/debug/derived-property-lag-check.sh`, nouveau) | quatre rapports attendus par image | un gestionnaire lit la valeur **précédente** d'une propriété dérivée de son signal, dans les deux images ; et la sonde refuse une copie où la valeur revient fraîche |
| Container de demo (24.04) | journal d'alarmes seedé + `driver/scenario.py` | les alarmes du mercredi listées **du matin vers le soir**, celles du jeudi ailleurs, l'éteinte et la ponctuelle d'un autre jour absentes ; le nom du jour, l'en-tête ; la ligne d'icônes sur un jour vide, avec ses trois icônes et leurs zéros (l'agenda étant éteint dans ce container) ; les deux textes vides de la carte, selon que le téléphone porte ou non des alarmes |
| Appareil | à faire | viser les chevrons au pouce, le nom du jour en français, de vraies alarmes, la ligne d'icônes d'un jour vide |

