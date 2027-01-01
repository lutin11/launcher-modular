# Référence API — UNDOK / Frontier Silicon `fsapi` implémentée par la page Hi-Fi

**Fonctionnalité** : `page-hifi` · **Portée** : le sous-ensemble de l'API HTTP
Frontier Silicon (`fsapi`, appelée « UNDOK » par le mainteneur) que la page
utilise réellement · **Date des mesures** : 30–31 décembre 2026 · **Code de
référence** : `qml/pages/hifi/FsApi.js` (grammaire et valeurs),
`qml/pages/HiFi.qml` (usages), `qml/pages/hifi/Settings.qml` (test de
connexion) · **Mesures et commandes** : `design-page-hifi.md` §1 et §8 ·
**Octets réels** : `tools/tests/fixtures/hifi/`.

Cette page n'est **pas** une spécification officielle du constructeur : aucun
document public ne décrit la grammaire réellement servie par les deux postes.
Tout ce qui suit a été **mesuré** sur un TechniSat DIGITRADIO 143 CD
(`ir-cui-FS2340-0000-0292_V4.6.15.387cda-1A24`) et un Majority Quadriga
(`ir-cui-FS2340-0000-0376_V4.6.10.af681c-1A16`), avec une lecture seule tant
que possible et des écritures autorisées poste par poste. Ce qui reste une
inférence est dit comme tel.

## 1. Découverte et adressage

1. La page part de l'adresse saisie par l'utilisateur (`http://<hôte>/device`).
   L'hôte est validé par `FsApi.isHost` : une adresse IPv4 ou un nom, **rien
   d'autre** — ni chemin, ni requête, ni `userinfo`, ni `http://`, ni IPv6.
2. Le document `/device` rend un XML dont la page lit **seulement**
   `<webfsapi>…</webfsapi>`. Si la balise manque ou n'est pas une URL
   `http://<même hôte>[:port]/<chemin>`, la base retombe sur
   `http://<hôte>/fsapi` (l'endpoint réel des deux postes).
3. Une `webfsapi` qui nomme un **autre hôte**, ou qui parle `https`, est
   ignorée au profit de ce repli : une réponse du réseau ne doit pas envoyer le
   code confidentiel vers une autre machine.
4. Toute URL de commande est construite à partir de cette base et refusée si
   elle n'a pas la forme exacte
   `http://<hôte>[<port>]/<chemin>` (`FsApi.cleanBase`).
5. Aucune session n'est ouverte : le `sid`/`CREATE_SESSION` n'est pas utilisé.
   Le seul paramètre d'authentification est `pin=<code>`, envoyé à chaque
   requête (même vide, pour que l'appareil réponde `403` plutôt qu'une erreur
   `500` sans paramètre).

Aucune découverte réseau n'est implémentée : le SSDP du réseau a répondu vide
lors de la mesure et la configuration se fait par adresse saisie.

## 2. Grammaire des requêtes

Toutes les requêtes sont des **HTTP GET** ; le verbe de l'API est dans le
**chemin**, pas dans la méthode HTTP. Un nœud nu (sans verbe) reçoit `404` sur
ces firmwares.

| Besoin | Forme implémentée | Remarque |
|---|---|---|
| lire un nœud | `<base>/GET/<nœud>?pin=<code>` | `FsApi.readUrl` |
| écrire un nœud | `<base>/SET/<nœud>?pin=<code>&value=<valeur>` | `FsApi.writeUrl` ; la valeur est encodée |
| lire une liste par pages | `<base>/LIST_GET_NEXT/<nœud>/<clé>?pin=<code>&maxItems=<n>` | `FsApi.listUrl` |
| premier lot d'une liste | clé `4294967295` (`0xFFFFFFFF`, `FsApi.LIST_START_KEY`) | |
| lot suivant | clé du **dernier item reçu** (`FsApi.nextKey`) | |
| `maxItems` par défaut | `12` si absent ou invalide dans `FsApi.listUrl` | la page demande `16` pour les sources et les mémoires |

`LIST_GET` (un item précis) figure dans les mesures de `design-page-hifi.md`
§1 mais n'est pas utilisé par la page. Les paramètres `pin` et `value` sont
échappés par `encodeURIComponent`.

## 3. Lecture des réponses et codes

**Un HTTP 200 n'est pas un succès.** Le statut de l'API est dans le corps XML.
La page teste donc le corps, jamais le code HTTP seul.

### Réponse scalaire (`GET` ou `SET`)

`FsApi.parse` rend `{ ok, status, value, type }` :

- `ok` vaut **seulement** `status === "FS_OK"` ; tout autre statut, même
  inconnu, est un échec ;
- `value` est le texte entre les balises de type
  (`<value><u8>33</u8></value>` → `"33"`), ou `null` quand il n'y en a pas
  (écriture acceptée, statut de refus, nœud absent) ;
- `type` (`u8`, `u32`, `c8_array`, …) est conservé pour le diagnostic : la page
  ne s'en sert jamais pour décider ;
- un corps vide, une page HTML d'erreur ou un corps sans `<status>` donnent
  `ok: false` et `status: ""` — jamais un succès.

### Réponse de liste (`LIST_GET_NEXT`)

`FsApi.parseList` rend `{ ok, status, items, end }` :

- `items` = objets `{ key, fields }`, `fields` portant un texte par
  `<field name="…">` ;
- `ok` vaut seulement `FS_OK` ;
- `end` est vrai si le corps porte `<listend/>` **ou** si le statut est
  `FS_LIST_END` ; une page qui rend des items sans `<listend/>` n'est pas
  considérée comme la fin. La page continue tant que `!end` et que la page
  contient des items.

### Statuts et codes de transport observés

| Statut / code | Sens pour la page |
|---|---|
| `FS_OK` | seul succès |
| `FS_NODE_BLOCKED` | le nœud existe mais refuse dans cet état (ex. `nav.presets` avant `nav.state = 1` ; une écriture refusée) : la page dit que l'appareil a refusé, ou affiche « pas de mémoire » selon le nœud |
| `FS_NODE_DOES_NOT_EXIST` | nœud absent de ce firmware : une lecture rend `null` et la page masque la commande, sans ouvrir d'état d'erreur |
| `FS_OUT_OF_RANGE` | nommé par la grammaire, **jamais capturé** sur les postes ; traité comme tout statut non `FS_OK`, donc en échec |
| `FS_LIST_END` | fin de liste demandée au-delà du dernier item ; `parseList` la marque `end: true`, `items: []`, `ok: false` |
| `FS_FAIL` | rendu par un `SET netRemote.play.control` sur une valeur refusée (0, 5–9, 12) ; échec |
| HTTP `401` / `403` | code refusé (`FsApi.isAuthFailure`) : la page distingue « code refusé » de « appareil injoignable » |
| HTTP `500` | requête mal formée (ex. `pin` absent) : l'appareil rend une page HTML ; non parsée, comptée en échec |
| statut de transport `0` | aucun appareil au bout du fil (réponse vide) : « Disconnected » |
| HTTP 200 sans `<status>` | réponse qui n'est pas celle de l'API (proxy, page d'erreur) : comptée en échec |

Après un `GET` réussi, `FsApi.parse` est appelé ; un statut non `FS_OK` donne
`value: null`. Après un `SET`, `writeNode` n'accepte que `FS_OK` et affiche
« The device refused this command. » dans les autres cas.

## 4. Nœuds réellement implémentés

Tous les nœuds sont dans `FsApi.NODE` (sauf mention contraire). Les valeurs
mesurées sont celles des deux postes du mainteneur.

| Nœud | Accès | Usage dans la page | Ce qui a été mesuré |
|---|---|---|---|
| `netRemote.sys.power` | `GET`, `SET 0/1` | marche/arrêt ; lu au cycle ; bouton « On » si éteint, « Off » si allumé, « Power » tant que l'état n'a jamais été lu ; après écriture, relectures différées (`followUp`) | `0`/`1` ; extinction lue en ~2 s et rallumage en ~3 s sur le Majority ; `SET power` non testé sur le TechniSat le 30 décembre |
| `netRemote.sys.mode` | `GET`, `SET <clé>` | source active ; la clé vient de `validModes`, jamais d'une table en dur ; **relecture après écriture** pour afficher ce que l'appareil a réellement pris | les mêmes clés ne désignent pas le même type de source d'un modèle à l'autre ; une source `selectable=1` peut refuser (`Line in` du TechniSat, clé 8, reste sur 7) |
| `netRemote.sys.audio.volume` | `GET`, `SET 0..volumeSteps` | curseur borné par les pas relus ; touches `-`/`+` placées de part et d'autre ; lecture avant écriture pour `-`/`+` ; relecture après écriture | les valeurs 0 à 33 sont acceptées et relues ; le volume peut changer par la télécommande physique entre deux lectures |
| `netRemote.sys.audio.mute` | `GET`, `SET 0/1` | muet/son ; relecture après écriture | aller-retour `FS_OK` et relu correct |
| `netRemote.sys.caps.volumeSteps` | `GET` | borne du curseur et conversion pourcentage ↔ pas ; si illisible, le curseur est masqué | `33` sur les deux postes |
| `netRemote.sys.caps.validModes` | `LIST_GET_NEXT` | table des sources, lue en entier par pages ; champs `id`, `label`, `selectable` ; libellés pris chez l'appareil, espaces retirés | 11 sources sur le Majority, 9 sur le TechniSat ; libellés et clés différents ; `selectable` n'est pas une promesse |
| `netRemote.sys.info.version` | `GET` (réglages seulement) | test de connexion dans `Settings.qml` : une lecture valide le code et affiche le firmware | identifie le firmware (`…V4.6.15…` / `…V4.6.10…`) |
| `netRemote.sys.info.radioId` | `GET` (déclaré seulement) | constante déclarée dans `FsApi.NODE` pour l'identité stable de l'appareil ; **aucun écran ne la lit aujourd'hui** | identifiant stable `c8_array` mesuré sur les deux postes |
| `netRemote.play.info.name` | `GET` | nom de station ou de piste, ligne principale | parfois vide alors que le CD joue (Majority, piste 6) ; bourré à droite sur certains textes |
| `netRemote.play.info.text` | `GET` | deuxième ligne d'information, texte défilant | bourré à droite ; les espaces de bourrage sont retirés (`FsApi.trimDeviceText`) |
| `netRemote.play.status` | `GET` | témoin de lecture : `FsApi.isReading(value)` n'est vrai **que sur `2`** ; la légende « %1 playing » n'apparaît que sur cette valeur | `2` entendu pendant que le TechniSat jouait la radio et le Majority la piste 6 ; `3` observé après un arrêt, **jamais entendu** et jamais nommé « arrêté » |
| `netRemote.play.control` | `SET 1` ou `2` | barre réduite : `■` écrit `2` (arrêt), `▶` écrit `1` (lecture) ; aucune autre valeur envoyée, aucune flèche | voir la table des valeurs ci-dessous |
| `netRemote.nav.caps` | `GET` | bit `0x2` = la source a des mémoires, bit `0x4` = elles seraient réinscriptibles ; relu à chaque changement de source ; **jamais écrit** | `3`, `7` selon le poste/source et `0` sur le CD du Majority ; le bit `0x2` était levé sur les sources radio ; l'écriture de `nav.caps` répond `FS_NODE_DOES_NOT_EXIST` |
| `netRemote.nav.state` | `GET`, `SET 1`, puis remise à la valeur lue avant | arme la navigation pour lire les mémoires ; le `GET` précède l'écriture ; `1` déjà présent n'est pas réécrit ; la valeur d'origine est rendue quand la page cesse de regarder (sauf si elle valait déjà `1`) | `0` sur les deux postes au départ ; `SET 1` → `FS_OK`, relu `1`, et `nav.presets` passe de `FS_NODE_BLOCKED` à `FS_OK` |
| `netRemote.nav.presets` | `LIST_GET_NEXT` après armement | mémoires de la source courante ; champs `name`, `type`, `url` (`url` non affichée) ; positions sans nom écartées ; noms en double conservés avec leurs clés distinctes | 12 items clés `0` à `11` sur une page ; 30 emplacements dont 2 nommés sur le TechniSat, 40 dont 9 nommés sur le Majority ; `<listend/>` présent à la vraie fin |
| `netRemote.nav.action.selectPreset` | `SET <clé>` | jouer une mémoire ; la touche `N` du pavé (1 à 10) écrit la clé `N-1` rendue par l'appareil, jamais un numéro recalculé | `FS_OK` sur le Majority et la radio a annoncé la mémoire nommée par cette clé (dans les deux sens) ; accepté sur le TechniSat mais l'effet n'y a pas été observable (deux mémoires pointant le même flux) |

### Table des valeurs de `netRemote.play.control`

Mesurée sur le Majority avec un CD en lecture (piste 6), une valeur écrite puis
l'état relu :

| Valeur | `SET` | Effet observé |
|---|---|---|
| `1` | `FS_OK` | depuis l'arrêt, ramène à `status=2`, `control=1` (lecture) |
| `2` | `FS_OK` | seule valeur qui change l'état : `status=2` → `status=3`, `control=2` |
| `3`, `4` | `FS_OK` | acceptées, aucun effet mesurable sur l'état relu |
| `0`, `5`, `6`, `7`, `8`, `9`, `12` | `FS_FAIL` | refusées, état inchangé |

La page n'envoie que `1` et `2` (`FsApi.TRANSPORT_PLAY` et
`FsApi.TRANSPORT_STOP`). `play.caps` n'est **pas** interprété (13 sur le CD du
Majority, 2060 sur la FM du TechniSat ; aucun document lu n'en donne les bits)
et ne grise aucune touche.

## 5. Règles de valeur et d'état appliquées par la page

- **Textes** : les champs sont bourrés d'espaces par l'appareil ;
  `FsApi.trimDeviceText` retire les espaces de début et de fin avant affichage
  et avant de juger qu'un nom est vide.
- **Sources** : les libellés et les clés viennent de `validModes` ; aucune
  table de sources n'est écrite dans le code, car la même clé change de sens
  d'un modèle à l'autre. `selectable` est affiché mais jamais cru sur parole :
  la page relit `sys.mode` après toute écriture.
- **Volume** : `FsApi.volumeLimit`, `clampVolume`, `percentFromVolume` et
  `volumeFromPercent` bornent la valeur aux pas annoncés. Le curseur envoie la
  valeur visée arrondie ; les touches `-`/`+` cumulent leur écart puis lisent
  le volume de l'appareil avant d'écrire `lu + écart` borné. Une lecture
  illisible vaut `0` plutôt que de conserver un ancien nombre.
- **Marche/arrêt** : `powerKnown` distingue « état lu » de « jamais lu » ;
  `On`/`Off` ne s'affichent qu'après une lecture réelle.
- **Écritures suivies** : après `SET power`, `SET mode` ou `SET play.control`,
  la page refait quelques lectures différées (au lieu de supposer que la
  commande a pris effet immédiatement) ; un refus ou une absence d'effet
  laisse l'affichage sur ce que l'appareil répond.
- **Mémoires** :
  - `nav.caps` est lu avec les capacités puis **relu à chaque changement de
    source** (y compris déclenché depuis le panneau du poste) : un `caps`
    inconnu laisse les touches actives par prudence, un `caps` lu sans le bit
    `0x2` les grise ;
  - lire la liste se fait armement compris dans une seule marche à la fois
    (`walkEpoch`/`walkBusy`) ; une réponse d'une marche ou d'une source
    périmée est jetée ;
  - la page n'arme `nav.state` que pendant la fenêtre où le pavé est utile et
    rend la valeur d'origine en quittant ; si le poste était déjà armé par
    quelqu'un d'autre, elle ne réécrit ni ne désarme ;
  - le pavé porte les positions de la télécommande (touches 1 à 9, `Muet`,
    10, `Marche/arrêt`) ; une position que l'appareil n'a pas nommée reste une
    touche éteinte ; les mémoires dont la clé dépasse la dixième touche sont
    signalées à part, jamais renumérotées ;
  - les noms en double sont permis : c'est la clé de l'appareil qui distingue
    deux mémoires.
- **Lecture en cours** : la légende n'utilise que `play.status == 2` et répète
  le libellé de source donné par l'appareil ; `play.info.name` vide n'est plus
  interprété comme « rien ne joue ».

## 6. Ce qui n'est pas implémenté (limites mesurées)

- **Pas de session `sid`**, pas de `CREATE_SESSION`, pas de renouvellement.
- **Pas de découverte SSDP/mDNS** ni de configuration réseau de l'appareil :
  aucun nœud `sys.net.*` n'est touché.
- **Pas de progression ni de contrôle de piste** : `play.position` et
  `play.info.duration` restent à `0` pendant la lecture ; `play.info.album`,
  `artist`, `name`/`text` sont vides sur le CD en cours de lecture ; un balayage
  de 198 noms candidats n'a rendu ni numéro de piste, ni position, ni durée.
  Aucune barre de progression n'est dessinée et aucune touche de saut
  (`|<`, `>|`, `|<<`, `>>|`) n'existe : les valeurs correspondantes sont
  refusées par `play.control`.
- **Pas d'interprétation de `play.caps`** : ces bits n'ont pas de sens établi.
- **Pas de pochettes ni d'images** : aucun champ ni nœud image n'a été trouvé
  dans l'application web de l'appareil.
- **Pas de réécriture des mémoires** : le bit `0x4` de `nav.caps` est ignoré
  et la page n'écrit que `selectPreset` pour jouer une mémoire existante.
- **Pas de nœuds de chargement de listes** (`nav.action.loadPresetsList`,
  `loadStationList`, `loadPresetList`) ni `nav.presetId` : ils répondent
  `FS_NODE_DOES_NOT_EXIST` sur les deux firmwares.
- **Pas de contrôle d'égaliseur, de veille `sys.sleep`, d'alarme**, ni de
  `nav.list` : hors du périmètre de la page.
- **Limites de mesure** : le transport n'a été écrit que sur le Majority le
  31 décembre ; la source CD du TechniSat n'a pas été mesurée. La page ne
  contient pourtant aucune restriction par modèle : elle envoie les mêmes
  commandes aux deux postes configurés.
- **`radioId` déclaré mais inutilisé** par l'interface aujourd'hui (seul le
  test de connexion lit `version`).

## 7. Sondes et scripts de découverte

Les sondes du dépôt sont la référence durable ; elles prennent l'adresse et le
code en arguments, **masquent le code** (`pin=<code>` filtré dans le journal)
et refusent de conclure sur une réponse muette. Aucune n'est lancée par la CI.
L'invocation exacte des trois et les exemples `curl` sont dans
`toolKit/docs/DEBUG_README.md` §6.1decies et `design-page-hifi.md` §8.

| Script | Nature | Ce qu'il permet de découvrir | Journal |
|---|---|---|---|
| `toolKit/hifi/hifi-nodes-check.sh` | **lecture seule** (`GET` et `LIST_GET_NEXT` seulement, aucun `SET`) | inventaire des nœuds : arbres par défaut `netRemote.play`, `netRemote.nav`, `netRemote.display`, `netRemote.sys.caps` (ou arbres passés en arguments) ; mode `--play` pour les nœuds candidats de lecture ; mode `--transport` pour les nœuds du lecteur ; décode les bits `0x2`/`0x4` de `nav.caps` et le sens de `nav.state` | `/tmp/hifi-nodes-<ip>.log` |
| `toolKit/hifi/hifi-control-check.sh` | **écriture** (change l'état réel) | valeurs de `SET mute`, `SET mode`, `SET power` et `SET nav.state` ; options `--allow-sources`, `--allow-power`, `--allow-nav`, `--arm-nav` (arme puis rend `nav.state`), `--select-preset <n>` (joue une mémoire) ; rend chaque valeur lue avant ; sort en erreur si un état n'est pas rendu ou si rien ne répond | `/tmp/hifi-control-check-<ip>.log` |
| `toolKit/hifi/hifi-transport-check.sh` | **écriture** (pilote le lecteur) | table expérimentale de `netRemote.play.control` : écrit chaque valeur de `--values` (défaut `0` à `7`), attend `--hold` secondes (défaut `3`), relit `status`, `control`, `position`, `name`, `text`, puis remet `control` à la valeur lue avant ; affiche les bits de `play.caps` sans les interpréter | `/tmp/hifi-transport-<ip>.log` |
| `tools/tests/hififsapi.test.mjs` | test hors radio | vérifie la grammaire, les URL, l'analyse des corps sur les octets réels de `tools/tests/fixtures/hifi/`, la pagination, les bornes de volume, `play.status` et les deux constantes de transport ; lancé par `node tools/tests/run.mjs` | — |

### Sondes de session (hors dépôt, non livrées)

Les premières mesures ont utilisé des scripts jetables dans `/tmp/opencode/`,
volontairement non rangés dans le dépôt : `fsread.py` et `fsplay.py` (lecture
des scalaires du lecteur), `fstrack.py` (balayage de 198 noms candidats à la
recherche d'un numéro de piste), `fsdiff.py` (relevé différentiel avant/après
une écriture de transport), `probe_name_field.py`, `select_preset.py` et
`hifi_fake_radio.py` (fausse radio locale pour prouver qu'une sonde sait
échouer). Leur contenu utile est résumé dans `design-page-hifi.md` §1.3bis et
§1.3ter et rejoué par les sondes du dépôt ; **ne pas les considérer comme une
source de vérité**.

## 8. Sources documentaires

### Dans le dépôt

- `docs/work/page-hifi/design-page-hifi.md` §1 (mesures brutes, tableau des
  nœuds, expériences) et §8 (commandes `curl` de revérification).
- `docs/work/page-hifi/specifications-page-hifi.md` (ce que la page promet à
  l'utilisateur) et `docs/work/page-hifi/tasks-page-hifi.md` (tâches T1–T39).
- `tools/tests/fixtures/hifi/README.md` (origine de chaque fixture) et les
  fichiers XML qu'il décrit.
- `qml/pages/hifi/FsApi.js` (seule frontière du protocole : aucune chaîne
  `netRemote.*` n'est écrite ailleurs dans QML).
- `toolKit/docs/DEBUG_README.md` §6.1decies (utilisation des sondes et du JavaScript de
  l'appareil).

### Sur l'appareil lui-même (source la plus à jour du firmware)

- `http://<hôte>/device` : nom, version et endpoint `webfsapi`.
- `http://<hôte>/web/index.html` et le JavaScript qu'elle référence,
  `common-1.0.3.js` (99 302 octets sur le TechniSat, 99 303 sur le Majority
  mesurés). Sa fonction `getUrl` donne la grammaire
  `/fsapi/<opération>/<nœud>[/<clé>]` et il contient les nœuds `netRemote.*`
  employés par le constructeur, dont `nav.state`, `nav.caps`,
  `nav.presets`, `nav.action.selectPreset` et les bits `0x2`/`0x4`.
  **C'est la source qui a tranché la grammaire** (un nœud nu répond `404` sur
  ces firmwares) ; une mise à jour de firmware peut la changer, et un `GET
  /device` est le premier contrôle à refaire.

### Projets publics (consultés le 30 décembre 2026, URLs vérifiées le 31)

- [wlcrs/python-afsapi](https://github.com/wlcrs/python-afsapi) — bibliothèque
  de référence citée par Home Assistant ; décrit une API AFS en HTTP, mais sa
  grammaire (nœud nu) rend `404` sur les deux postes mesurés.
- [afsapi sur PyPI](https://pypi.org/project/afsapi/) — paquet Python
  correspondant.
- [Home Assistant — Frontier Silicon](https://www.home-assistant.io/integrations/frontier_silicon/)
  et son [code d'intégration](https://github.com/home-assistant/core/tree/dev/homeassistant/components/frontier_silicon).
- [Recherche GitHub « frontier silicon fsapi »](https://github.com/search?q=frontier+silicon+fsapi&type=repositories)
  — point de départ des projets « CONEXUS » évoqués dans
  `avancement-page-hifi.md` ; aucun document constructeur n'a été trouvé pour
  le Majority Quadriga.

La spécification officielle UNDOK n'a pas été trouvée : les liens ci-dessus
sont des **points de comparaison**, pas la source de la grammaire retenue.
Celle-ci vient des réponses des deux appareils et de leur propre JavaScript.

## 9. Sécurité et précautions de sondage

- Le code de l'appareil n'est **jamais** écrit dans un document, un journal,
  une fixture ou une capture ; les sondes filtrent `pin=`.
- `FsApi.isHost`, `endpointFromDevice` et `cleanBase` empêchent qu'une réponse
  réseau ou une adresse mal saisie n'envoie le code ailleurs ; seul `http` est
  accepté (ces appareils ne servent pas `https`).
- Le code est stocké chiffré par `SecureStore` dans les réglages, jamais en
  clair (`qml/pages/hifi/Settings.qml`).
- Les sondes d'écriture (`toolKit/hifi/hifi-control-check.sh`, `toolKit/hifi/hifi-transport-check.sh`)
  changent l'état réel de la radio (son, source, alimentation, lecture) :
  demander l'autorisation, de préférence devant le poste, et vérifier que
  chaque valeur lue avant est rendue. Elles ne sont pas exécutées par la CI.
- Les codes et les noms de mémoires de l'utilisateur ne sont pas recopiés dans
  le dépôt : la fixture `list-presets-arme.xml` utilise des noms inventés.
