# Route d'organisation UX — Launcher Modular

Statut : **partiellement réalisé** — voir l'état d'avancement vérifié ci
dessous (§ 0bis). Le détail besoin par besoin (§ 1) reste l'analyse d'origine.
Date : décembre 2026, branche `ergonomie`. Source : retours du mainteneur
(captures desktop validées par comptage de pixels, voir `toolKit/docs/DEBUG_README.md`).

Ce document analyse les besoins demandés, identifie les points bloquants et
ordonne le travail. Il ne remplace pas `docs/LIGHT_DARK_WORK.md` (thème
clair/sombre), qu'il croise aux points signalés.

## 0bis. État d'avancement vérifié le 2026-12-04 (lignes C et G mises à jour le 2026-12-07)

Relevé dans le code de la branche (commit `47f8d74`), pas de mémoire : chaque
ligne dit où regarder. « Validé desktop » ne veut pas dire validé sur appareil.

| Besoin | État | Preuve dans l'arbre |
|---|---|---|
| **A** Deux environnements de test | **Fait côté toolKit** (conteneurs), variante `clickable desktop` non faite | `toolKit/demo/new-instance.sh full` crée `lm-demo-full` (profil `toolKit/demo/config/full.conf`, toutes les pages réglées sur les faux serveurs du conteneur, deux radios Hi-Fi comprises) ; `new-instance.sh empty` crée `lm-demo-empty`, aucun profil, sortie d'usine avec visite guidée. Faux serveurs : `toolKit/demo/fakes.py` (Nextcloud, météo, RSS, guide TV, TvHeadend, Kodi, deux radios fsapi), contrat vérifié par `toolKit/demo/smoke.sh`. Les outils de profil host-side restent `toolKit/profile/*` |
| **B** Page Vidéos « rien ne remonte » | **Non résolu** | réponse du mainteneur reçue (§ 4.1) : la page affiche bien « No video to display » ; `qml/pages/Videos.qml` ne trace toujours que deux lignes en `DEBUG_MODE` (l. 110, 126), le dossier exploré n'est pas affiché |
| **C** Barre de lecture Musique | **Fait** (05/12) | `qml/pages/music/MusicPlayer.qml` l. 25 : `anchors.bottom: parent.bottom`, la double réservation `bottomMargin` a été retirée (voir § C) |
| **D** Motif « message + Add … » | **Partiel** | message centré généralisé : `components/EmptyStateMessage.qml` utilisé par 8 pages (Videos, Music, Folders, Todo, Kodi, TvHeadend, Calendar, NextcloudFolders) ; **le bouton d'action n'a pas été ajouté** et `qml/pages/Kodi.qml` l. 449-458 garde `+ Add a configuration` avec la couleur `#E95420` codée en dur |
| **E** Grille TV étirée | **Non traité** | `qml/pages/TvGuide.qml` l. 59 : `timeWidth = Math.max(largeur utile, hours * hourWidth)` inchangé |
| **F** Horloge Home pixellisée | **Non traitée** | `qml/widgets/Clock.qml` inchangé (dernier commit `5840169`, antérieur au lot) : pas de `mipmap`, cadran toujours en PNG |
| **G** Catégories d'applications | **Fait** (06/12) | `qml/pages/Home.qml` : mapping `appSectionsDef` (le « Développement » est une catégorie propre) et sections groupées `appSections`, activé par réglage (commit `23cfc5a`) ; pas de `helpers/AppCategories.js` séparé — le mapping vit dans la page |
| **H** Widget notifications | **Bloqué** | aucun widget dans `qml/widgets/` ; l'API historique Lomiri n'est pas vérifiée, spike `qdbus` sur l'appareil requis |
| **I** Avertissements IDEA | **Traité** (tri + corrections) | commits `dc273d8`, `e2e7727`, `01643f0`, `c978b51`, `80f0b82` ; le reste du tri est dans `docs/KNOWN_ISSUES.md` |

Livré en dehors de la route A–I, sur demande du mainteneur, et validé desktop :
navigation clavier et anneau de focus, en-tête unique et fonds traversants,
crash `AppInfo` à la dernière page, icône par défaut des pages sans icône,
arrêt des requêtes RSS avant destruction des modèles, réglage « Auto refresh »
de la page News feeds (`80f0b82`), icône neutre d'un favori dont le fichier
d'icône a disparu (`47f8d74`) et diagnostic du « fond d'écran par défaut non
appliqué » (`docs/SETTINGS_UI.md`). S'y ajoute le lot d'ergonomie des 5-6
décembre (validé desktop) : éditeur Kodi déplacé dans la page de réglages
(`082a24c`), suppression RSS uniquement par icône corbeille (`70bb11b`),
thème clair Clock / Nextcloud agenda-dossiers / guide TV (`f3f9c08`,
`c7ea601`), date de modification dans Nextcloud fichiers (`c7ea601`), barre du
bas « l'icône voyage puis s'accroche » (`c7ea601`) et engrenage Home hors de la
barre de recherche (`6b9d09a`).

Aucun de ces points n'a été validé sur un téléphone : ni tactile, ni densité
réelle, ni thème d'icônes Lomiri du device (cf. les rapports de loupe absente
et de chevron `image://theme/...` introuvable, section « Triage des rapports
RPM » de `.opencode/plan/ergonomie.md`).

## 0. Exigences transversales (à chaque lot)

- **Accessibilité et navigation clavier** : tout nouvel élément (bouton,
  section, ligne de widget) doit être atteignable au clavier et montrer le
  anneau de focus (`components/FocusFrame.qml`), exposer `Accessible.role`
  et un nom, et garder un ordre de focus = ordre visuel (mécanisme en place
  depuis le commit « navigation clavier »).
- **Harmonie** : réutiliser les jetons `entryBar*` / `bottomBarHeight` et les
  composants partagés (`EmptyStateMessage`, en-tête de `Main.qml`) ; aucune
  couleur codée en dur nouvelle (voir `LIGHT_DARK_WORK.md` §3).
- **Preuve** : distinguer systématiquement « compile », « testé desktop »,
  « testé appareil » ; recocher `docs/UI_VALIDATION.md` à chaque livraison.

## 1. Analyse besoin par besoin

### A. Deux environnements de test Clickable (données fictives / vide)

> Fait depuis, côté toolKit et par les conteneurs de démo : voir la fin de
> cette section (« Ce qui existe depuis ») pour l'état courant.

**État vérifié** : `clickable desktop --help` expose `--docker-image
DOCKER_IMAGE` (et `--skip-image-setup`) ; le conteneur desktop monte le HOME
hôte `~/.clickable/home` sur `/home/phablet` (vu dans `docker inspect`) ;
`--dbus` existe aussi. Deux voies donc, toutes deux réelles :

1. **Deux jeux de données (recommandé d'abord)** : scripts
   `tools/testdata/seed-full.sh` et `tools/testdata/seed-empty.sh` qui
   remplacent le contenu de `~/.clickable/home` avant
   `clickable desktop` : dossiers `~/Music`, `~/Videos`, `~/Pictures` avec
   médias factices (petits WAV/WebP), `~/.launchermodular` préconfiguré
   (toutes pages activées, chemins, une instance Kodi et un TVHeadend
   hors-ligne, un faux flux RSS local). Coût nul, aucune maintenance d'image.
2. **Deux images Docker (pour la CI ou le partage)** : `Dockerfile` dérivés
   `FROM clickable/amd64-ut24.04-1.x-<hash>` + `COPY` du squelette dans
   `/home/phablet`, lancés par
   `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable desktop --skip-image-setup --docker-image launchermodular-test:seeded`.

**Points d'attention** : les données « seedées » ne doivent contenir que des
identifiants manifestement fictifs (règle AGENTS : aucun secret) ; l'image
dérivée doit être reconstruite à chaque changement de hash du framework ;
les deux environnements ne remplacent pas le test appareil.

**Ce qui existe depuis (01/01/2027, dépôt toolKit, `demo/`)** : le besoin est
couvert par les conteneurs de démonstration, pas par
`clickable desktop --docker-image`.

- `demo/new-instance.sh full` → conteneur `lm-demo-full` : le profil
  `demo/config/full.conf` est installé à froid (aucune page à régler à la
  souris) et `demo/seed-localstorage.py` remplit les deux bases SQLite que
  l'application utilise en plus du profil (adresses des flux RSS, liste des
  tâches), l'application démarre sur l'accueil et ses pages réseau parlent aux
  faux serveurs du conteneur — Nextcloud fichiers/Notes/agenda, météo, flux
  RSS, guide TV, TvHeadend, Kodi, et les **deux radios Frontier Silicon
  fictives** de la page Hi-Fi (`radio.demo.test`, `retro.demo.test`). Deux
  nuances, ni l'une ni l'autre un défaut de l'application : la page Notes attend
  un appui sur son bouton Rafraîchir (réglage de synchronisation lu au
  démarrage, puis à l'heure du rafraîchissement), et la page Agenda (agenda
  *téléphonique* local) reste vide, son fournisseur `QtOrganizer` n'étant
  installé dans l'image que sous sa forme « memory », en mémoire de processus.
  Voir `demo/README.md`.
- `demo/new-instance.sh empty` → conteneur `lm-demo-empty` : aucun profil, vrai
  premier lancement (journal des versions, puis visite guidée « Step 1 of 11 »).
- Même image, mêmes faux serveurs : la seule différence est le fichier de
  profil, ce qui est exactement le « deux jeux de données » de la voie 1.
- Le contenu (photos, films, pistes, contacts, appels, SMS, agenda) est généré
  par le kit ; les identifiants de démo sont publiés dans `demo/README.md` et
  aucune clé de chiffrement ne voyage dans le dépôt (`demo/seed-config.py`
  remet les secrets en clair de démo, que l'application re-chiffre elle-même).
- Contrat des faux serveurs vérifié par `demo/smoke.sh` (61 tests, dont 17 sur
  fsapi) ; vérification à l'écran faite sur `lm-demo-full` (fenêtre sur
  l'affichage hôte, captures par `toolKit/x11`), avec la liste des pages
  regardées et de celles qui ne l'ont pas été dans `demo/README.md`.

Ce qui reste de la voie 1 : préparer le `~/.clickable/home` de
`clickable desktop` avec le même profil (le fichier `demo/config/full.conf` est
transposable, le media aussi), pour les cas où l'on veut l'application en
desktop plutôt qu'en conteneur de démo. La voie 2 (image Docker dérivée pour la
CI) n'est pas faite : la CI n'a pas besoin des faux serveurs, qui restent hors
dépôt applicatif.

### B. Page Vidéos : « rien ne remonte » (anomalie)

**Mécanisme vérifié** (`qml/pages/Videos.qml`) : dossier racine = réglage
`folderVideo` sinon `MySettings.getVideoLocation()` =
`QStandardPaths::MoviesLocation` ; parcours récursif asynchrone piloté par les
`onStatusChanged` de `FolderListModel` ; état vide « No video to display. ».

**Causes candidates** (à départager sur l'appareil) :
1. `MoviesLocation` non défini sur l'appareil ou vidéo stockée ailleurs
   (carte SD, Téléchargements) → dossier vide ;
2. chaîne de parsing interrompue (le parcours dépend d'une suite
   d'événements `Ready` ; une erreur de lecture d'un sous-dossier peut figer
   la récursion avec une liste vide, sans `Error` visible) ;
3. formats : la liste de filtres couvre mp4/mkv/webm/… mais pas p.ex. `.ts`.

**Plan** : journaliser `rootVideo`, `status` et `error` (drapeau `DEBUG_MODE`
seulement) ; message d'état vide nommant le dossier exploré ; bouton
« Modifier le dossier » (pattern D). **Bloquant : reproduction sur l'appareil
nécessaire** — demander au mainteneur si le message centré s'affiche ou si
la page est totalement blanche, et le chemin réel de ses vidéos.

### C. Musique : barre de lecture non collée à la barre du bas — CORRIGÉ (2026-12-05)

**Cause réelle** (contre l'hypothèse initiale) : la zone des pages s'arrête
déjà au haut de la barre du bas (`background.bottom = bottomBarLayout.top`
dans `Main.qml`), donc `MusicPlayer.qml` ajoutait une `bottomMargin` de
`bottomBarHeight` **par-dessus** cette réservation → bande vide de `gu(5)`
au-dessus de la bordure orange, en permanence (pas seulement en plein écran).
Le commentaire du fichier (« la barre est peinte par-dessus les pages ») était
obsolète.

**Correction** : marge supprimée — le joueur est ancré sur le bas de la zone
de page, donc collé à la bordure orange barre visible, et en bas de fenêtre en
plein écran (où la zone de page descend jusqu'au bas). `bottomBarHeight` ne
sert plus qu'à la barre elle-même, au tutoriel et au tiroir de réglages.

### D. Généraliser le motif RSS : message centré + bouton « Add … »

**Motif de référence vérifié** (`Rss.qml` l. 237-269) : Label blanc centré
(ajout de la page en file) + `Button` sous le message ouvrant les réglages de
la page (`pageStack.push(.../Settings.qml)`).

**Plan** :
1. étendre `components/EmptyStateMessage.qml` (ou composant jumeau
   `EmptyStateWithAction`) : propriété `actionText` + signal ouvrant les
   réglages de la page courante via le point d'entrée existant de
   `Main.qml` (`openPageSettings` / engrenage contextuel) — ne pas dupliquer
   la logique d'ouverture ;
2. appliquer aux pages « non configurées » : Files, Music, Videos (dossier
   introuvable), Calendar, NextcloudFolders, NextcloudCalendar, TvGuide,
   TvHeadend, et les états « recherche sans résultat » restent **sans**
   bouton (message seul) ;
3. **Kodi** : remplacer le bouton texte `+ Add a configuration` par le motif
   harmonisé (« Add a Kodi server »), sans `+`, aligné sous le message.

Accessibilité : `Button` Lomiri = focusable nativement ; ajouter l'anneau de
focus et le nom accessible ; vérifier Tab/Entrée sur chaque page modifiée.

### E. TV guide et TVHeadend : grille non étirée sur page large

**Défaut vérifié** : `timeWidth = Math.max(largeur utile, hours × hourWidth)`
(`TvGuide.qml:108`, `TvHeadend.qml:77` ; les numéros cités le 27 décembre
désignaient des commentaires, citation fausse dans la base, corrigée le 28 décembre) mais **l'en-tête d'heures et les
cellules gardent une largeur fixe `hourWidth = gu(9)`** (`TvGuide.qml:105`,
Repeater `TvGuide.qml:1024-1037`, délégué à `width: tvGuide.hourWidth` à
`:1013`, lignes de programmes à `:1029`) ; quand la page est plus large que `hours × 9gu`, les
programmes (positionnés à l'échelle `timeWidth`) se désalignent de la grille
horaires et la droite paraît vide.

**Plan** : rendre `hourWidth` adaptatif dans les deux pages :
`max(gu(9), (width − channelColumnWidth) / hours)` — le défilement horizontal
disparaît quand toutes les plages tiennent, et réapparaît sinon ; les
positionnements `programX/programWidth` utilisent déjà `timeWidth`.
Vérifiable desktop en redimensionnant la fenêtre + rotation.

### F. Horloge Home pixellisée

**Cause vérifiée** (`widgets/Clock.qml` + assets) : cadran PNG **600×600**
descendu à ~128 px d'affichage **sans mipmaps** (aliasing), aiguilles PNG
10×300 / 10×312 mises à l'échelle puis tournées.

**Plan sans coût par frame** :
- `mipmap: true` sur les images de cadran (génération unique, mémoire
  modeste, rendu GPU) ; `smooth: true` ;
- aiguilles : `sourceSize` calé sur la taille d'affichage × devicePixelRatio,
  ou déclinaison **SVG** des aiguilles et du cadran (même mécanisme
  d'`Image`+rotation, rendu net à toute taille) ;
- garder l'animation par rotation uniquement (pas de Canvas redrawn).

Vérification : captures desktop à plusieurs tailles de fenêtre + comparaison
avant/après ; l'option plein écran et les densités appareil restent à valider
sur l'appareil.

### G. Home : regroupement optionnel des applications par catégorie

**État vérifié** : `plugins/AppHandler` (`appinfo.cpp`) lit nom/icône/exécution
des fichiers `.desktop` mais **pas le champ `Categories`** ; les applications
sont posées sur Home sans groupement.

**Plan** :
1. **C++** (`AppHandler`/`AppInfo`) : exposer `categories` (liste lue depuis
   la clé `Categories=` des `.desktop`, y compris apps Libertine/snap/flatpak
   déjà parcourues) — le C++ reste un fournisseur de service, pas de logique
   d'affichage ;
2. **mapping JS** centralisé (`helpers/AppCategories.js`) → les 10 groupes
   demandés (dont « Développement », catégorie propre, réponse du mainteneur) :
   Internet (`Network`, `WebBrowser`…), Bureautique (`Office`),
   Graphique (`Graphics`), Son et Vidéo (`AudioVideo`, `Audio`, `Video`),
   Outils (`Utilities`, `System`, `TerminalEmulator`), Développement
   (`Development`, IDE et éditeurs), Sciences (`Science`), Éducatif
   (`Education`), Documentation (`Documentation`, `Help`), **Autres** (aucune
   catégorie connue — cas des apps Libertine/snap qui omettent souvent
   `Categories`) ;
3. **UI** : `GridView.sections` sur Home, en-tête de section non focusable
   dans le style des titres existants ; les catégories vides n'affichent rien
   (une section n'existe que si au moins un item la porte) ; option
   `appsGroupByCategory` (défaut `false`) dans les réglages de Home ;
4. ordre de focus = ordre visuel (les sections sont dans l'ordre de la vue).

**Bloquants** : valider le mapping avec le mainteneur ; vérifier le coût de
`sections` sur un très grand nombre d'applications (repli possible :
regroupement en amont dans le modèle plutôt que filtrage par section).

### H. Nouveau widget « dernières notifications » (par défaut sous Événements)

**Point bloquant vérifié** : l'image cible ne contient **aucun module QML ni
service D-Bus de notifications** (inventaire du conteneur : rien hors Telepathy
; pas de `Unity.Indicator*`) et QML pur ne parle pas D-Bus. L'API réelle du
serveur de notifications Lomiri sur l'appareil (nom d'interface, méthodes
d'historique) **n'est pas vérifiée ici et ne doit pas être inventée**.

**Plan en deux temps** :
1. **Spike appareil** (préalable obligatoire) : via `Terminalaccess` (app
   unconfined) ou `qdbus`, énumérer les noms `com.lomiri.*` /
   `org.freedesktop.Notifications`, chercher un accès à l'historique ;
   consigner l'interface exacte dans `docs/ARCHITECTURE.md` ;
2. **si accessible** : nouveau plugin C++ `NotificationsHelper` (DBus
   **asynchrone**, aucun appel bloquant dans le fil UI — règle AGENTS),
   widget `widgets/Notifications.qml` + son `Settings.qml` (nombre max,
   toucher = action possible), Loader dans `Home.qml` **placé après le bloc
   `Event.qml`** (`Home.qml:465`), réglage `widgetVisibleNotifications`
   (widget optionnel : défaut désactivé, position « sous Événements » dès
   l'activation) ;
3. **si aucune API d'historique** : variante dégraissée (le launcher
   n'enregistre que les notifications émises pendant qu'il tourne, via le
   signal `Notify`) — à accepter explicitement ou renoncer.

Accessibilité : chaque ligne de notification = élément focusable avec texte
complet ; ne pas clignoter ni défiler automatiquement (confort de lecture).

### I. Avertissements et erreurs remontés par IDEA (tri)

Tri effectué sur pièces (qmllint est vierge sur ces fichiers, et l'exécution
desktop prouve le comportement) :

1. **Faux positifs — ne pas toucher au code** :
   - « Duplicate label » dans `LomiriShape { source: Image { source: … } }`
     (`qml/PagesSetup.qml:387` et `qml/PagesSetup.qml:488`, ancienne ligne
     1917 citée plus bas) : deux
     propriétés `source` dans des objets distincts ; correct en QML (vérifié
     `qmllint`). Dans `Main.qml`, l'`Image` est désormais déclarée à part
     (invisible) et passée à `LomiriShape.source`, comme dans
     `FavoriteApp.qml`, ce qui supprime l'erreur IDEA sans changer le rendu ;
   - `tests/xmltvhelper/fixtures/*.xml` « URI is not registered » : DOCTYPE
     externe volontaire des extraits réels ; l'application et les tests le
     retirent avant analyse. Le DTD factice `fixtures/xmltv.dtd` sert à la
     validation IDE, à enregistrer localement (voir
     `tests/xmltvhelper/fixtures/README.md`) ;
   - « Void function return value is used » dans des liaisons, « 'height'
     should probably not be assigned to 'width' » quand `height: width` est
     l'idiome volontaire (icônes carrées), « 'return' is unnecessary » :
     bruit de l'inspecteur JS appliqué au QML ;
   - « Contents of collection … never queried » et « value assigned to
     'cleaned' is never used » : la collection/valeur **est** renvoyée
     (vérifié `protectSecrets`, `sanitizeName`).
2. **Corrections réelles** (sans changer le comportement) :
   - `==`/`!=` → `===`/`!==` avec conversion explicite `String()` là où un
     type `Url` est comparé à une chaîne (gardiens `folder != "file://" + root`
     dans Folders/Music/Videos — comparateur **comportemental**, à tester) ;
   - déclarations `var` dupliquées dans la même portée (`Home.qml` 281-304,
     `TvGuide.qml` 384/403, `TvHeadend.qml` 148/174 puis 235/270) : fait ;
   - `Main.qml` (pageHasSettings, refreshContextGear) : variable locale
     `component` renommée `settingsComponent` (mot-clé contextuel QML
     `component` à l'origine des erreurs d'analyse IDEA « Expression
     expected / Statement expected ») : fait ;
   - paramètres inutilisés (`body` tvheadend/Settings 89, `fileName`
     MusicPlayer 261) : préfixer `_` ou retirer ;
   - `nextcloudfolders/Settings.qml:209` : balise HTML **obsolète** dans une
     chaîne — viole aussi la règle AGENTS « pas de HTML dans les chaînes
     traduites » → correction réelle ;
   - `fileIsDir ? true : false` → `!!fileIsDir` ; variable locale redondante
     `aFolder`.
3. **Politique** : pas de réécriture massive des 68 fichiers (bruit de diff,
   risque de régression). Corriger (2) dans un passage dédié à bas coût,
   qmllint + captures avant/après sur les pages concernées ; noter les faux
   positifs ici pour ne pas y revenir.

### J. Guide TV et TVHeadend : le glissement vers la page voisine est avalé par la grille (mesuré appareil 2026-12-29)

**Comportement mesuré sur l'appareil** (24.04, 1080 px) : un glissement horizontal
qui commence au milieu de l'écran **ne change pas de page** sur ces deux pages.
Le geste est pris par le `Flickable` de la grille (`TvGuide.qml:1009`,
`flickableDirection: HorizontalFlick` à `TvGuide.qml:1015` ; `TvHeadend.qml:686`), dont le
`contentWidth` est `timeWidth` : il a de la place à parcourir, il garde donc
l'axe. Un glissement qui part de la colonne des chaînes (x ≈ 120) atteint le
pager — prouvé par le journal : la page Flux s'est rechargée en arrière, puis
les deux lignes du magasin d'instantanés sont apparues en tournant vers la
gauche. Les quatre gestes partis au milieu de l'écran sur la Guide TV n'ont,
eux, produit **aucun** changement d'abonnement `DataSync`.

Ce n'est pas une régression du chantier `refacto-qualite` et ce n'est pas un
plantage : pour la page, le geste sert à parcourir la grille. Mais l'utilisateur
qui veut changer de page sans viser la colonne des chaînes a l'impression que le
lanceur ne répond pas, et rien ne le lui dit.

**Pistes, aucune correction engagée** : (a) ne réclamer l'axe horizontal au pager
que quand la grille est à son bord (`atXBeginning` / `atXEnd`) ; (b) réserver une
bande non défilante au-dessus de la grille ; (c) accepter et documenter. Le (a)
est le plus proche de l'usage des autres pages, mais le pager a son propre
historique de bugs de glissement (`docs/KNOWN_ISSUES.md`) : à traiter avec ses
scénarios de regression, pas au passage.

## 2. Points bloquants résumés

| # | Besoin | Blocage | Levée |
|---|---|---|---|
| 1 | H notifications | API historique Lomiri non vérifiée ; pas de module dans l'image | spike `qdbus` sur l'appareil |
| 2 | B vidéos | reproduction appareil nécessaire (message vu ? chemin réel ?) | retour mainteneur + logs DEBUG |
| 3 | C player | cause à confirmer (plein écran ?) | matrice desktop + réponse mainteneur |
| 4 | G catégories | mapping à valider ; `Categories` absent de beaucoup d'apps Libertine/snap → « Autres » | accord sur le mapping |
| 5 | A environnements | choisir jeu de données (script) vs images (CI) | décision mainteneur |
| 6 | D/E/F… | interactions avec le thème clair | définir les jetons (`LIGHT_DARK_WORK.md` §4.1) avant D/G/H |

## 3. Route proposée (phases)

| Phase | Contenu | Coût | Vérification |
|---|---|---|---|
| 1 | Bugs à portée : **C** player (condition plein écran), **E** grille TV adaptative, **I** corrections réelles | Bas | desktop + redimensionnement + clavier |
| 2 | **D** motif « message + Add … » (composant + toutes pages + Kodi), **F** rendu horloge | Moyen | desktop, captures avant/après |
| 3 | **A** jeux de test seedés/vide (scripts ; images ensuite si demandé) et **B** diagnostic Vidéos instrumenté | Moyen | desktop ; appareil pour B |
| 4 | **G** catégories Home (C++ + `sections`) | Moyen+ | desktop gros jeu d'apps ; appareil |
| 5 | **H** notifications — spike d'abord, puis plugin + widget si l'API existe | Élevé | **appareil obligatoire** |

Chaque phase se livre avec : qmllint, captures desktop par pointeur
(`tools/debug/`), checklist `UI_VALIDATION.md` dont les lignes clavier et
contraste, et mention explicite de ce qui reste à valider sur l'appareil.

## 4. Questions ouvertes au mainteneur — réponses reçues (déc. 2026)

1. **Vidéos** : sur la version clickable, la page affiche bien « No video to
   display. » → la page n'est pas blanche ; reste à connaître le chemin réel
   des vidéos sur l'appareil (l'instrumentation `DEBUG_MODE` du dossier
   exploré garde tout son intérêt).
2. **Player Musique** : aucune option plein écran vue ; les tests se font en
   **redimensionnant la fenêtre** → la matrice de reproduction desktop se
   fait par redimensionnement (barre visible/masquée selon la hauteur).
3. **Environnements de test** : **directement deux images Docker** (une
   seedée avec données fictives pour les captures d'écran et la vidéo de
   démonstration, une vide). Les scripts de jeux de données restent la brique
   interne des images.
4. **Catégories** : « Développement » est **une catégorie propre** (IDEA,
   VSCodium…) — les groupes demandés sont donc Internet, Bureautique,
   Graphique, Son et Vidéo, Outils, **Développement**, Sciences, Éducatif,
   Documentation, Autres.
5. **Notifications** : confirmé — widget **désactivé par défaut**, position
   « après Événements » à l'activation.

## 5. Résolu en parallèle : SIGSEGV « dernière page » du RPM 2.5.0-25

Le crash (jusqu'ici attribué à la page Kodi) survient en fait **en atteignant
la dernière page**, par swipe gauche/droite ou au clavier : la pagination
circulaire rend alors actif le **clone de Home**, dont l'incubation asynchrone
déclenche `applyAppFilters()`/`permaFilter()` sur un inventaire contenant des
`AppInfo` **dangling** (objets possédés par QML mais référencés, et détruits,
par `AppHandler`). Diagnostic complet, preuve par cores et A/B avant/après
dans `docs/KNOWN_ISSUES.md` §2.5 ; correctif dans `plugins/AppHandler`
(propriété des entrées empruntées + hook `destroyed()`), validé desktop.

## 6. Livré en parallèle : réglage « Auto refresh » de la page News feeds

Demande du mainteneur : un interrupteur « Auto refresh » sur *on* par défaut,
donnant accès à une fréquence de rafraîchissement réglée sur 15 min, fréquence
sans effet quand l'interrupteur est éteint (rafraîchissement alors uniquement
manuel), implémentation soignée côté accessibilité.

- Deux propriétés déclarées dans le bloc `Settings` de `qml/Main.qml` (règle 1) :
  `rssAutoRefresh` (vrai par défaut) et `rssRefreshMinutes` (15). L'ancienne
  durée de cache `feedCacheTimeout`, lue sans être déclarée, disparaît avec.
- `qml/pages/Rss.qml` : minuteur **one-shot** réarmé par `scheduleAutoRefresh()`
  — pas un minuteur `repeat` dont le `running` serait lié, parce que `restart()`
  casserait le binding. Il ne tourne que **page visible** et avec au moins un
  flux ; il est réarmé à l'arrivée des articles, à l'affichage de la page et
  après chaque relecture demandée à la main. La fenêtre de cache du helper
  d'HTTP suit l'intervalle (0 quand l'interrupteur est éteint, donc le bouton
  « Recharger » va toujours chercher sur le réseau).
- `qml/pages/rss/Settings.qml` : page migrée vers `SettingsPage` /
  `SettingsSection` / `SettingsCard`, avec une section « Refresh » — ligne
  `RowLayout` + `Label` + `Switch` pour l'interrupteur,
  `ListItemHeader.ItemSelector` pour la fréquence (5/15/30/60 min).
  Accessibilité : `Accessible.name`/`description` sur les deux réglages,
  `activeFocusOnTab`, cible tactile `gu(4.5)`, fréquence **grisée et désactivée**
  quand l'interrupteur est éteint, et son effet écrit en toutes lettres
  (« Les nouveaux articles sont chargés sur un minuteur. » / « Les articles ne
  sont chargés que quand vous rechargez la page. »).

Vérifié desktop (flux local servis sur `127.0.0.1`, hors réseau extérieur) : la
page et ses réglages s'affichent, l'interrupteur écrit `rssAutoRefresh` dans le
profil et grise/active la fréquence, le minuteur part à l'intervalle réglé
(60 s avec 1 min) et déclenche le rechargement. Restent à valider **sur
l'appareil** : le fetch réel derrière `Lomiri.Connectivity` (le conteneur
annonce `Offline`, voir `toolKit/docs/DEBUG_README.md` §7) et le choix d'une fréquence au
tactile dans le pop-up de liste.

## 7. Livré en parallèle : encadré « Appearance » — aperçu, reset, mode clair (2026-12-05)

Réponses du mainteneur (5 déc.) aux questions posées après le RPM 2.5.0-27, à
livrer sur la page Home Settings :

1. « que l'ensemble de l'encadré Appearance montre dynamiquement les
   changements apportés sur cette partie pour tous les réglages d'apparence » ;
2. « Ajouter un bouton "reset" qui remet le font d'écran par défaut, le
   réglage de wallpaper opacité sur 75, blur 50, opacity 10 » ;
3. « Ajouter un mode clair/sombre qui change la couleur de l'opacité
   blanc/noir ».

- **Carte vivante** (`qml/pages/home/Settings.qml`) : ce n'est plus un simple
  encadré d'aperçu — toute la carte Appearance porte la pile de fond en direct
  (fond d'écran à son opacité, flou mis à l'échelle de la carte, couche
  colorée au réglage courant), donc l'effet d'un curseur est visible là où est
  le doigt, même sur petit écran. Une rangée d'aperçu en tête garde ce que le
  fond ne peut pas montrer : deux tuiles dans le style d'icônes choisi
  (`LomiriShape`, motif de `Pagemanagement.qml`) et le nom de l'application
  dans `settings.textColor` ; les libellés de la carte suivent
  `appearanceInk` (voir `backgroundTextColor`). Les réglages étant partagés,
  les curseurs agissent aussi sur les pages réelles.
- **Reset** : `Button { iconName: "revert" }` écrivant exactement
  `backgroundMode = "default"`, `backgroundBlur = 50`,
  `backgroundOpacity = 0.1` ; il sort aussi du mode clair et la valeur visée
  est rappelée sous le bouton.
- **Mode clair/sombre** : propriété `backgroundOverlayLight` déclarée dans le
  bloc `Settings` de `qml/Main.qml` (règle 1). La propriété en lecture seule
  `launchermodular.backgroundOverlayColor` centralise la couleur de la couche
  (couleur unie de la palette en mode « color », blanc en mode clair, sinon
  `backgroundColor`) et équipe le fond de `Main.qml`, l'aperçu et le rectangle
  de `Pagemanagement.qml`. Le `Switch` fait suivre `settings.textColor`
  (#111111 / #FFFFFF) pour que le texte des widgets reste lisible.
  Accessibilité : `Accessible.name`/`description` avec l'effet courant en
  toutes lettres, `activeFocusOnTab`.
- **Corrigé au passage** : `backgroundImageSource` renvoie désormais une URL
  absolue (`Qt.resolvedUrl`). La chaîne relative `../assets/wallpaper.png`
  était résolue par chaque `Image` relativement à SON fichier : correct pour
  `Main.qml` et `Pagemanagement.qml`, noir pour l'aperçu de
  `pages/home/Settings.qml`, trois niveaux plus bas (constaté en capture).

Deuxième retour utilisateur le même soir : « si je choisis une couleur, le
wallpaper opacity n'est plus modifiable ; quelle est la différence entre
wallpaper opacity et background opacity, y a-t-il un intérêt à distinguer les
deux ? sinon conserver uniquement background opacity ».

- **Réponse** : les deux réglages sont distincts *quand il y a une image*
  (l'opacité de la photo, puis le voile sombre/clair au-dessus) ; en mode
  couleur unie, il n'y a plus de photo et **un seul réglage reste utile**,
  `backgroundOpacity`, qui porte la transparence de la couleur.
- **Appliqué** : plus aucun curseur grisé. En mode couleur, la carte n'affiche
  qu'un curseur « Colour opacity » (écrit `backgroundOpacity`) ; le flou est
  masqué là où il n'y a rien à flouter (couleur unie, pas de fond d'écran) ;
  une légende en gris explique la différence sous les deux curseurs en mode
  image. Le reset ne touche plus `backgroundImageOpacity` (déclaré à 1,0 :
  photo pleine, la couche seule gère la lisibilité) et sa mention « 75 % » a
  disparu du texte du bouton comme du journal de la spec.
- Les profils existants gardent leur opacité d'image : le réglage reste
  déclaré dans le bloc `Settings`, seuls le reset et l'affichage changent.

Vérifié desktop (fenêtre 560×1040, captures `cap-prev-*.png`,
`cap-preview-light.png`, `cap-light-home.png`, `cap-dark-home.png`) : l'aperçu
rend le fond par défaut flouté avec les tuiles et le nom ; « Light overlay »
activé par un vrai clic (XTEST) écrit `backgroundOverlayLight=true` +
`textColor=#111111` et la Home passe à la couche blanche avec texte sombre
lisible ; « Reset appearance » restaure les quatre valeurs (mesuré : blur
32 → 50, mode clair → éteint, textColor → #FFFFFF). Limites connues : les
pages qui peignent leur propre texte blanc en dur ne suivent pas encore le
mode clair (`docs/SETTINGS_UI.md`) ; rotation, densité réelle et tactile
restent à valider sur l'appareil.

Deux pièges rencontrés et corrigés pendant cette itération, à retenir pour
toute carte similaire :

- recaler un fond sur la `SettingsCard` par `parent:` + `anchors.fill:`
  déclarés ensemble échoue (« Cannot anchor to an item that isn't a parent or
  sibling », la page ne se charge plus) — il faut faire les deux dans
  `Component.onCompleted` ;
- un clic utilisateur sur un `Switch` remplace son binding par la valeur
  posée à la main : après un changement externe du réglage (le reset), le
  switch reste affiché à l'ancien état tant que le code ne remet `checked`
  impérativement pas.
