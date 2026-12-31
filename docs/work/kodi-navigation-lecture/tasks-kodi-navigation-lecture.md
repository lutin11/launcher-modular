# Tâches — navigation et contenu lu de la page Kodi

**Fonctionnalité** : `kodi-navigation-lecture` · Design :
`design-kodi-navigation-lecture.md` · Spécifications :
`specifications-kodi-navigation-lecture.md`.

Règles du chantier, rappelées parce qu'elles décident de l'ordre :

- **Q1 (le sort de Back) et Q2 (placement de `<<`/`>>`) sont posés au mainteneur
  avant de toucher au pavé** : ils changent le modèle du `Repeater`, donc le code.
  La logique pure (K1) et l'encadré (K4) ne dépendent pas de ces réponses.
- Les décisions pures vont dans `qml/pages/kodi/KodiItem.js`, testées par
  `node tools/tests/run.mjs`, pas dans la page.
- Chaque lot : builds **24.04 et 20.04**, amd64 **et** arm64 (20.04 arm64
  impossible ici, le dit explicitement) ; `tools/debug/qml-compile-check.sh` sur
  les deux images ; `tools/debug/connections-syntax-check.sh` ;
  `python3 tools/debug/doc-line-drift.py --apply` puis `sh tools/debug/doc-line-check.sh` ;
  commit local (pas de push).
- Rien n'est dit « validé » sans dire à quel niveau : compilé, testé par un
  harnais, vu en desktop/container, vu sur l'appareil.
- `po/*.po` ne sont jamais édités à la main : `git checkout -- po/` après chaque
  build qui les régénère.

## K0 — décisions (avant code)

- [x] K0.1 Obtenir la réponse du mainteneur sur **Q1**. **Reçue le 30 décembre :
  « dans ce cas, créer une ligne avec le bouton Home (logo) et Back ».** Home et
  Back quittent le pavé pour une ligne à eux ; le pavé garde les quatre directions
  et `OK` (une croix). Ni (A) ni (B) ni (C) : voir design §2.3.
- [x] K0.2 Obtenir la réponse du mainteneur sur **Q2**. **Reçue le 30 décembre :
  « l'ordre des boutons sera le suivant: |< |<< carré (stop) triangle (lecture)
  >>| >| ».** Six touches à cet ordre, donc rendu par **icônes** (les formes sont
  nommées) et plus par les glyphes `<<`/`>>` décidés le matin.
- [x] K0.3 Vérifier les noms d'API dans les sources de Kodi (`Input.Left`,
  `Input.Right`, `Player.Seek` + enum `step`, `List.Fields.All` pour les
  propriétés d'item, absence de `summary`). **Fait le 30 décembre 2026**, sources
  citées au §1 du design.
- [x] K0.4 Vérifier la disponibilité de l'icône `go-home` sur les deux images
  maintenues. **Fait le 30 décembre 2026** : présente dans
  `/usr/share/icons/Humanity/actions/` dans `lm-demo` et `lm-demo-2004`.
- [x] K0.5 Chercher une chaîne « rien n'est lu » existante. **Fait le 30 décembre
  2026** : seule `Connected, nothing playing` existe (`qml/pages/Kodi.qml`, ligne
  du refus de `Player.GetActivePlayers`). Elle dit **deux choses** (connecté +
  rien en lecture) ; l'utiliser pour refuser un saut affirmerait une connexion.
  **Décision : nouvelle chaîne courte `Nothing is playing`**, qui ne dit que ce
  dont la page est sûre à ce moment-là.

## K1 — module pur `KodiItem.js`

- [x] K1.1 `qml/pages/kodi/KodiItem.js` écrit (`.pragma library`) avec
  `describe(item)` retournant `{ title, detail, description }`, plus les
  fonctions d'appui `text`, `count`, `positive`, `twoDigits`, `episodeLabel`.
  Écrit le 30 décembre. **Un écart avec le §4.2 du design, corrigé dans le
  design** : l'année passe par `positive`, pas par `text`, parce que Kodi
  répond `0` pour une année inconnue et qu'un « 0 » sous un titre n'est pas une
  information.
- [x] K1.2 `tools/tests/kodiitem.test.mjs` écrit : treize cas (rien / titre ou
  label / film avec résumé et année / épisode avec série et `S##E##` / chanson
  artiste+album / ordre des replis du paragraphe / titre seul / item sans titre /
  champs vides et année 0 / les trois formes de `episodeLabel` / `count` /
  `positive` / `text` sur les listes). **Mesuré le 30 décembre : `node
  tools/tests/run.mjs` → 240/240** (227 avant ce fichier).
- [x] K1.3 Vérifier que `KodiItem.js` arrive dans le paquet. **Fait le 30 décembre
  2026** : `CMakeLists.txt` installe `qml/` entier (`install(DIRECTORY qml …)`), et
  l'extraction des chaînes prend `qml/*.qml` **et** `qml/*.js`. Rien à ajouter.

## K2 — pavé de navigation

- [x] K2.1 Le pavé a les quatre directions et `OK` : trois colonnes, Haut au
  centre du haut, `<` · `OK` · `>`, Bas au centre du bas. Chaque entrée du modèle
  écrit **tous** les champs (une absente arriverait dans une propriété `string`
  comme `undefined` et imprimerait une erreur de liaison).
- [x] K2.2 Largeur du pavé : `Math.min(units.gu(32), parent.width)`, cellules
  calculées par `navPad.cellWidth`, hauteur `gu(6)` inchangée. Le pavé de trois
  colonnes faisait `gu(24)` **sans égard à la largeur de la page** : à quatre
  colonnes il aurait débordé sur un téléphone étroit, d'où le `Math.min`.
- [x] K2.3 `Accessible.name` : `name` → `label` → `method`, et le modèle porte
  un `name` traduit pour chaque touche. **`go-home` vérifié présent dans le thème
  de la session** : `suru` le contient, et `suru` hérite de `Humanity` (quatre
  tailles) puis `hicolor` — mesure dans `lm-demo` le 30 décembre, tableau au §9
  du design.
- [x] K2.4 Glyphes et « OK » rendus à `font.pixelSize: units.gu(1.8)` (la
  convention du dépôt pour dimensionner un texte, celle de
  `qml/pages/home/Settings.qml` ; `units.pixelSize` et `units.fontSizes` ne sont
  pas utilisés ici parce que non éprouvés dans ce dépôt). Le mot « Back » n'est
  plus dans une cellule de la croix mais dans la ligne système, à la moitié de la
  largeur du pavé : le voir à l'écran est repris en K5.9.
- [x] K2.5 Clavier : `Keys.onLeftPressed` / `onRightPressed` acceptés **sur les
  deux cellules concernées seulement** (gardés par `modelData.method`), avec
  `event.accepted = true`. Le delegate a reçu une fonction `tap()` partagée par
  la souris, Entrée et Espace, au lieu de trois copies de l'appel.
- [x] K2.6 **Rework du 30 décembre (réponses K0.1/K0.2)** : extraire la touche en
  composant `qml/pages/kodi/RemoteKey.qml` — pavé, ligne système et ligne de lecture
  en étaient trois copies ; les règles clavier
  (`Enter`/`Espace`, et `Left`/`Right` acceptés **seulement** sur la touche qui porte
  le `Input.Left`/`Input.Right` correspondant) et `Accessible.name` n'existent donc
  plus qu'une fois. `handler` (la page) et `textColor` sont passés en propriétés :
  un fichier .qml a son propre contexte, les ids du fichier qui l'instance n'y sont
  pas visibles. `Kodi.qml` a déjà `import "kodi"`, donc rien à ajouter. Le bouton
  muet garde son `Rectangle` : sa couleur de fond et sa bordure dépendent de l'état
  muet, ce qui n'est pas la forme d'une touche du pavé.
- [x] K2.7 Ligne système sous le pavé : Accueil (`go-home`, `Input.Home`) et Back
  (`Input.Back`), chacun à la moitié de `navPad.width`. **La largeur lit
  `systemRow.spacing`, pas `spacing`** : voir K5.11, c'est le défaut que le test du
  mainteneur a vu.

## K3 — saut `<<` / `>>`

- [x] K3.1 `property int activePlayerId: -1`, écrit dans `refreshStatus()` quand
  un lecteur est actif, remis à `-1` quand il n'y en a pas (même endroit que le
  `nowPlaying = ""`).
- [x] K3.2 `function seek(step)` : aucune requête et ligne d'état
  `i18n.tr("Nothing is playing")` si `activePlayerId` vaut `-1`, sinon
  `send("Player.Seek", { playerid: activePlayerId, value: { step: step } })`.
- [x] K3.3 Les deux touches sont dans la ligne de lecture, qui passe de quatre à
  six cellules, largeur `(parent.width - gu(2.5)) / 6`. Le delegate accepte
  désormais un `label` en plus d'une `icon`, et **`Accessible.name` porte un mot
  traduit** là où il portait le nom d'action (`playpause`).
- [x] K3.5 **Rework du 30 décembre (réponse K0.2)** : la ligne prend l'ordre écrit
  par le mainteneur — `media-skip-backward`, `media-seek-backward`,
  `media-playback-stop`, `media-playback-start`, `media-seek-forward`,
  `media-skip-forward`. Les six noms sont **mesurés présents dans le thème du
  container de développement** (suru, qui hérite de Humanity), tableau au design
  §3. Le saut passe donc par une icône et non plus un glyphe ; `<` et `>` du pavé
  restent des glyphes, comme demandé.
- [x] K3.4 Chemin relu (pas mesuré) : `send()` remet `busy` à `false` **avant**
  d'afficher l'erreur, donc un refus de Kodi ne laisse pas la page bloquée, et le
  message de Kodi passe dans `statusText`. Le `busy` garde une conséquence qu'il
  faut dire : **un appui arrivé pendant une requête en cours est ignoré sans un
  mot** — comportement existant de `send()`, non changé ici, et qui se voit sur
  un lien lent où l'on martèle `>>` (§9 du design).

## K4 — encadré « ce qui est lu »

- [x] K4.1 Liste longue `richItemProperties` (onze noms, tous de l'enum
  `List.Fields.All`) et liste courte `plainItemProperties` (les trois noms
  demandés avant l'encadré) ; le premier refus de Kodi bascule sur la courte et
  refait la requête une fois, sans possibilité de boucle.
- [x] K4.2 `property var nowItem: null` garde la réponse, et
  `readonly property var nowInfo: KodiItem.describe(nowItem)` rend la décision.
  `nowPlaying` reste la chaîne du titre, puisque la ligne d'état du haut la
  construit (« Playing: %1 ») ; `readItem()` l'écrit, le rendu ne la lit pas.
- [x] K4.3 L'encadré bordé (même fond et même bordure que les touches) remplace
  le `Label` de fin de colonne : titre en gras deux lignes max, détail en gris à
  `gu(1.4)`, paragraphe, et la phrase de repli quand détail et paragraphe sont
  vides — deux phrases selon qu'un titre existe ou non. Il est dans la `Column`
  qui défile, donc un résumé long défile au lieu d'écraser le pavé.
- [x] K4.4 `nowItem` est remis à `null` dans la branche « aucun lecteur actif »
  de `refreshStatus()` (l'ancien `nowPlaying = ""` n'aurait pas vidé l'encadré),
  et `readItem()` écrit `nowItem = item`, `item` valant `null` quand la réponse
  ne porte pas d'item.
- [x] K4.5 Cas texte long : **mesuré le 30 décembre** avec un résumé de **neuf
  phrases** renvoyé par le faux serveur (mode `rich`) : l'encadré s'agrandit
  jusqu'à la fin du paragraphe sans écrasure (bordure visible sous le dernier mot),
  la page défile, et les trois rangées de touches restent accessibles au-dessus
  (`kodi-longtext3/4/5.png`). Le paragraphe est dans la `Column` qui défile, comme
  prévu au design.

## K5 — vérifications

- [x] K5.1 `node tools/tests/run.mjs` → **240/240** (mesuré le 30 décembre, après
  la dernière retouche de `Kodi.qml`).
- [x] K5.2 `sh tools/debug/connections-syntax-check.sh` → **0 handler en forme
  `function onX()`** (mesuré le 30 décembre).
- [x] K5.2bis `python3 packaging/desktop/collect-icons.py --qml qml --dest …` :
  c'est **le contrôle des noms d'icônes du projet** (il imprime
  « icons not found in the build themes: … » pour tout nom absent, et le build
  desktop installe ces icônes). `go-home` n'est pas dans la liste des noms
  manquants mesurée le 30 décembre 2026 sur cette machine — à confirmer après le
  lot, avec les 26 noms manquants déjà là avant lui. **Mesuré le 30 décembre
  après le lot : les 26 mêmes noms, aucun ajouté.** Mais le contrôle **ne voit pas
  `go-home`** : il ne lit que les littéraux `Icon { name: "…" }`, et l'`Icon` du pavé
  lit `modelData.icon`. La preuve que le nom n'est pas regardé est que la liste est
  identique avant et après son ajout ; `go-home` a donc été vérifié à la main dans le
  thème de la session (design §7.1). Constat à remonter au mainteneur.
- [x] K5.3 Builds amd64 **24.04** et **20.04**, puis `git checkout -- po/`. **Mesuré le
  30 décembre : les deux `rc=0`** (le 24.04 relancé après le correctif de hauteur de
  l'encadré, le 20.04 après celui-ci aussi), et `po/` remis à son état du dépôt après
  chaque build (les builds régénèrent les `.po`).
- [x] K5.4 `sh tools/debug/qml-compile-check.sh` ciblé sur les fichiers du lot
  dans **les deux images** (`QML_PROBE_IMAGE`), chacun sur l'arbre de son framework.
  **Mesuré le 30 décembre, sur le fichier corrigé** : `pages/Kodi.qml` et
  `pages/kodi/RemoteKey.qml` compilent dans l'image **24.04** (2/2, `rc=0`) et dans
  l'image **20.04** (2/2, `rc=0`). Le lot complet sur l'arbre 24.04 a été rendu avant
  le lot Kodi (97 compilent / 6 hors portée / 0 échec, `rc=0`). **La première tentative
  sur l'image 20.04 est à jeter** : elle jugeait un arbre construit en 24.04 et
  échouait sur « plugin cannot be loaded for module NetworkHelper … uses incompatible
  Qt library (5.15.0) », ce qui n'apprend rien sur le fichier. Deux leçons écrites dans
  `AGENTS.md` : la sonde juge l'image **et** l'arbre du même framework, et un `.js`
  passé en argument n'est pas du QML (il est désormais annoncé hors de portée).
- [x] K5.5 Build **arm64** 24.04 : **`rc=0` le 30 décembre**
  (`launchermodular.lut11_2.5.0_arm64.click`). Le build 20.04 arm64 reste impossible
  ici (image sans `/usr/bin/gmake`, mesuré dans le chantier `page-aujourdhui`) : à
  dire dans le rapport.
- [x] K5.6 Écrans dans `lm-demo` avec `clickable_debut_tool_kit` : pavé à quatre
  touches + icône d'accueil, ligne de lecture à six touches, encadré vide (« rien
  n'est lu »), et si possible encadré avec résumé (réponse simulée — dire comment
  elle a été obtenue, c'est une simulation, pas un Kodi réel). **Six états capturés le 30
  décembre** : liste des instances, contrôles avec résumé complet, paragraphe long
  défilé jusqu'à sa fin, titre seul avec la phrase de repli, « rien n'est lu », et
  vie-version-de-Kodi (liste courte après refus de la longue). **Ces écrans ont
  trouvé un défaut que ni les logs ni la sonde ne disaient : l'encadré faisait
  0 px de haut** (un `Rectangle` n'est pas dimensionné par ses enfants) et son texte
  se peignait sur le pavé — corrigé, revérifié à l'écran. Le journal du faux serveur
  prouve les requêtes émises (`Player.Seek` avec `playerid` et `step`, `Input.Left`,
  `Input.Home`, les onze noms de `Player.GetItem`, puis les trois après refus) ;
  **les effets — curseur qui bouge, saut de quelques secondes — restent à valider
  sur un vrai Kodi**.
- [x] K5.7 `docs/UI_VALIDATION.md` parcourue et recopiée avec ✓/✗/N/A dans le
  rapport final (section « Validation UI »), y compris les deux règles ajoutées par ce
  lot : un conteneur décoratif sans `height` fait 0 px, et des touches posées par un
  positionneur qui se recouvrevrent viennent d'une largeur lue 0.
- [ ] K5.8 Appareil : **non fait tant que le téléphone est déconnecté** — l'état
  dans le rapport.
- [x] K5.9 **Après le rework (K2.6/K2.7/K3.5)** : rebuild 24.04 et 20.04 amd64, sonde
  de compilation sur `pages/Kodi.qml` **et** `pages/kodi/RemoteKey.qml` dans **les
  deux images** (chacun sur son arbre), `node tools/tests/run.mjs`,
  `sh tools/debug/connections-syntax-check.sh`, écrans des trois rangées dans
  `lm-demo` — en particulier « Back » dans sa cellule de la ligne système et les six
  icônes de la ligne de lecture à une petite largeur. **Fait le 30 décembre, sur
  l'arbre du fichier corrigé** : build 24.04 amd64 `rc=0`, sonde 24.04 « OK
  pages/Kodi.qml », « OK pages/kodi/RemoteKey.qml » (2/2, `rc=0`) ; les captures
  montrent la croix, puis la maison et « Back » **côte à côte** (le défaut est parti),
  puis les six icônes de la ligne de lecture dans l'ordre demandé ; le journal du
  faux serveur a reçu les dix requêtes attendues (avancement, point 4) et le journal de
  l'application ne contient plus aucune ligne « spacing is not defined ». **Relancés
  ensuite sur le fichier corrigé** : build 20.04 amd64 `rc=0` + sa sonde (2/2, `rc=0`),
  build arm64 24.04 `rc=0`. Les quatre cibles sont donc vertes sur le layout définitif.
- [x] K5.10 Un incident à dire : la sonde 20.04 lancée dans la chaîne
  « build 20.04 puis sonde » est sortie **127 sans aucune ligne de résumé**, alors
  que la même commande relancée seule une minute plus tard rendait « OK
  pages/Kodi.qml », `rc=0` (mesuré le 30 décembre, log `k-b20b.log` et la trace
  `sh -x`). Ce code vient du conteneur, pas du fichier jugé, et la cause exacte
  n'est pas établie. **Le résumé d'une exécution ne vaut que lu** : rien n'est
  imprimé quand le conteneur n'imprime rien, et c'est le lot de contrôle de la sonde
  qui a fait voir le manque. **Clôturé le 30 décembre** : la chaîne complète
  relancée après le correctif (build 20.04 + sa sonde, log `k-b20d.log`) s'est
  déroulée sans incident (`b20_rc=0`, `q20_rc=0`, résumé lu).
- [x] K5.11 **Retour de test du mainteneur (30 décembre) : « les boutons Home et
  Retour sont supperposés ».** Le delegate de la ligne système calculait sa largeur
  `(systemRow.width - spacing) / 2`, et `spacing` seul ne désigne pas l'écartement de
  la Row depuis un delegate : **mesuré dans les deux images**
  (`tools/debug/delegate-scope-check.sh`, écrite pour l'occasion) — la liaison imprime
  « ReferenceError: spacing is not defined » **une seule fois** et rend **0**, les deux
  touches se retrouvent en `x = 0` et se peignent l'une sur l'autre. Corrigé par
  `systemRow.spacing`. La sonde garde les deux pièges : sa moitié runtime échoue si le
  fait change, sa moitié statique refuse tout `spacing` lu cru dans une zone de delegate
  du dépôt (`rc=0` dans les deux images le 30 décembre, contrôles imprimés : le fichier
  à refuser est refusé, la lecture légitime du `Grid` passe). Récit dans
  `docs/KNOWN_ISSUES.md` §2.43, règle dans `AGENTS.md` et `docs/UI_VALIDATION.md` §1,
  mode d'emploi dans `toolKit/docs/DEBUG_README.md` §6.1octi. **Ce que ni l'un ni l'autre n'avait vu
  avant ce test** : les deux fichiers passaient la compilation dans les deux images, et
  message ne se lit que dans les logs du démarrage — c'est l'écran qui a vu la géométrie.

## K6 — documentation

- [x] K6.1 `docs/ARCHITECTURE.md` : la ligne de la page Kodi (télécommande) dit
  ce qu'elle commande — ajouter gauche/droite, saut, et l'encadré du contenu lu.
- [x] K6.2 `docs/KNOWN_ISSUES.md` §2.42 : consignage du point « `activePlayerId` périmé
  → Kodi répond playerid inconnu ». Consigné comme **accepté en attendant**, en
  disant ce qui n'est **pas mesuré** : aucun serveur Kodi joignable le 30 décembre, donc
  la formulation du refus sur un vrai Kodi est inconnue. Une règle d'écran ajoutée au
  passage dans `docs/UI_VALIDATION.md` §1 : un conteneur décoratif (`Rectangle`) sans
  `height` fait 0 px et son texte passe sur les voisins — ce que ces écrans ont trouvé.
- [x] K6.3 `docs/README.md` : le nouvel emplacement `docs/work/kodi-navigation-lecture/`
  dans la ligne des dossiers de chantier.
- [x] K6.4 `python3 tools/debug/doc-line-drift.py --apply` (0 repositionnement,
  puis 0 refus nouveau) et `sh tools/debug/doc-line-check.sh` (**696 références,
  toutes désignant une ligne existante**, 29 exemptées), mesurés le 30 décembre
  après les dernières écritures des quatre documents du chantier.


## K7 — retour de l'appareil réel (30 décembre au soir)

- [x] K7.1 L'appareil est connecté (OnePlusN10, Ubuntu Touch 24.04) et le paquet
  arm64 du lot y est installé. `su` en adb ne passe pas sans le mot de passe de
  l'appareil (« Authentication information cannot be recovered ») : c'est le
  mainteneur qui a lancé `clickable` (commande documentée du dépôt), le mot de
  passe n'étant ni saisi ni manipulé par les outils. Capture d'écran **sans root** :
  `GLIBC_TUNABLES=glibc.rtld.optional_static_tls=1048576 mirscreencast -m
  /run/mir_socket -n 1`, 1080×2400 RGBA, mesuré le 30 décembre.
- [x] K7.2 **Géométrie conforme sur l'écran réel** : la maison et « Retour » sont
  **côte à côte** — le défaut signalé par le mainteneur a disparu là où il avait été
  vu ; croix du pavé, ligne de lecture à six icônes dans l'ordre demandé, curseur de
  volume à 99 lu sur le Kodi du mainteneur, encadré bordé sous la barre
  (`/tmp/opencode/dev-shots/devshot-1.png`). Le statut affiché vient d'un
  `JSONRPC.Ping` qui a répondu sur ce serveur réel.
- [x] K7.3 **Défaut vu sur l'appareil, dans l'intention de la demande** : le film
  lancé **depuis la page** laissait l'encadré à « Nothing is playing ». La page ne
  relit le lecteur qu'à la connexion et au `↻` de l'en-tête, et Kodi ouvre son
  lecteur **après** avoir répondu à la commande. Corrigé par un **suivi borné après
  touche** : `send()`, pour tout sauf `Application.SetVolume` et
  `Application.SetMute`, relit l'état jusqu'à trois fois, 1,5 s d'écart, et
  s'arrête dès qu'un lecteur répond ou que le serveur refuse le ping. La relecture
  est silencieuse (pas de « Connecting… » qui ferait clignoter la ligne à chaque
  appui). Toujours **zéro sondage** : rien ne relit tant que personne n'appuie —
  mesuré au faux serveur : mode `none`, une touche → exactement trois lectures puis
  plus rien (journal `/tmp/kodi-fake.log`) ; mode `rich`, une touche → une seule
  lecture et l'encadré rempli sans reconnexion, statut « Playing: … ».
- [ ] K7.4 **Reste à revivre sur l'appareil** : le paquet corrigé (arm64, md5
  `5258e8da…`) est poussé dans `~/.cache` de l'appareil, **pas encore réinstallé**
  (mot de passe du mainteneur). À valider là-bas : démarrer un film avec le pavé,
  l'encadré doit se remplir en ~2 s.
- [x] K7.5 Vérifications du suivi, mesurées le 30 décembre : build 24.04 amd64
  `rc=0` + sa sonde de compilation (`OK pages/Kodi.qml`, `rc=0`) ; build 20.04
  amd64 `rc=0` + sa sonde (`rc=0`) ; build arm64 24.04 `rc=0` ;
  `connections-syntax-check.sh` (0 handler en forme inline) ;
  `delegate-scope-check.sh` (« les deux moitiés passent ») ;
  `node tools/tests/run.mjs` (240/240) ; `po/` propre.
- [x] K7.6 Constaté sur l'appareil, **hors de ce chantier**, consigné sans être
  corrigé : le widget Événements de l'accueil **coupe les titres au bord de l'écran,
  sans élision** (« Journée dans les locaux pour tous les… », « FACTURATION - mettre
  vos temps… », et le « 1 Jour entier » du 1er janvier ; capture `devshot-0.png`,
  zoom `dev-0-evenements-zoom.png`). À ouvrir comme son propre chantier.
## K8 — les effets restent non vus (30 décembre)

> **Fermé en partie le 31 décembre** : un vrai serveur Kodi a été fourni, les
> sauts et la plupart des touches sont mesurés, il reste le cadre suivi des yeux
> et le direct. Voir §K9 et le design §11. Le texte ci-dessous reste pour la
> trace de ce qui était su ce soir-là.

- [ ] K8.1 **Le mainteneur n'a pas de Kodi disponible actuellement** (réponse du
  30 décembre). Les trois effets demandés ne sont donc vus **nulle part** : `<` et
  `>` qui déplacent le curseur dans l'interface de Kodi, `<<` et `>>` qui sautent
  quelques secondes, et le résumé qui viendrait d'une vraie bibliothèque. Ce que
  l'écran du téléphone a validé, c'est ce qui ne dépend pas de la lecture : la
  géométrie (maison et « Retour » côte à côte, ordre des six touches), la connexion
  à son serveur (`JSONRPC.Ping` qui répond, volume 99 lu), et le suivi après une
  touche (§K7.3), lui mesuré contre le faux serveur.
- [ ] K8.2 Deux routes pour fermer ça plus tard, par ordre de ce qu'elles prouvent :
  **(a)** un **vrai Kodi** dans un conteneur sur le poste (paquets des archives
  Ubuntu, `Xvfb`, une vidéo d'exemple), joignable depuis le téléphone par
  `adb reverse` — c'est la seule qui prouve les effets réels, et le refus de Kodi sur
  un média sans saut possible ; **(b)** le **faux serveur** du lot lancé sur le poste
  et `adb reverse`, avec le téléphone — il ne prouve rien de Kodi, il prouve la
  **chaîne de la page sur un écran réel** : l'encadré qui se remplit après un
  démarrage lancé au pavé, le message d'erreur de Kodi affiché tel quel, aucune
  requête en trop au journal.
- [x] K8.3 Ce qui est acquis sans serveur, et ne sera pas à refaire : les règles de
  description (`node tools/tests/run.mjs`, 13 cas), `connections-syntax-check.sh`,
  `delegate-scope-check.sh` dans les deux images, la sonde de compilation dans les
  deux images, quatre builds.

## K9 — le vrai serveur Kodi (31 décembre)

Le mainteneur a fourni un Kodi de test (Kodi 21.3, HTTP sur le poste, Basic
obligatoire) et autorisé d'y démarrer/arrêter la lecture et d'y envoyer les
`Input.*`, sans suppression de films, volume bas seulement. Mesures complètes au
design §11 ; `docs/KNOWN_ISSUES.md` §2.45 à §2.47.

- [x] K9.1 **La page se branche sur un Kodi réel avec utilisateur et mot de passe** :
  réglages remplis au clavier dans le container, `Connection successful`, puis
  « Connected, nothing playing » sur la page. Le mot de passe est relu après un
  redémarrage du container et la connexion se refait (`reel-12` : la carte porte
  `172.17.0.1:8888`).
- [x] K9.2 **L'encadré se remplit des données réelles d'une bibliothèque** : titre,
  « 2019 · Comédie, Drame », résumé de 447 caractères (`reel-15`, `reel-21`). La liste
  longue de `Player.GetItem` est acceptée mot pour mot, `channel` compris.
- [x] K9.3 **Les sauts demandés font ce qui était demandé** : `>>` +30 s, `<<` −30 s
  mesurés à la position du lecteur (les durées sont celles de Kodi, la page nomme
  l'étape). `bigforward`/`bigbackward` : ±10 minutes.
- [x] K9.4 **`<` et `>` : ce qu'ils font vraiment** — rien dans une liste verticale,
  rien pendant un film, **la ligne du launcher qui se déplace à l'accueil** (« Films »
  → « Titres », et retour). C'est le modèle de Kodi (§2.46) ; à dire au mainteneur
  plutôt qu'à « corriger » dans la page.
- [x] K9.5 **Touche maison et touche stop vues à l'oeuvre** : fenêtre changée (conteneur
  vidé, `ListItem.Label` « Films »), et `Player.GetActivePlayers` à `[]`.
- [x] K9.6 **Muet et volume vus** à volume 5 (consigne respectée), rétabli à 100.
- [x] K9.7 **Le refus de saut est écrit, et il reste** : `-32100` mesuré ; la phrase
  « Kodi refused this jump » est encore lisible 1 s, 5 s et 10 s après l'appui
  (`reel-22`, `reel-23`, `reel-24`). Correction faite au passage : le suivi après une
  touche ne s'arme plus que si Kodi a accepté la commande (avant, il effaçait le refus
  en 1,5 s, `reel-16`).
- [x] K9.8 **Un film qui ne démarre pas ne fait pas mentir la page** : sur six films
  échantillonnés, un (`Kingdom of Heaven`) répond `Player.Open` = `OK` et n'avance
  jamais ; la page, qui lit la liste des lecteurs, dit « Nothing is playing » (§2.47).
  Signalé au mainteneur, nom du film à l'appui, sans changement de code.
- [x] K9.9 **Le direct (TV/IPTV) est préparé** : `channel` demandé (nom publié par le
  serveur lui-même dans `List.Fields.All`) et posé en tête de la ligne de détail par
  `KodiItem.describe` ; deux cas de plus sous Node (un direct, un film répondant
  `channel: ""`). Ce qui reste non vu est écrit au design §11.4 et au point 43 du
  filet `docs/KNOWN_ISSUES.md`.
- [ ] K9.10 **Ce que ce serveur ne pouvait pas prouver** : le cadre de sélection suivi
  des yeux (le Kodi est sans écran, `VideoFullScreen` répond `false` même en lecture),
  et tout le direct. Un Kodi avec backend TV reste à trouver — chez le mainteneur en
  priorité.
