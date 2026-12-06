# Validation des paquets — pages et widgets

> Fichier de suivi tenu à jour au fil de l'exécution (créé le 2026-11-27).
> Il liste tout ce qui doit être contrôlé, pour chaque paquet, et consigne les
> écarts constatés. Les nouvelles fonctionnalités demandées (calendrier
> Nextcloud, page de prise de notes) sont suivies en §6.

## 0. Périmètre et méthode

| Paquet | Artefact | Environnement de test |
|---|---|---|
| `.click` | artefacts CI `Launcher-modular_<framework>_<arch>` | appareil Ubuntu Touch **ou** `clickable desktop` (même pile Lomiri, `isTouch=false`) |
| `.deb` | `out/launchermodular-2.5.0-Linux.deb` | conteneur `ubuntu:24.04` neuf, installation par `apt` |
| AppImage | `out/Launcher_Modular-2.5.0-x86_64.AppImage` | hôte (Mageia 10, X11 `:3`) |
| `.rpm` | `out/launchermodular-2.5.0-<release>.mga10.x86_64.rpm` | Mageia 10, installation locale |

Méthode : lancement réel du paquet, capture d'écran par page/widget (`tools/debug/xgrab.py`),
interactions par événements X (`tools/debug/xact.py`), journal applicatif
(stdout) pour les erreurs QML. Une capture est forcée par un redimensionnement
±1 px (les `XGetImage` peuvent être périmées).

Légende : ✅ conforme · ⚠️ écart constaté · ❌ cassé · ⏳ à tester · ➖ non applicable
(module/provider absent, page ou widget retiré par `PageRequirements.js`)

Contrôles par page : affichage, style, icônes, navigation/entrées, page de
réglages associée. Par widget : affichage, style, icônes, interaction, mise à
jour des données.

## 0bis. État consolidé au 2026-11-29

Cette section corrige les affirmations devenues fausses ou incomplètes. Le
tableau des sections suivantes reste un **journal de contrôle** : une coche
`✅` ne vaut pas validation du build courant.

### Cibles

- Ubuntu Touch / Lomiri (`.click`) et bureaux Linux (`.deb`, `.rpm`,
  `.AppImage`). Pas de cible Google Play/F-Droid : le port Android est un
  projet distinct, hors de ce dépôt.
- Référence QML : Qt 5.15 / Lomiri.Components 1.3 ; aucune dépendance QML
  nouvelle sans vérification de disponibilité sur le framework cible.

### Travail réalisé

- Lisibilité des libellés des réglages Home : forçage du thème sombre et
  couleurs de texte explicites sur les anciens `ListItem`.
- Fond des pages : modes système, fond embarqué, image personnalisée et
  « no wallpaper » ; détection du fond de bureau (KDE/Plasma, Xfce, LXQt,
  GNOME/Cinnamon/MATE) dans `MySettings`.
- Opacité du fond : le voile de couleur reste dessiné sans image et son
  opacité est réglable (`Background opacity`).
- Packaging : RPM `2.5.0-3` installé, spec passée à `2.5.0-4` ; `out/`
  contient l'AppImage et le `.deb` avec le correctif d'opacité.

### Corrections et limites

- **Le mode « No wallpaper » n'est pas une transparence de fenêtre.** La
  fenêtre est bien ARGB, mais le `Page`/`MainView` de Lomiri peint un fond
  opaque ; le bureau ne peut pas apparaître à travers sans remplacer ce style
  (chantier séparé). Le curseur règle le voile de couleur, pas la transparence
  réelle. Le libellé « transparent » a été remplacé par « No wallpaper » dans
  l'UI et les docs.
- Le RPM `out/launchermodular-2.5.0-2.mga10.x86_64.rpm` est **obsolète** : il
  contient le même QML que le `-1`. Seul le `-3` installé contient les modes.
- Le `-4` de `out/` contient le premier pilote de réglages (Picture), mais le
  `-4` installé est antérieur et porte le même NEVRA. Le spec est passé à
  `2.5.0-5` : le prochain RPM doit inclure Picture, Music et Videos et être
  construit depuis l'AppImage à jour de `out/`.
- L'AppImage et le `.deb` de `out/` incluent déjà Picture, Music, Videos,
  Folders, Todo et le widget Clock. Le `.deb` n'a pas été installé dans un
  conteneur propre ; l'AppImage a été lancée et les pages ont été rendues via
  un chargement direct.
- Réglages Home : option « Only show applications with an icon ». Le filtre de
  la grille a été vérifié avec la valeur activée et désactivée (les entrées
  sans icône réelle disparaissent quand il est actif). L'interaction du
  `Switch` elle-même n'a pas pu être validée par événements synthétiques.
- Le RPM `2.5.0-25` est construit dans `out/` et contient toutes les pages et
  corrections précédentes, la page TV guide XMLTV/IPTV avec sélection des
  chaînes et sources compressées, la page Kodi avec sa grille PVR, la page
  TVHeadend et le chiffrement SecureStore. Les `-4` à `-24` sont antérieurs.
- Home Settings est réorganisée en sections Applications, Search, Appearance
  et Widgets, avec cartes et descriptions. La page a été rendue et parcourue
  dans l'AppImage ; les curseurs, sélecteurs et interrupteurs s'affichent, sans
  erreur QML.
- Démarrage : `Weather` n'est plus instancié lorsque le widget est désactivé
  (ses deux `XmlListModel` lançaient des requêtes réseau au démarrage et un
  timeout retardait le premier écran) et, lorsqu'il est activé, l'URL des
  modèles n'est affectée qu'après le démarrage de la boucle d'événements. Les
  widgets Contacts/Agenda/Alarmes sont chargés uniquement s'ils sont activés
  et en asynchrone ; le lecteur musique inutilisé de `Home` est retiré ; les
  pages ne sont compilées qu'à leur activation, les voisines en asynchrone ;
  le fond d'écran est décodé en asynchrone et à la taille de la fenêtre ;
  `FastBlur` n'est rendu que si le flou est supérieur à 0 ; les icônes de la
  grille sont décodées en asynchrone à leur taille d'affichage.
- Mesure bureau (Mageia/X11, AppImage, une page Home, météo désactivée) : fin
  de chargement du premier écran ~0,18 à 0,28 s contre ~9 s avant, RSS
  ~162 Mo contre ~263 Mo. Vérifié visuellement : météo désactivée/activée,
  tous widgets masqués, flou d'arrière-plan actif, grille d'icônes. Non
  revérifié sur appareil ; les chiffres ne valent pas validation device.
- Livrables du build courant : AppImage SHA-256
  `59ca8cc687ef6e7e7c748d5c945bfd78c1de962273ef5a2e70f936d0f3337b8d`,
  `.deb` `3c4f6210d0b4ec89967fe780b3d42f6fb8ed458f26e872ca71ede6321a2efe82`,
  RPM `2.5.0-25` `d5f59fe2932b9a605533800d32c5861d0f3428cacb30557c295f4e6f1204cec2`.
  Les QML `pages/TvGuide.qml`, `pages/tvguide/Settings.qml`,
  `pages/TvHeadend.qml`, `pages/tvheadend/Settings.qml`,
  `pages/Kodi.qml` et `pages/kodi/TvGrid.qml` extraits de l'AppImage ont le
  même SHA-256 que les sources ; `TvGuide.qml` et `tvguide/Settings.qml` ont
  été revérifiés dans le paquet `-24`. Dans `-25`, `Pagemanagement.qml` et les
  quinze `icon.svg` de pages ont été vérifiés dans l'AppImage extraite.
- Fin de visite guidée : « Get started » ouvre `PagesSetup.qml`, qui propose
  les pages embarquées absentes et dont les modules sont présents. Les pages
  cochées sont ajoutées au modèle et `settings.page` est enregistré tout de
  suite. Les pages Nextcloud ajoutées ouvrent ensuite un écran de configuration
  qui pousse leur page de réglages avec `pageIndex`/`pageUid` ; le statut
  (« Nextcloud account required » / « Configured ») est relu au retour.
  Vérifié dans l'AppImage par chargement direct de l'écran et par émission du
  signal `setupRequested` : ajout de trois pages, écran de configuration,
  ouverture des réglages Nextcloud, aucun `QQmlContext` invalide. Les clics
  synthétiques sur les boutons de la carte du tutoriel ne sont pas fiables dans
  le harnais X11 : le clic réel sur « Get started » reste à valider à la main.
- Notes : barre supérieure avec titre, rafraîchissement, nouvelle note, réglages
  et bouton `?` ; lightbox Markdown ouverte à la première visite puis par `?`.
  Les exemples sont groupés par usage (les niveaux de titres partagent une
  carte, le code est en dernier), chaque carte affiche son rendu, et
  `notes/markdown.js` rend aussi les tableaux, le texte barré et la règle
  horizontale. Le voile gris de la `Dialog` est maintenant transparent tout en
  restant modal ; vérifié visuellement dans l'AppImage, les cartes sombres et
  l'arrière-plan Notes restent visibles. La fermeture écrit
  `settings.launcher_markdown_help` ; vérifié en relançant l'AppImage sur la
  même configuration : la lightbox ne se rouvre pas toute seule. Le bouton `?`
  la rouvre. Aucun avertissement QML.
- Notes, éditeur : le symbole de téléchargement a été remplacé par une action
  de rafraîchissement Nextcloud ; une bascule œil/crayon change de mode et la
  poubelle supprime la note locale puis son fichier distant si un compte est
  configuré. La suppression distante échoue proprement sans retirer la note
  locale. Les icônes absentes du thème desktop (`view`, `settings`) ont été
  remplacées par l'icône `system-settings-symbolic` et un SVG `eye.svg` local.
  Vérifié visuellement sur l'AppImage : barre de liste, trois actions de
  l'éditeur et dialogue de suppression.
- Notes, première mise en place : une note normale « Le Markdown » est créée
  si la base est vide, avec du Lorem ipsum et tous les styles (titres, listes,
  citation, lien, tableau, texte barré, règle, code). Vérifié dans l'AppImage
  avec un profil neuf : la note apparaît dans la liste et son rendu est
  complet. `settings.launcher_notes_sample` est écrit ; une fois la note
  supprimée, elle ne doit pas revenir.
- Calendrier Nextcloud : `NextcloudCalendarModel` enregistre un instantané JSON
  des événements dans `settings.nextcloudCalendarCacheJson`, indexé par
  URL/utilisateur et restauré à la configuration des comptes. La page dispose
  donc de ses anciens événements avant la fin de `refresh()` ; un échec réseau
  ne remplace plus le modèle par une liste vide. Test desktop avec un cache
  injecté et un serveur injoignable : l'événement en cache s'affiche encore en
  vue Jour, avec le message d'erreur réseau. Serveur CalDAV réel non rejoué.
- Retour Home : seule l'entrée réelle de Home est gardée active (pas son clone
  circulaire). Une première tentative gardait aussi le clone : deux Home
  actives superposaient leurs widgets, ce qui donnait l'impression d'un
  démarrage figé ; le clone est exclu. Test desktop avec la configuration
  utilisateur à plusieurs pages : plus de superposition et retour Home sans
  rechargement perceptible. À confirmer sur appareil.
- Pages TV guide et Kodi : ajout dans `pages/` et dans le catalogue de fin de
  tutoriel, avec icônes et pages de réglages. La grille TV a été vérifiée avec
  un serveur XMLTV/IPTV simulé (2 chaînes, programmes, en-tête horaire) et la
  grille PVR Kodi avec un serveur JSON-RPC simulé (chaînes, programmes). Les
  actions Regarder/Enregistrer compilent mais n'ont pas été validées contre un
  vrai backend PVR. À valider avec de vrais serveurs et sur appareil.
- Page TVHeadend séparée : grille EPG et onglet enregistrements testés avec un
  serveur TVHeadend simulé (`/api/epg/events/grid`, `grid_upcoming`,
  `grid_finished`), programmation par `create_by_event` et suppression par
  `idnode/delete` câblées. Les endpoints DVR n'ont pas été validés contre un
  vrai TVHeadend.
- TV guide Internet : fichier XMLTV réel d'Open-EPG (`france.xml`, 13 Mo,
  591 chaînes, 50 690 programmes) servi localement, sélection de 4 chaînes,
  grille et fiches programme vérifiées. Les variantes `.xml`, `.xml.gz` et
  `.zip` ont été testées avec un petit fichier de 3 chaînes. La fenêtre se
  déplace par pas de la durée configurée, le bouton `Now` revient à l'heure
  courante et un message s'affiche hors des données disponibles. La liste des
  591 chaînes se charge dans les réglages avec recherche et cases à cocher.
  L'URL Open-EPG n'a pas été testée en direct depuis l'application.
- `XmltvHelper` : décompression gzip/zip et cache XML local, dépendance zlib
  ajoutée à `clickable.yaml`. Le cache est rafraîchi après six heures ; la
  page peut l'utiliser hors ligne. À valider sur appareil.
- Page management : les icônes de pages ont été recadrées via leur `viewBox`
  pour occuper la même dimension optique (environ 30 px dans un emplacement
  de 4 gu). Vérifié sur desktop dans le dialogue « Choose a page » ; les
  icônes Calendar, Clock, Folders, Home, Kodi, Music et les suivantes sont
  alignées. Les pages personnalisées gardent l'icône fournie par l'utilisateur.
- Sécurité : `SecureStore` chiffre les mots de passe en AES-256-GCM avec une
  clé locale 0600. Vérifié sur desktop : `nextcloudPassword`, les clés
  `kodiPassword` (et l'ancien `tvheadendPassword` éventuel) et les mots de passe de
  `nextcloudAccountsJson` sont écrits avec le préfixe `enc:v1:` et relus en
  clair par `getPageConfig()`. Migration des anciennes valeurs claires au
  démarrage et des anciennes données de page. Le fichier de clé reste local :
  la protection est au repos, pas contre un attaquant pouvant lire tout le
  profil.
- Le tableau de validation n'a pas été rejoué intégralement sur le build
  courant ; les mentions de tests device restent à faire.

### Pratiques retenues

- Ne pas mélanger `dnf` et `urpmi` sur l'hôte ; utiliser `urpmi` dans le
  conteneur Mageia jetable.
- Même NEVRA : incrémenter `Release` pour un nouveau contenu, ou installer
  avec `rpm -Uvh --replacepkgs --replacefiles`; vérifier ensuite
  `rpm -q --dump` (taille + hash du fichier attendu).
- Tester l'AppImage extraite sous X11 (`DISPLAY=:3`, `QT_QPA_PLATFORM=xcb`),
  avec `tools/debug/xgrab.py` / `xact.py`, et lire le journal QML. Ne pas
  confondre test desktop et validation sur appareil.
- Ne pas lancer `sudo` ni installer de paquet sans autorisation ; les builds
  se font dans les conteneurs prévus.

## 1. Pages (12)

Chaque page a sa page de réglages `pages/<nom>/Settings.qml`, atteinte par
l'engrenage de la page (en haut à droite) ou par « Gérer les pages » → carte de
la page.

| # | Page | Page de réglages | .click | .deb | AppImage | Points à contrôler |
|---|---|---|---|---|---|---|
| 1 | `Home.qml` | `home/Settings.qml` | ⏳ | ✅ | ⏳ | grille d'apps, icônes réelles, recherche, favoris, lancement d'app |
| 2 | `Calendar.qml` | `calendar/Settings.qml` | ⏳ | ➖ | ⏳ | QtOrganizer : mois/semaine, navigation, événements, apparence |
| 3 | `Clock.qml` | `clock/Settings.qml` | ⏳ | ⚠️ | ⏳ | horloge plein écran, sortie du plein écran, polices DSEG |
| 4 | `Folders.qml` | `folders/Settings.qml` | ⏳ | ✅ | ⏳ | Lomiri.Thumbnailer + Content : liste, miniatures, ouverture |
| 5 | `Music.qml` | `music/Settings.qml` | ⏳ | ✅ | ⏳ | QtMultimedia + SystemInfo : onglets, lecture, playlists, pochettes |
| 6 | `NextcloudFolders.qml` | `nextcloudfolders/Settings.qml` | ⏳ | ⚠️ | ⏳ | URL/identifiants, navigation WebDAV, téléchargement |
| 7 | `Picture.qml` | `picture/Settings.qml` | ⏳ | ⚠️ | ⏳ | galerie, miniatures, plein écran, tri |
| 8 | `Rss.qml` | `rss/Settings.qml` | ⏳ | ✅ | ⏳ | flux, ajout par Entrée, articles, marquage lu |
| 9 | `Todo.qml` | `todo/Settings.qml` | ⏳ | ✅ | ⏳ | ajout par Entrée, coche, suppression, persistance |
| 10 | `Videos.qml` | `videos/Settings.qml` | ⏳ | ✅ | ⏳ | liste, miniatures, lecture, plein écran |
| 11 | `Notes.qml` *(nouveau)* | `notes/Settings.qml` | ⏳ | ✅ | ⏳ | liste, création, édition, aperçu Markdown, persistance |
| 12 | `NextcloudCalendar.qml` *(nouveau)* | `nextcloudcalendar/Settings.qml` | ⏳ | ✅ | ⏳ | vues Jour/Semaine/Mois/Année, synchro CalDAV, CRUD, dialogue |

## 1bis. Écrans annexes (hors liste des pages)

Atteints depuis la barre de configuration, l'en-tête ou les réglages.

| Écran | Accès | .click | .deb | AppImage | Points à contrôler |
|---|---|---|---|---|---|
| `Settings.qml` | barre → Configurer le lanceur | ⏳ | ⏳ | ⏳ | tous les réglages, sections, contrôles |
| `Pagemanagement.qml` | barre → Gérer les pages | ⏳ | ⏳ | ⏳ | cartes, ajout/suppression/réordonnancement, dialogue de sélection |
| `Help.qml` | barre → Aide | ⏳ | ⏳ | ⏳ | textes, bouton **Diagnostic** (T4) |
| `ChangeLogs.qml` | premier lancement / À propos | ⏳ | ⏳ | ⏳ | contenu, retour |
| `Autostart.qml` | barre → Démarrage automatique | ⏳ | ⏳ | ⏳ | activation, entrée `.desktop` créée |
| `Translators.qml` | À propos | ⏳ | ⏳ | ⏳ | liste, style |
| `ImportPage.qml` / `GlobalImportPage.qml` | Content Hub | ➖ | ➖ | ➖ | dépend de `content-hub` (non testable hors Lomiri) |
| Dialogue `Diagnostic` | Aide → Diagnostic | ⏳ | ⏳ | ⏳ | contenu visible (F6) |

## 2. Widgets (10)

Affichés sur `Home` selon `launchermodular.settings.widgetVisible*` et les
capacités `Platform` (les widgets contacts/agenda sont retirés si le module ou
le provider manque).

| # | Widget | Condition d'affichage | .click | .deb | AppImage | Points à contrôler |
|---|---|---|---|---|---|---|
| 1 | `Clock.qml` | `widgetVisibleClock` (défaut oui) | ⏳ | ⏳ | ⏳ | heure/date, fuseau, style, clic → réglages |
| 2 | `Weather.qml` | `widgetVisibleWeather` (défaut non) | ⏳ | ⏳ | ⏳ | API OpenWeatherMap, icônes météo, prévisions |
| 3 | `Alarm.qml` | `widgetVisibleAlarm` | ⏳ | ⏳ | ⏳ | prochaine alarme, clic → application Horloge |
| 4 | `Lastcall.qml` | `widgetVisibleLastcall` + `Lomiri.History`/`Contacts` | ⏳ | ⏳ | ⏳ | historique, clic rappel/message |
| 5 | `Lastmessage.qml` | `widgetVisibleLastmessage` + modules | ⏳ | ⏳ | ⏳ | derniers messages, filtres, clic |
| 6 | `Event.qml` | `widgetVisibleEvent` + QtOrganizer/provid. | ⏳ | ⏳ | ⏳ | prochains événements, clic agenda |
| 7 | `Calculator.qml` | toujours (`CalculatorHelper`) | ⏳ | ⏳ | ⏳ | saisie, résultat, style |
| 8 | `FavoriteApp.qml` | toujours | ⏳ | ⏳ | ⏳ | grille des favoris, icônes, lancement |
| 9 | `SearchContact.qml` | QtContacts + provider | ⏳ | ⏳ | ⏳ | recherche, appel/message |
| 10 | `FavoriteContact.qml` | QtContacts + provider | ⏳ | ⏳ | ⏳ | contacts favoris, icônes, actions |

## 3. Contrôles transverses

| # | Contrôle | .click | .deb | AppImage | Remarque |
|---|---|---|---|---|---|
| T1 | Style général (QQC2 + Lomiri) cohérent entre paquets | ⏳ | ⏳ | ⏳ | le style QQC2 vient de l'environnement (Suru sur UT, Fusion ailleurs) |
| T2 | Icônes `Icon { name: … }` (retour, suppression, réglages…) | ⏳ | ✅ | ✅ | `image://theme/<nom>` vide hors session Lomiri → 40 icônes collectées dans `hicolor` ; chevron de retour vérifié dans le `.deb` et l'AppImage |
| T3 | Icônes d'application (fichiers) | ✅ | ✅ | ✅ | résolues par `AppHandler.resolveThemedIcons()` |
| T4 | Bouton « Diagnostic » (page Aide) : contenu visible | ⏳ | ✅ | ⏳ | corrigé (hauteur + couleur liée au thème), vérifié dans le `.deb` |
| T5 | Détection des applications installées | ⏳ | ✅ | ✅ | 335 entrées (hôte), 181 icônes résolues |
| T6 | Lancement d'une application | ⏳ | ✅ | ✅ | `gio launch` (AppImage), `gtk-launch` (conteneur sans `gio`) |
| T7 | Ajout d'un flux RSS par Entrée | ⏳ | ✅ | ✅ | + pilote SQLite manquant dans l'AppImage (corrigé) |
| T8 | Polices (DSEG7, Monospace du diagnostic) | ⏳ | ⏳ | ⏳ | police embarquée dans `fonts/` |
| T9 | Barre de configuration (ouverture, paysage) | ⏳ | ⏳ | ⏳ | correction « Item » à revalider dans les 3 paquets |

## 4. Constats déjà établis

| Réf | Constat | État |
|---|---|---|
| F1 | L'AppImage ne contenait pas `usr/plugins/sqldrivers/libqsqlite.so` : ajout d'un flux RSS impossible (`Driver not loaded`) | **corrigé** dans `packaging/desktop/build-appimage.sh`, revérifié |
| F2 | L'AppImage n'embarque que le thème `hicolor`, sans `index.theme`, et pas Suru : icônes `image://theme/…` vides | **corrigé** : 40 icônes collectées, `index.theme` généré, `XDG_DATA_DIRS` posé par `AppRun` (à revérifier après rebuild) |
| F3 | Le `.deb` ne dépend pas d'un thème d'icônes (`suru-icon-theme`) : icônes vides sur une machine sans thème Lomiri | **corrigé** : icônes collectées installées dans `share/icons/hicolor` (le thème hicolor du système les énumère) |
| F4 | `launchermodular.settings.rssFeedChanged` n'existe pas (erreur QML après ajout d'un flux) | préexistant, listé dans `KNOWN_ISSUES.md` |
| F5 | Le lanceur s'affiche lui-même comme application dans la grille desktop | préexistant, cosmétique |
| F6 | Dialogue « Diagnostic » : contenu non visible (`TextEdit` sans `height`, donc `contentHeight` = 0) **et** texte blanc sur le fond clair du dialogue | **corrigé** (`height: contentHeight` + `Theme.palette.normal.backgroundText`) et **vérifié dans le `.deb`** : la liste complète s'affiche |
| F7 | Éditeur de notes : boucle de liaison (`TextArea.height` lié à `contentHeight`) | **corrigé** : hauteur liée à `implicitHeight`, qui ne dépend pas de la hauteur |
| F8 | Outillage de test : les listes des popups Lomiri ne défilent pas avec XTEST ; `XSendEvent` (`sdrag`) fonctionne. La saisie clavier synthétique est peu fiable dans le conteneur en rendu logiciel | consigné, contourné quand possible |
| F9 | Page Calendrier Nextcloud : `Button { color: … }` n'existe pas dans Lomiri.Components 1.3 → la page ne se chargeait pas | **corrigé** : barre de modes en rectangles stylés |
| F10 | En-têtes HTTP perdus entre QML et le singleton (`Depth` absent du PROPFIND) | **corrigé** : les en-têtes sont passés sous forme de chaîne « Nom: valeur », découpée dans le singleton |
| F11 | Le `XMLHttpRequest` de QML refuse la méthode `REPORT` (« Unsupported HTTP method type »), indispensable au CalDAV | **corrigé** : `NetworkHelper.sendRequest()` (QNetworkAccessManager), l'ajout passe par le plugin |
| F12 | Boucles de liaison sur les `Repeater`/`ListView` alimentés par un tableau JS recalculé par une fonction | **corrigé** : un `ListModel` par vue, rempli explicitement |
| F13 | Harnais d'audit : l'injection de la page dans la configuration était ignorée (`firstRunNew=true` remet la liste à zéro) et le QML généré était écrit hors du chemin monté (`PAGENAME` non remplacé) | **corrigé côté harnais** : `firstRunNew=false` forcé, fichier généré au bon endroit |

## 5. Décisions de cadrage (validées le 2026-11-27)

1. **Thème d'icônes** : embarquer uniquement les icônes réellement utilisées
   (`packaging/desktop/collect-icons.py`), pas le thème complet, pour garder les
   paquets légers. Réalisé pour le `.deb` (install CMake dans
   `share/icons/hicolor`) et l'AppImage (`index.theme` généré + `XDG_DATA_DIRS`
   dans `AppRun`).
2. **Style QQC2** : non tranché ; le style des contrôles Qt Quick Controls 2
   vient de l'environnement (Suru sur UT, Fusion ailleurs). À documenter, sauf
   demande contraire.
3. **Calendrier Nextcloud** : vues **Jour, Semaine, Mois, Année** et CRUD complet
   (créer, modifier, supprimer) sur le calendrier choisi, via CalDAV.
4. **Widget Événement** : les événements Nextcloud **s'ajoutent** à ceux de
   l'agenda système (QtOrganizer), fusion et tri.
5. **Notes** : stockage **local uniquement** (comme Todo), rendu Markdown par
   **bascule édition / aperçu** (`Text.MarkdownText`).

## 6. Nouvelles fonctionnalités demandées

### 6.1 Page Calendrier Nextcloud

- [x] Spécification validée (vues jour/semaine/mois/année, CRUD complet, fusion widget)
- [x] Client CalDAV (`nextcloudcalendar/CalDav.js` : PROPFIND, REPORT, PUT, DELETE, parse/génération iCalendar) — **tests unitaires node : tous les cas OK**
- [x] Requêtes HTTP par `NetworkHelper.sendRequest` (QNetworkAccessManager) : le XHR de QML refuse `REPORT`
- [x] Modèle partagé `nextcloudcalendar/NextcloudCalendarModel.qml` (liste des calendriers, synchro, CRUD, `upcoming()` pour le widget)
- [x] Vues jour / semaine / mois / année avec navigation
- [x] Création / modification / suppression d'événement (dialogue + confirmation)
- [x] Fusion dans `Event.qml` (événements système + Nextcloud, triés)
- [x] Réglages de la page (compte, liste des calendriers, synchronisation) + réglages `nextcloudCalendarHref`/`Name` dans `Main.qml`
- [x] Icône de page (`nextcloudcalendar/assets`)
- [x] Validation d'intégration contre le serveur mock : PROPFIND → REPORT → événement affiché (Mois et Jour), dialogue d'édition prérempli
- [x] CRUD complet validé **hors interface** contre le mock (harnais `qmlscene` pilotant le modèle) : lecture, création (`PUT` 201, `If-None-Match`), relecture, modification (`PUT` 201, `If-Match`), suppression (`DELETE` 204), relecture vide
- [ ] Les boutons des dialogues Lomiri n'acceptent pas les clics synthétiques (F8) : le CRUD est prouvé au niveau modèle, pas par l'interface
- [ ] Validation contre un vrai serveur Nextcloud
- [ ] Tests `.deb` / AppImage / `.click`

### 6.2 Page de prise de notes (Markdown)

- [x] Spécification validée (stockage local, bascule édition/aperçu)
- [x] Modèle local `notes/NotesModel.qml` (LocalStorage : liste, création, mise à jour, suppression)
- [x] Page `Notes.qml` (liste, bouton « New note », état vide)
- [x] Éditeur `notes/NoteEditor.qml` (titre, corps Markdown, aperçu par bascule, suppression confirmée, sauvegarde à la sortie)
- [x] Rendu Markdown `notes/markdown.js` (titres, listes, gras/italique, code, liens, citations) — **écrit pour Qt 5.12**, `Text.MarkdownText` n'existant pas dans cette version ; HTML échappé, liens limités à http/https/mailto (7/7 cas de test)
- [x] Page de réglages `notes/Settings.qml` (explication + suppression de toutes les notes)
- [x] `PageRequirements.js` : `Notes.qml` exige `QtQuick.LocalStorage`
- [x] Icône de page (`notes/assets/icon.svg`, `page.png`)
- [ ] Test runtime : création, édition, aperçu Markdown, persistance, suppression
  - page et éditeur **affichés** dans le `.deb` (captures) ;
  - boucle de liaison trouvée puis corrigée (F7) ;
  - saisie clavier synthétique non fiable dans le conteneur en rendu logiciel
    (F8) : la création/édition réelle reste à valider à la main ou sur appareil.
- [ ] Tests `.deb` / AppImage / `.click`

## 7. Journal de progression

- **2026-11-28** — **Paquet RPM pour Mageia** : ajout de
  `packaging/rpm/launchermodular.spec` et
  `packaging/desktop/build-rpm.sh`. Mageia ne fournissant pas les modules QML
  Lomiri, le RPM installe le **runtime autonome de l'AppImage** sous
  `/opt/launchermodular`, avec un lanceur `/usr/bin/launchermodular`, une
  entrée `LauncherModular.desktop` et l'icône hicolor. `AutoReqProv` est
  désactivé (les bibliothèques embarquées ne doivent pas être recherchées
  chez Mageia) ; les dépendances explicites couvrent bash/glibc/C++,
  X11/GL/EGL, freetype, GLib et GStreamer (libav en `Recommends`, car il est
  dans le dépôt tainted). Construit avec `mageia:10` et testé : installation
  `dnf`, fichiers et entrée desktop présents, l'application démarre
  (`Font to load`, puis le crash offscreen attendu dans le conteneur, comme
  pour le test de l'AppImage).


- **2026-11-28** — **Chemins de dossiers Musique/Images/Vidéos** : les trois
  réglages utilisent la même présentation — libellé blanc de section, puis une
  ligne de 4,5 gu avec `LauncherTextField` et l'icône de sélection (et le
  bouton de réinitialisation pour la musique). Les anciens encadrés
  `searchBar`/`musicFolderBar`/`videoFolderBar` et le titre redondant « Music
  folder » sont supprimés.
- **2026-11-28** — **Redimensionnement de l'horloge** : la page Horloge
  calculait sa police à partir de `Screen.width/Screen.height` et écrasait la
  liaison avec le réglage `clockFontSize`, donc le curseur de taille ne
  changeait plus l'horloge et le redimensionnement de la fenêtre n'était pas
  pris en compte. `fittedFontSize` est maintenant une liaison qui dépend du
  réglage, de la largeur et de la hauteur de la page : le curseur agit et la
  police s'adapte quand la fenêtre change de taille.


- **2026-11-28** — **Contraste des Select** : les listes déroulantes de Lomiri
  (`OptionSelector`, `ItemSelector`) ont un fond gris clair sur le thème
  Ambiance, alors que leurs libellés forçaient un texte blanc en HTML : blanc
  sur gris. Les balises `<font color="#ffffff">` ont été retirées des modèles
  et des lignes `Standard` de toutes les pages de réglages (Home, horloge,
  widgets météo/appels/messages/contact, applications favorites) : les
  libellés reprennent la couleur de texte du thème (foncé sur gris clair,
  blanc sur SuruDark). Les en-têtes de section restent blancs sur le fond
  sombre de la page.
- **2026-11-28** — **Images WebP** : `FolderListModel` de la page Images
  accepte `*.webp` (et les extensions en majuscules) ; le `.deb` dépend de
  `qt5-image-formats-plugins` (plugin WebP du système) et l'AppImage embarque
  déjà `libqwebp.so`.


- **2026-11-28** — **Champs de saisie homogènes** : ajout de
  `LauncherTextField` et `LauncherTextArea` (fond sombre, texte blanc,
  placeholder gris clair, bordure orange au focus, sélection orange,
  sélection à la souris, hauteur tactile 4.5 gu). Les champs des pages et des
  réglages (calendrier, Nextcloud, notes, RSS, musique, vidéos, images,
  widgets, recherche, tâches) utilisent ces composants ; les champs posés sur
  le fond du lanceur gardent un fond transparent et la couleur de texte
  configurée. Le corps de l'éditeur de notes reste transparent (`flat`).
  Les `OptionSelector` conservent leur texte clair sur les pages sombres.
- **2026-11-28** — **Entrée .desktop desktop** : pour les installations
  desktop (`.deb`, AppImage), le fichier installé s'appelle
  `LauncherModular.desktop` (le paquet click garde
  `launchermodular.desktop`) et `QGuiApplication::setDesktopFileName()` est
  défini sur les sessions desktop, pour que le compositeur associe la fenêtre
  à son icône. `StartupWMClass` est ajouté pour X11.


- **2026-11-28** — **AppImage : page Images vide** : la page utilisait partout
  `image://thumbnailer/`, fournisseur qui dépend du service D-Bus
  `com.lomiri.Thumbnailer`, absent sur les postes de bureau (les logs
  affichaient « The name com.lomiri.Thumbnailer was not provided by any
  .service files »). Sur desktop, les images sont maintenant chargées avec des
  URL `file://` encodées segment par segment ; Ubuntu Touch garde le
  thumbnailer. `sourceSize` reste utilisé pour un décodage à la taille
  d'affichage.


- **2026-11-28** — **Notes : erreurs 423 (Locked)** : Nextcloud renvoie 423
  lorsqu'une note est verrouillée par son éditeur web (Text/Office) ou par
  l'application Notes. `NextcloudNotes` réessaie maintenant MKCOL et PUT deux
  fois après 1,5 s (le verrou est souvent transitoire), puis continue avec les
  autres notes ; le message d'erreur explique qu'il faut fermer la note dans
  Nextcloud avant de resynchroniser. Vérifié avec un serveur simulé qui renvoie
  423 au premier PUT : la deuxième tentative réussit et la synchro se termine.


- **2026-11-28** — **Notes : synchronisation bidirectionnelle** : la
  synchronisation liste le dossier Nextcloud (PROPFIND, `getlastmodified`),
  télécharge les fichiers `.md` plus récents que la note locale ou absents,
  puis envoie les notes locales plus récentes ou absentes du serveur (le plus
  récent gagne, tolérance de 2 s). Les fichiers sont appariés par
  `remote_name` (nouvelle colonne SQLite, migration automatique) puis par le
  suffixe `(n° note)` ; un fichier distant inconnu crée une note locale. Le
  nom distant est mémorisé après chaque envoi (y compris l'envoi manuel de
  l'éditeur). Le glissement vers le bas et le bouton « Synchronise now »
  utilisent cette boucle ; la progression distingue téléchargement et envoi.
- **2026-11-28** — **Réglages Notes alignés sur ceux du calendrier** :
  sections Notes / Nextcloud / Notes locales, titres et sous-titres identiques,
  cartes pour les destinations (case cochée) et pour l'envoi automatique,
  panneau encadré pour le dossier, boutons pleine largeur et suppression en
  rouge. Le titre de la page devient « Notes settings ».


- **2026-11-28** — **Éditeur de note : `TextArea.Wrap`** : `TextArea` est
  importé via l'alias `QControls`, donc l'énumération `TextArea.Wrap` était
  indéfinie (avertissement « Unable to assign [undefined] to int »). Remplacée
  par `TextInput.Wrap`, l'énumération de QtQuick.


- **2026-11-28** — **Notes : synchro par glissement** : sur la page Notes, un
  glissement vers le bas en haut de la liste (dépassement négatif de
  `contentY`, `boundsBehavior: DragAndOvershootBounds`) déclenche l'envoi de
  toutes les notes vers la destination Nextcloud choisie dans les réglages.
  Une icône « sync » en haut à droite fait la même chose, un bandeau affiche
  la progression ou l'erreur, et le bouton des réglages « Send all notes now »
  utilise désormais la même boucle `NextcloudNotes.syncNotes()`.


- **2026-11-28** — **Notes : champ dossier** : le champ « Folder » reprend le
  format des champs de connexion du calendrier — panneau sombre encadré, label
  blanc au-dessus, `QControls.TextField` avec le rendu par défaut du thème (plus
  de couleur de texte forcée qui le rendait illisible).


- **2026-11-28** — **Notes : erreur `onEditingFinished`** : dans les réglages,
  `TextField` était non qualifié et résolvait vers le `TextField` de
  Lomiri.Components (dernier import), qui n'a pas `editingFinished` ; le champ
  du dossier utilise maintenant explicitement `QControls.TextField`
  (`import QtQuick.Controls 2.2 as QControls`) et enregistre à chaque
  modification de texte, avec un garde `loadingSync` pour ne pas écraser la
  configuration pendant l'initialisation.


- **2026-11-28** — **Vue semaine en grille** : la vue semaine n'est plus une
  liste de sept colonnes d'événements mais une grille horaire : en-tête des
  jours (semaine du lundi au dimanche, jour courant accentué), bandeau
  « Toute la journée » pour les événements sans heure, puis grille 24 h avec
  gouttière des heures au format local et blocs d'événements dont la hauteur
  suit la durée. Défilement vertical, positionnement initial vers 7 h ;
  clic sur un bloc ouvre l'événement, clic sur un jour ouvre la vue jour.
  `eventsForDay()` prend désormais les événements qui **chevauchent** la
  journée (événements sur plusieurs jours et journée entière). Le libellé de
  la semaine affiche la plage de dates.


- **2026-11-28** — **Réglages du calendrier Nextcloud : mise en page** : la page
  est réorganisée en quatre sections lisibles — **Comptes**, **Connexion**,
  **Calendriers**, **Événements** — avec des titres, des sous-titres et des
  cartes à fond légèrement contrasté. Les comptes sont des lignes avec icône,
  identifiant, URL et chevron ; le bouton « Add an account » est seul sous la
  liste. La connexion s'ouvre dans un panneau encadré (champs empilés, boutons
  Paste/effacer, bouton vert « Save and load calendars », bouton « Close »,
  suppression en rouge en bas). Les calendriers sont des lignes à case cochée,
  avec un bouton « Load calendars » séparé et un statut sous celui-ci ; les
  événements ont leur propre bouton « Synchronise now ».


- **2026-11-28** — **Calendrier : dates et clic** : la date de fin ne peut plus
  précéder la date de début (`ensureEndAfterStart()` au choix d'une date, à la
  fin d'édition d'une heure et lors du passage « Toute la journée », qui place
  la fin au lendemain). Les champs de date ISO sont remplacés par des boutons
  affichant la date au format local (`Qt.formatDate` sans format = format
  court de la locale) et ouvrant le sélecteur ; les heures et l'en-tête du jour
  utilisent le format local (`Qt.formatTime`, `Qt.SystemLocaleLongDate`). Un
  clic sur un jour du mois ouvre la vue jour comme avant ; quand aucun
  événement n'existe ce jour-là, elle affiche « Aucun événement pour ce
  jour » au lieu d'une zone vide (c'était la cause du calendrier qui semblait
  disparaître).
- **2026-11-28** — **Notes Nextcloud : vérification WebDAV** : `XMLHttpRequest`
  de QML refuse MKCOL (« Unsupported HTTP method type ») ; l'envoi passe par
  le plugin `NetworkHelper` (`QNetworkAccessManager::sendCustomRequest`), qui
  accepte les verbes WebDAV. Vérifié avec un serveur WebDAV simulé :
  `MKCOL /remote.php/dav/files/alice/Mes%20notes` puis
  `PUT .../Titre%20(1).md` avec le bon corps et l'authentification Basic.


- **2026-11-28** — **Notes : sauvegarde explicite et export Nextcloud** :
  ajout d'un bouton **Save** dans l'en-tête de l'éditeur (la sauvegarde à la
  fermeture reste) et d'un bouton **sync** pour envoyer la note courante.
  Nouveau composant `notes/NextcloudNotes.qml` : WebDAV (MKCOL du dossier,
  PUT du fichier), fichier Markdown `<titre> (<n° note>).md` (le numéro évite
  qu'une note écrase une autre note de même titre). Les réglages de la page
  Notes permettent de **choisir la destination** : aucun, le compte Nextcloud
  global, ou le compte d'une page « Nextcloud folders » (stocké par uid de
  page), avec un champ **dossier** (défaut `Notes`) et une option « envoyer
  automatiquement quand Save est pressé ». Bouton **Send all notes now** pour
  un envoi en masse. `NotesModel.all()` fournit les notes avec leur contenu ;
  les notes vides sont ignorées. Envoi unidirectionnel : rien n'est supprimé
  sur le serveur.


- **2026-11-28** — **Widget « Événements » absent sur Home** : le chargeur
  exigeait `Platform.hasCalendarFeature`, faux sur un poste sans fournisseur
  QtOrganizer (`eds` absent de Debian/Ubuntu/Mint), alors que le widget affiche
  aussi les événements Nextcloud. Le widget est désormais chargé dès que le
  module QtOrganizer est présent. Le `OrganizerModel` n'est créé (via un
  `Loader`) que si un fournisseur est détecté — `preferredOrganizerManager`, ou
  `eds` sur Ubuntu Touch — ce qui évite le repli silencieux sur le fournisseur
  `memory` et son avertissement « alarm manager eds not installed ». Sans
  fournisseur, seuls les événements Nextcloud sont listés. Le réglage « Show
  last events » suit la même condition et l'appui long vers les calendriers
  système est désactivé sans fournisseur ; la page de réglages du widget utilise
  aussi le fournisseur détecté.
- **2026-11-28** — **Avertissements `Connections`** : remplacement de tous les
  handlers implicites `onFoo:` par la syntaxe `function onFoo(...)` (déjà
  utilisée dans `Rss.qml`) dans la page calendrier, le modèle CalDAV, les
  widgets (Événements, Calculatrice, Dernier message, Dernier appel), `Home`,
  les réglages RSS et `ImportPage`. Plus d'avertissement de dépréciation Qt 5.15
  au chargement.


- **2026-11-28** — **Retour à la date courante** : ajout d'un bouton
  « calendar-today » dans la barre de la page calendrier. `goToToday()`
  replace `currentDate` sur la date du jour et rafraîchit la vue, quel que
  soit le mode (jour, semaine, mois, année).


- **2026-11-28** — **Réglages du calendrier : vue par défaut** : la page
  affiche maintenant la liste des comptes et la liste des calendriers sans
  ouvrir les champs de connexion. Ceux-ci s'ouvrent au clic sur un compte
  (re-clic : fermeture) et automatiquement quand aucun compte utilisable
  n'existe. « Save and list the calendars » ferme l'édition après validation
  et lance la liste ; `loadFields()` préremplit la liste avec les calendriers
  déjà sélectionnés pour que la page ne soit pas vide à l'ouverture.


- **2026-11-28** — **Sélection de plusieurs calendriers** : un compte Nextcloud
  peut désormais cocher plusieurs calendriers dans ses réglages
  (`toggleCalendar`, liste `calendars` par compte, marque ✓ et surbrillance).
  `NextcloudCalendar.qml` et le widget `Event.qml` déplient chaque compte en
  une entrée par calendrier pour le modèle ; les réglages font de même via
  `expandedAccounts()` et `listCalendarsOf()` (l'index du modèle ne
  correspondait plus à celui des comptes). Les modifications de `accounts`
  passent par une copie du tableau (`slice()` puis réaffectation) pour que la
  liste et les marques de sélection se mettent à jour. Rétrocompatibilité :
  un ancien `href` unique devient une liste à un élément.


- **2026-11-28** — **Défilement des calendriers** : le `Flickable` des
  réglages du calendrier n'avait pas de `contentHeight` ; au-delà de la hauteur
  de l'écran, les calendriers suivants étaient inaccessibles. Ajout de
  `contentHeight: settingsColumn.height + units.gu(4)` (et `contentWidth`),
  comme dans les autres pages de réglages.


- **2026-11-28** — **Réglages du calendrier Nextcloud** : ajout d'une icône
  `edit-clear` en fin des champs URL / identifiant / mot de passe (efface tout
  le champ) ; `selectByMouse: true` pour permettre la sélection du texte à la
  souris ; les listes de comptes et de calendriers utilisent
  `__foregroundColor: "#FFFFFF"` (texte noir sur fond noir auparavant, la
  propriété privée est celle du `ListItem.Standard` de Lomiri 1.3).


- **2026-11-28** — **Comptes calendrier non rechargés** : `loadAccounts()`
  lisait `config.nextcloudAccounts` (tableau imbriqué perdu par le stockage)
  mais **pas** `config.nextcloudAccountsJson`, pourtant écrit par `persist()`.
  Après fermeture/réouverture, la page retombait donc sur un seul compte
  (« Account 1 of 1 »). Le JSON est maintenant lu en priorité, ce qui restaure
  la liste des comptes et permet de les sélectionner, éditer et supprimer.


- **2026-11-28** — **Liste des comptes calendrier** : l'en-tête « Account 1 of
  1 » ne permettait ni de voir ni de sélectionner les autres comptes. Ajout
  d'une liste (une ligne par compte, compte sélectionné en surbrillance) :
  toucher une ligne enregistre les champs courants, sélectionne le compte et
  recharge ses champs. Les boutons « Add an account » / « Remove this account »
  restent sous la liste ; au moins un compte est conservé (le bouton de
  suppression est désactivé pour le dernier).


- **2026-11-28** — **Compte calendrier Nextcloud / adresse CalDAV** : le
  modèle construisait les URLs à partir de `origin(url)`, ce qui supprimait un
  éventuel sous-chemin (Nextcloud dans `/nextcloud`) et n'acceptait pas une
  adresse CalDAV complète. Ajout de `baseUrl()` : conserve le sous-chemin,
  retire le suffixe `/remote.php/dav…`, et accepte une URL absolue pour les
  `href`. Le champ de réglages normalise l'adresse saisie et s'appelle
  désormais « Server URL or CalDAV address ». Ajout de boutons **Paste** pour
  l'URL, l'identifiant et le mot de passe (le collage clavier ne fonctionnait
  pas dans ces champs).


- **2026-11-28** — **Toutes les pages garanties** : les modules QML des pages
  (QtMultimedia, QtSensors, QtSystemInfo, LocalStorage, Thumbnailer, Content,
  DownloadManager, Connectivity, History, U1db, QtContacts, QtOrganizer) et
  les codecs (`gstreamer1.0-plugins-good`, `gstreamer1.0-libav`) passent des
  `Recommends` aux `Depends` du `.deb`. Seul `qml-module-lomiri-contacts`
  reste en `Suggests` : absent des dépôts stock Ubuntu/Mint (les widgets
  d'appels/messages restent alors inactifs). `lomiri-app-launch` reste
  Recommandé (le lancement desktop utilise `gio`). Vérifié : tous les paquets
  requis ont un candidat dans Ubuntu 24.04 (base Mint 22) et Debian 13.


- **2026-11-28** — **Audit des dépendances du `.deb`** : tous les imports QML
  ont été confrontés aux paquets. Ajouts aux `Depends` :
  `qml-module-qtqml-models2` (import `QtQml.Models` de la page RSS) et
  `libglib2.0-bin` (fournit `gio`, utilisé pour lancer les applications et
  ouvrir les vidéos). `libqt5multimedia5-plugins` reste en `Depends` ; les
  codecs (`gstreamer1.0-plugins-good`, `gstreamer1.0-libav`), les modules des
  pages optionnelles (Thumbnailer, Content, DownloadManager, Connectivity,
  History, U1db, QtMultimedia, QtSensors, QtSystemInfo, LocalStorage) et
  `lomiri-app-launch` sont en `Recommends` (installés par défaut par apt).
  Contacts/Organizer restent en `Suggests` (dépendent d'un fournisseur).
  `libqt5svg5`, `libqt5sql5-sqlite` et `libqt5xmlpatterns5` sont tirés par les
  modules QML correspondants. `.deb` 02:29 (SHA-256 `13b54055…`).


- **2026-11-28** — **Log Mint** : `no service found for
  "org.qt-project.qt.mediaplayer"` confirme que le `.deb` n'a pas le service
  média QtMultimedia. `libqt5multimedia5-plugins` passe des `Recommends` aux
  `Depends` du `.deb` pour que `apt`/GDebi l'installent toujours ; les codecs
  (`gstreamer1.0-plugins-good`, `gstreamer1.0-libav`) restent Recommandés.
  Ajout d'un garde `WindowController !== null` sur les deux liaisons de la
  barre de titre/poignées, qui produisaient un TypeError à la fermeture.


- **2026-11-28** — **Lecture MP3 sur Mint** : le fichier contient une balise
  ID3 ; sans le démultiplexeur `id3demux` (paquet **gstreamer1.0-plugins-good**)
  `playbin` échoue avec « Missing decoder: ID3 tag », et sans décodeur MP3
  (`gstreamer1.0-libav`, `avdec_mp3`) il ne peut pas lire le flux. Vérifié en
  conteneur : après installation de `gstreamer1.0-plugins-good`, l'`Audio`
  QML passe en lecture (Buffered/EndOfMedia). Ajout de
  `gstreamer1.0-plugins-good` et `gstreamer1.0-libav` aux Recommends du
  `.deb` (en plus de `libqt5multimedia5-plugins`).


- **2026-11-28** — **Fond de la liste des musiques** : les délégués
  `searchMusicRectangle` avaient un fond opaque `#111111` (et `#333333` pour
  la sélection). Ils sont maintenant transparents ; la piste sélectionnée ou
  en cours garde une teinte orange translucide `#33E95420`. Le bandeau de
  lecture (`MusicPlayer`) reste opaque.
- **2026-11-28** — **Audio du `.deb` sur Mint** : le service média n'est pas
  fourni par `qml-module-qtmultimedia` seul mais par
  `libqt5multimedia5-plugins` (Recommandé par le paquet). Sur une installation
  qui ignore les Recommends, `Audio` n'a pas de backend et la lecture ne
  démarre pas. Installation : `sudo apt install libqt5multimedia5-plugins
  gstreamer1.0-plugins-good` (+ `gstreamer1.0-libav` pour l'AAC/ALAC).


- **2026-11-28** — **RSS : spinner infini / flux non chargé** : deux défauts.
  1) `CachedHttpRequest` considérait qu'une réponse en cache avait été rendue
  dès que `onlyReturnFreshCache` était faux — ce qui arrive quand
  `Lomiri.Connectivity` rapporte « Offline » sur desktop — même sans document
  en cache ; la vraie réponse réseau était alors supprimée et la page restait
  vide. Un drapeau `cacheDelivered` n'est levé que si `retrieveFromCache()` a
  réellement émis une réponse. 2) `pullToRefresh.refreshing` incluait
  `feedList.model.count === 0`, donc le spinner ne s'arrêtait jamais sur une
  liste vide ; il ne dépend plus que des requêtes en cours et du tri.
  Vérifié avec le flux Ouest-France : réponses reçues, 28 articles chargés.


- **2026-11-28** — **RSS : composant manquant sans détail** : `Rss.qml` charge
  `helpers/CachedHttpRequest.qml`, qui importe **U1db** pour son cache. U1db
  n'était pas dans les capacités de `PageRequirements`, donc le message
  générique s'affichait sans nommer le module. Ajout de `hasU1dbModule`
  (détection du répertoire `U1db`, diagnostic, exigence de la page RSS) :
  le message nommera U1db. Solution immédiate : `sudo apt install
  qml-module-u1db` (disponible dans Ubuntu 24.04/Mint 22, candidat 0.1.7).


- **2026-11-28** — **Mint, modules restants** : Clock demandait QtSensors, RSS
  Lomiri.Connectivity, les dossiers Nextcloud Lomiri.Content et
  Lomiri.DownloadManager. Vérifié dans Ubuntu 24.04 (base de Mint 22) :
  `qml-module-qtsensors` 5.15.13, `qml-module-lomiri-connectivity` 1.0.2,
  `qml-module-lomiri-content` 1.1.1 et
  `qml-module-lomiri-downloadmanager` 0.1.3 sont dans `universe`. Commande :
  `sudo apt install qml-module-qtsensors qml-module-lomiri-connectivity
  qml-module-lomiri-content qml-module-lomiri-downloadmanager`. Une
  installation qui ignore les Recommends laisse ces pages désactivées ; le
  message `PageUnavailable` nomme désormais le module.


- **2026-11-28** — **Test Mint : seule Home fonctionne** : les modules QML des
  pages optionnelles sont dans les `Recommends` du `.deb` ; une installation
  par `dpkg -i` (ou un installateur graphique qui ignore les Recommends) les
  laisse absents, donc `PageRequirements.js` désactive toutes les autres pages.
  Home n'a aucune dépendance optionnelle. Solution : `apt install
  --install-recommends ./launchermodular-2.5.0-Linux.deb` (ou le paquet déjà
  installé), ou utiliser l'AppImage qui embarque ces modules. Message `%1`
  corrigé par `.arg()` pour nommer le module. Paquets : `.deb` 01:36
  (SHA-256 `d09e7938…`), AppImage 01:37 (SHA-256 `0abe79d5…`).


- **2026-11-28** — **Message « module manquant : %1 »** : `PageUnavailable.qml`
  passait le nom du module comme second argument de `i18n.tr()`, qui ne
  remplace pas les `%1` ; le placeholder s'affichait littéralement. Passage à
  `.arg(...)`, comme les autres messages. Le message nomme maintenant le
  module absent (paquet à installer selon la page : `qml-module-lomiri-
  thumbnailer`, `qml-module-qtmultimedia`, `qml-module-qtquick-localstorage`,
  etc.). Rappel : installer le `.deb` avec `apt install ./fichier.deb` pour
  tirer les `Recommends`, pas `dpkg -i` seul.


- **2026-11-28** — **Lecture au double-clic** : ajout de
  `MusicPlayer.playTrack(filePath, fileName)` (ajoute le morceau à la playlist
  si nécessaire puis `loadTrack(index, true)`) et de `onDoubleClicked` dans la
  liste des musiques. Un double-clic (ou double-tap) démarre directement le
  morceau, sans devoir le sélectionner puis appuyer sur lecture.


- **2026-11-28** — **Musique coupée en changeant de page** : le chargement
  paresseux détruisait la page Music (et son objet `Audio`) dès qu'elle
  s'éloignait de la page courante. Le Loader de la page Music est maintenant
  maintenu actif (`keepAlive`) quel que soit l'éloignement, pour que la
  lecture continue lorsqu'on va sur Vidéos ou ailleurs. Vérifié en runtime :
  après passage Music → Vidéos, le Loader Music reste `active=true` avec son
  item. Les autres pages restent chargées à la demande.


- **2026-11-28** — **Aucune application ne se lance / vidéo** : la cause était
  l'export de `LD_LIBRARY_PATH` par `AppRun` ; les processus enfants
  (`gio`, `xdg-open`, VLC, applications lancées) chargeaient les bibliothèques
  de l'AppImage au lieu de celles de l'hôte et échouaient. L'export est
  supprimé : le binaire et les plugins Qt utilisent leur RUNPATH. Ajout de
  `Platform.openExternally()` qui ouvre une URL avec `gio open` sur desktop
  (sur KDE, `xdg-open` passait par `kde-open` et lançait Dragon Player, voire
  rien) ; `video://` reste utilisé sur Ubuntu Touch. Vérifié : l'AppImage
  démarre, le MP3 est lu, `gio open` lance VLC, aucune erreur GStreamer.
  Paquets : AppImage 01:19 (SHA-256 `da7a940b…`), `.deb` 01:20 (SHA-256
  `e840be6f…`). Vérifié avec le code réel : `Platform.openExternally` lance
  VLC (`vlc --started-from-file …`) sous KDE ; l'ancien build passait par
  `xdg-open`/`kde-open` et lançait Dragon Player.


- **2026-11-28** — **Validation utilisateur (Mageia, AppImage)** : la liste
  des musiques et la lecture audio fonctionnent avec le correctif. Le défaut
  venait bien du registre GStreamer noirci (`typefindfunctions`), corrigé en
  mettant le cache de côté. Reste à confirmer le clic vidéo (ouverture du
  lecteur système).


- **2026-11-28** — **Retour Mageia (musique/vidéos)** :
  - La liste initiale de musique restait vide quand le dossier racine n'avait
    pas de sous-dossier (`parseNextFolder()` réassignait la même racine sans
    changement de statut, donc `initSearchModel()` n'était jamais appelé).
    Appel explicite ajouté ; vérifié par capture Debian : le fichier apparaît
    sans recherche.
  - Audio : source passée en `file://` et copie en cache vérifiée.
  - Vidéo : chemin encodé segment par segment avant `Qt.openUrlExternally`
    (`file://` sur desktop, `video://` sur Ubuntu Touch).
  - **Cause audio côté système** : le registre GStreamer de l'hôte
    (`~/.cache/gstreamer-1.0/registry.x86_64.bin`) blacklistait
    `libgsttypefindfunctions.so`, donc `playbin` ne reconnaissait aucun flux
    (l'ancienne AppImage embarquait une pile GStreamer/GLib plus ancienne et a
    pu produire ce cache). Après mise de côté du registre, `playbin` lit le MP3
    et l'AppImage le joue (statut Buffered/EndOfMedia).
  - AppImage : en plus de GStreamer/GLib, les bibliothèques `libmount`,
    `libblkid`, `libselinux`, `libcrypto`, `libssl` ne sont plus embarquées
    (elles empêchaient les plugins GStreamer de l'hôte de charger, faute de
    symboles récents). Test MP3 : lecture complète, 0 warning de plugin.
  - Paquets : `.deb` 01:05 (SHA-256 `9acd0b90b92d…`), AppImage 01:10
    (SHA-256 `b4ea79e56e95…`, 70 Mo), `start-up test: ok`.


- **2026-11-28** — **Musique/Vidéos sur desktop (retour Mageia)** :
  - Liste initiale vide alors que la recherche trouvait le fichier : quand le
    dossier racine n'a pas de sous-dossier, `parseNextFolder()` réassignait la
    même racine, sans changement de statut, donc `initSearchModel()` n'était
    jamais appelé. Il est maintenant appelé explicitement si la racine est
    déjà courante. Vérifié par capture dans Debian 13 : `test.wav` apparaît
    sans recherche.
  - Lecture audio : la source était un chemin absolu nu ; elle est maintenant
    passée en `file://` (le backend GStreamer desktop attend une URL) et
    `copyToCache()` vérifie le résultat de la copie avant de lancer la lecture.
  - Vidéos : le chemin est encodé segment par segment avant
    `Qt.openUrlExternally`, pour les espaces/accents ; `file://` sur desktop,
    `video://` sur Ubuntu Touch.
  - Reste dépendant du système : codecs GStreamer (MP3), serveur audio, et
    association MIME/lecteur vidéo par défaut pour `file://`.


- **2026-11-28** — Paquets multimédia finaux : `.deb` 00:43 (SHA-256
  `77b5f367…`), AppImage 00:50 (SHA-256 `174f6c0a…`, 72 Mo). Démarrage normal
  sans erreur média ni `GStreamer-CRITICAL` sur l'hôte et dans Debian 13 ; le
  service média est trouvé et le test audio minimal atteint l'état Playing
  (le WAV de test n'est pas décodé par les codecs de l'hôte, indépendamment du
  service). Vidéo desktop : `file://` (lecteur système) hors Ubuntu Touch.


- **2026-11-28** — **Lecture audio/vidéo multi-systèmes** :
  - Vidéo : `Videos.qml` ouvrait `video://` partout ; ce schéma n'existe que
    sur Ubuntu Touch. Sur desktop, `file://` est maintenant utilisé (le
    lecteur vidéo par défaut est lancé par xdg-open) ; `video://` reste sur
    mobile (`Platform.isTouch`).
  - AppImage : le service média QtMultimedia (`libgstmediaplayer.so`,
    `libgstaudiodecoder.so`) et les bibliothèques QtMultimedia nécessaires
    sont copiés dans le bundle, et `AppRun` exporte `LD_LIBRARY_PATH` vers
    `usr/lib`. Le service n'est plus « introuvable ».
  - Limite vérifiée : le premier essai (GStreamer/GLib embarqués par
    linuxdeploy, plugins de l'hôte) échouait (`playbin`/`fakesink`
    introuvables) car les plugins GStreamer de l'hôte sont plus récents que la
    pile embarquée. Correctif : l'AppImage n'embarque plus libgstreamer, ses
    modules ni GLib ; elle utilise le GStreamer/GLib de l'hôte, comme le
    `.deb`. Après reconstruction : 0 `GStreamer-CRITICAL`, service média
    trouvé, `Audio` atteint l'état Playing sur l'hôte et dans Debian 13.
    Restent dépendants de l'hôte : plugins GStreamer, codecs, ALSA/PulseAudio
    (donc pas « tous les systèmes »). Le `.deb` reste la voie recommandée sur
    Debian/Ubuntu/Mint.


- **2026-11-28** — **Test du `.deb` sur Debian 13.8 (trixie, amd64)** :
  installation par `apt install ./launchermodular-2.5.0-Linux.deb`, dépendances
  résolues (`qml-module-lomiri-components` 1.3.5110, Qt 5.15.15). Lancement
  réel sous `Xvfb` + llvmpipe : l'application démarre, affiche le journal des
  versions puis Home (capture vérifiée : barre de titre interne, recherche,
  horloge, alarmes, favoris, icônes, barre du bas orange). Aucun module QML
  manquant. Comparaison `.deb`/AppImage : `qml/` et `assets/` **identiques**
  (`diff -rq` : 0 différence). Seul le service multimédia GStreamer manquait
  (`no service found for qt.mediaplayer`) : `libqt5multimedia5-plugins`
  ajouté aux `Recommends` du paquet (candidat Debian 5.15.15-2). Le test
  `offscreen` crashe dans `QOpenGLContext::functions()` : artefact du backend
  logiciel offscreen, pas un défaut de l'application ; le test Xvfb est valide.
  L'AppImage ne embarque pas ce service multimédia (musique/vidéos à valider).


- **2026-11-28** — **Crash de l'AppImage après démarrage** : reproduit sur
  l'hôte (`exit 139`), puis dans le conteneur avec un flux RSS local. La pile
  du core pointe `QtQuick/XmlListModel` (`qmlContext(this)->engine()` nul).
  Cause : `pageModel` est rempli entrée par entrée au démarrage ; le
  `sourceComponent` des Loaders dépend de `realIndex`, donc de `pageCount`.
  Chaque insertion recréait les pages déjà chargées ; une page RSS dans la
  configuration était ainsi instanciée plusieurs fois, chacune lançant les
  téléchargements et créant des `XmlListModel` via `Component.createObject()`
  jusqu'au crash. Correctif : `pagesReady` — le Repeater ne construit les pages
  qu'une fois la liste complète (`qml/Main.qml`). Vérifié dans le conteneur
  (configuration de l'utilisateur + flux local) : plus de crash au démarrage,
  RSS instancié une seule fois et chargé à l'ouverture. Vérifié aussi avec
  l'AppImage reconstruite sur l'hôte (`exit 124` par timeout, plus de SIGSEGV,
  première image 38 ms). Paquets : `.deb` 00:25, AppImage 00:26 (SHA-256 `93ad1c243bf8bef042dd…`).


- **2026-11-28** — **Swipe et indicateur après ajout d'une page** : le
  `SwipeView` remet son `currentIndex` à -1 puis 0 quand le modèle de contenu
  change ; le saut circulaire effectué **pendant** cette mise à jour laissait
  l'index hors plage (observé : `currentIndex=5` pour deux pages), d'où
  l'absence d'icône orange et un swipe inopérant. `Main.qml` mémorise
  désormais la page réelle affichée (`lastRealIndex`), diffère le saut
  circulaire (`Qt.callLater`), normalise tout index invalide et reclampe après
  chaque changement de `pageCount`. Vérifié par ajout programmé d'une page :
  `currentIndex` revient à 1 (Home, réel 0) ; le passage au clone 0 est
  rebasculé sur 2 (dernière page réelle). Paquets reconstruits (`.deb`
  00:10, AppImage 00:11, `start-up test: ok`) ; démarrage du `.deb` sans
  erreur QML.


- **2026-11-28** — Paquets reconstruits après les correctifs de dialogue et de
  propriétés de pages : `.deb` 00:02, AppImage 00:02 (`start-up test: ok`,
  SHA-256 `d0992fee7c2e4b794d4b…`). Vérifications dans le `.deb` installé :
  `rssFeedChanged` présent dans `Main.qml`, `pageIndex` déclaré dans
  `music/Settings.qml` et `notes/Settings.qml`, `eventDialogObject` présent
  dans `NextcloudCalendar.qml` ; démarrage sans `ReferenceError`, `TypeError`,
  `Cannot assign to non-existent` ni `Could not assign`.


- **2026-11-28** — **Création d'événement Nextcloud** :
  - `Rss.qml` affectait `launchermodular.settings.rssFeedChanged`, absent du
    bloc `Settings` de `Main.qml` (règle 1 du projet). Propriété
    `property bool rssFeedChanged: false` ajoutée.
  - `PopupUtils.close(eventDialog)` recevait le **Component** et non
    l'instance : `popupUtils.js:120` échouait sur `hide()`. Les dialogues
    événement et sélecteur de date sont maintenant ouverts via
    `PopupUtils.open()` et leur instance conservée
    (`eventDialogObject`/`datePickerObject`) pour être fermée depuis les
    fonctions de la page. Les fermetures internes aux composants (Annuler)
    restent inchangées.
  - `Pagemanagement` transmet `pageIndex`, `pageName` et `pageUid` à toutes
    les pages de réglages ; celles qui ne les déclaraient pas produisaient
    « Could not assign value … » (Music, Notes, etc.). Les trois propriétés
    sont maintenant déclarées sur chaque `pages/*/Settings.qml` intégré. Une
    page de réglages tierce doit faire de même (contrat à documenter).


- **2026-11-27** — **Préparation Qt 6** (Qt 5.15 reste la cible de référence ;
  le port Qt 6 de Lomiri est en cours, roadmap UBports et MR !94 / issue #52) :
  CMake accepte `-DUSE_QT6=ON` (cibles `Qt${QT_VERSION_MAJOR}`, `qt_add_resources`
  avec repli Qt 5.12), C++17 pour tous les plugins, `QTextStream::setCodec`
  remplacé sous Qt 6 par `setEncoding(QStringConverter::Utf8)`, `ContactHelper`
  ignoré sous Qt 6 (pas de module Contacts). Blocages restants documentés dans
  `docs/QT6.md` (Lomiri, QtGraphicalEffects, QtMultimedia `Audio`,
  `QtQuick.XmlListModel` → `QtQml.XmlListModel`, QtOrganizer/QtContacts).
  Vérifié : build Qt 5 du `.deb` et démarrage réel (Home chargée, scan des
  applications OK). Build Qt 6 **non exécuté** (toolkits Qt 6/Lomiri absents
  de l'image de build).
- **2026-11-27** — **Warnings IntelliJ** : corrections des comparaisons
  `==`/`!=` ciblées, du ternaire booléen redondant et des initialisations
  redondantes ; triage des faux positifs (labels `source:`, `height: width`,
  retours des fonctions QML, balises RichText) dans
  `docs/INTELLIJ_WARNINGS.md`. Aucune erreur restante de type "Duplicate
  label" ne correspond à du code invalide : ce sont des faux positifs de
  l'inspection QML sur `LomiriShape { source: Image { … } }`.


- **2026-11-27** — **Lot de corrections demandées** :
  - **Gestion des pages** : l'ajout de *toute* page était bloqué par le
    garde-fou Home (retour dès qu'une page Home existait). Il ne s'applique
    plus qu'à `Home.qml`, pour les pages intégrées comme pour les pages
    personnelles.
  - **Calendrier Nextcloud** : `dialogError` était utilisé hors de la portée du
    dialogue (`ReferenceError`) ; remplacé par la propriété `eventError` de la
    page. Ajout d'un sélecteur de date en grille (mois précédent/suivant, clic
    sur un jour = date choisie et fermeture, Annuler ferme) ; un appui en
    dehors du dialogue le ferme aussi (`__closeOnDismissAreaPress`, propriété
    interne de PopupBase, vérifiée dans le framework 24.04). En-tête commun
    « Settings Page » + description.
  - **Dossiers Nextcloud** : fond de la liste transparent ; en-tête commun et
    description.
  - **Images** : description ajoutée ; sélecteur de dossier générique
    (sous-dossiers uniquement, racine = dossier personnel) ; migration des
    chemins `/home/phablet` sur desktop.
  - **Vidéos** : réglage `folderVideo` (défaut XDG Movies), chemin éditable
    avec sélecteur, même mise en page qu'Images.
  - **Musique** : barre de chemin comme Images, icône dossier + icône rollback
    (`undo`) en fin de champ ; largeur de la colonne des réglages vidéos
    corrigée.
  - **RSS** : chargement une fois à la création puis au premier affichage
    (`itemModel.count` au lieu de `length`), état vide explicite avec bouton
    d'ajout, marges gauche/droite de la liste, description dans les réglages.
  - **Performances** : chargement paresseux des pages (page courante et
    voisines seulement) au lieu de toutes les compiler au démarrage ; sous
    `CLICKABLE_DESKTOP_MODE`, `Platform.isTouch` est désormais faux (session
    desktop), ce qui applique aussi les chemins XDG et le traitement des icônes
    de bureau.
  - **Liste de pages vide** : un enregistrement interrompu peut laisser
    `page=[]` ; le lanceur restait alors sans aucune page. Home est recréée dès
    que la liste est vide (Home reste obligatoire).
  - **Persistance du `uid`** : l'identifiant généré au chargement pour les
    pages antérieures est maintenant réécrit immédiatement dans
    `settings.page` ; sans cela il changeait à chaque démarrage et la
    configuration par page était perdue.
- **2026-11-27** — **Vérifications du lot** (`.deb` installé dans l'image
  Clickable, `APP_ID` + `CLICKABLE_DESKTOP_MODE`, sans `XDG_RUNTIME_DIR`) :
  aucun `ReferenceError`/`TypeError`, aucune erreur libwayland, Home chargée.
  Liste de pages vide (`page=[]`) : Home est recréée et enregistrée. `uid`
  stable vérifié sur deux lancements successifs (`pmwzkk0be7h3b` conservé).
  Le temps de première image n'a pas pu être mesuré dans ce conteneur (la
  ligne `[PERFORMANCE]` de Lomiri n'y est pas émise) : à revalider sur desktop.
- **2026-11-27** — Paquets finaux reconstruits après la préparation Qt 6 :
  `.deb` 23:53, AppImage 23:54 (`start-up test: ok`, SHA-256
  `ea3eb3aa22689264332b…`). Icônes `undo`, `calendar`,
  `go-previous`/`go-next` présentes dans le thème hicolor embarqué de
  l'AppImage. Démarrage réel du `.deb` : Home chargée, scan des applications
  OK, aucune erreur QML. Build Qt 6 non exécuté (toolkits absents de l'image).


- **2026-11-27** — **Lancement très lent sous `clickable desktop`** : reproduit
  dans l'image `clickable/amd64-ut24.04-1.x-amd64` avec `APP_ID` et sans
  `XDG_RUNTIME_DIR`. Chaque `QMediaPlayer` fait créer par GStreamer un sink
  vidéo **Wayland** même en X11 ; sans compositeur, la transition attend ~5 s
  (deux sinks par lecteur, Home charge le lecteur musique au démarrage), et
  libwayland affiche `error: XDG_RUNTIME_DIR not set in the environment.`.
  `main.cpp` fixe désormais `QT_GSTREAMER_WINDOW_VIDEOSINK` et
  `QT_GSTREAMER_WIDGET_VIDEOSINK` à `xvimagesink` sur une session non-Wayland
  (desktop ou `CLICKABLE_DESKTOP_MODE`), sans toucher Ubuntu Touch ni une
  plateforme Wayland. Mesure dans le conteneur de test (image Clickable 24.04,
  `APP_ID` + `CLICKABLE_DESKTOP_MODE`, sans `XDG_RUNTIME_DIR`) : Home passe de
  10,7 s à 0,7 s et les erreurs libwayland disparaissent.


- **2026-11-27** — **Tutoriel sur Home** : `Tutorial.qml` forçait
  `pageView.currentIndex = 0` ; avec le défilement circulaire, l'indice 0 est le
  clone de la dernière page, et `Main.qml` sautait donc sur la dernière page
  réelle. Corrigé en recherchant la page `Home.qml` dans le modèle et en visant
  son indice d'affichage (décalé de 1 quand il y a plusieurs pages), ce qui
  reste correct même si Home a été déplacée dans la liste. Le tutoriel marque `tutorialSeen` dès son affichage :
  pour le revoir, passer par l'aide (« visite guidée »).


- **2026-11-27** — **Fenêtre sans bordure (desktop)** : `main.cpp` applique
  `Qt::FramelessWindowHint` hors Ubuntu Touch ; `WindowController` gère
  déplacement, redimensionnement (8 poignées), réduction et fermeture ;
  `Main.qml` ajoute une barre de titre interne discrète et réserve sa hauteur
  (`PageStack.anchors.topMargin`). La mémorisation taille/position est
  conservée. `SYNTAX_OK` sur `main.cpp` et `windowcontroller.cpp`.
- **2026-11-27** — **Configuration par page (uid)** : rôle `uid` stable ajouté
  au modèle de pages (généré au chargement pour les pages existantes, à l'ajout
  pour les nouvelles) ; réglage `pageConfigsJson` indexé par `uid` ; pages
  Nextcloud (dossiers et calendrier) et widget Event lisent/écrivent cette
  configuration, avec repli sur `page.data` pour les pages antérieures. Reste à
  valider par un redémarrage réel.
- **2026-11-27** — **État vide page Images** : message « Aucune image trouvée
  dans <dossier> » quand le dossier ne contient aucune image (ou n'existe pas).
- **2026-11-27** — **Vérifications** : `.deb` et AppImage reconstruits
  (`out/`, 27/11 22:33 puis 23:08–23:09 après la correction GStreamer,
  `start-up test: ok`). Démarrage du nouveau `.deb`
  dans le conteneur de test (`lm4`, `DISPLAY=:3`) : application lancée, aucune
  erreur QML liée à `pageUid`, `pageConfigsJson` ou `WindowController` ; la
  fenêtre est un enfant direct de la racine X (non repeinte par le gestionnaire
  de fenêtres), ce qui confirme l'absence de décoration. **Non vérifié
  visuellement** : capture X impossible dans ce conteneur (`XGetImage` →
  `BadMatch`), donc rendu de la barre interne et redimensionnement à contrôler
  sur desktop.


- **2026-11-27** — Fusion de `remotes/origin/feature/onboarding-tutorial`
  (visite guidée + fichiers .po) dans la branche courante : conflits résolus
  (`qml/Main.qml` : modèle circulaire + `id: pageRepeater` ; `docs/ARCHITECTURE.md` :
  ajouts desktop conservés + documentation de la visite guidée ; `po/*.po` :
  version de la branche, fichiers générés). Commit de fusion `e01a13b`.
- **2026-11-27** — **Ajout à faire** : exécuter l'application **sans barre de
  fenêtre** sur desktop. Décision : barre de titre interne discrète (glisser
  pour déplacer, réduire/fermer, poignées de redimensionnement), en conservant
  la mémorisation taille/position.
- **2026-11-27** — **Dossier d'images desktop** : `Platform.picturesLocation()`
  (XDG Images, repli `~/Pictures`) utilisé à la place du chemin pablet ;
  `SYNTAX_OK` sur le plugin. Reste à reconstruire les paquets et à vérifier la
  sélection de dossier.
- **2026-11-27** — **Configuration par page** : décision validée — identifiant
  stable `uid` par page + configurations Nextcloud (dossiers et calendrier,
  comptes multiples) dans un réglage JSON indexé par `uid`. À implémenter.

- **2026-11-27** — **Taille et position de la fenêtre (desktop uniquement)** :
  `main.cpp` restaure la géométrie depuis
  `~/.config/launchermodular.lut11/window.conf` (QSettings) et l'enregistre à
  la fermeture (`aboutToQuit`). La position n'est restaurée que si elle tombe
  sur un écran existant ; rien n'est fait sous Ubuntu Touch ni pour un `.click`
  (détection `APP_ID` / `/etc/ubports/version`).

- **2026-11-27** — Retours après test AppImage : couleur de saisie des notes
  corrigée ; alignement des réglages du dossier musique (colonne à la largeur
  de la page) ; chargement des flux RSS à l'ouverture ; seconde Home interdite
  et Home supprimable seulement si une autre reste ; refus des comptes
  Nextcloud incomplets. `.deb` reconstruit ; AppImage en cours.

- **2026-11-27** — **Persistance des comptes Nextcloud** : vérifié que le champ
  `data` des pages n'est pas sérialisé (ni liste imbriquée, ni chaîne JSON) par
  le backend de réglages. Les comptes sont donc aussi enregistrés dans le
  réglage global `nextcloudAccountsJson` (chaîne JSON, qui persiste), lu par la
  page et le widget Événement en dernier recours. La configuration strictement
  **par page** reste à faire (identifiant de page stable + stockage JSON).

- **2026-11-27** — **Navigation circulaire implémentée** dans `Main.qml` :
  ordre d'affichage `[clone de la dernière, pages réelles…, clone de la
  première]`, saut invisible vers la page réelle quand on s'arrête sur un
  clone, indicateur et barre remappés. `qmllint` OK. **Test d'exécution non
  concluant** : le profil de test (pages ajoutées par l'interface) s'est
  retrouvé incohérent et la capture montrait une page vide ; à revalider sur
  une machine avec au moins deux pages stables.

- **2026-11-27** — **Vérification des points précédents** (code + captures) :
  ligne « All day » dans un `Flickable` et colorée par le thème (visible) ;
  icônes Notes/NextcloudCalendar en `#808080` trait fin comme les autres ;
  Notes : titre dans l'en-tête, `<` retour à la liste, date `jj/mm/aaaa` par
  défaut, ouverture en Markdown rendu, action d'édition (crayon), aperçu
  fonctionnel, lignes de liste compactes.
- **2026-11-27** — Nouveaux points réalisés :
  - `NextcloudFolders.qml` : en-tête transparent (le fond de la page l'était
    déjà) ;
  - `Rss.qml` : bouton « Add feeds » sous l'état vide, ouvrant les réglages RSS ;
  - `music/Settings.qml` : dossier de musique éditable + « Use the default
    folder » ; `Music.qml` lit `settings.folderMusic` (repli sur
    `MySettings.getMusicLocation()`).
- **2026-11-27** — **Présentation Nextcloud alignée** : les réglages du
  calendrier reprennent exactement celle des dossiers (titre « Nextcloud
  calendar », champs « Server URL » / « Username » / « App password » avec le
  même texte d'aide, colonnes centrées, bouton vert + statut à droite, même
  fond et même structure `Flickable` + `Column`). Les sections propres au
  calendrier (liste des calendriers, synchronisation) suivent, dans le même
  style.
- **2026-11-27** — **Configuration par page** en place : `Main.qml` injecte
  `pageIndex` dans les pages, Pagemanagement le transmet aux réglages ;
  `NextcloudFolders` et `NextcloudCalendar` lisent/écrivent leur compte dans
  `pageModel.get(pageIndex).data` (repli sur les réglages globaux pour les
  pages existantes), y compris le calendrier choisi. Les deux pages de réglages
  enregistrent donc par page.
- **2026-11-27** — **Plusieurs instances Nextcloud** : le modèle CalDAV gère
  désormais une liste de comptes (synchro séquentielle, événements étiquetés par
  compte, CRUD ciblant le bon serveur). Les réglages de la page calendrier
  permettent d'ajouter/supprimer des comptes et de choisir le calendrier de
  chacun ; la page et le widget Événement utilisent l'union des comptes des
  pages calendrier (`nextcloudAccounts` dans les données de page). `qmllint`
  OK. **Modèle validé hors interface** : deux comptes configurés → deux
  synchronisations et deux événements fusionnés (`MULTI events= 2`).
  Limite constatée : le harnais de test (`Qt.labs.Settings` avec des littéraux
  JS imbriqués) n'a pas sérialisé la liste `accounts` ; la persistance via le
  modèle de pages (QVariantMap) reste à vérifier. Page non testée avec deux
  comptes par l'interface.
- **2026-11-27** — Points restants (conception) : configuration par page via `pageData` (déjà
  injecté par `Main.qml`) ; plusieurs instances Nextcloud sur la page
  calendrier (le modèle singleton doit gérer plusieurs comptes) ; défilement
  circulaire des pages (le `SwipeView` ne boucle pas : il faut un pager dédié
  ou des pages dupliquées).

- **2026-11-27** — Retours utilisateur traités :
  - **Notes** : titre déplacé dans l'en-tête (champ éditable, `<` retour à la
    liste, actions aperçu/édition et suppression), corps plein écran, fond
    opaque, ouverture d'une note existante en **Markdown rendu**, action
    d'édition pour modifier, titre par défaut = date `jj/mm/aaaa`, ligne de
    liste compacte (une seule ligne + date). Aperçu Markdown vérifié à
    l'exécution (liste à puces rendue), édition vérifiée.
  - **Dialogue d'événement** : contenu dans un `Flickable` borné (les champs
    n'étaient plus atteignables sur écran court) et libellé « All day » coloré
    avec `Theme.palette.normal.backgroundText` — il était blanc sur le fond
    blanc du dialogue, donc invisible.
  - **Icônes Pagemanagement** : les icônes Notes et NextcloudCalendar sont
    passées en gris `#808080`, trait fin, comme les pages existantes.
- **2026-11-27** — Deux erreurs de chargement corrigées au passage : import
  `QtQuick.Controls` qui masquait le `Label` de Lomiri dans `Notes.qml`
  (`fontSize`), et page de notes transparente (fond opaque ajouté).

- **2026-11-27** — Audit `.deb` des 12 pages (planche-contact). Conformes :
  Home, Folders, Music, Rss, Todo, Videos, Notes, NextcloudCalendar. Calendar
  en état « indisponible » (QtOrganizer absent du conteneur, attendu).
  Points à vérifier : état vide absent sur **Picture**, pages Nextcloud sans
  identifiants dans ce profil (harnais).
- **2026-11-27** — **Défaut réel page Horloge** : noire dans le `.deb` et dans
  l'AppImage (hôte, vrai OpenGL). Instrumentation : `clockFontSize=48`,
  `Screen.pixelDensity=5.588`, facteur 1, cible 48 px, couleur `#E95420`,
  polices DSEG embarquées dans les ressources du binaire. Le texte n'apparaît
  pas (bande bruitée en haut de la fenêtre). À investiguer : rendu de la police
  DSEG7 ou page plein écran sur desktop. L'AppImage doit être auditée de la
  même façon pour les autres pages.

- **2026-11-27** — Audit visuel commencé : AppImage lancée sur un profil neuf,
  page d'accueil capturée (horloge, alarmes, dernier appel, dernier message,
  favoris ; barre de configuration visible). Style sombre homogène, aucune
  icône vide sur cet écran.
- **2026-11-27** — `.deb` : accueil capturé, **icônes présentes** (cloche,
  étoile, loupe) ; Diagnostic ouvert et **contenu affiché** (T4 validé dans le
  `.deb`). Le Diagnostic confirme `hasLocalStorageModule`, `hasMultimediaModule`
  et `hasThumbnailerModule` à vrai : les pages « indisponibles » venaient du
  harnais (F13), pas de la détection.

- **2026-11-27** — Création du fichier. Inventaire : 10 pages (+10 pages de
  réglages), 10 widgets, 8 écrans annexes, 9 contrôles transverses, 3 paquets.
  Constats F1–F6 consignés.
- **2026-11-27** — F6 corrigé : le `TextEdit` du dialogue Diagnostic n'avait pas
  de `height` (un `TextEdit` ne s'auto-dimensionne pas), donc `contentHeight`
  valait 0 et le dialogue s'ouvrait vide. Ajout de `height: contentHeight`
  dans `qml/Help.qml`. À revérifier à l'exécution dans les 3 paquets.
- **2026-11-27** — Icônes (T2/F2/F3) : `packaging/desktop/collect-icons.py`
  extrait les 40 noms réellement utilisés dans le QML et copie les fichiers des
  thèmes du conteneur de build dans un `hicolor` minimal (364 Ko, 0 nom
  manquant). Installé par CMake pour le `.deb` ; pour l'AppImage, `index.theme`
  généré et `XDG_DATA_DIRS` ajouté à `AppRun`. Vérifié sur une extraction :
  la flèche de retour du journal des versions s'affiche.
- **2026-11-27** — Page **Notes** implémentée (modèle LocalStorage, liste,
  éditeur, aperçu Markdown, réglages, icône) ; `Text.MarkdownText` absent de
  Qt 5.12, d'où un convertisseur JS maison testé hors QML (7/7). Reste le test
  runtime et les tests par paquet.
- **2026-11-27** — Tests `.deb` : icônes embarquées visibles (chevron de retour
  du journal des versions), page Notes affichée (liste vide + bouton
  « New note »), éditeur affiché. Défaut F7 (boucle de liaison) trouvé et
  corrigé ; F8 consigné (saisie clavier synthétique peu fiable).
- **2026-11-27** — `.deb` et AppImage reconstruits avec : icônes collectées,
  `index.theme` + `XDG_DATA_DIRS` pour l'AppImage, correctif Diagnostic, page
  Notes.
- **2026-11-27** — Dialogue Diagnostic **vérifié dans le `.deb`** : la liste
  complète s'affiche (`isTouch`, `APP_ID`, `click`, providers…). Deux causes
  corrigées : `TextEdit` sans hauteur, puis texte blanc sur le fond clair du
  dialogue (F6).
- **2026-11-27** — Icônes **vérifiées dans le `.deb`** : le chevron de retour
  du journal des versions s'affiche alors qu'il était vide avant la collecte.
- **2026-11-27** — Reste à faire : page Calendrier Nextcloud (vues jour /
  semaine / mois / année + CRUD CalDAV + fusion dans le widget Événement), puis
  remplissage du tableau de validation page par page pour les 3 paquets.
- **2026-11-27** — AppImage finale reconstruite et vérifiée : « start-up test:
  ok », `sqldrivers/libqsqlite.so` présent, 40 icônes + `index.theme`, page
  Notes, correctif Diagnostic ; au lancement sur l'hôte, le chevron de retour
  s'affiche (icônes résolues).
- **2026-11-27** — Page **Calendrier Nextcloud** implémentée : `CalDav.js`
  (parse/génération iCalendar, corps PROPFIND/REPORT) testé sous node (tous les
  cas), singleton `NextcloudCalendarModel` (liste des calendriers, synchro,
  CRUD, `upcoming`), page à 4 vues + dialogue d'événement, réglages, fusion des
  événements dans le widget `Event`. Deux bugs corrigés au chargement (F9) et
  sur les en-têtes HTTP (F10). Serveur CalDAV de test ajouté
  (`tools/debug/caldav-mock.py`).
- **2026-11-27** — Calendrier Nextcloud validé contre le serveur mock : PROPFIND
  (liste des calendriers) → REPORT (calendar-query) → « Réunion de test »
  affichée dans la case du 27 novembre, vue Jour correcte (15:00–16:00, lieu
  « Bureau »), dialogue d'édition prérempli. Deux nouveaux défauts corrigés :
  `REPORT` refusé par le XHR de QML (F11, passage par
  `NetworkHelper.sendRequest`) et boucles de liaison des listes JS (F12,
  `ListModel` par vue/cellule).
- **2026-11-27** — CRUD CalDAV validé hors interface : le mock conserve les
  `PUT` et honore les `DELETE`, un harnais `qmlscene` pilote le modèle
  (lecture → création → relecture → modification → suppression → relecture
  vide). En-têtes de concurrence et UID/href vérifiés dans le journal du mock.
  Reste : CRUD par l'interface (clics de dialogue, F8), vrai Nextcloud, audit
  page/widget des paquets.
- **2026-12-05** — **RPM `2.5.0-28`** construit dans `out/`
  (`launchermodular-2.5.0-28.mga10.x86_64.rpm`, sha256
  `628446c8c8460f4d2a640a26a53e092e2a43aa7bb10a48cdaf517cbd41880302`,
  59,8 Mo) avec la recette du `README.md` : AppImage d'abord
  (`Launcher_Modular-2.5.0-x86_64.AppImage`, sha256
  `9b4271edad601829f908f046ab8901edc5537fe05cebb5443672af3b65ffdd3b`), puis
  `build-rpm.sh` dans `mageia:10`. Contenu vérifié dans le paquet : theme
  d'icônes de repli `share/icons/hicolor` porté à 53 SVG, dont `find.svg` et
  les deux `toolkit_chevron-*-1gu` qui manquaient sur le poste du mainteneur ;
  `%changelog` et `Release: 28` corrects. Le paquet a été reconstruit le 2026-12-05 après la
deuxième itération « Appearance » (la carte entière porte le fond, texte
adaptatif) puis après la fusion des réglages d'opacité (plus aucun curseur
grisé, « Colour opacity » unique en mode couleur unie), après le centrage
de l'icône courante dans la barre du bas et le player musique collé à la
bordure, puis après le correctif TVHeadend (`NetworkHelper` répondant aux
défis Digest — l'authentification Digest est la seule que TVHeadend accepte) ;
empreintes actuelles : RPM
`2129814d11d7303c6b2d97d3fb006c9cc6f6b087fa4f20cfdd69d991f2cab4b6`, AppImage
`61a02ce42c662f070ea69a8cd8a5922df516ce3a2e571ec06fb041e42e295de1`. Vérifié
dans le RPM : `appearanceInk`, `backgroundTextColor`,
`Colour opacity`, la marge supprimée de `MusicPlayer.qml` et les symboles
`AuthNetworkAccessManager` de `libNetworkHelper.so` bien présents. Comportement **non testé ici dans le
  RPM** (pas de session desktop Mageia) : les trois nouveaux réglages
  d'apparence (aperçu, reset, mode clair) l'ont été en `clickable desktop`, le
  rendu des chevrons et de la loupe sur la machine du mainteneur reste à
  confirmer avec ce paquet.
- **2026-12-05 (fin de soirée)** — **RPM `2.5.0-28` reconstruit avec le
  correctif complet TVHeadend** (commit `1a2fb01`) : guide EPG via le filtre
  temporel (`sort=start` + `filter`, TVHeadend lit `start` comme une
  pagination — d'où « No programme found »), fin de l'en-tête Basic
  préventif qui rendait l'authentification Digest aléatoire (« Authentication
  failed » intermittent), message explicite en 403 sur Enregistrements
  (utilisateur sans droit DVR), garde sur un `textColor` corrompu dans le
  `.conf` (variante QColor vide → texte totalement invisible : c'était la
  cause de l'onglet Enregistrements « vierge ») et fin du changement de page
  au simple survol de la barre du bas. Le correctif NextcloudFolders
  (`07f8bc9`) est embarqué. Vérifié sur le serveur réel en `clickable
  desktop` : guide de 12 chaînes affiché, séquence guide → enregistrements
  sans 401 parasite, message centré « The server refused: this user cannot
  access recordings. » en blanc. Reconstruit aussi : `.click` arm64.
  Empreintes actuelles : RPM
  `c1e74e98767449e19e50c4115b7796d79bcdeece460cd8c9b65318d55b265097`,
  AppImage `5a0cc82f7572e80b421d641f5081ccc130390cb29dd9809e80b310e4f560f780`,
  `.click` `cf52fa9b474b1635722f6a3fabcc0781fad90063a115e87a29d37a31cf384241`.
  Vérifié dans le RPM dépaqueté : `sort=start` et le message 403 dans
  `TvHeadend.qml`, la garde du texte dans `Main.qml`. Non testé dans le RPM
  lui-même (pas de session desktop Mageia) : comportement TVHeadend vérifié
  en `clickable desktop` uniquement.

- **2026-12-06** — **Ergonomie UI (liste du 6 déc.)** — commits `23cfc5a`
  (accueil groupé par type + engrenage dans la barre de recherche), `082a24c`
  (éditeur Kodi déplacé de la modale vers la page de réglages, style
  calendrier Nextcloud ; `InstanceEditor.qml` supprimé), `70bb11b` (corbeille
  compacte en bout de ligne dans les réglages RSS) et `f3f9c08` (thème clair :
  cadran d'horloge choisi selon l'encre des widgets, aiguilles en rectangles
  rouges, boutons Jour/Semaine/Mois/Année et grille du calendrier Nextcloud
  dessinés à l'encre du thème).
  **RPM `2.5.0-29`** construit dans `out/` depuis l'AppImage du jour ;
  `%changelog` et `Release: 29` corrects, `pages/kodi/Settings.qml` présent et
  `pages/kodi/InstanceEditor.qml` absent de l'archive. Reconstruits aussi :
  AppImage et `.click` arm64. Vérifié en `clickable desktop` (thème sombre et
  clair, XSendEvent) : vue groupée par sections, engrenage de l'accueil dans
  la barre, carte « New Kodi configuration » inline (dont le flux `+ Add a
  configuration`), corbeille RSS compacte, cadran et aiguilles nets sur fond
  clair, boutons de mode et grille du calendrier visibles sur fond clair. Le
  `.deb` de `out/` est ancien (2026-12-02) et n'inclut pas ces changements.
  Non testé dans le RPM lui-même (pas de session desktop Mageia) ; rendu
  tactile et rotation à valider sur l'appareil.
  Empreintes actuelles : RPM
  `b8cd0d978ae2b7838657fdbea1744a95b3436ccef81248e8223c8e7abbf5dcba`,
  AppImage `70a90183cb530ae4144c82bf1cb1c29227884113e001a406100c8b5f852c172a`,
  `.click` `9ca439dc395b640903881fe418d3d00b050b2f2ee1c7e2b664e4302ca5768f34`.
- **2026-12-06 (midi)** — **Barre du bas + lisibilité fond clair** — commit
  `c7ea601` : la barre du bas ne centre plus le rang d'icônes (l'icône de la
  page courante voyage vers la droite sans que les autres bougent, puis le
  rang glisse pour la garder épinglée à la limite droite, miroir vers la
  gauche, Home au bord gauche par défaut ; rang tronqué par la fenêtre
  formée par le bouton trois-points) ; pages Nextcloud files, TV guide et
  TVHeadend dessinées à l'encre du thème au lieu du blanc dur (grilles,
  contours, libellés, flèches) ; derniers libellés gris du calendrier
  Nextcloud à la même encre ; la liste Nextcloud files affiche désormais la
  date de dernière modification (`getlastmodified` dans le PROPFIND).
  **RPM `2.5.0-30`** construit dans `out/` depuis l'AppImage du jour ;
  `%changelog` et `Release: 30` corrects ; `getlastmodified` et
  `keepCurrentVisible` vérifiés dans le `Main.qml` et le
  `NextcloudFolders.qml` embarqués. Reconstruits aussi : AppImage et
  `.click` arm64.
  Vérifications : `qmllint` sans erreur ; comportement de la barre validé
  par simulation de la logique de bornage ; l'app démarre avec ce build en
  `clickable desktop` sans erreur QML (logs conteneur propres). **Pas de
  capture fond clair** : la session X du poste de développement est tombée
  en cours de validation (`XGetImage` en BadMatch, xauth tronqué) ; le
  rendu clair des trois pages et le glissement de la barre restent à
  confirmer visuellement. Non testé dans le RPM lui-même (pas de session
  desktop Mageia) ; tactile et rotation à valider sur l'appareil.
  Empreintes actuelles : RPM
  `ec8ec27927c3fbbcc393b77f549ec877c2d0459d428320f2a1b4b2ca8dee81ed`,
  AppImage `5a0a6b5c2c90e48c35722d3a864fd7527b380fe596878db4edd553764b19e0cb`,
  `.click` `e766f56b13b7641537a5e40ffba9e28c0368db95dd073b111226e51d56e91999`.
- **2026-12-06 (après-midi)** — **Engrenage hors de la barre de recherche**
  — commit `6b9d09a` : sur Home, la pill de recherche s'arrête désormais à
  l'engrenage, qui siège à sa droite, hors de la barre (il continue de
  suivre le défilement de la rangée). Vérifié en `clickable desktop` sur
  fond clair (capture : la pill finit avant l'icône, placeholder élidé).
  **RPM `2.5.0-31`** construit dans `out/` depuis l'AppImage du jour ;
  `%changelog` et `Release: 31` corrects ; l'ancrage
  `right: homeSettingsGear.left` de la pill est présent dans le
  `Home.qml` embarqué. Reconstruits aussi : AppImage et `.click` arm64.
  Non testé dans le RPM lui-même (pas de session desktop Mageia) ; rendu
  tactile et rotation à valider sur l'appareil.
  Empreintes actuelles : RPM
  `da23b6b78d418fa8a7220f35df82e6d90f74c9dedf5c42fb3ac9b8523dfa4ba0`,
  AppImage `73dc35eae8bcff625ee6b1619dc78e166713bc04a10d3c5899f8952897ff572a`,
  `.click` `1ddeb347b78e88486a46742f214848ba3b428f6de81720685f7ef37df9d08a0f`.
