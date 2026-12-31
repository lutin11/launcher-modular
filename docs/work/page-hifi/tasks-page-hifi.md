# Tâches — page Télécommande Hi-Fi

**Fonctionnalité** : `page-hifi` · Spécifications :
`specifications-page-hifi.md` · Design : `design-page-hifi.md` · Journal :
`avancement-page-hifi.md`.

Les tâches sont dans l'ordre d'exécution. Les questions Q1–Q4 ont leurs réponses
(specifications §5) ; ce qui retarde le code, c'est **l'autorisation de la sonde
d'écriture (T0)**, parce que Q2 comme Q4 obligent à écrire sur les appareils.

## 0. Décisions du mainteneur (reçues le 30 décembre 2026)

- [x] Q1 — **page seule** : pas de widget d'accueil dans ce lot.
- [x] Q2 — préréglages : **essayer** le déblocage de la navigation (design §1.3),
      avec remise à l'état lu à chaque pas.
- [x] Q3 — **au moins deux** appareils durablement.
- [x] Q4 — rafraîchissement **pendant que la page est à l'écran** (design §4.1).
- [x] Autorisation écrite pour T3 : **donnée le 30 décembre 2026** (« ok, pour les
      … mn », « 15mn »). La sonde a été exécutée sur les deux appareils et a rendu
      chaque état lu avant (voir `avancement-page-hifi.md`).

## 1. Preuve avant code

- [x] T1. **Fait** : 20 réponses réellement reçues des deux appareils rangées dans
      `tools/tests/fixtures/hifi/`, avec un `README.md` qui dit d'où vient chaque
      fichier (scalaires des deux modèles, liste de sources des deux modèles,
      `FS_NODE_DOES_NOT_EXIST`, `FS_NODE_BLOCKED`, page de fin de liste, 403 et
      500 de transport). Le `README.md` dit aussi explicitement ce qui **manque** :
      aucune fixture ne porte `FS_OUT_OF_RANGE`, et aucune ne vient d'un transport
      mort (la sonde sortait avant).
- [x] T2. **Fait, écrit avant `FsApi.js`** : `tools/tests/hififsapi.test.mjs`
      (harnais existant `node tools/tests/run.mjs`) — construction de chaque URL
      (`GET/`, `SET/`, `LIST_GET/`, `LIST_GET_NEXT/`, clé initiale `4294967295`),
      échappement des valeurs, analyse des corps (`FS_OK` scalaire `u8`/`u32`/
      `c8_array`, les cinq statuts d'erreur, absence de `value`), pagination
      jusqu'à `listend` sans doublon ni item perdu, curseur de volume borné par
      `volumeSteps`, refus d'un `200` dont le corps n'est pas `FS_OK` (et d'un
      `200` sans `<status>`).
- [x] T3. `toolKit/hifi/hifi-control-check.sh` **écrite et exécutée** sur les deux
      appareils (30 décembre 2026). Elle prend `<ip> <pin>` et trois garde-fous
      (`--allow-sources`, `--allow-power`, `--allow-nav`) : sans eux elle ne fait
      que lire, ce qui la rend utilisable sans bruit. Elle masque le PIN dans son
      journal, rend la valeur lue avant chaque écriture, et sort `exit 1` sans
      vérification possible. Résultat commande par commande : design §1.2.
      **Ce qui manque encore pour qu'elle soit au niveau des autres sondes du
      dépôt** : montrer qu'elle sait échouer. Les sondes de `tools/debug/` sont
      livrées avec la preuve qu'elles refusent une copie faussée ; ici, seule la
      voie « radio qui ne répond pas » a été observée (la sonde sort alors en
      refusant de conclure). Tâche T3bis ouverte ci-dessous.
- [x] T3bis. **Fait le 30 décembre 2026, la sonde sait échouer.** Quatre copies
      locales qui répondent du faux ont été servies sur `127.0.0.1` (une
      `http.server` Python imitant la grammaire fsapi, hors dépôt, dans
      `/tmp/opencode/`) :
      - **copie fidèle** (toute écriture déplace la relecture) : 4 vérifications,
        **0 FAIL**, `exit 0` — le harnais lui-même est bon, sans ce contrôle un
        « tout FAIL » ne prouverait rien ;
      - `SET/mode` qui répond `FS_OK` **sans que la relecture bouge** :
        « au moins une source change » en **FAIL**, `exit 1` ;
      - `SET/mute` idem (mutant du garde-fou muet) : « `SET mute=1` est lu 1 » en
        **FAIL**, `exit 1` ;
      - radio qui répond **403** à tout (le comportement mesuré d'un mauvais code) :
        la sonde refuse de conclure, « lecture de l'état de départ — ÉCHEC », `exit 1` ;
      - `/device` en **404** : « endpoint fsapi ABSENT — rien à sonder », `exit 1`.
      Contrôle ajouté au passage sur le secret : les cinq journaux produits ne
      contiennent **aucune** ligne `pin=<code>` (le seul `1234` qui y apparaît est
      celui du `radioId` inventé par la copie).
- [x] T4. Consigné dans `design-page-hifi.md` §1.2 : `SET/volume`, `SET/mute`,
      `SET/mode` **prouvés** (avec une source qui refuse chez le TechniSat),
      `SET/power` **prouvé sur le Majority** (2 s pour s'éteindre, 3 s pour
      s'allumer), non tenté sur le TechniSat à ce jour-là.
- [x] T4bis. **Expérience menée à son terme : le blocage n'est pas levable.** Les
      six tentatives et leurs statuts sont dans `design-page-hifi.md` §1.3, y
      compris l'écriture directe de `selectPreset` (refusée, station inchangée) et
      celle de `nav.caps` (nœud en lecture seule). **Les préréglages sortent du
      lot** ; rien n'a été laissé modifié sur les appareils.
- [x] T4ter. **Répondu par le dépôt lui-même, sans vérification à inventer** : une
      page sait qu'elle est la page affichée avec `running: <id>.visible`, la
      convention de `qml/pages/Clock.qml:53-57`,
      `qml/pages/TvHeadend.qml:568-572`, `qml/pages/TvGuide.qml:816-820` et
      `qml/pages/clock/Settings.qml:86`. Elle est **prouvée par journal sur
      l'appareil** depuis le 29 décembre 2026
      (`docs/work/refacto-qualite/tasks-refacto-qualite.md:512-533` : `demarre` à
      l'arrivée, `arrete` au départ, appareil `72acb974`). L'identité
      `launchermodular.currentPageItem === page`, un temps envisagée, reposait sur
      une hypothèse que ce journal défait ; elle est écartée (design §4.1). Le
      minuteur de cette page reprend `triggeredOnStart: true`.

## 2. Modèle pur (sans écran)

- [x] T5. **Fait** : `qml/pages/hifi/HiFiConfig.js` (`.pragma library`) — modèle
      `{id, name, host, password}`, `newId` qui ne heurte aucun identifiant déjà
      pris, `fromConfig` tolérant (une entrée sans nom, sans hôte ou carrément
      `null` ne casse pas la liste), `toConfig`, `byId`, `displayName`.
      **Deux écarts assumés avec la tâche telle qu'elle était écrite** :
      `radioId` et `label` ne sont **pas** dans le modèle persisté. Le `radioId`
      se relit à chaque ouverture (c'est une information de l'appareil, pas un
      réglage : le garder ferait croire qu'il survit à un changement d'appareil),
      et un libellé de source vient de `LIST Mode`, donc `displayName` retombe
      sur le nom saisi par l'utilisateur, puis sur « Radio ».
- [x] T6. **Fait** : `tools/tests/hificonfig.test.mjs` (le nom prévu à la tâche
      portait un doublon de préfixe) — aller-retour de configuration, entrée sans
      nom, entrée sans hôte, entrée `null`, liste vide, `newId` sans collision.
- [x] T7. **Fait** : `qml/pages/hifi/FsApi.js` — la grammaire entière
      (`deviceUrl`, `readUrl`, `writeUrl`, `listUrl` avec la clé initiale
      `4294967295` et, pour la page suivante, **la clé du dernier reçu** ;
      `parse`, `clampStep`, `isHost`), sortie `{ ok, value, status, items,
      listEnd }`. Vérifié par T2, et par rien d'autre avant l'écran.
      La validation d'adresse vit **ici** et non dans `HiFiConfig.js` : un
      `.pragma library` n'importe pas un autre `.js`, donc page, réglages et
      modèle appellent tous `FsApi.isHost`, seul endroit qui connaisse la
      grammaire.

## 3. Page et réglages

- [x] T8. **Fait** : `qml/pages/HiFi.qml` — liste des appareils (rien n'est
      interrogé avant le choix d'un appareil, `openInstance()` ouvre la vue
      commandes), vue commandes, ligne d'état, bouton Rafraîchir dans
      `headerActions`, en-tête partagé — patron `qml/pages/Kodi.qml`.
      **Ce qui reste ouvert** : le fichier n'a pas été compilé (T18). Les
      imports, `Theme.palette.normal.negative` et les noms d'icônes utilisés
      sont supposés, pas vérifiés.
- [x] T9. **Fait** : `qml/pages/hifi/InstanceList.qml` — une rangée par appareil
      avec son nom, son adresse et une phrase d'état (`stateOf`, calculée par la
      page, jamais inventée) ; un appareil injoignable reste visible et le dit,
      avec l'heure de la dernière connaissance. Crayon (`system-settings-symbolic`)
      pour les réglages, corbeille (`delete`) pour retirer, `FocusFrame` et
      `activeFocusOnTab` pour le clavier.
- [x] T10. **Fait** : un seul envoi en vol, `tag` distinct par requête
      (`hifi-<compteur>`), un `gapMs` entre deux écritures, et les demandes de
      volume **coalescées** : `pendingStep`/`pendingDelta` sont écrasés côté QML,
      la valeur visée au moment du départ est seule écrite — donc toujours depuis
      la **valeur relue**. La file est vidée (avec le suivi de commande et les
      deux minuteurs) quand on quitte la vue.
      **Écart assumé** : pas de helper JS de coalescence ; trois propriétés et
      deux garde-fous dans la page, un module séparé aurait été du décor.
- [x] T11. **Fait** : marche/arrêt, volume (curseur borné par les
      `volumeSteps` **relus** de l'appareil + touches − / +), muet, source
      (liste construite à partir de `LIST Mode`, libellés de l'appareil,
      non sélectionnables marqués comme tels), station et détail affichés.
- [x] T12. **Fait** : demande en cours (`pendingLabel` sur la ligne d'état),
      appareil injoignable avec l'heure de la dernière connaissance, code refusé
      avec un accès direct aux réglages, nœud inconnu de l'appareil **masqué**
      (une commande absente ne dessine pas une ligne d'erreur).
      Un `200` dont le corps ne porte aucun `<status>` compte comme un échec, pas
      comme un succès : c'est ce que répondent ces firmwares à une requête
      malformée, et le compter bon laisserait un proxy jouer la radio.
- [ ] ~~T11bis. Préréglages~~ — **retiré par l'expérience T4bis** : les
      préréglages ne peuvent pas être lus sur ces firmwares (design §1.3). La page
      ne doit ouvrir **aucun** état d'erreur à leur sujet, et n'en mentionne
      nulle part.
- [x] T12bis. **Fait** : minuteur unique (`pollMs` 5 s), **armé en fin de cycle
      précédent** (jamais deux chaînes en parallèle), une chaîne = six scalaires
      (`power`, `mode`, `volume`, `mute`, station, détail) relus sur le seul
      appareil affiché, repli après deux échecs (`failureMax`) avec l'heure de la
      dernière connaissance. `pollAllowed = visible && showControls && base.length
      > 0 && !codeRefused && failures < failureMax` : la page voisine du pager,
      `visible` à faux, **ne sonde pas** ; quitter la vue ou détruire la page
      arrête tout (les minuteurs s'arrêtent avec `running`, la file est vidée).
- [x] T13. **Fait** : `qml/pages/hifi/Settings.qml` — liste des appareils, nom
      obligatoire, adresse validée par `FsApi.isHost`, code par `SecureStore`
      (bouton **Save refusé** si `keyReady()` est faux alors que le champ n'est
      pas vide : rien ne tombe en clair dans le fichier de configuration), bouton
      **Tester** en deux requêtes qui distingue *rien ne répond* / *répond mais
      n'est pas cette API* / *code refusé* / *firmware lu*.
- [x] T14. **Fait, avec deux écarts assumés** : entrée `HiFi.qml` ajoutée au
      catalogue de `qml/PagesSetup.qml`, plus `qml/pages/hifi/assets/icon.svg` et
      `page.png` (96×96, rendu par `rsvg-convert` depuis le SVG), que
      `Pagemanagement.qml` attend. **Pas d'entrée dans `PageRequirements.js`** :
      la table répond « quels modules QML extérieurs à `plugins/` cette page
      importe-t-elle », et elle n'en importe aucun — un appareil manquant est un
      réglage à faire, pas une capacité absente. **Pas de `tutorialTargets`** :
      la visite guidée saute les étapes sans cible, la page garde donc les
      générales ; y mettre le crayon d'une rangée demanderait un appareil configuré
      pour que la cible existe.
- [x] T15. **Fait** : aucun texte visible hors `i18n.tr` dans les trois fichiers
    neufs (contrôle `grep` sur `text: "…"`, `title:`, `subtitle:`,
    `placeholderText:`) ; les trois littéraux restants sont `-`, `+` et l'exemple
    d'adresse `192.168.1.32`, chacun avec un `Accessible.name` traduit pour les
    touches. Aucune couleur dans une chaîne traduisible.

## 4. Tests et vérification

- [x] T16. **Fait** : `node tools/tests/run.mjs` → **275/275** (dont les 35
      vérifications de T2 et T6).
- [x] T17. **Fait** : `sh tools/debug/connections-syntax-check.sh` → « 0 handler
      en forme inline ». Il lit l'arborescence de travail, sans Docker.
- [ ] T18. **Non fait — demande une autorisation** : `clickable build` puis
      `tools/debug/qml-compile-check.sh` sur `ubuntu-touch-24.04-1.x` **et** sur la
      cible 20.04 (arbre de build du même framework que l'image de sonde). C'est
      le seul dispositif qui voie un import refusé, donc rien ici ne peut dire
      que la page charge.
- [x] T19. **Fait** : `sh tools/debug/doc-line-check.sh` → 714 références, toutes
      désignent une ligne existante ; `python3 tools/debug/doc-line-drift.py
      --apply` lancé avec le code (26 citations repositionnées dans les documents
      du dépôt par un ajout de cinq lignes dans `qml/PagesSetup.qml`), puis une
      deuxième passe qui demande **0** déplacement.
- [ ] T20. **Non fait — demande une autorisation** (Docker et le réseau local) :
      desktop contre **les deux radios réelles**.
- [ ] T21. **Non fait** : `docs/UI_VALIDATION.md` suppose des captures, donc le
      desktop de T20. Le rapport de ce jour recopie la checklist avec la raison
      de chaque ligne non cochée, comme l'exige §8.7.
- [ ] T22. **Non fait** : appareil réel.

## 5. Documentation

- [x] T23. **Fait** : `docs/ARCHITECTURE.md` §6.2 porte la ligne `HiFi` +
      `hifi/` (contrat, `FsApi.js` comme frontière du protocole, rafraîchissement
      propre à la page et sa divergence assumée avec Kodi, préréglages hors lot),
      §6.3 cite `FsApi.js` et `HiFiConfig.js` parmi les bibliothèques pures
      testées, §2 nomme la page parmi les appelants de `NetworkHelper` et de
      `SecureStore`. `docs/SETTINGS_UI.md` enregistre la page parmi les réglages
      écrits d'emblée avec le cadre partagé.
- [x] T24. **Fait** : la page de réglages porte l'aide — ce qu'est le code, où il
      vient (sans inventer de chemin de menu : les deux radios ont été sondées
      avec un code déjà réglé, les écrans qui le posent n'ont jamais été ouverts
      d'ici), ce qu'une radio **jamais codée** répond (la même chose qu'un mauvais
      code, mesuré §1.1, donc « laisse le champ vide et teste »), et une ligne
      « About this page » qui ouvre une carte disant ce que la page envoie,
      qu'elle relit l'appareil pendant qu'elle est à l'écran, et que le code est
      chiffré avant d'être enregistré et envoyé à cette seule adresse.
- [x] T25. **Fait** : rien de nouveau sur le protocole n'est apparu en codant qui
      ne soit pas déjà consigné §1. Une décision de code mérite la mention ici :
      un HTTP `200` **sans aucun `<status>`** est traité comme un échec (mesure
      §1.1 : c'est la forme d'une erreur HTML de ces firmwares), alors que la page
      aurait pu le lire comme un succès.
- [x] T26. **Fait** : `git status` ne montre **aucun** `.po` modifié ; tout le
      texte visible passe par `i18n.tr` (contrôle T15).

## 6. Retour de l'appareil (31 décembre), tâches nées de l'usage

- [x] T27. **Fait, à revérifier sur l'appareil.** La capture envoyée par le
      mainteneur montre le bouton « Annuler » **par-dessus** les lignes
      « Bluetooth » et « CD », et non sous la liste. Ce n'est donc pas l'ordre des
      enfants du `Dialog` : le `Flickable` de la liste n'était pas rogné
      (`clip` non demandé) et peignait ses lignes au-delà de sa boîte, par-dessus
      le bouton que la colonne du `Dialog` avait placé juste en dessous.
      Correctif : la modale n'a plus qu'**un** enfant, un `Item` de hauteur bornée
      (`Math.min(gu(26), hifi.height - gu(20))`) où la liste est ancrée au-dessus
      du bouton et `clip: true`, donc ne peut plus déborder sur lui.
      **Pourquoi ce n'est pas mesuré ici** : l'image ne peint pas un `Button`
      Lomiri (`UCLomiriShape::updatePaintNode` segfault, consigné `AGENTS.md`), la
      sonde de mise en page est donc impossible hors appareil — vérifié en
      tentant : le premier rendu d'un `Button` sous `xvfb-run` rend `w=80 h=32`
      puis le processus meurt avant la mesure.
- [x] T28. **Fait, à revérifier sur l'appareil.** Rendu instantané du volume :
      `setVolumePercent` et `nudgeVolume` écrivent maintenant la valeur visée dans
      `hifi.volume` au moment du geste, au lieu d'attendre l'écriture puis sa
      relecture (400 ms de fusion + deux allers-retours). Et `volumeHeld`
      (`dragging`, ou une intention pas encore écrite) empêche un cycle de lecture
      de ramener le curseur sous le doigt — le défaut inverse existait : un cycle
      à 5 s pouvait tirer la valeur pendant la glissade.
      **Coût assumé** : si l'appareil refuse l'écriture, le nombre affiché un
      instant n'était pas le sien ; il se corrige à la relecture suivante, au plus
      tard après `pollMs`. C'est le prix d'un rendu sans attente, écrit ici plutôt
      que laissé implicite.
- [x] T29. **Fait** : `toolKit/hifi/hifi-nodes-check.sh`, sonde **en lecture seule**
      de l'inventaire des nœuds (mémoires, image), documentée
      `toolKit/docs/DEBUG_README.md` §6.1decies. Montrer capable d'échouer, mesuré le 31
      décembre sur la fausse radio fsapi : copie fidèle **exit 0** avec les noms
      extraits, `wrong-pin` **exit 1** (un `403` n'est pas « il n'y a rien »),
      `no-device` **exit 1** ; extraction validée en plus sur les octets réels de
      `list-validmodes-majority.xml` ; journal sans `pin=<code>` (0 occurrence).
- [ ] T30. **Brouillon du 31 décembre, complété plus bas le même jour** : la
      question du clavier et de l'image ne se décidait pas en écrivant du QML.
- [x] T30bis. **Fait, et le brouillon ci-dessus est périmé sur un point
      important** : `LIST_GET_NEXT` ne parcourt **pas** un conteneur (mesuré sur les
      deux postes, code accepté : `FS_NODE_DOES_NOT_EXIST` sur `netRemote.play`,
      `.nav`, `.display`, `.sys.caps`). L'idée d'« énumérer l'arbre » est donc
      morte. Remplacée par le mode `--play` de la sonde : des noms candidats, un
      GET chacun, réponse de l'appareil, origine marquée `connu` (lu dans
      `/web/common-1.0.3.js`) ou `inconnu` (hypothèse de la même famille).
      Contrôles mesurés sur la fausse radio : **exit 0** avec les statuts rendus,
      **exit 1** sur code refusé, journal sans `pin=<code>`.
- [x] T30ter. **Fait** : lecture du JavaScript que l'appareil sert
      (`/web/index.html` → `common-1.0.3.js`, 99 302 octets). Deux réponses
      consignées dans `design-page-hifi.md` §1.3 : **aucune image** de ce qui joue
      n'existe sur ces firmes (zéro occurrence de `graphic`, `slide`, `cover`,
      `artwork`, `<img`, `.png`, `.jpg`, et aucun nœud `netRemote.play.*` — la page
      du fabricant n'affiche pas la lecture), et **la séquence réelle des mémoires**
      : armer `nav.state=1`, lister `nav.presets`, choisir par
      `nav.action.selectPreset` en base 0, avec `nav.caps & 0x2` pour « ce mode a des
      mémoires ». **Cela invalide une conclusion d'hier** : `selectPreset` a été
      écrit sans que `nav.state` soit armé, son `FS_NODE_BLOCKED` ne prouve pas que
      la voie est fermée.
- [x] T31. **Fait sur le Majority le 31 décembre : l'armement débloque la liste.** `toolKit/hifi/hifi-control-check.sh --arm-nav` :
      relit et rend `nav.state`, `nav.caps` (avec `& 0x2` décodé) et l'état
      d'alimentation ; liste `nav.presets` **avant** ; écrit `nav.state=1` ; reliste
      **après**, en rendant le statut, **les noms de champs vus** et les libellés ;
      rend `nav.state` à la valeur lue avant et le vérifie. Elle ne choisit **aucune**
      mémoire, donc ne change pas ce que la radio joue. Refus mesurés : radio éteinte →
      **exit 2** sans écrire ; `nav.state` illisible → **exit 1** sans écrire. Issues
      mesurées sur la fausse radio : copie `armable` **exit 0** avec les noms rendus et
      `nav.state` relu à 0 après, copie `faithful` (bloquée quoi qu'on écrive) **exit 1**,
      copie `wrong-pin` **exit 1 avant toute écriture** (`toolKit/docs/DEBUG_README.md` §6.1decies).
      Sur le poste réel, la sortie dit `avant : FS_NODE_BLOCKED` → `SET nav.state=1 : FS_OK,
      relu = 1` → `après : FS_OK`, **champs vus : `name` `type` `url`**, puis `nav.state`
      rendu à 0 et relu à 0. Ce que rendait le « libellés : » vide n'était pas un défaut
      de la sonde : **ces firmwares nomment le champ `name`, pas `label`**, et c'est
      exactement pourquoi elle imprime les noms de champs avant les valeurs — une sonde
      qui n'aurait cherché que `label` aurait conclu « liste vide », qui est une
      invention. Mesure complète et conséquence pour la page : `design §1.3bis`.
- [x] T33. **Fait sur le TechniSat le 31 décembre : même comportement.** Relancer la même commande
      sur le TechniSat (`caps` 7, donc mémorisations annoncées et réinscriptibles) :
      une écriture de `nav.state`, rendue juste après. Sortie sur le poste réel : `nav.state`
      lu **0**, `caps` **7**, `avant : FS_NODE_BLOCKED`, `SET nav.state=1 : FS_OK, relu = 1`,
      `après : FS_OK` avec `champs vus : name type url`, `nav.state` **relu 0 après**. L'armement
      n'est donc pas une particularité d'un firmware, et la feuille n'est plus « écrite pour
      deux, prouvée sur un ». Ce que ce poste a donné de plus : **10 de ses 12 items étaient
      vides** (ni nom, ni type, ni URL) — des emplacements libres — et les deux nommés portaient
      **le même nom** sous deux URL distinctes. D'où `presets()` qui écarte les vides et la
      touche qui affiche « numéro · nom » (`design §1.3bis`).
- [x] T34. **Fait sur le Majority le 31 décembre : la touche joue bien la mémoire.** Le
      mainteneur a donné le but (« le but du clavier numérique, est de jouer une
      mémorisation »), écrit la sonde, et l'a lancée sur l'appareil. Prouver la
      sélection : `SET netRemote.nav.action.selectPreset <clé>` (base 0, la clé que la
      liste a rendue) et vérifier que la radio joue bien la mémorisation nommée. C'est
      la dernière écriture inexplorée du chantier et la seule qui **change ce que
      l'appareil diffuse** ; la page l'écrit déjà (`chooseMemory`), sa valeur vient de
      l'appareil. Sortie sur le poste réel (Majority, mode 4, la radio jouait « FRANCE INTER ») :
      `mémoire demandée (touche) 2, soit la clé 1` → `mémorisation visée : EURADIO+` →
      `SET selectPreset=1 : FS_OK` → `la radio annonce après (2 s) : EURADIO+`. **La clé de la
      liste est donc bien la valeur à écrire, et le nom que la table portait est bien celui que
      la radio annonce ensuite** : la voie n'est plus une déduction du code du fabricant. Le
      nom est arrivé en **une seule relecture, 2 s après** le `SET` (la sonde attendait
      jusque-là), ce qui est plus vite que le suivi de la page : son cycle de relecture
      habituel suffit, aucun délai particulier n'est à ajouter.
      Ce que le poste réel n'a **pas** encore tranché, parce que seul un humain devant la radio
      le peut : que la touche 2 du **panneau** de l'appareil soit la mémoire que la sonde a
      appelée « touche 2 » (la sonde n'a rien pressé sur le poste), et que l'oreille reconnaisse
      EURADIO+ et pas une autre. Le `nav.state` d'avant a été rendu et relu à 0.
      La commande est `sh toolKit/hifi/hifi-control-check.sh <ip> <code> --select-preset <touche>`, où
      `<touche>` est **le numéro que l'utilisateur voit sur la radio** (la clé écrite est
      déduite, base 0, comme le fait la page du fabricant). Elle ne lance pas le test à
      l'aveugle : elle relit ce que la radio annonce, **relit la table pour nommer ce qu'elle
      va écrire**, et refuse si la mémoire est absente de la table ou si **elle joue déjà** —
      une sélection qui ne change rien ne prouve rien. **Cinq issues** sont mesurées sur la
      fausse radio : poste `armable` **exit 0** (`la radio annonce après (2 s) : FIP`, puis
      `nav.state` rendu à 0 et relu à 0) ; même touche rejouée **exit 2 sans écrire** ; radio
      endormie **exit 2 sans écrire** (ni `selectPreset` ni `nav.state` dans son journal) ; poste
      `faithful` à liste bloquée **exit 2 sans écrire** (0 occurrence de
      `SET/netRemote.nav.action.selectPreset` dans son journal) ; mauvais code **exit 1 sans
      aucun `SET`**. Ce qu'elle **ne prouve pas** : que le nom annoncé après le `SET` soit celui
      de la mémorisation pressée — elle constate que la radio annonce **autre chose**, l'oreille
      seule dit si c'est la bonne station (`toolKit/docs/DEBUG_README.md`). Le 31 décembre la mesure avait déjà fermé ce qui tenait en lecture seule :
      les deux postes sont à `nav.state = 0`, `nav.caps & 0x2` est levé des deux côtés (`7`
      et `3`), et `nav.presetId` **n'existe pas** sur aucun des deux — la sélection passe donc
      par `nav.action.selectPreset` en base 0 (`design-page-hifi.md` §1.3bis).
- [x] T35. **Fait le 31 décembre : la feuille des mémorisations est un pavé de télécommande,
      3 × 4, posé dans le panneau sous la ligne Sources.** Sur la demande du mainteneur
      (« reprendre le layout d'une télécommande, clavier de 3 \* 4 », puis le soir même :
      « je ne souhaite pas que Mermorise s'affiche dans une modale, il faudrait afficher sous
      la ligne sources ») : `1 2 3` / `4 5 6` / `7 8 9`, puis la dernière ligne `Muet` `10`
      `Marche/arrêt`, la commande que le panneau avait perdue faute de place y reprend sa
      place. Le numéro **est** la position de l'appareil : la touche N porte la clé N-1, ce
      que la sonde a mesuré dans les deux sens sur le Majority. Une position sans nom rendu
      reste une touche et reste éteinte, comme la mémoire vide d'une radio. Ce qui est
      vérifié ici, et comment : `FsApi.padTable` est une fonction pure testée par le harnais
      Node (`node tools/tests/run.mjs`, **285/285**, quatre contrôles nouveaux : positions
      fixes malgré un ordre de réponse mélangé, deux mémoires du même nom qui restent deux
      touches, ce qui déborde des dix touches rendu part et non renuméroté, rien de rendu
      égale dix touches éteintes). La mise en page est vérifiée par la lecture seule, par
      l'absence de second `id: memoryPad` (la copie laissée par la greffe en ligne en avait
      laissé un, et un `id` doublon est une erreur de compilation) et par la sonde de
      compilation ; **le rendu écran ne peut pas être prouvé en image** (un `Button` Lomiri
      segfaulte sans contexte GL, `docs/KNOWN_ISSUES.md`), donc les hauteurs en `gu` et la
      place prise sous la ligne Sources restent **à valider sur le téléphone**. Deux faits
      mesurés ont guidé le dessin plutôt que d'être subis : le libellé d'un `Button` Lomiri
      est d'une seule ligne (`elide: Text.ElideRight` dans le thème de l'image), donc le
      numéro est sur la touche et le nom dessous ; et les icônes `audio-volume-muted` et
      `system-shutdown` existent dans le thème réellement servi (`suru`, vérifié dans
      l'image 24.04), ce qui autorise les deux logos sans ajouter d'asset à la page.
 - [ ] T35bis. **Né du téléphone le 31 décembre, corrigé le soir même : la page ne se
      chargeait plus, une propriété inventée.** Le `Dialog` de la feuille portait
      `onClosed:`, signal du QtQuick.Controls 2 ; celui de l'application est un `PopupBase`
      (racine `OrientationHelper`, à états, sans signal de fermeture) et le téléphone a répondu
      « Cannot assign to non-existent property "onClosed" » — **toute la page**, pas un détail
      de rendu. `qmllint` était à 0 erreur : cette faute ne se voit qu'avec les imports de
      l'application résolus. La sonde du dépôt la prend (`sh tools/debug/qml-compile-check.sh
      pages/HiFi.qml`, relancée sur l'arbre fautif, même refus au même endroit), et l'étape
      est écrite dans `docs/UI_VALIDATION.md` §8. Le déménagement hors modale a supprimé
      cette écriture avec la modale ; la leçon reste consignée dans le commentaire du
      `Dialog` des sources, avec la commande qui l'attrape.
 - [x] T35ter. **Fait le 31 décembre : l'armement garde sa limite une fois hors modale.**
      `nav.state` est armé par la touche qui ouvre le pavé et rendu à la valeur lue avant
      quand elle la referme. Comme un pavé en ligne peut rester ouvert pendant que l'on quitte
      la page, ce qu'une modale ne laissait pas faire, `padAllowed` (`visible && showControls`,
      la règle déjà éprouvée du rafraîchissement) rend aussi la valeur dès que la page sort de
      l'écran, et `resetTransport` ferme le pavé **sans écrire** : rendre un armement à un
      appareil qu'on ne regarde plus serait une écriture de trop. La marche sur les pages de
      la table s'arrête pareil — une réponse en vol ne remplit plus des touches fermées.
- [ ] T36. **Tenté sur le TechniSat le 31 décembre : la sélection y est acceptée, et ce
      test-là ne conclut pas.** `--select-preset 1` (donc la clé 0) : armement `FS_OK`, liste
      `FS_OK`, `SET selectPreset=0 : FS_OK`, `nav.state` rendu à 0 — et le nom annoncé reste
      « Radio Paradise The Globe » sur les 16 lectures d'avant comme d'après. Le journal ne
      permet pas de trancher entre « pas jouée » et « jouée, et le flux annonce son propre
      nom », parce que **les deux seules mémorisations nommées de ce poste portent la même
      URL** : aucune touche ne peut y produire un nom observable ment différent. Avenir :
      l'oreille près de l'enceinte, ou un poste dont les mémorisations pointent sur des flux
      différents (`design-page-hifi.md` §1.3bis).
- [x] T32. **Fait le 31 décembre, après coup.** La valeur d'un `GET` est imbriquée
      (`<value><c8_array>FRANCE INTER   </c8_array></value>`) et la sonde lisait le
      texte directement sous `<value>` : elle rendait `valeur=` **vide sur des nœuds
      qui répondaient**, ce qui ressemble à une sonde muette. Corrigé, bourrage
      retiré, et un `(vide)` explicite quand l'appareil répond vraiment vide — le
      TechniSat le fait sur `play.info.name`. Le même examen a trouvé un second
      défaut, plus grave : sans `<value>` dans la réponse, le `sed` non déclenché
      rendait le texte du **statut** comme valeur, et la sonde annonçait « la
      navigation est armée » à un poste qui n'avait pas répondu (`nav.state`
      inconnu de la fausse radio). Les deux se sont vus parce que la sonde est
      lancée : une valeur ne se lit que s'il y a un `<value>`. Contrôle redonné sur
      la fausse radio rapprochée des postes réels (texte bourré, `nav.state=0`,
      `nav.caps=3`) : **exit 0** avec les valeurs rendues et les bits décodés,
      **exit 1** sur code refusé, journal sans `pin=<code>`. L'application n'avait
      pas ce défaut : `FsApi.js` lit `<value><type>…` et `trimDeviceText` ôte le
      bourrage, tous deux prouvés par fixtures (`get-text-padded.xml`,
      `tools/tests/hififsapi.test.mjs:135-140`).

- [x] T37. **Fait le 31 décembre (soir) : cinq retours d'usage sur le téléphone.** Le détail
      des demandes et leur table sont dans `specifications-page-hifi.md` §6 ; ici ce que chacun
      a coûté, et ce qui le prouve.
      1. **La ligne d'état est l'état de la liaison.** « Connecting… » était écrit au départ du
         premier `GET /device` et **rien ne le remplaçait jamais sur un succès** : seules les
         branches d'erreur écrivaient une phrase. `noteSuccess()` — le seul endroit où la page
         sait qu'une lecture a réussi — écrit « Connected », `sayUnreachable()` écrit
         « Disconnected ». Le mot réutilisé est celui de la page Kodi, donc sa traduction
         existe déjà ; « Disconnected » est une chaîne nouvelle, à remonter par Weblate.
      2. **La ligne Switch on/off + Mute est ôtée** (le pavé en porte les deux touches). Le
         contrôle utile ici n'est pas l'écran mais le grep : les deux commandes restent
         atteignables par `pressPad`, et aucune écriture nouvelle n'est apparue. Le `nudgeVolume`
         que plus personne n'appelle a suivi ses touches, avec le compteur `pendingDelta` dont
         il était le seul à se servir (`volumeHeld` et `flushVolume` simplifiés d'autant) —
         garder une machine morte pour trois lignes de QML est le genre de dette que ce chantier
         a déjà payée ailleurs.
      3. **La barre de volume reprend celle de Kodi** : pastille d'icône (le muet, contour
         d'alerte quand le son est coupé), curseur, nombre. Largeur refaite d'autant (trois
         éléments, deux écarts, l'arithmétique de `qml/pages/Kodi.qml`). Le verrouillage du
         balayage de page pendant la glissade est conservé, c'est lui qui empêchait de tourner
         les pages en réglant le son (BUGS n°17).
      4. **Le pavé est permanent** et la touche « Memories » a disparu. Trois conséquences, pas
         une : l'armement de `nav.state` est cadré par `padArmWanted` (la fenêtre du
         rafraîchissement **et** source à mémorisations, un `nav.caps` jamais nommé ne refusant
         rien — la règle du mainteneur sur un doute est de laisser actif) ; la table est relue
         quand la source change (`onSourceKeyChanged`) ; et la marche porte l'empreinte de la
         source (`padWalkSource`) pour qu'une réponse en vol ne peigne pas les touches d'une
         autre source. Une position non nommée reste éteinte, ce qui **donne gratuitement** le
         gris demandé sur les sources sans mémorisation : elles ne nomment rien.
      5. **La touche Marche/arrêt est verte quand l'appareil est éteint, rouge quand il est en
         marche** (jetons `Theme.palette.normal.positive` / `.negative`, vérifiés dans le thème
         réellement servi le 31 décembre : `Themes/Ambiance/1.3/AmbianceNormal.qml` définit
         `positive: LomiriColors.green`). La marche/arrêt reste la seule touche offerte même
         quand l'appareil ne répond pas — une radio en veille répond aux commandes, c'est la
         raison de la ligne ôtée, elle est conservée sur la touche.
      Vérifié : `qmllint` 0 erreur, `node tools/tests/run.mjs` **285/285** (le modèle pur n'a
      pas bougé), `sh tools/debug/qml-compile-check.sh pages/HiFi.qml` dans l'image 24.04
      (résultat consigné au journal — c'est la sonde qui avait pris la faute `onClosed`), grep
      muet sur `memoriesOpen` / `toggleMemories` / `memoryButton` / `nudgeVolume` /
      `pendingDelta`. **Non vérifié : le rendu écran**, comme tout le reste de cette page
      (un `Button` Lomiri meurt sans contexte GL).
- [ ] T38. **Barre de lecture (point 6) : la mesure est faite à moitié, et elle a déjà
      réfuté le dessin demandé.** Consigné en détail à `design-page-hifi.md` §1.3ter.
      - [x] Le code de la page lu là où il est (fichier de configuration du téléphone,
            `SecureStore`), sans jamais l'afficher ni l'écrire dans un journal.
      - [x] Nœuds du lecteur inventoriés sur les deux postes : `play.control`, `play.status`,
            `play.caps`, `play.position`, `play.info.duration`, `play.info.{name,text,album,
            artist}`, `play.repeat`, `play.shuffle`. La sonde `--transport` de
            `toolKit/hifi/hifi-nodes-check.sh` porte maintenant **cette** liste : la précédente cherchait
            `play.control.play`, `play.control.next`, qui n'existent nulle part.
      - [x] Table des valeurs écrite noir sur blanc sur le Majority (CD, piste 6 en lecture) :
            **1, 2, 3, 4 acceptées ; 0, 5, 6, 7, 8 refusées, y compris pendant la lecture**.
      - [x] Prouvé que **la progression est impossible sur CD** : aucun nœud ne rend la piste,
            la position ou la durée. La ligne de progression de Kodi n'est pas reprenable ici.
      - [x] « Nothing is playing » retiré de la page (retour du mainteneur du 31 au soir, CD en
            cours) : `play.status` lu au cycle (`FsApi.NODE.playStatus`), `FsApi.isReading`
            vrai sur le seul **2** entendu, libellé `%1 playing` avec le nom que l'appareil
            donne à la source, `Playing` à défaut, rien sinon. Deux contrôles Node de plus,
            287/287 — `specifications` §6.2 et `design` §1.3quater.
      - [ ] **Nommer à l'oreille les valeurs 1, 3 et 4** (2 mène `status` de 2 à 3, les autres
            laissent 2). Le réseau est muet : seul le mainteneur, près du poste, le peut. La
            sonde lente est dans `toolKit/docs/DEBUG_README.md`.
      - [ ] Mesurer la **source CD du TechniSat** (`caps` 2060 contre 13 : ce n'est pas la même
            machine). Demande une autorisation d'écrire sa source, non donnée à ce jour.
      - [x] **Barre réduite écrite** (choix du mainteneur : « 1 barre réduite ») : deux touches
            seulement sous la ligne Sources, `■` = valeur 2 (arrêt) et `▶` = valeur 1 (lecture),
            constantes `FsApi.TRANSPORT_STOP` / `TRANSPORT_PLAY` et nœud `playControl` ; état
            toujours lu par `play.status` (`isReading`), aucune touche de piste, aucune
            progression — `specifications` §6.3, `design` §1.3quinquies.

- [x] T39. **Retours du 31 décembre au soir (4 points hors barre).** Écrits dans
      `qml/pages/HiFi.qml`, `design` §1.3quinquies, `specifications` §6.3 :
      - [x] **Pavé** : chaque touche est un `Rectangle` bordé portant son numéro **et** le nom
            mémorisé ; la `MouseArea` couvre toute la touche (nom compris), clavier et nom
            accessible ; position sans nom et appareil injoignable restent éteints par
            transparence.
      - [x] **Actualisation des mémoires** : `nav.caps` relu à chaque changement de source
            (y compris depuis le poste, via `pollCycle` → `onSourceKeyChanged`) ; une seule
            marche à la fois (`walkEpoch`/`walkBusy`), réponse d'une marche abandonnée ou
            d'une autre source jetée, **Reload** relit caps et table.
      - [x] **Volume** : touche « - » à gauche et « + » à droite du curseur, un pas par appui
            (`nudgeVolume`, `pendingDelta`), lecture de la valeur du poste avant écriture,
            `volumeHeld` inclut le cumul ; remises à zéro par `resetTransport`.
      - [x] **Marche/arrêt** : libellé « On » quand le poste est éteint (l'appui allume), « Off »
            quand il est en marche, « Power » tant que `powerKnown` est faux.
      Vérifié : `node tools/tests/run.mjs` (288/288), `qmllint -I qml qml/pages/HiFi.qml`
      sortie 0, `sh tools/debug/connections-syntax-check.sh` 0 inline, sonde de compilation
      QML et déploiement sur le téléphone consignés au journal (`avancement`).

## 7. Suite naturelle (pas de ce lot)

- [ ] Widget d'accueil « zone salon » (station en cours, volume, marche/arrêt) —
      écarté de ce lot par la réponse à Q1, à reconsidérer si la page est
      réellement utilisée.
- [ ] **Surligner la mémoire qui joue dans la feuille.** Devenu possible par la mesure du
      31 décembre : `play.info.name` reprend le nom de la mémorisation (`design §1.3bis`). Pas
      fait, parce que les deux postes portent des **noms en double** : la comparaison marquerait
      deux lignes, et « la 4 et la 7 jouent » est pire que rien. À trancher par le mainteneur
      (comparer les noms, n'en marquer aucun, ou marquer aussi la position).
- [ ] **Sélection d'une mémoire sur le TechniSat, à l'oreille.** Tentée le 31 décembre
      (`--select-preset 1`, T36) : la clé est **acceptée** (`FS_OK`) mais le nom annoncé ne
      change pas, et ce poste ne peut pas conclure par lui-même — ses deux seules mémorisations
      nommées pointent sur **le même flux**. Ce qui est mesuré sur les deux postes, c'est
      **l'armement** (T33) ; la sélection ne l'est que sur le Majority (T34), où elle a été vue
      dans les deux sens, et rien dans le code ne les distingue — c'est donc un risque faible,
      pas une inconnue.
- [ ] **Ce que le numéro du pavé désigne sur le poste.** La touche porte la position dans la
      liste de l'appareil ; **l'ordre des touches du panneau ou de la télécommande n'a été
      mesuré sur aucun poste**. Un coup d'œil suffit : presser la touche 2 du poste, lire la
      touche marquée 2 du pavé.
- [ ] Minuterie d'arrêt (`sys.sleep`) et égaliseur (`eqPreset`, bass, treble).
- [ ] Arbre complet de navigation de l'appareil (`nav.list`, dossiers de
      podcasts) : les préréglages entrent dans le lot (Q2), pas l'arbre.
- [ ] Troisième appareil d'une autre marque : à condition de le sonder d'abord,
      comme ici.
