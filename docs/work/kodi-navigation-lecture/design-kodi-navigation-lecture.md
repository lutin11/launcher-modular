# Design — navigation et contenu lu de la page Kodi

**Fonctionnalité** : `kodi-navigation-lecture` · Spécifications :
`specifications-kodi-navigation-lecture.md` · **Aucune ligne de code changée** à
l'écriture de ce document.

Périmètre : `qml/pages/Kodi.qml` (vue contrôles) et un nouveau module pur
`qml/pages/kodi/KodiItem.js`. Rien d'autre : ni les réglages de la page, ni
`kodi/TvGrid.qml`, ni l'accueil.

## 1. Ce qui est vérifié, et comment le revérifier

Les noms d'API ne sont pas devinés. La wiki `kodi.wiki` renvoie 403 (détection de
bot), les faits viennent **des sources de Kodi**, relues le 30 décembre 2026 :

| Fait | Source | Comment revérifier |
|---|---|---|
| `Input.Left`, `Input.Right`, `Input.Up`, `Input.Down`, `Input.Select`, `Input.Back`, `Input.Home`, `Input.ExecuteAction` sont des méthodes | `xbmc/interfaces/json-rpc/schema/methods.json` (branche `Omega`) | relancer le script de relecture décrit en §8 |
| `Player.Seek` prend `playerid` (**obligatoire**) et `value`, et `value` accepte `{"step": …}` avec l'enum exactement `smallforward`, `smallbackward`, `bigforward`, `bigbackward` | même `methods.json` ; et le chemin est lu dans `xbmc/interfaces/json-rpc/PlayerOperations.cpp`, où chaque valeur appelle `playercontrol(smallskipforward)` etc. | idem |
| Le même `PlayerOperations.cpp` renvoie `FailedToExecute` quand `CanSeek()` est faux (direct, webradio) : **le refus vient de Kodi avec un message** | `PlayerOperations.cpp` (Omega) | idem |
| Les quatre noms de saut existent aussi avant Omega : présents dans `PlayerOperations.cpp` des branches `Leia`, `Matrix`, `Nexus` | mêmes fichiers, trois branches | idem |
| `Player.GetItem` prend `properties` de type `List.Fields.All`, dont l'enum contient `title`, `artist`, `album`, `year`, `genre`, `plot`, `plotoutline`, `tagline`, `season`, `episode`, `showtitle`, `file` | `schema/types.json` (`List.Fields.All`) | idem |
| **`summary` n'est pas** un champ d'item (il n'existe que pour les add-ons, `Addon.Fields`) | `schema/types.json` | idem |
| L'icône `go-home` existe sur les deux images maintenues : `/usr/share/icons/Humanity/actions/{16,22,24,48}/go-home.svg` dans `lm-demo` (24.04) et `lm-demo-2004` (20.04) | `find` dans les deux containers, 30 décembre | `docker exec lm-demo find /usr/share/icons -name 'go-home*'` |
| Le paquet installe `qml/` entier, donc un nouveau `.js` à côté de `KodiConfig.js` est embarqué sans rien ajouter à `CMakeLists.txt` ; l'extraction gettext prend `qml/*.qml` **et** `qml/*.js` | `CMakeLists.txt` (`install(DIRECTORY qml …)`, `file(GLOB_RECURSE I18N_SRC_FILES …)`) | lire ces deux lignes |
| Les noms d'icônes du QML sont **contrôlés** par `packaging/desktop/collect-icons.py`, qui imprime « icons not found in the build themes: … ». Mesuré le 30 décembre sur cette machine : 26 noms manquants (dont `back`, `event`, `reload`…), **`go-home` n'en est pas** | le script lui-même | `python3 packaging/desktop/collect-icons.py --qml qml --dest /tmp/…` |

Conséquence directe : **`<` et `>` sont `Input.Left` et `Input.Right`** (les deux
méthodes existent, la page ne les appelait pas), **`<<`/`>>` sont `Player.Seek`
avec `step`** `smallbackward` / `smallforward`, et la description se construit
avec `plot` (et `plotoutline`, `tagline` en repli), pas avec `summary`.

## 2. Le pavé de navigation

### 2.1 État actuel

Le pavé est un `Grid { columns: 3 }` dont le `Repeater` reçoit un tableau de
9 entrées `{ label, method, icon, empty }` : Haut au centre du haut, puis
`Back · OK · Home`, puis Bas. **Il n'y a aucune touche gauche/droite** — c'est le
cœur de la demande.

### 2.2 Cible (layout livré)

Réponse du mainteneur le 30 décembre, « dans ce cas, créer une ligne avec le bouton
Home (logo) et Back » : le pavé garde les quatre directions et `OK`, Home et Back
ont leur propre ligne sous le pavé.

```
   —     [  ^  ]   —          ← pavé, 3 colonnes
[  <  ]  [OK]    [  >  ]
   —     [  v  ]   —
[Accueil][      Back      ]    ← ligne système, 2 touches
```

- Trois rangées, **un seul delegate** : `qml/pages/kodi/RemoteKey.qml` (nouveau
  fichier, 30 décembre). Le pavé, la ligne système et la ligne de lecture étaient
  trois copies du même Rectangle/Icon/Label/MouseArea/FocusFrame ; `Kodi.qml` en
  comptait déjà un quatrième pour le bouton muet. Extraire la touche était la
  seule façon de ne pas écrire quatre fois les règles clavier et accessibilité.
  Le composant reçoit ce qu'il ne peut pas voir lui-même : `handler` (la page,
  car un fichier .qml a son propre contexte et `kodi` n'y est pas visible) et
  `textColor`. `Kodi.qml` a déjà `import "kodi"`, donc aucun import à ajouter.
- Le `Grid` reste à `columns: 3` et `width: Math.min(units.gu(24), parent.width)` ;
  la ligne système reprend `navPad.width` et se partage en deux, pour que les
  touches forment un bloc avec le pavé. `cellWidth` est exposé en `readonly
  property` par le pavé pour que les neufs cellules partagent exactement la même
  largeur. Hauteur de touche inchangée : `gu(6)`.
- `<`, `>`, `<<`, `>>` sont rendus par le `Label` existant (caractères, pas des
  icônes) : c'est ce que demande le mainteneur, et un caractère se lit à toutes
  les densités. `font.pixelSize` augmenté pour ces touches (`units.pixelSize(3)`
  environ) parce qu'un `<` seul est petit.
- **Noms accessibles** : le delegate prend un champ `name` ajouté au modèle, et
  `Accessible.name` vaut `name` s'il est rempli, sinon `label`, sinon `method`.
  Les symboles ne sont pas traduits (ce sont des glyphes), les noms le sont :
  `i18n.tr("Left")`, `i18n.tr("Right")`, `i18n.tr("Home")`, `i18n.tr("Back")`,
  `i18n.tr("Rewind")`, `i18n.tr("Fast forward")`. Le `Icon` d'accueil porte
  `name: "go-home"` et le même nom accessible.
- Clavier : `Keys.onReturnPressed` / `onSpacePressed` du delegate existent ;
  on ajoute `Keys.onLeftPressed` / `onRightPressed` **sur ces deux cellules
  seulement** pour que la flèche du clavier envoie `Input.Left`/`Input.Right` sans
  tourner les pages du lanceur (`event.accepted = true`), comme le fait déjà le
  slider de volume.

### 2.3 Q1 — le sort de Back (répondu par le mainteneur)

| Option | Dessus | Dessous |
|---|---|---|
| **A — Back garde une touche** (coin haut gauche du pavé) | rien n'est perdu, la demande est respectée pour `<`/`>`/Accueil ; la place libre est déjà là | le pavé a une touche « en trop » en haut à gauche |
| B — Back remonte dans la barre du haut | pavé propre | la barre du haut a déjà une action nommée « Back » qui **quitte la vue contrôles** : deux « retour » différents côte à côte, confusion certaine ; il faudrait renommer l'existant, donc toucher le contrat `headerActions` |
| C — Back disparaît | strictement la demande littérale | plus aucun moyen de sortir d'un écran Kodi depuis le lanceur : **régression fonctionnelle**, non recommandée |

**Réponse reçue le 30 décembre : aucune des trois, une ligne pour Home et Back.**
C'est plus simple que (A) et cela garde la fonction : les deux touches qui font
sortir (l'une d'un écran Kodi, l'autre de la vue contrôles de Kodi) sont ensemble,
et le pavé redevient une croix. `Input.Back` et `Input.Home` sont donc dans le
modèle de la ligne système, pas dans celui du pavé.

## 3. Le saut `<<` / `>>`

- `Player.Seek` **exige `playerid`** : la page connaît le lecteur actif depuis
  `refreshStatus()` (appel `Player.GetActivePlayers`) mais ne le gardait pas.
  Nouveau `property int activePlayerId: -1`, écrit à chaque `refreshStatus()`
  (et remis à `-1` quand aucun lecteur n'est actif).
- `function seek(step)` : si `activePlayerId < 0`, **aucune requête** et ligne
  d'état `i18n.tr("Nothing is playing")` ; sinon
  `send("Player.Seek", { playerid: activePlayerId, value: { step: step } })`.
- Le refus de Kodi (direct, webradio) remonte par le chemin d'erreur déjà écrit
  dans `send()` : le message de Kodi s'affiche, `statusIsError` est vrai. C'est
  le comportement voulu (§2.2 des spécifications) : la page ne fait pas semblant.
- **Le lecteur a pu apparaître après le branchement** : `activePlayerId` daté
  donne une erreur « playerid inconnu ». Choix assumé : ne pas rattraper
  automatiquement (la page ne sonde pas, decision existante) ; l'utilisateur a
  « Recharger » dans la barre du haut. Si le mainteneur trouve ça gênant en
  usage, un appel `Player.GetActivePlayers` au tap de `<<`/`>>` est la correction
  (une requête de plus par appui), à décider alors.
- Les six touches sont dans la ligne de lecture, à l'ordre écrit par le mainteneur
  (§2.2 des spécifications) : piste précédente, saut arrière, stop, lecture/pause,
  saut avant, piste suivante. Largeur `(parent.width - 5 * spacing) / 6`.
- **Icônes, pas glyphes** ici, contrairement au premier choix, noté le 30 décembre au
  matin : l'ordre demandé est écrit avec des formes (« carré », « triangle », les
  barres), et les six formes existent dans le thème de la session. Mesuré le
  30 décembre dans le container de développement (fichiers installés du thème) :
  `media-skip-backward`, `media-seek-backward`, `media-playback-stop`,
  `media-playback-start`, `media-seek-forward`, `media-skip-forward`, `go-home`,
  `go-up`, `go-down` sont tous présents dans suru (le thème installé) ou Humanity
  dont il hérite. Les noms accessibles « Rewind » et « Fast forward » portent le
  sens du saut, les quatre autres reprennent leur rôle.

## 4. L'encadré « ce qui est lu »

### 4.1 Les données

`refreshStatus()` appelle `Player.GetItem` avec `["title","artist","showtitle"]`.
La liste passe à `["title","artist","album","year","genre","showtitle","season",
"episode","plot","plotoutline","tagline"]` — tous dans l'enum `List.Fields.All`
(§1). Une seule requête de plus ? **Non : même requête, plus de propriétés.**

Risque mesuré côté doc, pas côté serveur : un Kodi **ancien** qui refuserait l'un
de ces noms répondrait `Invalid params` et la page perdrait le titre affiché.
Repli prévu, le plus simple qui marche : si la réponse est une erreur **et** que
la liste longue était utilisée, une seconde requête avec la liste courte
(`title`, `artist`, `showtitle`) est tentée, et l'encadré se contente alors de ce
qu'elle donne. C'est la seule complexité ajoutée, elle est là pour ne pas casser
les instances existantes.

### 4.2 La décision, dans un module pur

`qml/pages/kodi/KodiItem.js`, `.pragma library`, exportant `describe(item)` :

```
describe(item) -> { title: "", detail: [], description: "" }
```

- `title` : `item.title` sinon `item.label` (règle déjà dans la page).
- `detail` : les éléments présents, dans l'ordre — `artist`, `album`,
  `showtitle` + `S##E##` (season/episode), `year`, `genre` ; une liste vide si
  rien de tout ça n'est là. Un season/episode présent **sans** showtitle est
  quand même rendu (`S02E05`).
- `description` : `plot`, sinon `plotoutline`, sinon `tagline`, sinon `""`.
- La page n'a plus qu'une règle d'affichage : si `description` est vide **et**
  `detail` est vide → la phrase de repli ; sinon titre + détail + description.
- Aucune mise en forme, aucune traduction dans le module : il ne retourne que du
  texte brut et des listes, ce qui le rend testable sous Node.

Pourquoi un module : `tools/tests/run.mjs` teste la logique pure du QML chargé à
l'exécution (c'est la convention du projet, et c'est ce qui a attrapé les défauts
de la page « Aujourd'hui »). Une décision de mise en page dans le QML ne serait
testée que sur un écran.

### 4.3 Le rendu

À la place du `Label` unique de fin de colonne (celui qui affichait `nowPlaying`,
seul visible quand le texte n'était pas vide) : un `Rectangle` bordé, **toujours
visible quand les contrôles le sont**, dans la `Column` qui défile, donc sous la
barre de volume :

- même apparence que les touches : fond `#1A1A1A`, bordure `#33FFFFFF`, rayon
  `gu(0.6)` ;
- trois blocs empilés : titre (gras, 2 lignes max), détail (`#AEA79F`,
  `wordWrap`), description (`wordWrap`, `maximumLineCount` raisonnable) ;
- repli : `i18n.tr("No information available about this content.")` ;
- rien ne joue sur la hauteur des touches : l'encadré est **dans** le `Flickable`,
  donc un résumé long défile avec le reste au lieu de écraser le pavé. Le
  `contentHeight` de la `Flickable` suit déjà `controls.height`.

La ligne d'état du haut garde son contenu (« Playing: … ») : elle dit l'état de la
connexion, l'encadré dit ce qui est lu.

## 5. Traduction

Toute chaîne visible passe par `i18n.tr`. Nouvelles chaînes (anglais source) :
`Left`, `Right`, `Home`, `Back`, `Rewind`, `Fast forward`,
`No information available about this content.`, `Nothing is playing`. La seule
chaîne proche déjà présente est `Connected, nothing playing`, qui dit deux choses
(connexion **et** lecture) et ne peut pas servir à refuser un saut sans connexion :
la chaîne courte est donc assumée comme distincte. `po/` n'est **jamais** modifié à
la main, c'est Weblate. Les glyphes ne sont pas des chaînes.

## 6. Ce qu'on ne fait pas

- Pas de barre de progression cliquable (`Player.Seek` avec `percentage`) : le
  mainteneur a demandé des sauts, pas une seekbar. À demander séparément.
- Pas de `bigbackward`/`bigforward` exposés : deux touches de saut suffisent ;
  appuyer deux fois fait un grand saut.
- Pas de souscription aux notifications JSON-RPC (WebSocket) pour suivre la
  lecture : la page reste en requêtes HTTP au tap, comme aujourd'hui.
- Pas de logique déplacée en C++ : la page est QML, `NetworkHelper` transporte.

## 7. Cinq constats faits en écrivant

Cinq choses vues pendant l'écriture, qui ne changent pas le plan mais qui
doivent être écrites :

1. **Le thème de la session contient bien `go-home`.** Mesure dans `lm-demo` : la
   table des thèmes installés donne `suru` (celui de la session Ubuntu Touch), qui
   contient `go-home` et hérite de `Humanity` (quatre tailles de
   `go-home.svg`), puis `hicolor`. Le nom n'est donc pas seulement présent sur le
   disque, il est dans la chaîne de résolution du thème. (`go-up`, déjà utilisé par
   cette page, est dans le même cas.)
2. **Le contrôle des noms d'icônes du dépôt ne voit pas les icônes portées par un
   modèle.** `packaging/desktop/collect-icons.py` cherche les littéraux de
   `Icon { name: "…" }` ; ici l'`Icon` du delegate lit `modelData.icon`, donc
   `go-home`, `go-up`, `go-down` et les `media-*` de cette page ne sont ni
   collectés ni signalés — mesuré le 30 décembre : la liste des 26 noms manquants
   est **identique avant et après** l'ajout de `go-home`, ce qui prouve que le nom
   n'est pas regardé. Constat consigné, pas corrigé : corriger serait toucher un
   outil de packaging qui n'a pas de rapport avec cette demande, et le paquet
   desktop n'est pas la cible visée par la demande. **À signaler au mainteneur.**
3. **« Stop » changeait de place dans la ligne de lecture — le mainteneur a tranché.**
   Le premier ordre livré mettait les deux sauts de part et d'autre de lecture-pause,
   ce qui poussait stop en fin de ligne. Réponse du 30 décembre : « l'ordre des boutons
   sera le suivant: |< |<< carré (stop) triangle (lecture) >>| >| », donc stop au
   centre-gauche, lecture/pause au centre-droit, les sauts entre les deux et les
   changements de piste aux extrémités. C'est l'ordre livré (§2.2).
4. **Un appui pendant une requête en cours est ignoré sans un mot.** `send()`
   refuse d'émettre tant que `busy` est vrai — comportement existant, conservé.
   Pour `>>` en particulier, l'usage naturel est d'appuyer plusieurs fois : sur un
   lien lent, des appuis peuvent perdre. Ce n'est pas aggravé par ce lot (les six
   touches existantes le font déjà) et ce n'est pas corrigé ici : le corriger
   voudrait dire mettre une file de requêtes, ce que personne n'a demandé.
5. **Un nom lu cru dans un delegate ne voit pas l'item d'à-côté, et la géométrie
   s'effondre en silence.** La ligne Home/Back écrivait `(systemRow.width - spacing) / 2`
   dans son delegate : le mainteneur a vu deux touches superposées. Mesure dans les deux
   images (`tools/debug/delegate-scope-check.sh`) : la liaison imprime une seule fois
   « ReferenceError: spacing is not defined » et rend 0, le `Row` pose alors les deux
   delegates au même `x`. Les deux fichiers de la page passaient la compilation, la sonde
   compilation ne disait rien. Le correctif est un qualifiant (`systemRow.spacing`), la
   règle est écrite dans `AGENTS.md` et `docs/KNOWN_ISSUES.md` §2.43, et la sonde refuse
   désormais la forme crue dans tout `qml/`.

## 8. Validation, par niveau

Ce que chaque outil prouve, et ce qu'il ne prouve pas :

| Niveau | Outil | Prouve |
|---|---|---|
| logique pure | `node tools/tests/run.mjs` (nouveau `tools/tests/kodiitem.test.mjs`) | `describe` sur film / épisode / chanson / item muet / item sans titre / valeurs manquantes ou à zéro |
| syntaxe des gestionnaires | `sh tools/debug/connections-syntax-check.sh` | aucun `function onX()` Qt 5.15 dans l'arbre |
| compilation avec les imports résolus | `sh tools/debug/qml-compile-check.sh` (arbre de build, `QML_PROBE_IMAGE` par cible) | les fichiers du lot compilent sous Qt 5.15 **et** Qt 5.12 |
| build | `clickable build` 24.04 et 20.04, amd64 et arm64 | le paquet se construit sur les deux cibles |
| écrans | `clickable_debut_tool_kit` + `driver/scenario.py` dans `lm-demo` | le pavé à quatre touches, l'icône d'accueil, l'encadré avec résumé, l'encadré vide, la ligne de lecture à six touches |
| appareil | téléphone | rien de ce lot n'y a été vu tant que l'appareil est déconnecté |

Un Kodi **réel** manque pour prouver les effets (`Input.Left` qui déplace le
curseur, `Player.Seek` qui saute, le résumé qui vient de la bibliothèque). Sans
serveur Kodi dans le container, la validation d'écran ne peut montrer que **l'état
affiché** (rien n'est lu, encadré vide) et le rendu de l'encadré avec une réponse
simulée. C'est écrit ici pour que le rapport final ne laisse pas croire à une
validation de bout en bout. Le mainteneur, qui a Kodi chez lui, est seul à pouvoir
valider les effets.

## 9. Relancer la vérification d'API

Les sources de Kodi sont relues par un script de conversation (pas un outil du
dépôt, il n'y a rien à maintenir ici) : il télécharge `methods.json`, `types.json`
et `PlayerOperations.cpp` dans `xbmc/interfaces/json-rpc/` d'une branche Kodi, et
imprime l'enum de `Player.Seek`, la liste des `Input.*`, l'enum `List.Fields.All`
filtrée sur les noms utilisés ici. À refaire avant de toucher à ces noms, ou pour
une autre branche Kodi.

## 10. Le faux serveur Kodi du démo, et ce qu'il ne prouve pas

Aucun Kodi réel n'est joignable depuis cette machine (mesuré : aucune réponse sur les
adresses essayées). Les écrans ont donc été pris contre un serveur écrit pour
l'occasion (`/tmp/opencode/kodifake/server.py`, lancé dans `lm-demo` sur
`127.0.0.1:8090`, une page Kodi du profil pointée dessus) :

- il répond les six méthodes que la page appelle (`JSONRPC.Ping`,
  `Application.GetProperties`, `Player.GetActivePlayers`, `Player.GetItem`,
  `Player.Seek`, et les `Input.*` par un résultat vide) ;
- son **journal** enregistre chaque requête reçue, méthode et paramètres : c'est
  l'épreuve de ce que la page envoie, et elle est lue, pas déduite ;
- un fichier de mode change sa réponse sans le redémarrer : `rich` (un épisode avec
  résumé, année, genre), `bare` (un titre seul), `none` (aucun lecteur actif),
  `richfail` (la liste longue refusée, la liste courte répond, comme un Kodi ancien).

Ce qu'il ne prouve **pas** : que Kodi bouge le curseur sur `Input.Left`, que
`Player.Seek` avance vraiment de la durée que Kodi choisit, qu'un film du catalogue
réponde un `plot`. Ces trois-là sont l'affaire d'un vrai Kodi, c'est-à-dire du
mainteneur. Le faux serveur est **threadé** : mono-thread en HTTP/1.1, la page restait
« Connecting… » parce que Qt garde ses connexions ouvertes et que le serveur ne
revenait pas à `accept()` — mesure du 30 décembre, journal d'avancement. 
