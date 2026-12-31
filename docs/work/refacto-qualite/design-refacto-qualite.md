# Design — Refactorisation qualité

**Chantier** : `refacto-qualite` · **Branche** : `feature/refacto`
**Statut** : cadre posé, contenu technique **en cours**. Les sections 4 à 7
ont été remplies par les trois revues commandées le 27 décembre (voir §12).

## 1. Ce fichier, et ses voisins

- Ce que l'utilisateur doit obtenir : `specifications-refacto-qualite.md`.
- Ce qui est fait, décidé, reporté : `tasks-refacto-qualite.md` et
  `avancement-refacto-qualite.md`.
- L'architecture générale du lanceur, seule source de vérité sur la
  structure : `docs/ARCHITECTURE.md`. Ce fichier ne la redécrit pas, il
  s'y branche.
- Les défauts connus et leurs causes vérifiées : `docs/KNOWN_ISSUES.md`.

## 2. Ce qui est déjà en place (état daté, vérifié dans le code)

- **Moteur de rafraîchissement** : `qml/helpers/DataSync.qml`, un
  `QtObject` créé dans `Main.qml` et exposé en `launchermodular.dataSync`.
  Une source à la fois, file d'attente pour les demandes manuelles, clé
  = identité de la source (les clés par page portent l'`uid` de la page),
  période `settings.dataRefreshMinutes`. Signal `synced`.
  Détail complet : `docs/work/rafraichissement-periodique/`.
- **Cache HTTP avec copie locale** : `qml/helpers/CachedHttpRequest.qml`
  + son `WorkerScript`, base `u1db` (`cached-requests-db`), une seule
  instance pour tout le lanceur (`launchermodular.feedCache`).
- **Autres voies de données, indépendantes du moteur** : WebDAV Nextcloud
  en JavaScript, CalDAV, `LocalStorage` (notes, tâches, flux),
  `FolderListModel` (photos, vidéos, fichiers), contacts et médias via
  les modules du bureau, `Terminalaccess` (un `QProcess` partagé, appels
  bloquants), plugins C++ (`Platform`, `SecureStore`, `CalculatorHelper`,
  etc.).
- **Persistance** : réglages dans le fichier de profil, sauvegarde des
  `ListModel` racines en `Component.onDestruction` de `Main.qml` ;
  instantanés JSON dans les réglages pour ce qui doit survivre.
- **Pages** : chargeées par `Qt.createComponent` dans le contexte de
  `Main.qml` (`qml/pages/NamePage.qml` + `qml/pages/name/Settings.qml`),
  `pageUid` injecté **après** la création de la page.

## 3. Principes directeurs du chantier

1. **Une décision = un endroit.** Un besoin transversal (construire une
   URL, nettoyer un texte de flux, afficher un état vide, lire la
   configuration d'une page) est implémenté une fois, puis utilisé.
2. **La page ne décide pas du quand, elle décide du quoi.** Le *quand*
   appartient au moteur ; la page fournit son *comment* (la fonction qui
   va chercher) et rend la main quand c'est fini.
3. **Une page n'attend jamais le réseau.** Elle affiche d'abord ce
   qu'elle a, jamais rien sans le dire.
4. **On ne déplace pas la logique entre C++ et QML** sans demande : le
   C++ reste un fournisseur de services.
5. **Mesurer avant de croire.** Toute optimization annoncée a une mesure
   avant/après avec le même protocole, sinon elle est écrite comme
   hypothèse.
6. **Petites étapes réversibles.** Pas de grande réécriture ; chaque
   lot se livre, se valide sur l'appareil, puis on enchaine.

## 4. Le problème central : les voies de chargement sont parallèles

L'inventaire (en cours) doit chiffrer : combien de voies distinctes
vont chercher des données, combien court-circuitent le moteur, combien
de minuteurs tournent en permanence, et quels besoins sont codés en
double. Trois options seront évaluées sur ces chiffres, **puis proposées
au mainteneur avant tout code** :

| Option | Principe | Coût | Risque |
|---|---|---|---|
| A — Moteur unique | Tout rafraîchissement passe par `DataSync` ; les voies hors moteur (minuteurs de page, rechargements à la création) sont supprimées une à une | Faible, progressif | Le moteur doit connaître quelques cas de plus (prévisualisations, flux d'images) |
| B — Moteur + couche d'accès | En plus de A, une seule couche d'accès par protocole (HTTP, WebDAV, CalDAV, fichiers locaux) partagée par toutes les pages | Moyen | Toucher beaucoup de pages ; nécessite un protocole de validation appareil |
| C — Descente en C++ | Réseau, cache et parsing dans les plugins C++ ; QML n'affiche que | Élevé | Contredit « le C++ est un fournisseur, pas un cerveau » ; breaking change sur deux cibles |

Recommandation initiale (non encore validée) : **A d'abord, B ensuite
et partiellement**, jamais C pour l'ensemble. À confirmer avec les
chiffres de l'inventaire.

### 4.1 Chiffres de l'inventaire (lu dans le code, 27 décembre)

Ce qui suit est **constaté dans le code**, avec fichier à l'appui. Aucun
de ces points n'est **mesuré** en coût réel : les chiffres de coût
viendront du lot 2 (mesures).

| Constat | Où | Combien |
|---|---|---|
| Voies HTTP parallèles | `NetworkHelper` (C++, async, timeout 30 s), `XMLHttpRequest` brut (`NextcloudFolders.qml:560` pour le binaire, `qml/helpers/CachedHttpRequest.js:2` dans le worker), `CachedHttpRequest` (WorkerScript + cache u1db) | 3 |
| En-tête d'authentification Basic reconstruit — **plus aucune construction inline depuis le 28 décembre** (tâche 3.2) : toutes passent par `qml/helpers/HttpAuth.js` (`authLine` ou `basicAuthHeader`) | `qml/pages/NextcloudFolders.qml:563-564`, `qml/pages/nextcloudfolders/Settings.qml:169`, `qml/pages/nextcloudcalendar/NextcloudCalendarModel.qml:194`, `qml/pages/notes/NextcloudNotes.qml:68`, `qml/pages/Kodi.qml:210`, `qml/pages/kodi/Settings.qml:240`, `qml/pages/kodi/TvGrid.qml:70`, `qml/pages/TvHeadend.qml:101`, `qml/pages/tvheadend/Settings.qml:104` | 0 (10 au constat du 27 décembre) |
| Construction d'URL WebDAV (`davUrl`) — **centralisée le 28 décembre** dans `qml/helpers/WebDav.js` (tâche 3.3) | `qml/pages/NextcloudFolders.qml:365`, `qml/pages/notes/NextcloudNotes.qml:185`, `qml/pages/nextcloudfolders/Settings.qml:125` (délèguent toutes à `WebDav.davUrl`) | 0 (3 au constat) |
| Parsing de réponse PROPFIND — **centralisé le 28 décembre** dans `qml/helpers/WebDav.js:130` (`parsePropfind`), testé sur fixtures représentatives ; capture réelle restant à faire | `qml/pages/NextcloudFolders.qml:432`, `qml/pages/notes/NextcloudNotes.qml:276` | 0 (2 au constat) |
| Pattern LocalStorage (open + init + modèle miroir) | `rss/RssModel.qml:8`, `todo/TodoModel.qml:6`, `notes/NotesModel.qml:9`, `music/PlaylistManager.qml:18` ; cinquième base sans modèle miroir : `qml/helpers/SnapshotStore.qml:61` (ouverte à la première utilisation) | 5 bases, 4 avec modèle miroir, toutes synchrones |
| Instantanés JSON maison **dans les réglages** — **sortis le 29 décembre (tâche 5bis.3)** : une ligne par instantané dans `launchermodular-snapshots` | appelants `qml/pages/NextcloudCalendar.qml` et les feeds d'agenda par `qml/helpers/AgendaSnapshot.qml:23` (`body`) depuis le lot M2, et `qml/pages/NextcloudFolders.qml:334` (`persistCache`), magasin `qml/helpers/SnapshotStore.qml` | 1 magasin partagé au lieu de 2 blobs |
| Triplet « FolderListModel + copie + debounce 200 ms » — **factorisé le 28 décembre (tâche 3.4)** | `qml/components/FolderSearch.qml`, utilisé par `Folders.qml:38`, `Music.qml:136`, `Videos.qml:36` (la preuve est `tools/debug/folder-search-check.sh`) | 1 composant partagé au lieu de 3 copies |
| Composant d'état vide partagé existant (`EmptyStateMessage`) utilisé / état maison | utilisé dans 8 pages (+ `Folders`/`Music`/`Videos` complétés le 28 décembre) ; états maison restants dans `Rss.qml:409-464`, `NextcloudFolders.qml:690-693` et `:792-797` | 8 / 2 |
| Indicateur de chargement | `ActivityIndicator` dans 8 endroits ; plus aucune `ProgressBar` (`Rss.qml:415` remplace l'ancienne, 28 décembre) | 1 style |
| Minuteurs | 30 `Timer {}` dans le dépôt, dont permanents : horloge globale (`Main.qml:1110`), pompe du moteur (`DataSync.qml:440`), aperçu des réglages d'horloge (`qml/pages/clock/Settings.qml:86`). Les deux minuteurs « maintenant » des guides TV **ne sont plus permanents** : `running: tvGuide.visible` (`TvGuide.qml:819`) et `running: tvheadend.visible` (`TvHeadend.qml:571`) — la ligne de diagnostic de ce tableau avait été écrite avant cette correction (constaté le 27 décembre) | 30 / 4 (dont 2 ne sont plus permanents) |
| Souscrits au moteur / chargeurs hors moteur | 7 clés (`NextcloudCalendar`, `Event`, `Rss`, `Weather`, `NextcloudFolders`, `TvGuide`, `TvHeadend`) contre Kodi et sa grille TV, notes Nextcloud, inventaire applicatif, contacts, historique, alarmes, fichiers, modèles locaux | 7 / 8 familles |

Sain et à ne pas « uniformiser » pour rien : `NetworkHelper` est
entièrement asynchrone avec erreurs remontées ; le filtrage XMLTV est déjà
hors du thread GUI (`xmltvhelper.cpp:296`, `QtConcurrent`) ; le RSS passe
déjà par un `WorkerScript` ; `Lastcall.qml:162` utilise `Qt.callLater`.

### 4.2 Ce qui peut geler une page (constaté, non mesuré)

| Risque | Où | Pourquoi ça gèle |
|---|---|---|
| Exécution de commande shell bloquante | `plugins/Terminalaccess/terminalaccess.cpp:69/79/86` (`waitForStarted(5000)`, puis `waitForFinished()` **sans délai maximal**), un seul `QProcess` partagé ; appelants dont `components/ActionLauncher.qml:118` (le lancement `terminal:///`, **extrait de `Home.qml` le 29 décembre**) et `qml/pages/Home.qml:783` (`sudo -S click unregister`) | le thread GUI attend la fin du processus, sans plafond |
| Inventaire applicatif complet | `Home.qml:938-953` à la création, `:340-367` au rafraîchissement ; scan C++ `apphandler.cpp:82-85` et recherche d'icônes `:196-225` | synchrone, proportionnel au nombre d'applications |
| Rendu du calendrier en année | `NextcloudCalendar.qml:1148` (504 cellules, chacune avec un scan d'événements) | le plus gros rendu synchrone identifié |
| Rendu du mois | `NextcloudCalendar.qml:768-778` (42 cellules × scan complet) | idem, moindre |
| Relecture de la configuration à chaque visibilité | `NextcloudCalendar.qml:137-140` et `NextcloudCalendar.qml:159-185` (collecte des comptes, désormais par `AgendaMerge.collectAccounts` — `qml/pages/nextcloudcalendar/AgendaMerge.js:83` — avec le `JSON.parse` de la configuration) | synchrone à chaque arrivée sur la page |
| Parsing WebDAV / m3u sur le GUI | `qml/helpers/WebDav.js:130`, `TvGuide.qml:298-315` | proportionnel à la taille de la réponse |
| Tri des flux avec `JSON.parse`/`stringify` par élément | **supprimé le 27 décembre** (5bis.10, décision D10) : `qml/components/FeedsModel.qml` ne déclare plus qu'un `ListModel` en `dynamicRoles` | quadratique à gros volume — n'existe plus |
| Ouverture de bases locales | `rss/RssModel.qml`, `todo/TodoModel.qml`, `notes/NotesModel.qml`, `music/PlaylistManager.qml` | SQL synchrone à l'ouverture |
| Appels de sélection dans des bindings | `NextcloudFolders.qml:754/749/758` (au lieu de `:731/752/761`, qui désignaient des ancres : citation fausse dans la base, corrigée le 28 décembre) | coût répété à chaque rendu de ligne |
| Listes non virtualisées | `Home.qml:861-919` (grille de hauteur `contentHeight`, sans `cacheBuffer`), grilles EPG par `Repeater` (`TvHeadend.qml:621-687`, `kodi/TvGrid.qml`) | tous les délégués instanciés d'un coup |

## 5. Navigation telle qu'elle est (revue UI/UX, recoupée)

### 5.1 Aller d'une page à l'autre : un seul chemin, sain

Pager horizontal circulaire (`qml/Main.qml:1665`), barre du bas (cible = un
pitch entier, `qml/Main.qml:2236-2247`), glissement sur la barre ou sur la
page, flèches clavier. **Rien à signaler.**

### 5.2 Ouvrir les réglages d'une page : 6 chemins, dont 3 hors contrat

| # | Entrée | Code | Conforme |
|---|---|---|---|
| 1 | Engrenage de l'en-tête partagé | `Main.qml:1582-1636` → `openCurrentPageSettings()` `Main.qml:540-552` | oui |
| 2 | Engrenage dans la recherche d'accueil | `Home.qml:518` | oui |
| 3 | Modale « Gérer les pages » | `PagesModal.qml:454-465` → `openPageSettings()` `Main.qml:496` | oui |
| 4 | Tiroir du bas → Gérer les pages → carte | `Pagemanagement.qml:565` | **oui depuis le 28 décembre** : appelle `launchermodular.openPageSettings(index)` |
| 5 | Fin de visite guidée | `PagesSetup.qml:289` | **oui depuis le 28 décembre** : appelle `launchermodular.openPageSettings(pageIndex)` |
| 6 | Bouton « Add a feed » de l'état vide Flux | `Rss.qml:460` | **oui depuis le 28 décembre** : appelle `launchermodular.openCurrentPageSettings()` ; les deux ouvertures vérifient désormais `pageHasSettings()` (`Main.qml:479-505`, `:532-543`) |

Le point d'entrée canonique existe donc déjà (`openPageSettings()`,
`pageHasSettings()`) : c'est une question de **recasage**, pas de création.

### 5.3 Les trois états sur les 15 pages (lectures recoupées)

| Constat | Où | Impact |
|---|---|---|
| État vide : le composant partagé `EmptyStateMessage` existe et sert dans 8 pages, mais Picture, Notes, TvGuide font leur `Label` maison, et NextcloudFolders fait **les deux** (`:661` et `:795-800`) | voir colonne gauche | moyen |
| Aucun état vide n'a de bouton d'action, sauf Flux (`Rss.qml:448-464`) et Kodi (`Kodi.qml:544-561`, hors motif, couleur codée en dur) | idem | moyen |
| Indicateur d'activité : `ActivityIndicator` Lomiri dans 8 endroits (dont `Rss.qml:415` depuis le 28 décembre) ; plus de `ProgressBar` | idem | faible |
| Couleur d'erreur incohérente : `#ED3146` en agenda contre `#E95420` partout ailleurs — agenda aligné le 28 décembre (`NextcloudCalendar.qml:715`, `:1381`), d'autres `#ED3146` restent dans les réglages et Notes | `NextcloudCalendar.qml:715` | faible |
| Bouton « Reload » absent d'état désactivé pendant un fetch sur TvGuide/TvHeadend (double demande possible),alors que Flux et Notes le font | `TvGuide.qml:34-37`, `TvHeadend.qml:30-33` | moyen |
| Tirage-pour-rafraîchir sur 3 pages seulement (accueil, Flux, Notes) ; les pages synchronisées n'ont que le bouton | `Home.qml:333`, `Rss.qml:468`, `Notes.qml:274` | moyen, **à valider sur l'appareil** avant (priorité de gestes, `KNOWN_ISSUES.md` §2.11) |
| 5 pages de réglages hors du cadre partagé (`SettingsPage`/`SettingsSection`/`SettingsCard`) : calendar, clock, notes, nextcloudcalendar, nextcloudfolders | `calendar/Settings.qml:11-24` | moyen |
| Encre codée en dur, dont le blanc : **207 occurrences** de `#ffffff`/`#FFFFFF` dans `qml/` (mesuré par grep le 27 décembre) — le mode clair est illisible par là | pages entières | **fort**, coût élevé mais mécanique |
| Accessibilité : en-tête, modale et réglages migrés sont équipés ; **les pages elles-mêmes quasi pas** (TvGuide 0, Music 0, Videos 0, Folders 0, Rss 0 occurrence de `Accessible.*`) | idem | moyen |
| Rotation/paysage : aucune gestion explicite (aucun `Screen.rotation` dans les pages, rien dans le manifeste) ; la grille TV garde une largeur d'heure fixe | `KNOWN_ISSUES.md` §5.14 | fort en paysage, **[appareil]** |

Sain, à ne pas « uniformiser » pour rien : toutes les pages sont des `Item`
racine avec en-tête peint par `Main.qml` ; `units.gu()` quasi partout
(`units.dp()` réservé aux traits fins) ; cibles tactiles ≥ `gu(4)` ;
aucun `Loader { asynchronous: true }` (interdit, deadlock mesuré).

## 6. Fluidité

Les points bloquants sont listés §4.2. L'ordre d'intervention proposé, du
plus sûr au moins sûr :

1. **Minuteurs qui tournent hors page visible** : `TvGuide.qml:774` et
   `TvHeadend.qml:541` (`running: true`, sans condition de visibilité) →
   les caler sur la visibilité de la page, comme le fait déjà
   `qml/widgets/Clock.qml:49-50`. Classe A, 2 fichiers.
2. **Index Fichiers paresseux** : le mode `lazy` de `qml/components/FolderSearch.qml` (tâche 3.4) crée le modèle d'index dans un `Loader` inactif, activé seulement par la première recherche non vide ; il corrige le balayage du répertoire courant que l'ancien `searchIndexModel` déclenchait encore au chargement, mesuré par `tools/debug/folder-search-check.sh` (mutant actif refusé). **Non validé sur l'appareil**.
3. **Decodage d'image** : la lightbox de la galerie (`Picture.qml:46-57`)
   n'a pas `asynchronous: true` et son `sourceSize` n'est pas multiplié
   par `Screen.devicePixelRatio` — le motif correct existe déjà
   (`Home.qml:708`, `Weather.qml:87`). Classe A, 1 fichier.
4. **Parsing CalDAV hors du thread GUI** : `CalDav.js` est un
   `.pragma library` de fonctions pures **déjà testées** par
   `tools/tests/caldav.test.mjs` ; le gabarit `WorkerScript` existe
   (`CachedHttpRequest.qml:46`). Classe A.
5. **Réseaux sérialisés** : c'est le remède déjà en place (§4), **à ne pas
   toucher**. Les aperçus Kodi ne sont plus du polling (§12).

Mesurer avec ce qui existe réellement : journal horodaté
(`clickable logs`), `console.log` sous `DEBUG_MODE` (commutable
depuis les réglages d'accueil), minuteur d'instrumentation temporaire,
`/proc/<pid>/status` (VmRSS) sous le même utilisateur, `Platform.diagnostics()`
pour les capacités. **Jamais juste après une installation** : le cache
octet-code QML (~172 fichiers, ~100 s mesurées sur le N10) écrase toute
mesure de démarrage.
### 6.1 Première télémétrie appareil (28 décembre)

Le téléphone du mainteneur était branché et l'application ouverte. Le build
installé a été **identifié par empreinte** : les quatre fichiers touchés par le
lot 3.9 ont le même md5 sur l'appareil
(`/opt/click.ubuntu.com/launchermodular.lut11/2.5.0/`) et dans l'arbre de
`1f4a6fb`. Les chiffres qui suivent sont donc imputables à ce commit, et non à
`develop`.

Ce que le journal de l'appareil rend sans instrumentation (`journalctl`,
accessible en lecture à l'utilisateur `phablet`) :

- **frames lentes** : 29 lignes `[PERFORMANCE]: Last frame took N ms to render`
  entre 01:12 et 01:24, N de **34 à 116 ms** (le pire à 01:13:53), puis
  `Too many warnings were given. Performance monitoring stops.` Le moniteur du
  scene graph s'arrête donc de lui-même au bout de ~30 avertissements : **un
  nombre de frames lentes plus grand que ça ne sera jamais visible au journal**,
  ce qui borne ce que la tâche « recenser les frames lentes » peut rendre.
- **un flot d'avertissements d'un seul fichier** : **292 occurrences en 35
  secondes** (premiere a 01:19:38, derniere a 01:20:13, et c'est tout ce que la
  session en compte depuis le demarrage a 01:12), soit ~8 par seconde, de
  `Cannot specify top, bottom, verticalCenter, fill or centerIn
  anchors for items inside Column. Column will not function.` La source est
  écrite dans le code : `qml/pages/clock/Settings.qml:61` ouvre un `Column`
  avec `anchors.fill: parent` (`:63`) et ses enfants s'ancrent sur leurs frères
  (`:72`, `:100`). Deux défauts en un, dont un de rendu : `anchors.fill` dans un
  `Flickable` rend `contentHeight` (`:57`) égal à la hauteur du viewport, donc le
  contenu bas de la page n'est pas atteignable. Consigné
  `docs/KNOWN_ISSUES.md` §2.23. Le minuteur de cet aperçu (`:87`) tourne sans
  condition de visibilité, ce qui est le cas que le lot 4 devait traiter.
- **minuteurs inter-threads** : 6 × `QObject::startTimer: Timers cannot be
  started from another thread` et 5 × `killTimer` correspondant, sans fichier ni
  ligne dans le message, et sans que le voisinage du journal (événements de
  clavier virtuel et d'`ofonod`) permette de les attribuer. Les deux seuls
  `QTimer` des plugins sont `plugins/NetworkHelper/networkhelper.cpp:97` et
  `plugins/XmltvHelper/xmltvhelper.cpp:374`, tous deux créés depuis des
  gestionnaires de `QNetworkReply` ; rien dans le code ne **prouve** que
  l'un des deux soit en cause, et l'affirmation n'est pas écrite. Observé, non
  attribué : `docs/KNOWN_ISSUES.md` §2.24.
- ce que le journal ne montre **pas** : aucune activité des minuteurs des guides
  TV hors page visible, cohérent avec `running: tvGuide.visible`
  (`qml/pages/TvGuide.qml:819`) et `running: tvheadend.visible`
  (`qml/pages/TvHeadend.qml:571`). Le point 1 de la liste de ce §6 est donc
  éteint aussi sur l'appareil.

Ce que ces chiffres **ne valent pas** : l'état de l'écran n'était pas contrôlé
(le mainteneur naviguait ; la page de réglages de l'horloge et la page TvHeadend
étaient ouvertes pendant la fenêtre). Ils désignent où regarder, ils ne prouvent
pas une cause.

## 7. Emprise mémoire

### 7.1 Protocole de base de référence (à exécuter avant toute amélioration)

1. Même appareil (N10 du mainteneur), même paquet `.click`, framework
   24.04-1.x ; **pas dans les minutes qui suivent une installation** : un
   premier lancement complet, puis attendre au moins 2 minutes.
2. `debugLoggingEnabled = false`, profil fixe (mêmes pages actives, fond
   identique, météo dans le même état), même orientation.
3. Lancement **normal** (Lomiri), jamais `clickable desktop` pour un chiffre
   absolu : le bureau sert à comparer deux builds entre eux.
4. Mesure : `VmRSS` lu dans `/proc/<pid>/status` **30 s après le rendu
   de la page d'accueil** ; 3 répétitions, médiane, les 3 valeurs consignées
   avec le hash du build.
5. Deux points secondaires utiles : RSS après un tour complet des pages puis
   retour à l'accueil (fuite), et RSS après 10 minutes au repos.
### 7.3 Premier relevé appareil (28 décembre) — et ce qui manque pour la base

Neuf lectures de `/proc/<pid>/status` sur le téléphone, en continuant à utiliser
l'application (build `1f4a6fb`, ~55 minutes après l'installation, donc hors de la
fenêtre de recompilation QML) :

|heure|VmRSS (kB)|RssAnon (kB)|Notes|
|---|---|---|---|
|01:15:55|336 492|171 880|`VmHWM` 340 640 ; 26 threads|
|01:16:36|310 908|138 332|`RssFile` 172 440|
|01:17:21|390 400|221 284|page TvHeadend ouverte|
|01:18:06|398 184|230 216|`VmHWM` 398 792|
|01:19:07|243 488|214 452|34 threads|
|01:20:07|275 144|242 464|25 threads|
|01:21:07|287 356|210 456|35 threads|
|01:22:07|319 360|242 460|—|
|01:23:07|319 360|242 460|—|

Sur 5 587 892 kB de RAM totale, la médiane fait **≈ 312 Mio, soit ~6 % de la
mémoire de la machine**, pour un lanceur. Le minimum observé est 238 Mio, le
maximum 389 Mio.

Ce que la forme des données dit, et ce qu'elle ne dit pas :

- la courbe **n'est pas monotone** : +88 Mio en deux minutes, puis −155 Mio. Ce
  n'est donc pas, dans cette fenêtre, une fuite au sens strict ; c'est une
  empreinte qui monte et redescend, avec un plancher qui se situe autour de
  240 Mio. `RssFile` est stable (~165-172 Mio : bibliothèques et QML projetés) ;
  c'est `RssAnon` qui bouge (138 → 242 Mio), donc la mémoire allouée par le
  processus lui-même.
- **ce que ça ne prouve pas** : une cause. Le guide TV parse un fichier de
  7,9 Mio (§8.1) et la page TvHeadend était ouverte ; l'aperçu des réglages de
  l'horloge tournait, avec son minuteur à 1 s et son flot d'avertissements
  (§6.1). Les deux sont des candidats, aucun n'est établi.
- **ce qui manquait pour que ça devienne la base de référence** (§7.1) : trois
  relances normales de l'application, lecture 30 s après le rendu de l'accueil,
  écran au repos, `debugLoggingEnabled = false`, profil fixé. Un relancement est
  une action sur l'appareil : elle est faite par le mainteneur, ou avec son
  accord explicite. La tâche 5.1 restait donc ouverte, avec cette observation
  comme point de départ.

### 7.4 Base de référence du 29 décembre (tâche 5.1)

Protocole §7.1 exécuté sur `72acb974` (OnePlus Nord N10, 24.04.5 aarch64),
paquet arm64 `d829f7f` (md5 `c64c1e3d82c05bd1e88e27d3ffbc22af`, binaire installé
md5 `caf467f74a149da739616ae34b0506a0`), profil fixe 13 pages, portrait,
`debugLoggingEnabled = false` (modifié pour la mesure puis restauré à `true`),
lancements Lomiri normaux, attente de démarrage de 8 s puis lecture à +30 s :

| lancement | lancement → mesure | VmRSS (kB) | RssAnon (kB) | RssFile (kB) | VmHWM (kB) | threads |
|---|---|---|---|---|---|---|
| 1 | 10:27:09 → 10:27:47 | 206 368 | 69 604 | 136 628 | 206 480 | 25 |
| 2 | 10:27:49 → 10:28:27 | 206 824 | 71 708 | 134 980 | 206 936 | 25 |
| 3 | 10:28:29 → 10:29:07 | 207 332 | 70 860 | 136 336 | 207 420 | 25 |

Médiane : **206 824 kB (~202 Mio)**, `RssAnon` 70 860 kB, `RssFile`
136 336 kB, 25 threads. Une première série à ~70 s après lancement avec le
même état donnait 206 548 / 207 732 / 210 244 kB : l'empreinte est stable
autour de 202-205 Mio dans ces conditions. L'ancien relevé de 312 Mio (§7.3)
avait été pris après usage et avec le journal de débogage actif ; l'écart
n'est pas attribué sans mesure complémentaire. Les deux points secondaires
(tour complet des pages puis retour, repos de 10 min) restent à faire.

### 7.5 Pistes complémentaires consignées le 29 décembre (non prioritaires)

Le mainteneur demande de les garder pour une évolution future, sans en faire
une priorité. Elles visent des consommateurs identifiés, jamais un mécanisme
générique de pagination RAM → disque des pages QML (voir la réponse du
29 décembre : les pages lointaines sont déjà détruites par le `Loader`, les
pages voisines et Musique sont gardées pour la fluidité et la lecture, et le
noyau gère déjà swap et pages fichier).

| Cible | Levier à mesurer | Risque UX à contrôler |
|---|---|---|
| Vignettes de la galerie | `cacheBuffer`, résolution de décodage (`sourceSize`), relâchement des images hors écran | netteté des vignettes, délai d'apparition, fluidité du défilement |
| Modèle XMLTV et pages voisines | libération du modèle parsé hors page, coût réel des voisins | retour sur le guide sans blocage ni écran vide |
| `pageComponents` | libération LRU des composants des pages lointaines | temps de recompilation/rechargement au retour |
| `keepAlive` de Musique | le rendre conditionnel à la lecture active | lecture qui continue, playlist et sélection conservées |

### 7.2 Les 5 pistes, par gain attendu (**estimations non mesurées**)

| Piste | Gains attendu (ordre de grandeur) | Vérification |
|---|---|---|
| Index Fichiers paresseux et borné | unités de Mo hors usage + fin d'un balayage disque de plusieurs minutes | VmRSS + journal, avec et sans la page dans le profil |
| CalDAV dans un `WorkerScript` | pic de dizaines de Mo à chaque synchro, déplacé hors du GUI (corps acceptés jusqu'à 8 Mio, regex JS) | instrumentation autour d'une passe agenda + VmRSS |
| Borner les instantanés JSON des réglages (agenda, dossiers, `pageConfigsJson`) | centaines de Ko à unités de Mo résidents, et fin de la réécriture du fichier entier à chaque changement | taille du fichier de profil + VmRSS |
| Vignettes de la galerie : `cacheBuffer` réduit, `sourceSize` × devicePixelRatio | unités à dizaines de Mo selon les vignettes décodées | VmRSS stationné sur la galerie avec un jeu de photos fixe |
| Cache u1db : rendre le volume mesurable (nombre de documents) avant d'agir | dépend de la croissance | `sqlite3` sur l'appareil, puis fenêtre de rétention |

## 8. Persistance : où va quoi, et ce qu'il faudrait en faire

Demande du mainteneur (27 décembre) : étudier la meilleure façon de sauvegarder
les paramètres, selon quatre critères — **efficacité, modularité, évolution,
sécurité (mots de passe)**.

### 8.1 Ce qui existe aujourd'hui (constaté en code, 27 décembre)

Sept voies coexistent. Les compteurs sont mesurés dans le dépôt, pas repris de
la documentation.

| # | Voie | Contenu réel | Emplacement | Preuve |
|---|---|---|---|---|
| 1 | `Qt.labs.settings` (`Settings {}` de `Main.qml`) | **75 propriétés** (84 au constat du 27 décembre ; 9 retirées par 5bis.11 le 28 décembre) | fichier de profil (QSettings, organisation non définie) | `Main.qml:853` (`property var settings: Settings {`), recompté sur le bloc seul, accolades suivies |
| 2 | les 4 **blobs JSON** logés dans la voie 1 | `nextcloudAccountsJson` (`:962`), `nextcloudCalendarCacheJson` (`:965`), `nextcloudFoldersCacheJson` (`:971`), `pageConfigsJson` (`:977`) | même fichier que les préférences | même tableau |
| 3 | 3 listes `var` | `page` (`:928`), `customIcon` (`:929`), `favoriteApps` (`:930`) — sauvegardées en `Component.onDestruction` | même fichier | `Main.qml:930-932`, `:1225-1235` |
| 4 | `SecureStore` (plugin C++) | chiffrement **AES‑256‑GCM** des secrets avant qu'ils atteignent la voie 1 ; clé dans un fichier `0600` du répertoire de configuration | même fichier (valeur chiffrée) + fichier de clé | `plugins/SecureStore/securestore.h`, `Main.qml:141-253` |
| 5 | LocalStorage (SQLite) | **4 bases** : flux et articles RSS, tâches, notes, playlists | `Databases/` sous la donnée de l'app | `rss/RssModel.qml:8`, `todo/TodoModel.qml:6`, `notes/NotesModel.qml:9`, `music/PlaylistManager.qml:18` |
| 6 | U1db | cache HTTP (`cached-requests-db`), instance unique | racine de la donnée de l'app | `CachedHttpRequest.qml:88-90` |
| 7 | Fichiers | caches musique et images, octets téléchargés | `~/.cache/launchermodular.lut11/` | `MusicPlayer.qml:42`, `NextcloudFolders.qml:85` |
| 8 | Dans le **code** | notes de version (`qml/ChangeLogs.qml`, texte via `i18n.tr`, `.po` gérés par Weblate), catalogue des pages et de leurs capacités, valeurs par défaut | paquet | `qml/ChangeLogs.qml`, `qml/helpers/PageRequirements.js` |
**Tailles mesurées sur l'appareil (28 décembre, profil réel du mainteneur).**
Ce que « trop gros » voulait dire, chiffré :

| Magasin | Taille mesurée | Détail |
|---|---|---|
| fichier de profil `Qt.labs.settings` | **35 559 octets**, 85 lignes | dont **une seule ligne de 14 930 octets** (`nextcloudCalendarCacheJson`), soit **42 % du fichier** ; `favoriteApps` 6 693 ; `page` 5 843 ; `pageConfigsJson` 2 524 ; `nextcloudFoldersCacheJson` 1 977 ; `nextcloudAccountsJson` 1 390 |
| store u1db du cache HTTP | fichier 118 784 octets | **2 documents**, 49 902 octets de corps cumulés |
| LocalStorage (4 bases) | 44 kB au total | flux 2 lignes (dont **0 ligne d'adresse vide**), tâches 1, notes 1, playlists 0, pistes 0 |
| `~/.cache/launchermodular.lut11/` | **16 Mio** | `xmltv` 9,6 Mio en **3 fichiers** (7 902 361 + 1 043 550 + 1 027 908 octets), `xmltv-icons` 2,5 Mio, `qmlcache` 3,4 Mio, `nextcloud-downloads` 12 kB |

Ce que ces chiffres changent aux décisions du lot 5bis, et ce qu'ils ne changent
pas :

- **l'argument de 5bis.3 n'est pas la taille, c'est l'amplification d'écriture.**
  35 kB, ce n'est pas gros. Mais chaque écriture de réglage réécrit le fichier
  entier, dont 42 % est un cache qui change à chaque passe de synchronisation de
  l'agenda. Le gain attendu d'une sortie des caches hors du profil est donc en
  écritures évitées, pas en octets gagnés — c'est ce que la tâche 5.3 disait en
  supposant, et ce n'est plus une supposition.
- **la borne des instantanés ne se décide pas sur l'existant.** L'instantané
  d'agenda mesure 14,9 kB pour un compte et un agenda ; il n'a aucune borne et
  rien ne dit jusqu'où il ira. Fixer aujourd'hui un plafond d'entrées sur la foi
  de ce seul échantillon serait un chiffre inventé. La borne utile reste à écrire
  comme **règle de croissance** (par exemple « au-delà de N entrées, on ne
  persiste pas », comme les dossiers à 400), pas comme une taille atteinte.
- **le cache u1db est petit sur ce profil** (2 documents). La piste « rendre son
  volume mesurable avant d'agir » a sa première valeur, et elle ne justifie pas
  de le réduire aujourd'hui ; elle justifie de surveiller, ce que dit déjà D2.
- **l'empreinte XMLTV est le premier poste disque** (9,6 Mio, dont un fichier de
  7,9 Mio) et rien ne la purge (§14) : 3 fichiers présents, donc 1 par URL ou
  fenêtre demandée, sans que rien ne supprime les anciens.
- l'inventaire applicatif, lui, est **mesuré** : 79 fichiers `.desktop` vus
  (40 sous `/usr/share/applications`, 39 sous `~/.local/share/applications`,
  **aucun doublon**), 214 336 octets au total, 0 conteneur Libertine. Le coût
  d'un balayage est donc un parsing de ~210 kB, pas un aller-retour réseau — ce
  qui oblige la tâche 3.8.c à chiffrer son bénéfice (§13.4) au lieu de le tenir
  pour évident.

À ne pas s'y tromper : le plugin `MySettings` (17 imports) **n'est pas un
troisième magasin de réglages** — c'est un wrapper DBus (`org.freedesktop.Accounts`,
interface fond d'écran) qui lit des informations du système
(`plugins/MySettings/accountsservice.cpp`, `desktopwallpaper.cpp`). Son nom
entretient la confusion.

La carte **propriété par propriété** — qui écrit, à quel déclencheur, à quelle
fréquence, quelle taille — est au §8.5. C'est elle qui a permis de réduire le
déménagement envisagé à six propriétés.

### 8.2 Diagnostic par critère

**Efficacité.** Un enregistrement de `QSettings` réécrit le fichier entier, et
le format `QSettings` est plat : chaque blob JSON est une seule valeur. Les
deux instantanés qui grossissent (`nextcloudCalendarCacheJson`,
`nextcloudFoldersCacheJson`) sont donc réécrits **à chaque sauvegarde de
n'importe quel réglage**, et inversement. L'accès U1db est synchrone sur le
thread GUI et relit tous les documents à chaque recherche (`KNOWN_ISSUES.md`
§2.16). Les bases SQLite sont ouvertes en `openDatabaseSync`, donc SQL sur le
thread GUI à l'ouverture. **Ce qui n'est pas mesuré** : la taille réelle des
blobs et du cache sur l'appareil (téléphone débranché au moment de l'étude) —
à faire avant toute décision de seuil.

**Modularité.** C'est le défaut le plus coûteux à long terme. Une préférence
doit être **déclarée dans le bloc `Settings` de `Main.qml`** pour exister
(règle projet n°1 : une propriété non déclarée échoue à l'exécution, et
qmllint ne la voit pas). Résultat : chaque page, chaque widget et chaque réglage
ajouté touchent `Main.qml`. Mesuré : `home/Settings.qml` écrit 31 fois dans
`settings.*`, `clock/Settings.qml` 29 fois, `Main.qml` 29 fois. Pire, **deux
représentations de la même intention coexistent** : le contrat « configuration
par page » indexée par `uid` (`pageConfigsJson`, `setPageConfig()`
`Main.qml:304`, `pageConfigRevision` `:82`) **et** des propriétés globales
typées par page. Les pages tierces (`~/.launchermodular/pages/`) n'ont aucun
contrat d'écriture propre : elles ne peuvent que passer par le même magasin
global.

**Évolution.** Il n'y a **aucun mécanisme de version ni de migration** pour les
structures persistées. Le seul code de migration qui existe concerne les
identifiants (`migrateCredentials()`, `Main.qml:235`). Partout ailleurs, la
compatibilité se paie en lecture défensive multi-formes à chaque point de
lecture (`Main.qml:258`, `:296`, `:306` : `try { JSON.parse … } catch`, et le
commentaire « readers reveal both forms » `:233`). Avec **deux cibles maintenues
pendant des années** et une application qui peut être mise à jour indépendamment
de ses données, c'est le risque principal : un changement de forme de
`pageConfigsJson` ou `nextcloudAccountsJson` casse silencieusement les profils
existants.

**Sécurité.** L'état est **meilleur que ne le dit `AGENTS.md`** (« Nextcloud
credentials are stored in clear text ») : les secrets passent par
`SecureStore` (AES‑256‑GCM, clé dans un fichier `0600` séparé, `keyReady()`
**refuse** de stocker en clair si la clé est indisponible — `kodi/Settings.qml:80`,
`nextcloudfolders/Settings.qml:63`, `tvheadend/Settings.qml:60`,
`weather/Settings.qml:95`). Limite, documentée dans le plugin : ce n'est pas un
trousseau du système, un attaquant local qui lit les deux fichiers déchiffre.
Deux faiblesses structurelles : le secret **chiffré vit dans le même fichier
que tout le reste** (difficile à exclure d'une sauvegarde, et la copie du
fichier + la copie de la clé se recouvrent), et **il n'existe aucune vue
« mes accès »** permettant à l'utilisateur de voir et révoquer les serveurs
enregistrés.

#### 8.2.1 Trousseau système (`org.freedesktop.secrets`) — inventaire du 29 décembre

| Cible | État observé | Preuve |
|---|---|---|
| Appareil `72acb974` (24.04.5) | disponible | `gnome-keyring-daemon --components=pkcs11,secrets` (pid 3829) ; `GetNameOwner org.freedesktop.secrets` → `:1.22` ; `Peer.Ping` OK sous le profil click `launchermodular.lut11_launchermodular_2.5.0` |
| Conteneur toolkit 24.04 (`lm-demo`) | disponible | `gnome-keyring-daemon --components=secrets` ; `dbus-send ... org.freedesktop.DBus.Peer.Ping` OK, propriétaire `:1.44` |
| Conteneur toolkit 20.04 (`lm-demo-2004`) | **indisponible à l'activation** | fichier `org.freedesktop.secrets.service` présent, aucun propriétaire ; appel → `org.freedesktop.DBus.Error.Spawn.ExecFailed: Failed to execute program org.freedesktop.secrets: Operation not permitted` |

Le trousseau n'étant pas disponible sur la cible 20.04 maintenue, il ne peut
pas remplacer `SecureStore` sans un repli par cible et une dépendance
supplémentaire (`libsecret`/QtKeychain) non nécessaire aujourd'hui. Décision
du 29 décembre : **conserver `SecureStore`** (AES-256-GCM, clé `0600`, refus
de stocker si le chiffrement est indisponible) ; aucune migration de secret
n'est engagée et aucun repli en clair n'est autorisé. Une usage futur du
trousseau devra d'abord être garanti sur les deux cibles et validé par le
mainteneur.

### 8.3 Trois architectures cibles, évaluées

| Option | Principe | Coût | Ce qu'elle règle | Ce qu'elle ne règle pas |
|---|---|---|---|---|
| **A — Ranger sans déménager** | on garde les 7 voies, on écrit la règle « quoi va où », on corrige la doc | XS | la confusion documentaire | rien des problèmes d'efficacité ni de modularité |
| **B — Trois aires selon la nature de la donnée** | **(1) configuration** = petites préférences durables + secret chiffré, dans `Qt.labs.settings`, avec un **numéro de schéma** et des migrations ; **(2) données** = tout ce qui est recalculable ou resynchronisable (instantanés d'agenda et de dossiers, cache HTTP, bases RSS/tâches/notes/playlists) **hors du fichier de profil**, avec TTL et seuils ; **(3) code** = ce qui est livré avec la version (notes de version, catalogue, valeurs par défaut, traductions) | M, par tranches réversibles | efficacité (le fichier de profil redevient petit), modularité (fin des blobs qui grossissent dans les préférences), évolution (version + migrations), sécurité (le secret n'est plus mêlé aux copies de travail) | le caractère synchrone de `LocalStorage` et d'`u1db` (contrainte de plateforme, pas un choix) |
| **C — Tout dans SQLite** | une base par application, une couche d'accès unique, abandon de `Qt.labs.settings` | L | l'unité de magasin | casse l'interopérabilité avec le bureau et les outils (`dconf`/`QSettings`), réécrit les 4 bases et les 75 propriétés, risque de régression sur les deux cibles, **aucun bénéfice utilisateur visible** | à écarter : coût maximal, gain esthétique |

**Recommandation : B**, par tranches. Elle respecte ce qui existe (SQLite pour
les lignes, U1db pour le cache HTTP, `Qt.labs.settings` pour les préférences)
et s'attaque aux deux vrais défauts : **des caches qui se sont déguisés en
fichier de configuration**, et **l'absence de versionnement**.

### 8.4 Ce qui doit rester dans le code (et pourquoi ce n'est pas un défaut)

Les notes de version, les chaînes traduites, le catalogue des pages et les
valeurs par défaut ont vocation à être **livrés avec la version** : ils
changent avec elle, doivent être relus en revue de code, traduits par
Weblate, et ne peuvent pas être modifiés par des données utilisateur. Les
déplacer dans un magasin les rendrait modifiables, non relus, et désynchronisés
du binaire. Ce qui mérite d'être **revu en méthode**, pas en lieu : l'ajout
d'entrée de changelog et l'incrément de version se font aujourd'hui à trois
endroits à la main (`manifest.json.in`, `appVersion`, `ChangeLogs.qml`) —
d'où les divergences. La bonne réponse est un contrôle (script ou CI), pas une
base de données.

### 8.5 Carte des écritures du fichier de profil (5bis.1, 27 décembre)

**Méthode.** Les propriétés sont lues dans le bloc `qml/Main.qml:853-1022` (bornes reprises le 30 décembre au soir après la section alarmes : 853-1006 le 29, le bloc a grandi de huit clés ce jour-là puis de quatre le 30 avec les réglages météo, rendu une de moins le soir même avec `todayAgendaDays`, une de plus avec `todayShowAlarms`) en suivant
les accolades — pas par un `grep` large sur `Main.qml`, qui contient 134 lignes
`property` et avait donné le « ~94 » corrigé au §8.1. Pour chacune, toute
écriture `settings.<nom> =` ou `appSettings.<nom> =` de `qml/`, en excluant `==`
et `=>`, **y compris quand le `=` termine la ligne** : le motif `=[^=]` en rate
11 sur 131 (il donne 120). Le relevé historique du 27 décembre était :
**131 écritures, 73 propriétés écrites, 12 jamais écrites** sur 85 propriétés ;
la table ci-dessous garde ce relevé et ses numéros de ligne du jour-là (mise à
jour du 28 décembre : le tri du flux principal est parti avec sa propriété
(5bis.10), puis 5bis.11 a supprimé les cinq propriétés mortes et traité les six
figées — le bloc compte désormais **75 propriétés et 0 jamais écrite**, pour
**134 écritures** statiques ; les lignes retirées sont marquées ci-dessous).

**Quatre classes de fréquence**, déduites du contexte de chaque site d'écriture :

- **A — un geste dans des réglages** (51 propriétés) : tap, liste, glissière,
  saisie, case à cocher. Une écriture quand l'utilisateur agit.
- **B — le cycle de vie de l'application** (14) : démarrage, destruction de la
  fenêtre, migration des secrets, changement d'inventaire applicatif. Une à
  quelques écritures par session.
- **C — une réponse serveur ou un chemin programme** (6) :
  `nextcloudCalendarCacheJson`, `nextcloudFoldersCacheJson`, `pageConfigsJson`,
  `nextcloudPassword`, `nextcloudAccountsJson`, `rssFeedChanged`. Les seules dont
  le nombre d'écritures dépend du réseau et de l'usage.
- **D — la démonstration du tutoriel** (1) : `widgetVisibleWeather`.

« ? » = le site n'est dans aucune fonction ni handler nommé (`version`,
`Main.qml:1227`, dans le `Component.onCompleted` de la page d'accueil).
« — » = les 11 jamais écrites au relevé du 27 décembre ; les propriétés
retirées ou traitées le 28 décembre (5bis.11) sont marquées dans la table.

À lire avec cette limite : `Qt.labs.settings` réécrit le fichier de profil à
chaque changement de propriété (comportement documenté de Qt, **non mesuré
ici**). `rssFeedChanged`, écrit trois fois pour une suppression de flux, coûte
donc trois écritures du fichier pour une opération.

**Ce que la carte change. Elle ne renverse pas la recommandation B (trois
aires) : elle en réduit la portée à six propriétés et trois grossissements.**

1. **Cinq propriétés étaient mortes** — une seule occurrence dans tout le
   dépôt, leur déclaration : `playlistNames`, `clockFontWordSpacing`,
   `clockTimeFormat`, `newsBackgroundOpacity`, `nextcloudCalendarName`.
   **Supprimées le 28 décembre** (5bis.11).
2. **Six propriétés étaient lues mais jamais écrites**, donc figées à leur
   défaut, et l'interface ne le disait nulle part : `iconSize` (32 lectures,
   figée à `'0.866525720666956'`), `backgroundColor` (11 lectures),
   `clockFontFamily`, `formatHours` (le mode 12 h testé dans
   `qml/widgets/Clock.qml:122` était inatteignable), `itemsToLoadPerChannel`,
   `nextcloudCalendarHref` (le repli `config.href || settings.href` donnait
   toujours une chaîne vide depuis que l'href vit dans la configuration de
   page). **Traitées le 28 décembre** (5bis.11) : `iconSize`,
   `backgroundColor` et `clockFontFamily` sont devenues des constantes
   (`launchermodular.iconScale`, `surfaceColor`, `clockFontFamily`) ;
   `formatHours` est exposé dans les réglages du widget Horloge ;
   `itemsToLoadPerChannel` dans les réglages RSS ; `nextcloudCalendarHref`
   n'est plus lu.
3. **Un tri qui ne triait pas a été supprimé** (5bis.10, option B, décision du
   mainteneur le 27 décembre) : `qml/components/FeedsModel.qml` lisait
   `appSettings.mainFeedSortField` 15 fois sur 8 lignes alors qu'aucune propriété
   de ce nom n'est déclarée — violation de la règle 1 d'`AGENTS.md`. Raisonement
   relu ligne à ligne : `getValue()` rendait `false` pour chaque ligne, donc
   `mins` et `maxs` restaient `false`, donc `maxs - mins == 0` était vrai, donc
   `sort()` revenait **avant** `feedModel.clear()` — l'algorithme ne s'était
   jamais exécuté. Sont partis avec lui : les quatre-vingts lignes du modèle (il
   ne reste qu'un `ListModel` en `dynamicRoles`), le minuteur qui regroupait les
   appels (`listSortingTimer`, `qml/pages/Rss.qml`, et ses deux garde-fous), et
   `mainFeedSortAsc`, que plus rien ne lisait. **Aucune préférence perdue** : un
   champ jamais écrit ne porte aucun choix. L'ordre affiché est l'ordre d'arrivée
   des réponses, et le fichier le dit au lieu de le subir.
   → `docs/KNOWN_ISSUES.md` §2.20 close. Limite honnête : le « il ne triait pas »
   reste un raisonnement **statique**, donc l'équivalence de comportement
   (supprimer ne change rien de visible) demande un coup d'œil sur la page Flux,
   desktop ou appareil.
4. **Trois grossissements sans purge** : `page`, `customIcon`,
   `pageConfigsJson`. Retirer une page (`qml/Pagemanagement.qml:304`,
   `qml/components/PagesModal.qml:82`) enlève l'entrée du `ListModel` mais ne
   retire rien de `pageConfigsJson` — `grep "delete " qml/Main.qml` est vide.
   Avec `nextcloudCalendarCacheJson`, c'était le seul chemin par lequel le profil
   grossit à l'usage sans jamais redescendre. **Traité le 29 décembre par la
   tâche 5bis.3** : les deux copies de réponse serveur ont quitté le fichier pour
   une base LocalStorage (§8.6), il ne reste que les trois grossissements sans
   purge (tâche 5bis.4 pour la versionnage, et une purge à écrire avec elle).
5. **Un état utilisateur est écrit par une démonstration** : le tutoriel passe
   `widgetVisibleWeather` à `true` (`qml/components/Tutorial.qml:108`) et le
   rétablit à la fin (`:130`) ; une session arrêtée avant `stopDemo` laisse le
   widget météo visible sans que personne l'ait choisi.

**La taille observée sur l'appareil n'est pas remplie** : aucun appareil n'est
connecté. La colonne « taille possible » dit ce que la structure permet, pas ce
que pèse le profil d'un usage réel. Les mesures (fichier de profil, quatre
blobs, store u1db) restent la tâche 5bis.2 et conditionnent tout seuil : sans
elles, déplacer les six propriétés de la classe C reste une hypothèse de gain.

| Propriété (`Main.qml`) | Type | Sites d'écriture | Déclencheur | Fréq. | Taille possible | Aire |
|---|---|---|---|---|---|---|
| `firstRun` (`:848`) | bool | Main.qml:2574; Main.qml:3111 (2) | une fois : première ouverture du dock, dès qu'une seconde page existe | B | scalaire | configuration |
| `firstRunNew` (`:849`) | bool | Main.qml:1222 (1) | une fois, au démarrage | B | scalaire | configuration |
| `tutorialSeen` (`:850`) | bool | Main.qml:3073 (1) | une fois, à la fin du tutoriel | B | scalaire | configuration |
| `developerModeEnabled` (`:851`) | bool | pages/home/Settings.qml:1052 (1) | un tap (réglages) | A | scalaire | configuration |
| `debugLoggingEnabled` (`:853`) | bool | pages/home/Settings.qml:1087 (1) | un tap (réglages) | A | scalaire | configuration |
| `version` (`:854`) | string | Main.qml:1227 (1) | une fois par montée de version (`Versions.isOlder`), au démarrage | ? | scalaire | configuration (marqueur de version) |
| `apiOpenWeatherMap` (`:856`) | string | widgets/weather/Settings.qml:88; widgets/weather/Settings.qml:97 +1 (3) | saisie de la clé (réglages), plus une fois par la migration des secrets | B | scalaire | configuration |
| `unitsFormat` (`:857`) | string | widgets/weather/Settings.qml:174 (1) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `cityName` (`:858`) | string | widgets/weather/Settings.qml:162 (1) | une saisie (réglages) | A | scalaire | configuration |
| `backgroundAnalogHours` (`:860`) | string | widgets/clock/Settings.qml:35; widgets/clock/Settings.qml:37 (2) | un tap (réglages) | A | scalaire | configuration |
| `iconStyle` (`:862`) | string | pages/home/Settings.qml:610 (1) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `iconSize` (`:863`) | string | — | jamais | — | scalaire figé à `'0.866525720666956'` — **retiré du profil le 28/12, constante `iconScale`** | configuration |
| `textColor` (`:865`) | color | pages/home/Settings.qml:863; pages/home/Settings.qml:887 +1 (3) | réglages, plus un correctif au démarrage si la couleur est devenue transparente | B | scalaire | configuration |
| `backgroundColor` (`:866`) | color | — | jamais | — | scalaire figé à `'#000000'` — **retiré du profil le 28/12, constante `surfaceColor`** | configuration |
| `backgroundMode` (`:869`) | string | pages/home/Settings.qml:660; pages/home/Settings.qml:713 +3 (5) | un tap (réglages), le choix d'un fond d'écran | A | scalaire | configuration |
| `backgroundImage` (`:870`) | string | pages/home/Settings.qml:659; pages/home/SelectBackgroundPage.qml:40 (2) | un tap (réglages), le choix d'un fond d'écran | A | scalaire | configuration |
| `backgroundCustomColor` (`:875`) | color | pages/home/Settings.qml:712 (1) | un tap (réglages) | A | scalaire | configuration |
| `backgroundImageOpacity` (`:880`) | real | pages/home/Settings.qml:761 (1) | une glissière (réglages) | A | scalaire | configuration |
| `backgroundOpacity` (`:881`) | real | pages/home/Settings.qml:759; pages/home/Settings.qml:804 +1 (3) | une glissière (réglages), un tap (réglages) | A | scalaire | configuration |
| `backgroundBlur` (`:882`) | int | pages/home/Settings.qml:782; pages/home/Settings.qml:881 (2) | une glissière (réglages), un tap (réglages) | A | scalaire | configuration |
| `backgroundOverlayLight` (`:886`) | bool | pages/home/Settings.qml:858; pages/home/Settings.qml:886 (2) | une case à cocher (réglages), un tap (réglages) | A | scalaire | configuration |
| `folderImage` (`:888`) | string | pages/picture/SelectFolderPage.qml:60; pages/picture/Settings.qml:54 +1 (3) | choix du dossier, plus un correctif de chemin au démarrage sur desktop | B | scalaire | configuration |
| `reverseImagesSort` (`:890`) | bool | pages/picture/Settings.qml:106 (1) | un tap (réglages) | A | scalaire | configuration |
| `imageSelectedSorting` (`:891`) | int | pages/picture/Settings.qml:75 (1) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `openImageExternally` (`:892`) | bool | pages/picture/Settings.qml:126 (1) | un tap (réglages) | A | scalaire | configuration |
| `showOnlyIconApps` (`:895`) | bool | pages/home/Settings.qml:396 (1) | un tap (réglages) | A | scalaire | configuration |
| `homeAppsGrouped` (`:898`) | bool | pages/home/Settings.qml:419 (1) | un tap (réglages) | A | scalaire | configuration |
| `folderMusic` (`:900`) | string | pages/picture/SelectFolderPage.qml:56; pages/music/Settings.qml:31 +1 (3) | choix du dossier, plus un correctif de chemin au démarrage sur desktop | B | scalaire | configuration |
| `folderVideo` (`:901`) | string | pages/picture/SelectFolderPage.qml:58; pages/videos/Settings.qml:31 +1 (3) | choix du dossier, plus un correctif de chemin au démarrage sur desktop | B | scalaire | configuration |
| `videoFontSize` (`:902`) | real | pages/videos/Settings.qml:66 (1) | une glissière (réglages) | A | scalaire | configuration |
| `musicFontSize` (`:903`) | real | pages/music/Settings.qml:66 (1) | une glissière (réglages) | A | scalaire | configuration |
| `folderFontSize` (`:904`) | real | pages/folders/Settings.qml:49 (1) | une glissière (réglages) | A | scalaire | configuration |
| `playlistNames` (`:906`) | var | — | jamais | — | liste `var`, jamais alimentée | **morte — supprimée le 28/12** |
| `musicFontColor` (`:907`) | color | pages/music/Settings.qml:87 (1) | un tap (réglages) | A | scalaire | configuration |
| `videoFontColor` (`:908`) | color | pages/videos/Settings.qml:87 (1) | un tap (réglages) | A | scalaire | configuration |
| `folderFontColor` (`:909`) | color | pages/folders/Settings.qml:70 (1) | un tap (réglages) | A | scalaire | configuration |
| `clockFontColor` (`:911`) | string | pages/clock/Settings.qml:131 (1) | un tap (réglages) | A | scalaire | configuration |
| `clockFontFamily` (`:912`) | string | — | jamais | — | scalaire figé à `"DSEG7Classic"` — **retiré du profil le 28/12, constante `clockFontFamily`** | configuration |
| `clockFontItalic` (`:913`) | bool | pages/clock/Settings.qml:158; pages/clock/Settings.qml:161 +4 (6) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `clockFontWeight` (`:914`) | int | pages/clock/Settings.qml:157; pages/clock/Settings.qml:160 +4 (6) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `clockHHMMSS` (`:915`) | bool | pages/clock/Settings.qml:227; pages/clock/Settings.qml:229 (2) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `clockFontSize` (`:917`) | string | pages/clock/Settings.qml:111 (1) | une glissière (réglages) | A | scalaire | configuration |
| `clockFontWordSpacing` (`:918`) | string | — | jamais | — | scalaire | **morte — supprimée le 28/12** |
| `clockTimeFormat` (`:919`) | string | — | jamais | — | scalaire | **morte — supprimée le 28/12** |
| `formatHours` (`:920`) | string | — | jamais | — | scalaire figé à `'24h'` — **exposé dans les réglages du widget Horloge le 28/12** | configuration |
| `searchEngine` (`:922`) | string | pages/home/Settings.qml:451 (1) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `limiteDaysCalendar` (`:924`) | int | pages/calendar/Settings.qml:124 (1) | une saisie (réglages) | A | scalaire | configuration |
| `limiteDaysWidgetEvent` (`:925`) | int | widgets/event/Settings.qml:116 (1) | une saisie (réglages) | A | scalaire | configuration |
| `limiteItemWidgetEvent` (`:926`) | int | widgets/event/Settings.qml:158 (1) | une saisie (réglages) | A | scalaire | configuration |
| `page` (`:928`) | var | Pagemanagement.qml:38; components/PagesModal.qml:43 +5 (7) | gestes de gestion des pages (retour, fermeture du panneau, `PagesSetup`) ; réécrit au démarrage (liste par défaut, attribution des uid) et à la destruction | B | liste, une entrée par page (`name`, `icon`, `data`) ; **jamais purgée** | configuration |
| `customIcon` (`:929`) | var | pages/Home.qml:806; Main.qml:1238 +2 (4) | retrait d'une icône personnalisée ; réécrit au démarrage si absent et à la destruction | B | liste, une entrée par icône (`name`, `icon`, `action`) ; **jamais purgée** | configuration |
| `favoriteApps` (`:930`) | var | pages/home/Settings.qml:136; pages/home/Settings.qml:144 +2 (4) | ajout ou retrait d'un favori ; réécrit au démarrage si absent et à la destruction | B | liste, une entrée par favori | configuration |
| `newsBackgroundOpacity` (`:932`) | bool | — | jamais | — | scalaire | **morte — supprimée le 28/12** |
| `widgetMessageClick` (`:933`) | string | widgets/lastmessage/Settings.qml:137 (1) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `widgetMessageSummary` (`:934`) | bool | widgets/lastmessage/Settings.qml:99; widgets/lastmessage/Settings.qml:101 (2) | un tap (réglages) | A | scalaire | configuration |
| `widgetMessageFilterOnReceivedMessages` (`:935`) | bool | widgets/lastmessage/Settings.qml:112; widgets/lastmessage/Settings.qml:114 (2) | un tap (réglages) | A | scalaire | configuration |
| `numberOfCallWidget` (`:936`) | int | widgets/lastcall/Settings.qml:87 (1) | une saisie (réglages) | A | scalaire | configuration |
| `numberOfMessageWidget` (`:937`) | int | widgets/lastmessage/Settings.qml:87 (1) | une saisie (réglages) | A | scalaire | configuration |
| `widgetCallClick` (`:938`) | string | widgets/lastcall/Settings.qml:111 (1) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `widgetFavoriteContactClick` (`:939`) | string | widgets/favoritecontact/Settings.qml:71 (1) | un choix dans une liste (réglages) | A | scalaire | configuration |
| `widgetVisibleClock` (`:941`) | bool | pages/home/Settings.qml:928 (1) | un tap (réglages) | A | scalaire | configuration |
| `widgetVisibleWeather` (`:942`) | bool | pages/home/Settings.qml:946; components/Tutorial.qml:108 +1 (3) | réglages de l'accueil **et** la démonstration du tutoriel (`startDemo`/`stopDemo`) | D | scalaire | configuration |
| `widgetVisibleAlarm` (`:943`) | bool | pages/home/Settings.qml:964 (1) | un tap (réglages) | A | scalaire | configuration |
| `widgetVisibleLastcall` (`:944`) | bool | pages/home/Settings.qml:983 (1) | un tap (réglages) | A | scalaire | configuration |
| `widgetVisibleLastmessage` (`:945`) | bool | pages/home/Settings.qml:1002 (1) | un tap (réglages) | A | scalaire | configuration |
| `widgetVisibleEvent` (`:946`) | bool | pages/home/Settings.qml:1021 (1) | un tap (réglages) | A | scalaire | configuration |
| `itemsToLoadPerChannel` (`:947`) | int | — | jamais | — | scalaire figé à `7` — **exposé dans les réglages RSS le 28/12** | configuration |
| `selectedCalendarIds` (`:948`) | var | widgets/event/Settings.qml:37 (1) | la sélection d'un agenda | A | liste d'identifiants d'agendas | configuration |
| `selectedCalendarPageIds` (`:949`) | var | pages/calendar/Settings.qml:58 (1) | la sélection d'un agenda | A | liste d'identifiants d'agendas | configuration |
| `fullScreen` (`:951`) | bool | pages/Clock.qml:104; pages/Picture.qml:67 +2 (4) | double-tap sur les pages plein écran, plus l'état au démarrage | B | scalaire | configuration |
| `nextcloudUser` (`:953`) | string | pages/nextcloudcalendar/Settings.qml:197; pages/nextcloudfolders/Settings.qml:84 (2) | l'enregistrement des réglages de la page | A | scalaire | configuration |
| `nextcloudPassword` (`:954`) | string | Main.qml:227 (1) | `setNextcloudPassword` (chiffre avant d'écrire) | C | scalaire | configuration (secret chiffré) |
| `nextcloudUrl` (`:955`) | string | pages/nextcloudcalendar/Settings.qml:196; pages/nextcloudfolders/Settings.qml:83 (2) | l'enregistrement des réglages de la page | A | scalaire | configuration |
| `nextcloudBasePath` (`:956`) | string | pages/nextcloudfolders/Settings.qml:86 (1) | l'enregistrement des réglages de la page | A | scalaire | configuration |
| `nextcloudCalendarHref` (`:959`) | string | — | jamais | — | scalaire figé à `''` — **lecture supprimée le 28/12** | configuration |
| `nextcloudAccountsJson` (`:962`) | string | Main.qml:291 (1) | `setNextcloudAccountsJson` (chiffre avant d'écrire) | C | liste JSON, une entrée par compte (valeur chiffrée) | configuration (secret chiffré) |
| `nextcloudCalendarCacheJson` (`:966`) | string | pages/NextcloudCalendar.qml:251 (1) | **une seule fois** : la copie d'un profil d'une version antérieure est reprise par le magasin, puis la propriété est remise à `''` | jamais d'écriture nouvelle | **vide depuis le 29/12** : les événements vivent dans `launchermodular-snapshots` (§8.6) | configuration (vestigiale) |
| `nextcloudFoldersCacheJson` (`:971`) | string | pages/NextcloudFolders.qml:306 (1) | même reprise : lecture du profil ancien, puis remise à `''` | jamais d'écriture nouvelle | **vide depuis le 29/12** : le listing vit dans le même magasin (§8.6) | configuration (vestigiale) |
| `rssFeedChanged` (`:974`) | bool | pages/Rss.qml:160; pages/rss/Settings.qml:240 +1 (3) | ajout ou suppression d'un flux (trois écritures pour une opération) | C | scalaire | configuration |
| `pageConfigsJson` (`:977`) | string | Main.qml:271; Main.qml:312 (2) | à chaque enregistrement des réglages d'une page (sept fichiers appellent `setPageConfig`) | C | objet JSON, une entrée par uid de page ; **jamais purgée** à la suppression d'une page | **donnée** (réglages par page) |
| `nextcloudCalendarName` (`:978`) | string | — | jamais | — | scalaire | **morte — supprimée le 28/12** |
| `launcher_markdown_help` (`:981`) | bool | pages/Notes.qml:179; pages/Notes.qml:190 (2) | fermeture de l'aide Markdown de la page Notes | B | scalaire | configuration |
| `launcher_notes_sample` (`:984`) | bool | pages/Notes.qml:146 (1) | première ouverture de la page Notes | B | scalaire | configuration |
| `dataRefreshMinutes` (`:990`) | int | pages/home/Settings.qml:1140 (1) | un choix dans une liste (réglages) | A | scalaire | configuration |

Les numéros de ligne de cette table ne sont pas garantis dans le temps :
`sh tools/debug/doc-line-check.sh` vérifie que chaque citation du dépôt désigne
une ligne qui existe (pas qu'elle dit ce qu'on lui prête — c'est le rôle de la
relecture humaine, que le mode `--print` du dispositif sert).

### 8.6 Sortie des caches du fichier de profil (5bis.3, fait le 29 décembre)

**Ce que la tâche demandait et ce qui a été fait.** La tâche écrivait « dans
`~/.cache/launchermodular.lut11/` (chemin déjà utilisé et inscriptible) », c'est
à dire un fichier. **Écart assumé : le support retenu est une base
`QtQuick.LocalStorage`** (`launchermodular-snapshots`), et la raison est une
contrainte de plateforme vérifiée, pas un goût :

- **lire un fichier texte est impossible au QML embarqué**. `Terminalaccess`
  expose `writeBytes` et `fileExists` mais **aucune lecture**
  (`plugins/Terminalaccess/terminalaccess.h`) ; `MySettings` est un wrapper DBus
  du système, pas un disque (§8.1) ; une `XMLHttpRequest` en `file://` n'a jamais
  été prouvée sur les deux cibles, et `tools/debug/worker-capabilities-check.sh`
  montre qu'un `WorkerScript` ne peut atteindre **aucun module QML**. Écrire un
  JSON dans `~/.cache` obligeait donc soit à ajouter une API de lecture bloquante
  à un plugin (interdit : `Terminalaccess` tient un `QProcess` partagé et
  bloquant, AGENTS règle 5), soit à ajouter une dépendance. Les deux sont plus
  chers que le problème.
- LocalStorage est **déjà** l'aire des données de l'application (quatre bases,
  §8.1), sa disponibilité est mesurée sur les deux images
  (`Platform.hasLocalStorageModule`), et ses trois comportements traîtres sont
  **déjà mesurés** (`tools/debug/localstorage-capabilities-check.sh`) : une
  colonne s'y lit sur la ligne, une suppression qui rate est silencieuse, et le
  corps d'une `transaction()` qui lève ne défait pas ce qu'il a écrit. Le code a
  été écrit contre ces mesures (une instruction par transaction).

**Ce qui a été écrit.** `qml/helpers/SnapshotStore.qml`, un `QtObject`
instancié dans `Main.qml` et atteint par `launchermodular.snapshotStore` (même
forme que le moteur de rafraîchissement : un singleton QML ne voit pas l'export
`launchermodular`). Une ligne par instantané, ouverte à la première utilisation
et jamais au démarrage. Le contrat, les raisons de chaque borne et la table des
comportements sont dans `docs/ARCHITECTURE.md` §8.2 ; les trois règles qui
engagent un écran sont reprises ci-dessous parce qu'elles sont des décisions de
conception :

| Règle | Choix | Pourquoi ce choix plutôt qu'un autre |
|---|---|---|
| Âge maximal | 7 jours, vérifié **à la lecture**, avec effacement de la copie périmée | Une copie d'agenda d'une semaine n'est plus une copie de travail : la présenterait comme l'agenda d'aujourd'hui serait présenter une semaine de changements jamais vus. Le balayage à la lecture évite un minuteur de plus dans un lanceur dont le moteur de rafraîchissement est déjà le seul réveil (lot 5bis). |
| Volume | `CachePolicy.MAX_STORED_BODY_BYTES`, **réutilisé** du cache HTTP | Un plafond propre au magasin serait un deuxième nombre à justifier pour la même question (« à partir de quelle taille un document devient-il un vidage »). Le plafond est refus **sans effacer** la ligne en place : c'est le seul affichage hors ligne de la page. |
| Reprend le profil | `read()` accepte un `legacyBody` et l'écrit **avec la date qu'il porte**, puis l'appelant remet sa propriété à `''` | Sans reprise, la mise à jour ferait perdre à un utilisateur l'agenda qu'il pouvait déjà lire hors ligne. Avec une date remise à aujourd'hui, le moteur croirait détenir une copie fraîche : le refus des copies déjà périmées évite aussi d'écrire pour rien. |

**Aucune migration n'était nécessaire** : la reprise se fait au premier appel,
et un profil vierge n'a rien à reprendre. La propriété reste **déclarée** dans
`Main.qml` (règle 1 d'AGENTS.md : une propriété non déclarée fait échouer
l'application à l'exécution), avec un commentaire qui dit qu'elle n'est lue que
pour être sortie.

**Ce que ça change, mesuré.** Le profil ne porte plus 14 930 octets par passe de
synchronisation d'agenda : `Qt.labs.settings` réécrit le fichier pour un réglage
sans réécrire la copie. Vérifié dans le conteneur 24.04 de démonstration le
29 décembre, profile réel du mainteneur transféré : après ouverture de la page
Calendrier, `nextcloudCalendarCacheJson=` est revenu **vide** dans le fichier de
profil et la ligne `nextcloud-calendar` (3 006 octets) est dans la base ; le
fichier de profil est **redescendu**. Vérification la plus forte, faite en
**arrêtant les faux backends** puis en relançant : la page Calendrier affiche
toujours son mois (message « The server did not answer » à l'écran) — l'affichage
hors ligne vient donc bien du nouveau support, avec la propriété de profil vide.
Le retour du profil ancien dans le fichier (une restauration manuelle du fichier
a remis la valeur) a été **automatiquement re-nettoyé** à l'ouverture de la page,
ce qui prouve que la reprise ne peut pas faire remonter la copie dans le profil.

**Ce que ça ne fait pas.** Le store U1db du cache HTTP (`cached-requests-db`)
n'est pas touché : il est déjà hors du profil et sa volumétrie n'a rien de
problématique sur le profil mesuré (2 documents, 118 784 octets de fichier,
§8.1). La tâche garde donc sa seconde moitié, reportée : rendre son volume
mesurable avant d'agir (D2).

## 9. Imports, plateforme et préparation Qt6 / 26.04

### 9.1 Ce qui est vérifié dans les deux images Clickable

**Tous** les modules importés par `qml/` sont présents dans les deux
images locales (Qt 5.12.8 pour 20.04, Qt 5.15.13 pour 24.04-1.x), y compris
les modules dits « à risque » : `QtContacts`, `QtOrganizer`, `U1db`,
`Lomiri.History`, `Lomiri.Contacts`, `Lomiri.Thumbnailer`,
`Lomiri.Content`, `Lomiri.Connectivity`, `QtSystemInfo`,
`QtSensors`, `QtGraphicalEffects`. Réserve assumée : conteneurs
**amd64**, pas le rootfs arm64 de l'appareil ; et **la présence du module ne
prouve ni le service D-Bus derrière** (historique, vignettes, content-hub)
**ni le provider contacts/agenda**. Le solde se valide par
`Platform.diagnostics()` sur l'appareil.

Piège vérifié : une sonde `qmlscene` module par module **ne vaut rien**
(`import Lomiri.Thumbnailer 0.1` déclenche une activation D-Bus bloquante
et fait timer la sonde alors que le module est installé) ; le rendu thématisé
Lomiri segfaulte dans le conteneur. **Ne pas promettre de « lancement de
fumée » complet.**

### 9.2 L'ombrage `QtQuick.Controls` est plus large que documenté

**29 fichiers** importent `QtQuick.Controls 2.x` **sans alias** à côté de
`Lomiri.Components 1.3` (mesuré le 27 décembre : 37 fichiers mixtes, 8
aliasés ; 36/7 depuis le retrait de l'import inutilisé de `Rss.qml` le
28 décembre). `Label` apparaît dans 58 fichiers, `Dialog` dans 17. Le risque
décrit dans `docs/QT6.md` comme propre à `Main.qml` est donc un passage
systématique. Le bon réflexe existe déjà (`as QControls`, par exemple
`LauncherTextField.qml:2`).

### 9.3 Rendre visible un import manquant **avant** l'appareil

Six dispositifs **existent déjà** dans le dépôt (le harnais QtTest et cinq
autres). **Aucun n'est lancé par la CI** : le job `verify` qui doit le faire
est **écrit** (décision D4,
`.github/workflows/main.yml:40`) mais **n'a jamais tourné sur GitHub Actions** —
il faut lire sa première exécution avant d'écrire le contraire.

| Dispositif | Couvre | Lancement |
|---|---|---|
| `tests/run.sh` (QtTest) | le C++ de l'aide XMLTV, sur les deux frameworks | `CLICKABLE_FRAMEWORK=… clickable run tests/run.sh` (exige un TTY) |
| `tools/tests/run.mjs` (Node) | le JavaScript pur chargé par l'app (`CalDav.js`, `Duration.js`, `CachePolicy.js`, `Versions.js`) — **84/84 verts le 27 décembre** | `node tools/tests/run.mjs` (Node seul, pas de Docker) |
| `tools/debug/qml-compile-check.sh` | **la compilation du QML avec les imports de l'app résolus**, dans l'image Clickable — le seul dispositif qui voie un module QML manquant avant l'appareil | `sh tools/debug/qml-compile-check.sh` (arbre de build du même framework) |
| `tools/debug/connections-syntax-check.sh` | un handler `Connections` écrit `function onX()` : **Qt 5.15+**, donc **connecté à rien sous Qt 5.12 sans rien imprimer** (mesuré dans les deux images le 27 décembre) | `sh tools/debug/connections-syntax-check.sh` (lit l'arbre de travail : ni Docker, ni build) |
| `tools/debug/worker-capabilities-check.sh` | ce qu'un fil `WorkerScript` peut atteindre : `Qt.createComponent` **n'y existe pas**, donc **aucun module QML** (dont U1db, donc le magasin du cache HTTP) n'est utilisable depuis un worker ; `XMLHttpRequest` y va au bout | `sh tools/debug/worker-capabilities-check.sh` (Docker, pas d'arbre de build) |
| `tools/debug/localstorage-capabilities-check.sh` | la frontière `QtQuick.LocalStorage` : lecture d'une colonne, d'un rowid, d'un `count()`, coût d'un mauvais identifiant, **absence de retour arrière** (`§10.2`) | `sh tools/debug/localstorage-capabilities-check.sh` (Docker, pas de réseau : ouvre sa propre base) |
| `tools/debug/folder-search-check.sh` | `qml/components/FolderSearch.qml` (tâche 3.4) sur fixtures créées par le script : mode `eager`, mode `lazy` sans index tant qu'aucune recherche non vide, `pendingSearch` rejoué, et mutant où le `Loader` d'index est actif au chargement **refusé** | `sh tools/debug/folder-search-check.sh` (Docker, arbre de build du même framework, pas de réseau) |

Le job `verify` lance les quatre premiers sur les deux frameworks de la matrice
existante (`.github/workflows/main.yml:9-10`) : les deux sondes de capacités ne
sont pas dans la CI parce qu'elles répondent à une question ponctuelle et ne
traduisent pas une régression du code de l'application.

### 9.4 Feuille de route Qt6, petites étapes réversibles

| # | Étape | Coût | Désendettement | Risque 20.04 |
|---|---|---|---|---|
| 1 | Job CI des dispositifs de vérification (§9.3) — **écrit, jamais exécuté** | S | **élevé** | nul (CI seule) |
| 2 | Alias `QControls` dans les 29 fichiers mixtes, fichier par fichier, avec contrôle visuel par page | M | moyen-élevé | faible |
| 3 | Harmoniser les versions d'imports (`QtQuick 2.12`, `Window 2.12`, `Popups 1.3`, `Controls 2.12`) | XS-S | faible-moyen | faible (tout résolu sur les deux cibles) |
| 4 | Croiser l'inventaire d'imports avec `PageRequirements.js` et les booléens `Platform.has*Module` | S | moyen | nul |
| 5 | Consigner la couture musique : `QtMultimedia` confiné à `music/MusicPlayer.qml` (l'`Audio` impose le `keepAlive` du pager, `Main.qml:1827`) | XS | moyen | nul |
| 6 | Compile-check Qt 6 des **seuls plugins C++** en job annexe (`-DUSE_QT6=ON` dans une image bureau Qt6) | M | moyen | nul (builds 20.04/24.04 inchangés) |
| 7 | Recenser les 27 imports de `QtGraphicalEffects` (18 instances dans 10 fichiers ; 17 imports inutilisés) par effet et **documenter** le remplacement 1-pour-1, sans toucher les imports | S | moyen | nul |
| 8 | Le jour où Lomiri Qt6 sort : importer module par module en gardant le build Qt5 vert | L | — | — |

**Ce qu'il ne faut pas anticiper** : pas de `Qt5Compat`/`MultiEffect` ni de
retrait de `QtGraphicalEffects` aujourd'hui (les deux cibles sont Qt 5) ; pas
d'imports sans version ; pas de réécriture du lecteur de musique avant
Lomiri Qt6 ; pas de migration hors `Qt.labs.settings` ; **pas de retrait de la
cible 20.04** ; pas de grand réordonnancement d'imports en prétexte Qt6.

Incertitudes à écrire comme telles : l'avenir sous Qt6 de `U1db` (dépend
d'UBports, pas de Qt), de `QtQuick.LocalStorage`, des modules `Lomiri.* 0.1`
(API 0.x non gelée), et la date/forme de `Lomiri.Components 2.x`.

## 10. Préconisations consolidées

Classification : **A** = QML seul ; **B** = plugin C++ ; **C** = non
réalisable sans preuve.

Les pages candidates sont traitées à part, au §11.

| # | Préconisation | Classe | Coût | Bénéfice utilisateur | Preuve |
|---|---|---|---|---|---|
| 1 | Un seul chemin vers les réglages (`openPageSettings()` partout) | A | 3 fichiers | plus de page en erreur ni de réglages sans contexte | §5.2 |
| 2 | `EmptyStateMessage` généralisé (message + bouton d'action) et utilisé par les pages restantes | A | 6-7 fichiers | « rien à afficher » explique et propose | §5.3, composant existant |
| 3 | Bouton « Reload » désactivé pendant un fetch (TvGuide, TvHeadend) | A | 2 fichiers | pas de double demande | modèle `Rss.qml:23-29` |
| 4 | Minuteurs de guide calés sur la visibilité | A | 2 fichiers | moins de réveils, batterie | `TvGuide.qml:774`, `TvHeadend.qml:541` |
| 5 | Lightbox asynchrone + `sourceSize` × pixel ratio | A | 1 fichier | galerie plus réactive et plus nette | `Picture.qml:46-57` |
| 6 | CalDAV dans un `WorkerScript` | A | 2-3 fichiers | plus de gel pendant la synchro d'agenda | §4.2, gabarit existant |
| 7 | Centraliser les besoins recopiés : en-tête d'authentification (10), URL WebDAV (3), parsing PROPFIND (2), triplet de recherche fichiers (3), pattern LocalStorage (4) | A | 5 lots progressifs | cohérence, et un seul endroit à corriger | §4.1 |
| 8 | Migrer les 5 pages de réglages restantes vers le cadre partagé | A | 5 fichiers | réglages identiques partout | §5.3 |
| 9 | Chantier « encre » (blancs et gris codés en dur → encre thématique) | A | élevé, 207 occurrences | **mode clair lisible** | §5.3 |
| 10 | Job CI des dispositifs de vérification (écrit, jamais exécuté) | A (CI) | S | moins de versions cassées à l'installation | §9.3 |
| 11 | Tirage-pour-rafraîchir sur les pages synchronisées | A mais **bloqué appareil** | 4 fichiers | geste unique pour recharger | priorité de gestes `KNOWN_ISSUES.md` §2.11 |
| 12 | Plier les trois voies HTTP en une seule (voir §10.1) | A | 4 fichiers + 3 | un seul endroit où traiter le hors réseau, le délai et l'erreur | §4.1 |
| 13 | Inventaire applicatif piloté par le moteur, avec copie persistée | A | 2-3 fichiers | accueil utilisable immédiatement, plus de balayage à chaque création de page | `Home.qml:938-953` |
| 14 | Persistance en **trois aires** (configuration / données / code), caches hors du fichier de profil, schéma versionné, vue « mes accès » | A, puis B pour le trousseau | M par tranches | mises à jour qui ne cassent plus les profils, profil léger, secrets sortis du fichier de travail | §8 |

Le point le plus coûteux et le plus dangereux du dépôt — `Terminalaccess`
et son `waitForFinished()` sans plafond sur le thread GUI, appelé avec
`sudo` depuis l'accueil — **n'est pas une cible de refactoring** : il
touche une décision documentée et sera proposé séparément au mainteneur.

### 10.1 Uniformiser : deux axes, et aucune exception sans justification

La consigne du mainteneur (27 décembre) est claire : **dès que c'est
possible, on uniformise, et toute non-uniformisation doit être justifiée.**
L'examen mécanisme par mécanisme remplace la liste initiale (qui était une
constatation, pas une décision). Deux axes sont distincts et doivent l'être :

- **axe « quand »** : qui décide de rafraîchir → le moteur, ou la page ;
- **axe « avec quoi »** : quel client, quel constructeur d'URL, quel parseur,
  quel mode de stockage.

| Mécanisme (occurrences) | Uniformisable ? | Cible | Coût | Si ce n'est pas possible : la raison, et ce qui la lèverait |
|---|---|---|---|---|
| En-tête d'authentification Basic (10 constructions initiales ; centralisées le 28 décembre dans `qml/helpers/HttpAuth.js`, tâche 3.2) | **oui, fait** | un utilitaire | S | — |
| URL WebDAV (3), parsing PROPFIND (2) — **fait le 28 décembre** (tâche 3.3) : `qml/helpers/WebDav.js`, testé par `tools/tests/webdav.test.mjs` ; capture réelle d'un PROPFIND restant à faire | **oui, fait** | un module WebDAV partagé | M | — |
| Pattern LocalStorage (4 : RSS, tâches, notes, playlists) | **en partie, et pas maintenant** | deux corrections ponctuelles faites (voir §10.2) ; helper commun **sur sursis motivé** | M | comparées une à une (27 décembre), les quatre implémentations divergent sur sept points : nature de l'objet (trois `pragma Singleton`, un composant instancié par `Music.qml:39`), ouverture (immédiate en initialiseur de propriété, vs différée avec gardes `if (!db)`), cardinalité du schéma (une table, vs **deux avec clé étrangère et clé TEXT** dans `PlaylistManager`), granularité des transactions (une instruction, vs **lots multi-`executeSql`**), stratégie d'erreur (`try/catch` à l'init seulement, vs par opération, vs aucun), resynchronisation du modèle (`insert`/`remove` chirurgical, vs `buildModel()` complet), et déclencheur de la lecture (`Component.onCompleted` du singleton, de la page, ou du composant). Un helper qui n'aurait ni les lots ni les gardes aurait uniformisé trois fichiers sur quatre **en en annonçant quatre**. L'API `LocalStorage` reste de plus synchrone sur le thread GUI : l'uniformisation ne porterait jamais que sur la façon de coder. **Ce qui lèverait le sursis** : (a) la tâche 5bis.4 (numéro de schéma et migration au démarrage), qui impose déjà un point d'entrée d'ouverture ; (b) un cinquième magasin local ; (c) la correction de l'atomicité de `PlaylistManager` (`docs/KNOWN_ISSUES.md` §2.18, défaut mesuré) — le helper porterait alors la discipline d'erreur, pas le SQL |
| Triplet recherche fichiers (3) — **fait le 28 décembre** (tâche 3.4) : `qml/components/FolderSearch.qml`, modes `eager` (Musique, Vidéos) et `lazy` (Fichiers), sonde `tools/debug/folder-search-check.sh` ; contrôle sur l'appareil restant | **oui, fait** | un composant partagé | M | — |
| État vide / indicateur d'activité / couleur d'erreur | **oui** | `EmptyStateMessage` + `ActivityIndicator` + jeton d'erreur unique | S-M | — |
| `XMLHttpRequest` brut (1 site de page restant : `NextcloudFolders.qml:560`, téléchargement binaire ; les deux autres du constat sont passés par `NetworkHelper`) | **oui** | `NetworkHelper` | S | la troisième voie n'a aucune raison d'être : pas de cache, pas de délai borné, pas d'erreurs normalisées. Le verbe `PROPFIND` passe par `NetworkHelper` (verbe personnalisé) sans difficulté |
| `CachedHttpRequest` hors du moteur (cache des flux) | **oui, déjà à moitié** | une seule instance (`launchermodular.feedCache`), fenêtre alignée sur la période, **décision de servir prise avant le corps** (`CachePolicy.serveDecision`) | fait | l'accès `u1db` reste synchrone sur le thread GUI et **ne peut pas en sortir** : vérifié le 27 décembre dans les deux images (`tools/debug/worker-capabilities-check.sh`), `Qt.createComponent` est absent d'un `WorkerScript`, donc aucun module QML n'y est atteignable. Le transport n'était pas en cause — il est **déjà** dans un `WorkerScript` (`qml/helpers/CachedHttpRequest.js`) et une requête y va jusqu'au bout sur les deux cibles. Ce qui reste sur le fil graphique est la **lecture du store suivie de son parse**, et c'est une limite d'architecture, pas un choix : le plafond de 4 Mio est la seule protection de ce chemin |
| XMLTV (`XmltvHelper`, C++) | **en partie** | conserver le filtrage hors GUI (`xmltvhelper.cpp:296`), **aligner le cache et la politique d'échéance** sur ceux du moteur | M | ce qui n'est pas uniformisable : `XmltvHelper` possède son propre cache fichier et ses propres octets en mémoire (guides de plusieurs centaines de Mo). Le faire passer par le cache HTTP u1db signifierait **stocker deux fois** un corps géant. Le bon compromis : une politique d'échéance commune, deux supports de stockage.
**Et ce qui n'est pas aligné, avec sa raison (D9, 27 décembre)** : l'âge maximum
du guide est fixé à vingt-quatre heures (`guideMaxAgeSeconds` de
`qml/pages/TvGuide.qml`) et ne suit donc plus `dataSync.periodMs`. Un guide se
télécharge en entier et s'écrit décompressé : suivre une période de quinze minutes
coûterait 96 corps complets par jour, écrits sur le flash. Le moteur garde la
main sur **quand** réveiller la page (`syncKey`), l'âge propre porte sur **la
taille du corps** ; tout passage forcé (bouton « Reload », tirage-pour-rafraîchir)
télécharge sans regarder l'âge, et `periodMs = 0` (« jamais ») reste « jamais ».
Ce qui lèverait l'exception : des guides visés à la fois petits et publiés dans
l'heure |
| `NetworkHelper` comme primitive | **statut à décider** | soit primitive de bas niveau autorisée partout, soit remplacée par une façade unique | — | ce qui serait une **mauvaise** uniformisation : envelopper une requête asynchrone déjà correcte dans une couche de plus, sans gain pour l'utilisateur. À trancher avec le mainteneur (question posée au §12) |
| Modèles QML locaux (`FolderListModel`, `OrganizerModel`, `ContactModel`, `HistoryThreadModel`, `AlarmModel`) | **non, et ce n'est pas une exception** | rien | — | ce ne sont pas des synchronisations : ces modèles se mettent à jour eux-mêmes, sans réseau. Le moteur décide *quand* aller chercher loin ; il n'a rien à planifier ici. Le code de ces modèles reste uniformisé (triplet de recherche, états) |
| `ContactHelper` (contacts, bloquant) | **pas maintenant** | attendre une variante asynchrone | B (plugin) | `contacthelper.h:16-19` expose un appel synchrone ; le passer derrière une période signifierait **geler le thread GUI à chaque échéance**, soit aggraver le défaut connu. Conditions de levée : une méthode asynchrone dans le plugin, ou l'abandon de la page qui en dépend |
| Kodi (état d'un média diffusé) | **non, justifié** | rien | — | ce n'est pas une donnée qui vieillit : l'état d'un lecteur Kodi se lit **à l'interaction**, une réponse de 55 minutes est fausse par construction, et le mettre en cache le rendrait trompeur. Le transport, lui, est uniformisé (tâche 3.2) |
| Notes Nextcloud (sync montante) | **non, justifié** | rien | — | une synchro automatique **enverrait des données que l'utilisateur n'a pas demandées** : c'est une question de consentement, pas de technique. La descendante (lister les notes) pourrait passer par le moteur si une page en affiche sans action ; la montante reste déclenchée par l'utilisateur |
| `AppHandler.reload` (inventaire des applications) | **oui** | piloté par le moteur + copie persistée, comme l'agenda et les dossiers | M | était classé à tort « non » : rien ne le distingue des autres sources, sauf qu'il est local et donc éligible à une copie. Bénéfice direct sur le temps d'ouverture de l'accueil |
| `Lastcall.qml:162` `Qt.callLater` | **sans objet** | rien | — | ce n'est pas un mécanisme de chargement mais une correction de l'ordre d'exécution au sein d'un modèle déjà traité ci-dessus |
| Résolution de décodage des images (`sourceSize` × `Screen.devicePixelRatio`) | **oui, sauf en grille** | motif unique ailleurs (accueil, visionneuse pleine page) | fait | **la grille de `Picture.qml` reste à la taille logique, raison chiffrée** : ~30 vignettes vivantes (`cacheBuffer: height * 2`), un facteur ≈ 2,6 multiplie le bitmap par ≈ 6,8, soit ≈ +22 Mo pour cette page — l'inverse de l'axe mémoire. Ce qui la lèverait : la mesure de `VmRSS` de la page sur l'appareil (base §7), puis un facteur borné plutôt que `devicePixelRatio` brut |

Règle de tenue : si un mécanisme quitte cette liste, la ligne est barrée avec
sa date ; si un nouveau mécanisme apparaît, il entre ici avec sa case
« uniformisable ? » **remplie**, pas vide.

### 10.2 Ce que la mesure a établi sur le stockage local (27 décembre)

`tools/debug/localstorage-capabilities-check.sh` (les deux images, même rapport).
Ce tableau est la référence pour tout code qui touche `QtQuick.LocalStorage` :
CI ne compile pas le QML, node ne peut pas ouvrir une base, et le harnais
QtTest ne couvre que l'aide XMLTV.

| Observation mesurée | Résultat | Ce qu'il en découle |
|---|---|---|
| `executeSql` d'un `INSERT` | `insertId` = « 1 » (**chaîne**), `rowsAffected` = 1 | le `id` d'une ligne insérée est un texte ; `parseInt` le rend exploitable |
| `SELECT last_insert_rowid()` **sans alias** | `result.insertId` porte le rowid ; `item(0)` a pour clé le nom de la fonction | la forme `parseInt(result.insertId)` **fonctionne sous Qt**, mais sur un comportement que la règle WebSQL ne promet pas (`insertId` = 0 pour une instruction qui n'insère pas) |
| `SELECT last_insert_rowid() AS id` | `item(0).id` = le rowid | **forme à écrire** : mesurée équivalente (8a/8b : `UPDATE` → 1 ligne touchée dans les deux cas), sans dépendance hors règle |
| `SELECT count(*) as nb` | `result.nb` = **undefined** ; la valeur est dans `rows.item(0).nb` | lire une colonne sur l'objet résultat donne `NaN` en silence ; corrigé dans `RssModel`/`TodoModel` |
| `UPDATE`/`DELETE` avec un mauvais identifiant (`0` ou `NaN`) | `rowsAffected` = 0, **aucune erreur** | une erreur d'identifiant est invisible : l'écran montre une suppression, la base garde la ligne |
| exception dans le corps d'une `transaction()` | remonte à l'appelant, la suite de la fonction ne s'exécute pas, **mais l'insertion déjà faite dans cette transaction survit** | **pas de retour arrière** : une transaction à plusieurs instructions (`PlaylistManager.savePlaylist`, `renamePlaylist`) peut laisser un état à moitié écrit (`KNOWN_ISSUES.md` §2.18) |
| écrire dans l'objet rendu par `ListModel.get(index)` | **la valeur change dans le modèle** (témoin `setProperty` comparé) | `data.done = done` et `data.rss_uri = ...` dans les modèles ne sont **pas** des écritures perdues — hypothèse que j'avais inscrite avant mesure, et qu'elle a réfutée |

Le point qui a coûté le plus cher n'est pas technique : deux des trois
hypothèses qui avaient motivé cette sonde sont tombées (le `save()` « cassé »,
l'écriture `get()` « perdue »). La règle de travail appliquée depuis : une ligne
de ce projet qui commence par « ce code ne peut pas marcher » doit avoir sa
mesure, ou ne pas être écrite.

## 11. Nouvelles pages envisageables, et leur faisabilité

La consigne est de ne proposer **que ce qui est réalisable**. Une page n'est
tenable que si les cinq conditions suivantes sont réunies ; chacune est
vérifiée dans le dépôt ou dans les deux images Clickable, pas supposée :

1. la **donnée** est accessible sur les deux cibles maintenues (20.04 et
   24.04-1.x) par un module présent ou un plugin existant ;
2. l'accès n'élargit **pas** la surface d'exécution de commandes ni le
   stockage de secrets (le lancement est déjà `unconfined` : ne pas étendre) ;
3. le rendu suit une **procédure existante** (`docs/ARCHITECTURE.md` : ajouter
   une page = `qml/pages/NamePage.qml` + `qml/pages/name/Settings.qml` +
   entrée de catalogue) ;
4. la page est **meilleure que le geste qu'elle remplace** (lancer
   l'application correspondante depuis la grille d'accueil) ;
5. sa donnée ne se périme pas d'une façon qui la rend trompeuse.

Classes : **A** = réalisable avec ce qui est déjà dans le dépôt ; **B** =
impose un nouveau plugin C++ (réalisable, mais c'est un engagement) ; **C** =
donnée non confirmée accessible → **non proposé**.

### 11.1 Proposées

**P1 — Page Téléphone** (favoris, derniers appels, derniers messages, recomposer)

- **Contenu** : favoris contacts en haut, deux listes (appels récents,
  conversations récentes), champ de recherche de contact, appui = composeur
  ou conversation.
- **Pourquoi celle-là** : c'est l'usage n°1 d'un téléphone, et **le lanceur
  possède déjà les quatre morceaux** sous forme de widgets d'accueil :
  `qml/widgets/FavoriteContact.qml`, `qml/widgets/Lastcall.qml`,
  `qml/widgets/Lastmessage.qml`, `qml/widgets/SearchContact.qml`. Une page =
  les disposer autrement, pas écrire un accès à la donnée.
- **Preuve de disponibilité** : modules `Lomiri.History 0.1`,
  `Lomiri.Contacts 0.1`, `QtContacts 5.0` importés et utilisés par ces
  widgets ; le plugin `Platform` expose déjà `hasHistoryModule`,
  `hasContactsModule`, `hasQtContactsModule` (`plugins/Platform/platform.h:62-64`)
  pour dégrader proprement si le service répond mal.
- **Composer / écrire** : le geste existe déjà tel quel dans les widgets
  (`SearchContact.qml:231` `tel:///`, `:243` `message:///`,
  `Lastcall.qml:288-289` `application:///dialer-app.desktop` et `tel:///`).
  **Correction de ce que j'avais écrit** : `UrlGuard.js` ne bloque pas ces
  schémas — son liste blanche ne s'applique qu'aux URL **non maîtrisées**
  (flux RSS, playlists, icônes personnalisées). Un numéro qui vient du modèle
  de contacts n'y transite pas. La page réutiliserait le geste existant, sans
  élargir la garde.
- **Classe : A.** Coût estimé : 1 page + 1 fichier de réglages, en
  réassemblant des composants existants.
- **Risques** : la disponibilité réelle du service D-Bus d'historique se
  vérifie sur l'appareil (`Platform.diagnostics()`) ; la page doit refuser de
  s'afficher vide sans explication si le module manque (état vide **avec
  cause**, tâche 3.5).

**P2 — Page Batterie et stockage** (niveau de batterie, espace libre, ce qui
occupe l'espace)

- **Contenu** : pourcentage et temps restant, espace libre/utilisé par
  partition, éventuellement chaleur.
- **Correction importante** : j'avais écarté cette page en la renvoyant à
  `Terminalaccess` (`df`/`upower`) et donc à une extension de la surface
  shell. **C'était faux** : le dépôt fait déjà du **QtDBus en lecture** dans
  `plugins/MySettings` (`accountsservice.cpp`, `desktopwallpaper.cpp`), et
  `Platform` lit déjà des capacités système. Une propriété DBus asynchrone
  sur `org.freedesktop.UPower` et `org.freedesktop.DBus.Properties` **n'ajoute
  ni commande shell, ni secret, ni permission** (l'app est `unconfined`).
- **Classe : B** — un ajout dans un plugin C++ existant (`Platform`), sur son
  modèle `Q_PROPERTY` + `NOTIFY`. Réalisable, mais c'est un engagement de
  maintenance : à décider, pas à faire d'office.
- **À vérifier avant de coder** : le nom exact du service et des propriétés
  sur **les deux** cibles (20.04 et 24.04 peuvent différer), dans le
  conteneur, puis sur l'appareil.

**P3 — Raccourcis système dans le tiroir du bas** (lanterne, muet, capture
d'écran, verrouillage)

- Ce ne sont pas des pages, mais c'est ce que les utilisateurs cherchent le
  plus dans un launcher, et le tiroir existe (`Main.qml:2567+`).
- **Classe : A** pour ce qui passe par le lancement d'application
  (`application:///…desktop`, mécanisme déjà utilisé par `AppHandler` et
  `Lastcall.qml:288`). **Classe B** pour la lanterne (DBus `org.lumirie`
  ou `org_ofono`, à confirmer) et **C** pour le muet si aucune API confirmée.
- À découper : livrer d'abord ce qui est prouvé, pas l'ensemble.

### 11.2 Écartées, et pourquoi (donc : non proposé)

| Idée | Raison de l'écart |
|---|---|
| **Notifications** (historique) | **classe C** : aucun module ni service vérifié sur les deux cibles ; `docs/UX_ROADMAP.md` §1.H exige un spike `qdbus` sur l'appareil avant toute conception. Proposer cette page aujourd'hui serait une promesse non tenue |
| **Messages** (fil de conversation complet) | **classe C** : aucun module Telepathy/messaging dans le dépôt ni dans l'inventaire vérifié. `Lastmessage.qml` lit un *historique de threads*, pas un fil complet, et écrire un message utilise déjà `message:///` |
| **Appareil photo** (page seule) | la grille d'applications lance l'app photo en un appui (`AppHandler`), et `Lomiri.Content` (présent, `Folders.qml:9`) permet déjà l'import d'une prise de vue. **Décision D3.3 du 27 décembre : la fonction rejoint la page « Outils »** (§11.4), elle n'est plus écartée |
| **Horloge / minuteur / chronomètre** | déjà couvert : page `Clock.qml` (avec réglages) et widget `Alarm.qml` |
| **Calculatrice** | déjà couvert : widget `Calculator.qml` (+ `CalculatorHelper`) |
| **Notes rapides** | déjà couvert : page `Notes.qml` + éditeur + synchro Nextcloud |
| **Podcasts** | classe A techniquement (le parsing de flux et `QtMultimedia 5.12` existent), **écartée sur le fond** : c'est un produit à part (abonnement, épisodes, reprise de lecture, stockage), hors du rôle d'un launcher, et non demandé par les utilisateurs de ce projet. À ressortir seulement sur demande |
| **Météo en page** | la donnée existe (widget `Weather.qml`, moteur `weatherKey`) mais une page **seule** n'apporte rien face au widget ; c'est dans la page « Aujourd'hui » (§11.3) qu'elle prend place, avec ses créneaux de 3 h |
| **Paiement, santé, réseaux sociaux** | hors sujet pour un launcher, et hors contraintes (secret, OAuth, exécution) |

### 11.3 Page « Aujourd'hui » — **acceptée le 27 décembre (D3.4)**

Agrège ce que le lanceur sait déjà, **sans aucun accès nouveau** : agenda du
jour (moteur `nextcloud-calendar` + `OrganizerModel`), météo, deux ou trois
derniers appels et messages, raccourcis d'applications favorites.

**Exigence ajoutée par le mainteneur : la météo par heure sur une journée.**
Ce que la donnée permet réellement, vérifié dans le code :

- `qml/widgets/Weather.qml` fait **déjà** deux requêtes : l'actuel
  (`/data/2.5/weather`, `:140`) et **le prévisionnel**
  (`/data/2.5/forecast`, `:397`), soit **un point toutes les 3 heures sur
  5 jours** ;
- le rôle `timefrom` (`:399`-`:402`) lit déjà l'heure de chaque créneau, et le
  delegate `nextWeather` (`:427`) filtre sur « 12:00 » et « pas aujourd'hui » :
  **la donnée horaire arrive donc déjà et est aujourd'hui exclue de
  l'affichage** ;
- réponse ~30 Ko de XML (mesuré sur l'exemple embarqué
  `weather/assets/demo-forecast.xml`, ~700 o par entrée), déjà téléchargée
  aujourd'hui, jamais stockée sur disque.

**Conséquence, à dire clairement** : « heure par heure » au sens strict
(24 points) **n'est pas possible avec la clé dont disposent les utilisateurs
actuels**. Il faudrait `/data/3.0/onecall`, endpoint distinct, souscription
séparée, **clé à faire ressaisir** — donc une régression pour tous les comptes
existants. La voie retenue (**option A**) est d'afficher les **8 créneaux de
3 h du jour courant** depuis le modèle déjà appelé : zéro régression, aucune
clé à ressaisir, aucune nouvelle voie réseau, 2‑3 fichiers.

**Deux pièges d'architecture, relevés dans le code :**

1. **ne pas enregistrer un second abonné à `weatherKey`** : le moteur ne
   réveille que **le dernier abonné** d'une clé
   (`qml/helpers/DataSync.qml:415`-`:417`, `subscriber()` renvoie
   `list[list.length - 1]`). Si la page « Aujourd'hui » s'abonne comme le
   widget, l'un des deux ne sera plus jamais rafraîchi. **Il faut une source
   unique partagée**, les autres vues écoutant le signal `synced`
   (`DataSync.qml:28`) — c'est déjà le rôle du signal, émis pour tous.
   ~~La même remarque vaut pour `calendarKey`, partagé entre les pages agenda
   et le widget `Event.qml`~~ ;
2. le **fuseau** des attributs `from` (UTC ou heure locale de la ville) n'est
   pas établi par le code : à observer sur l'appareil avant d'afficher une
   échelle horaire, sous peine d'un décalage visible de plusieurs heures.

**Corrigé le 29 décembre (lot M2).** La remarque barrée sur `calendarKey` était
trop large : le moteur ne réveille que le dernier abonné d'une clé, mais cela
ne casse une source que si son rafraîchissement n'écrit que dans le modèle du
dernier. `calendarKey` rafraîchit `NextcloudCalendarModel`, que toutes les vues
lisent (`docs/ARCHITECTURE.md` §8.1) : plusieurs abonnés y sont sans danger, et
les pages agenda et le widget vivaient déjà ainsi. La crainte d'un « profil
Aujourd'hui condamné à un agenda vide » sans page calendrier était elle aussi
inexacte : `qml/components/AgendaFeed.qml` (M2) configure le modèle, lit la
copie des événements (`qml/helpers/AgendaSnapshot.qml`) et s'inscrit pour toute
vue d'agenda, widget d'accueil éteint compris. Quant au fuseau (point 2), il est
mesuré : les `from` sont en **UTC sans `Z`** (design `page-aujourdhui` §7), la
page convertit au lieu de lire l'heure comme locale.

### 11.4 Page « Outils » — **acceptée le 27 décembre (D3.3)**

Le mainteneur a demandé une page d'outils regroupant **lampe, appareil photo,
scanner de QR codes et lecteur de codes‑barres**. Faisabilité par fonction,
vérifiée dans les deux images Clickable (`ubuntu-touch-24.04-1.x`, Qt 5.15.13 ;
`ubuntu-sdk-20.04`, Qt 5.12.8) :

| Fonction | Classe | Preuve | Ce qui bloque | Coût |
|---|---|---|---|---|
| Lampe de poche | **A** | type QML `QtMultimedia/Torch 5.0` avec `enabled` (`plugins.qmltypes` des deux images) | backend LED du device non prouvé | ~20 lignes |
| Appareil photo (lancer l'app système) | **A** | mécanisme `application:///…desktop` déjà utilisé (`qml/pages/Calendar.qml:199`) | nom exact du `.desktop` caméra, à lire sur l'appareil | 1 bouton |
| Appareil photo (intégré) | **A** (module ×2) | exports `Camera`, `CameraViewfinder`, `CameraCapture` ; le dépôt importe déjà `QtMultimedia` (`music/MusicPlayer.qml:4`) | pipeline caméra du device ; **cycle de vie** ; confidentialité | 2‑3 fichiers |
| Scanner QR | **B** | `libqzxing-dev` **3.3.0** dans les deux images, en‑têtes compris (`/usr/include/qzxing/QZXing.h`) | `libqzxing.so.3` présent sur l'appareil, ou à embarquer | 5‑8 fichiers |
| Codes‑barres | **B** | QZXing décode aussi les formats 1D | idem QR | marginal avec le QR |

**Écarté, écrit net** : `Lomiri.Camera` et `QtMultimediaWidgets` en QML
(absents des deux images) ; **zbar** (pas d'en‑têtes de développement sur
aucune cible) ; **zxing‑cpp** (absent de la cible 20.04) ; une lampe par
**DBus** (aucun fichier d'interface `FlashLight`/`torch` dans les deux images) ;
et toute **commande shell** pour la lampe — `Terminalaccess` est un unique
`QProcess` partagé et bloquant, sa liste blanche est une surface fermée
(`AGENTS.md`).

**Dépendance nouvelle, instructive** : QZXing 3.3.0 est **empaqueté par la pile
Debian/UBports** dans les deux images (`Maintainer: Debian Qt/KDE Maintainers`,
version `3.3.0+dfsg-…ubports…`), sous **Apache‑2.0** (avec deux fichiers en
BSD‑3 clauses), d'après `/usr/share/doc/libqzxing-dev/copyright`. Compatible
GPL‑3.0 pour une distribution. Il faudrait `libqzxing-dev` dans
`dependencies_target` de `clickable.yaml` (4 dépendances aujourd'hui).

**Le vrai risque de cette page n'est pas le décodage, c'est le cycle de vie.**
Le pager garde les pages **voisines vivantes** (`Main.qml:1850`,
`active: displayDistance <= 1 || keepAlive`) tandis que `visible` n'est vrai
que pour la page courante (`Main.qml:1870`). Une page caméra pilotée par le
seul `Loader` laisserait **un flux caméra ouvert hors écran** : plusieurs
dizaines de mégaoctets, du CPU, et — l'application étant `unconfined`, donc sans
invite système — une caméra active **sans signe visible pour l'utilisateur**.
Obligation pour cette page : `camera.active` (et tout viewfinder) piloté par
`visible` **et** par l'état applicatif, capture uniquement sur appui.

**Découpage retenu** : P1 (lampe + lancement de l'app caméra, classe A) d'abord,
après les deux contrôles sur l'appareil ; P2 (viewfinder intégré) seulement si
le test device du pipeline caméra est vert ; P3 (scanner QR/codes‑barres,
plugin C++ + tests QtTest) traité comme un chantier à part.

### 11.5 Ce que la batterie doit à l'appareil (rappel de D3.2)

Le **stockage** est acquis : `QStorageInfo` (QtCore seul) compile **et
s'exécute** dans les deux images, sans DBus ni permission ; à exposer dans
`Platform` (`~80 lignes`). La **batterie** n'a **aucune voie confirmée** sur
les deux cibles : aucun XML d'interface `UPower`, aucun paquet `upower`, aucun
module QML batterie dans les deux images, et le module `QOfono` n'existe qu'en
24.04 (et n'expose pas de batterie). Avant tout code : `ls
/sys/class/power_supply/` et `busctl tree org.freedesktop.UPower` sur un
appareil **24.04 et** un appareil **20.04**. La lecture directe de
`/sys/class/power_supply/*` est la voie la plus susceptible de survivre aux
deux frameworks. Enfin : **jamais d'appel DBus bloquant** — les précédents du
dépôt (`plugins/MySettings/accountsservice.cpp:80`, `:114`, `:136`) sont des
`call()` synchrones, exactement le défaut connu de `Terminalaccess` ; `Platform`
a une charte « aucun appel bloquant » (`platform.h:13`-`17`) à tenir avec
`asyncCall` + `QDBusPendingCallWatcher`.

**Relevé appareil 24.04 du 28 décembre (lecture seule, `adb shell`)**, en
attendant un appareil 20.04 :

- `/sys/class/power_supply/` contient `battery`, `bms`, `dc`, `main`,
  `pc_port`, `usb` ; `battery` expose lisiblement `type=Battery`,
  `status=Full`, `capacity=100`, `present=1`, `voltage_now`, `current_now`,
  `temp`, `health`, `technology`, et un fichier `uevent` ; `bms` expose
  `time_to_empty_avg=46` (minutes) et `time_to_full_avg=-1`. La lecture
  directe sysfs est donc confirmée sur 24.04, sans DBus ni permission ;
- `busctl --system list` montre `upowerd` (service `upower.service`, nom
  `:1.20`), et `busctl --system tree org.freedesktop.UPower` expose
  `/org/freedesktop/UPower/devices/DisplayDevice`, `battery_battery` et les
  `line_power_*` ; `busctl`, `qdbus` et `upower` sont présents ;
- reste à confirmer sur **20.04** avant de coder la page ; le stockage via
  `QStorageInfo` reste la partie acquise.

## 12. Ce que les revues ont contredit (corrections de documentation)

**Un dispositif empêche la dérive des citations de revenir** :
`sh tools/debug/doc-line-check.sh` contrôle que toute référence
`fichier:ligne` des documents du dépôt (`docs/`, `AGENTS.md`, `SECU.md`,
`README.md`) désigne une ligne qui existe, en résolvant les noms partiels par
suffixe puis par nom de fichier, et refuse une référence hors portée (sortie 1).
`--print` imprime `document -> fichier:ligne | contenu de la ligne` pour la
relecture humaine, seule capable de juger le **sens**. Les citations qu'il ne
vérifie plus sont listées avec leur **raison** dans
`tools/debug/doc-line-check.ignore` : uniquement des journaux de chantiers clos,
qui décrivent l'état du code du jour où ils ont été écrits. Premier passage le
27 décembre : 277 références testées, six lignes hors portée pour cinq citations
distinctes, toutes réelles (corrigées au commit `8764f79`) ; après correction,
270 testées, 0 hors portée, 5 exemptées. Le dispositif a été **prouvé capable
d'échouer** sur un fichier de contrôle hors dépôt. Ce qu'il ne voit pas : une
référence sans nom de fichier (un `:971` seul dans une table), et le sens.

**Une classe de dérive que le contrôle ne peut pas voir, et son dispositif.**
Le 27 décembre, en supprimant le tri du flux (`qml/pages/Rss.qml` : 15 lignes en
moins) et la propriété `mainFeedSortAsc` (`qml/Main.qml` : 2 lignes en moins),
`doc-line-check.sh` est **resté vert** alors que 36 citations de la documentation
venaient de devenir fausses : une ligne décalée de quinze existe toujours, elle
ne désigne simplement plus la même chose. `tools/debug/doc-line-drift.py` comble
ce trou : il compare la base (par défaut le commit précédent) à l'arbre de
travail, et repositionne chaque citation du fichier modifié par contenu, puis par
contexte quand le contenu est ambigu (`}`, ligne vide). Ce qu'il signale sans le
deviner : les citations dont le code a disparu (dix ce jour-là, réécrites à la
main) et celles qui restent ambiguës. Sa **limite est une question d'ordre** :
comme sa base est le commit précédent, le relancer après avoir corrigé décale une
seconde fois les mêmes citations — vérifié le 27 décembre, 22 d'entre elles
redemandées en mode rapport. D'où la règle écrite dans son en-tête : le lot qui
retire des lignes court jusqu'au commit **conjoint** du code et des documents.

Deux trous vus le jour même, tous deux écrits dans l'outil. **Les plages** (deux
numéros séparés par un tiret, par exemple 706 à 719 dans
`qml/pages/TvGuide.qml`) : la première version ne décalait que le premier numéro
et produisait une plage inversée (722 à 719) que `doc-line-check.sh` accepte
puisque les deux nombres existent — treize plages de la documentation étaient
fausses de cette façon, désormais traitées comme un bloc (prouvé sur un fichier
de contrôle : le bloc est repositionné d'un seul coup aux deux extrémités).
**La base elle-même peut être fausse** : le design du chantier clos
`rafraichissement-periodique` citait 226 à 247 dans `qml/pages/Rss.qml` pour sa
« minuterie maison », alors que ce bloc était devenu `updateFeed()` pendant ce
chantier — aucune comparaison base/arbre ne voit une erreur que les deux côtés
partagent. Ces deux citations portent maintenant la mention « numérotation du
jour de la conception ».

**Une explication réfutée par une sonde, le même jour.** Les lignes
`Feed URL: unknown URL` avaient été expliquées ainsi : le seul appelant du cache
transmet toujours `{"url": url.rss_uri}`, donc la branche ne peut se prendre que
sur une ligne de flux sans `rss_uri` en base. Le raisonnement était valable **si
le handler lisait l'argument émis** — il lisait `data`, un nom que le signal ne
déclare pas. `tools/debug/signal-param-probe-check.sh` a tranché dans les deux
images : aucune exception, `data` résout sur la liste `Item.data` héritée, sans
clé `url`, donc la ligne sortait pour **chaque** flux. Leçon écrite dans
`AGENTS.md` : dans un gestionnaire d'abonnement, on ne lit que les noms déclarés
par le signal ; et une explication qui commence par « l'appelant transmet
toujours X » doit d'abord vérifier que le destinataire lit X.


| Affirmation | État réel | Correction |
|---|---|---|
| `docs/ARCHITECTURE.md:512` : « les aperçus Kodi/TvHeadend en flux continu (3 s) » | **n'existe plus** : `Kodi.qml:128` dit « no probe on display », la connexion ne se fait qu'au tap (`openInstance()` → `refreshStatus()`) ; aucun minuteur de 3 s dans `Kodi.qml` ni `TvHeadend.qml` | corrigé dans `ARCHITECTURE.md` |
| `docs/KNOWN_ISSUES.md` item 15 : horloge pixelisée « sans mipmaps » | **déjà corrigé** : `qml/widgets/Clock.qml:49-50` pose `smooth: true` et `mipmap: true` | marqué corrigé |
| `docs/QT6.md:42-44` : l'ombrage `QtQuick.Controls` touche `Main.qml` | **29 fichiers** mixtes non aliasés | corrigé |
| `docs/QT6.md:36` : `QtGraphicalEffects` dans « 25 QML files » | **27** fichiers | corrigé |
| `docs/QT6.md` : « 5 fichiers » pour `XmlListModel` | **7** imports | corrigé |
| `AGENTS.md` : `qml-compile-check.sh` est « le seul dispositif qui voie un module QML manquant avant l'appareil » | **ne voit pas un import cassé dans un `pragma Singleton`** : la copie de `RssModel.qml` dont l'import pointe vers un fichier inexistant laisse `pages/rss/Settings.qml`, qui l'utilise, compiler sans une ligne d'erreur (mesuré 27 décembre) | limité par écrit ; `tools/debug/rss-model-guard-check.sh` couvre cette classe |
| `AGENTS.md` (version antérieure) : « 11 plugins C++ » | **10** plugins (`plugins/CMakeLists.txt` : 10 × `add_subdirectory`) | précision ajoutée |
| `AGENTS.md` : « le projet n'a aucun test automatisé » | **six** dispositifs existants (§9.3), dont aucun lancé par la CI (le job `verify` est écrit, jamais exécuté) | corrigé (tâche 1.5) puis complété le 27 décembre |

## 13. Décisions actées

Prises par le mainteneur le 27 décembre. Les options comparées (avantages,
inconvénients, coûts) sont dans `avancement-refacto-qualite.md`, entrée du
27 décembre.

| # | Décision | Effet dans ce chantier |
|---|---|---|
| D1 | Persistance : **option B, trois aires** (configuration / données / code), par tranches réversibles | lots 5bis.3 à 5bis.7 ; 5bis.9 (« tout SQLite ») reste écartée |
| D2 | Transport : **`NetworkHelper` comme primitive** (option A), **à condition de garder un cache** en surveillant la mémoire | tâche 3.8.a pliée ; cache durci (§13.1) |
| D3.1 | Page **Téléphone** : acceptée | lot 6bis.1, classe A |
| D3.2 | Page **Batterie et stockage** : acceptée | lot 6bis.2 — faisabilité au §11.4 |
| D3.3 | Les raccourcis du tiroir deviennent une **page « Outils »** : lampe, appareil photo, scanner QR, codes-barres | §11.4, lot 6bis.3 |
| D3.4 | Page **« Aujourd'hui »** : acceptée, **avec la météo par heure sur une journée** | §11.5, lot 6bis.5 |
| D4 | CI : accord explicite pour **étendre** `.github/workflows` (dérogation au gel de `AGENTS.md`) | lot 7.1 |
| D5 | Corriger `AGENTS.md` sur les secrets | fait, commit du 27 décembre |
| D6 | Moteur de rafraîchissement : **A puis B partiel** | lot 3 (quand rafraîchir) puis lots 4 et 5 (avec quel code) |
| D7 | T35 et T36 **validés sur l'appareil** par le mainteneur | chantier `rafraichissement-periodique` soldé sur ces deux points |
| D8 | Cibles : **rester compatible `ubuntu-sdk-20.04`** (Qt 5.12) | §13.3 ; la contrainte est tenue par un dispositif, plus par la seule documentation |
| D9 | Guide XMLTV : **un âge à lui, vingt-quatre heures**, et un rechargement manuel qui force | §14 (appliqué le 27 décembre) ; exception portée à la ligne XMLTV du §10.1 |
| D11 | Inventaire applicatif (3.8.c) : copie **hors du profil**, rafraîchissement **événementiel** (exception d'uniformisation actée), règle d'uid vide à rendre mécaniquement vraie, borne de copie à écrire sans chiffre inventé | §13.4 répondu le 28 décembre ; 3.8.c concevable, la mesure du bénéfice reste à faire |
| D10 | Tri du flux principal : **supprimé** (option B), plutôt que déclaré puis exposé | 5bis.10 close, `docs/KNOWN_ISSUES.md` §2.20 close, carte §8.5 ramenée à 84 propriétés (puis 75 avec 5bis.11 le 28 décembre) |

### 13.1 Ce que la décision D2 a donné (mémoire du cache)

La question posée (« le cache est‑il en RAM ou sur disque ? ») a une réponse
mesurée : **sur disque**. `qml/helpers/CachedHttpRequest.qml` stocke chaque
réponse dans un store **u1db** (`cached-requests-db`, sous la donnée de
l'application), une document par URL (`docId = Qt.md5(url)`), fenêtre déjà
alignée sur la période du moteur (`Main.qml:1105`). Ce qui vit en RAM n'existe
que le temps d'un affichage : le corps relu est `JSON.parse`, tenu par la page
qui l'affiche, puis libéré.

Trois conséquences, toutes corrigées :

- **le vrai danger mémoire n'est pas le stockage mais la relecture** :
  `retrieveFromCache()` lit le store et parse le corps **sur le thread GUI**.
  D'où un plafond de corps (`CachePolicy.MAX_STORED_BODY_BYTES`, 4 Mio) : au‑
  dessus la réponse est donnée à la page mais **pas stockée**, pour ne pas
  payer un parse de dizaines de mégaoctets à chaque affichage ;
- **la fenêtre était une propriété globale** : la page Flux la passait à 0
  pendant un rechargement manuel, ce qui désactivait le cache **de toutes les
  autres pages vivantes** et relançait un balayage du store. La fenêtre est
  devenue un argument par requête (`send(..., { bypassCache: true })`) ;
- **les décisions de fraîcheur n'étaient pas testables** : elles vivent
  désormais dans `qml/helpers/CachePolicy.js` (module pur, 19 tests Node).

Ce qui reste **non uniformisable à ce jour**, avec la raison : le
téléchargement de fichiers binaires (`NextcloudFolders.qml`,
`downloadNextFile`) garde son `XMLHttpRequest` — `NetworkHelper.sendRequest`
rend le corps en `QString` UTF‑8 (`plugins/NetworkHelper/networkhelper.cpp:113`)
et plafonne à 8 Mio : un binaire passerait corrompu ou refusé. Le lever
demande un mode binaire dans le plugin (C++, à proposer séparément).

### 13.2 Règle de travail retenue pour les lots délégués

Le mainteneur a demandé l'autonomie, avec délégation. La règle appliquée :

- un agent reçoit **une liste fermée de fichiers**, sans chevauchement avec un
  autre agent en parallèle ;
- **aucun agent ne touche Git ni Docker** : l'arbre de build est unique et
  partagé, et les validations (build, sonde QML, harnais) se font ici, une fois
  tous les lots réunis ;
- **la validation reste ici** : un rapport d'agent n'est pas une preuve. Deux
  défauts trouvés sur le terrain : la correction d'en‑tête d'authentification
  était passée sans son nom de champ (`"Basic …"` sans `Authorization:`), donc
  silencieusement jetée par le parseur du plugin ; et le garde d'anti‑doublon
  proposé sur les pages TV aurait laissé une course du moteur sans réponse.
  Les deux sont corrigés ici, avec test de non‑régression pour le premier.

### 13.3 Décision D8 : rester compatible `ubuntu-sdk-20.04`

Question posée le 27 décembre : pourquoi deux versions de Qt, une seule
n'est-elle pas possible ? Ce que le dépôt répond, vérifié en source :

- `clickable.yaml` ne fixe **aucun** framework ; `manifest.json.in` déclare
  `"framework": "@CLICK_FRAMEWORK@"`, **un seul** par paquet ;
- l'application **n'embarque pas Qt** : elle prend celui de l'Ubuntu Touch
  installé sur l'appareil. `qmake -query QT_VERSION` dans les deux images de la
  chaîne : **5.12.8** sur `ubuntu-sdk-20.04`, **5.15.13** sur
  `ubuntu-touch-24.04-1.x`.

« Deux Qt » veut donc dire deux populations d'appareils, pas une dépendance à
deux têtes. **D8 : on reste compatible 20.04.** Ce que cette décision
immobilise a été compté le 27 décembre plutôt que supposé :

| Ce que le socle 5.12 interdit | Usage réel dans le dépôt |
|---|---|
| handlers inline `function onX()` dans `Connections` | **2**, dans `qml/Main.qml` (la rangée d'icônes qui suit un doigt sur le pager) — **corrigés le 27 décembre** : la fonction se compilait et ne se connectait jamais, sur cette cible seule |
| `ListView.itemAtIndex()` (Qt ≥ 5.13) | **0** usage — deux commentaires expliquent comment s'en passer |
| `required property` (Qt ≥ 5.15) | **0** |
| plafond réel des imports en usage | `QtQuick 2.12`, `QtQuick.Window 2.10`, `QtMultimedia 5.12`, `Lomiri.Components 1.3` |

Autrement dit : écrire pour 5.12 n'impose **aucune réécriture**, cela interdit
des API récentes. Coût machine mesuré de la double cible : build 16-19 s (sur
arbre incrémental), sonde QML 5 s, QtTest 6 s par cible. Le coût vraiment payé
est humain — ne pas prendre ce qui est plus récent, et double validation sur
appareil.

**Ce qui la lèvera**, sans qu'il faille l'arracher : la convergence est écrite
côté système, 20.04 est Qt 5 et ne passera pas à Qt 6. Trois données manquent
pour rouvrir le débat, aucune n'est dans le dépôt : base installée par
framework, ports restés sans 24.04, et le compteur du tableau ci-dessus.

Le piège qui a fait écrire un dispositif et non une phrase : la forme inline
**ne produit aucun message** sous 5.12 (mesuré — c'est le seul défaut du
chantier qui soit invisible partout sauf sur l'appareil concerné).
`tools/debug/connections-syntax-check.sh` tient donc la règle, sans Docker ni
arbre de build, et en première étape du job CI `verify`. Le prix assumé est
l'avertissement de dépréciation que la forme classique reçoit sur 24.04 ; sa
sortie est écrite dans `docs/QT6.md` (43 handlers dans 25 fichiers à reprendre
au port Qt 6).


### 13.4 Inventaire applicatif (3.8.c) : quatre questions avant le code

La tâche est cadrée (§10.1, ligne `AppHandler.reload`) : piloter l'inventaire par
le moteur et en persister une copie, comme l'agenda et les dossiers. La cartographie
du chemin a été faite le 27 décembre (lecture seule, lignes vérifiées). Elle laisse
quatre décisions qui ne sont pas techniques mais d'architecture, donc au
mainteneur. Chacune porte une recommandation et la condition qui la rendrait
caduque.

**Q1 — Où va la copie.** Recommandation : **hors du fichier de profil**, dans
l'aire « données ». **La condition de basculement écrite ci-dessous est atteinte
depuis le 29 décembre** : la tâche 5bis.3 est faite, et son conteneur existe —
`launchermodular.snapshotStore` (qml/helpers/SnapshotStore.qml, §8.6). La copie
d'inventaire y entre donc sous une clé à elle, avec le plafond déjà écrit du
cache HTTP, et la question ne se pose plus : il ne faut **ni** un fichier JSON
(§8.6 : aucune lecture de fichier texte n'est possible au QML embarqué), **ni**
le fichier de profil. Les deux modèles cités (agenda, dossiers) restent un
précédent pour **la forme** (copie horodatée, fingerprint, borne).

**Q2 — Ce que la copie contient et jusque où.** Recommandation : **une ligne par
application, champs d'affichage seulement** (`name`, `icon`, `action`,
`libertine`, `container`), ni la carte complète ni les localisations que
`AppInfo` garde sous `clé[]` — la copie ne sert qu'à rendre la grille avant le
scan, pas à refaire un `.desktop`. Une borne écrite, comme les dossiers
(400 entrées) : l'inventaire est proportionnel aux applications installées et
**aucun chiffre n'est mesuré** — l'estimable (« quelques centaines de lignes »)
ne remplace pas la mesure. Deux nombres manquent, tous deux appareil : le nombre
de `.desktop` réellement vus sur l'appareil de référence, et le `VmRSS` du lot 2
(protocole §7.1). Sans eux, ni le bénéfice attendu ni la borne ne sont chiffrés,
et §4.2 reste ce qu'il dit : « constaté, non mesuré ».

**Q3 — Ce qui déclenche le rafraîchissement d'une source locale.** Recommandation :
**copie lue au démarrage, balayage gardé sur ses déclencheurs existants** —
création de la page (une fois par session, Home restant en vie, `Main.qml:1820-1847`),
tire-vers (`Home.qml:336`), minuteur de après-désinstallation (`Home.qml:68-72`),
et le bouton Rechargement via `now()` pour que l'état affiché (`activity`) soit
partagé avec les autres sources. En revanche **la période globale
`dataRefreshMinutes` ne doit pas balayer le disque** : rien ne change sur le
disque tout seul, et un scan récurrent toutes les N minutes serait un coût ajouté
sans donnée nouvelle. C'est une **exception écrite à l'uniformisation**, avec sa
justification (source locale, invalidation événementielle) et sa condition de
levée : le jour où l'inventaire vient d'un service distant ou d'un index partagé
entre appareils, la période redevient le bon levier. La consigne du mainteneur
(§10.1 : « toute non-uniformisation doit être justifiée ») est respectée par
cette mention, pas par le silence.

**Q4 — La clé, et la question de l'uid vide qui lui est liée.** L'inventaire est
unique par appareil : pas d'uid, donc une clé plate du type `apps`. La tâche
portait aussi la question laissée ouverte en 10.3, **codée le 28 décembre** après
accord du mainteneur (réponse Q4 plus bas). L'énoncé d'avant, qui est ce que les
mesures de décembre avaient établi : les trois fabricants du moteur acceptaient
un uid vide et fabriquaient alors `"tvheadend:"`, `"tvguide:"`,
`"nextcloud-folders:"` — une clé plate partagée — pendant que le commentaire du
bloc `subscribers` affirmait que ces clés « portent l'uid de la page ». Trois
pages se gardaient d'enregistrer sans uid
(`qml/pages/NextcloudFolders.qml:171`, `qml/pages/TvGuide.qml:709`,
`qml/pages/TvHeadend.qml:491`), mais la clé plate restait constructible : le
bouton Rechargement lisait `syncKey` sans condition et `now()` perdait alors la
demande avec un simple log `DEBUG_MODE`.

**Ce que la correction fait, et où.** Les fabricants rendent une chaîne vide
quand l'uid est vide (`qml/helpers/DataSync.qml:53-63`), ce qui rend le contrat
mécaniquement vrai au lieu de simplement écrit (`qml/helpers/DataSync.qml:90-92`) ;
`register()` refuse une clé vide **en le disant** (`qml/helpers/DataSync.qml:142-150`),
de même que `now()` (`qml/helpers/DataSync.qml:235-244`), et `unregister()` ne
démonte rien pour une clé que personne n'a tenue (`qml/helpers/DataSync.qml:189-194`).
Le refus est un `console.warn` hors `DEBUG_MODE` : un refus muet ferait perdre une
demande de l'utilisateur.

**Et les trois boutons.** Le garde-fou qui compte n'est pas dans le moteur mais
dans les pages : un Rechargement pressé sans clé ne doit pas *perdre* la demande.
Les actions d'en-tête des trois pages sont donc `enabled` seulement si la page
tient sa clé (`qml/pages/TvHeadend.qml:42`, `qml/pages/TvGuide.qml:45`,
`qml/pages/NextcloudFolders.qml:44-48`) — une action grisée se voit, une pression
inopérante se lit « bouton mort » (leçon du 27 décembre sur la page d'actualités).
Celle des dossiers passait déjà par `requestListing()`, dont le test est devenu
`syncKey.length === 0` (`qml/pages/NextcloudFolders.qml:147-162`) : comparer la
clé à `subscribedKey` ne voyait plus rien, les deux étant vides sans uid.

**Le défaut que la sonde a trouvé avant l'appareil.** `activity("")` répondait
`forced` : entre deux passes, `engine.running` vaut `""`, donc `"" === ""` faisait
de n'importe quelle page sans clé une page en cours de resynchronisation forcée.
Avant cette correction, aucune page ne manipulait de clé vide — le chemin était
mort ; après, il devient le chemin normal d'une page dont l'uid n'est pas arrivé,
et `qml/pages/NextcloudFolders.qml:732` lit `activity(syncKey)` sans condition. Au
bout : une barre de chargement éternelle sur une page non configurée. `activity()`
rend donc `none` pour une clé vide (`qml/helpers/DataSync.qml:311-320`). Consigné
ici parce que c'est une régression qu'aucune relecture n'aurait vue et qu'une
sonde, si.

**Vérifié** : `tools/debug/datasync-key-check.sh` charge le `DataSync.qml` livré
par le build dans les deux images maintenues, sur deux cibles (le fichier tel que
livré, et le même avec `DEBUG_MODE` remplacé par `false` pour que le chemin d'une
souscription **valide** aille au bout) ; 17 attentes sur les deux cibles, 6 de
plus sur la cible mutante, dont « le drapeau forced est passé » et « la réponse
est horodatée ». Monté capable de tomber sur deux copies : fabricant de clé plate
restauré (`cle-guide-vide:'tvguide:'`, sortie 1) et garde d'activité retirée
(`activite-vide:forced`, sortie 1).
**Réponses du mainteneur (28 décembre), normatives.** Q1 : **hors du profil**.
Q2 : l'appareil est disponible → la mesure a été faite le 28 décembre
(79 `.desktop`, 214 336 octets, §8.1), donc la copie est dimensionnée sur un
chiffre et non sur une estimation ; le `VmRSS` du lot 2 reste à établir
correctement (§7.3). Q3 : **accord sur l'exception** — la période globale ne
balaye pas le disque. Q4 : **accord sur la règle mécanique** (fabricants rendant
une chaîne vide, `register`/`now` refusant une clé vide avec un log
non `DEBUG_MODE`, pages n'exposant un `syncKey` que si l'uid existe) ; ce point
est indépendant de la copie et traite en passant l'observation consignée du
passage périodique sous `tvheadend:`.

Une conséquence de la mesure de Q2, à ne pas contourner : 79 entrées à ~2,7 kB,
ça fait un parsing de l'ordre de 210 kB. Le bénéfice attendu de 3.8.c
(« accueil utilisable sans balayage à chaque création de page ») n'est donc
**pas** de la même nature que pour l'agenda ou les dossiers, où l'alternative est
un aller-retour réseau. La durée réelle du balayage sur l'appareil n'est pas
mesurée (elle suppose de relancer l'application avec le journal, action sur
l'appareil) ; tant qu'elle manque, le coût « M » de la tâche n'est pas confronté à
son gain, et c'est écrit ici plutôt que laissé à une hypothèse favorable.

**Ce qui est déjà établi, et ne demande donc pas de décision.** Un seul balayage
synchrone à la construction du plugin (`apphandler.cpp:39-43, 57-68`), et à chaque
`reload()` tout est libéré et rescanné (`:426-435`) — il n'existe aucun cache
côté C++. Cinq appels de filtre ou de tri émettent `appinfoChanged` à la création
de la grille (`Home.qml:938-953`), chacun relançant un parcours complet QML
(`Home.qml:204-207`) ; chaque icône personnalisée ajoute une émission
(`Home.qml:931` → `apphandler.cpp:390-398`). Le changement de page et le retour
du premier plan ne déclenchent rien (aucun hook dans `Home.qml`, vérifié). Enfin
le cache HTTP `u1db` n'a ici **aucun** rôle : ni l'agenda ni les dossiers ne
l'utilisent, il n'y a qu'un seul consommateur (`qml/pages/Rss.qml`).

## 14. Empreinte disque du cache XMLTV (3.8.d), et la question D9

Modèle établi **en code**, non mesuré sur appareil : `plugins/XmltvHelper/xmltvhelper.cpp`.

| Fichier | Clé | Ce qui le borne | Taille |
|---|---|---|---|
| guide décompressé | `xmltv/<sha1(sourceUrl)>.xml` (`:99`) | le nombre d'URL **vues**, jamais purgé | « hundreds of megabytes » pour un flux national, dit l'en-tête du plugin (`xmltvhelper.h:16`) |
| copie filtrée par fenêtre | `xmltv/<sha1(url\|début\|fin)>.xml` (`:270`) | le pas réel de la page : `resetWindow()` arrête à l'heure (`TvGuide.qml:169`) et `shiftWindow()` décale d'heures entières → ≈ `24 / heures-par-fenêtre` par jour et par URL ; **jamais supprimées non plus** | petite devant le guide |
| icônes de chaîne | `xmltv-icons/<sha1(remoteUrl)>.<suffix>` (`:107`) | le nombre d'icônes rencontrées | quelques kilo-octets chacune |

**L'application ne supprime jamais rien.** Les seuls `remove()` du fichier
portent sur `m_iconPending`, un `QSet` mémoire (`xmltvhelper.cpp:353`, `:402`), et
l'interface publique (`xmltvhelper.h`) n'expose aucune épuration : changer l'URL
du guide dans les réglages ne retire pas l'ancien fichier. Premier poste du défaut : un utilisateur qui change de source
laisse derrière lui un fichier de plusieurs centaines de mégaoctets, pour
toujours.

**Une limite à ne pas masquer, et qui change l'urgence plus que le défaut** :
`cacheDir()` est un `QStandardPaths::CacheLocation` (`xmltvhelper.cpp:91`) — un
répertoire de *cache* au sens de Qt, pas les données de l'application : un système
peut le purger sous pression de stockage. **Je n'ai pas vérifié qu'Ubuntu Touch le
fait pour un paquet click**, et c'est une des raisons pour lesquelles la mesure
`du -sh` sur l'appareil est demandée plutôt qu'une taille affirmée ici. Le défaut
reste établi du côté de l'application, qui ne retire rien elle-même ; son
aggravation réelle dépend de ce point.

### Pourquoi 3.8.d n'est pas codée séance tenante

La forme correcte est pourtant nette : `pruneCaches(keepSourceUrls, maxAgeSeconds)`
supprime dans `xmltv/` ce qui n'est pas dans la liste et ce qui est plus vieux que
la borne. Deux obstacles matériels, pas de conception :

1. **la liste « à garder » ne peut pas être complète avec les noms actuels** : les
   copies filtrées sont nommées d'après un `sha1(url|début|fin)`, on ne sait donc
   pas à quelle URL elles appartiennent. Épurer en gardant l'URL active supprimerait ses propres
   fenêtres — reconstruites à la demande (1-2 s de relecture du gros fichier, hors
   thread GUI : payant, pas cassant). Le rangement correct est un **sous-répertoire
   par URL** : `xmltv/<sha1(url)>/guide.xml` et `…/fenetre-<début>-<fin>.xml`, où
   l'appartenance est lisible par le chemin ;
2. **ce rangement déplace les caches existants**. Sans migration, le premier
   lancement suivant retélécharge le guide — des centaines de mégaoctets, sur
   données mobiles pour certains. La migration est un `rename()`, donc courte, mais
   elle ne se valide pas sans un vrai cache sur un vrai appareil : c'est le blocage
   de la tâche, pas sa conception.

Ajouté au passage qui passe sur l'appareil (avec la base `VmRSS` du lot 2) :
`du -sh` du répertoire de cache, qui dira l'urgence réelle. Forme retenue dès
maintenant : sous-répertoire par URL + épuration avec liste de garde + `rename()`
de migration, tests dans le harnais QtTest existant (`tests/run.sh`).

### D9 — tranché le 27 décembre : le guide a un âge à lui, vingt-quatre heures

**Décision du mainteneur** : « âge maximum du guide XMLTV : 24 h (ou lors du
rechargement manuel) ». Elle est appliquée par `guideMaxAgeSeconds` de
`qml/pages/TvGuide.qml`, lu là où l'âge était calculé (`var maxAge`).

Le contexte reste vrai et c'est la raison écrite. Depuis `548a286` (chantier
`rafraichissement-periodique`), l'âge maximum du guide suivait
`dataSync.periodMs` — une heure par défaut. C'était uniformiser, ce que la règle
du projet demande. Mais la taille est ici l'inverse des autres sources :

- passe horaire = jusqu'à **24 téléchargements complets par jour** pour une page
  de guide restée à l'écran ou voisine de l'écran (le pager garde les pages
  adjacentes vivantes — constaté pour les minuteurs des deux guides) ;
- chaque passe écrit le guide **décompressé** sur le flash : plusieurs centaines
  de mégaoctets, donc plusieurs gigaoctets écrits par jour pour une seule page ;
- le contenu d'une grille TV ne bouge pas à l'heure : les grilles sont publiées à
  l'avance, les changements de dernière minute restent l'exception.

Avant `548a286`, l'âge était de six heures — quatre passes par jour. La valeur
retenue se distingue de la recommandation (un plancher à six heures, donc
`max(periodMs, 6 h)`) sur deux points, tous deux à l'avantage du flash : elle ne
dépend plus du tout du réglage global, donc un utilisateur qui règle la période
sur « 15 minutes » ne déclenche plus 96 téléchargements du guide par jour ; et le
réglage « jamais » (`periodMs = 0`) continue de vouloir dire jamais.

Ce que la décision **ne change pas**, et qui tient lieu de garde-fou :

- le moteur décide toujours **quand** la page est réveillée (`syncKey` et
  `register` ne bougent pas) — l'alignement sur l'axe « quand » est conservé ;
- un passage **forcé** télécharge sans regarder l'âge : le bouton « Reload » et le
  tirage-pour-rafraîchir passent par `dataSync.now()`, donc `tvGuide.forced` est
  vrai avant que `loadXmltv()` ne compare quoi que ce soit ;
- sans fichier en cache, la page télécharge quelle que soit la période : un guide
  vide ne se justifie pas par une question d'âge.

L'exception est écrite à la ligne XMLTV du §10.1 avec **la condition qui la
lèverait** : des guides visés à la fois petits et publiés dans l'heure. La mesure
qui manque toujours (3.8.d, `du -sh` du cache sur l'appareil) dirait si vingt-quatre
heures est généreux ou nécessaire.
