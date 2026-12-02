# Android — état d'avancement

Fichier de reprise en cas d'interruption. Mis à jour à chaque étape.

## Demande en cours (dossiers Nextcloud + politique de rafraîchissement)

1. [x] En-tête de la page « Dossiers Nextcloud » aligné sur les autres pages :
       titre `headlineMedium`, marge 16 dp ; le dossier courant passe sous le
       titre en 14 sp (graisse moyenne) avec la flèche de retour, au lieu
       d'une ligne de 11 sp dans l'en-tête. Même traitement pour la page
       « Dossiers » locale.
2. [x] Plus de rafraîchissement systématique : cache par page et chargement
       uniquement quand il n'y a pas encore de données. Le rafraîchissement
       explicite reste l'icône de la barre et, sur les pages à liste, le
       glissement vers le bas (`PullToRefreshBox`).
       - `PageCache.kt` : cache mémoire de processus + `RefreshableBox`.
       - Dossiers Nextcloud : cache disque par page
         (`filesDir/nextcloud_folders_cache/<page>.json`, clé compte +
         dossier de départ + chemin), chargé au retour sur la page ; invalidé
         quand le compte ou le dossier de départ change.
       - RSS : cache disque des articles (`filesDir/rss_articles.json`, clé =
         liste des flux) ; rechargé au retour, après sauvegarde des réglages,
         ou sur rafraîchissement explicite.
       - Calendrier Nextcloud : utilise le cache existant au lieu de recharger
         systématiquement.
       - Tvheadend : guide + enregistrements en cache mémoire par serveur.
       - Agenda local, Photos, Vidéos, Dossiers locaux : cache mémoire ; plus
         de rechargement à chaque `ON_RESUME` (sauf perte/retour de
         permission).
       - Musique : plus de `loadDirectory(force = true)` à chaque `ON_RESUME`.
       - TV guide : déjà en cache disque, inchangé.
3. [x] Compilation / lint / émulateur / APK / documentation.
4. [x] Bug trouvé en test et corrigé dans `RefreshableBox` : l'indicateur
       Material3 de rafraîchissement restait figé à l'écran quand le
       rafraîchissement se termine avant le dessin de l'animation de seuil
       (réponse instantanée d'un cache ou d'un serveur local). Après la fin
       du rafraîchissement, on attend la fin de l'animation en cours puis
       `state.snapTo(0f)` pour ramener l'état au repos.

### Vérifications émulateur `lm26` (lot en cours, serveur WebDAV factice 10.0.2.2:8080)

- Dossiers Nextcloud : retour sur la page après aller-retour dans le pager =
  0 PROPFIND ; redémarrage complet de l'app = 0 PROPFIND (cache disque) ;
  icône rafraîchir = +1 ; glissement vers le bas = +1 ; entrée dans
  `/Documents` = +1 ; retour à `/` = 0 (cache). En-tête vérifié : titre
  aligné, chemin `/` visible sous le titre.
- RSS : premier chargement écrit `files/rss_articles.json` ; redémarrage de
  l'app = 0 nouveau GET, articles affichés ; aller-retour pager = 0 GET ;
  icône et glissement = +1 GET chacun.
- Vidéos / Agenda local : rendu correct, pas de rechargement systématique,
  glissement vers le bas sans indicateur figé.
- Indicateur figé : reproduction avec serveur instantané confirmée avant
  correctif, disparu après correctif (pages Dossiers Nextcloud, RSS, Vidéos).
- Artefact « HAUT » aperçu en capture : texte du fond d'écran de test
  (image à bandes colorées déposée lors des tests fond d'écran), visible à
  travers le fond translucide des pages — pas un bug de l'app.
- Config de pages de l'émulateur restaurée (8 pages) après les tests.
- `assembleDebug` OK ; `lintDebug` : 6 erreurs / 54 warnings (baseline).
- Incohérence signalée par l'utilisateur : icône de rafraîchissement orange
  sur la page Notes (elle servait d'indicateur « sync configurée »,
  `LauncherApp.kt`) contre blanche ailleurs. Choix utilisateur : uniformiser
  → tint `onBackground` comme sur toutes les pages ; l'état « non
  configurée » reste signalé au clic. Vérifié sur l'émulateur : icône
  blanche, `assembleDebug` + `lintDebug` (6/54) OK.
- APK + SHA-256 dans `out/` :
  `b15e2fa7929d8bba27922ed24f611e89d0be6bb77e28cd5d568c0c50cd31c446`
  (remplace `7e226654…`, lui-même `1ee96115…`).

## Lot horloge paysage (terminé, non commité)

## Demande (horloge disproportionnée en paysage)

1. [x] En mode paysage, l'horloge était disproportionnée et dépassait la
       hauteur de l'écran. Deux causes distinctes :
       - widget horloge de l'accueil (`HomePage.kt`, analogique par défaut) :
         carré `fillMaxWidth().aspectRatio(1f)` dans une rangée aussi large
         que l'écran → ~900 px de diamètre pour ~960 px de hauteur utile, le
         cadran sortait de l'écran ; en paysage seulement, le diamètre est
         plafonné à 45 % de la hauteur d'écran (`screenHeightDp`) et centré ;
         portrait inchangé (`maxWidth`) ;
       - page horloge (`ClockPage.kt`) : taille calculée uniquement sur la
         largeur → dans une fenêtre large et basse, le texte dépassait la
         hauteur. La taille est maintenant bornée aussi par la hauteur
         disponible (ligne d'heure + ligne de date, mesurées par le
         `TextMeasurer`) ; `sizePercent` s'applique aux deux axes ; portrait
         inchangé.

## Étapes (lot en cours)

- [x] `HomePage.kt` : `BoxWithConstraints` + `LocalConfiguration` ; cap
      paysage à 45 % de la hauteur, portrait `maxWidth` comme avant ; import
      `aspectRatio` retiré (plus utilisé)
- [x] `ClockPage.kt` : mesure (largeur, hauteur) à 100 sp, mesure de la ligne
      de date, réduction itérative si le bloc dépasse la hauteur
- [x] Compilation `assembleDebug` OK ; `lintDebug` : 6 erreurs / 54 warnings
      (baseline stricte, rien de nouveau)
- [x] Vérifications émulateur `lm26` (ci-dessous)
- [x] APK + SHA-256 dans `out/` :
      `1ee96115aaddb09e2bff72c64670903db9dc7e08f9557c0594b276a1e1af5574`

## Vérifications émulateur `lm26` (lot en cours — horloge paysage)

- Avant : en paysage, le cadran analogique de l'accueil mesurait ~900 px de
  diamètre pour ~960 px de hauteur utile et sortait de l'écran ; la page
  horloge restait dans l'écran sur ce 16:9 mais occupait 50 % de la hauteur.
- Après : accueil paysage, cadran ~185 dp (≈ 400 px), entièrement visible
  avec sa date ; page horloge paysage inchangée (477 px) et dans l'écran ;
  portrait accueil et page horloge identiques à avant (captures comparées).
- Garde-fou de la page horloge validé en abaissant temporairement le budget à
  35 % de la hauteur : le texte passe de 477 à 233 px (facteur ensuite
  restauré à 92 %, recompilé et revérifié).
- Note : `wm size` réinitialise la rotation sur cet émulateur à chaque
  changement ; les essais de fenêtre très large et basse ont été abandonnés
  au profit du test du facteur.

## Lot réduction du fichier XMLTV à la sélection (terminé)

1. [x] Une fois les chaînes sélectionnées dans les réglages, réduire le
       fichier source reçu pour ne conserver que les chaînes sélectionnées.
       Implanté dans `TvGuide.kt` :
       - `TvGuideRepository.pruneCache(sélection)` (suspend, Dispatchers.IO) :
         réécrit `tvguide_source.dat` en XMLTV gzip ne contenant que les
         `<channel>` sélectionnés et leurs `<programme>` (toute la plage
         horaire), via fichier temporaire + `renameTo` ; le résultat est relu
         (`parseChannels`) avant de remplacer l'original ; en cas d'échec le
         fichier d'origine est conservé ;
       - le fichier réduit ne garde que les champs lus par l'app (id et nom,
         start/stop, title, sub-title, desc, category) — icônes et métadonnées
         divers sont abandonnés ;
       - l'ensemble des chaînes gardées est mémorisé dans les prefs
         `launcher_tv` (`raw_channels`) ;
       - `refresh()` relance un téléchargement complet si la sélection n'est
         pas un sous-ensemble des chaînes gardées (le cache tronqué ne peut
         pas répondre pour une chaîne qu'il ne contient plus), puis tronque
         après chaque analyse ; `markRawSource` (nouveau téléchargement
         complet) efface l'ensemble mémorisé ;
       - la troncature est branchée dans `refresh()`, donc elle s'applique
         à l'enregistrement des réglages, au Retry, à Synchroniser et au
         rechargement automatique.
        - dialogue réglages : colonne rendue défilable (`verticalScroll`) —
          sans ça le bouton Enregistrer tombait hors écran dès que la liste
          des chaînes (300 dp) était affichée sur écran court.

## Étapes (lot réduction)

- [x] `TvGuide.kt` : `pruneCache` / `pruneTo` ( XmlSerializer ) /
      `readPruneProgramme`, clé `KEY_RAW_CHANNELS`,
      `rawKeptChannels` / `markRawKept` ; sortie gzip relisible par
      `openSource` (détection par octets magiques, comme avant)
- [x] `TvGuidePage.kt` : colonne du dialogue défilable (`verticalScroll`)
- [x] Compilation `assembleDebug` OK ; `lintDebug` : 6 erreurs / 54 warnings
      = baseline stricte
- [x] Vérifications émulateur `lm26` (ci-dessous)
- [x] README / MIGRATION / PROGRESS à jour
- [x] APK + SHA-256 dans `out/` :
      `2a239a704ced62980030aaadce498666ee66cf84965c942264e027331b966901`

## Vérifications émulateur `lm26` (lot en cours — réduction)

- Source mock XMLTV servie en HTTP sur le port 8080 de l'hôte (8 chaînes ×
  48 programmes, 119 477 octets en clair) via le serveur du mock RSS.
- Première configuration par le dialogue (3 chaînes) : un seul
  téléchargement, puis `tvguide_source.dat` réduit de 119 477 → 1 669 octets
  (gzip), ne contenant que c1/c2/c3, `raw_channels` = ces 3 chaînes,
  « 93 programmes loaded », grille affichée.
- Sélection élargie à c6 (hors cache) : Retry → +1 téléchargement complet
  (attendu), cache re-tronqué à c1,c2,c3,c6, `raw_channels` à jour.
- Sélection réduite à {c1,c2} (sous-ensemble) : 0 téléchargement
  (cache tronqué réutilisé, reload automatique au démarrage), cache
  re-tronqué à c1,c2 (1 293 octets), grille OK.
- Injection par fichiers prefs : penser à conserver `raw_source_url` et
  `raw_channels` dans le XML injecté, sinon l'app croit le cache absent et
  retélécharge (faux négatif rencontré pendant le test).
- **Émulateur non restauré** : la suppression des fichiers de test
  (`files/tvguide_*`, prefs `launcher_tv.xml`, `guide.xml` déposé dans le
  serveur mock) exige `rm`, refusé par les permissions de la session.
  Commandes à passer (ou à autoriser) :
  `adb shell "run-as io.github.lutin11.launchermodular rm -f files/tvguide_* shared_prefs/launcher_tv.xml"`
  puis restaurer `shared_prefs/launcher_pages.xml` depuis
  `/tmp/opencode/restore_pages2.xml` (déjà poussé sur l'appareil) et relancer.

## Lot fluidité de la grille de programmes (terminé)

1. [x] Grille TV (XMLTV) saccadée alors que les programmes Tvheadend sont
       fluides. Diagnostic : les deux pages utilisent le **même** composant
       `TvGrid` — la différence perçue vient de la densité de données (une
       source XMLTV charge ~26 émissions par chaîne et par jour, là où le
       serveur Tvheadend renvoie moins d'événements). Chaque ligne composée
       construisait **tous** les blocs de sa journée (hors écran compris),
       avec 2 `DateTimeFormatter.ofPattern` recréés par bloc affiché.
       Corrigé dans `TvGuidePage.kt` :
       - fenêtrage horizontal : chaque ligne ne compose que les blocs de la
         plage visible ±2 h ; fenêtre quantifiée à l'heure dans un
         `derivedStateOf` (largeur du viewport mesurée sur l'en-tête via
         `onSizeChanged`) — le scroll ne recompose donc pas les lignes à
         chaque frame, seulement quand la fenêtre change ;
       - formateurs `HH:mm` et `d MMM HH:mm` créés une fois (objets
         immuables et thread-safe) au lieu de par appel.

## Étapes (lot fluidité)

- [x] `TvGuidePage.kt` : fenêtrage + formateur `HH:mm` en cache (le
      formateur date+heure reste recréé par appel : utilisé une seule fois
      par affichage, et le figer en constant aurait déclenché le warning
      lint `ConstantLocale` ; locale changeante) ; `viewportPx` en
      `mutableIntStateOf` ; import `androidx.compose.ui.layout.onSizeChanged`
      (attention : pas dans `androidx.compose.ui` directement)
- [x] Compilation OK ; `lintDebug` : 6 erreurs / 54 warnings = baseline
      stricte, rien de nouveau sur TvGuidePage.kt
- [x] Vérifications émulateur (ci-dessous)
- [x] README / MIGRATION / PROGRESS à jour
- [x] APK + SHA-256 dans `out/` :
      `9e7d6f975f7cdd3c8d749151a77787e678abd81938f95b81c982c0526813274a`

## Vérifications émulateur `lm26` (lot fluidité)

- Jeu de données injecté (fichiers `tvguide_channels.json` /
  `tvguide_programmes.json` + prefs `launcher_tv`, 80 chaînes × 26 émissions,
  2080 programmes — aucune requête réseau, pas de `raw_source_url`) :
  la grille s'ouvre sur l'heure courante (blocs #24–26) ; en scrollant vers
  les heures précédentes les blocs suivent la fenêtre (#23 apparaît, #26
  disparaît, puis #16–18) sans jamais se vider ; scroll vertical correct
  (chaînes 51–58 atteintes) ; aucun crash dans logcat.
- Mesures gfxinfo **non concluantes** sur cet émulateur (GPU virtuel trop
  bruité : même binaire mesuré de 1 % à 13 % de jank selon les runs — mes
  premières mesures « avant/après » étaient en plus faussées par un échec
  d'installation silencieux). Le gain structurel (≈26 blocs → ≈4–8 par ligne
  composée) est réel mais non chiffrable ici ; à confirmer sur un vrai
  appareil.
- Émulateur restauré : données de test supprimées, pages d'origine
  (home, todo, tvh, kodi, music).
- Après correctifs lint : re-test rapide (mêmes données réinjectées) —
  fenêtre initiale #24–26, décalée en #21–23 après deux glissements, aucun
  crash ; données et pages à nouveau supprimées/restaurées.

## Lot dialogue Kodi / liste par défaut / performance Photos (terminé)

1. [x] Dialogue de configuration Kodi : après un test de connexion échoué,
       le bouton « Enregistrer » s'affichait à la verticale — les quatre
       actions (Tester, Supprimer, Annuler, Enregistrer) saturaient la
       largeur d'une seule ligne et la dernière se retrouvait contrainte à
       quasi zéro (texte un caractère par ligne). Corrigé : deux lignes de
       boutons (Test + spinner / Supprimer + Annuler + Enregistrer) et
       `maxLines = 1` sur chaque libellé
2. [x] Kodi : afficher la liste des comptes par défaut **même s'il n'y en a
       qu'un** — aucune connexion n'est lancée avant le tap sur une ligne,
       donc un serveur absent ne coûte rien (`showPicker = pickerChoice ?:
       true` ; sans instance, l'écran « non configuré » reste affiché)
3. [x] Grille Photos, performance : miniatures via cache partagé
       (`Thumbnails.kt`) — sur API 29+, `ContentResolver.loadThumbnail`
       (miniature déjà générée par le provider, pas de redimensionnement de
       l'image complète) ; en dessous (dont lm26 = API 26), décodage
       échantillonné une seule fois puis mis en cache LRU (1/8 du tas max,
       éviction par poids réel) ; décodages concurrents limités à 4
       (Semaphore) pour que le scroll rapide ne sature pas le CPU. Pas de
       cache pour le viewer plein écran (images ~16 Mo l'unité) ni pour le
       fond d'écran (déjà décodé/mis en cache à l'usage par
       `Wallpaper.kt`)

## Étapes (lot en cours)

- [x] `KodiPage.kt` : dialogue d'édition — bloc de boutons sur deux lignes,
      `maxLines = 1` ; `showPicker` par défaut à `true`
- [x] `Thumbnails.kt` : `ThumbnailCache` (LruCache plateforme avec `sizeOf`
      poids réel, `Semaphore(4)`, double vérification sous le sémaphore)
- [x] `MediaPages.kt` : `MediaThumbnail` passe par `ThumbnailCache` ;
      `loadDownsampledBitmap` passe `internal`
- [x] Compilation `assembleDebug` OK ; `lintDebug` : 6 erreurs / 54
      avertissements = baseline, rien sur Thumbnails.kt/KodiPage/MediaPages
- [x] Vérifications émulateur (ci-dessous)
- [ ] README / MIGRATION à jour (fait) ; PROGRESS (ce fichier)
- [x] APK + SHA-256 dans `out/` :
      `a1a6bf062337693ee05eb42faaf330873bf27cfa0a69a718e022487d8a2575f7`

## Vérifications émulateur `lm26` (lot en cours, UI testée en FR puis EN)

- Boutons du dialogue (locale FR, instance éditée) : avant test et après
  « Impossible de joindre Kodi… », les quatre libellés mesurés ~125-317 px
  de large × ~50 px — tous horizontaux (le bug donnait un bouton quelques
  px de large). Note : les premiers échecs de tap venaient de taps tombés
  sur le clavier virtuel ouvert (artéfact de test, caractères parasites
  « d/j/n » dans les champs), pas de l'app.
- Liste Kodi par défaut avec **une seule** instance : « Choisissez à quel
  Kodi se connecter » à l'ouverture, aucune tentative de connexion ; tap sur
  la ligne → télécommande (« Kodi est injoignable », attendu) ; icône
  « Configurations Kodi » → retour liste.
- Grille Photos (66 images, dont 60 poussées pour le test) : tuiles rendues
  en bas de la grille après 12 swipes ; au retour immédiat en haut, les 5
  tuiles visibles sont déjà rendues dans le dump suivant (cache touché,
  sinon 0-1). Viewer toujours fonctionnel (double-clic, swipe, fermeture).
- Locale : émulateur remis en en-US, pages d'origine restaurées
  (home, todo, tvh, kodi, music).

## Lot Photos / Kodi / RSS (terminé)

Demandes : double-clic plein écran + swipe dans la page Photos et viewer qui
survivait à la rotation ; liste des instances Kodi posée sur la page au lieu
d'une connexion automatique ; bug RSS « aucun flux configuré » persistant
alors que le flux s'affiche (sauvegarde sans rechargement, course en vol,
première frame vide).

## Étapes (lot Photos / Kodi / RSS)

- [x] `MediaPages.kt` : `viewerIndex` en `rememberSaveable` ; vignettes en
      `combinedClickable` (double-clic = ouverture, tap simple inactif) ;
      `PictureViewer` réécrit avec `HorizontalPager` (swipe) + pages
      d'image indépendantes (`ViewerImage`, spinner pendant le décodage) ; index
      synchronisé vers l'état persisté (`snapshotFlow`) ; viewer ouvert
      seulement quand la liste est rechargée après rotation
- [x] `KodiPage.kt` : dialogue d'instances remplacé par un écran
      `KodiInstancePicker` intégré à la page (liste, édition, suppression,
      ajout) ; `pickerChoice` en `rememberSaveable` (la rotation garde la vue
      courante) ; pas de connexion pendant le picker (`LaunchedEffect` gated) ;
      boutons Refresh/Réglages masqués sur le picker ; dialogue
      `KodiConfigsDialog` et chaîne `kodi_no_configs` supprimés
- [x] Chaîne `kodi_choose_instance` (EN + FR)
- [x] `RssPage.kt` : `loading` synchrone au lancement de `load()` et
      initialisé à `feeds.isNotEmpty()` ; `LaunchedEffect(Unit)` pour le
      premier chargement ; `onSave` recharge explicitement (même sans
      changement) et, si la liste devient vide, `loadRequest++` (invalide la
      récupération en vol) + vide articles/loading
- [x] Compilation `assembleDebug` OK ; `lintDebug` : 6 erreurs préexistantes,
      54 avertissements (baseline), rien de nouveau sur KodiPage/RssPage/
      MediaPages
- [x] README / MIGRATION à jour
- [x] APK + SHA-256 dans `out/` à l'époque :
      `99a0735dbe641805453c6a3d8b52879c87c27174535c71e2e55d95bca7deebaf`
      (remplacé par l'APK du lot suivant, voir plus haut)

## Vérifications émulateur `lm26` (lot Photos / Kodi / RSS)

- Photos : tap simple sans effet ; double-clic ouvre le plein écran ;
  swipe droit→gauche passe à la photo suivante (rouge→vert) et inverse
  (vert→rouge) ; rotation vers paysage : viewer resté ouvert sur la même
  photo (1920×1080 vérifié) ; rotation retour : encore ouvert, même photo ;
  swipe en paysage fonctionne aussi (les premiers échecs venaient du départ
  du geste pile sur le bouton « Next », artéfact de test) ; flèche Next
  fonctionne en paysage.
- Kodi (2 instances injectées dans les prefs) : à l'ouverture, liste
  « Choisissez à quel Kodi se connecter » avec Salon/10.0.2.2:8080 et
  Chambre/10.0.2.2:9080, sans tentative de connexion ; tap Chambre →
  télécommande (unreachable, pas de serveur sur 9080, attendu) ; bouton nom
  → retour picker ; rotation : reste sur la télécommande ; redémarrage à
  froid → picker représenté ; `selected_id` persisté.
- RSS : 3 articles chargés (feed.xml + atom.xml du mock local) ; Enregistrer
  sans changement → articles rechargés (avant le correctif : liste restée
  vide) ; suppression des 2 flux + Enregistrer → « No feed configured yet. »
  stable, aucun article fantôme après 5 s ; ré-ajout d'un flux → articles
  revenus.
- Note : l'UI de l'émulateur est en anglais ; les chaînes FR sont posées
  (`kodi_choose_instance` etc.).

## Lots précédents (terminés)

## Lot Musique (vue unique) + fond d'écran EXIF

### Demandes

1. [x] Page Musique : la vue Fichiers devient la vue unique — la vue
      Bibliothèque (MediaStore) est supprimée (retour utilisateur : « je ne
      vois pas l'intérêt de la vue musique ») ; recherche récursive sur tout
      l'arbre `Music` ; lignes de dossier alignées sur la grille des pistes
      (place de la case à cocher réservée)
2. [x] Fond d'écran photo « pas redimensionné pour prendre toute la taille
      de l'écran » : symptom confirmed by the user as « image de travers /
      très zoomée » → EXIF orientation ignored by `BitmapFactory`. Fix in
      `decodeWallpaper` (`applyExifOrientation`, plateforme `ExifInterface`,
      warning suppressed in-file instead of adding androidx.exifinterface).
      Verified on the emulator with a landscape JPEG tagged `Rotate 90 CW`:
      rendered upright and full-screen.

## Étapes (lot Musique, suite)

- [x] `Music.kt` réécrit : plus de MediaStore ; listage de répertoire +
      `searchAudioFiles` (Balayage complet de l'arbre, limite 200) ; le
      lecteur/fichier/playlists inchangés ; `playFrom(items, item)` remplace
      `playFile` (file = liste visible, départ à la piste)
- [x] `MusicPage.kt` réécrit : une seule vue ; en-tête chemin + flèche ;
      Retour : recherche → efface, sinon remonte ; sous-titre du dossier dans
      les résultats de recherche ; lignes de dossier alignées (Spacer 48 dp)
- [x] Chaînes `view_files`/`view_library` supprimées (EN + FR)
- [x] Compilation `assembleDebug`
- [x] `lintDebug` : 6 erreurs préexistantes, 54 avertissements, rien sur
      Music.kt/MusicPage.kt
- [x] Vérifications émulateur `lm26` (voir ci-dessous)
- [x] README / MIGRATION à jour
- [x] APK + SHA-256 dans `out/`

## Vérifications émulateur (après réécriture)

- Racine par défaut = navigateur de fichiers : `Album`, `Album Deux`,
  Chanson 1/2 (mp3), Racine (wav) ; plus de bouton de bascule (seuls
  Synchroniser + Playlists restent).
- Navigation `Album` → `CD` : les 14 OGG listés avec durée ; chemin
  « Album/CD » affiché ; plus aucun back à la racine.
- Lecture : bouton Play de `piste 03` → file 14 pistes, départ 3/14 ; avance
  automatique 1/14 → 2 → 3 → 4 constatée en sondant l'UI ; Stop + vider OK.
- Recherche récursive : « piste » depuis n'importe quel dossier trouve les
  OGG de `Album/CD` avec sous-titre `piste 01.ogg · Album/CD` ; « profond »
  trouvé à deux niveaux (`Profond.wav · Album Deux/CD2`).
- Tout sélectionner à la racine : 3 pistes ajoutées à la file (14 → 17) ;
  désélection OK ; compteur « 0 tracks » après purge.
- Alignement : dossier `Album` et piste `Chanson 1` au même x (263 px) —
  icônes et titres sur la même colonne que les cases à cocher.

## Notes

- Rien n'est commité ni poussé. Version inchangée (0.15.2 / versionCode 28).
- Fichiers de test sur l'émulateur : `/sdcard/Music/` (WAV, MP3, OGG générés)
  + `/sdcard/bg_wide.png` (fond d'écran de test, barre SMPTE 2400×1300, posé
  via prefs `launcher_wallpaper` injectées avec `run-as`).
- Les playlists enregistrées avant ce lot utilisaient des URI `content://` ;
  les nouvelles utilisent `file://`. Les deux se lisent dans la même file ;
  une ancienne playlist peut devenir invalide si la base média est purgée.
- SHA-256 publié à l'époque :
  `d6aa7f8e8610118613a0a69778c6e2a6d495e200ffb0dc8dd8fd5e985f15274d`
  (remplacé par l'APK du lot Photos / Kodi / RSS, voir plus haut).
