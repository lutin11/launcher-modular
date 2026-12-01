# Android — état d'avancement

Fichier de reprise en cas d'interruption. Mis à jour à chaque étape.

## Demandes en cours (lot dialogue Kodi / liste par défaut / performance Photos)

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
