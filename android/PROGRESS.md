# Android — état d'avancement

Fichier de reprise en cas d'interruption. Mis à jour à chaque étape.

## Demandes en cours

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
- SHA-256 publié :
  `d6aa7f8e8610118613a0a69778c6e2a6d495e200ffb0dc8dd8fd5e985f15274d`.
