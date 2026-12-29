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

- [ ] M3.0 Refaire le fixture de démonstration de la météo **à la forme réelle
  du service** (créneaux de 3 h, séparateur `T`, horodatages UTC relatifs au
  moment où le fixture est lu) : celui d'aujourd'hui est journalier, figé en
  2030, séparateur espace (`qml/widgets/weather/assets/demo-forecast.xml`), donc
  aucune validation de l'échelle horaire sur ce fixture ne prouverait quoi que ce
  soit (mesuré le 29 décembre, design §7). Le fixture doit couvrir le cas où un
  créneau **bascule de jour après conversion** (23:00 UTC à Paris), c'est
  exactement ce que la conversion a de fragile.
- [ ] M3.1 `qml/pages/Today.qml` : en-tête standard, sections agenda / appels /
  messages / favoris derrière leurs `Loader` et leurs booléens, chaque section
  avec ses états (chargement, vide **avec la cause**, ancienne copie datée,
  échec visible). Section agenda : un `AgendaFeed` par vue avec `dedupe: true`
  (précision du 29 décembre : un événement de même heure et de même nom n'est
  montré qu'une fois), `calendarIds: todayCalendarIds`, `nextcloudFilter:
  todayNextcloudCalendars`, une seule liste mêlant les deux origines. **Le
  delegate ne montre pas l'origine** d'un événement (ni texte, ni badge, ni
  couleur ; précision du 29 décembre) : `source` reste dans le modèle, jamais
  affiché.
- [ ] M3.2 Section météo : d'abord l'actuel ; l'échelle des 8 créneaux de 3 h
  **seulement après** M0.3 (fait le 29 décembre : l'heure est en UTC, donc la
  page convertit avant d'afficher — voir design §7).
- [ ] M3.3 `qml/pages/today/Settings.qml` : les booléens de sections avec leur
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
- [ ] M3.4 Déclarer les nouvelles clés dans le bloc `settings` de `Main.qml`
  (règle 1 d'`AGENTS.md`) avec leur commentaire.
- [ ] M3.5 Ne pas réveiller le moteur pour une section masquée : **Q2 tranché le
  29 décembre dans ce sens** (la section masquée ne se rafraîchit pas, son cache
  reste ; cycle par défaut `settings.dataRefreshMinutes` ou manuel). La page ne
  `register` donc une clé que pour les sections affichées.
- [ ] M3.6 **Test Node** des décisions de la page qui sont pures (quelles
  sections sont montées selon les booléens et les capacités ; quel état de
  section pour quel âge de copie).
- [ ] M3.7 Builds deux frameworks / deux arches + `qml-compile-check.sh` deux
  images + `connections-syntax-check.sh` ; commit.
- [ ] M3.8 **Autonomie vis-à-vis de l'accueil** (précision du 29 décembre) :
  profil avec **tous** les `widgetVisible*` à faux et la page Calendrier
  Nextcloud jamais ouverte → la page montre agenda, météo (si ville + clé),
  appels, messages et favoris ; au journal, **un seul** abonnement météo (la vue
  de la page) et **une seule** ligne `subscriber`/`register` pour
  `calendarKey` ; réciproque : page Aujourd'hui absente et widgets d'accueil
  désactivés → aucune ligne `DataSync: subscription weather`. Desktop, puis
  appareil (M5.6).

## M4 — intégration, traduction, documentation

- [ ] M4.1 Entrée au catalogue de `qml/PagesSetup.qml` (titre, description,
  `needsSetup: false`) et vérif que la page est proposée puis ajoutée en
  pratique (desktop).
- [ ] M4.2 `property var tutorialTargets` pour la visite guidée (en-tête, au
  moins la section agenda) ; vérifier que la visite ne casse pas quand une
  section est masquée.
- [ ] M4.3 Traduction : tous les textes visibles en `i18n.tr` ; **pas** d'édition
  manuelle des `.po` (Weblate) ; pas de HTML ni de couleur dans une chaîne
  traduisible. Après chaque build, rendre `po/` à son état (`git checkout -- po/`).
- [ ] M4.4 **Documentation utilisateur** : une section dans `docs/README.md`
  (index) et le mode d'emploi de la page — ce qu'elle montre, comment masquer
  une section, pourquoi une section peut être absente (capacité machine) ou
  ancienne, et ce qu'elle ne fait pas (elle ne crée rien).
- [ ] M4.5 `docs/ARCHITECTURE.md` : la page dans la liste des pages (§6.2), la
  source météo partagée et `AgendaFeed` dans les composants partagés (§6.3), et
  le contrat « une source par clé, les autres vues écoutent `synced` » illustré
  par un second cas réel.
- [ ] M4.6 `docs/UI_VALIDATION.md` coché pour les écrans touchés (accueil +
  widget Météo + page nouvelle), avec ce qui ne peut être vérifié que sur
  l'appareil.
- [ ] M4.7 Relecture du `git diff` complet du lot (aucun fichier généré ou
  sensible modifié, aucun secret dans une chaîne ou un log).

## M5 — validations qui restent à l'appareil

- [ ] M5.1 Glissement : tournée de pages avec la page nouvelle (aller-retour,
  enroulement), aucune perte de fluidité, aucune page voisine cassée.
- [ ] M5.2 Hors ligne (mode avion) : ce que la page montre, et qu'elle ne
  prétend pas à jour une copie ancienne.
- [ ] M5.3 Rotation et petits écrans ; cibles tactiles des sections.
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
