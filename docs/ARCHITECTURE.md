# Architecture — Launcher Modular

Document de référence sur la structure de l'application, destiné aux
développeurs et aux agents de code. Il décrit **ce qui est stable** :
organisation, modules, contrats et procédures. Les défauts connus et le
backlog sont dans `KNOWN_ISSUES.md` (même répertoire). Index de toute la
documentation et sources de vérité : `docs/README.md` ; validation d'un
changement d'interface : `docs/UI_VALIDATION.md`.

> Établi par analyse statique de la branche `develop` (version `2.5.0`).
> Aucune compilation ni exécution (desktop ou appareil) n'a servi à le rédiger.
> En cas de divergence, le code fait foi : corriger ce document.

## 1. Vue d'ensemble

Launcher alternatif plein écran pour Ubuntu Touch / Lomiri. Il affiche des
pages configurables dans un pager circulaire (`ListView`, voir §6.1 ; accueil, agenda, photos, RSS, musique,
vidéos, Nextcloud, tâches, horloge…) et des widgets sur la page d'accueil.

- Identifiant click : `launchermodular.lut11` — licence GPL-3.0
- Dépôt : `github.com/lutin11/launcher-modular` (fork de
  `ruditimmermans/launcher-modular`)
- Traductions : Hosted Weblate (`ubports/launcher-modular`)

## 2. Stack

| Technologie | Usage | Emplacement |
|---|---|---|
| QML (QtQuick 2.12, Lomiri.Components 1.3) | Interface et l'essentiel de la logique | `qml/` |
| JavaScript | Workers (HTTP, parsing RSS), helpers | `qml/**/*.js` |
| C++ / Qt 5 | Binaire principal, plugins d'extension QML | `main.cpp`, `windowcontroller.*`, `plugins/` |
| CMake | Build (builder `cmake` de Clickable) | `CMakeLists.txt`, `plugins/*/`, `po/` |
| gettext / intltool | Traductions, fusion du `.desktop` | `po/` |
| Clickable + Docker | Build, desktop, déploiement | `clickable.yaml` |

Frameworks ciblés : `ubuntu-touch-24.04-1.x` (référence), `20.04`, et
`ubuntu-sdk-16.04` (branches `*-xenial`). `clickable.yaml` n'en fixe aucun :
c'est la variable d'environnement `CLICKABLE_FRAMEWORK` qui sélectionne le
framework (README, CI). CI : `amd64`, `arm64`, `armhf` croisés avec
`ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04`.

Qt 5.15 reste la cible de référence : le port Qt 6 de Lomiri est en cours. Le
code est préparé pour Qt 6 (CMake `-DUSE_QT6=ON`, C++17, APIs C++ compatibles)
et les blocages restants sont listés dans `docs/QT6.md`.

**Contrainte de syntaxe QML (20.04 = Qt 5.12)** : les gestionnaires de signaux
dans `Connections` s'écrivent obligatoirement en style `onSignale: { ... }`.
La syntaxe inline `function onSignale() { ... }` n'existe qu'à partir de
Qt 5.15 : sous Qt 5.12 elle est compilée comme une simple méthode et ne
connecte rien, silencieusement (symptôme : les callbacks réseau ne reviennent
jamais, par exemple le calendrier Nextcloud qui ne se synchronise pas en
20.04 alors que tout fonctionne en 24.04).

## 3. Architecture d'exécution

```
main.cpp  (QGuiApplication + QQmlEngine)
  - context property DebugFlags        (objet que le réglage « Debug logging »
                                        des réglages Home alimente)
  - context property DEBUG_MODE        (portée par DebugFlags : commutable à
                                        chaud, sans recompiler)
  - context property WindowController  (bascule plein écran)
  - polices DSEG7 (resources.qrc)
  - addImportPath(...)                 (chemin arm64 codé en dur)
      |
      v charge
qml/Main.qml   (MainView Lomiri) -- nœud central
  - Settings (Qt.labs.settings) : tous les réglages persistés
  - ListModel : pageModel, customIconModel, favoriteAppsModel
  - Pager circulaire (`ListView` + deux clones aux extrémités) : charge les
    pages (Qt.createComponent + Loader) ; `entryAt()` remplace
    `itemAtIndex()`, absent avant Qt 5.13 (cible 20.04).
    `cacheBuffer` couvre toutes les delegates (coquilles vides : la `Loader`
    interne `active: displayDistance <= 1 || keepAlive` commande seule le
    contenu réel) — une delegate détruite remettrait le modèle à 0 et
    couperait l'audio. La page « Music.qml » pose `keepAlive` pour que la
    lecture survive aux sauts de pages
  - barre basse (icônes des pages + bouton 3 points ouvrant la modale de
    gestion des pages `components/PagesModal.qml`) + panneau de réglages du
    bord bas (item, pas un Drawer) : Pagemanagement, Autostart,
    Help ; engrenage en haut à droite ouvrant les réglages de la page
    affichée (masqué si la page n'a pas de Settings.qml)
      |                                   |
      | imports statiques                 | chargement dynamique
      v                                   v
Plugins C++ (singletons QML)         Pages (embarquées ou
                                     ~/.launchermodular/pages/)
```

Principes :

1. **Le C++ est un fournisseur de services.** Chaque plugin expose une classe
   (en général un singleton via `qmlRegisterSingletonType`). Toute la logique
   applicative vit en QML/JS.
2. **Les pages sont chargées dynamiquement dans le contexte de `Main.qml`.**
   Elles accèdent donc à l'id `launchermodular` (donc
   `launchermodular.settings`) et à `DEBUG_MODE`. Ce couplage implicite est le
   contrat des pages, y compris des pages personnalisées tierces.
3. Pages embarquées et pages externes utilisent le même code ; seul le champ
   `directory` de l'entrée diffère : `"pages/"` pour une page embarquée,
   `MySettings.getHomeLocation() + "/.launchermodular/pages/"` pour une page
   personnalisée (chemin absolu sur le système de fichiers, pas une URL
   `file://` — vérifié dans `Pagemanagement.qml`).

## 4. Structure du dépôt

```
.
├── main.cpp, windowcontroller.{h,cpp}   # binaire natif
├── CMakeLists.txt                       # exécutable, ressources, i18n, install
├── clickable.yaml                       # config Clickable
├── manifest.json.in                     # manifeste click (généré par CMake)
├── launchermodular.apparmor             # profil AppArmor
├── launchermodular.contenthub           # partages Content Hub
├── launchermodular.desktop.in           # fichier desktop (traduit via intltool)
├── resources.qrc, fonts/                # polices DSEG7 (horloge)
├── qml/
│   ├── Main.qml                         # point d'entrée, réglages globaux
│   ├── Pagemanagement, ImportPage, GlobalImportPage,
│   │   Autostart, Help, ChangeLogs, Translators (.qml)
│   ├── pages/                           # pages du pager (+ <nom>/Settings.qml)
│   ├── widgets/                         # widgets de l'accueil (+ Settings)
│   ├── components/                      # composants réutilisables (RSS, formes…)
│   ├── helpers/                         # CachedHttpRequest (worker + cache U1db)
│   └── Jslibs/Processing/               # workers JS (flux, parsing)
├── plugins/                             # extensions QML en C++
├── po/                                  # traductions gettext (~60 langues)
├── assets/                              # logo, icônes, captures
└── .github/workflows/main.yml           # CI : build seulement
```

## 5. Plugins C++ (`plugins/`)

Gabarit commun : un `QQmlExtensionPlugin` (`plugin.cpp/h`), un `qmldir`, un
`CMakeLists.txt` propre ; installation dans `/lib/<triplet>/<Plugin>/`. **Les
plugins sont indépendants entre eux** et ne communiquent que par QML.

| Plugin | Rôle | Qt | Utilisé par |
|---|---|---|---|
| `AppHandler` | Inventaire des apps (dossiers XDG `.desktop`, conteneurs Libertine), résolution des icônes de thème, filtres, favoris, désinstallation, lancement `gio`/`gtk-launch` hors Ubuntu Touch | Core, Qml, Quick, DBus | `Main`, `Home`, `home/Settings`, `FavoriteApp` |
| `MySettings` | Locales utilisateur, fond d'écran via D-Bus AccountsService puis, hors Ubuntu Touch, fond de la session de bureau (KDE/Plasma, Xfce, LXQt, GNOME/Cinnamon/MATE) | Core, Qml, Quick, DBus | `Main`, Musique, Vidéos, Dossiers, Nextcloud, RSS settings, `FavoriteApp`, `Pagemanagement` |
| `Terminalaccess` | Exécution de commandes (`QProcess`, `sh -c`), helpers fichiers, détection de l'invite `sudo` | Core, Qml, Quick, DBus | `Home`, `MusicPlayer`, `NextcloudFolders` |
| `NetworkHelper` | Teste une URL et détecte un flux RSS/Atom ; transporte aussi les requêtes HTTP des pages (CalDAV, TVHeadend, Kodi), les défis Digest étant résolus avec les identifiants du bandeau Basic (`AuthNetworkAccessManager`) ; toute requête est abandonnée au bout de 30 s et remontée en statut 0 (une connexion gelée ne laisse pas un écran bloqué sur « chargement ») | Core, Qml, Quick, DBus | `Rss`, `rss/Settings`, `TvHeadend`, `Kodi`, calendrier et notes Nextcloud |
| `ContactHelper` | Nom d'un contact depuis son id (backend `galera` codé en dur) | Qml, Quick, DBus, Contacts | `Lastcall`, `Lastmessage` |
| `LibertineLauncher` | Lance une app Libertine via `lomiri-app-launch` | Core, Qml, Quick, DBus | `Home` |
| `CalculatorHelper` | Mini-calculatrice (regex puis `QJSEngine`) | Core, Qml, Quick, DBus | `Home`, `widgets/Calculator` |
| `Platform` | Dépendances réellement présentes (fichiers, binaires du `PATH`, providers, un seul service D-Bus évalué paresseusement) et texte de diagnostic | Core, Qml, Quick, DBus | `Main`, `Home`, `Help`, `Pagemanagement`, `home/Settings`, `SearchContact`, `FavoriteContact` |
| `SecureStore` | Chiffrement AES-256-GCM des mots de passe persistés, clé locale 0600 séparée de la configuration | Core, Qml, OpenSSL | `Main`, pages Kodi/TVHeadend, réglages Nextcloud |
| `XmltvHelper` | Téléchargement XMLTV, décompression gzip/zip vers le cache, extraction de la liste des chaînes ; `slim()` produit en arrière-plan (QtConcurrent) une copie filtrée sur une fenêtre horaire pour les gros flux nationaux ; `requestIcon()` télécharge les icônes distantes une par une dans le cache (User-Agent descriptif, réessai sur 429/5xx) pour que les `Image` lisent des fichiers locaux. Fonctions pures dans `xmltvcore.cpp`, couvertes par `tests/xmltvhelper` | Core, Qml, Network, Concurrent, zlib | `TvGuide`, `tvguide/Settings` |

Hors plugins : `WindowController` (plein écran), utilisé par `Clock` et
`Picture`.

## 6. Code QML

### 6.1 `Main.qml`

Cœur de l'application : bloc `Settings` (≈65 propriétés persistées), trois
`ListModel` persistés, pager circulaire des pages, barre de navigation, panneau de
réglages du bord bas, dialogue de création d'icône personnalisée et masque
pédagogique (`Tutorial`, présenté au premier lancement et relançable depuis
l'aide) et écran de choix des pages (`PagesSetup.qml`, ouvert par « Get
started » à la fin de la visite). C'est aussi le principal point de couplage : presque toutes les pages,
widgets et composants référencent `launchermodular`, `settings` et les
`ListModel` racine. Le fond des pages a cinq modes : système (AccountsService
ou session de bureau), fond embarqué, image personnalisée, couleur unie
(palette prédéfinie réglée dans les réglages de Home), ou aucune image ;
le flou et les opacités restent réglables dans les réglages de Home.
Le mode sans image ne rend pas la fenêtre transparente sur desktop : la fenêtre
est ARGB, mais le `Page`/`MainView` de Lomiri peint un fond opaque ; le bureau
ne peut pas apparaître sans remplacer ce style. Le voile de couleur reste
affiché et son opacité règle son mélange, ce qui préserve la lisibilité.

Le pager est un `ListView` horizontal bordé de deux clones (la dernière page en
position 0, la première en position `pageCount + 1`) pour que le balayage
s'enchaîne dans les deux sens. Un delegate reste peint tant qu'il est voisin de
la page courante, afin qu'aucun trou n'apparaisse pendant le glissé, mais la page
qu'il porte ne voit `visible` vrai que lorsqu'elle est l'entrée courante : une
page peut donc brancher un rechargement sur `onVisibleChanged` (Flux RSS,
TVHeadend). L'entrée se lit avec `view.currentEntry` ou `view.entryAt(i)` — jamais
`itemAtIndex()`, apparu avec Qt 5.13 alors que la cible 20.04 est en 5.12.

La barre basse place les icônes des pages dans un viewport découpé entre le
bord gauche de la barre et le bouton de menu (`iconsViewport`) : l'icône de la
page affichée se déplace à chaque changement de page sans que les autres
bougent, bute contre le bord droit (puis gauche) de la fenêtre, et la rangée
glisse alors sous elle pour la maintenir plaquée (`keepCurrentVisible()`, qui
borne `scrollX` entre `cur*pitch` et `cur*pitch + largeur icône − largeur
viewport`).

L'en-tête partagé des pages lit le contrat optionnel `headerTitle` /
`headerActions` de la page affichée (`currentPageActions`). Le delegate de ce
`Repeater` ne lit **pas** `modelData` pour déclencher une action : le passage
par le modèle convertit les objets en `QVariantMap`, où un membre fonction
(`action`) devient `undefined` — la clé survit, la fonction non. Il relit donc
chaque entrée dans `launchermodular.currentPageActions[index]` (une lecture de
propriété `var` rend les valeurs JavaScript inchangées). C'est la cause du
« rien ne se passe » signalé sur le `+` du calendrier : le bouton s'affichait,
son `MouseArea` répondait, l'appel ne partait jamais — et le même défaut
frappait toutes les `headerActions` de toutes les pages.

### 6.2 Pages (`qml/pages/`)

Convention (identique pour pages embarquées et personnalisées) :

```
pages/
├── NomPage.qml            # composant affiché dans le pager
└── nompage/               # nom en minuscules
    ├── Settings.qml       # réglages de la page (pageStack)
    └── assets/{icon.svg, page.png}
```

| Page | Points notables |
|---|---|
| `Home` | Grille d'apps, recherche (apps, contacts, web, calculatrice), favoris, lancement (`terminal:///`, Libertine, `application:///` via Lomiri ou `AppHandler.launchApp` hors Touch), désinstallation |
| `Calendar` | QtOrganizer 5.0 |
| `Clock` | Horloge plein écran (DSEG7), `WindowController` |
| `Picture` | Galerie (FolderListModel, Thumbnailer) |
| `Music` + `music/` | `QtMultimedia`, playlists JSON, copie via `Terminalaccess` |
| `Videos` | FolderListModel + Thumbnailer |
| `Rss` + `rss/` | Singleton `RssModel` (LocalStorage), workers, cache U1db, `NetworkHelper` |
| `Todo` + `todo/` | Singleton `TodoModel` (LocalStorage) |
| `Folders` | Fichiers/dossiers, Content Hub |
| `Notes` + `notes/` | Notes locales (LocalStorage), barre supérieure (rafraîchir, nouvelle note, réglages, aide), éditeur Markdown avec aperçu, rafraîchissement Nextcloud, suppression locale et distante, aide Markdown groupée (tableaux inclus) |
| `NextcloudFolders` | Client WebDAV maison (`XMLHttpRequest` PROPFIND, auth Basic) |
| `NextcloudCalendar` | CalDAV (`NextcloudCalendarModel`), vues jour/semaine/mois/année, cache local des événements pour l'affichage immédiat ; dialogue d'événement à durée à créneaux (`nextcloudcalendar/Duration.js`) |
| `TvGuide` + `tvguide/` | Grille EPG depuis un fichier XMLTV (XML, gzip ou zip) et une playlist IPTV M3U, avec sélection des chaînes à suivre, navigation par fenêtre temporelle et fiche programme en lightbox |
| `Kodi` + `kodi/` | Télécommande JSON-RPC Kodi (navigation, lecture, volume) et grille PVR (`PVR.GetChannels`/`GetBroadcasts`) pour changer de chaîne et enregistrer |
| `TvHeadend` + `tvheadend/` | Grille EPG TVHeadend 4.3, onglet enregistrements programmés/terminés, suppression et programmation via l'API DVR |

### 6.3 Widgets, singletons, composants

- Widgets (`qml/widgets/`, chacun avec son `Settings.qml`) : `Clock`, `Weather`
  (OpenWeatherMap, clé API utilisateur), `Lastcall`, `Lastmessage`, `Event`,
  `Alarm`, `Calculator`, `FavoriteApp`, `FavoriteContact`, `SearchContact`.
- Singletons QML (`pragma Singleton`, via `qmldir`) : `RssModel`, `TodoModel`.
- `pages/Notes.qml` : barre supérieure avec rafraîchissement Nextcloud, nouvelle
  note, réglages de la page et aide Markdown. L'aide est une `Dialog` ouverte au
  premier affichage puis par le bouton `?` ; sa fermeture écrit
  `settings.launcher_markdown_help`. Les exemples sont groupés par usage
  (niveaux de titres dans une seule carte, code en dernier) et chaque carte
  affiche directement son rendu. `pages/notes/markdown.js` gère aussi les
  tableaux, le texte barré et la règle horizontale. Le voile gris de la
  `Dialog` est rendu transparent (`__dimBackgroundColor`), tout en gardant le
  comportement modal. L'éditeur propose rafraîchissement, bascule œil/crayon et
  suppression locale + Nextcloud.
  À la première mise en place d'une page Notes sans note, une note d'exemple
  « Le Markdown » reprend tous les styles avec du Lorem ipsum ; elle est
  supprimable et `settings.launcher_notes_sample` empêche sa recréation.
- `qml/components/` : `FeedsModel`, `Feed`, `FeedItem`, `RssChannel`,
  `RssChannelItems`, `PageUnavailable` (état vide d'une page non chargeable).
  `Tutorial` (masque pédagogique « visite guidée », instancié par `Main.qml` ;
  voit l'application à travers les ids que `Main.qml` lui passe et la propriété
  `tutorialTargets` de la page affichée).
  `qml/PagesSetup.qml` : écran de fin de visite guidée. Il propose un catalogue
  explicite des pages embarquées absentes du lanceur, ajoute les pages cochées,
  enregistre immédiatement `settings.page`, puis propose d'ouvrir les réglages
  des pages Nextcloud qui demandent un compte. Les pages déjà présentes et
  celles dont un module manque ne sont pas proposées.
  `qml/helpers/` : `CachedHttpRequest` (worker + cache U1db),
  `PageRequirements.js` (table page embarquée → modules extérieurs requis).
- Bibliothèques JavaScript pures (`.pragma library`, aucune dépendance QML),
  notamment `pages/nextcloudcalendar/CalDav.js` (corps de requêtes, lecture et
  écriture de l'iCalendar, dont les événements journée entière à fin
  exclusive),
  `pages/nextcloudcalendar/Duration.js` (créneaux de durée du dialogue
  d'événement : `PRESET_MINUTES`, `DEFAULT_MINUTES`, `applyChoice`,
  `displayTimes`), `pages/notes/markdown.js`, `qml/helpers/PageRequirements.js`.
  L'état reste dans la page, le calcul dans la bibliothèque : les deux
  premières sont testées hors QML par node (`tools/tests/`, voir §10).

### 6.4 Capacités : que faire d'une dépendance absente

Le lanceur peut se retrouver sur une machine où un module QML, un binaire ou un
provider manque (versions desktop, `.click` sans pile téléphonique). Règles :

- **l'état vient du plugin `Platform`** (§5), jamais d'une recherche faite dans
  un fichier QML ;
- **une dépendance fausse retire de la composition** : `Loader { active:
  Platform.<capacité> ; source: "…" }`. Un `visible: false` ne suffit **pas** :
  un `import` absent dans un fichier enfant fait échouer tout le composant
  parent, quelle que soit la propriété ;
- **une page déjà enregistrée** dont le module manque est remplacée par
  `components/PageUnavailable.qml`, qui nomme le module (§7, table dans
  `helpers/PageRequirements.js`) ;
- **les listes de sélection** (ajouter une page, réglages des widgets) ne
  proposent pas ce qui ne peut pas fonctionner ;
- **providers contacts et agenda** : `Platform.hasContactsFeature` et
  `hasCalendarFeature` valent vrai sur Ubuntu Touch (pile attendue, non sondable
  depuis le conteneur de référence) et exigent un provider exploitable ailleurs ;
  le nom du provider vient de `Platform.preferredContactManager` ;
- **filtre d'icônes du lanceur** : sur Ubuntu Touch, `Home` et `home/Settings`
  ne gardent que les entrées dont `Icon` est un chemin de fichier
  (`permaFilter("Icon", "/.*$")`). Hors Touch, `AppHandler` résout les noms
  d'icônes de thème en fichiers et le filtre n'est pas appliqué : aucune
  application installée ne disparaît de la grille à cause de son icône.

Détails, vérifications et limites : `docs/PACKAGING_DESKTOP.md` §10.

### 6.5 Démarrage et chargement paresseux

Le premier écran est la page Home. Tout ce qui n'est pas visible ne doit pas
être payé au démarrage, surtout sur les téléphones anciens :

- `Main.qml` ne compile un composant de page que lorsque son `Loader` devient
  actif (page courante, ses deux voisines, ou les pages Home et Music gardées en
  vie). Seule l'entrée réelle de Home est gardée en vie, pas son clone du
  défilement circulaire : deux Home actives superposaient leurs widgets. Home
  garde ainsi sa grille et ses widgets, ce qui supprime le délai au retour
  depuis une autre page ; Music garde le lecteur Audio. Les
  composants déjà compilés sont mémorisés dans `pageComponents` et partagés par
  les deux entrées du défilement circulaire ; une page n'est donc ni parsée ni
  compilée deux fois. Les voisines sont chargées de façon synchrone (voir
  l'avertissement ci-dessous).
- `Home` ne crée un widget que si son réglage est actif. Les widgets qui
  interrogent les contacts, l'agenda, les alarmes ou le réseau sont instanciés
  sur le thread GUI, uniquement quand leur réglage est actif (voir
  l'avertissement ci-dessous). Le cas critique est `Weather` : ses deux `XmlListModel` lancent
  des requêtes dès qu'ils reçoivent une URL, même avec le widget masqué, et un
  délai réseau pouvait retarder la fin du premier écran de plusieurs secondes.
  Il n'est plus instancié que si `widgetVisibleWeather` est vrai, et l'URL
  des modèles n'est affectée qu'une fois la boucle d'événements démarrée.
- `MusicPlayer` n'est instancié que par `Music.qml` : la page Home créait
  auparavant un second lecteur inutilisé, ce qui initialisait QtMultimedia et
  GStreamer avant le premier écran.
- Le fond d'écran est décodé en asynchrone et avec `sourceSize` limité à la
  dimension utile de la fenêtre ; le `FastBlur` n'est rendu que si le rayon de
  flou est supérieur à zéro. Les icônes de la grille sont décodées en
  asynchrone à leur taille d'affichage.
- `NextcloudCalendarModel` conserve un instantané JSON des derniers événements
  dans `settings.nextcloudCalendarCacheJson`, indexé par URL/utilisateur (sans
  mot de passe). La page l'affiche aussitôt, puis `refresh()` remplace le cache
  par les données du serveur ; un échec réseau conserve l'instantané et les
  événements déjà affichés, et un compte changé ou un cache invalide n'affiche
  aucun événement de l'ancien compte.

Avertissement — **`Loader { asynchronous: true }` est interdit dans cette
application** : l'incubation asynchrone d'un `Loader` par le `QQmlEngine`
deadloque le thread GUI sur au moins un téléphone cible (OnePlus N10 5G,
Ubuntu Touch 24.04). Le thread principal reste bloqué dès le démarrage dans un
`futex` qu'aucun autre thread ne réveille : l'application rend son premier
écran mais ne traite plus aucun événement, le tactile comme les minuteurs sont
morts. Constaté sur tous les builds contenant au moins un `Loader asynchronous`
actif (pager des pages ou widgets de Home), disparu dès qu'aucun n'est présent
(bisect par builds sur l'appareil, décembre 2026). `Image { asynchronous: true }`
utilise un autre mécanisme (thread de décodage) et n'a posé aucun problème sur
le même appareil. Les pages personnalisées tierces (`~/.launchermodular/pages/`)
ne peuvent pas être garanties par le code de l'application : l'auteur d'une page
personnalisée doit appliquer la même règle.

Mesure de référence sur le bureau de développement (Mageia, X11, AppImage,
une seule page Home, météo désactivée) : fin de chargement du premier écran
d'environ 0,18 s au lieu de 9 s avant le chargement paresseux de `Weather` ;
RSS d'environ 162 Mo contre 263 Mo. Ces chiffres sont des indicateurs bureau,
pas une validation sur téléphone : le gain réseau et mémoire doit être
revérifié sur l'appareil.

## 7. Dépendances

**Qt C++** : Core/Gui/Qml/Quick (binaire) ; DBus (AppHandler, MySettings,
LibertineLauncher…) ; Contacts (ContactHelper) ; Network (NetworkHelper).
**À l'exécution** : bus D-Bus (AccountsService, Plasma pour le fond d'écran),
`sh`, `lomiri-app-launch`, `click` (Ubuntu Touch) ; `gsettings` sur les
bureaux GNOME/Cinnamon/MATE (facultatif) ; `gio` ou, à défaut, `gtk-launch`
pour lancer les entrées `.desktop` hors Ubuntu Touch
(`AppHandler::launchApp`).

**Modules QML** (résolus à l'exécution, selon le framework — **non vérifiés
par la CI**) :

- Lomiri : `Components 1.3` (+ Popups, ListItems, Themes), `History 0.1`,
  `Contacts 0.1`, `Thumbnailer 0.1`, `Content 1.3`, `Connectivity 1.0`,
  `DownloadManager 1.2`
- Qt : `QtGraphicalEffects 1.12`, `Qt.labs.settings`, `Qt.labs.folderlistmodel`,
  `QtQuick.XmlListModel`, `QtMultimedia 5.12`, `QtOrganizer 5.0`,
  `QtContacts 5.0`, `QtSystemInfo 5.0`, `QtSensors 5.12`,
  `QtQuick.LocalStorage 2.0`, `QtQml.Models`
- Tiers : `U1db 1.0` (cache RSS)

Ces modules ne sont **pas** garantis hors Ubuntu Touch. `Platform` (§5) teste
ceux dont dépend une fonctionnalité, et le code QML retire la fonction plutôt
que de l'afficher vide (§6.4). Les modules importés par `Main.qml`
(`QtGraphicalEffects`, `Qt.labs.folderlistmodel`, `Lomiri.Components`) restent
des dépendances **dures** du démarrage.

## 8. Données et persistance

| Mécanisme | Contenu | Emplacement |
|---|---|---|
| `Qt.labs.settings` (`Main.qml`) | ≈65 réglages, listes JSON `page`/`customIcon`/`favoriteApps`, identifiants Nextcloud | profil click |
| LocalStorage (SQLite) | Flux RSS (`RssModel`), tâches (`TodoModel`) | profil click |
| Fichiers | Playlists, caches musique/Nextcloud (`~/.cache/launchermodular.lut11/`), cache RSS U1db | dossier utilisateur |
| Pages personnalisées | Composants QML | `~/.launchermodular/pages/` |

Les `ListModel` racine sont sauvegardés dans `Component.onDestruction` de
`Main.qml` : un arrêt brutal perd les dernières modifications.

## 9. Internationalisation

- Code : `i18n.tr(...)`. Domaine gettext : `launchermodular.lut11`.
- Extraction `xgettext` vers `po/launchermodular.lut11.pot` (cible CMake
  `generate_pot`), fusion `update_po_files` (`msgmerge`), compilation `.mo` et
  installation par `po/CMakeLists.txt`.
- Traduction via Hosted Weblate (remote Git `weblate`) : **ne pas éditer les
  `.po` à la main**.

## 10. Build, packaging, CI

- `CMakeLists.txt` : exécutable `launchermodular`, ressources Qt,
  `configure_file(manifest.json.in)` (`@CLICK_ARCH@` fourni par
  dpkg-architecture ; `@CLICK_FRAMEWORK@` n'est défini nulle part dans le
  CMake et dépend du système de build — Clickable — pour être substitué),
  installation de `qml/`, `assets/`, manifeste, AppArmor, desktop, contenthub,
  `.mo`, plugins.
- AppArmor : template `unconfined` avec `policy_groups` calendar, networking,
  history, contacts, connectivity. **Décision délibérée, pas un défaut** : le
  launcher exécute des commandes shell (`Terminalaccess`, icônes
  `terminal:///`, lancement Libertine) et inventorie les fichiers d'autres
  paquets (`.desktop`, conteneurs Libertine) — impossible sous confinement
  click, les `policy_groups` seuls ne couvrant que des accès typés.
  L'OpenStore encadre ce cas : privilèges étendus ⇒ revue manuelle avec
  lecture du code source (app open source exigée, justification à fournir —
  open-store.io/submit, docs.ubports.com « AppArmor Policy Groups »). Ne pas
  étendre ce choix sans justification.
- Commandes Clickable : voir `AGENTS.md` (section Clickable).
- CI (`.github/workflows/main.yml`) : matrice `arch × framework`,
  `clickable build --libs --app`, artefacts `.click`.
- Tests : `node tools/tests/run.mjs` exécute les tests des bibliothèques
  JavaScript pures (`tools/tests/*.test.mjs`, node sur l'hôte, zéro
  dépendance, l'application n'est pas lancée). La CI ne les lance pas.
- **Aucun test automatisé de l'application n'existe ; la CI ne fait que
  compiler.** Un test vert ne prouve ni le comportement QML, ni la présence
  des modules importés à l'exécution.
- **Versions desktop (`.deb`, AppImage) : non réalisées.** Clickable ne produit
  que du `.click` ; l'installation est pensée pour ce format
  (`CMAKE_INSTALL_PREFIX` et `DATA_DIR` valant `/`). L'étude de faisabilité —
  contrainte d'installation, dépendances réelles, fonctions indisponibles hors
  Ubuntu Touch, détection des capacités à ajouter, coûts de maintenance — est
  dans `PACKAGING_DESKTOP.md` (même répertoire).

## 11. Procédures

### Ajouter un réglage
Déclarer la propriété dans le bloc `Settings` de `Main.qml`, puis l'utiliser via
`launchermodular.settings.<nom>`. Une propriété non déclarée échoue à
l'exécution.

### Ajouter une page
1. Créer `pages/NomPage.qml`, `pages/nompage/Settings.qml` et
   `pages/nompage/assets/{icon.svg,page.png}`.
2. L'enregistrer comme entrée de `pageModel`. `Pagemanagement.qml` ajoute
   l'entrée au toucher (scan des deux dossiers via `FolderListModel`) ;
   `Main.qml` recharge la liste depuis `settings.page` au démarrage et en
   écrit une entrée par défaut. Forme exacte d'une entrée :

   ```qml
   // launchermodular.pageModel — append (Pagemanagement.qml)
   {
       "name": fileName,        // nom du fichier, ex. "Home.qml"
       "icon": <chemin icône>,  // "pages/<nomminuscule>/assets/icon.svg"
                                // ou absolu pour une page personnalisée
       "data": {},              // objet JSON libre persisté, injecté dans la
                                // page sous le nom "pageData"
       "directory": "pages/",   // page embarquée ; page personnalisée :
                                // MySettings.getHomeLocation()
                                //   + "/.launchermodular/pages/"
       "uid": "p…"              // identifiant stable, généré par
                                // launchermodular.newPageUid() ; il indexe
                                // settings.pageConfigsJson
   }
   ```

L'icône n'est pas un prérequis : elle se résout à l'affichage par
`launchermodular.pageIcon(page)` — l'entrée `icon` si le fichier existe, sinon
`pages/<nomminuscule>/assets/icon.svg`, sinon `assets/default-page-icon.svg`
(le « ? » d'une page sans icône), et `Terminalaccess.fileExists` sert à tester
l'existence (`Qt.file` n'est pas disponible dans ce moteur). Une page
personnalisée peut donc être ajoutée sans icône ; si son auteur en ajoute une
plus tard dans `~/.launchermodular/pages/<nom>/assets/icon.svg`, elle est
utilisée sans que la configuration enregistrée ait à changer.

La page de réglages reçoit `pageIndex` (position), `pageName` et `pageUid`
(stable) via `pageStack.push()`. Une page tierce doit déclarer ces trois
propriétés pour les recevoir sans avertissement.

   Le `Loader` de `Main.qml` instancie `Qt.createComponent(model.directory +
   model.name)` ; l'entrée par défaut créée au premier lancement est
   `{"name": "Home.qml", "icon": "pages/home/assets/icon.svg", "data": {},
   "directory": "pages/"}`. La création passe par
   `pageLauncher.pageComponent()` et `pageComponents` : le composant est créé
   depuis le contexte stable de la page et réutilisé, y compris quand le modèle
   de pages change pendant que le lanceur tourne.
3. Ajouter les chaînes avec `i18n.tr(...)` ; les `.po` sont régénérés via la
   cible CMake `generate_pot`, pas à la main.
4. Vérifier que tout import QML utilisé existe sur le framework cible. Si la
   page dépend d'un module **extérieur au projet** (`Lomiri.Thumbnailer`,
   `Lomiri.Content`, `QtMultimedia`…), l'inscrire dans
   `qml/helpers/PageRequirements.js` : la liste « ajouter une page » la retirera
   et `Main.qml` affichera `PageUnavailable` là où elle est déjà configurée
   (§6.4). Si elle doit être proposée à la fin de la visite guidée, l'ajouter
   aussi au catalogue de `qml/PagesSetup.qml` (fichier, titre, description,
   `needsSetup`) ; une page absente de ce catalogue reste disponible via
   « Gérer les pages ».
5. Facultatif — offrir la visite guidée (`qml/components/Tutorial.qml`) :
   exposer à la racine de la page une carte `tutorialTargets` dont les clés sont
   citées par les étapes et les valeurs les éléments à encadrer.

   ```qml
   // pages/Home.qml
   property var tutorialTargets: ({
       "search": search, "widgets": rowWidgets, "widgetsMore": rowWidgetsM,
       "favorites": favoriteAppWidget, "apps": listColumnApps
   })
   ```

   Une page sans `tutorialTargets` reste compatible : la visite ne garde alors
   que les étapes sans cible (bienvenue, gestion des pages). Le nom
   `main.bottomBar` désigne la barre de navigation que `Main.qml` passe à
   `Tutorial`, commune à toutes les pages ; un autre nom en `main.` ne
   correspond à rien et son étape est écartée. La dernière étape ouvre
   `qml/PagesSetup.qml` : l'utilisateur y choisit les pages à ajouter et peut
   compléter le compte des pages Nextcloud juste après leur ajout.

### Ajouter un widget
Créer `widgets/Nom.qml` et `widgets/nom/Settings.qml`, puis l'intégrer à
`pages/Home.qml` en suivant un widget existant (par exemple `Calculator`). Si le
widget importe un module extérieur, l'insérer dans un
`Loader { active: Platform.<capacité> ; source: "…" }` comme `Lastcall` ou
`Event`, et masquer l'interrupteur correspondant dans `pages/home/Settings.qml`
(§6.4).

### Ajouter un plugin C++
Créer `plugins/<Nom>/` sur le modèle d'un plugin existant
(`CMakeLists.txt`, `plugin.cpp/h`, `qmldir`), enregistrer le type avec
`qmlRegisterSingletonType` si c'est un service, puis déclarer le plugin : le
`CMakeLists.txt` racine ne fait qu'appeler `add_subdirectory(plugins)`, et
c'est `plugins/CMakeLists.txt` qui liste un `add_subdirectory` par plugin.

```cmake
# CMakeLists.txt (racine)
add_subdirectory(plugins)

# plugins/CMakeLists.txt — une ligne par plugin
add_subdirectory(AppHandler)
# ... (MySettings, NetworkHelper, XmltvHelper, Terminalaccess, ContactHelper,
#      LibertineLauncher, CalculatorHelper, Platform, SecureStore)
```

Chaque plugin s'installe avec son propre `CMakeLists.txt` (le modèle à
copier) :

```cmake
find_package(Qt5 REQUIRED COMPONENTS Core Qml Quick DBus)
add_library(${PLUGIN} MODULE ${SRC})
target_link_libraries(${PLUGIN} Qt5::Core Qt5::Qml Qt5::Quick Qt5::DBus)
set(QT_IMPORTS_DIR "/lib/${ARCH_TRIPLET}")   # via dpkg-architecture
install(TARGETS ${PLUGIN} DESTINATION ${QT_IMPORTS_DIR}/${PLUGIN}/)
install(FILES qmldir DESTINATION ${QT_IMPORTS_DIR}/${PLUGIN}/)
```

Le `qmldir` contient `module <Nom>` + `plugin <Nom>` ; l'import QML
`import <Nom> 1.0` est résolu à l'exécution depuis ce chemin d'installation.
Pas de dépendance C++ vers un autre plugin.

## 12. Contrats et invariants à préserver

- L'id `launchermodular` et `DEBUG_MODE` restent accessibles aux pages
  (compatibilité des pages tierces).
- Convention de nommage des pages et de leurs `Settings.qml`.
- Visite guidée : contrat optionnel `tutorialTargets` (clés offertes par
  `Home.qml` : `search`, `widgets`, `widgetsMore`, `favorites`, `apps`) et ids
  `view`, `pageRepeater`, `bottomBarLayout` de `Main.qml`. Renommer l'un d'eux
  fait disparaître l'étape correspondante de la visite, sans erreur.
- `PageStack` (Lomiri Components 1.3, déprécié) : `pageLauncher` est un enfant
  déclaratif du `PageStack` et n'y est jamais poussée (`PageStack.qml` du
  framework place les enfants dans un nœud inactif). Sur le lanceur, `depth`
  vaut donc `0` et `currentPage` vaut `null` ; `depth === 1` signifie « une
  page poussée par-dessus le lanceur ». Pour tester « l'utilisateur est sur le
  lanceur », écrire `!pageStack.currentPage` — la condition posée sur l'instance
  de `Tutorial` dans `Main.qml`. Tous les boutons « retour » reposent sur cette
  pile à un seul niveau.
- Plugins indépendants ; la composition se fait uniquement en QML.
- Détection des dépendances : un seul producteur, le plugin `Platform`. Une
  capacité fausse **retire** la fonction de la composition (`Loader`), ne la
  cache pas avec `visible` — un `import` manquant casse le composant parent
  (§6.4).
- `Terminalaccess` : un seul `QProcess` partagé, appels bloquants — ne pas
  empiler de commandes concurrentes ni ajouter d'appels bloquants.
- Versions dupliquées à modifier ensemble : `manifest.json.in`, `appVersion`
  (`Main.qml`), `ChangeLogs.qml`.
- CalDAV, journée entière : un événement `VALUE=DATE` a une **fin exclusive**
  (`DTEND` au lendemain, sinon le serveur supprime le jour). La page affiche le
  dernier jour inclusif ; la conversion dans les deux sens appartient à
  `Duration.displayTimes` et `Duration.exclusiveEnd`, la lecture serveur à
  `CalDav.parseCalendarData` (une valeur de `DTSTART` à 8 chiffres = journée
  entière, avec ou sans le paramètre `VALUE`). En édition forcée en
  « personnalisé », enregistrer sans toucher aux heures **conserve** la journée
  (`Duration.keepsAllDay`) : corriger un titre ne doit pas transformer un
  anniversaire en rendez-vous de 24 h pour les autres clients.
- En-tête partagé : le delegate de `headerActions` déclenche l'action lue dans
  `currentPageActions[index]`, jamais dans `modelData` — la conversion du
  modèle en `QVariantMap` réduit les fonctions à `undefined` (§6.1).
- Boutons de durée du dialogue d'événement : le créneau par défaut d'une
  création et la règle « en édition, toujours personnalisé » vivent dans
  `Duration.js` (`DEFAULT_MINUTES`, `initialChoice`), pas dans la page.

## 13. Points sensibles (résumé)

Liste complète, détails et priorités : `KNOWN_ISSUES.md`.

- Sécurité : traitée par l'audit de 2026-11 (voir `SECU.md`) — exécution de
  commandes shell `sudo -S` avec allow-list et mode développeur ;
  identifiants Nextcloud/Kodi/TVHeadend chiffrés sans repli en clair mais clé
  locale à côté (limite documentée) ; `Qt.openUrlExternally` validé par
  `qml/helpers/UrlGuard.js` ; évaluation JS `CalculatorHelper` mono-ligne.
- Robustesse : lancement Libertine synchrone dans le thread GUI ; `Terminalaccess`
  bloquant et mono-processus ; pointeurs bruts `AppInfo` (corrigé sur la branche
  `ergonomie`, voir §2.5 de `KNOWN_ISSUES.md`) ; sauvegarde uniquement à la
  destruction. La propriété `rssFeedChanged`, un temps lue sans être déclarée,
  l'est désormais dans le bloc `Settings` de `Main.qml`.
- Portabilité : dépendances `clickable.yaml` obsolètes ; modules QML legacy à
  vérifier sur 24.04 ; backend contacts `galera` codé en dur. (Le chemin
  d'import arm64 de `main.cpp` est corrigé : `__ARCH_TRIPLET__`.)
- Maintenabilité : fichiers QML monolithiques, logique métier dans les vues,
  aucun test, fichiers parasites suivis dans le dépôt.
