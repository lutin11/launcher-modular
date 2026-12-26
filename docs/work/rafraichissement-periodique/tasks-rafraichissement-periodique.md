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
  `Component.onCompleted` comme `rss/Settings.qml:40-44`, texte qui dit ce qui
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
