# Tâches — Rafraîchissement périodique

Règles : une tâche = une modification + sa validation. Une tâche cochée n'est
plus réécrite ; un correctif ultérieur devient une nouvelle tâche datée.
Validation **desktop** ≠ validation **appareil**.

Légende de validation : `lint` = `qmllint` sur les fichiers touchés ;
`bureau` = lancé par `clickable desktop` et observé à l'écran ;
`appareil` = installé et observé sur le N10 (les synchros réelles ne se prouvent
que là, avec un vrai compte).

## 1. Moteur

- [x] **T1 — Créer `qml/helpers/DataSync.qml`** : `QtObject` avec les cartes
  `abonnes` (clé → liste `{proprietaire, rafraichir}`) et `etat` (clé →
  `{tentative, reussite, erreur}`), les fonctions `register` / `unregister` /
  `done` / `now` / `fresh` / `age` / `error`, le signal `synced`, une minuterie
  qui ne traite **qu'une** clé par tour (`occupé`) et reprogramme son
  `interval`, et une minuterie de garde de 40 s.
  Copier les cartes à chaque modification (`AGENTS.md` règle 4).
  Validation : `lint` ; relecture du chemin complet (une clé inscrite, une sans
  abonné, un handler qui ne rappelle pas `done`, une clé sans réussite en mode
  « Jamais »).
  Écart d'exécution : **lint** fait ; relecture du chemin complet faite (clé sans abonné, handler qui ne rappelle pas `done` → minuterie de garde, clé jamais tentée en mode « Jamais »). **Aucun lancement fait avec le moteur** à cette date.

- [x] **T2 — Brancher le moteur dans `Main.qml`** : déclarer
  `property int dataRefreshMinutes: 60` dans le bloc `Settings` (règle
  projet 1), instancier le moteur, l'exposer sous `launchermodular.dataSync`.
  Validation : `lint` ; au lancement desktop, le moteur existe et ne lance rien
  (aucune clé inscrite).
  Écart d'exécution : **lint** fait ; non observé sur un lancement.

## 2. Réglage

- [x] **T3 — Ajouter la période dans `qml/pages/home/Settings.qml`** : section
  « Données à distance », `ListItemHeader.ItemSelector` (15 min, 30 min, 1 h,
  3 h, 6 h, Jamais), restauration de la valeur enregistrée au
  `Component.onCompleted` comme `rss/Settings.qml:129-133`, texte qui dit ce qui
  va se passer, plus l'état « dernière mise à jour / échec » par source lu par
  fonction. Toutes les chaînes via `i18n.tr`.
  Validation : `lint` ; `bureau` — ouvrir la page de réglages de la page
  d'accueil, changer la valeur, relancer l'application et vérifier que la valeur
  est retrouvée dans le fichier de configuration.
  Écart d'exécution : **lint** fait ; la valeur retrouvée après relance n'est pas encore vérifiée au bureau.

- [x] **T4 — Retirer le réglage redondant des flux** : supprimer le bloc
  « Actualiser automatiquement » + période de `qml/pages/rss/Settings.qml`, et
  dans `qml/Main.qml` les propriétés `rssAutoRefresh` et `rssRefreshMinutes`.
  Validation : `lint` ; `bureau` — la page de réglages des flux s'ouvre sans
  erreur et sans trou dans la mise en page ; `grep` ne trouve plus aucune
  lecture des deux propriétés supprimées.
  Écart d'exécution : **lint** fait ; `grep` sur `qml/` ne trouve plus `rssAutoRefresh` ni `rssRefreshMinutes` (il en reste dans `build/`, copie générée ignorée). Non vérifié à l'écran.

## 3. Branchements (une tâche par source)

- [x] **T5 — Agenda Nextcloud** (`qml/pages/NextcloudCalendar.qml`) : inscrire
  la clé `nextcloud-calendar` au `Component.onCompleted` avec l'horodatage du
  cache (`NextcloudCalendarModel.lastSync`), la désinscrire à la destruction ;
  `onVisibleChanged` ne fait plus que relire les comptes et afficher ; le bouton
  de rechargement et les gestes qui modifient un événement (création,
  modification, suppression) appellent `now`. Le handler rappelle `done` sur ses
  sorties succès **et** erreur.
  Validation : `lint` ; `bureau` — aller cinq fois sur la page sans requête
  après la première (le compteur de requêtes se lit dans le journal de
  `NetworkHelper` temporaire, retiré après) ; `appareil` — avec un vrai compte.
  Écart d'exécution : **lint** fait ; branché par `refreshWith()` sur le modèle et horodatage `cachedAt` (voir journal), l'inspection `syncing` de la page ayant été jugée fragile à deux abonnés. Compteur de requêtes non encore observé.

- [x] **T6 — Widget Événement** (`qml/widgets/Event.qml`) : la synchro qu'il
  déclenche à sa création passe par la même clé ; il écoute `synced` pour se
  reconstruire.
  Validation : `lint` ; `bureau` — le widget s'affiche et se met à jour après un
  `now` déclenché depuis la page d'agenda.
  Écart d'exécution : **lint** fait ; le widget s'inscrit à la clé partagée au lieu d'écouter `synced`, la fin étant connue du modèle. Non vérifié à l'écran.

- [x] **T7 — Flux d'actualités** (`qml/pages/Rss.qml`) : supprimer
  `autoRefreshTimer`, `scheduleAutoRefresh()` et l'appel de `updateFeed()` dans
  `onVisibleChanged` ; inscrire `rss` ; aligner `cachingTimeMiliSec` du
  `CachedHttpRequest` sur la période globale ; le bouton de rechargement et le
  tirevers le bas forcent (`now`, fenêtre de cache à 0 le temps de l'appel) ; le
  signal existant `rssFeedChanged` (ajout ou suppression d'un flux) continue de
  déclencher une synchro immédiate.
  Validation : `lint` ; `bureau` — les articles s'affichent, un aller-retour sur
  la page ne relance pas le téléchargement, le bouton recharge ; `appareil`.
  Écart d'exécution : **lint** fait ; compteur de lot (`pendingFeeds`, décrementé aussi sur `requestError`) et drapeau `forced` ajoutés (voir journal). Articles, aller-retour et bouton non encore vérifiés.

- [x] **T8 — Dossiers Nextcloud** (`qml/pages/NextcloudFolders.qml`) : inscrire
  `nextcloud-folders:<href>` ; `onVisibleChanged` n'envoie plus de PROPFIND ;
  `openFolder` et `goBack` restent immédiats (navigation, pas une synchro
  planifiée) ; bouton de rechargement force.
  Validation : `lint` ; `bureau` — la page affiche le dossier, revenir dessus ne
  relance pas de PROPFIND ; `appareil`.
  Écart d'exécution : **lint** fait ; `fetchFolder(path, finir)` accepte une réponse optionnelle, la navigation reste immédiate. Non testé : le profil de test n'a pas de serveur Nextcloud.

- [x] **T9 — Météo** (`qml/widgets/Weather.qml`) : supprimer la minuterie de
  20 minutes ; inscrire `weather` ; garder le rechargement au premier
  affichage (première fois = toujours due) et celui du clic sur le widget ; la
  page d'accueil qui recharge déjà la météo le fait par `now`.
  Validation : `lint` ; `bureau` — la météo s'affiche, un clic dessus recharge.
  Écart d'exécution : **lint** fait ; les deux `XmlListModel` sont comptés et la minuterie de 20 min est supprimée ; l'inscription se fait avec l'horodatage « maintenant » (le widget charge déjà seul). Non vérifié à l'écran.

- [x] **T10 — Guide TV** (`qml/pages/TvGuide.qml`) : inscrire
  `tvguide:<href>` ; remplacer la fenêtre de 6 heures en dur par la période
  globale ; la playlist M3U, re-téléchargée à chaque ouverture aujourd'hui, suit
  la même échéance ; bouton de rechargement force.
  Validation : `lint` ; **non testable ici** faute de flux XMLTV : le branchement
  est relu à la main et la tâche reste à valider sur un flux réel.
  Écart d'exécution : **lint** fait ; la fenêtre de 6 h codée suit la période globale, et la playlist M3U est re-demandée à chaque passage du moteur par construction. Toujours **non testable ici** faute de flux XMLTV : relecture manuelle seulement.

- [x] **T11 — TvHeadend** (`qml/pages/TvHeadend.qml`) : inscrire
  `tvheadend:<url>` ; `load()` au chargement de la page passe par le moteur ;
  bouton de rechargement et enregistrement d'un programme forcent.
  Validation : `lint` ; **non testable ici** faute de serveur : relecture
  manuelle, validation à faire sur un réseau TvHeadend réel.
  Écart d'exécution : **lint** fait ; bouton de rechargement par `now`, `load()` du démarrage inchangé ; les mutations (programmer, supprimer) gardent un rechargement local immédiat (voir journal). Toujours **non testable ici** faute de serveur TvHeadend.

## 4. Documentation

- [x] **T12 — `docs/ARCHITECTURE.md`** : décrire le moteur (rôle, clés, cycle de
  vie des abonnés, ce qu'il ne fait pas) et corriger la description de la
  persistance là où les durées codées disparaissent.
  Validation : relecture croisée avec le code.
  Fait dans `docs/ARCHITECTURE.md` §8.1 (rôle, clés, cycle de vie, ce que le moteur ne fait pas).

- [x] **T13 — `docs/KNOWN_ISSUES.md`** : consigner ce qui reste vrai après la
  fonctionnalité — le traitement des réponses sur le fil graphique quand
  l'échéance arrive, les aperçus Kodi/TvHeadend en flux continu, le worker
  `FeedsUpdateWorker.js` orphelin, l'absence de cache durable pour les dossiers
  Nextcloud, les flux et le guide TV.
  Validation : relecture.
  Fait : `docs/KNOWN_ISSUES.md` item 16 (couts qui restent, absence de cache durable, fenêtre de nettoyage du cache sur « Jamais », aperçus en flux, `FeedsUpdateWorker.js` orphelin).

- [x] **T14 — `docs/UI_VALIDATION.md`** : ajouter les contrôles de cette
  fonctionnalité à la checklist (aller-retour sur une page = zéro requête,
  bouton manuel toujours efficace, message d'échec, valeur « Jamais »).
  Validation : la checklist est suivie à la T15.
  Fait : `docs/UI_VALIDATION.md` §3, sous-liste « Données à distance ». **Les contrôles ne sont pas encore cochés** : la passe d'exécution est la T15.

## 5. Validation d'ensemble

- [ ] **T15 — Passe complète sur le N10**, avec un compte Nextcloud réel, en
  suivant les huit points de `specifications-…md` §5. Noter ce qui n'a pas pu
  l'être et pourquoi.
  Validation : compte rendu dans `avancement-…md`, avec la distinction
  « compile / testé sur bureau / testé sur appareil ».

- [x] **T16 — Vérifier qu'aucune trace de mesure ne reste** dans le code
  (aucune `console.log` ajoutée pour l'occasion, aucun temporisation de test).
  Validation : `grep` sur les fichiers modifiés.
  `grep` sur le diff des quatorze fichiers `qml/` : aucune `console.log` ni temporisation ajoutée. `qml/helpers/DataSync.qml` (fichier neuf) relu : aucune trace.

## 6. Défauts signalés sur l'appareil pendant la passe T15 (26 décembre)

Cinq défauts remontés par le mainteneur sur le N10, chacun avec sa tâche. Aucun
n'est considéré corrigé avant d'être vérifié sur l'appareil.

- [x] **T17 — Page Flux vide après un tour des pages.** Cause : l'état « déjà
  récupéré » vivait dans le moteur, qui survit aux pages. Corrigé dans
  `qml/helpers/DataSync.qml` (`unregister` supprime l'état de la clé, `done`
  n'enregistre plus une réponse sans abonné) ; le réinscrit décide avec le
  `stamp` qu'il apporte.
  Validation : refaire le tour des pages sur l'appareil (T15).
- [x] **T18 — Page Nextcloud files sans chargement.** Cause : clé assise sur le
  compte lu dans la page, alors que `pageUid` est injecté après
  `Component.onCompleted`. Corrigé : clé `foldersKey(uid)` construite par le
  moteur, réinscription à l'arrivée de l'uid, `now()` à l'enregistrement des
  réglages de page. Même correction pour `TvGuide` et `TvHeadend`.
  Validation : ajouter/valider une configuration sur l'appareil (T15).
- [x] **T19 — `Weather.qml:268 Unable to assign [undefined] to QString`.**
  Défaut ancien rendu visible par le rafraîchissement : bloc `<wind>` absent
  quand l'air est calme, paliers avec trous. Corrigé par un test d'entrée et une
  valeur de repli.
  Validation : journal de l'appareil (T15).
- [x] **T20 — `u1db: Failed to get document … No document`.** Deux causes : la
  minuterie de nettoyage supprimait tout pendant un rafraîchissement forcé
  (fenêtre ramenée à 0), et `retrieveFromCache` lisait `documents` là où le test
  portait sur `results`. Corrigé dans `qml/helpers/CachedHttpRequest.qml`.
  Validation : journal de l'appareil (T15).
- [x] **T21 — Page TvHeadend « This page is not available ».** `onPageUidChanged`
  écrit deux fois (T18 avait ajouté un second gestionnaire) : `Qt.createComponent`
  échoue avec « Property value set multiple times » et le pager affiche l'état
  indisponible. Corrigé en fusionnant les deux ; `qmllint` ne l'annonce pas. Un
  scan de tous les fichiers touchés (propriétés, `Component.on*`, gestionnaires
  `onXxxChanged` en profondeur 4) ne trouve plus de doublon.
  Validation : ouvrir la page sur l'appareil (T15).
- [x] **T22 — Un `PROPFIND` à chaque arrivée sur la page Nextcloud files.** La
  liste des dossiers ne vivait qu'en mémoire : la page recréée demandait tout,
  et le moteur, sans `stamp`, croyait la clé fraîche. Corrigé comme l'agenda :
  copie du dernier dossier listé dans `settings.nextcloudFoldersCacheJson`
  (clé = compte, avec le chemin et l'horodatage), rendue au moteur à
  l'inscription ; de plus une page ne demande qu'**une** fois par instance ce
  qu'elle a à montrer (`listingRequested`), pour qu'un dossier vide légitime ou
  un serveur en erreur ne relance pas une requête à chaque geste. L'aperçu
  restauré ne restaurera pas la pile du chemin (revenir en arrière repart de la
  racine) : accepté, documenté ici.
  Validation : aller-retours sur la page sur l'appareil (T15).
- [x] **T23 — `ChangeLogs.qml:366 Cannot assign to non-existent property
  "verticalAlignment"`** : un `Row` n'a pas de `verticalAlignment` (défaut
  ancien, sans effet visible depuis la correction de mise en page du même
  bloc). Ligne supprimée. Scan des autres `verticalAlignment` du projet : tous
  sur des `Text`/`Label`, donc valides.

## 7. Deuxième passe sur l'appareil (27 décembre, matin)

- [x] **T24 — Indicateur de chargement = demande de l'utilisateur.** Le retour
  sur la page Flux faisait tourner l'indicateur au-dessus des articles : le
  moteur relit les flux depuis la copie locale (aucune requête réseau dans la
  fenêtre de la période) mais `pullToRefresh.refreshing` était branché sur
  « une réponse est en cours », sans distinguer qui l'a demandée. Corrigé par
  `DataSync.activity(key)` (`"none"` / `"auto"` / `"forced"`, qui compte aussi
  l'attente dans la file) : la page Flux ne montre son indicateur que sur
  `"forced"`, la page Nextcloud files affiche son `ActivityIndicator` dès
  l'appui sur le bouton, y compris pendant le temps d'attente derrière une
  autre source (le bouton semblait mort).
  Validation : indicateur discret au retour sur Flux, visible à chaque appui
  sur recharger sur les deux pages (T15).
- [x] **T25 — Le dossier de départ est respecté.** La copie durable restaurait
  « là où la dernière visite s'était arrêtée », ce qui masquait le chemin de
  base configuré. Une copie d'un autre dossier que le chemin de base est
  maintenant ignorée : la page repart du dossier configuré et le redemande.
  Validation : mettre un chemin de base non vide, naviguer dans un
  sous-dossier, détruire et retrouver la page (T15).
- [x] **T26 — Le fond des pages se compose sur noir.** `Rectangle { id:
  background }` dans `Main.qml` n'avait pas de `color` : un `Rectangle` sans
  couleur est **blanc**, et c'est lui qui est sous le fond d'écran, son flou et
  le voile. Les écrans de réglages (`components/SettingsPage.qml`) et la carte
  de prévisualisation posent les trois mêmes couches sur noir, et
  `backgroundTextColor` calcule l'encre à partir d'un fond sombre. Un
  `Wallpaper opacity` abaissé ou un voile léger ne donnait donc pas le même
  rendu entre les réglages et les pages, et pouvait mettre du texte blanc sur
  une page délavée en blanc. Corrigé par `color: "#000000"`.
  Validation : `docs/UI_VALIDATION.md` §4, trois fonds et opacité à 0.3 — même
  rendu entre la carte des réglages et les pages, texte lisible dans les deux
  couleurs d'encre. Ce point **change l'apparence pour tout le monde** : c'est
  l'intention documentée, pas une préférence nouvelle.

## 8. Store de réponses partagé (choix « a » du 27 décembre)

- [x] **T27 — Une seule instance de `CachedHttpRequest`.** Le point 6 de la
  passe précédente (`u1db: Failed to get document …`) venait de là : chaque
  page Flux créait son gestionnaire, et chaque gestionnaire porte sa propre
  minuterie de nettoyage sur le même store `cached-requests-db`. Deux pages
  vivantes (un enroulement du pager suffit) se suppriment leurs documents.
  Le gestionnaire est maintenant créé une fois dans `Main.qml` et exposé
  `launchermodular.feedCache` ; la page Flux s'y branche par `Connections`.
  Contrepartie traitée : les réponses sont entendues par toutes les instances
  de la page, donc `onResponseDataUpdated` ignore celles d'une page qui n'a
  pas de lot en cours (`pendingFeeds === 0`), sinon les articles sont écrits
  deux fois dans le modèle partagé.
  Validation : parcourir les pages en enroulant, recharger les flux, vérifier
  que les articles ne doublent pas et que le message u1db ne revient pas.
- [x] **T28 — Minuterie de nettoyage avec une fenêtre à 0.** `selfCleaningTimer`
  avait `interval: Math.max(0, cachingTimeMiliSec / 2)` et `running: true` :
  période sur « Jamais » (0) ou fenêtre remise à 0 pendant un rechargement
  forcé = minuteur répété à intervalle 0, qui déclenche aussi vite que la boucle
  d'événements le permet. Borné à 60 s minimum et arrêté quand la fenêtre est à
  0 (le nettoyage n'a rien à faire alors).
  Validation : réglages sur « Jamais », surveiller le CPU de l'application sur
  l'appareil.
- [ ] **T29 — Premier affichage de la page Kodi long (> 10 s, signalé par le
  mainteneur en venant de la page TvHeadend).** Consigné dans
  `docs/KNOWN_ISSUES.md` item 16, **non mesuré et non corrigé** : la page est
  créée de façon synchrone (un `Loader` asynchrone bloque le fil graphique sur
  au moins une plateforme, `docs/ARCHITECTURE.md` §6.5) et enchaîne ses premiers
  allers-retours XML-RPC. Séparer les deux coûts (temps de création de composant
  contre temps réseau) demande une mesure sur l'appareil, hors de cette
  fonctionnalité.

## 9. Le choix « a » n'a pas suffi (mesuré, 27 décembre)

- [x] **T30 — Le store de réponses garde un index périmé.** Après la
  généralisation de l'instance unique, le message
  `u1db: Failed to get document [object Object]: No document` **revenait
  toujours** sur l'appareil (pid 148603 : 00:47:36 au démarrage, puis 00:48:18,
  00:48:37, 00:48:41). Le test qui tranche : le profil de l'appareil ne contient
  **aucun flux** (prémisse **fausse**, voir §11 : `rss_uri` ne se cherche pas
  dans le fichier de profil) — donc il ne peut
  s'agir ni de réponses de flux, ni de deux utilisateurs simultanés du store.
  Ce que lit la passe de nettoyage (`getPreviousResponses.query = ["*"]`,
  déclenchée au démarrage par `triggeredOnStart`), ce sont des entrées d'index
  dont le document a été supprimé par les builds qui nettoyaient avec une
  fenêtre à 0. Le module U1db écrit sa ligne **avant** de rendre `undefined` :
  on ne peut pas la taire, seulement ne plus poser la question. Le store a donc
  été renommé (`cached-requests-db-v2`) ; l'ancien répertoire reste sur le
  disque, il n'occupe que de la place.
  Validation : démarrer l'application sur l'appareil et chercher la ligne dans
  le journal ; elle ne doit plus revenir (au-delà d'un processus jumeau).
  **Cette conclusion est fausse**, réfutée par la tâche T31 : le renommage du
  store n'a rien changé et a été annulé.

## 10. Cause réelle du message u1db (lue dans le source du module)

- [x] **T31 — `getDoc()` était appelé avec un contenu au lieu d'un docId.** Le
  source du module installé (`u1db-qt` 0.1.8, `src/query.cpp` et
  `src/database.cpp`, lu en ligne) dit : `Query.documents` = **les docId**,
  `Query.results` = **les contenus des documents** (les rôles du modèle sont
  `docId` et `contents`). Or `retrieveFromCache` faisait
  `getDoc(getPreviousResponses.results[i])`, et `cleanOldCachedDocs` pareil :
  le module convertit l'argument en chaîne, d'où `[object Object]`, écrit
  `u1db: Failed to get document %1: No document` par `qWarning` dans `setError`,
  et rend `undefined`.
  **La conséquence est plus grave que le bruit** : la copie stockée n'a jamais
  été relue (tout échouait sur `continue`), donc chaque visite refaisait les
  requêtes réseau, et la passe de nettoyage ne supprimait jamais rien. Le cache
  HTTP de l'application était **inerte** depuis son existence.
  Corrigé : lire `results` directement là où il faut le contenu (plus aucun
  appel à `getDoc` sur le chemin chaud), et `documents` + `getDoc(id)` là où il
  faut un identifiant. Deux détails vérifiés en source : `deleteDoc()` est
  `putDoc("")` — une ligne supprimée répond un **objet vide**, pas `undefined`,
  d'où le test sur `timestamp` et non sur la valeur ; et un `path` relatif se
  range dans l'emplacement inscriptible de l'application (confinement).
  Le renommage du store de T30 a été **annulé** (hypothèse réfutée, les
  documents ont toujours été écrits correctement).
  Validation sur l'appareil : (1) le message ne revient plus dans le journal ;
  (2) au retour sur la page Flux dans la fenêtre de la période, le serveur des
  flux ne voit **plus** de requête ; (3) après une heure (ou période plus
  courte), la requête revient ; (4) le bouton recharger va au serveur dans tous
  les cas ; (5) les articles ne doublent pas après un enroulement.

- [ ] **T32 — Une configuration enregistrée doit s'appliquer sans redémarrage.**
  Signalé par le mainteneur le 27 décembre : le **dossier de départ** modifié
  dans les réglages de la page « Nextcloud Fichiers » n'est pas appliqué
  immédiatement ; un redémarrage de l'application le prend bien en compte.
  Ce qui est vérifié : la valeur est écrite dans `settings.pageConfigsJson`
  (mesuré dans le fichier de profil), la page la relit à sa création — d'où
  l'effet au redémarrage. Ce qui ne tenait pas : rien dans l'application ne
  **redemandait** le compte à l'instance ouverte. `nextcloudfolders/Settings.qml`
  appelait bien `dataSync.now(foldersKey(uid))`, mais aucune trace ne disait si
  cette demande était partie, mise en file ou jetée faute d'abonné : le moteur
  était muet sur ce chemin (c'est le second défaut, et le plus tenace).
  Corrigé : `NextcloudFolders.qml` se branche sur `pageConfigRevision` (le même
  hook que `Kodi.qml` et `TvHeadend.qml`) — `loadAccount()` relit le compte,
  vide l'écran et la date du moteur quand le dossier ou le compte a changé, puis
  `askListingIfNeeded()` redemande ; `DataSync.now()` journalise désormais les
  trois issues (jetée faute d'abonné, mise en file, départ) et ignore une seconde
  demande manuelle pendant que la même clé tourne déjà, sinon enregistrer une
  configuration listerait deux fois le même dossier. Le même trou existait pour
  le **guide TV** (aucun hook, et `tvguide/Settings.qml` n'appelait pas `now()`) :
  hook ajouté, avec comparaison des champs lus par la page — la révision est
  globale à toutes les pages et `load()` télécharge un guide.
  **Reste à valider sur l'appareil** : changer le dossier de départ, revenir sur
  la page → la liste du nouveau dossier s'affiche sans redémarrage ; le journal
  dit lequel des trois cas s'est produit ; un enregistrement qui ne change rien
  ici (réglages d'une autre page) ne part aucune requête.

- [ ] **T33 — La copie locale ne servait toujours pas : `Query.results` n'est
  pas le contenu du document.** Mesuré le 27 décembre sur l'appareil, base par
  base : `sqlite3 ~/.local/share/launchermodular.lut11/cached-requests-db` donne
  **2 lignes** dans `document`, `doc_id` = le `md5` de l'URL attendu, `content`
  avec `request`, `timestamp` et la réponse ; `document_fields` est **vide**
  (normal, `Index` ne s'en sert pas : `getAllResults()` recalcule en mémoire à
  chaque recherche en relisant tous les documents). Le journal des instances
  installées après T31 ne montre **que** `Sending request to URL:` — jamais
  `Loading cached response for:`. La source du module tranche
  (`src/index.cpp`, `generateIndexResults` → `appendResultsFromMap`) : l'entrée
 fabriquée pour un document est `{ docId, result }`, et `result` ne contient
  **que les champs de l'expression de l'index** — ici `request`. Donc
  `Query.results` ne montre jamais `timestamp`, quelle que soit la façon de le
  lire : le correctif T31 (utiliser `results` directement, sans `getDoc`)
  passait son `continue` sur chaque ligne, et la copie stockée restait inerte
  — sans même plus écrire d'avertissement.
  Corrigé : lire `getPreviousResponses.documents` (les docId) puis
  `cachedReqDbInstance.getDoc(docId)`, c'est-à-dire ce que faisait déjà
  `cleanOldCachedDocs()`. Mesuré au passage : `putDoc()` rend la **révision**
  (`replicaUid:1`), pas le docId — la ligne de journal « Cached response with
  ID » affichait donc la même chaîne pour deux flux et laissait croire à une
  collision de docId ; elle est renommée et affiche le docId, calculé une fois.
  **Reste à valider sur l'appareil** : deux visites de la page Flux dans la
  fenêtre de la période → la seconde journalise `Loading cached response for:`
  et **aucune** ligne `Sending request to URL:` pour les mêmes URL ; le bouton
  recharger continue d'aller au serveur ; pas d'article doublé après un
  enroulement.

- [x] **T34 — Une page qui demande doit d'abord reprendre sa clé.** Deuxième
  volet du rapport du mainteneur, mesuré le 27 décembre après installation du
  hook T32 : après un enregistrement du dossier de départ, la page « Nextcloud
  Fichiers » **affiche bien le dossier demandé** (donc `loadAccount()` et la
  lecture de la configuration fonctionnent) **mais reste vide** ; un swipe vers
  une autre page puis le retour remplit la liste. Le journal de l'instance
  installée porte l'explication :
  `DataSync: demande ignoree, aucune page inscrite sous nextcloud-folders:pmy4zzhdk8ze7`
  (deux fois, aux deux enregistrements). La page à l'écran croyait tenir sa clé
  (`subscribedKey === syncKey`, sinon la demande ne serait même pas partie) alors
  que le moteur ne la connaissait plus : `engine.keys` ne la contenait pas. La
  liste ne revenait que parce que le pager recrée la page au retour, donc la
  réinscrit.
  **Comment la clé a été rendue : non élucidé à cette heure.** `unregister()` ne
  retire une clé que quand son dernier abonné part, et le pager laisse deux
  abonnés cohabiter (clonage pour l'enroulement) ; les traces
  `DataSync: subscription <clé>` et `DataSync: plus aucun abonné pour <clé>`
  sont ajoutées pour que le prochain essai le dise. Une anomalie voisine reste
  aussi non expliquée : une passe planifiée a tourné sous la clé
  `tvheadend:` **sans uid**, ce qui veut dire qu'une page de cet appareil
  s'est inscrite avant d'avoir le sien.
  Correction appliquée, indépendante du diagnostic : `requestListing()` devient
  le **seul** endroit où cette page demande son dossier — elle souscrit d'abord,
  puis demande. `register()` garde une entrée par abonné, donc souscrire encore
  ne coûte rien ; le bouton de rechargement passe par là aussi, et
  `askListingIfNeeded()` également. Une page qui a perdu sa clé la reprend au
  lieu de parler dans le vide ; le cas « pas encore d'uid » est journalisé.
  **Validé sur l'appareil le 27 décembre** (build installé à 10:36, pid 315986) :
  l'enregistrement d'un nouveau dossier de départ affiche la liste de ce dossier
  **sans swipe et sans redémarrage**. Le journal porte la chaîne attendue, dans
  l'ordre : deux demandes manuelles refusées par `deja en cours` (le garde-fou contre le doublon, qui jouait hier encore), puis
  `rafraichissement de nextcloud-folders:pmy4zzhdk8ze7 (demande de l'utilisateur)`
  et `NextcloudFolders: repertoire demande /David` — le dossier saisi dans les
  réglages. Plus aucune ligne `demande ignoree` sur ce chemin.

  Ce que les traces nouvelles ont résolu du même coup : `DataSync: plus aucun
  abonne pour nextcloud-folders:, cle rendue` vient du **repli de désinscription**
  de `Component.onDestruction` (`subscribedKey.length > 0 ? subscribedKey : syncKey`).
  Une page détruite sans uid désinscrit donc une clé qu'elle n'a jamais tenue —
  le moteur n'a rien à retirer, mais l'avertissement laisse croire à une perte de
  clé. C'est ce genre de ligne qui a fait chercher une cause imaginaire ; le repli
  est du code mort dans les trois pages concernées (`subscribe()` refuse sans
  uid), sa suppression reste à faire, sans lien avec le comportement validé ici.

  Une seconde mesure reste à expliquer : après l'enregistrement, la page a demandé
  `/David` **et** `/` (deux passes, à quelques secondes d'intervalle). La clé étant
  la même, le moteur n'a pas pu servir deux dossiers différents : la seconde
  demande vient donc d'une autre instance de la page, ou d'une passe partie avant
  que la configuration relue ne s'applique. À creuser, parce qu'une requête
  inutile par enregistrement est exactement ce que ce chantier doit supprimer.

- [x] **T35 — Le repli de désinscription rendait une clé jamais tenue.** Constaté
  grâce aux traces d'abonnement ajoutées pour T34 : `DataSync: plus aucun abonne
  pour nextcloud-folders:, cle rendue` au fil de la session. Origine :
  `Component.onDestruction` écrivait `subscribedKey.length > 0 ? subscribedKey :
  syncKey` — une page détruite **avant** que `Main.qml` ne lui injecte son uid
  n'avait jamais souscrit, mais rendait quand même `syncKey`, c'est-à-dire une clé
  sans uid que le moteur ne connaissait pas. Aucune perte réelle, mais la ligne se
  lit exactement comme une perte d'abonnement : c'est le genre de trace qui fait
  poursuivre une cause imaginaire. Le repli est du code mort dans les trois pages
  qui ont une clé par page (`subscribe()` refuse sans uid) : il est supprimé dans
  `NextcloudFolders.qml`, `TvHeadend.qml` et `TvGuide.qml`, qui ne désinscrivent
  plus que ce qu'elles ont souscrit. **Reste à valider sur l'appareil** : le
  journal d'une session avec tournées de pages ne montre plus de ligne
  `plus aucun abonne` pour une clé sans uid.

- [x] **T36 — L'index de la page « Fichiers » ne se construit plus à sa création.**
  Mesuré le 27 décembre pendant un démarrage, hors périmètre du moteur mais relevé
  parce qu'il paie le même prix : `qml/pages/Folders.qml` appelait
  `startSearchIndex()` dans `Component.onCompleted`, donc à **chaque** création de
  la page par le pager, que l'utilisateur cherche ou non — balayage parti de `/`
  (mesuré : 1 928 fichiers, 173 dossiers, jusqu'aux `assets` du lanceur). Or
  `searchModel` ne sert qu'à `searchFile()` ; la liste affichée vient de
  `initSearchModel()`, qui lit le dossier courant (`lomiriFileModel`). La
  construction est donc déclenchée par la **première recherche non vide**, avec un
  flag `searchIndexStarted` pour qu'une frappe répétée ne relance pas le balayage.
  Le chemin « recherche sur index incomplet » existait déjà (le terme est gardé en
  `pendingSearch` et rejoué par `parseNextFolder()` à la fin), donc une recherche
  tapée sur un index vide répond deux fois — partielle, puis complète — au lieu de
  ne rien répondre. **Reste à valider sur l'appareil** : ouvrir « Fichiers » ne
  journalise plus de balayage ; taper un nom de fichier le retrouve (résultats
  d'abord partiels puis complets) ; le démarrage n'est plus payé par ce balayage.

- [ ] **T37 — Trois entrées qui se ressemblent dans la page Flux : ce n'est pas un
  doublon.** Signalé le 27 décembre : « Le JT de la Parisienne … » apparaît trois
  fois. Mesuré dans le XML réellement stocké par le lanceur
  (`sqlite3 ~/.local/share/launchermodular.lut11/cached-requests-db`, document
  `content` → champ `response`) : le flux Mediapart contient **15 `<item>`, 15
  guid uniques**, dont trois émissions distinctes — « Elections, piège à
  papillons ! » (23 avr 2017), « Assumer l'anarchie ! » (23 fév 2017), « Une vague
  de procès politiques » (20 déc 2016). Aucun guid dupliqué, donc rien à corriger
  côté rafraîchissement ni côté modèle (la base `rss` de LocalStorage ne contient
  que la liste des flux, `rss_uri`, pas les articles).
  Ce qui prête à confusion est l'affichage : `qml/components/FeedItem.qml:10` met
  le titre dans `ListItemLayout.title`, tronqué à droite, et le titre complet tient
  son identité dans sa **fin** (« …«Assumer l'anarchie ! » ») — la partie visible
  est donc le préfixe commun. Le sous-titre porte la date (`FeedItem.qml:17`,
  `toDateString()`), qui distingue les trois lignes, mais deux lignes dont le titre
  tronqué est identique se lisent comme un doublon. **Piste, à décider avec le
  mainteneur** : laisser le titre s'afficher sur deux lignes
  (`title.maximumLineCount: 2`) — changement de hauteur de ligne pour tous les
  flux, donc à valider sur l'appareil avant de le faire.

## 11. Deux mesures fausses de ma part, et ce qui les remplace (27 décembre)

Deux affirmations consignées ci-dessus comme des « mesures » ne tenaient pas.
Elles sont laissées en place avec leur correction, parce que c'est l'erreur
qu'il faut retenir, pas seulement le résultat.

1. **« Le profil de l'appareil ne contient aucun flux. »** Faux. Les flux ne
   sont pas dans `~/.config/launchermodular.lut11/launchermodular.lut11.conf`
   mais dans une base **QtQuick.LocalStorage**
   (`qml/pages/rss/RssModel.qml:8`, `openDatabaseSync("rsss-scope", …)`),
   donc dans `~/.local/share/launchermodular.lut11/Databases/<hash>.sqlite`.
   Mesuré : `sqlite3 <hash>.sqlite 'SELECT count(*) FROM rss'` → **2 flux**.
   La commande que j'avais lancée (`grep rss_uri` sur le `.conf`) ne pouvait
   rien trouver, quel que soit le réglage de l'utilisateur.
2. **« Le renommage du store (T30) n'a pas supprimé le message. »** Invérifiable
   tel quel : `ls ~/.local/share/launchermodular.lut11/` ne montre que
   `cached-requests-db` (135 ko), **pas de `cached-requests-db-v2`**. Donc
   l'application n'a jamais ouvert le store renommé après l'installation : la
   version que le mainteneur a testée à ce moment-là était celle d'avant le
   renommage (clickable sort en erreur en tuant l'ancienne instance, et
   `ps -C launchermodular` ne montrait plus rien au moment du relevé). J'ai
   conclu « le renommage n'a rien changé » sans vérifier la seule trace qui
   tranche : le nom du fichier créé.

Ce que ces deux erreurs de méthode laissent intact, parce que vérifié
indépendamment dans le source du module : `getDoc()` appelé avec un contenu
(T31) explique le message **sans** avoir besoin de savoir combien de flux sont
configurés — avec deux flux et deux documents stockés, chaque lecture de la
page en produit un. Le point à valider sur l'appareil est donc le suivant, et
lui seul : après une installation dont on aura vérifié que l'application tourne,
le message ne doit plus apparaître et la copie locale doit vraiment servir.
