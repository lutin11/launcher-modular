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
| CMake | Build (builder `cmake` de Clickable) | `CMakeLists.txt`, `cmake/`, `plugins/*/`, `po/` |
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

Ce n'est plus une règle reprise de la documentation Qt : elle est **mesurée
dans les deux images de la chaîne de build** (27 décembre 2026), avec une sonde
qui émet un signal devant deux `Connections`, un écrit dans chaque forme.

| Forme écrite | Qt 5.12.8 (`ubuntu-sdk-20.04`) | Qt 5.15.13 (`ubuntu-touch-24.04-1.x`) |
|---|---|---|
| `function onSignale() { … }` | **ne se connecte pas**, et ne le dit pas | se connecte |
| `onSignale: { … }` | se connecte | se connecte, **avec un avertissement de dépréciation** |

Le prix de rester compatible 20.04 est donc cet avertissement sur la cible
haute : c'est ce qu'accepte la décision D8 (§13 de
`docs/work/refacto-qualite/design-refacto-qualite.md`), parce qu'une fonction
qui ne fait rien sur une cible sans aucun journal est plus chère qu'un
avertissement sur l'autre. Qt 6 retire cette forme implicite dans
`Connections` : voir `docs/QT6.md`. La règle est tenue par
`sh tools/debug/connections-syntax-check.sh` — ni Docker ni arbre de build,
donc en début de relecture, et en première étape du job CI `verify`.

## 3. Architecture d'exécution

```
main.cpp  (QGuiApplication + QQmlEngine)
  - context property DebugFlags        (objet que le réglage « Debug logging »
                                        des réglages Home alimente)
  - context property DEBUG_MODE        (portée par DebugFlags : commutable à
                                        chaud, sans recompiler)
  - context property WindowController  (bascule plein écran)
  - polices DSEG7 (resources.qrc)
  - addImportPath(...)                 (LAUNCHERMODULAR_IMPORT_DIR, puis
                                        lib/<triplet> et modules Lomiri)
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
    affichée (grisé et message si la page n'a pas de Settings.qml)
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
├── cmake/                               # SetDesktopIcon, LauncherModularPlugin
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
└── .github/workflows/main.yml           # CI : build + job verify (écrit,
                                         # jamais exécuté sur Actions)
```

## 5. Plugins C++ (`plugins/`)

Gabarit commun : un `QQmlExtensionPlugin` (`plugin.cpp/h`), un `qmldir`, un
`CMakeLists.txt` qui appelle `launchermodular_add_plugin` de
`cmake/LauncherModularPlugin.cmake` ; installation dans
`/lib/<triplet>/<Plugin>/`. **Les plugins sont indépendants entre eux** et ne
communiquent que par QML.

| Plugin | Rôle | Qt | Utilisé par |
|---|---|---|---|
| `AppHandler` | Inventaire des apps (dossiers XDG `.desktop`, conteneurs Libertine), résolution des icônes de thème, filtres, favoris, désinstallation, lancement `gio`/`gtk-launch` hors Ubuntu Touch | Core, Qml | `Main`, `Home`, `home/Settings`, `components/Tutorial`, `components/ActionLauncher` (`FavoriteApp` n'en a que l'import, aucun usage) |
| `MySettings` | Locales utilisateur, fond d'écran via D-Bus AccountsService puis, hors Ubuntu Touch, fond de la session de bureau (KDE/Plasma, Xfce, LXQt, GNOME/Cinnamon/MATE) | Core, Qml, DBus | `Main`, Musique, Vidéos, Dossiers, Nextcloud, RSS settings, `FavoriteApp`, `Pagemanagement` |
| `Terminalaccess` | Exécution de commandes (`QProcess`, `sh -c`), helpers fichiers (copie, lien dur, écriture), détection de l'invite `sudo` | Core, Qml | `Home`, `MusicPlayer`, `NextcloudFolders`, `components/ActionLauncher` |
| `NetworkHelper` | Teste une URL et détecte un flux RSS/Atom ; transporte aussi les requêtes HTTP des pages (CalDAV, TVHeadend, Kodi), les défis Digest étant résolus avec les identifiants du bandeau Basic (`AuthNetworkAccessManager`) ; toute requête est abandonnée au bout de 30 s et remontée en statut 0 (une connexion gelée ne laisse pas un écran bloqué sur « chargement ») | Core, Qml, Network | `Rss`, `rss/Settings`, `TvHeadend`, `Kodi`, `HiFi`, calendrier et notes Nextcloud |
| `ContactHelper` | Nom d'un contact depuis son id (backend `galera` codé en dur) | Core, Qml, Contacts | `Lastcall`, `Lastmessage` |
| `LibertineLauncher` | Lance une app Libertine via `lomiri-app-launch` | Core, Qml | `components/ActionLauncher` (seul import depuis l'extraction du lancement hors de `Home`, lot « Aujourd'hui » 29 décembre) |
| `CalculatorHelper` | Mini-calculatrice (regex puis `QJSEngine`) | Core, Qml | `Home`, `widgets/Calculator` |
| `Platform` | Dépendances réellement présentes (fichiers, binaires du `PATH`, providers, modules QML dont `QtQuick/XmlListModel`, un seul service D-Bus évalué paresseusement) et texte de diagnostic | Core, Qml, Gui, DBus | `Main`, `Home`, `Help`, `Pagemanagement`, `home/Settings`, `SearchContact`, `FavoriteContact` |
| `SecureStore` | Chiffrement AES-256-GCM des mots de passe persistés, clé locale 0600 séparée de la configuration | Core, Qml, OpenSSL | `Main`, pages Kodi/TVHeadend/HiFi, réglages Nextcloud |
| `XmltvHelper` | Téléchargement XMLTV, décompression gzip/zip vers le cache, extraction de la liste des chaînes ; `slim()` produit en arrière-plan (QtConcurrent) une copie filtrée sur une fenêtre horaire pour les gros flux nationaux ; `requestIcon()` télécharge les icônes distantes une par une dans le cache (User-Agent descriptif, réessai sur 429/5xx) pour que les `Image` lisent des fichiers locaux. Fonctions pures dans `xmltvcore.cpp`, couvertes par `tests/xmltvhelper` | Core, Qml, Network, Concurrent, zlib | `TvGuide`, `tvguide/Settings` |

Hors plugins : `WindowController` (plein écran), utilisé par `Clock` et
`Picture`.

## 6. Code QML

### 6.1 `Main.qml`

Cœur de l'application : bloc `Settings` (75 propriétés persistées), trois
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

Arrivé sur un clone, le pager ne peut pas y rester : `settleViewIndex()` le replace
sur l'entrée réelle que le clone duplique, saut rendu invisible par
`goToDisplay(i, true)`. La cible dépend de *comment* le clone a été atteint. Un
balayage qui s'arrête là (`view.moving` ou `view.dragging` au moment du changement
d'index, mémorisé dans `cloneReachedBySwipe`) exprime la page que le clone
représente : la cible est `realToDisplay(displayToReal(currentIndex))`. L'index où
la `ListView` se gare pendant la (re)construction de la liste des pages ne veut
rien dire : la cible reste la page mémorisée, `lastRealIndex` (c'est le comportement
qui empêche le lanceur de s'ouvrir sur la dernière page sous 20.04). Se fier à
`lastRealIndex` dans les deux cas cassait le premier balayage après un lancement :
la garde `ignoreCloneIndex` reste armée tant qu'aucune page réelle n'a été courante
une fois, donc un démarrage sans changement d'index refusait de mémoriser le clone
et le saut ramenait sur la première page — le geste paraissait avalé. Deuxième
piège du même saut : l'entrée visée n'est pas voisine du clone (ses voisines sont
aux deux bouts de la liste), son `Loader` dort donc ; `settleTargetEntry` la réveille
et le saut attend, sur un petit nombre d'essais, que le delegate ait un contenu.
Sans cette attente le saut posait la vue sur un delegate vide et le fond de la
fenêtre restait affiché le temps que la page se construise : quelques millisecondes
sur le bureau, quelques dizaines de plus sur un téléphone, donc visible.

Deux règles commandent encore ce saut, toutes deux mesurées sur un OnePlus N10 où
elles produisaient une page vide :

- **Le saut se fait au repos.** `settleViewIndex()` s'arrête tant que
  `view.moving` ou `view.dragging` : écrire `contentX` pendant la décélération
  d'un flick, c'est écrire avant une animation qui tient encore la valeur et qui
  finit sa course ailleurs. `onMovementEnded` rejoue la fonction quand le
  mouvement est fini ; rester un instant sur le clone ne se voit pas, il montre
  la même page que sa destination.
- **La position d'arrivée se lit sur le delegate** (`entryAt(index).x`, dans
  `goToDisplay(i, true)`), jamais calculée en `index × largeur`. Le produit n'est
  juste que si la rangée commence à 0 sans espace : après un redimensionnement de
  la fenêtre (le téléphone donne sa taille réelle à l'app juste après le
  lancement, 945×1468 → 1080×2183), la `ListView` décale toute sa mise en place —
  13 entrées de 1080 y donnaient `contentWidth=16200` avec l'entrée visée en
  `x=3240`, alors que le saut écrivait 1080 : la vue se garait dans les 2160 px
  vides devant la première page, donc sur le fond de la fenêtre.

La page que le pager doit retrouver est mémorisée **par son identité, pas par son
numéro** : `rememberReal(real)` garde `lastRealIndex` *et* `lastRealUid`,
`rememberedRealIndex()` résout ce uid dans `pageModel` et retombe sur le numéro si
le uid est inconnu (liste enregistrée avant les uid, ou page viennent supprimée).
Sans le uid, retirer une page n'importe où avant la page courante décale tous les
numéros suivants : le lanceur avançait d'une page et l'engrenage de la page
proposait la configuration de cette autre page (mesuré sur le bureau, sur Horloge :
supprimer Calendar laissait le lanceur sur Images). Le même uid est ce que la
gestion des pages utilise pour ses lignes et pour la configuration par page.

Autre piège mesuré sur le modèle de pages (`ListModel` exposé par une propriété,
Qt 5.15) : `launchermodular.pageModel.move(a, b, 1)` ne fait **rien**, alors que
`var pages = launchermodular.pageModel; pages.move(a, b, 1)` déplace l'entrée (et
qu'un simple `get()` préalable débloque aussi l'appel en chaîne). Les deux chemins
de réordonnancement lisent donc le modèle dans une variable. Un `move` ne change
pas `count` : ni le pager ni la barre du bas ne reliraient le modèle après un
déplacement. D'où `pageModelRevision`, incrémenté par `pageReordered()` (l'unique
point d'entrée appelé après un `move`) et **lu dans les liaisons qui transforment
une position en page** (`sourceComponent` du delegate du pager, `keepAlive`,
l'icône et le nom accessible de la barre) : ces lectures n'ont aucun effet sur la
valeur, elles créent la dépendance qui force la relecture. `pageReordered()`
appelle ensuite `clampViewIndex()`, donc l'encrage par uid : l'utilisateur reste
sur la page qu'il lisait, qui a bougé avec lui.

Les pages et leurs réglages ne doivent pas lire leurs données par position :
`launchermodular.pageDataFor(pageUid, pageIndex)` résout d'abord l'uid (la
position n'est qu'un repli pour une entrée sans uid, enregistrée avant leur
existence). Une page lue par `pageModel.get(pageIndex).data` garde un numéro périmé
après un déplacement ou une suppression ailleurs dans la liste, et deux pages du
même type (deux Notes, deux Nextcloud) ne peuvent pas se distinguer autrement.

La barre basse place les icônes des pages dans un viewport découpé entre le
bord gauche de la barre et le bouton de menu (`iconsViewport`). Tant que la
rangée tient dans la fenêtre, elle flotte centrée sur l'écran (`centerOffset`,
calculé sur `bottomBarLayout.width` et non sur la fenêtre) et un glissement
horizontal sur la barre change de page. Quand elle déborde, la barre devient un
carrousel circulaire : la rangée est dessinée deux fois (`Repeater`,
`pageCount × 2`) et sa translation `carouselX` est maintenue dans
`(-période, 0]` (`period = pageCount × pitch`, `wrapped()`), si bien que tourner
dans un sens ou l'autre ne montre jamais de trou. **Seul un doigt déplace la
rangée** : un glissement horizontal **sur la barre** défile les icônes sans
jamais changer la page (`shiftBy()`), et un glissement **sur une page** entraîne
la rangée d'un pas par page (`onDragStarted` mémorise la position de départ,
`pageProgress = view.contentX / view.width` la suit, `movementEnded` cale), donc
les pages et leurs icônes voyagent ensemble et l'icône courante garde sa place.
Choisir une page ne déplace rien : le toucher d'une icône (`realIndexAt()` mesuré
au `onReleased` du `MouseArea` de la barre, pas dans les delegates) comme la
navigation clavier changent la page sans toucher à `carouselX` — le chemin du
toucher le signale par `selectionFromTap` pour que la restauration de visibilité
s'efface. En fin de défilement la rangée se cale sur l'icône la plus proche
(`snap()`). Elle n'est jamais recentrée sur la page courante : elle ne voyage
que juste assez pour ramener une icône courante sortie du champ
(`keepCurrentVisible()`, qui borne `scrollX` tant que la rangée tient et vise
sinon la position alignée sur un pas la plus proche, distance mesurée modulo la
période). La copie de carrousel n'est pas atteignable au clavier ni à
l'accessibilité : une page doit se trouver une fois.

Attention à la portée dans un `Connections` écrit `function onX() { … }` : la
fonction est évaluée dans la portée de la racine du composant, pas de l'objet
qui la contient ; les propriétés voisines doivent être nommées par leur id, sous
peine d'un `ReferenceError` visible uniquement à l'exécution (`qmllint` se tait).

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

Le plein écran global (`settings.fullScreen`, basculé par un double appui de
l'horloge ou un appui sur une photo) masque l'en-tête partagé et rend sa bande
à la page (`pageHeaderHeight` vaut alors 0), verrouille le pager et laisse le
`ScreenSaver` unique de `Main.qml` empêcher la mise en veille ; `Music.qml`
garde le sien pendant la lecture. Le retour en mode fenêtré rétablit la
veille.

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
| `Music` + `music/` | `QtMultimedia` confiné à `music/MusicPlayer.qml` (type `Audio`) ; playlists JSON, lien dur de la piste dans le cache applicatif via `Terminalaccess`, avec repli en copie si les deux dossiers ne sont pas sur le même système de fichiers (MediaHub/AppArmor exige un chemin sous le cache sur appareil) ; `keepAlive` du pager dépend de cet `Audio` |
| `Videos` | FolderListModel + Thumbnailer |
| `Rss` + `rss/` | Singleton `RssModel` (LocalStorage), workers, cache U1db, `NetworkHelper` |
| `Todo` + `todo/` | Singleton `TodoModel` (LocalStorage) |
| `Folders` | Fichiers/dossiers, Content Hub |
| `Notes` + `notes/` | Notes locales (LocalStorage), barre supérieure (rafraîchir, nouvelle note, réglages, aide), éditeur Markdown avec aperçu, rafraîchissement Nextcloud, suppression locale et distante, aide Markdown groupée (tableaux inclus) |
| `NextcloudFolders` | Client WebDAV (`NetworkHelper` + `WebDav.js`, auth Basic via `HttpAuth.js`) ; l'`XMLHttpRequest` brut ne reste que pour le téléchargement binaire |
| `NextcloudCalendar` | CalDAV (`NextcloudCalendarModel`), vues jour/semaine/mois/année, cache local des événements pour l'affichage immédiat ; dialogue d'événement à durée à créneaux (`nextcloudcalendar/Duration.js`) |
| `TvGuide` + `tvguide/` | Grille EPG depuis un fichier XMLTV (XML, gzip ou zip) et une playlist IPTV M3U, avec sélection des chaînes à suivre, navigation par fenêtre temporelle et fiche programme en lightbox |
| `Kodi` + `kodi/` | Télécommande JSON-RPC Kodi : trois rangées de touches du même composant `kodi/RemoteKey.qml` — pavé à quatre directions (`Input.Left`/`Right`/`Up`/`Down`, `Input.Select`), ligne Accueil/Back (`Input.Home`/`Input.Back`), ligne de lecture à six touches dans l'ordre voulu par le mainteneur (piste précédente, saut arrière, stop, lecture/pause, saut avant, piste suivante — les sauts par `Player.Seek`, étapes `smallbackward`/`smallforward` de Kodi) — plus le volume, et la grille PVR (`PVR.GetChannels`/`GetBroadcasts`) pour changer de chaîne et enregistrer. Sous la barre de volume, un encadré décrit ce qui est lu (titre, métadonnées — dont le nom de la chaîne `channel` pour un direct —, résumé de `Player.GetItem`) ou dit qu'aucune information n'est disponible — les règles de ce texte sont dans `kodi/KodiItem.js`, couvert par `tools/tests/kodiitem.test.mjs`. Les noms demandés à Kodi et les durées réelles des sauts sont mesurés sur un Kodi 21.3 réel le 31 décembre (design §11 du chantier `kodi-navigation-lecture`) |
| `HiFi` + `hifi/` | Télécommande réseau pour radios Frontier Silicon (API `fsapi`, mesurée sur TechniSat DIGITRADIO 143 CD et Majority Quadriga, firmware V4.6.x) : liste d'appareils **saisis à la main** (UPnP 1900 fermé et SSDP muet sur ces modèles), puis vue commandes — barre de volume **à la présentation de la page Kodi** (pastille d'icône pour le muet, curseur, nombre — les touches − / + ont été ôtées le 31 décembre sur demande), liste des sources **construite à partir de `LIST Mode`** (les clés diffèrent d'un modèle à l'autre, aucune table en dur). Le transport est le `NetworkHelper` de l'application (un `GET` par commande), **sans C++ ni dépendance nouvelle**. Toute la grammaire mesurée tient dans `hifi/FsApi.js` : le point d'entrée se découvre par `GET /device`, un `200` sans `<status>` n'est **pas** un succès, `LIST_GET_NEXT` se paie d'une requête par page (la page suivante se demande avec la **clé du dernier reçu**, `<listend/>` marque la dernière), une liste relue trop tôt est **vide** sur ces firmwares, et `powerState` répond tantôt en toutes lettres tantôt en nombre. `hifi/HiFiConfig.js` porte le modèle persisté (`{id, name, host, password}`), **rangé dans le fichier de configuration de la page** (`getPageConfig`/`setPageConfig`, comme Kodi : rien dans le bloc `settings` de `Main.qml`), avec un `id` tiré au sort qui ne heurte aucun id déjà pris. Le code d'accès passe par `SecureStore` et n'est jamais écrit en clair ni journalisé. **Le rafraîchissement est un minuteur propre à la page**, pas `DataSync` : celui-ci compte en minutes et se réveille à la première souscription, là où l'on veut quelques secondes et uniquement **pendant que la page est à l'écran** (la page s'arrête avec `visible` + la vue commandes, comme `Clock.qml`, `TvGuide.qml` et `TvHeadend.qml`) ; une seule requête en vol, les pas de volume non appliqués sont **coalescés** et toujours calculés depuis la **valeur relue** (la télécommande physique reste utilisée), toute commande est suivie d'une relecture, deux échecs d'affilée font dire à l'écran ce qui était su et à quelle heure. Les **mémorisations de la source courante sont exposées** depuis le 31 décembre : `nav.presets` répond `FS_NODE_BLOCKED` tant que `nav.state` vaut 0 (mesuré sur les deux postes), la page **arme donc la navigation** comme le fait la page web du fabricant, **pendant la seule fenêtre du rafraîchissement** (`padArmWanted`, 31 décembre : le pavé étant devenu permanent, ce n'est plus une ouverture à refermer mais la fenêtre `visible` + vue commandes + adresse connue + code accepté + appareil pas en échec, et un `nav.caps` jamais nommé n'y refuse rien), et elle la **rend à la valeur lue avant** dès qu'elle en sort. Le bit `nav.caps & 0x2` est relu à chaque changement de source, ce bit étant une propriété de la source et non de l'appareil. Les items viennent **numérotés par l'appareil** (clés de base 0, champs `name`/`type`/`url` ; `<listend/>` manque quand la réponse est coupée à `maxItems` et est présent à la fin vraie — mesuré sur les deux postes, dont les tables comptent 30 emplacements côté TechniSat et 40 côté Majority) et `nav.action.selectPreset` reçoit cette même clé. La feuille des mémorisations est **un pavé de télécommande, 3 × 4** (`1`–`9`, puis `Muet` `10` `Marche/arrêt`), posée par `padTable` de `hifi/FsApi.js` **dans le panneau, sous la ligne Sources, en permanence** (la touche « Memories » a été ôtée le 31 décembre au soir ; une source sans mémorisation ne nomme aucune position, donc ses dix touches sont éteintes, avec la phrase qui le dit) : la modale a été ôtée le 31 décembre sur demande du mainteneur, parce qu'une feuille qui recouvre le panneau cache ce que joue la radio, seul témoin d'une touche. La `Dialog` du fichier ne sert plus qu'aux sources : **la touche N porte la clé N-1**, une position que l'appareil n'a pas nommée reste une touche **éteinte** (comme la mémoire vide d'une radio), et ce qui déborde des dix touches est **dit à l'écran**, jamais renuméroté ; le numéro est seul sur la touche parce que le libellé d'un `Button` Lomiri est d'une seule ligne, le nom est posé dessous. Deux mémorisations du même nom ont été mesurées sur les deux postes — sur le TechniSat elles partagent aussi la même URL — donc seule la position est une identité. La page ne **réécrit** aucune mémorisation ; le **choix d'une mémoire est prouvé sur le Majority** depuis le 31 décembre, mesuré dans les deux sens (`SET/nav.action.selectPreset` sur la clé de la liste : la radio annonce alors le nom que la table portait) ; sur le TechniSat la clé est **acceptée** (`FS_OK`) et l'observation ne peut pas conclure sur ce poste, ses deux mémorisations pointant sur le même flux. Vérification : `tools/tests/hififsapi.test.mjs` et `tools/tests/hificonfig.test.mjs` sur 22 réponses **réelles** (`tools/tests/fixtures/hifi/`, 42 contrôles), la page n'a pas été validée par la seule sonde qui voie une propriété inexistante sur un composant Lomiri (`tools/debug/qml-compile-check.sh`) avant d'atteindre un téléphone : l'étape est écrite dans `docs/UI_VALIDATION.md` §8 depuis ce jour ; et `toolKit/hifi/hifi-control-check.sh`, sonde d'écriture **hors CI** qui ne part que sur un feu vert explicite (elle change l'état d'une radio, et pour `--select-preset` ce qu'elle diffuse) |
| `TvHeadend` + `tvheadend/` | Grille EPG TVHeadend 4.3, onglet enregistrements programmés/terminés, suppression et programmation via l'API DVR |
| `Today` + `today/` | Page « Aujourd'hui » : **cinq sections**, chacune dans sa **carte encadrée** (rayon `gu(0.6)`, fond `#14FFFFFF`, liseré `#E95420`, posée une fois pour toutes dans le délégué de `Today.qml`, titres à l'intérieur des fichiers de section) — une liste d'agenda (les deux origines mêlées, sans doublon, sans que l'origine s'affiche), **la météo du jour convertie de l'UTC**, les appels et les messages, et **les alarmes du jour affiché** (`today/AlarmsSection.qml`, qui lit `AlarmModel` de `Lomiri.Components` — le modèle que lit déjà le widget `Alarm` de l'accueil — et **n'écrit rien** ; « telle alarme sonne-t-elle tel jour » est **pur** dans `TodayRules.alarmRingsOnDay`, sous `tools/tests/todayrules.test.mjs`, parce que les enums du service (lundi `1` … dimanche `64`, `Daily 127`, `AutoDetect 128`) ne se devinent pas et qu'une alarme **ponctuelle** ressort avec `daysOfWeek` renseigné à son jour : décider sur les bits la ferait sonner chaque semaine ; l'ordre de la journée est rendu par `TodayRules.sortAlarmRows`, sur les **minutes locales** et non sur l'instant, parce que la `date` d'une répétée est sa prochaine occurrence — et le jour lu est **construit au moment de la lecture** (`dayToRead()`), jamais retenu dans une propriété dérivée de `dayOffset`, qu'un gestionnaire `onDayOffsetChanged` verrait avec un cran de retard : `tools/debug/derived-property-lag-check.sh`) — **les cinq sections ne parlent que du jour écrit dans l'en-tête** depuis le 30 décembre (`days: 1` pour l'agenda, `dayScoped` + `dayOffset` pour les appels et les messages ; les widgets de l'accueil, eux, gardent leur historique récent, l'interrupteur restant éteint chez eux) et `todayAgendaDays` a quitté le bloc `settings` avec le réglage « Calendar window ». La météo (lot du 30 décembre) se lit **en colonnes** : une par tranche du jour, l'heure d'ouverture en en-tête, le dessin du ciel teinté de l'encre du thème (les SVG du service portent leur `#000000`), la température moyenne, le vent **la plus forte de la tranche, dessinée par sa propre flèche** (`today/WindArrow.qml` : des rectangles qui tournent selon `WeatherRules.windArrowRotation`, le code du service disant d'où le vent vient — aucune flèche là où le vent manque), l'humidité moyenne ; la colonne traversée est encadrée, les passées atténuées — et **aucune colonne n'est encadrée ni en gras quand le jour affiché n'est pas celui de l'horloge** (`TodayRules.highlightedIndex`, qui rend `-1` hors du jour courant ; la vue semaine passe par le même chemin avec `weekNowIndex` au lieu de `index === 0`). **Une colonne ne descend jamais sous `gu(4)`** : la journée déborde alors de la section et se **glisse horizontalement** (`scrollsHorizontally`), ce que le mainteneur a demandé sur l'appareil le 30 décembre (« il devrait y avoir un scroll horizontal permis pour toutes les voir ») ; cela remplace la liste verticale du 29 décembre, que ce plancher rendait inaccessible (le bloc vivait dans le commit `6271c20`, avec ses contrôles). Seule la largeur **mesurée** décide, jamais une taille d'écran. Une icône en fin de ligne de titre bascule **jour / semaine** (le jour lu puis six, minimum et maximum par ligne). Les réglages de la page (`pages/today/Settings.qml`, propriétés déclarées dans le bloc `settings` de `Main.qml`) sont `todayWeatherSlices`, `todayWeatherStartHour`, `todayWeatherEndHour`, `todayWeatherWeekly` ; les règles de découpage sont **pures** dans `qml/helpers/WeatherRules.js` (`stepMinutes`, `allowedSliceCounts`, `sliceDay`, `weekDays`, `daySlots`, `windBearing`, `windArrowRotation`, `tools/tests/weatherrules.test.mjs`) et la section est jugée par `tools/debug/weather-section-check.sh` (41 contrôles, six mutants refusés, dans les deux images) et le filtre de jours des appels/messages par `tools/debug/history-day-check.sh` (le modèle comparé à SQL jour par jour dans le container de demo, sur les deux cibles). Le texte d'aide des réglages le dit maintenant, avec un « ? » (`weatherHoursHelp`, dialogue de la page) : une tranche que le service ne renseigne pas ne dessine pas de colonne, ce qui explique une journée à 5 colonnes alors que le réglage en demande 8 (mesuré sur l'appareil le 30 décembre : réponse en trois heures démarrant à 06:00, fenêtre 03:00-21:00). Les flèches de l'en-tête de la page déplacent le jour lu (`dayOffset`, relurent **la même** réponse, sans requête de plus) ; l'en-tête, d'une seule ligne de date à hauteur constante, porte sa date élidée et une icône `calendar-today` au bout droit qui ramène à aujourd'hui. Depuis les retours du 30 décembre au soir, chaque commande de cet en-tête est une **zone de `gu(4)`** sur toute la hauteur de la ligne (`dayPreviousZone`, `dayNextZone`, `dayTodayZone`, le dessin centré dedans, comme les chevrons de réglage de page) avec **`gu(2)` d'écart** entre la flèche suivante et le retour ; le jour se nomme par `Qt.formatDateTime(shownDay, "dddd")` — le nom du jour de la locale du système, *Today / Yesterday / Tomorrow* étant sortis de la page ; et le **bilan** d'une journée vide ne paraît **que le jour de l'horloge** (`showBilan` répond `false` dès `dayOffset !== 0`), en **icônes et nombres** (`bilanIcon` : `event`, `alarm`, `call-start`, `message`) la phrase `i18n.tr` restant pour `Accessible.name`. Les favoris en sont sortis le 29 décembre (l'accueil est déjà cette grille) ; `todayShowFavorites` a quitté le bloc `settings` et `TodayRules.DEFAULT_ORDER` ignore ce nom, donc un ordre enregistré avant ce changement le perd ; depuis le 30 décembre `DEFAULT_ORDER` met la météo **en tête**, sans réécrire un ordre déjà enregistré, et y place les **alarmes en troisième** (un ordre déjà enregistré les reçoit à sa fin). Chaque section est un fichier de `pages/today/` ou de `widgets/` monté par `Loader` **sur URL** et conditionné à une capacité (`Platform.hasOrganizerModule`, `hasXmlListModelModule`, `hasHistoryModule`, `hasContactsModule`) et à un booléen de `pages/today/Settings.qml` ; les décisions pures (quelles sections, dans quel ordre, quel état de copie) sont dans `pages/today/TodayRules.js` (`.pragma library`, `tools/tests/todayrules.test.mjs`). La page **ne dépend d'aucun widget de l'accueil** : elle monte ses propres vues et démarre elle-même ce qu'elles lisent |

### 6.3 Widgets, singletons, composants

- Widgets (`qml/widgets/`, chacun avec son `Settings.qml`) : `Clock`, `Weather`
  (OpenWeatherMap, clé API utilisateur), `Lastcall`, `Lastmessage`, `Event`,
  `Alarm`, `Calculator`, `FavoriteApp`, `FavoriteContact`, `SearchContact`.
- Singletons QML (`pragma Singleton`, via `qmldir`) : `RssModel`, `TodoModel`,
  `NotesModel`, `NextcloudCalendarModel`.
- `components/ActionLauncher.qml` : le lancement des raccourcis et des favoris
  (règles `terminal:///`, Libertine, `application:///`, schémas refusés par
  `UrlGuard`), extrait de `pages/Home.qml` au lot « Aujourd'hui » pour que deux
  écrans lancent les mêmes icônes avec les mêmes messages et la même carte de
  refus. Instancié une fois dans `Main.qml`, atteint par
  `launchermodular.actionLauncher`. Depuis le 29 décembre, ses appelants sont
  l'accueil (`Home.qml`, `widgets/FavoriteApp.qml`) : la page « Aujourd'hui »
  n'a plus de section qui lance une application, et ne l'atteint donc plus.
- `widgets/Lastcall.qml` et `widgets/Lastmessage.qml` exposent un
  `readonly property int count` : c'est ce que la page « Aujourd'hui » compte
  pour son bilan (« 1 appel, 2 messages… »). Un composant de section qui n'a rien
  à compter n'en déclare pas (la page teste `item.count === undefined` avant de
  s'y brancher).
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
  `RssChannelItems`, `PageUnavailable` (état vide d'une page non chargeable),
  `FolderSearch` (moteur de recherche partagé de `Folders`, `Music` et
  `Videos` : `FolderListModel`, copie du dossier courant dans le modèle
  affiché, index récursif et debounce de 200 ms ; en mode `lazy` l'index n'est
  créé qu'à la première recherche non vide, en mode `eager` il est parcouru au
  chargement ; sonde `tools/debug/folder-search-check.sh`).
  `AgendaFeed.qml` (la vue d'agenda **sans visuel** : `Loader` de
  l'`OrganizerModel` filtré par une `CollectionFilter`, comptes Nextcloud,
  fusion par `AgendaMerge.mergeEvents`, `ListModel` résultat aux rôles `label` /
  `description` / `start` / `allDay` / `source`, abonnement `calendarKey` ; le
  widget `Event.qml` en est une vue, la page « Aujourd'hui » en sera une autre ;
  sonde `tools/debug/agenda-feed-check.sh`). Depuis M2 il **démarre** le modèle
  Nextcloud partagé pour toute vue d'agenda : comptes des pages
  `NextcloudCalendar.qml` (`AgendaMerge.collectAccounts` puis
  `expandAccounts`), copie des événements (`AgendaSnapshot.qml`), abonnement —
  pour qu'un agenda s'affiche même widget d'accueil éteint et page Calendrier
  jamais ouverte.
  `Tutorial` (masque pédagogique « visite guidée », instancié par `Main.qml` ;
  voit l'application à travers les ids que `Main.qml` lui passe et la propriété
  `tutorialTargets` de la page affichée).
  `qml/PagesSetup.qml` : écran de fin de visite guidée. Il propose un catalogue
  explicite des pages embarquées absentes du lanceur, ajoute les pages cochées,
  enregistre immédiatement `settings.page`, puis propose d'ouvrir les réglages
  des pages Nextcloud qui demandent un compte. Les pages déjà présentes et
  celles dont un module manque ne sont pas proposées.
  `qml/helpers/` : `CachedHttpRequest` (worker + cache U1db),
  `CachePolicy.js` (les décisions de fraîcheur et de volume du cache, pures et
  testées par `tools/tests/cachepolicy.test.mjs` ; le magasin d'instantanés les
  réutilise plutôt que d'inventer ses propres bornes),
  `SnapshotStore.qml` (la copie d'une réponse serveur gardée hors du fichier de
  profil, §8.2), `AgendaSnapshot.qml` (la copie des événements de l'agenda, lue
  et écrite par la page Calendrier Nextcloud et par chaque `AgendaFeed`),
  `DataSync.qml` (§8.1), `WeatherSource.qml` (la météo : les deux modèles XML
   et l'unique abonnement de la clé ; les vues ne font que s'y `attach`, §8.3),
   `WeatherRules.js` (les décisions pures de cette source — URL, langue, « ce
   qu'une vue a le droit de lire » — couverts par
   `tools/tests/weatherrules.test.mjs`),
  `PageRequirements.js` (table page embarquée → modules extérieurs requis),
  `WebDav.js` (URL WebDAV et lecture d'une réponse PROPFIND, testé par
  `tools/tests/webdav.test.mjs`).
- Bibliothèques JavaScript pures (`.pragma library`, aucune dépendance QML),
  notamment `pages/nextcloudcalendar/CalDav.js` (corps de requêtes, lecture et
  écriture de l'iCalendar, dont les événements journée entière à fin
  exclusive),
  `pages/nextcloudcalendar/Duration.js` (créneaux de durée du dialogue
  d'événement : `PRESET_MINUTES`, `DEFAULT_MINUTES`, `applyChoice`,
  `displayTimes`), `pages/nextcloudcalendar/AgendaMerge.js` (comptes des pages
  calendrier — `expandAccounts`, `collectAccounts` — et fusion des deux moitiés
  d'agenda — `mergeEvents`, fenêtre, filtre `url|href`, `accountKey`, dédoublonnage
  optionnel `dedupe` — testé par `tools/tests/agendamerge.test.mjs`), `pages/notes/markdown.js`,
  `pages/hifi/FsApi.js` (frontière du protocole `fsapi` des radios Frontier
  Silicon : URL d'une commande, lecture d'une réponse — tout statut autre que
  `FS_OK` est un échec —, bornes de pas de volume et validation d'adresse, testé
  par `tools/tests/hififsapi.test.mjs` sur des réponses réellement enregistrées),
  `pages/hifi/HiFiConfig.js` (modèle persisté des appareils Hi-Fi : `newId` sans
  collision, `fromConfig`, `toConfig`, `byId`, `displayName`, testé par
  `tools/tests/hificonfig.test.mjs`),
  `qml/helpers/PageRequirements.js`.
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
- `NextcloudCalendarModel` garde la copie des derniers événements hors du
  profil, dans `launchermodular.snapshotStore` (§8.2), par un seul code partagé
  (`qml/helpers/AgendaSnapshot.qml`, utilisé par `NextcloudCalendar.qml` et par
  `AgendaFeed.qml`), indexée par URL/utilisateur (sans mot de passe). La copie
  est affichée aussitôt, puis `refresh()` la remplace par les données du
  serveur ; un échec réseau conserve l'instantané et les événements déjà
  affichés, et un compte changé ou un cache invalide n'affiche aucun événement de
  l'ancien compte.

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

**Qt C++** : Core/Gui/Qml/Quick (binaire) ; Core/Qml plus, selon le plugin,
DBus (MySettings, Platform), Gui (Platform), Network (NetworkHelper,
XmltvHelper), Concurrent
et zlib (XmltvHelper), Contacts (ContactHelper), OpenSSL::Crypto (SecureStore).
**À l'exécution** : bus D-Bus (AccountsService, Plasma pour le fond d'écran),
`sh`, `lomiri-app-launch`, `click` (Ubuntu Touch) ; `gsettings` sur les
bureaux GNOME/Cinnamon/MATE (facultatif) ; `gio` ou, à défaut, `gtk-launch`
pour lancer les entrées `.desktop` hors Ubuntu Touch
(`AppHandler::launchApp`).

**Modules QML** (résolus à l'exécution, selon le framework ; le job `verify`
écrit dans la CI lance la sonde de compilation, jamais exécuté sur Actions) :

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
que de l'afficher vide (§6.4). `QtQuick.XmlListModel` est testé par
`Platform.hasXmlListModelModule` et exigé par `PageRequirements` pour `Rss.qml`
et `TvGuide.qml` ; le widget Météo de l'accueil (`Home.qml`) n'est chargé que
si ce booléen est vrai. Les modules importés par `Main.qml` (`QtQuick`,
`QtQuick.Layouts`, `QtQuick.Window`, `QtGraphicalEffects`,
`Qt.labs.settings`, `Qt.labs.folderlistmodel`, `QtQuick.Controls`,
`Lomiri.Components` + `ListItems`/`Popups`/`Themes`, `Lomiri.Connectivity`,
`QtSystemInfo`) restent des dépendances **dures** du démarrage, comme
`QtQml.Models` pour `Rss.qml` ; ils ne sont pas testés dans `Platform`.

## 8. Données et persistance

| Mécanisme | Contenu | Emplacement |
|---|---|---|
| `Qt.labs.settings` (`Main.qml`) | **87 propriétés déclarées** (bloc `settings` : `Main.qml:853-1022`, comptées par `grep` sur les lignes `property` du bloc, hors la ligne `property var settings` elle-même ; huit clés de plus depuis le lot « Aujourd'hui » du 29 décembre — neuf au moment du lot, `todayShowFavorites` étant retiré le soir même avec la section favoris —, **quatre de plus le 30 décembre** (`todayWeatherSlices`, `todayWeatherStartHour`, `todayWeatherEndHour`, `todayWeatherWeekly` pour le découpage de la journée en colonnes), une retirée et une ajoutée le soir même (`todayAgendaDays` avec la fenêtre d'agenda, `todayShowAlarms` avec la cinquième section), dont les listes JSON `page`/`customIcon`/`favoriteApps` ; les accès aux services y sont **chiffrés avant écriture** par `SecureStore` (§5, plugins C++). Depuis le 29 décembre, `nextcloudCalendarCacheJson` et `nextcloudFoldersCacheJson` ne servent plus qu'à **reprendre** la copie d'un profil d'une version antérieure : la copie elle-même vit dans la base ci-dessous (§8.2) | profil click |
| LocalStorage (SQLite) | **cinq bases** : flux RSS (`RssModel`, `rsss-scope`), tâches (`TodoModel`, `todos-scope`), notes (`NotesModel`, `notes-scope`), playlists et pistes (`PlaylistManager`, `LauncherPlaylists`), instantanés de réponse serveur (`SnapshotStore`, `launchermodular-snapshots`, §8.2) | profil click |
| Fichiers | caches musique/Nextcloud (`~/.cache/launchermodular.lut11/`), guides XMLTV décompressés et icônes de chaînes (`cacheDir()`, voir §14 du design `refacto-qualite` pour l'absence de purge), cache RSS U1db | dossier utilisateur |
| Pages personnalisées | Composants QML | `~/.launchermodular/pages/` |

Les `ListModel` racine sont sauvegardés dans `Component.onDestruction` de
`Main.qml` : un arrêt brutal perd les dernières modifications.

Trois comportements de `QtQuick.LocalStorage` sont **mesurés** dans les deux images
(`tools/debug/localstorage-capabilities-check.sh`) et engagent tout code qui y
touche : une valeur de colonne se lit sur la **ligne** (`rows.item(0).col` — la
lire sur l'objet résultat donne `undefined`, donc `NaN` après `parseInt`), et une
exception levée dans le corps d'une `transaction()` **ne défait pas** ce que
cette transaction a déjà écrit. Un identifiant de ligne erroné ne lève rien non
plus (`rowsAffected = 0`) : une suppression qui rate est silencieuse. Détail et
conséquences : `docs/work/refacto-qualite/design-refacto-qualite.md` §10.2 et
`docs/KNOWN_ISSUES.md` §2.18-19.

Côté fichier de profil, les écritures sont **cartographiées propriété par
propriété** (qui écrit, à quel déclencheur, à quelle fréquence) dans
`docs/work/refacto-qualite/design-refacto-qualite.md` §8.5 : 134 écritures
statiques pour 75 propriétés, toutes écrites depuis le traitement de la tâche
5bis.11 le 28 décembre (les cinq propriétés mortes et les quatre constantes
figées ont quitté le bloc ; `formatHours` et `itemsToLoadPerChannel` ont
gagné leur interface). Trois grossissements ne sont **jamais purgés** (`page`,
`customIcon`, `pageConfigsJson` : supprimer une page ne retire rien dans
`pageConfigsJson`). `nextcloudCalendarCacheJson` n'avait aucune borne : c'est
devenue celle du magasin d'instantanés (§8.2), qui refuse un corps au-dessus du
plafond du cache HTTP et laisse vieillir une copie de plus de sept jours.

### 8.1 Rafraîchissement des données à distance (`qml/helpers/DataSync.qml`)

Une source lue sur un serveur (agenda Nextcloud, dossiers, flux, météo, guides
TV) n'est **jamais** demandée parce qu'une page apparaît : le moteur
`launchermodular.dataSync` décide, sur une période unique
(`settings.dataRefreshMinutes`, 60 min par défaut, réglée dans les réglages de
la page d'accueil, `0` = « Jamais »). Detail :
`docs/work/rafraichissement-periodique/`.

| Élément | Contrat |
|---|---|
| Clé | Identifiant d'une source : `nextcloud-calendar`, `rss`, `weather` (partagés par plusieurs fichiers, exposés en constantes), ou `nextcloud-folders:<uid page>`, `tvguide:<uid page>`, `tvheadend:<uid page>` (une page). Les clés de page sont construites par le moteur (`foldersKey(uid)`, etc.) car les réglages de page doivent redemander la même clé après une enregistration. L'`uid` étant injecté par `Main.qml` **après** `Component.onCompleted`, ces pages se réinscrivent quand il arrive. Dans `onPageUidChanged`, le binding `syncKey` n'est pas encore réévalué (mesuré avec `qmlscene`, 28 décembre : le handler lisait encore `""`) : `subscribe()` et `requestListing()` reconstruisent la clé depuis `pageUid` via `currentSyncKey()` au lieu de lire `syncKey`. |
| `register(key, owner, refresh, stamp)` | Une page ou un widget réclame la clé à sa création, la rend à sa destruction. `stamp` est l'horodatage d'une synchro déjà survécue à un redémarrage (cache d'agenda, copie de dossier), ou `0`. |
| Plusieurs vues d'une même clé | `register` garde **tous** les abonnés mais ne réveille que **le dernier** (`subscriber()`, `DataSync.qml:415`). Cela suffit **à condition que le `refresh` d'une clé écrive dans un état lu par toutes les vues de cette clé** — vérifié fichier par fichier le 27 décembre : `calendarKey` → `NextcloudCalendarModel` (modèle partagé par les pages, le widget et `AgendaFeed.qml`, qui le démarre pour toute vue d'agenda — comptes, copie par `AgendaSnapshot.qml`, abonnement ; sonde `agenda-feed-check.sh`), `newsKey` → `RssModel` (`pragma Singleton`, `qml/pages/rss/RssModel.qml:1`), `weatherKey` → une **source partagée** depuis le lot M1 de « Aujourd'hui » (29 décembre, §8.3) : les deux `XmlListModel` et l'abonnement vivent dans `qml/helpers/WeatherSource.qml` et les vues s'y `attach`, donc la clé n'a qu'un seul abonné quel que soit le nombre d'écrans qui affichent la météo — `PagesModal.qml:63` refuse un second Home), et les clés `foldersKey`/`tvGuideKey`/`tvHeadendKey` portent l'`uid`, donc un seul abonné par construction. **Une vue qui garde ses données pour elle ne réclame pas la clé : elle écoute `synced(key)`**, émis pour la clé et donc entendu par toutes les connexions à `dataSync`, pas seulement par celle qui a téléchargé. C'est la voie d'une page agrégatrice (« Aujourd'hui ») qui veut l'agenda et la météo sans jamais être celle qui charge. En `DEBUG_MODE`, la souscription journalise le nombre d'abonnés dès qu'il dépasse 1 : c'est le signal mesurable qu'un arrivant ne lit pas le même état. |
| `now(key)` | Bouton de rechargement, tirevers, création d'un événement, ajout d'un flux, enregistrement d'une configuration de page : part tout de suite, et le handler est prévenu `forced` pour ne pas répondre avec sa copie locale. |
| Configuration enregistrée | Ce que l'utilisateur vient d'enregistrer doit se voir sans redémarrage, par deux moitiés complémentaires : les réglages de page appellent `now(foldersKey(uid))` (le handler est prévenu `forced`, donc va au serveur), et la page ouverte relit sa configuration quand `launchermodular.pageConfigRevision` bouge (`setPageConfig`, `Main.qml`) — `NextcloudFolders.qml`, `Kodi.qml`, `TvHeadend.qml`, `TvGuide.qml`. Le hook de TvGuide compare d'abord les champs qu'il lit, la révision étant globale à toutes les pages. Une demande de l'utilisateur déjà partie pour une clé n'est pas reprise : `now()` l'ignore quand `running` et `runningForced` portent cette clé, sinon enregistrer une configuration listerait deux fois le même dossier. Mesuré sur l'appareil, 27 décembre : sans le hook, un dossier de départ modifié n'était lu qu'au redémarrage. |
| Un seul à la fois | `busy`/`running` : une source par tour, espacées de `gapMs` (5 s) ; `pollMs` (30 s) réveille la recherche ; `watchdogMs` (40 s) libère une source qui ne rappelle jamais. |
| Échec | L'échéance est comptée sur la **tentative**, pas sur la réussite : une source injoignable attend la période comme une source fraîche, au lieu de rejouer à chaque geste. Le message est gardé par clé (`error(key)`) et montré par les libellés d'erreur des pages et par l'état des réglages de la page d'accueil. |
| Ce que le moteur sait | Ce que ses abonnés détiennent, et rien de plus : à la dernière désinscription, l'état de la clé est supprimé (mesuré sur l'appareil : sans cela, la page Flux recréée après un tour des pages restait vide une heure). Ce qui survit au fichier est enregistré en `stamp` à la réinscription — l'agenda et la liste de dossiers, dont l'horodatage vient de l'instantané (§8.2) ; la liste garde aussi le chemin affiché. |
| Copie locale HTTP | `qml/helpers/CachedHttpRequest.qml`, instance unique `launchermodular.feedCache` : la réponse d'une URL est stockée sous `md5(url)` dans un store U1db (`cached-requests-db`) posé sur l'emplacement inscriptible de l'application. La fenêtre de fraîcheur est la période du moteur ; `recachingFactor` (0,25 pour les flux) décide si une copie rendue déclenche **aussi** une requête. Un rechargement demandé par l'utilisateur passe `bypassCache` à `send()` **pour ses propres requêtes** : la fenêtre n'est plus écrite nulle part, parce que cette instance est partagée et que la descendre à 0 supprimait le cache de toutes les autres pages vivantes le temps de la boucle. Les décisions de fraîcheur (fenêtre, âge, copie périmée servie hors ligne, éviction avec une grâce de 1,25) vivent dans `qml/helpers/CachePolicy.js`, module pur couvert par `tools/tests/` ; un corps de plus de 4 Mio (`MAX_STORED_BODY_BYTES`) est donné à la page mais **pas stocké**, pour ne pas repayer un `JSON.parse` de dizaines de mégaoctets sur le fil graphique. Répartition des threads, **mesurée** le 27 décembre (`tools/debug/worker-capabilities-check.sh`) : le **transport** est déjà dans un `WorkerScript` (`qml/helpers/CachedHttpRequest.js`) et une requête y va jusqu'au bout sur les deux cibles, mais **aucun module QML n'est atteignable d'un worker** (`Qt.createComponent` y est absent) — la lecture du store et le `JSON.parse` qui la suit restent donc sur le fil graphique, et ce n'est pas un choix à revoir mais une limite. Ce qui pouvait être gagné sans rien déplacer l'est : la décision de servir (`CachePolicy.serveDecision`, trois états `fresh`/`stale`/`none`) est prise **avant** de lire le corps, une copie non servie n'est plus analysée. Piège vérifié en source et mesuré sur l'appareil (`u1db-qt`) : `Query.documents` sont les **docId**, et `Query.results` **uniquement les champs de l'expression de l'index** (`Index::generateIndexResults` construit `{docId, result}` avec `result` filtré sur l'expression) — ni le contenu, ni un alias de `documents` : le seul chemin vers un contenu est `documents` + `getDoc(docId)`. `putDoc()` rend la **révision** (`replicaUid:1`), pas le docId. Coût à connaître : chaque recherche recalcule l'index en mémoire en relisant **tous** les documents (`listDocs` + `getDocUnchecked`), donc la fenêtre de nettoyage compte. |
| Ce qu'il ne fait pas | **Kodi** : la page ne sonde plus rien périodiquement (`Kodi.qml:128` « no probe on display »), elle ne se connecte qu'au tap d'une instance (`openInstance()` → `refreshStatus()`) ; depuis l'appareil réel du 30 décembre, une touche **acceptée par Kodi** relit l'état après coup, jusqu'à trois fois à 1,5 s d'écart et stoppé dès qu'un lecteur répond — ce n'est pas un sondage, rien ne tourne entre deux appuis. Depuis le serveur réel du 31 décembre, une touche **refusée** ne relit rien : sa propre phrase reste à l'écran au lieu d'être effacée 1,5 s plus tard. L'exclusion de Kodi du moteur reste valable, mais pour une autre raison : un état de média diffusé n'a pas de période. Les contacts (`ContactHelper`, local et bloquant), les notes (déjà purement manuelles : une synchro automatique enverrait des données que personne n'a demandées). Les minuteurs « maintenant » des deux pages de guide TV ne sont pas des synchronisations ; ils ne tournent que sur la page visible (`running: tvGuide.visible`, `running: tvheadend.visible`), la page voisine du pager restant vivante hors écran. Corrigé le 27 décembre : les deux pouvaient réveiller le fil graphique en plein glissement, et l'un d'eux se poursuivait tant que la page détruite restait référencée. |

Le moteur est un `QtObject` déclaré dans `Main.qml` et non un singleton QML :
un singleton ne voit pas l'export `launchermodular`, donc pas les réglages.
Le réseau, lui, reste asynchrone (`NetworkHelper`) ; le moteur n'ajoute aucune
attente sur le fil graphique.

### 8.2 Instantanés de réponse serveur (`qml/helpers/SnapshotStore.qml`)

Une copie de ce qu'un serveur a déjà répondu, montrée avant que le réseau
réponde (les événements de l'agenda, le contenu d'un dossier Nextcloud), n'est
**pas** un réglage. Elle vivait dans le fichier de profil, avec deux
conséquences mesurées le 28 décembre (`design-refacto-qualite` §8.1 : 14 930 des
35 559 octets du profil, soit 42 %) : `Qt.labs.settings` réécrit le fichier
entier pour une valeur, donc enregistrer un réglage réécrivait l'agenda, et
chaque passe de synchronisation réécrivait le profil.

`launchermodular.snapshotStore` est un `QtObject` instancié dans `Main.qml`
(même forme que `DataSync` : un singleton QML ne verrait pas l'export
`launchermodular`). Une ligne par instantané dans une base LocalStorage
(`launchermodular-snapshots`, ouverte à la première utilisation, jamais au
démarrage) : écrire ne touche que cette ligne.

| Élément | Contrat |
|---|---|
| `read(name, legacyBody)` | La copie sous `name`, `{ stamp, body }`, les deux vides quand il n'y en a pas, qu'elle est illisible, ou qu'elle dépasse `maxAgeMs` (7 jours) — une copie périmée est **effacée par la lecture qui la trouve**, ce qui est aussi le seul balayage : le lanceur n'a pas de raison de se réveiller pour ça. `legacyBody` est la valeur que le profil d'une version antérieure portait encore : elle est **reprise une fois** dans la base, avec la date qu'elle contient (une copie datée d'avant `maxAgeMs` n'est pas reprise : elle serait écrite puis jetée par le même appel). |
| `write(name, body, stamp)` | Garde `body` et dit si oui ou non. Un corps vide veut dire « il n'y a rien à garder » : la ligne est supprimée (une page qui a listé un dossier vide ne doit pas afficher le contenu du dernier dossier non vide). Un corps au-dessus de `CachePolicy.MAX_STORED_BODY_BYTES` est **refusé sans effacer la ligne précédente** : la copie en place est le seul affichage hors ligne de la page, une réponse pathologique ne doit pas la faire perdre. |
| `remove(name)` | Oublie. Le nombre de lignes touchées est la seule trace d'une suppression (un identifiant erroné ne lève rien, `rowsAffected = 0`), donc c'est lui qui répond. |
| Défauts de `LocalStorage` pris en compte | Les trois comportements mesurés de `tools/debug/localstorage-capabilities-check.sh` : une colonne s'y lit sur la **ligne**, chaque transaction du magasin tient **une seule instruction** (le corps d'une `transaction()` qui lève ne défait pas ce qu'il a déjà écrit), et une ouverture de base qui échoue est attrapée — le magasin rend alors « pas d'instantané » et le lancement du lanceur n'est pas engagé. |
| Appelants | `pages/NextcloudCalendar.qml` (`nextcloud-calendar`, le modèle partagé écrit `cacheJson` et `cachedAt` avec un horodatage unique) ; `pages/NextcloudFolders.qml` (`nextcloud-folders`, plafond conservé de 400 entrées, la page efface l'instantané au-delà). Les deux appelants reprennent la valeur du profil puis la remettent à `""` : le profil cesse de porter ces octets et **redescend** après une passe de synchronisation. |
| Ce que ce magasin n'est pas | Ni un cache HTTP (c'est `CachedHttpRequest.qml`, store U1db, §8.1), ni un dépôt de secrets (rien d'opaque n'y va : un instantané d'agenda est du contenu déjà visible à l'écran), ni une base de données utilisateur (aucune donnée créée sur l'appareil n'y vit — notes, tâches et flux restent dans leur base). |

Le magasin est mesuré, pas supposé : `tools/debug/snapshot-store-check.sh`
vérifie dans les **deux images** qu'une copie périmée rend vide et disparaît,
qu'un corps au plafond passe et qu'un corps au-dessus est refusé sans perdre le
précédent, et qu'une reprise du profil garde sa date. La sonde a été montrée
capable d'échouer (29 décembre, deux mutants : plafond neutralisé → le refus
manque ; péremption neutralisée → deux attentes échouent).

### 8.3 Météo : une source, des vues (`qml/helpers/WeatherSource.qml`)

La météo est la seule donnée à distance **partagée entre deux écrans** (le widget
de l'accueil, et la page « Aujourd'hui » en cours). Or `register` ne réveille que
**le dernier** abonné d'une clé (§8.1) : deux vues qui posséderaient chacune ses
modèles et leur `source` ne seraient jamais rafraîchies ensemble. D'où une source
unique, instanciée dans `Main.qml` sous `launchermodular.weatherSource` :

| Élément | Contrat |
|---|---|
| `current` / `forecast` | les deux `XmlListModel` (`current` = condition du moment, `forecast` = créneaux de 3 h). Ils vivent **ici**, pas dans la vue |
| `attach(view)` / `detach(view)` | une vue qui arrive, une vue qui part. La liste des vues est comptée, pas un entier : un double `attach` de la même vue ne laisse pas de dette. À la première attache la source s'`enroll` auprès du moteur et recharge ; au dernier `detach` elle rend la clé et rend aux modèles leur `source` vide |
| `syncKey` | `launchermodular.dataSync.weatherKey` ; la source est le **seul** `register` de cette clé du dépôt |
| `source` des modèles | `""` tant qu'aucune vue n'est attachée. C'est ce qui remplace la condition de visibilité d'autrefois : déplacée dans `Main.qml`, la source se chargerait à chaque lancement pour personne |
| Ce qui ne change pas | le mode démo du tutoriel, l'unité, la langue (`Qt.locale()`), la clé chiffrée (`launchermodular.secretValue`), le rôle `timefrom` des créneaux |

**Qui attache : la vue à l'écran, pas la vue construite.** Le pager instancie une
page dès qu'elle est voisine de l'entrée courante (`qml/Main.qml:1844`) ; une page
chargée en voisin n'est pas regardée, et l'abonner quand même interroge le service
pour personne. C'est mesuré le 29 décembre dans le conteneur de démonstration :
avec la page « Aujourd'hui » ajoutée, un seul abonnement météo et une seule
inscription `calendarKey` apparaissaient **au démarrage**, l'accueil à l'écran.
D'où le contrat `viewActive` :

| Porteur | Contrat |
|---|---|
| `qml/pages/Today.qml:135` | `pageOnScreen` = la page a reçu un signal de visibilité **et** elle est visible. Le premier signal est le seul fiable : `Main.qml:1906` écrit d'abord un `false` avant de brancher `visible`, donc `visible` vaut le `true` par défaut pendant toute la construction de la page |
| `qml/pages/Today.qml:559` | la page injecte `viewActive` dans chaque section chargée, **par binding** (une section est construite une fois et prend l'écran plusieurs fois), seulement si la section déclare la propriété |
| `qml/pages/today/WeatherSection.qml:194` | `attach` / `detach` de la source météo suivant `viewActive` ; le défaut est **faux**, pour que la construction n'attache pas avant que la page ait parlé |
| `qml/components/AgendaFeed.qml:226` | même contrat pour `calendarKey` : `claimKey()` / `releaseKey()` (le drapeau `keyClaimed` empêche de rendre une clé jamais prise, ce qui imprimerait un « cle rendue » qui n'a pas eu lieu). Défaut **vrai** ici : le widget `Event` de l'accueil, qui ne dit rien, doit continuer à fonctionner comme avant |

Reste, mesuré le même jour et **consigné sans le corriger** : la page placée en
**dernier** du modèle du pager est tenue pour l'entrée courante le temps d'une
instanciation au démarrage, et ses crochets de visibilité partent donc une fois
par lancement (point **35** de `docs/KNOWN_ISSUES.md`). Le lot « Aujourd'hui » ne
touche pas au pager.

Les décisions (construire l'URL, découper la langue, décider ce qu'une vue a le
droit de lire, ajouter ou retirer une vue) sont dans
`qml/helpers/WeatherRules.js`, `.pragma library` : `tools/tests/run.mjs` les
atteint sans Docker ni appareil, et `tools/tests/weatherrules.test.mjs` prouve
que l'URL rendue est identique à celle que construisait le widget avant ce lot.
La vue (`qml/widgets/Weather.qml`) ne contient plus que de l'affichage.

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
  `.mo`, plugins. Les `plugins/*/CMakeLists.txt` délèguent à
  `cmake/LauncherModularPlugin.cmake` (`launchermodular_add_plugin`) le
  C++17, les modules Qt, la sortie `build/plugins/<Plugin>` et l'installation
  avec le `qmldir`.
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
- CI (`.github/workflows/main.yml`) : job `build` (matrice
  `arch × framework`, `clickable build --libs --app`, artefacts `.click`) et
  job `verify` (les dispositifs de test sur les deux frameworks, amd64). Le
  job `verify` n'a jamais tourné sur GitHub Actions : ne pas le compter comme
  preuve tant qu'il n'a pas produit un run vert.
- Tests : `tests/run.sh` (QtTest, `tests/xmltvhelper/`,
  `tests/contacthelper/`, `tests/terminalaccess/` et `tests/platform/`,
  exige un TTY), `node tools/tests/run.mjs`
  (bibliothèques JavaScript pures), `tools/debug/qml-compile-check.sh`
  (imports QML résolus, arbre de build du même framework) et les autres
  sondes de `tools/debug/` listées dans `AGENTS.md`. Un test vert ne prouve
  ni le comportement QML ni la présence des modules importés à l'exécution.
- **Versions desktop (`.deb`, AppImage, RPM)** : recettes dans `README.md`
  §Building the desktop packages, dans `packaging/desktop/*.sh` et dans
  `.github/workflows/desktop.yml` ; étude et limites dans `PACKAGING_DESKTOP.md`
  (même répertoire). `DESKTOP_INSTALL` de `CMakeLists.txt` installe hors du
  format click.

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

   Depuis le 30 décembre 2026, **une étape peut expliquer une autre page que
   l'accueil**, avec une deuxième clé : `page: "Today.qml"`. Sans elle la clé
   `tutorialTargets` ne servait à rien sur une autre page que l'accueil : la
   visite sautait sur Home à son démarrage et n'en bougeait pas, donc une cible
   d'une autre page ne pouvait être éclairée par personne. `showPage()` est appelé **avant** que
   l'étape soit jugée (`stepOffersElements` lit les cibles de la page **à
   l'écran** ; juger avant le saut ferait sauter l'étape pour « ne pointe rien »,
   ce qui est justement le test) ; le saut passe par `launchermodular.gotoRealPage`,
   le chemin des icônes de la barre, qui connaît les deux entrées des clones du
   glissement circulaire et ne fait rien si la vue y est déjà. Une page que
   l'utilisateur n'a pas ajoutée n'est pas proposée, et l'étape qui la nommait
   trouve zéro cible : elle est écartée comme les autres.

   Deux règles de dessin en découlent, mesurées sur l'écran du conteneur le
   30 décembre : le cadre de la visite est la **boîte englobante** des cibles
   d'une étape (`updateGeometry`), donc **une cible par étape** dès qu'elles sont
   éloignées — deux noms écartés dessinent un cadre qui contient une section que
   le texte de l'étape ne mentionne pas ; et la carte du texte se place **sous**
   ce qu'elle explique, ou au milieu sinon, donc **sa position change d'une étape
   à l'autre** (un tap recopié de la capture précédente tombe à côté, §9 de
   `UI_VALIDATION.md`). La page « Aujourd'hui » donne trois étapes d'une cible
   chacune : `day` (l'en-tête daté et ses flèches), `agenda`, `weather`.

   Éteindre une section de la page écarte son étape, sans la vider : mesuré le
   30 décembre dans le conteneur avec `todayShowWeather=false`, la visite passe de
   l'étape 7 à l'étape 9 et le journal de l'application ne dit aucune erreur. Le
   compteur affiche la **place dans la liste**, pas le nombre d'étapes montrées,
   donc la numérotation saute un numéro quand une étape est écartée. Enfin, une
   étape **sans** `page:` est montrée sur l'accueil : après les étapes de «
   Aujourd'hui », la suivante remet donc l'accueil à l'écran (`showStep` passe
   `"Home.qml"` par défaut), ce qui est le comportement voulu d'une visite qui
   explique l'accueil sauf quand une étape dit le contraire.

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

Chaque plugin déclare ses sources et ses dépendances dans son propre
`CMakeLists.txt` ; la fonction `launchermodular_add_plugin`
(`cmake/LauncherModularPlugin.cmake`) gère le C++17, `Core`/`Qml`, la sortie
`build/plugins/<Plugin>` et l'installation avec le `qmldir` :

```cmake
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../cmake")
include(LauncherModularPlugin)

launchermodular_add_plugin(MyPlugin
    SOURCES
        plugin.cpp
        myplugin.cpp
    # QT_MODULES <modules Qt supplémentaires : DBus, Network, Contacts…>
    # LIBRARIES <cibles importées : OpenSSL::Crypto, ZLIB::ZLIB…>
)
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
- Pager : la page courante est mémorisée par le `uid` du modèle (`lastRealUid`),
  le numéro seul est un repli ; position d'arrivée d'un saut lue sur le delegate
  et saut exécuté au repos (§6.1). Changer l'un de ces trois points redonne les
  pages blanches et l'engrenage décalé (`KNOWN_ISSUES.md` items 12 et 13).
- Réordonnancer des pages passe par `launchermodular.pageReordered()` après le
  `ListModel.move` : il incrémente `pageModelRevision` (lu par les liaisons qui
  transforment une position en page) et réancre le pager sur la page lue. Les
  données d'une page se lisent par `pageDataFor(pageUid, pageIndex)`, jamais par
  `pageModel.get(pageIndex).data` (§6.1, item 14).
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
  tests existants mais non lancés par la CI (job `verify` jamais exécuté),
  fichiers parasites suivis dans le dépôt.
- Ergonomie tactile : sur une page dont toute la surface est déroulable (Home,
  liste de Musique), un balayage qui dérive verticalement est gardé par cette
  surface et ne change pas de page ; « tirer pour rafraîchir » de Home repose
  sur la même élasticité, d'où le conflit (§2.11 de `KNOWN_ISSUES.md`).
