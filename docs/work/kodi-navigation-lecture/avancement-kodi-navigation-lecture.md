# Avancement — navigation et contenu lu de la page Kodi

**Fonctionnalité** : `kodi-navigation-lecture`. Journal : décisions du
mainteneur, mesures, impasses. Daté, dans l'ordre.

## 2026-12-30 — la demande arrive, et les faits sont vérifiés avant le code

Le mainteneur demande quatre choses sur la page Kodi (récit complet dans les
spécifications §Introduction, recopié mot pour mot). Deux touches à gauche et à
droite, deux touches de saut, Home en icône à gauche de `<`, et un encadré sous la
barre de volume qui décrit ce qui est lu.

**Lecture du code existant** (`qml/pages/Kodi.qml`, 694 lignes, vue contrôles à
partir de la ligne qui commence le bloc `/* ---- controls ---- */`) :

- le pavé est un `Grid` de 3 colonnes, modèle de 9 entrées `{ label, method, icon,
  empty }` : Haut, `Back · OK · Home`, Bas. **`Input.Left` et `Input.Right` ne
  sont jamais appelés** : la demande du mainteneur décrit un vrai trou, pas un
  goût personnel ;
- la ligne de lecture appelle `Input.ExecuteAction` avec `previous`, `playpause`,
  `stop`, `next` (le `action()` de la page) ;
- `refreshStatus()` lit le lecteur actif (`Player.GetActivePlayers`) **puis
  jette son identifiant** : seule la réponse de `Player.GetItem` est gardée, en
  texte dans `nowPlaying` ;
- un `Label` de fin de colonne affiche `nowPlaying`, et il est **caché quand le
  texte est vide** : c'est l'endroit visé par la quatrième demande ;
- la page ne sonde rien périodiquement (décision consignée dans
  `docs/ARCHITECTURE.md`, ligne « Kodi ») : tout part du tap de l'utilisateur.

**Faits vérifiés dans les sources de Kodi** (la wiki renvoie 403, donc sources
branches `Omega`, `Nexus`, `Matrix`, `Leia` ; détails et façon de revérifier au
§1 et §8 du design) :

1. `Input.Left`, `Input.Right` existent (`schema/methods.json`).
2. `Player.Seek` exige `playerid` et accepte `value.step` dans
   `smallforward / smallbackward / bigforward / bigbackward` — enum lu dans
   `schema/methods.json`, chemin d'exécution lu dans `PlayerOperations.cpp` (qui
   appelle `playercontrol(smallskipforward)` et compagnie). Les quatre noms sont
   présents dans les quatre branches, donc pas une idée récente.
3. `PlayerOperations.cpp` renvoie `FailedToExecute` quand `CanSeek()` est faux :
   **un direct refuse le saut, et c'est Kodi qui le dit**, avec un message. La
   page affiche déjà les messages d'erreur de Kodi : rien à inventer.
4. Les propriétés d'item acceptées par `Player.GetItem` sont l'enum
   `List.Fields.All` : `plot`, `plotoutline`, `tagline`, `showtitle`, `album`,
   `artist`, `year`, `genre`, `season`, `episode`, `title` y sont. **`summary` n'y
   est pas** (champ d'add-on seulement) : la description vient donc de `plot`.
5. L'icône `go-home` est installée dans les **deux** images maintenues
   (`find` dans `lm-demo` et `lm-demo-2004`, `/usr/share/icons/Humanity/actions/`)
   : le nom n'est pas supposé.

**Décision de méthode** : la décision « qu'est-ce qu'une description de ce qui
est lu » va dans un module pur (`qml/pages/kodi/KodiItem.js`) testé sous Node, pas
dans le QML. C'est la convention du dépôt, et c'est ce qui a permis de voir les
défauts de la page « Aujourd'hui » sans téléphone.

## En attente du mainteneur

- **Q1 — Back.** La demande remplace Back par `<`, et `<` est la gauche de la
  navigation quatre directions. Back n'a donc plus de touche, or c'est par là
  qu'on **sort** d'un écran Kodi. Trois issues au §2.3 du design ; recommandation :
  Back garde une touche, en haut à gauche du pavé (la place est libre).
- **Q2 — placement de `<<`/`>>`.** Recommandation : dans la ligne de lecture, qui
  passe de quatre à six touches, parce qu'ils agissent sur la lecture et non sur
  l'écran.
- **Un Kodi réel manque** pour valider les effets (courser à gauche, sauter,
  résumé venant de la bibliothèque). Le container ne peut montrer que l'état
  affiché et l'encadré avec une réponse simulée. Si le mainteneur peut donner une
  adresse Kodi joignable depuis la machine, la validation de bout en bout devient
  possible ; sinon ce lot ne sera vu qu'en container.

## 2026-12-30 (fin d'après-midi) — le code qui ne dépend pas de Q1 est écrit

Écrit, relu par les harnais existants, **pas encore compilé** (le build tourne
après ces lignes) :

- `qml/pages/kodi/KodiItem.js` et ses treize cas dans
  `tools/tests/kodiitem.test.mjs` : **`node tools/tests/run.mjs` → 240/240**
  (227 avant). Un écart avec le design, corrigé dans le design : l'année passe par
  une règle `positive` parce que **Kodi répond `0` pour une année inconnue** et
  qu'un « 0 » sous un titre n'est pas une information.
- la page : `activePlayerId`, `seek(step)`, les deux listes de propriétés de
  `Player.GetItem` avec leur repli, le pavé à quatre colonnes (Accueil en icône,
  `<`, `OK`, `>`), la ligne de lecture à six touches, l'encadré sous la barre de
  volume.
- `sh tools/debug/connections-syntax-check.sh` → 0 handler en forme `function onX()`.
- mesure d'icône : `go-home` est dans **`suru`, le thème de la session**, qui
  hérite de `Humanity` (quatre tailles). Détail et conséquence au §7 du design.

**Un constat qui ne se corrige pas ici** : le contrôle des noms d'icônes du dépôt
(`packaging/desktop/collect-icons.py`) ne lit que les littéraux
`Icon { name: "…" }`. Les icônes portées par un modèle — `go-home`, `go-up`,
`go-down`, les `media-*` de cette page — lui sont invisibles : la liste des 26 noms
manquants est identique avant et après l'ajout de `go-home`. Consigné au §7 du
design, à remonter au mainteneur.

**Ce que la journée a aussi rendu, pour le lot « Aujourd'hui »** : la sonde QML
complète sur l'image 20.04 est passée pendant que ce dossier s'écrivait —
**97 fichiers compilent, 6 hors portée de la sonde, 0 ne compilent pas**, `rc=0`.
Elle jugait l'arbre construit avant ce lot Kodi, donc elle ne dit rien de
`Kodi.qml` ; `Kodi.qml` et les fichiers de la page sont en cours de build 24.04.

## 2026-12-30 (fin de journée) — les écrans, et trois choses qu'ils ont trouvées

Six captures dans `lm-demo` (`clickable_debut_tool_kit`, pilote + `shot.sh`, scène
360×600) : liste des instances, contrôles avec un résumé complet, paragraphe long
défilé, titre seul avec la phrase de repli, « rien n'est lu », et Kodi d'avant-hier
(liste courte). Le profil du container pointe sur un **faux serveur Kodi JSON-RPC**
(aucun Kodi réel joignable ici) : fabrication et limite au §10 du design.

**1. L'encadré faisait 0 px de haut.** Un `Rectangle` n'est pas dimensionné par ses
enfants : avec la `Column` ancrée par `fill`, la boîte était invisible et son texte
se peignait **par-dessus le pavé** (constaté sur la première capture des contrôles).
Corrigé en plaçant la colonne par `x`/`y` et en déduisant la hauteur du contenu —
ancrer `fill` et lire la hauteur de la colonne la ferait dépendre d'elle-même. Rien
dans les logs, rien dans la sonde de compilation : **ces écrans sont le seul moyen
que j'ai eu de le voir**, et c'est ce que `docs/UI_VALIDATION.md` sert à attraper.

**2. Le journal du faux serveur prouve ce que la page envoie** (lecture du fichier,
pas une déduction) : `Player.GetItem` avec les **onze noms** de la liste longue ;
`>>` → `Player.Seek` avec `playerid` 0 et `value.step` `smallforward` ; `<` →
`Input.Left` ; l'icône d'accueil → `Input.Home`. Le repli « vie-version » est mesuré
à l'écran : la liste longue refusée, la page la redemande **une fois** avec les trois
noms courts, et l'encadré garde le titre et la série.

**3. Deux pièges d'environnement, mesurés, qui ne sont pas des défauts de la page :**

- Un serveur HTTP **mono-thread** en HTTP/1.1 ne revient pas à `accept()` tant que
  Qt garde la première connexion ouverte. La page émet `Application.GetProperties` et
  `Player.GetActivePlayers` coup sur coup : le second n'arrivait pas au serveur et la
  page restait « Connecting… ». Le faux serveur est passé en `ThreadingHTTPServer`
  (six requêtes simultanées répondues, vérifié). Ce que cela dit de la page : elle
  sait émettre des requêtes en parallèle, ce que `NetworkHelper` permet.
- **Écrire à la main dans le profil QSettings est un piège.** Ma première graine de
  configuration Kodi, réécrite avec un déséchappement naïf, a corrompu
  `pageConfigsJson` ; comme `Main.qml` attrape l'erreur de `JSON.parse`, **toutes les
  configurations de pages ont disparu d'un coup** — les pages Nextcloud du démo ont
  oublié leurs comptes, sans un seul message. Mesure : la valeur d'origine se relit,
  celle que j'avais écrite échoue à la colonne 258 sur une séquence d'échappement
  Unicode invalide. Rétabli depuis la sauvegarde, regarni avec un outil qui fait le
  déséchappement de Qt en une seule passe de gauche à droite et qui **relit ce qu'il
  écrit avant d'écrire**. Profil vérifié après réparation : les deux pages Nextcloud
  ont exactement leurs valeurs d'avant, `todayShowAgenda=true`, et le journal
  d'alarmes du container est revenu à son contenu du matin.

Reste à passer, dans l'ordre : la sonde QML 24.04 sur `Kodi.qml` (l'arbre jugé est
celui du build 24.04 amd64, `rc=0`), puis rebuild 20.04 et sa sonde — **la sonde 20.04
ne doit pas juger un arbre construit en 24.04** : mesuré, elle échoue alors sur
`NetworkHelper`, « uses incompatible Qt library (5.15.0) », ce qui n'apprend rien sur
le fichier ; puis le build arm64 24.04.

## 2026-12-30 (soir) — les deux réponses du mainteneur, et deux touches peintes l'une sur l'autre

Elles arrivent pendant les vérifications, et la deuxième est un retour de test sur
le premier état livré.

**1. Les réponses (design §2.2, §2.3, spé §2.1/§2.2).** Home et Back quittent le
pavé pour **une ligne à eux** (« créer une ligne avec le bouton Home (logo) et
Back ») — le pavé redevient une croix, quatre directions et `OK`. La ligne de
lecture prend l'ordre écrit (« |< |<< carré (stop) triangle (lecture) >>| >| »),
donc rendu **par icônes** puisque les formes sont nommées : les six noms
(`media-skip-backward`, `media-seek-backward`, `media-playback-stop`,
`media-playback-start`, `media-seek-forward`, `media-skip-forward`) sont mesurés
présents dans suru, le thème installé du container, qui hérite de Humanity.
Trois rangées qui étaient trois copies du même bloc partagent maintenant **un seul
composant**, `qml/pages/kodi/RemoteKey.qml` (règles clavier et `Accessible.name`
écrits une fois au lieu de trois). Le bouton muet garde son rectangle, sa couleur
dépend de l'état muet.

**2. Le retour de test : « les boutons Home et Retour sont supperposés ».** Cause
mesurée, pas devinée : le delegate calculait `(systemRow.width - spacing) / 2`, et
un delegate **ne voit pas les propriétés de l'item où son `Repeater` est posé**.
Les deux images maintenues rendent la même chose (`tools/debug/delegate-scope-check.sh`, écrit pour l'occasion) :
« ReferenceError: spacing is not defined » imprimé **une seule fois**, liaison à
**0**, donc les deux touches posées au même `x = 0`. Le piège n'est pas uniforme —
`width`, `height` et `x` lus crus dans un delegate sont les siens et se résolvent
très bien — donc la ligne `row.width - spacing` avait l'air cohérente. Corrigé par
`systemRow.spacing`, et vérifié là où le défaut s'était montré : **l'application
relancée dans `lm-demo` n'imprime plus aucune ligne de ce genre dans son journal**
(0 occurrence, lecture du fichier) et la capture montre la maison et « Back » côte
à côte, chacun à la moitié de la largeur du pavé.

**3. Ce que cet écran a de particulier dans ce chantier.** Les deux fichiers
passaient la compilation dans les deux images avant comme après : la superposition
n'était ni un défaut de compilation, ni un avertissement, ni rien que les seize
outils de `tools/` sachent voir. La règle est donc écrite là où elle servira
(`AGENTS.md`, `docs/UI_VALIDATION.md` §1, `docs/KNOWN_ISSUES.md` §2.43) et la sonde
la refuse désormais dans tout `qml/` — son contrôle est montré à chaque exécution :
un fichier à refus est refusé, la lecture légitime (un `Grid` qui calcule son
propre `cellWidth` avec son `spacing`) passe. Le dépôt est propre : une seule autre
lecture crue, et elle est légitime.

**4. Les dix touches, prouvées par le journal du faux serveur (pas par moi).**
Extraire la touche en composant séparait le dessin de l'appel : un `handler` oublié
aurait donné une touche muette, sans log. Chaque touche a donc été appuyée dans
`lm-demo` et le journal du serveur compare ce qui est parti avec ce qui devait
partir : `<` → `Input.Left`, maison → `Input.Home`, Back → `Input.Back`, puis dans
l'ordre demandé `Input.ExecuteAction previous`, `Player.Seek smallbackward`,
`stop`, `playpause`, `Player.Seek smallforward`, `next`, et enfin `>` →
`Input.Right`. **Dix appuis, dix requêtes, aucune en trop** — le `playerid` du saut
est celui lu au branchement. Ce que ça ne dit toujours pas : ce que Kodi fait de
ces requêtes (curseur, saut réel), qui reste à valider sur un vrai Kodi.

**5. Le résumé long, et un outil de vérification tombé sur le vrai profil.** Le
résumé du faux serveur est passé à neuf phrases (cas limite demandé en K4.5) :
l'encadré s'agrandit jusqu'au dernier mot sans écrasure, la page défile, les trois
rangées restent accessibles au-dessus (`kodi-longtext3/4/5.png`). Et pour retrouver
l'ordre des pages, `qsettings_variant.py dump page` a échoué sur le profil réel du
conteneur : « unbalanced @Variant( at offset 6178 ». Cause : Qt écrit les octets
imprimables **tels quels**, donc la longueur d'une chaîne de 40 octets (`0x28`) est
un littéral `(` — et le compteur de parenthèses de l'outil fermait les blocs
n'importe où. L'outil ne compte plus : chaque `)` est une fin candidate vérifiée en
décodant. Contrôle écrit le 30 décembre : trois blocs dont une chaîne de 40 octets
pile et un texte contenant `(` et `)` se relisent ; le profil qui refusait rend ses
19 pages et `check` passe sur toutes les clés. Le dépôt de l'application n'a rien à
voir là-dedans : c'est l'outil qui avait tort, le profil avait raison.

**Restait à passer après le correctif de superposition** : rebuild et sonde
**20.04** sur le fichier corrigé, build **arm64** 24.04 — **faits le 30 décembre,
tous verts** : build 20.04 amd64 `rc=0`, sonde 20.04 « OK `pages/Kodi.qml` »,
« OK `pages/kodi/RemoteKey.qml` » (2/2, `rc=0`), build arm64 `rc=0`
(`launchermodular.lut11_2.5.0_arm64.click`), `po/` propre après chaque build.
Le téléphone est déconnecté depuis le début du lot : la superposition, moi, je ne
l'ai vue que parce que le mainteneur l'a vue sur le sien.

Les deux chantiers restent séparés : rien de commité, l'un comme l'autre attendent
leur fin de vérifications.
