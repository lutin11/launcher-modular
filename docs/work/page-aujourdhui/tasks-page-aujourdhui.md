# Tâches — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · Design : `design-page-aujourdhui.md`
· **Aucune tâche commencée.**

Règles du chantier, rappelées parce qu'elles décident de l'ordre :

- **M1 est un prérequis** et se valide seul : il modifie le widget Météo de
  l'accueil, un écran que tous les utilisateurs voient.
- Les décisions **pures** (fusion, tri, fenêtres, filtres) vont dans une
  bibliothèque `.pragma library` testée par `node tools/tests/run.mjs`, pas dans
  la page.
- Chaque lot : builds **24.04 et 20.04**, amd64 **et** arm64 ;
  `tools/debug/qml-compile-check.sh` sur les deux images ;
  `tools/debug/connections-syntax-check.sh` ; `doc-line-drift.py --apply` puis
  `doc-line-check.sh` ; commit local (pas de push).
- Rien n'est dit « validé » sans dire à quel niveau : compilé, testé par un
  harnais, vu en desktop, vu sur l'appareil.

## M0 — décisions et mesures (avant code)

- [x] M0.1 Obtenir la réponse du mainteneur sur l'agenda. **Recue le
  29 décembre** : « choisir parmi les agendas d'Ubuntu Touch et ceux de la page
  Nextcloud Calendar », géré **dans les réglages de la page d'Aujourd'hui**.
  Cette réponse **créait une question** : la sélection des agendas du téléphone
  est un réglage **unique** existant (`Main.qml:949 selectedCalendarIds`), écrit
  ici-change le widget Agenda de l'accueil. **Q5 tranché le 29 décembre : réglage
  propre à la page** (`todayCalendarIds`), `selectedCalendarIds` n'est pas écrit
  par cette page (design §10, avec la conséquence assumée et la ligne d'info à
  prévoir dans les réglages). **M2 et M3.1 sont dégelés.**
- [x] M0.2 Trancher **Q1** (ordre des sections), **Q2** (rafraîchir une section
  masquée), **Q3** (état « journée vide »), **Q4** (filtre
  `todayNextcloudCalendars` ou « configuré = affiché »). **Reçus le 29 décembre** :
  ordre réglable par l'utilisateur ; une section masquée ne se rafraîchit pas et
  garde son cache (cycle par défaut des réglages de l'accueil, ou manuel) ; une
  journée vide affiche le bilan chiffré (« 0 rendez-vous, 0 appels, 0 messages… ») ;
  filtre retenu, propre à la page comme Q5. Consigné au §10 du design et dans
  `avancement-page-aujourdhui.md`, avec la section du design concernée.
- [x] M0.3 **Mesurer le fuseau des attributs `from`** de la réponse forecast
  (design §7). **Fait le 29 décembre sur l'appareil** (`72acb974`, clé du
  mainteneur), avec une ligne `DEBUG_MODE` temporaire qui n'imprimait que les
  trois premières valeurs `timefrom`, l'heure UTC et le décalage local — la
  sonde a été retirée du code après la mesure, le paquet installé n'est pas le
  paquet livré. **Résultat : l'UTC, sans `Z`** (le premier créneau est le bloc de
  3 h contenant l'heure UTC courante, pas l'heure locale). L'échelle horaire est
  donc débloquée, **à condition de convertir** : lire ces chaînes avec `new Date()`
  les traite comme locales et décale une seconde fois. Le fixture de
  démonstration n'a **pas** pu servir à cette mesure (il est journalier, figé en
  2030, séparateur espace — voir le §7 du design) ; le refaire à la forme réelle
  est la tâche M3.0 ci-dessous.

## M1 — source météo partagée (touche un écran existant)

- [x] M1.1 Écrire `qml/helpers/WeatherSource.qml` : les deux `XmlListModel`
  (actuel et prévisionnel), `weatherReady`, `weatherConfigured`, le mode démo,
  `attach()` / `detach()` comptés, et `""` comme `source` tant qu'aucune vue
  n'est attachée (pas de téléchargement pour personne). **Fait le 29 décembre.**
  Le comptage est une **liste de vues** (`attachedViews`), pas un entier : une vue
  qui s'attache deux fois ne laisse pas de dette qu'aucun `detach()` ne payerait.
  Les décisions pures sont dans `qml/helpers/WeatherRules.js` (`.pragma library`).
- [x] M1.2 Brancher `Main.qml` : exposé par `launchermodular.weatherSource`.
  **Fait le 29 décembre, avec un écart assumé** : pas de `Loader` — la source est
  instanciée directement, comme `snapshotStore`. Un `Loader` ne peut pas être
  « actif sur la présence d'au moins une vue » : c'est la source qui tient les
  attaches, il faudrait donc un objet déjà vivant pour les compter. Ce qui garde
  le réseau silencieux est la `source` vide des modèles, tenue par
  `WeatherRules.modelSource` et prouvée par le test M1.4. Écart consigné dans le
  design §3.
- [x] M1.3 Transformer `qml/widgets/Weather.qml` en **vue** de la source :
  suppressions des deux modèles locaux, lecture via la source, abonnement
  `weatherKey` conservé **au seul endroit qui le fait aujourd'hui** (pas un
  second abonné). **Fait le 29 décembre** : le widget ne contient plus ni modèle
  ni `register` ; `dataSync.register` sur cette clé n'existe qu'à
  `qml/helpers/WeatherSource.qml:95`.
- [x] M1.4 **Test** : `node tools/tests/` sur les décisions pures de la source
  (le comptage d'attaches, la règle « source vide sans vue »). **Fait** :
  `tools/tests/weatherrules.test.mjs`, 8 tests, dont la preuve que l'URL rendue
  est identique à l'expression inline d'avant le lot (matrice de villes, unités,
  locales). `node tools/tests/run.mjs` : **153 / 153**.
- [x] M1.5 Vérif **desktop** : scénario météo 04 de l'outillage de démo, widget
  identique à avant (ville, unité, langue, icônes, mode démo du tutoriel).
  **Fait le 29 décembre** sur le conteneur `lm-demo` (Qt 5.15.13) avec le faux
  OpenWeatherMap : le scénario tourne, puis le parcours est rejoué à la main sur
  profil remis à zéro (le scénario part d'un profil déjà guidé) — attente
  « pas encore configurée » sans requête, saisie de clé chiffrée, ville + icône +
  température, détail vent/humidité au toucher du widget, une seule ligne
  `DataSync: subscription weather`, puis `cle rendue` quand le widget est caché.
  Le mode démo du tutoriel n'a **pas** été re-validé à l'écran (il dépend du
  premier lancement guidé) : sa logique est inchangée et testée (`endpoint` en
  mode démo).
- [x] M1.6 Vérif **appareil** : le widget s'affiche, se rafraîchit à la période
  du moteur, et le journal ne montre aucun second abonné à `weatherKey`
  (`DEBUG_MODE` journalise le nombre d'abonnés dès qu'il dépasse 1). **Fait le
  29 décembre** (paquet arm64 installé sur `72acb974`, 24.04) : widget rendu avec
  des données réelles (capture), **un seul** `DataSync: subscription weather` par
  démarrage sur quatre démarrages, **zéro** ligne météo dans le journal quand le widget
  est masqué (`widgetVisibleWeather=false`, réglage restauré depuis une
  sauvegarde), aucune erreur QML. **Reste ouvert, consigné** : le rafraîchissement
  à l'échéance du moteur (période de 3 h, l'appareil n'a pas tourné jusque-là) et
  le détachement **à chaud** déclenché depuis la page de réglages de l'accueil —
  la page Accueil étant `keepAlive`, s'en éloigner ne détruit pas le widget, et le
  tap sur l'interrupteur n'a pas été placé ; ce chemin reste validé sur le
  conteneur de démonstration. Détail et pièges de mesure dans
  `avancement-page-aujourdhui.md`.
- [x] M1.7 Builds deux frameworks / deux arches + `qml-compile-check.sh` deux
  images ; commit. **Fait** : `ubuntu-touch-24.04-1.x` amd64 **et** arm64 rc = 0,
  `ubuntu-sdk-20.04` amd64 rc = 0 ; `qml-compile-check.sh` **90 fichiers / 0
  erreur** sur les deux images (`clickable/amd64-ut24.04-1.x-amd64` par défaut,
  `clickable/amd64-20.04-amd64` pour la seconde, chaque fois contre un arbre de
  construction du même framework), `helpers/WeatherSource.qml` compiles OK. Le
  build arm64 20.04 n'a pas été relancé (aucun changement dépendant de
  l'architecture, et la même source QML est compilée sur les deux images).

## M2 — fusion d'agenda extraite (`AgendaFeed`) — **fait le 29 décembre**

- [x] M2.1 Écrire la bibliothèque pure `qml/pages/nextcloudcalendar/AgendaMerge.js`
  (`.pragma library`) : fusion des deux moitiés (`mergeEvents`, `:138`), tri par
  `start`, bornes de fenêtre (`dayBaseline` `:114`, `windowEnd`), filtre
  `url|href` (`accountKey` `:105`), exclusion des entrées passées hors fenêtre.
  **En plus** de la tâche : `expandAccounts` (`:20`) et `collectAccounts` (`:83`),
  le même code recopié dans trois fichiers (`Event.qml`,
  `qml/pages/NextcloudCalendar.qml`, `qml/pages/nextcloudcalendar/Settings.qml`) ;
  les trois l'appellent désormais (`qml/pages/NextcloudCalendar.qml:172-178`,
  `:183` ; `qml/pages/nextcloudcalendar/Settings.qml:228`).
- [x] M2.2 **Test Node** `tools/tests/agendamerge.test.mjs` (14 tests) : fusion
  système+Nextcloud triée, moitié absente tolérante (tableau vide, pas
  d'exception), `allDay`, événements passés conservés mais repérables, filtre de
  calendars vide = tout, bornes exactes de fenêtre (00:00 exclu, 00:01 inclus,
  `from + days` inclus), limite appliquée après le tri (0 garde zéro), comptes
  (JSON prioritaire, historique, compte unique, JSON illisible toléré). Suite
  complète : **167/167**.
- [x] M2.3 Écrire `qml/components/AgendaFeed.qml` (sans visuel : `Item`
  invisible) : `Loader` de l'`OrganizerModel` (`active:
  Platform.hasCalendarFeature`, `:59`), `CollectionFilter` (`:51`), construction
  des comptes (`loadAccounts` `:160`), copie d'événements par
  `qml/helpers/AgendaSnapshot.qml` (nouveau, partagé avec la page Calendrier
  Nextcloud qui faisait le même travail en double ; `body()` `:23`, `persist()`
  `:36`), `NextcloudCalendarModel.configureAccounts`, abonnement `calendarKey`
  (`:189`) et désinscription à la destruction, `ListModel` résultat par
  `AgendaMerge.mergeEvents`, paramètres de vue `calendarIds`, `days`, `maxItems`,
  `nextcloudFilter`. **Exigence d'autonomie** : c'est `AgendaFeed` qui démarre le
  modèle (comptes + copie + abonnement) pour toute vue d'agenda. **Choix tranché
  sur l'inscription à `calendarKey`** : chaque feed s'inscrit pour lui-même et
  plusieurs abonnés sont sans danger, car chaque abonné rafraîchit le même
  `NextcloudCalendarModel` que toutes les vues lisent (`docs/ARCHITECTURE.md`
  §8.1, `qml/helpers/DataSync.qml:77-88`) — c'est la règle que le design §4
  point 4 avait surestimée, corrigée dans le même lot. Vérifié par la sonde (M2.5).
- [x] M2.4 `qml/widgets/Event.qml` est une **vue** d'`AgendaFeed` : le feed
  (`:15-19`), `updateModel()` relayé, delegates, hauteur et `EmptyStateMessage`
  inchangés. Aucun autre fichier ne lisait ses anciennes fonctions
  (`grep` avant/après). Rendu vérifié à l'écran : bureau (capture
  `m2-after-refactor`) et appareil (capture `m2-device-home`).
- [x] M2.5 **Sonde** `tools/debug/agenda-feed-check.sh` +
  `tools/debug/agendafeedprobe/main.qml` : un faux `NextcloudCalendarModel` (même
  interface, journal des appels) et le **vrai** `DataSync.qml` copié en
  `Engine.qml` (DEBUG_MODE neutre). **24 contrôles PASS** dans les **deux**
  images (`clickable/amd64-ut24.04-1.x-amd64`,
  `clickable/amd64-20.04-amd64`) : comptes collectés puis développés (2),
  `configureAccounts` appelé une fois, copie lue de `snapshotStore` et remise au
  modèle **avant** les comptes, legacy effacé, copie relue **non réécrite**,
  nouvel `cacheJson` **écrit** une fois, modèle trié/fenêtré/limité/filtré (le
  budget `maxItems` et le filtre `url|href` changés à chaud), **1 abonné**, 2 avec
  deux feeds, 0 et clé rendue au dernier départ, rafraîchissement réel passé par
  le moteur ; `configured` faux → modèle vide sans lever, fait quand même son
  entrée. **Mutant** (appel `loadAccounts()` retiré de `Component.onCompleted`)
  **refusé** (`configure-appels` à 0, 20 échecs). La moitié `QtOrganizer` n'est
  pas atteignable dans l'image (pas de fournisseur) : la sonde l'écrit dans son
  rapport.
- [x] M2.6 Vérif **desktop** (conteneur de démonstration, données CalDAV
  réamorcées depuis « maintenant » : les anciennes dataient d'avant le 29) :
  profil vierge (`CLEAN=1`), scénarios `01`, `02`, `03` rejoués en `--dry` →
  le widget **Événements** de l'accueil liste les événements Nextcloud du faux
  serveur, triés, dates sur changement de jour (capture `m2-after-03`, lisible).
  Puis faux serveurs **arrêtés**, relance à chaud → les mêmes événements restent
  affichés (capture `m2-warm-offline`) : la copie de `snapshotStore` est relue et
  rendue au modèle. Journal : `DataSync: subscription nextcloud-calendar`, puis
  `(2 abonnes, le dernier rafraichit)` quand la page Calendrier est chargée à
  côté (page + widget), aucune erreur QML. **Limite honnête** : le cas « profil
  sans aucun widget » se mesurera à l'écran avec la page Aujourd'hui (M3.8) ; ici
  la sonde M2.5 tient le feed seul, sans widget `Event` instancié.
- [x] M2.7 Vérif **appareil** (`72acb974`, 24.04, paquet arm64 installé) : le
  widget Événements rend les événements réels du téléphone, triés, dates et
  descriptions comprises (capture `m2-device-home`), journal : une seule ligne
  `DataSync: subscription nextcloud-calendar`, aucune erreur QML. **Non mesuré
  sur l'appareil** : la part Nextcloud mélangée à la part système sur ce compte,
  et la sélection `selectedCalendarIds` modifiée à la main (le code du filtre
  `CollectionFilter` est inchangé, seulement déplacé dans `AgendaFeed`).
- [x] M2.8 Builds `ubuntu-touch-24.04-1.x` amd64 **et** arm64 rc=0,
  `ubuntu-sdk-20.04` amd64 rc=0 ; `qml-compile-check.sh` 91 fichiers / 0 erreur /
  4 hors portée (`AgendaFeed` utilise le singleton, invisible à `QQmlComponent`,
  c'est la sonde dédiée qui le charge) dans les deux images ;
  `connections-syntax-check.sh` 0 inline ; `node tools/tests/run.mjs` 167/167 ;
  sonde M2.5 verte dans les deux images ; commit.
- [x] M2.9 **Dédoublonnage** (précision du 29 décembre) : option `dedupe` de
  `AgendaMerge.mergeEvents` — même heure de début et même libellé → une seule
  ligne, quelle que soit l'origine ou la moitié, occurrence système gardée,
  retrait avant la limite — et `AgendaFeed.dedupe` (faux par défaut : le widget
  `Event.qml` est inchangé ; la page le passera à vrai, M3.1). Six tests Node
  ajoutés (`agendamerge.test.mjs`, 20 tests ; suite **173/173**). Builds 24.04 et
  20.04 amd64 rc=0, `qml-compile-check.sh` 0 erreur, sonde `agenda-feed-check.sh`
  verte sur l'arbre reconstruit.

## M3 — la page

- [x] M3.0 Refaire le fixture de démonstration de la météo **à la forme réelle
  du service** (créneaux de 3 h, séparateur `T`, horodatages UTC relatifs au
  moment où le fixture est lu) : celui d'aujourd'hui est journalier, figé en
  2030, séparateur espace (`qml/widgets/weather/assets/demo-forecast.xml`), donc
  aucune validation de l'échelle horaire sur ce fixture ne prouverait quoi que ce
  soit (mesuré le 29 décembre, design §7). Le fixture doit couvrir le cas où un
  créneau **bascule de jour après conversion** (23:00 UTC à Paris), c'est
  exactement ce que la conversion a de fragile.
- [x] M3.1 `qml/pages/Today.qml` : en-tête standard, sections agenda / appels /
  messages / favoris derrière leurs `Loader` et leurs booléens, chaque section
  avec ses états (chargement, vide **avec la cause**, ancienne copie datée,
  échec visible). Section agenda : un `AgendaFeed` par vue avec `dedupe: true`
  (précision du 29 décembre : un événement de même heure et de même nom n'est
  montré qu'une fois), `calendarIds: todayCalendarIds`, `nextcloudFilter:
  todayNextcloudCalendars`, une seule liste mêlant les deux origines. **Le
  delegate ne montre pas l'origine** d'un événement (ni texte, ni badge, ni
  couleur ; précision du 29 décembre) : `source` reste dans le modèle, jamais
  affiché.
- [x] M3.2 Section météo : d'abord l'actuel ; l'échelle des 8 créneaux de 3 h
  **seulement après** M0.3 (fait le 29 décembre : l'heure est en UTC, donc la
  page convertit avant d'afficher — voir design §7).
- [x] M3.3 `qml/pages/today/Settings.qml` : les booléens de sections avec leur
  aide « ? » (ce que la section lit, d'où vient la donnée, ce qu'elle coûte —
  décision 5), la sélection des agendas **propre à la page** dans **deux groupes
  distincts et nommés** (précision du 29 décembre) : « Calendriers du téléphone
  (Ubuntu Touch) » pour `todayCalendarIds` et « Calendriers Nextcloud » pour
  `todayNextcloudCalendars` (une clé `url|href` par case, `AgendaMerge.accountKey`),
  chacun avec son état vide propre (« aucun agenda sur ce téléphone » ; « aucun
  compte Nextcloud configuré » + renvoi) ; l'affichage, lui, mêle les deux
  origines. L'ordre des sections (`todaySectionOrder`, geste repris de
  `qml/Pagemanagement.qml`), un accès direct aux réglages de la page Calendrier
  Nextcloud quand aucun compte n'est configuré. Pas de création de compte ici.
- [x] M3.4 Déclarer les nouvelles clés dans le bloc `settings` de `Main.qml`
  (règle 1 d'`AGENTS.md`) avec leur commentaire.
- [x] M3.5 Ne pas réveiller le moteur pour une section masquée : **Q2 tranché le
  29 décembre dans ce sens** (la section masquée ne se rafraîchit pas, son cache
  reste ; cycle par défaut `settings.dataRefreshMinutes` ou manuel). La page ne
  `register` donc une clé que pour les sections affichées.
- [x] M3.6 **Test Node** des décisions de la page qui sont pures (quelles
  sections sont montées selon les booléens et les capacités ; quel état de
  section pour quel âge de copie).
- [x] M3.7 Builds deux frameworks / deux arches + `qml-compile-check.sh` deux
  images + `connections-syntax-check.sh` ; commit.
- [x] M3.8 **Autonomie vis-à-vis de l'accueil** (précision du 29 décembre) :
  profil avec **tous** les `widgetVisible*` à faux et la page Calendrier
  Nextcloud jamais ouverte → la page montre agenda, météo (si ville + clé),
  appels, messages et favoris ; au journal, **un seul** abonnement météo (la vue
  de la page) et **une seule** ligne `subscriber`/`register` pour
  `calendarKey` ; réciproque : page Aujourd'hui absente et widgets d'accueil
  désactivés → aucune ligne `DataSync: subscription weather`. Desktop, puis
  appareil (M5.6).

**Résultat du lot M3 (écrit et validé le 29 décembre, commit local en fin de
tâche).** Par tâche, avec le niveau de preuve :

- **M3.0 — fait, avec un écart assumé.** `qml/widgets/weather/assets/demo-forecast.xml`
  est refait à la forme réelle du service : cinq jours × huit créneaux de 3 h,
  séparateur `T`, **sans `Z` ni décalage** (l'entête du fichier le dit et explique
  ce que chaque vue y lit). Écart : les horodatages restent **fixes en 2030**, ils
  ne sont pas relatifs à la lecture — le fixture sert au tutoriel guidé, dont les
  dates ne doivent jamais expirer, et un fichier XML statique ne peut pas se dated
  lui-même. La partie « relative à maintenant » est couverte ailleurs : le faux
  OpenWeatherMap du toolkit de démo, dont la réponse a dû être **corrigée dans le
  conteneur** (elle envoyait `20261229T150000Z`, une forme ICS qu'aucun service
  n'envoie — la copie de l'hôte, hors dépôt, n'est pas corrigée). Le cas « créneau
  qui change de jour après conversion » est couvert par les bornes de `daySlots`
  (à UTC+3, le créneau 21:00 UTC du fixture tombe le lendemain local) et par les
  tests, pas par une date du fixture.
- **M3.1 — fait.** `qml/pages/Today.qml` (294 lignes) : en-tête partagé (titre,
  recharge), `Flickable`, bilan chiffré en tête, sections montées par `Loader`
  **sur URL** (`source:`, jamais `asynchronous:` — la deadlock est mesurée sur
  N10), `AgendaFeed` avec `dedupe: true`, `calendarIds: todayCalendarIds`,
  `nextcloudFilter: todayNextcloudCalendars` ; le delegate de
  `qml/pages/today/AgendaSection.qml` **ne lit pas** `source`. Vu à l'écran :
  une seule liste mêlant les origines, « Groceries » au 29 déc. 18:00 (capture
  `m3e-today`).
- **M3.2 — fait.** `qml/pages/today/WeatherSection.qml` : l'actuel (ville, icône,
  température, mot du service) puis les créneaux du jour **converti** par
  `WeatherRules.daySlots` (heure écrite depuis `hour`/`minute`, jamais
  `Qt.formatTime` sur un instant non converti), créneaux passés gardés et grisés,
  largeur de tuile `min(gu(4), largeur partagée)` (mesuré en démo à 3 créneaux :
  partager la largeur dans tous les cas rend trois chiffres déconnectés), plus un
  bouton « régler la météo » quand ni ville ni clé — le seul chemin précédent était
  l'appui long sur un widget que l'utilisateur de cette page a justement éteint.
  Vu à l'écran : « Paris 11 °C / scattered clouds » et les tuiles aux heures UTC
  du service, sans double décalage.
- **M3.3 — fait.** `qml/pages/today/Settings.qml` (496 lignes) : un interrupteur
  et une aide « ? » par section (carte `CardDialog` rendue dans `overlay`, pas
  dans le contenu qui défile), réordonnancement par chevrons (`todaySectionOrder`),
  « jours d'agenda » (`todayAgendaDays`), et **deux groupes nommés** :
  « Calendriers du téléphone » et « Calendriers Nextcloud » (clé `url|href`),
  chacun avec son état vide et, côté Nextcloud, un renvoi vers les réglages de la
  page Calendrier. Vu à l'écran : carte d'aide ouverte, interrupteur qui masque la
  section météo sur la page, Weather passé avant Agenda par le chevron (captures
  `m3b-help4`, `m3c-woff`, `m3c-reorder`). **Non vu** : les cases des agendas du
  téléphone — le conteneur n'a **aucun** agenda EDS (`OrganizerModel` avec
  `manager: "eds"` rend `COLLECTIONS {}`, et le journal dit `alarm manager "eds"
  not installed, using "memory"`), donc son état « aucun agenda sur ce téléphone »
  est l'état honnête là-bas ; les cases elles-mêmes ne seront vues que sur
  l'appareil (M5.6).
- **M3.4 — fait.** Neuf clés déclarées dans le bloc `settings` de `Main.qml`
  (`:958-966`) : `todayShowAgenda`, `todayShowWeather`, `todayShowCalls`,
  `todayShowMessages`, `todayShowFavorites`, `todayAgendaDays`,
  `todaySectionOrder`, `todayCalendarIds`, `todayNextcloudCalendars`. Deux sont
  sorties depuis : `todayShowFavorites` avec sa section le 29 décembre au soir,
  `todayAgendaDays` avec la fenêtre d'agenda le 30 (M4.12) ; la cinquième section en a
  rendu une de plus (`todayShowAlarms`, M4.18), soit **huit clés à
  `qml/Main.qml:958-968`**.
- **M3.5 — fait, et c'est là que le desktop a trouvé deux défauts.** Le contrat
  est `viewActive` (voir `docs/ARCHITECTURE.md` §8.3) : la page injecte
  `pageOnScreen` (`qml/pages/Today.qml:135`, `qml/pages/Today.qml:559`)
  dans les sections qui
  déclarent la propriété ; `WeatherSection.qml:194` attache/détache la source
  météo, `AgendaFeed.qml:226` prend et rend `calendarKey`. Trois défauts mesurés
  le 29 décembre dans le conteneur, tous corrigés dans le lot :
  1. **attacher à la construction** abonnait la page-voisin : le pager instancie
     une page dès `displayDistance <= 1` (`qml/Main.qml:1844`), donc l'ajout de la
     page causait un abonnement météo **et** une inscription `calendarKey` au
     démarrage, accueil à l'écran ;
  2. **`visible` vaut `true` pendant la construction** de la page : `Main.qml`
     écrit le `false` forcé *après* que les enfants sont construits
     (`qml/Main.qml:1906`), d'où `visibilityTold` — sans quoi le premier cycle
     attachait puis détachait, avec les modèles déjà lancés ;
  3. un gestionnaire qui teste un nom **non déclaré** ne lève rien :
     `onViewActiveChanged` testait `active` (le nom d'avant le renommage), se
     résolvait plus haut dans la chaîne de portée, et la clé n'était jamais rendue
     — exactement `docs/KNOWN_ISSUES.md` §2.21, reproducteur `connections-
     syntax-check.sh` muet sur ce cas, c'est `qml-compile-check.sh` qui a refusé
     le fichier (et l'invention du nom, pas la liaison).
  Résidu **consigné sans le corriger** : la page placée **dernière** du modèle est
  tenue pour l'entrée courante le temps d'une instanciation au démarrage, et
  prend/rend donc ses deux clés une fois par lancement (point **35** de
  `docs/KNOWN_ISSUES.md`, backlog 30). Le lot ne touche pas au pager.
- **M3.6 — fait.** `tools/tests/todayrules.test.mjs` : quelles sections montent
  selon booléens et capacités, ordre demandé + sections nouvelles ou parties,
  ordre normalisé, état d'une copie (fraîche / ancienne / aucune), bilan d'une
  journée vide. Suite complète `node tools/tests/run.mjs` : **190 / 190**.
- **M3.7 — fait, à une exception d'environnement près.** Builds amd64
  `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` rc = 0 (plusieurs fois, `po/`
  rendu à son état après chacun) ; build **arm64** `ubuntu-touch-24.04-1.x`
  rc = 0. Le build **arm64 `ubuntu-sdk-20.04` n'a pas pu être couru ici** et ce
  n'est pas un résultat : l'image de traversée focal est cassée avant le projet
  (`/usr/bin/gmake` absent, CMake 3.22 l'abandonne à `CMakeLists.txt:2 (project)`
  ; avec un lien `gmake → make` ajouté dans une image dérivée locale, la
  configuration passe et c'est la **liaison** qui échoue sur
  `qrc_resources.cpp.o: undefined reference to qt_resourceFeatureZlib`, un symbol
  interne de Qt5Core que produit tout `rcc`, quel que soit son contenu). Ce
  chemin n'est donc pas validé par ce lot ; il n'est validé par aucun lot antérieur
  non plus (M1 note déjà « le build arm64 20.04 n'a pas été relancé »). Ce qui
  tient pour 20.04 sur ce lot : build amd64 rc = 0 et **sonde QML sur tout
  l'arbre** dans l'image 20.04. Le lot ne change ni C++, ni `CMakeLists.txt`, ni
  ressource compilée ; la fermeture du sujet demande un image focal arm64 en état
  (CI, qui installe `clickable-ut` à zéro) ;
  `qml-compile-check.sh` sur **les quatre fichiers du lot** dans les deux images
  (4 compilent, 0 hors portée, 0 erreur) et sur **tout l'arbre** dans l'image 20.04
  (95 compilent, 0 erreur, 6 hors portée) ;
  `sh tools/debug/connections-syntax-check.sh` : 0 handler inline ;
  `sh tools/debug/agenda-feed-check.sh` : 24 contrôles PASS sur l'arbre, mutant
  refusé.
- **M3.8 — fait sur desktop, l'appareil reste dû (M5.6).** Profil avec les six
  `widgetVisible*` à `false` (le journal ne montre alors sur l'accueil que le
  champ de recherche et les favoris, capture `m38-home`) : la page « Aujourd'hui »
  montre agenda, météo, appels et messages (capture `m38-page`, puis `m3e-today`
  après les correctifs). Journal : à l'arrivée sur la page, `subscription
  nextcloud-calendar` et `subscription weather` ; au retour sur l'accueil,
  `plus aucun abonne pour nextcloud-calendar, cle rendue` et idem météo ; en
  l'absence de la page et de tout widget, **aucune** ligne `subscription weather`.
  Le rafraîchissement à l'échéance est passé par la page (`rafraichissement de
  nextcloud-calendar (periodicite)`) : c'est bien la vue de la page qui tient la
  clé.

## Correctifs du 29 décembre — retours du premier lancement sur l'appareil

L'appareil du mainteneur a ouvert la page le 29 décembre (capture 22:04). Trois
changements en sortent, tous faits le jour même. Ce que la capture établissait, à
elle seule et sans ambiguïté : la page **tourne sur l'appareil** (en-tête, bouton
de rafraîchissement, engrenage, agendas Nextcloud répondus, appels et messages
locaux rendus) et **ses sections se dessinent les unes sur les autres** — le titre
« Applications favorites » posé sur « Agenda », la grille d'icônes sur la météo.

- [x] C.1 **Retirer la section favoris.** La page ne monte plus
  `qml/widgets/FavoriteApp.qml`, `todayShowFavorites` est retiré du bloc
  `settings` de `Main.qml`, les réglages de la page n'en parlent plus, et
  `TodayRules.DEFAULT_ORDER` ne connaît plus le nom (un ordre enregistré par une
  version antérieure le perd, cas ajouté aux tests). Le widget de l'accueil et
  l'`ActionLauncher` restent : ils ne servaient pas qu'ici.
  **Niveaux de validation** : règles pures `node tools/tests/run.mjs` ;
  `qml-compile-check.sh` (24.04, arbre reconstruit) sur `pages/Today.qml`,
  `pages/today/Settings.qml`, `Main.qml` ; capture dans le conteneur de
  démonstration (quatre sections empilées, plus aucune icône d'application).
  Reste à l'appareil : revoir la page avec des favoris définis sur l'accueil
  (ils doivent rester sur l'accueil et nulle part ailleurs).
- [x] C.2 **Casser la boucle de hauteur des hôtes de sections** (`Today.qml`) :
  un hôte prend `sectionLoader.height`, la `Loader` n'ancre plus rien (`parent`),
  et la largeur est re-liée à la colonne par `Qt.binding` au lieu d'une
  assignation (une assignation gèle la largeur et ne suit pas la rotation). Le
  défaut ne passait dans aucune sonde : voir design §11.
  **Niveaux de validation** : `qml-compile-check.sh` 24.04 (6 fichiers, 0 erreur) ;
  capture du conteneur de démonstration, page entière, sections non chevauchées.
  Reste à l'appareil : la même capture, et la rotation (M5.3).
- [x] C.3 **Redessiner la tuile horaire** (design §7) : dessin en tête (ceux du
  widget), l'heure dessous, la température dessous, et le créneau traversé nommé
  « Maintenant » par `TodayRules.nowSlotIndex`, testé (trois cas, dont le soir où
  aucune tuile ne porte le mot).
  **Niveaux de validation** : `node tools/tests/run.mjs` (193/193) ;
  `qml-compile-check.sh` 24.04 ; capture du conteneur de démonstration (tuile
  dessin/heure/température, atténuée parce que passée, sans le mot « Maintenant »
  — le journal de démonstration ne laisse plus de créneau à venir en fin de
  soirée). Reste à voir : le mot « Maintenant » lui-même, en journée.

## Lot météo du 30 décembre 2026 — la journée devient des colonnes

Demande du mainteneur : la météo de la page se lit **heure par heure** (dessin,
température, force **et** orientation du vent, humidité par colonne, l'heure en
en-tête, la ville dans le titre de la section), le découpage et la fenêtre
horaire se **réglent**, le jour affiché se **déplace**, l'ordre met la météo en
tête, chaque section est **encadrée**, et tout cela se lit aussi bien sur fond
sombre que sur fond clair. Le jeu d'essai imposé : 24 heures de réponses du
service affichées de 06:00 à 21:00.

Le lot touche `qml/pages/today/WeatherSection.qml` (réécrite),
`qml/helpers/WeatherRules.js`, `qml/pages/today/Settings.qml`,
`qml/pages/Today.qml`, `qml/Main.qml` (bloc `settings`), et il ajoute la sonde
`tools/debug/weather-section-check.sh` avec sa section (`toolKit/docs/DEBUG_README.md`
§6.1quinqui).

- [x] W.1 **Règles pures de découpage** dans `qml/helpers/WeatherRules.js` :
  `stepMinutes` (la précision réellement mesurée de la réponse),
  `allowedSliceCounts(step)` (une tranche contient un nombre **entier** de
  relevés), `sliceDay(slots, count, from, to, now)` (les tranches qui ouvrent
  dans la fenêtre, deux minuits distincts : `localMs` pour l'étiquette, `utcMs`
  pour « passé »), `weekDays` et `daySlots`.
  **Niveau** : `node tools/tests/run.mjs`, **214 / 214** (dont deux cas écrits
  pour le défaut W.8).
- [x] W.2 **Tableau du jour** : une colonne par tranche, en-tête = l'heure
  d'ouverture, dessin du ciel teinté de l'encre du thème (`ColorOverlay`, les
  SVG du service portent leur `#000000`), température moyenne, vent **le plus
  fort de la tranche avec sa propre orientation**, humidité moyenne ; colonne
  traversée encadrée, colonnes passées atténuées.
  **Niveaux** : sonde `weather-section-check.sh` (cible réelle : 37 contrôles
  PASS) ; captures du conteneur, fond sombre (8 tranches, `00:00`–`21:00`) et
  fond clair (`Paris`, `9°C · overcast clouds`, vent `N 6`, `64 %`). Le lot du
  30 décembre (M4.9) a agrandi ces colonnes et remplacé le texte du vent par une
  flèche ; le contrôle du vent `N 6` est donc une capture d'avant ce lot.
- [x] W.3 **Largeur plancher d'une colonne** : la journée ne se serre pas, elle
  déborde et se glisse. Décidé le 29 décembre comme un **repli vertical** mesuré
  (`columnWidth >= gu(3.4)`, `Flickable` borné à `gu(16)`), **remplacé le
  30 décembre** par le mainteneur sur l'appareil : « il devrait y avoir un scroll
  horizontal permis pour toutes les voir ». Le plancher (`gu(4)`, la ligne du
  vent) rend la liste verticale inaccessible — plus de largeur où elle se
  déclencherait ; le bloc vit dans le commit `6271c20`. Ce n'est toujours pas une
  taille d'écran : c'est la largeur réellement attribuée à la colonne.
  **Niveaux** : sonde (`largeur-jamais-serree`, `largeur-plancher-24`,
  `jour-glissable-24`, `jour-non-glisse-2`, mutant `sans-plancher` refusé) ;
  **reste à l'appareil** : glisser du doigt une journée à 24 colonnes.
- [x] W.4 **Vue semaine** : le jour affiché puis les six suivants, basculée par
  une icône en fin de ligne de titre (`calendar` tant que le jour est affiché,
  `clock` dans l'autre sens), réglage `todayWeatherWeekly` partagé avec les
  réglages de la page.
  **Niveaux** : sonde (`weekDays`, l'absence de requête de plus) ; captures du
  conteneur en sombre et en clair (ligne du jour encadrée et en gras,
  min/max, vent et humidité par ligne).
- [x] W.5 **Navigation entre les jours** : les flèches de l'en-tête de la page
  changent `dayOffset`, l'en-tête porte la date du jour lu (« Today · 30 Dec
  2026 », « Tomorrow · 31 Dec 2026 ») et une icône `calendar-today` au bout
  droit de la ligne y ramène (reprise le 30 décembre au soir : l'ancien bouton
  textuel « Today » poussait la page vers le bas au changement de jour, M4.11).
  L'injecteur de la page ne pose `dayOffset` que là où la propriété existe
  (`docs/KNOWN_ISSUES.md` §2.21).
  **Niveaux** : sonde (relire la **même** réponse pour un autre jour, zéro requête
  de plus ; mutant « sans-jour » refusé : 4 échecs) ; captures du conteneur sur
  le 31 décembre et trois jours en arrière, icône vue et cliquée, ligne à la même
  hauteur.
- [x] W.6 **Cartes encadrées et ordre** : chaque section est une carte (rayon
  `gu(0.6)`, fond `#14FFFFFF`, liseré `#E95420` à 1 px) dessinée **une fois**
  dans le délégué de `Today.qml`, titres de section à l'intérieur des fichiers à
  `gu(2)` gras ; `TodayRules.DEFAULT_ORDER` commence par la météo (un ordre déjà
  enregistré garde sa séquence).
  **Niveaux** : `qml-compile-check.sh` ; captures (quatre cartes bordées, météo en
  tête). La ligne de titre est en `anchors`, pas en `Row` : l'icône de bascule
  reste à droite et le libellé du milieu s'écornent (`elide`).
- [x] W.7 **Réglages** : `todayWeatherSlices`, `todayWeatherStartHour`,
  `todayWeatherEndHour`, `todayWeatherWeekly`, déclarés dans le bloc `settings` de
  `Main.qml` (règle 1 du projet) et posés dans `qml/pages/today/Settings.qml` —
  le sélecteur de tranches propose `allowedSliceCounts` de la précision mesurée,
  deux sélecteurs d'heure, une ligne « jour / semaine ».
  **Niveaux** : sonde (un réglage change le dessin **à lui seul**, en liaison) ;
  écriture lue dans le fichier de profil du conteneur après lancement.
- [x] W.8 **Défaut trouvé par la page, pas par la sonde** : une journée coupée en
  moins de colonnes que sa propre fenêtre (1 colonne de 24 h demandée de 06:00 à
  21:00) dessinait une carte **sans colonne**. `sliceDay` gardait les tranches
  ouvrant dans la fenêtre ; celle de minuit ouvre avant. Corrigé dans la règle :
  les tranches qui *traversent* la fenêtre sont gardées à part et ne servent
  qu'en dernier recours (`docs/KNOWN_ISSUES.md` §2.38, §34 du backlog).
  **Niveaux** : deux cas ajoutés à `tools/tests/weatherrules.test.mjs` ; capture
  du conteneur sur ce réglage exact (une colonne `00:00`, 9°, `N 6`, 78 %).
- [x] W.9 **Défaut trouvé en cherchant le précédent** : ouvrir les réglages de la
  page **réécrivait** `todayWeatherSlices` (un 24 enregistré revenait à 1), parce
  que l'écriture pendait sur `onSelectedIndexChanged`, une *liaison*, pendant que
  la liste était encore provisoire. Seuls `delegateClicked` écrit désormais, et
  il a été vérifié dans le fichier de l'image que l'`OptionSelector` de Lomiri
  n'a **pas** de signal `activated` (`docs/KNOWN_ISSUES.md` §2.37, §33).
  **Niveaux** : mesure dans le conteneur (valeur écrite, valeur relue) ; capture
  avec le réglage retrouvé.
- [x] W.10 **Défaut d'implantation trouvé par la sonde** : trois paires
  `Image` + `ColorOverlay` ancraient en `fill` **dans** un `Row`/`Column`, et Qt
  refusait de poser la rangée entière sans que le mot « error » paraisse
  (`docs/KNOWN_ISSUES.md` §2.36, §32). Chaque dessin voyage maintenant dans un
  `Item` de sa taille.
  **Niveaux** : la sonde refuse toute ligne
  `Cannot specify|will not function` ; sortie du conteneur propre sur la cible
  réelle.
- [x] W.11 **Sonde `tools/debug/weather-section-check.sh`** : quatre cibles
  (`arbre` + trois mutants), 33 contrôles, fixtures à la forme du service, faux
  `WeatherSource` qui journalise `attach`/`detach`. Décrite dans `AGENTS.md` et
  `toolKit/docs/DEBUG_README.md` §6.1quinqui, limites mesurées comprises (`Button` Lomiri qui
  vidait son core sans GL, `Component` ramassé avec l'objet créé, sonde qui doit
  `Qt.quit()`).
  **Niveau** : `sh tools/debug/weather-section-check.sh` →
  `checks=33 failures=0` sur la cible réelle, mutants refusés à 7, 4 et 1 échecs,
  `rc=0`, dans l'image `amd64-ut24.04-1.x-amd64`.
- [x] W.12 **Jeu de données de démonstration** :
  `toolKit/demo/make-demo-forecast.py` régénère
  `qml/widgets/weather/assets/demo-forecast.xml` avec le premier jour local
  **répondu à l'heure** (24 relevés) et quatre jours à trois heures ; la copie
  conteneur du faux service est alignée sur la même forme.
  **Niveau** : `smoke.sh` du kit (44 / 44) ; les captures ci-dessus.
  **Défaut trouvé le 30 décembre** : la vague d'humidité du générateur montait à
  116 %, et la page l'affichait telle quelle (elle montre ce qui est répondu).
  Le générateur est ramené à 60–96 % et le faux service avec lui ; vérifié à la
  source (valeurs distinctes de la réponse) et à l'écran.

**Reste à valider pour ce lot.** Le 20.04 a été fait le 30 décembre (build amd64
avec `CLICKABLE_FRAMEWORK=ubuntu-sdk-20.04`, `qml-compile-check.sh` 4/4 et
`weather-section-check.sh` 37 PASS dans l'image `clickable/amd64-20.04-amd64`) ;
**le 20.04 en arm64 reste impossible** sur ce poste (l'image n'a pas de
`/usr/bin/gmake`, et l'image dérivée échoue à l'édition de liens), et l'appareil du
mainteneur est en 24.04 : la cible 20.04 sur matériel reste donc non vue.
L'appareil : les
collisions tactiles des flèches et de l'icône de bascule, la rotation avec 24
colonnes, et la lecture réelle du liseré de carte sur un fond clair choisi par
l'utilisateur. La liste verticale à 24 colonnes n'a été vue qu'en sombre.

## M4 — intégration, traduction, documentation

- [x] M4.1 Entrée au catalogue de `qml/PagesSetup.qml` (titre, description,
  `needsSetup: false`) et vérif que la page est proposée puis ajoutée en
  pratique (desktop). L'entrée est `file: "Today.qml"`,
  `title: i18n.tr("Today")`, `description: i18n.tr("Agenda, weather, last calls
  and messages.")` (`qml/PagesSetup.qml:80-84`).
  **Niveaux** : la page est sur le pager du conteneur de démonstration depuis le
  29 décembre (elle s'ouvre par 18 glissements, titre « Today », quatre cartes) ;
  le 30 décembre, la visite guidée y est arrivée par le pager (`tour2-*.png`).
- [x] M4.2 `property var tutorialTargets` pour la visite guidée (en-tête, au
  moins la section agenda) ; vérifier que la visite ne casse pas quand une
  section est masquée.
  **Ce que le contrat demandait, et ce qu'il a fallu ajouter.** Exposer la carte
  des cibles ne suffisait pas : la visite **imposait Home** à son démarrage et ne
  changeait jamais de page, donc une cible de « Aujourd'hui » ne pouvait être
  éclairée par personne. `qml/components/Tutorial.qml` accepte donc une deuxième
  clé d'étape, `page: "Today.qml"` : `showPage()` saute sur cette page (par le
  même chemin que les icônes de la barre du bas, `launchermodular.gotoRealPage`,
  qui connaît les deux entrées des clones du glissement circulaire) **avant** que
  `stepOffersElements` décide de montrer l'étape — l'inverse ferait sauter
  l'étape pour « ne pointe rien », ce qui est justement le test. Une page que
  l'utilisateur n'a pas ajoutée n'est pas proposée : l'étape qui la nommait ne
  trouve aucune cible et est sautée, comme n'importe quelle étape sans cible.
  **Trois étapes**, une seule cible chacune (le cadre de la visite est la
  **boîte englobante** de toutes les cibles d'une étape — deux noms écartés
  dessineraient un cadre autour de la météo que cette étape ne mentionne pas).
  Le saut de la visite vers Home passe désormais par le même `showPage`.
  **Niveaux** : `qml-compile-check.sh` (4 fichiers, 0 erreur) ; **vu dans le
  conteneur** — la visite compte 11 étapes, les étapes 6, 7 et 8 arrivent sur la
  page et encadrent respectivement l'en-tête de date, la carte Agenda et la carte
  Météo (`tour2-day.png`, `tour2-agenda.png`, `tour2-weather.png`) ; sortie du
  conteneur propre (aucune erreur QML nouvelle, seulement les avertissements de
  dépréciation déjà connus). Ce qui reste **non jugé** : le ressenti du saut de
  page à l'écran, et le passage par « Précédent » à travers un saut de page —
  l'appareil.
  **Une section masquée, vérifié le 30 décembre** : avec `todayShowWeather=false`
  dans le profil du conteneur, la visite passe de l'étape « One list of events »
  (7) à « Moving between pages » (9) — l'étape de la météo ne trouve pas de carte
  et est écartée, le journal de l'application ne dit aucune erreur. La règle qui
  fait cela est dans `showStep` : une étape **sans** `page:` est ramenée sur
  l'accueil (`steps[index].page || "Home.qml"`), donc la page d'après l'étape de «
  Aujourd'hui » remet l'accueil à l'écran.
- [x] M4.3 Traduction : tous les textes visibles en `i18n.tr` ; **pas** d'édition
  manuelle des `.po` (Weblate) ; pas de HTML ni de couleur dans une chaîne
  traduisible. Après chaque build, rendre `po/` à son état (`git checkout -- po/`).
  **Niveaux** : `grep` sur les trois fichiers touchés du lot (aucune `text:` hors
  `i18n.tr` ; les nouvelles chaînes de la visite et du mode d'emploi y passent
  toutes) ; `git checkout -- po/` après chaque `clickable build`. Les nouvelles
  chaînes n'atteindront Weblate qu'au prochain lot de traduction.
- [x] M4.4 **Documentation utilisateur** : le mode d'emploi de la page est **dans
  l'application**, là où le lecteur l'est déjà : `qml/pages/today/Settings.qml`
  porte une ligne « About this page » sous les sections
  (`aboutPage()`, même mécanisme que les points d'aide par section), qui dit ce
  que la page lit, qu'elle **ne crée, n'envoie et ne supprime rien**, qu'une
  section absente de la liste est une section que **la machine ne peut pas
  fournir** (pas une section que l'utilisateur a éteinte), et que l'agenda et la
  météo peuvent être **une copie** d'une réponse plus ancienne.
  **Choix expliqué** : aucun fichier de `docs/` n'atteint un utilisateur du
  paquet OpenStore, et inventer un genre de document (un mode d'emploi par page,
  pour dix-sept pages) aurait doublonné `ARCHITECTURE.md` §6.2 sans lecteur.
  **Niveaux** : **vu dans le conteneur** — la ligne se dessine sous les quatre
  sections (`today-settings.png`), le dialogue ouvre ses trois paragraphes
  (`today-about-dialog3.png`) et se ferme par « Close » ; `qml-compile-check.sh`.
  `docs/README.md` (index) porte désormais une ligne « ce qu'une page dit
  d'elle-même à l'utilisateur » qui renvoie à ce choix, pour qu'on n'aille pas
  ouvrir un second endroit.
- [x] M4.5 `docs/ARCHITECTURE.md` : la page dans la liste des pages (§6.2), la
  source météo partagée et `AgendaFeed` dans les composants partagés (§6.3), et
  le contrat « une source par clé, les autres vues écoutent `synced` » illustré
  par un second cas réel. Fait le 29 décembre pour les trois points (§6.2 la page
  et sa composition, §6.3 `AgendaFeed` et `WeatherSource`, §8.1 le contrat avec
  `weatherKey` comme second cas réel et `synced(key)` pour une page agrégatrice,
  §8.3 la source et ses vues) ; le 30 décembre la ligne §6.2 a été reprise pour
  le lot météo (colonnes, repli vertical, semaine, déplacement du jour, les
  quatre réglages et la sonde) et la participation à la visite guidée y est
  ajoutée ; le soir du 30 décembre la même ligne a repris le plancher de largeur
  et le glissement horizontal (M4.9), le repli vertical n'y est plus.
- [ ] M4.6 `docs/UI_VALIDATION.md` coché pour les écrans touchés (accueil +
  widget Météo + page nouvelle), avec ce qui ne peut être vérifié que sur
  l'appareil. La checklist est reprise à chaque livrable et son journal
  aussi (les collisions tactiles des flèches et de la bascule, la rotation avec
  24 colonnes, la journée glissée et ses flèches de vent (mode clair comme mode
  sombre), les cases des agendas du téléphone restent à l'appareil) ; le 30 décembre y ajoute une mesure de
  pilotage (§9 : **calibrer** le tap sur l'endroit où le pointeur se dessine,
  ne pas recopier une formule) et deux pièges déjà écrits (l'encre mesurée sur un
  PNG RGBA, l'édition de profil sans `-i`). La dernière case de la checklist elle-même
  attend l'appareil.
- [x] M4.7 Relecture du `git diff` complet du lot (aucun fichier généré ou
  sensible modifié, aucun secret dans une chaîne ou un log). Fait à chaque
  livraison : `git status --porcelain --untracked-files=all` et le diff relus
  (aucun `po/*.po`, aucun manifeste, aucun workflow, aucun fichier de build ;
  `grep` des `console.log` ajoutés : aucun).

- [ ] M4.8 Défaut signalé sur l'appareil le 30 décembre (« l'application est figée »
  après la bascule de la météo en vue semaine). La cause mesurée n'est pas la météo :
  la liste des agendas du téléphone écrivait `todayCalendarIds` depuis
  `onCheckedChanged` alors que `checked` est lié à ce réglage, et le modèle du téléphone
  recrée les cases à chaque rafraîchissement — boucle de liaison imprimée treize fois
  par seconde, `QSGRenderThread` à 45 % d'un cœur pendant que le thread QML dort à 0 %
  (`docs/KNOWN_ISSUES.md` §2.39). Corrigé aux quatre listes qui avaient la forme
  (`qml/pages/today/PhoneCalendars.qml`, la liste Nextcloud de
  `qml/pages/today/Settings.qml`, `qml/pages/calendar/Settings.qml`,
  `qml/widgets/event/Settings.qml`) par le garde déjà utilisé dans
  `qml/pages/tvguide/Settings.qml:380`. Preuve : `qml-compile-check.sh` **4/4** avec
  l'image 24.04 (Qt 5.15) et **4/4** avec l'image 20.04 (Qt 5.12), et sur l'appareil
  **0 ligne** de boucle pour le lanceur sur 5 min 22 de navigation contre **135** sur
  2 min 30 avant, **0 jiffy sur 20 s** au repos contre 40 s de CPU par minute. **Reste ouvert** : vérifier qu'un décochage change bien la
  liste de la page (l'écran a été ouvert, pas le geste fait), et le `TypeError` de
  `qml/components/AgendaFeed.qml:133`, vu une fois sur l'appareil, jamais depuis.
- [x] M4.9 Quatre défauts signalés sur l'appareil le 30 décembre, avec deux
  captures à l'appui. Chacun a été **mesuré avant d'être corrigé** :
  - **« les calendriers se superposent »** : le `Loader` de
    `qml/pages/today/Settings.qml` prenait sa hauteur de `item.height`, et la
    racine de `PhoneCalendars.qml` est une `Column`, dont la hauteur propre reste
    **0** — les cases se peignaient sur la section Nextcloud. Corrigé par
    `item.implicitHeight` (`docs/KNOWN_ISSUES.md` §2.40, ligne 37 du filet).
    Aucune sonde ne voit cette classe de défaut : un mauvais layout n'est pas une
    erreur, ce sont des pixels.
  - **« l'affichage de la meteo est trop petit et peu visible »** : icône de
    `gu(2.5)` à `gu(3.4)`, heures et températures au-dessus du seuil de lecture,
    table à `gu(11)` ; la semaine suit (`gu(2.4)` d'icône, `gu(2.6)` de rangée).
  - **« il devrait y avoir un scroll horizontal permis pour toutes les voir »** :
    une colonne ne descend plus sous `gu(4)` (la ligne du vent), la journée déborde
    et se glisse (`scrollsHorizontally`). Cela **remplace** le repli vertical du
    29 décembre, que ce plancher rendait inaccessible ; le bloc vit dans
    `6271c20` (voir W.3).
  - **« remplacer le texte de la direction du vent par des fleches »** :
    `qml/pages/today/WindArrow.qml`, tourné par la règle pure
    `WeatherRules.windArrowRotation` (le code du service dit d'où vient le vent, la
    flèche pointe où va l'air) ; aucune flèche sans relevé. Vue journalière et
    semaine.
  **Niveaux** : `node tools/tests/run.mjs` **216 / 216** (dont deux cas pour la
  règle de la flèche, `constructor` et `toString` refusés) ;
  `weather-section-check.sh` **37 PASS / 0** et **quatre** mutants refusés, dans
  l'image 24.04 **et** dans l'image 20.04 (`fleche-vent-tour`,
  `fleche-vent-absente`, `largeur-plancher-24`, `jour-glissable-24`,
  `jour-non-glisse-2`) ; `qml-compile-check.sh` **3/3** avec l'image 24.04 sur les
  trois fichiers touchés. **Reste à l'appareil** : glisser la journée du doigt, lire
  les flèches sur l'écran, et juger si la taille est maintenant suffisante — les
  deux points non ambigus sur les quatre signalés.
- [x] M4.10 Les deux points du signalement du 30 décembre, tranchés par le
  mainteneur le soir même : « si l'absence de colonne est due à des données du
  back manquantes alors le comportement actuel est bon », et « dans la page
  settings ajouter un ? expliquant ce comportement ».
  - La règle ne change pas : `sliceDay` laisse tomber une tranche que le service
    ne renseigne pas (`todayWeatherSlices=8`, `todayWeatherStartHour=3`,
    `todayWeatherEndHour=21` -> cinq colonnes de 06:00 à 18:00, mesuré sur
    l'appareil le 30 décembre).
  - La page de réglages gagne un **« ? »** (`Weather day`, à côté de la phrase
    qui dit déjà l'essentiel) : `todaySettings.weatherHoursHelp()` ouvre le
    `CardDialog` de la page et explique que la fenêtre choisit les heures mais
    n'invente pas de relevé, et que le service ne répond que pour les heures
    qu'il couvre. **Vu au conteneur** (capture `helpdlg` : titre, deux
    paragraphes, bouton Close).
- [x] M4.11 **En-tête de journée à hauteur constante** (signalé le 30 décembre au
  soir : « revoir le bouton Today lorsqu'on change de jour pour la météo »,
  « le remplacer par une icône, le placer à droite et respecter la hauteur de
  ligne pour ne pas avoir un décalage vers le bas au changement de jour »).
  L'en-tête est un `Item` ancré, haut d'une ligne de date ; le retour à
  aujourd'hui est l'icône `calendar-today` (présente dans les thèmes Suru 24.04
  et 20.04, vérifié), au bout droit, masquée plutôt que retirée quand le jour lu
  est déjà aujourd'hui ; la date est élidée sur une ligne. **Vu au conteneur** :
  aujourd'hui / demain / trois jours en arrière -> même hauteur, flèche du jour
  à la même place, icône cliquée qui ramène à « Today » (captures `back1`,
  `dayp2`, `daym3`, `backtoday`). **Reste à l'appareil** : le même geste, doigt
  sur le téléphone.

- [x] M4.12 **Les quatre sections ne parlent que du jour choisi** (demande du
  30 décembre : « L'agenda, les appels et messages doivent être uniquement ceux du
  jour choisi »). L'agenda passe à `days: 1` : la clé `todayAgendaDays`, son groupe
  de réglages et sa propriété dans `Main.qml` sont retirés, et le texte vide ne
  parle plus de « prochains jours ». Les appels et les messages gagnent
  `dayScoped` + `dayOffset` : sur cette page ils viennent d'un `HistoryEventModel`
  filtré sur les bornes du jour (`TodayRules.historyDayRange`), et l'accueil, qui
  laisse l'interrupteur éteint, garde son historique récent tel quel. **Vu à la
  sonde** : `tools/debug/history-day-check.sh` compare le modèle à SQL jour par
  jour dans les deux images (15 contrôles chacun, frontière de minuit comprise) ;
  `tools/tests/todayrules.test.mjs` tient les bornes. **Vu aussi à l'écran** dans le
  container de demo 24.04 le 30 décembre (onze touches vers l'arrière = 19 décembre :
  une ligne par message de ce jour, avec contact et texte ; jour vide = les trois
  textes vides) et l'accueil garde son historique. **Reste à l'appareil** : le même
  geste au doigt avec un vrai journal.
- [x] M4.13 **Aucune surbrillance quand le jour n'est pas celui de l'horloge**
  (même demande) : `TodayRules.highlightedIndex` rend `-1` hors du jour courant ;
  la vue jour l'utilise pour sa colonne (`nowIndex`) et la vue semaine pour sa
  première rangée (`weekNowIndex`, qui remplace `index === 0` sur le fond, le
  liseré et le gras). **Vu à la sonde** : `tools/debug/weather-section-check.sh`,
  41 contrôles et six mutants, les deux règles refusées chacune par son mutant.
  **Vu aussi à l'écran** le 30 décembre dans le container de demo : la rangée
  « Wed 30 » est teintée et encadrée le jour de l'horloge, **aucune** rangée ne l'est
  le 31, et l'encadré revient au retour. **Reste à l'appareil** : l'aspect réel d'une
  journée sans colonne marquée en vue jour.
- [x] M4.14 **Sonde du filtre de jours** (`tools/debug/history-day-check.sh` +
  `tools/debug/historydayprobe/main.qml`) : elle compare ce que le filtre de
  `Lomiri.History` rend à ce que SQL compte, sur le journal réellement seedé du
  container de demo, dans les deux images. Elle est née d'une hypothèse fausse
  corrigée en route (les bornes avaient d'abord été écrites en UTC) et porte les
  trois mesures qui bornent ce niveau : horodatages en heure locale,
  `HistoryFilter {}` qui ne rend rien sur un modèle d'événements, et un jour filtré
  sur les *conversations* qui n'est pas appliqué du tout.
- [x] M4.15 **Une ligne du jour retrouve son contact** (complément du même jour,
  né d'un doute sur les noms plutôt que sur les comptes) : le contrôle
  `rattachement-conversations` de la sonde vérifie que chaque événement du journal a
  un `threadId` présent dans le `HistoryThreadModel`, avec un délai d'attente pour
  qu'un modèle vide ne prouve pas « aucun orphelin » par accident (15 contrôles).
  Deux sondes ponctuelles ont comparé les lignes des deux modèles : un événement de
  **SMS n'a pas de participants** (le contact ne vient que de la conversation) et une
  conversation écrit ses numéros **sans `tel:`** là où l'événement les écrit avec.
  Les deux widgets demandent donc la conversation avec le `threadId` de l'événement
  et nettoient `tel:` du repli — sinon le lien devient `tel:///tel:+…`. Mesures au
  §3.6 de `docs/KNOWN_ISSUES.md`. **Reste à l'appareil** : ouvrir l'appel ou le
  message depuis une ligne d'un jour choisi.

## M4bis — retours du mainteneur du 30 décembre (en-tête, bilan, alarmes)

- [x] **M4.16 — élargir la zone sensible des chevrons et l'écarter de l'icône
  « aujourd'hui ».** Les deux flèches et l'icône de retour sont maintenant des
  **zones de `gu(4)`** (`dayPreviousZone`, `dayNextZone`, `dayTodayZone` dans
  `qml/pages/Today.qml`) avec leur dessin centré dedans, comme les chevrons de
  réordonnancement des réglages ; la zone faisait avant ce que dessinait l'icône
  plus `0.6gu` autour, soit `gu(3.2)` sur une ligne de date. L'écart entre la
  zone `>` et la zone « aujourd'hui » est de **`gu(2)`** (le double de la zone
  voisine, pour qu'un toucher entre les deux réponde à la flèche). L'en-tête
  prend `max(hauteur de la date, gu(3))`, constante : rien ne bouge quand le jour
  change (la règle du 30 décembre sur les hauteurs tenues est gardée). L'icône
  de retour reste **masquée plutôt que retirée**, donc sa zone reste large dans
  les deux états.
- [x] **M4.17 — nommer le jour, pas « Today » ni « Tomorrow ».**
  `shownDayLabel` rend `Qt.formatDateTime(shownDay, "dddd")` : le nom du jour
  dans la langue du téléphone (« Mercredi · 30 déc. 2026 »). Les mots
  *Today / Yesterday / Tomorrow* sortent de la page (ils étaient `i18n.tr`, ils
  n'y reviennent pas) ; `dddd` vient de la locale Qt du système, ce n'est pas
  une chaîne traduisible, donc rien à déclarer dans Weblate pour le nom du jour.
  Le jour de l'horloge reste marqué par l'icône `calendar-today` et, en météo,
  par la colonne encadrée (`TodayRules.highlightedIndex`).
- [x] **M4.18 — le bilan chiffré ne se pose que le jour de l'horloge, et il se
  lit en icônes.** `showBilan` répond `false` dès que `dayOffset !== 0`
  (un alignement de zéros sur un jour de la semaine dernière se lit comme une
  erreur) ; la ligne n'est plus une phrase mais **une icône et un nombre par
  section comptée** (`bilanIcon` : `event`, `alarm`, `call-start`, `message` —
  les mêmes que les cartes sous la ligne, noms déjà employés dans ce fichier et
  `widgets/`, donc aucun import de plus). La phrase `i18n.tr` survit dans
  `bilanPartText`, passée à `Accessible.name` : l'icône ne dit rien à une oreille.
- [x] **M4.19 — lister les alarmes du jour, sur la page et dans ses réglages.**
  Section nouvelle `qml/pages/today/AlarmsSection.qml`, montée comme les autres
  (URL, carte, `dayOffset` injecté) ; cinquième nom de
  `TodayRules.DEFAULT_ORDER` après `agenda`, cinquième interrupteur de
  `pages/today/Settings.qml`, cinquième clé `todayShowAlarms` du bloc `settings`
  (`Main.qml`). Elle lit `AlarmModel` de `Lomiri.Components` — le modèle que lit
  déjà le widget `Alarm` de l'accueil, et la dépendance est déjà dans les
  `hooks` (`qml-module-lomiri-components`) : **aucune dépendance nouvelle, aucune
  écriture** (la page ne crée aucune alarme, la phrase « This page only reads »
  des réglages dit maintenant l'horloge à son tour). La décision « telle alarme
  sonne-t-elle tel jour » est **pure** (`TodayRules.alarmRingsOnDay`) et sous
  test Node.
- [x] **M4.20 — ce que la couche alarme rend vraiment, mesuré avant d'écrire la
  règle** (rien de ce point n'est deviné, `docker exec` dans `lm-demo`,
  30 décembre) : les enums de `Lomiri.Components` sont conformes à
  `plugins.qmltypes` des **deux images** (`OneTime 0`, `Repeating 1`, lundi `1`
  à dimanche `64`, `Daily 127`, `AutoDetect 128`) ; une alarme **ponctuelle**
  ressort avec `type=0` **et un `daysOfWeek` renseigné** (celui du jour de sa
  date — 16 pour un vendredi) : la règle regarde donc le `type` **avant** les
  bits, sinon une ponctuelle sonnerait chaque semaine ; le `date` d'une alarme
  repetée est sa **prochaine occurrence** (une quotidienne de 04:00 posée le 30
  ressort datée du 31), donc l'heure affichée se lit sur `date` sans
  réinterprétation ; une alarme **passée** est refusée à l'écriture (deux
  ponctuelles du matin n'ont jamais atteint le modèle), ce qui ferme la question
  d'un `date` déjà vécu ; `refresh()` est bien sur le modèle des deux images. Le
  seul point resté **hypothèse écrite** est le sens de `AutoDetect` seul (une
  répétée dont le service ne nomme aucun jour) : la règle la tient pour
  quotidienne, parce qu'un résumé de jour qui cache une sonnerie que le téléphone
  annoncera est plus grave qu'une alarme listée un jour de trop.

- [x] **M4.21 — la tournée d'écrans du 30 décembre a trouvé deux défauts de la
  section alarmes, tous deux corrigés le soir même.** Rien de l'un ni de l'autre
  ne se voyait à la lecture du code, ni à la compilation, ni au journal :
  1. **la carte du lendemain listait les alarmes de la veille.** `readAlarms()`
     lisait `shownDay`, propriété **dérivée** de `dayOffset`, dans
     `onDayOffsetChanged` : le moteur exécute le gestionnaire **avant** de
     recalculer la liaison dépendante, il lit donc le jour d'avant. Mesuré dans
     les **deux images** par `tools/debug/derived-property-lag-check.sh` (écrire
     `dayOffset = 1` imprimait 30 dans le gestionnaire et 31 juste après ; une
     seconde écriture décale encore d'un cran ; le scalaire, lui, est frais). La
     capture du jeudi 31 portait les trois alarmes du mercredi. Corrigé par
     `dayToRead()`, qui construit le jour à la volee — comme l'agenda ; les
     appels et les messages, eux, ne s'en sortent que parce qu'ils ont aussi
     `onDayRangeChanged: refresh()`, une seconde passe après le mouvement de la
     valeur dérivée (`docs/KNOWN_ISSUES.md` §2.41, fila 39 du carnet) ;
  2. **les alarmes d'une journée s'affichaient dans l'ordre où le service les a
     écrites** : la carte du mercredi se lisait 18:30, 06:15, 09:25. Une journée
     se lit du matin vers le soir. Corrigé par
     `TodayRules.sortAlarmRows` (`at` = minutes locales, pas l'instant : la `date`
     d'une répétée est sa **prochaine occurrence**, parfois à une semaine, et la
     ligne promet l'heure de sonnerie du jour affiché) ; quatre cas sous
     `tools/tests/todayrules.test.mjs`, dont la copie rendue et le départage à la
     même minute par le nom (fila 40 du carnet).

  Les deux correctifs sont **revus à l'écran le 30 décembre au soir**, dans le même
  container (`today-a8-tri-alarms.png` : le mercredi se lit 06:15, 09:25, 18:30 ;
  `today-a5-jeudi-alarms.png` : le jeudi ne porte plus que la quotidienne ;
  `today-a8-premier-janvier-alarms.png` : le vendredi 1er janvier ne porte que la
  ponctuelle, avec l'icône de retour au jour de l'horloge et sans ligne de bilan).
  Le lot a aussi rendu les trois états qui manquaient à `docs/UI_VALIDATION.md` :
  la ligne de bilan en icônes sur un jour vide (`today-a8-vide-header.png`), et les
  deux textes vides de la carte — « No alarm is set on this phone. » sur un journal
  vide, « No alarm rings on this day. » quand le téléphone en porte qui ne sonnent
  pas ce jour-là.

## M5 — validations qui restent à l'appareil

- [ ] M5.1 Glissement : tournée de pages avec la page nouvelle (aller-retour,
  enroulement), aucune perte de fluidité, aucune page voisine cassée.
- [ ] M5.2 Hors ligne (mode avion) : ce que la page montre, et qu'elle ne
  prétend pas à jour une copie ancienne.
- [ ] M5.3 Rotation et petits écrans ; cibles tactiles des sections. Depuis le
  30 décembre s'y ajoutent, sur la météo : **glisser** une journée à 24 colonnes
  du doigt (le plancher de largeur fait déborder la journée), lire les **flèches
  de vent** (direction réelle d'un vent connu, et absence de flèche là où le vent
  manque), et juger si la **taille** des colonnes répond à « trop petit et peu
  visible » — les trois points sont au réglage du mainteneur (`8` tranches,
  `3` à `21`) comme au réglage le plus large.
  Avancé par la capture de 09:32 le 30 décembre (mode sombre, portrait, build du
  lot) : les flèches **se dessinent et tournent** (trois orientations sur cinq
  colonnes), et la journée à cinq colonnes est lisible en entier. Reste vu sur
  aucun écran : le **geste** de glissement (rien ne déborde à cinq colonnes), la
  **vue semaine**, le **mode clair**, la **rotation**, et la taille réelle des
  cibles tactiles des flèches et de la bascule jour/semaine.
- [ ] M5.4 Cycle de vie : la page détruite puis recréée (swipe loin / retour)
  ne laisse ni abonnement orphelin ni modèle fantôme (compteur d'abonnés en
  `DEBUG_MODE`).
- [ ] M5.5 Cible 20.04 : au moins une validation sur une image 20.04 (l'appareil
  du mainteneur est en 24.04), ou la dire non faite.
- [ ] M5.6 Autonomie sur l'appareil : tous les widgets de l'accueil désactivés
  dans le profil (`widgetVisible*` à faux, sauvegarde avant / restauration
  après), la page Aujourd'hui montre ses informations et le journal ne montre ni
  second abonné météo ni seconde inscription `calendarKey`. C'est la vérification
  de la précision du mainteneur sur la cible réelle.
- [ ] M5.7 Retours du 30 décembre, à l'appareil : **viser les chevrons au pouce**
  (les zones de `gu(4)` suffisent-elles, et l'écart de `gu(2)` évite-t-il de
  toucher « aujourd'hui » en voulant avancer d'un jour), lire le **nom du jour**
  dans la langue du téléphone (`dddd` vient de la locale Qt, jamais vu sur
  l'appareil en français), juger la **ligne d'icônes** d'une journée vide
  (remplace la phrase), et la **section alarmes avec de vraies alarmes** — le
  conteneur de demo n'a que celles des sondes, et l'appareil du mainteneur en a.

## M6 — l'appareil rebranché (30 décembre au soir)

- [x] M6.1 **Le journal de l'appareil ne doit plus rien à ce lot.** Le build du lot
  installé (paquet arm64, version 2.5.0), journal relu depuis l'heure de
  l'installation : **une seule** ligne d'erreur côté application (M6.2), et
  **plus aucune** `QML CheckBox: Binding loop detected for property "checked"` de
  `qml/pages/today/PhoneCalendars.qml:76` — cette ligne sortait par salves de 17 à
  34 dans les sessions du 29 décembre et du matin du 30 décembre, avant le
  correctif (§2.39). C'est donc **validé sur l'appareil** : la boucle qui gelait la
  page n'y revient plus. Les autres lignes d'erreur de la même fenêtre viennent du
  shell Lomiri (`/usr/share/lomiri/…`), pas de l'application.
- [x] M6.2 **Défaut vu sur l'appareil, corrigé le soir même** : une ligne de
  l'historique du téléphone sans horodatage faisait tomber le delegate commun des
  deux widgets d'historique — `qml/widgets/Lastcall.qml:312: TypeError: Cannot call
  method 'toLocaleString' of undefined`. La ligne reste affichée (le correspondant
  vaut la peine d'être lu), son heure est laissée vide, dans
  `qml/widgets/Lastcall.qml` et `qml/widgets/Lastmessage.qml`. Aucun conteneur de
  demo ne peut le montrer : leur journal seedé horodate toutes les lignes,
  `tools/debug/history-day-check.sh` n'a jamais rencontré d'horodatage manquant.
  Mesure et détail : `docs/KNOWN_ISSUES.md` §2.44.
- [ ] M6.3 **Revérifier sur l'appareil après le correctif de M6.2** : relancer
  l'application, aller sur l'accueil puis sur la page du jour avec les flèches, et
  vérifier que le journal ne contient plus cette ligne (`journalctl --user --since
  '-10 minutes' | grep toLocaleString`), et qu'une ligne d'appel ou de message sans
  date s'affiche sans heure au lieu de disparaître.
- [x] M6.4 **Constaté sur le même écran, hors de ce chantier**, consigné sans être
  corrigé : le widget Événements de l'accueil **coupe les titres au bord de l'écran,
  sans élision** (« Journée dans les locaux pour tous les… », « FACTURATION - mettre
  vos temps… », et le « 1 Jour entier » du 1er janvier). Ouvert comme sa propre ligne
  de backlog (`docs/KNOWN_ISSUES.md` §5, ligne 41) : ce lot n'a rien à voir avec ce
  widget, et une correction de texte coupé mérite ses propres captures.
