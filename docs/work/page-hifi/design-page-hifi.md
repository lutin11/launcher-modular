# Design — page Télécommande Hi-Fi

**Fonctionnalité** : `page-hifi` · **Ce que fait la page** :
`specifications-page-hifi.md` · **Date des mesures** : 30 décembre 2026.

Le protocole de commande n'est **pas documenté par les constructeurs**. Tout ce
qui est écrit §1 a été **mesuré sur les deux appareils du mainteneur** avec des
requêtes en lecture seule, plus une écriture à valeur identique autorisée. §8
dit comment revérifier.

## 1. Le protocole, mesuré

Les deux appareils (TechniSat DIGITRADIO 143 CD et Majority Quadriga) portent
le même module Frontier Silicon et exposent la même API HTTP sur le port 80 :

```
GET http://<hôte>/device
  → <netRemote><friendlyName>…</friendlyName>
             <version>ir-cui-FS2340-0000-0292_V4.6.15.387cda-1A24</version>
             <webfsapi>http://<hôte>:80/fsapi</webfsapi></netRemote>
```

Toute la page se construit sur ce point d'entrée. Grammaire (verbe en préfixe de
chemin, paramètres en query) :

| Besoin | Requête réelle | Réponse |
|---|---|---|
| lecture d'un nœud | `<base>/GET/<nœud>?pin=<pin>` | `<fsapiResponse><status>FS_OK</status><value><u8>3</u8></value></fsapiResponse>` |
| écriture | `<base>/SET/<nœud>?pin=<pin>&value=<v>` | `<fsapiResponse><status>FS_OK</status></fsapiResponse>` |
| liste, par lots | `<base>/LIST_GET_NEXT/<nœud>/<clé>?pin=<pin>&maxItems=<n>` | une série d'`<item key="N"><field name="…"><u8>…</u8></field></item>`, fin signalée par `<listend/>` |
| premier lot d'une liste | clé de départ `4294967295` (`0xFFFFFFFF`), puis clé du dernier item reçu | — |
| un item précis | `<base>/LIST_GET/<nœud>/<clé>?pin=<pin>` | un seul `<item>` |

**Le `sid` n'est pas nécessaire.** Un `CREATE_SESSION` renvoie bien un
`sessionId`, et il est accepté, mais la lecture comme l'écriture fonctionnent
avec le seul `pin` (mesuré sur les deux appareils). La page n'ouvrira donc
aucune session et n'aura rien à expirer ni à recréer. C'est aussi ce que fait
l'application web embarquée des appareils, qui ne mentionne jamais `sid`.

**Pourquoi cette grammaire et pas celle de la documentation publique.** La
bibliothèque de référence `wlcrs/python-afsapi` (utilisée par Home Assistant)
envoie le nœud **nu** pour lire : sur ces firmwares elle reçoit `404` pour tous
les nœuds, alors que `GET/<nœud>` répond `200`. La grammaire a été trouvée en
lisant le code d'appel de l'application web de l'appareil (`/web/`, fonction
`getUrl` : `/fsapi/<operation>/<node>[/<key>]`), pas dans une documentation.

Codes de transport observés, à traiter séparément parce qu'ils n'ont pas le
même remède : `404` sur un nœud (nœud nu, sans le verbe), `403` sur l'endpoint
sans verbe, `500` sur l'endpoint sans paramètres. **Un `200` n'est pas un
succès** : le statut est dans le corps (`FS_OK`, `FS_NODE_DOES_NOT_EXIST`,
`FS_NODE_BLOCKED`, `FS_OUT_OF_RANGE`). La page teste donc le corps, jamais le
code HTTP seul.

### 1.1 Ce que les deux appareils ont répondu

| Nœud | TechniSat | Majority | Usage dans la page |
|---|---|---|---|
| `netRemote.sys.info.friendlyName` | `DIGITRADIO 143 CD` | `Majority Quadriga` | nom technique, second choix |
| `netRemote.sys.info.radioId` | `4C09FA4A36F8` | `4C09FA164AAA` | **identité stable de l'instance** |
| `netRemote.sys.info.version` | `…V4.6.15…` | `…V4.6.10…` | diagnostic affiché dans les réglages |
| `netRemote.sys.power` | `1` | `1` | marche / arrêt |
| `netRemote.sys.mode` | `0` | `4` | source courante (clé de la liste des sources) |
| `netRemote.sys.audio.volume` | `3` | `6` | volume courant |
| `netRemote.sys.caps.volumeSteps` | `33` | `33` | **bornes du curseur** |
| `netRemote.sys.audio.mute` | `0` | `0` | muet |
| `netRemote.sys.sleep` | `0` | `0` | hors lot |
| `netRemote.play.status` | `2` | `2` | en lecture |
| `netRemote.play.info.name` | `RADIO NOËL` | `FRANCE INTER` | station |
| `netRemote.play.info.text` | `Sleigh Ride - The Ronettes` | `CHEZ LA BELLE-FAMILLE - …` | morceau |
| `netRemote.sys.caps.validModes` | 11 sources, de Radio à Entrée RCA | 9 sources, de Radio Internet à Line in | **liste des sources, libellés de l'appareil** — tables complètes au §1.4 |
| `netRemote.nav.presets` | `FS_NODE_BLOCKED`, en tous états essayés | `FS_NODE_BLOCKED`, en tous états essayés | **hors du lot** : conclusion du §1.3 |
| `netRemote.nav.caps` | `3` en lecture, **refuse l'écriture** | `7` en lecture, **refuse l'écriture** | inutilisable depuis la page |

**Conséquence directe** : les listes de sources des deux appareils ne sont pas
les mêmes. La page construit ses choix à partir de la réponse, elle ne peut pas
porter de table de sources en dur.

La correspondance entre la valeur de `sys.mode` et la clé de
`validModes` est **une inférence** cohérente avec les mesures (`0` = Radio
Internet sur le TechniSat qui jouait une station internet, `4` = DAB+ sur le
Majority qui jouait France Inter en DAB+) ; elle n'est pas prouvée. La page
devra la vérifier sur l'appareil, et en attendant afficher la source par son
libellé seulement si la clé est bien présente dans la liste lue.

### 1.2 Écrire : ce qui est prouvé, mesuré le 30 décembre 2026

La sonde `toolKit/hifi/hifi-control-check.sh` a été écrite et exécutée sur les
**deux** appareils (autorisée par le mainteneur, dix à quinze minutes). Elle rend
à chaque fois la valeur lue avant ; le tableau ci-dessous est son résultat brut.

| Écriture | Majority Quadriga | TechniSat DIGITRADIO 143 CD | Ce que la page en conclut |
|---|---|---|---|
| `SET/netRemote.sys.audio.volume` | `FS_OK`, valeur relue identique | `FS_OK`, valeur relue identique | le curseur d'écriture est fiable |
| `SET/netRemote.sys.audio.mute` | aller simple **et** retour en `FS_OK`, relu correct | idem | le muet est fiable, et son état se relit |
| `SET/netRemote.sys.mode` | **10 sources sur 10** appliquées et relues | **7 sources sur 8** appliquées ; **la clé 8 « Line in » ne s'applique pas** (demandée 8, relue 7) | une source annoncée peut refuser : **toujours relire `mode` après l'écriture** |
| `SET/netRemote.sys.power` | éteinte lue `power=0` au bout de **2 s**, rallumée lue `power=1` au bout de **3 s** | non testé sur celui-là (il dormait déjà au moment du passage autorisé) | l'interruption est quasi immédiate côté API |
| `SET/netRemote.nav.caps` | **`FS_NODE_DOES_NOT_EXIST`** en écriture : le nœud se lit, ne s'écrit pas | idem | la navigation n'est pas armable par la page |

Quatre conséquences de conception, qui ne se déduisaient pas de la lecture du
protocole :

1. **`selectable` ne veut pas dire « applicable ».** La source *Line in* du
   TechniSat est `selectable=1` et refuse l'écriture. La page écrit, relit, et si
   la valeur relue diffère, elle affiche ce que l'appareil a fait — jamais ce
   qu'on lui a demandé (`specifications-page-hifi.md` §2.2).
2. **Le mode veille est l'état normal, pas l'exception.** Les deux radios ont
   été trouvées endormies (`power=0`) à plusieurs reprises dans la session, sans
   minuteur d'arrêt réglé (`sys.sleep` lu à `0`). Une page qui s'ouvre sur un
   appareil endormi est le cas courant, et le bouton Marche doit rester
   disponible dans cet état.
3. **Un réveil est rapide** (2 à 3 s pour que `power` suive dans les deux sens).
   Le délai d'attente raisonnable après une commande est donc de l'ordre de la
   seconde, pas des dix secondes qu'on aurait pu craindre ; mais le son, lui,
   n'était pas nécessairement rétabli à ce moment-là.
4. **Le volume bouge pendant qu'on ne regarde pas** (il a été lu 6 puis 9 sur le
   Majority, 3 puis 13 sur le TechniSat, la télécommande physique ayant servi
   entre deux sondes). Toute écriture de volume doit donc partir de la **valeur
   relue**, jamais d'une valeur en mémoire depuis le dernier rafraîchissement :
   sinon la page écrase un réglage que l'utilisateur vient de faire.

### 1.3 Expérience à tenter : débloquer les préréglages (décision Q2)

`nav.presets` répond `FS_NODE_BLOCKED` sur les deux appareils, alors que
`nav.caps` se lit : **7** sur le TechniSat, **3** sur le Majority. `FS_NODE_BLOCKED`
n'est pas `FS_NODE_DOES_NOT_EXIST` : le nœud existe, il est seulement
inaccessible tant que la navigation n'est pas armée. Le mainteneur a demandé
d'essayer.

Ce que l'expérience doit établir, dans cet ordre, **sur un seul appareil d'abord** :

1. que vaut `LIST_GET_NEXT/netRemote.nav.presets/…` **après** que l'utilisateur a
   lui-même mis la radio sur une source où des préréglages existent (DAB+ ou
   radio Internet) : le blocage dépend peut-être de la source courante ;
2. sinon, que fait `SET/netRemote.nav.caps` avec la valeur **relue avant**, puis
   avec les bits du bas (1, puis 3) : à chaque pas, relire `nav.presets`, et
   **remettre la valeur lue avant** avant de passer au pas suivant ;
3. si un pas débloque la liste, vérifier que `nav.list` et
   `nav.action.selectPreset` deviennent utilisables, et surtout **que la remise à
   la valeur d'origine ne casse rien** (la radio doit retrouver son affichage
   normal).

Ce que l'expérience ne doit **pas** faire : écrire une valeur inventée plus large
que celle lue, toucher à un nœud de réseau (`sys.net.*`, et surtout
`setPassphrase`, `setSSID`, que l'application web de l'appareil manipule avec un
RSA), ou laisser la navigation armée sans l'avoir rendue à son état de départ.

**Issue de l'expérience (30 décembre 2026) : le blocage n'est pas levable.** Sur
les deux appareils, dans cet ordre et sans rien laisser de modifié :

| Tentative | Résultat |
|---|---|
| relire `nav.presets` radio **allumée** | `FS_NODE_BLOCKED` |
| relire `nav.presets` sur la source **DAB+** (clé 4, là où des préréglages existent forcément) | `FS_NODE_BLOCKED` |
| relire `nav.presets` sur la source **radio Internet** (clé 0) | `FS_NODE_BLOCKED` |
| lire `nav.action.loadPresetsList`, `.loadStationList`, `.loadPresetList` | `FS_NODE_DOES_NOT_EXIST` sur les deux : ces nœuds n'existent pas sur ce firmware |
| **écrire** `nav.action.selectPreset` (`value=1`) | `FS_NODE_BLOCKED`, station inchangée (France Inter toujours après la tentative) |
| **écrire** `nav.caps` (le TechniSat lit 7, le Majority 3) | `FS_NODE_DOES_NOT_EXIST` : le nœud se lit, **ne s'écrit pas** ; valeur restée à 3 vérifiée après coup |

Les préréglages **sortent donc du lot**, comme les spécifications §5 le
prévoyaient : ils ne peuvent pas être lus, donc pas affichés, donc pas choisis.
La page est complète sans eux — la source, la station et le morceau le sont.
Ce qui reste théoriquement possible et n'a **pas** été tenté : passer par
`netRemote.nav.state` et une écriture qui arme la navigation pendant que l'appareil
affiche lui-même un menu — c'est-à-dire piloter l'interface de la radio à
l'aveugle. Hors de question d'y engager la page : un appareil qu'on manipule sans
voir ce qu'il affiche est un appareil dont on ne garantit pas de rendre l'état.
La table des sources, elle, est accessible et complète (cf. §1.4) : c'est ce qui
sert réellement à choisir où écoute l'appareil.

**Reste à trancher, demandé le 31 décembre par le mainteneur (clavier de mémoires
1 à 10).** Une voie n'a pas été tentée : `netRemote.nav.presetId`, qui sur certains
firmwares est un simple index que l'on écrit. Son existence est une question de
lecture, sans risque : `sh toolKit/hifi/hifi-nodes-check.sh <ip> <code>` énumère
l'arbre `netRemote.nav` et rend les noms que l'appareil expose. **Si le nœud
n'existe pas, le clavier n'a aucune voie d'accès et ne sera pas fait** : dix touches
qui répondent `FS_NODE_BLOCKED` ne sont pas une fonctionnalité. S'il existe, écrire
dedans change ce que la radio joue : une sonde d'écriture, donc un feu vert.

**Ces deux questions ont reçu le 31 décembre une réponse de meilleure source que
n'importe quelle déduction : le JavaScript que l'appareil sert lui-même.**
`http://<ip>/web/index.html` référence `common-1.0.3.js` (99 302 octets sur le
TechniSat, 99 303 sur le Majority) ; la sonde en retire les 55 nœuds `netRemote.*`
que le constructeur emploie.

* **Image de ce qui joue : il n'y en a pas.** Sur les 99 302 octets, occurrence de
  `graphic`, `slide`, `album`, `cover`, `artwork`, `<img`, `.png`, `.jpg` : **zéro**.
  Le constructeur n'affiche pas d'image, donc son firmware ne sert pas de telle URL.
  Le script ne contient d'ailleurs **aucun** nœud `netRemote.play.*` : sa page ne
  montre pas ce qui est en lecture. Ce que la page du launcher affiche
  (`play.info.name`, `play.info.text`) vient donc de nœuds que le fabricant
  n'exploite pas lui-même — et qu'aucune liste publique ne complète : ces deux-là
  sont les seuls dont l'existence soit **prouvée ici** par octets de l'appareil.
* **Mémoires : le fabricant passe par le même chemin que nous, avec une étape de
  plus.** Sa page « Presets » lit `nav.caps`, puis, avant de lister, écrit
  `set("netRemote.nav.state", 1)` — commentaire du fabricant : *« Ensure that the
  navigation nodes are enabled »* — puis `listGetNext("netRemote.nav.presets",
  4294967295, 40, …)`. Choisir une mémoire = `set("netRemote.nav.action.selectPreset",
  index)` avec un index **de base 0** (son code fait `data[0] - 1`). Et deux bits de
  `nav.caps` décident de ce que le mode courant permet : `& 0x2` = le mode a des
  préréglages, `& 0x4` = on peut les réécrire.
* **Conséquence sur la mesure d'hier** : `selectPreset` a été écrit **sans armer
  `nav.state`**. Son `FS_NODE_BLOCKED` n'est donc pas la preuve que la voie est
  fermée, seulement qu'elle n'était pas armée. C'est écrit ici parce que le
  contraire se lirait dans le tableau ci-dessus comme une conclusion définitive.
* `LIST_GET_NEXT` **ne parcourt pas un conteneur** : `netRemote.play`, `netRemote.nav`,
  `netRemote.display`, `netRemote.sys.caps` répondent `FS_NODE_DOES_NOT_EXIST` sur les
  deux postes, code accepté. Cette API ne se découvre donc pas elle-même ; d'où le mode
  `--play` de `toolKit/hifi/hifi-nodes-check.sh`, qui teste des noms **candidats** un par un et rend
  la réponse de l'appareil, en marquant `connu` (lu dans le JavaScript du fabricant) ou
  `inconnu` (nom de la même famille, hypothèse assumée).

### 1.3bis Réponse mesurée aux deux questions (31 décembre, `--play` sur les deux postes)

Le mainteneur a lancé le mode `--play` sur les deux radios. Table complète, **telle que
l'appareil a répondu** (le code est accepté : plus aucun `403`) :

| nœud demandé | TechniSat 192.168.1.32 | Majority 192.168.1.13 |
|---|---|---|
| `play.info.name` (connu) | `FS_OK`, `c8_array` **vide** | `FS_OK`, « FRANCE INTER » (bourré à droite) |
| `play.info.text` (connu) | `FS_OK`, `c8_array` **vide** | `FS_OK`, « LE JOURNAL DE 7H30 - LE 6/9 - FRANCE INTER 1ERE RADIO » |
| `play.info.radioText` (hypothèse) | `FS_NODE_DOES_NOT_EXIST` | idem |
| `play.info.pty` (hypothèse) | `FS_NODE_DOES_NOT_EXIST` | idem |
| `play.info.frequency` (hypothèse) | `FS_NODE_DOES_NOT_EXIST` | idem |
| `play.info.stationTemplate` (hypothèse) | `FS_NODE_DOES_NOT_EXIST` | idem |
| `play.info.unicodeName` (hypothèse) | `FS_NODE_DOES_NOT_EXIST` | idem |
| `play.info.unicodeText` (hypothèse) | `FS_NODE_DOES_NOT_EXIST` | idem |
| `play.stream.bufferState` (hypothèse) | `FS_NODE_DOES_NOT_EXIST` | idem |
| `nav.presetId` (hypothèse) | `FS_NODE_DOES_NOT_EXIST` | idem |
| `nav.state` (connu) | `FS_OK` = **0** | `FS_OK` = **0** |
| `nav.caps` (connu) | `FS_OK` = **7** (`1|2|4`) | `FS_OK` = **3** (`1|2`) |
| `sys.info.friendlyName` (connu) | « DIGITRADIO 143 CD » | (répondu, nom non consigné ici) |

**Image de ce qui joue : non, et c'est définitif sans écriture.** Aucun nœud candidat
n'existe, et le JavaScript que l'appareil sert lui-même ne contient ni nœud
`netRemote.play.*` ni occurrences de `graphic`/`slide`/`cover`/`artwork`/`<img`/`.png`/
`.jpg` (§1.3). La seule voie vers une image serait d'associer le nom de la station à un
logo depuis un service tiers : cela sort les stations de la maison et ajoute une
dépendance. **Hors périmètre, et non fait.**

**Plus d'information texte : il n'y a que ces deux lignes.** `play.info.name` et
`play.info.text` sont les seuls nœuds de lecture qui existent, et la page les affiche
déjà. Que le TechniSat les réponde **vides** à l'heure de la mesure est une information
en soi : la page doit garder son affichage debout sans texte, ce qu'elle fait déjà
(§ Design, état « aucune information »).

**Mémoires : la voie est celle du fabricant, et `nav.presetId` n'existe pas.** Donc pas
d'index que l'on écrit directement : il faudra `nav.action.selectPreset` en base 0,
après armement. Ce qui change la décision d'hier :

* les deux postes sont à `nav.state = 0`, c'est-à-dire **navigation non armée** au moment
  où la session d'hier a récolté `FS_NODE_BLOCKED`. Le blocage mesuré est donc
  **cohérent avec** l'absence d'armement, et non une preuve de voie fermée ;
* `nav.caps & 0x2` est levé **sur les deux** (7 et 3) : le mode courant de chacun a des
  mémorisations. Le bit `0x4` n'est levé que sur le TechniSat : lui seul pourrait voir
  ses mémoires réécrites, ce que la page ne fera pas.

**Cette dernière question a été tranchée le 31 décembre par le mainteneur, sur le
Majority, avec `toolKit/hifi/hifi-control-check.sh --arm-nav` : écrire `nav.state = 1` débloque
réellement `nav.presets`.** La réponse, telle que l'appareil l'a rendue :

```
  netRemote.nav.state (lu)      0        nav.caps (lu)  3
  avant  : status=FS_NODE_BLOCKED
  SET nav.state=1 : FS_OK, relu = 1
  apres  : status=FS_OK
         champs vus : name type url
  nav.state rendu a 0 : relu = 0
```

Douze items (la demande était `maxItems=12`), **clés `0` à `11`**, chacun avec les
champs `name` (le nom de l'utilisateur, bourré comme tout texte de l'appareil),
`type` (« DAB » ici, « WEB » ailleurs) et `url` (vide sur le DAB). Deux items portaient **le même nom** dans des ensembles DAB distincts : une liste numérotée à
la main par la page n'aurait donc pas été seulement moins lisible, elle aurait été
fausse. Et **`<listend/>` n'apparaît pas** quand la page s'arrête à `maxItems` : la
marche à suivre est de continuer tant qu'une page rend autant d'items que demandé,
et de s'arrêter sur une page courte ou sur `FS_LIST_END`.

**La taille réelle des deux tables, mesurée le 31 décembre** (journaux
`/tmp/hifi-control-check-192.168.1.32.log` et `…-192.168.1.13.log`, code masqué) :
le TechniSat rend **30 emplacements dont 2 nommés**, le Majority **40 dont 9 nommés**,
et **`<listend/>` est bien présent** quand la marche atteint la fin vraie. Les deux
mesures se complètent au lieu de se contredire : une réponse coupée à `maxItems` ne dit
rien de la taille de la table, une réponse qui la parcourt entière se termine. La page
demande des pages de 16 et reprend tant que la page est pleine, donc elle voit la fin
sur les deux postes.

La sélection est **confirmée par le code du fabricant** et non déduite : sa page
écrit `set("netRemote.nav.action.selectPreset", data[0] - 1)` où `data[0]` est le
numéro de ligne affiché depuis 1, soit exactement la clé 0-based du item. Écrire une
mémorisation change ce que la radio joue. **C'est mesuré sur le poste réel depuis le
31 décembre** (`--select-preset 2` sur le Majority, T34) :

```
  la radio annonce          FRANCE INTER
  memorisation visee        EURADIO+   (cle 1 de la liste)
  SET selectPreset=1        FS_OK
  la radio annonce apres    EURADIO+   (2 s, une relecture)
  nav.state rendu a 0       relu = 0
```

Donc : la **clé rendue par `nav.presets` est la valeur à écrire** (plus besoin de la déduire du
code du fabricant), et **le nom que la table porte est celui que la radio annonce ensuite** —
c'est ce qui permet d'écrire à l'écran « telle mémoire joue », sans rien deviner. La sonde
avait été écrite pour ne pas lancer ce test à l'aveugle : elle nomme la mémoire visée à la
table de l'appareil et refuse si elle ne peut pas la nommer, comme si elle joue déjà — une
sélection qui ne change rien ne prouve rien.

**`SET selectPreset` est accepté par le TechniSat — et ce test-là ne conclut pas.**
Lancé le 31 décembre par le mainteneur (`--select-preset 1`, donc la clé 0) : armement
`FS_OK`, liste `FS_OK`, `SET selectPreset=0 : FS_OK`, `nav.state` rendu à 0 — et le nom
annoncé reste « Radio Paradise The Globe » sur les 16 lectures d'avant comme d'après,
pendant 30 s. Rien ne permet de trancher entre « la mémoire n'a pas été jouée » et
« elle a été jouée et le flux annonce son propre nom » : **les deux seules mémorisations
de ce poste pointent sur le même flux**, donc aucune combinaison de touches ne peut
produire un nom observable ment différent. Ce qui est prouvé sur ce poste s'arrête à
« la clé est acceptée ». À vérifier à l'oreille près de l'enceinte, ou sur un poste dont
les mémorisations pointent sur des flux différents.

**Le Majority a confirmé une seconde fois, en sens inverse** (même série de
journaux) : la radio annonce `EURADIO+`, `SET selectPreset=0 : FS_OK`, la radio annonce
`FRANCE INTER` — or la clé 0 de sa table est nommée « FRANCE INTER ». Le premier essai
avait fait l'inverse (touche 2 → clé 1 → la table disait EURADIO+, la radio l'a annoncé).
Écrire la clé rend la mémoire que la table nomme, mesuré dans les deux sens.

**Une conséquence possible, pas encore écrite : surligner la ligne qui joue.** Mesuré à
l'instant, `play.info.name` reprend le nom de la mémorisation — donc comparer ce nom aux lignes
rendues marquerait la mémoire en cours. Ce n'est pas fait, pour une raison mesurée aussi : les
deux postes portent **des noms en double**, si bien que la comparaison marquerait deux lignes,
et dire « la 4 et la 7 jouent » serait pire que de ne rien marquer. À décider par le
mainteneur s'il le veut malgré tout.

**Le second poste a confirmé le même comportement** (TechniSat, lancé le 31 décembre
par le mainteneur) : `nav.state` 0 → `SET` → relu 1 → `nav.presets` `FS_OK` → `nav.state`
relu **0 après**, avec les mêmes champs `name` `type` `url`. L'armement n'est donc pas
une particularité d'un firmware, et la page est écrite pour les deux avec un repli : si
la liste reste bloquée une fois armée, la feuille dit qu'il n'y a pas de mémorisation
sur cette source, elle n'invente dix touches.

**Ce que le TechniSat a montré de plus : l'essentiel de la table est vide.** Sur sa
source de mode 0, ses **30 emplacements** en comptent **28 sans nom, sans type et sans
URL** — des emplacements libres — et deux nommés « Radio Paradise Global Mix » (**le
même nom deux fois**, et **la même URL** : `http://stream.radioparadise.com/global-320`,
mesuré à la relecture du 31 décembre, alors qu'il était écrit « deux URL distinctes »
ici même). Trois conséquences écrites dans le code :

* `FsApi.presets()` **écarte** les items sans nom : la feuille ne montre que ce qui peut
  être joué, pas douze lignes vides. Le test porte sur le nom **après** retrait du
  bourrage, pas sur le champ brut — ces firmwares bourrent tout texte à une largeur fixe,
  donc un emplacement libre peut très bien arriver comme une rangée d'espaces, et tester
  le champ brut l'aurait laissée passer. Le contrôle écrit après coup le prouve : avec la
  garde sur le champ brut, il tombe (`38/39`).
* la feuille des mémorisations est **un pavé de télécommande** — trois colonnes,
  quatre rangées, `1` à `9` puis `Muet` `10` `Marche/arrêt` — posé par
  `FsApi.padTable(memories, FsApi.PAD_KEYS)`, **dans le panneau sous la ligne Sources
  depuis le soir du 31 décembre** (le mainteneur n'en voulait pas en modale : une feuille qui
  recouvre le panneau cache ce que joue la radio, et c'est le seul témoin d'une touche). La
  et il est **toujours affiché** depuis la seconde demande du même soir (« retirer la barre
  Memories et toujours afficher le clavier, grisé, le cas échéant ») : il n'y a plus de touche
  qui l'ouvre. Ce qui reste interruptible est donc seulement **l'armement**, qui est une
  écriture : `padArmWanted` = la fenêtre du rafraîchissement (`pollAllowed`, donc page à
  l'écran, vue commandes ouverte, adresse connue, code accepté, appareil pas en échec) **et**
  source à mémorisations — un `nav.caps` que l'appareil n'a jamais nommé (`-1`) ne refusing
  rien, parce que la règle du mainteneur sur un doute est de laisser les touches actives.
  Hors de cette fenêtre, `nav.state` reçoit la valeur lue avant. La table appartenant à la
  source, un changement de source la relit, et la page porte l'empreinte de la source pour
  laquelle elle marche : une réponse en vol qui revient après un changement de source ne
  peint pas les touches d'une autre source (même classe de piège qu'une réponse arrivant
  après la fermeture). Le besoin du mainteneur est de retrouver
  la mémoire qu'il presse sur le poste, et deux mémorisations du même nom ne se
  distinguent que par leur position : la touche N porte donc **la clé N-1 de l'appareil**
  et rien d'autre. Une position que l'appareil n'a pas nommée reste une touche, et elle
  est éteinte — comme la mémoire vide d'une radio, qui prend l'appui et ne joue rien.
  Le numéro est seul sur la touche parce que le libellé d'un `Button` Lomiri est mesuré
  d'**une seule ligne** (`elide: Text.ElideRight`, dans `Themes/Ambiance/1.3/
  ButtonForeground.qml` de l'image) : deux lignes dans `text` ne passent pas. Le nom est
  donc posé **sous** la touche, où il s'élide sans emporter le numéro. Ce que dix touches
  n'atteignent pas est rendu par `padTable` dans `beyond` et **dit à l'écran**, jamais
  renuméroté pour faire tenir une clé 12 sur la touche 10 (mesuré : vide sur les deux
  postes, qui ont 9 et 2 mémorisations nommées).

**Ce que ce numéro garantit, et ce qui reste à vérifier à la main.** C'est la position dans
la liste de l'appareil : la clé que `nav.presets` a rendue, plus un. Mesuré dans le code du
fabricant, qui affiche la ligne rendue et écrit `data[0] - 1` pour la sélectionner — la page
web du poste et cette feuille donnent donc le même numéro pour la même mémoire. **En
revanche, personne n'a mesuré que les touches du poste et de la télécommande numérotent
dans ce même ordre** : ce sera le premier coup d'œil sur l'appareil (presser la touche 3 du
poste, lire la touche marquée 3 du pavé). La page, elle, n'écrit que la clé rendue par
l'appareil, donc une hypothèse sur l'affichage ne peut pas faire jouer la mauvaise mémoire.

### 1.3ter Le transport d'un lecteur (point 6), mesuré le 31 décembre au soir

Le mainteneur branche le téléphone en USB et autorise à tester **sur le Majority**,
où un CD est chargé et joue la piste 6. Le code de l'application a été lu là où il
est réellement rangé : le fichier de configuration de la page sur l'appareil
(`.config/launchermodular.lut11/launchermodular.lut11.conf`), chiffré par
`SecureStore`, déchiffré avec la clé qui vit à côté (`secure.key`, 0600). **Le code
n'a jamais été affiché et n'est dans aucun journal** : les sondes filtrent
`pin=`. C'est la voie d'accès que réclamait ce point, et elle ne demande plus
d'être redonnée à chaque mesure.

Le poste est en mode 7 (son `LIST Mode` l'appelle « CD »), l'endpoint
`http://192.168.1.13:80/fsapi` (mesuré le 31 décembre).

**Ce que l'inventaire du 31 décembre avait manqué, et pourquoi.** La sonde
`toolKit/hifi/hifi-nodes-check.sh` parcourt les arbres avec `LIST_GET_NEXT`, et `LIST_GET_NEXT`
ne parcourt **pas** un conteneur de nœuds scalaires (`FS_NODE_DOES_NOT_EXIST` sur
`netRemote.play`, §1.3bis). Le transport était donc là, invisible à cet outil : il
faut demander **chaque nom**, un `GET` par nom.

| Nœud | Les deux postes ? | Valeur mesurée (Majority, CD en lecture) |
|---|---|---|
| `netRemote.play.status` | oui | **2** (= ce que rend aussi le TechniSat pendant que la radio joue, et le Majority pendant que le CD joue : **2 = lecture**) |
| `netRemote.play.control` | oui | 1 en lecture ; c'est le nœud **qu'on écrit** (`u8`) |
| `netRemote.play.caps` | oui | **13** (bits 0, 2, 3) sur le CD du Majority ; **2060** (bits 2, 3, 11) sur le TechniSat en FM — sens inconnu, voir plus bas |
| `netRemote.play.position` | oui | **0**, et **il ne bouge pas** pendant la lecture |
| `netRemote.play.info.duration` | oui | **0** |
| `netRemote.play.info.name` / `text` / `album` / `artist` | oui | **vides** alors que la piste 6 joue à l'oreille |
| `netRemote.play.repeat` / `shuffle` | oui | 0 et 0 |
| `netRemote.nav.caps` | oui | **0 sur cette source** — le premier cas réel du pavé grisé du point 4 |
| `netRemote.play.stream.bufferState` | non (absent ici) | existait en mode radio, absent en mode CD : **le sous-arbre `play.*` dépend de la source**, comme `nav.caps` |

Un balayage de **198 noms** candidats (`play`, `play.info`, `play.stream`,
`play.control`, `display`, `display.info`, `nav`, `sys.info` croisés avec
track/trackIndex/chapter/time/elapsed/duration/position/disc/count/genre… —
`/tmp/opencode/fstrack.py`) ne rend **aucun 6**, et **11 nœuds seulement répondent** : pendant que la piste 6 joue,
cet appareil ne publie **ni numéro de piste, ni position, ni durée**. La barre de
Kodi a une ligne de progression (`qml/pages/Kodi.qml:689-727`) ; **cette ligne est
impossible sur ce poste**, et l'écrire avec `play.position` afficherait une
progression à zéro éternelle. Ce n'est pas une gêne esthétique : ce serait un
faux témoin.

**La table des valeurs de `netRemote.play.control`, mesurée** (sonde
`toolKit/hifi/hifi-transport-check.sh`, écriture donc hors CI, sur le seul poste
autorisé ; une valeur, puis l'état relu après quelques secondes) :

Le disque **jouait** (le mainteneur a dit la piste 6, à l'oreille, sur le poste) pendant
toute la mesure. Une valeur, puis l'état relu quelques secondes après ; la table est lue
**en transition**, parce que c'est ce qui décide d'une touche :

| Valeur écrite | Réponse du `SET` | Depuis la lecture (`status=2 control=1`) | Depuis l'arrêt (`status=3 control=2`) |
|---|---|---|---|
| 1 | FS_OK | y reste | **revient à 2 / 1** |
| 2 | FS_OK | **passe à `status=3 control=2`** — seule valeur qui change l'état | — |
| 3 | FS_OK | y reste | **revient à 2 / 1** |
| 4 | FS_OK | y reste | **revient à 2 / 1** |
| 0, 5, 6, 7, 8, 9, 12 | **FS_FAIL** | inchangé | inchangé |

Et l'état lui-même est ancré par l'oreille : `status=2` est celui sous lequel la piste 6
jouait, `status=3` celui que la valeur 2 installe. **Ce que le réseau peut dire est donc
`: la source lit (2) ou ne lit pas (3), la valeur 2 arrête, les valeurs 1, 3 et 4
rempilent**. Ce qu'il ne peut pas dire : laquelle des trois est Lecture, laquelle Piste
suivante, laquelle Précédente — voir ci-dessous.

Un sondage **différentiel** a tranché ce point plutôt que de le deviner : les 11 nœuds qui
répondent ont été relus avant et après une écriture, **aucun n'a bougé** en dehors du
couple `status`/`control`. Il n'existe donc sur ce poste **aucun témoin réseau d'un saut de
piste** : si l'une de ces valeurs passe à la piste suivante, seul l'écran ou l'oreille du
poste le montrent, et la page ne pourra pas le savoir — donc pas de touche d'état
« suivante » à surligner, pas de compteur de piste, pas de barre de progression.

Deux lectures de cette table comptent pour la page :

* **les touches de piste n'ont pas de nœud sur ce modèle** : `>|` (suivant), `|<`
  (précédent), `>>|` et `|<<` correspondent à des valeurs refusées. Les dessiner
  serait dessiner quatre touches mortes, ce que la demande du mainteneur sur le
  pavé (« grisé, le cas échéant ») refuse qu'on ignore ;
* **`play.caps` n'est pas une table de commandes lisible** : 13 sur un CD qui
  refuse les valeurs 5 à 8, 2060 sur une source FM où la radio joue très bien.
  Aucun document lu ici n'en donne les bits, et le JavaScript servi par l'appareil
  ne nomme pas `play.control` du tout. **La page ne grise donc rien d'après
  `caps`** : elle griserait sur une interprétation. Ce qui grise, sur ce chantier,
  c'est une réponse de l'appareil (`FS_FAIL`) ou l'absence mesurée d'un nom.

Reste à mesurer, dans le même ordre d'idée : les valeurs 3 et 4 (acceptées, sans
nom — le seul témoin possible est l'oreille, le réseau ne rend rien), et la source
CD du **TechniSat**, qui n'est pas la même machine (`caps` 2060 contre 13) et sur
laquelle le mainteneur n'a pas encore autorisé d'écriture de source.

### 1.3quater « Nothing is playing » alors que le CD joue (31 au soir)

Retour du mainteneur depuis le téléphone, CD en cours de lecture : la page affichait
« Nothing is playing ». Le libellé venait de `play.info.name`, que ce poste laisse vide
sur CD (§1.3ter) — une affirmation tirée d'un nœud muet, exactement ce que ce chantier
s'interdit.

Ce sur quoi le libellé s'appuie maintenant, et rien de plus :

* **`play.status`**, le seul nœud qui parlait du lecteur : **2** quand ça joue sur les deux
  postes (France Inter sur le TechniSat, piste 6 sur le Majority) ;
* **le nom de la source**, celui que l'appareil donne lui-même à `LIST Mode`
  (`FsApi.sources`, le tableau de la ligne Sources) — jamais une table écrite dans la page
  (§1.4) ;
* **3** (vu après l'écriture de la valeur 2) n'a jamais été entendu : la page n'en dit rien
  et ne l'appelle pas « arrêté ».

Décision : `FsApi.NODE.playStatus` est lu au cycle ; `FsApi.isReading(value)` n'est vrai
que sur **2**, la seule valeur mesurée en lecture. Le libellé est `%1 playing` avec le nom
que l'appareil a donné (via `i18n.tr`, traduit ensuite), `Playing` s'il n'a pas encore
nommé la source, et **rien** sinon : « Nothing is playing » a quitté la page. Deux
contrôles Node couvrent `isReading` et les deux constantes de transport, 288/288 au total.

### 1.3quinquies Les cinq retours du 31 décembre au soir

* **Barre réduite** : la demande « 1 barre réduite » du mainteneur conforme la table de
  §1.3ter. `FsApi.TRANSPORT_PLAY = 1`, `FsApi.TRANSPORT_STOP = 2` et
  `FsApi.NODE.playControl` sont les seules constantes ; `HiFi.qml` dessine un `Row` sous le
  bouton Sources, deux `Rectangle` de la taille du `RemoteKey` de Kodi, un `MouseArea` par
  touche et `sendTransport(value)` qui passe par `writeNode` (donc par la même file, le même
  suivi `followUp` et la même lecture d'état). **Aucune autre valeur n'est écrite** et
  aucune touche n'est grisée d'après `play.caps` (sens inconnu, §1.3ter).
* **Pavé** : le bouton `Button` Lomiri et son libellé externe sont remplacés par un
  `Rectangle` bordé (`units.dp(1)`, coin `gu(0.6)`) qui contient une `Column` centrée :
  icône (muet / marche-arrêt) ou numéro en gras, puis le nom. Le `MouseArea` remplit la
  touche entière : le nom est dans la zone de contact, ce que la demande exigeait. L'état
  éteint (position sans nom, appareil injoignable) passe par `opacity: 0.4` et le
  `MouseArea.enabled` à `false` ; la touche marche-arrêt reste active même injoignable,
  comme avant. L'`Accessible.name` porte le numéro et le nom.
* **Mémoires** : deux défauts corrigés ensemble. Le premier était la lecture périmée de
  `nav.caps` quand la source change **sur le poste** (`pollCycle` → `sourceKey` →
  `onSourceKeyChanged` ne relisait pas `nav.caps`) ; le second était qu'une marche pouvait
  être lancée deux fois (`onPadArmWantedChanged` et `onSourceKeyChanged` pendant que
  `navArmed` était encore faux), et qu'aucune page en vol ne vérifiait la source. Désormais
  `onSourceKeyChanged` remet `navCaps = -1`, relit `readNavCaps()` et repart d'une marche ;
  `watchMemories(force)` porte `walkEpoch`/`walkBusy` et chaque réponse vérifie son époque
  et `sourceKey === padWalkSource` ; `pollNow()` (« Reload ») relit caps et mémoire. Un
  `nav.state` déjà à 1 n'est jamais réécrit et un `navStateBefore` déjà retenu n'est pas
  écrasé par la relecture (le poste reste armé par cette page et doit être rendu).
* **Volume** : `pendingDelta` et `nudgeVolume(delta)` reviennent de la première version ;
  `flushVolume` lit d'abord `sys.audio.volume` puis écrit `read + delta` borné par
  `clampVolume` ; `volumeHeld` inclut `pendingDelta !== 0` pour qu'une lecture du cycle
  n'arrache pas le curseur pendant le cumul.
* **Marche/arrêt** : `hifi.powerKeyLabel` vaut `Power` tant que `powerKnown` est faux, puis
  `Off` si `powered`, `On` sinon. `powerKnown` est le seul témoin d'un état réellement lu :
  `powered` vaut `false` par défaut et ne doit pas produire « On » avant la première réponse.

### 1.4 Tables des sources réelles (lues le 30 décembre 2026)

Elles ne sont pas là pour être recopiées dans le code — elles y sont **pour
prouver qu'elles diffèrent**, ce qui interdit toute table en dur.

| Clé | Majority Quadriga | TechniSat DIGITRADIO 143 CD |
|---|---|---|
| 0 | `AIRABLE_RADIO` — Radio | `AIRABLE_RADIO` — Radio Internet |
| 1 | `AIRABLE_PODCASTS` — Podcasts | `AIRABLE_PODCASTS` — Podcasts |
| 2 | `Spotify` — Spotify | `Spotify` — Spotify |
| 3 | `MP` — Lecteur Média | `DAB` — DAB+ |
| 4 | `DAB` — DAB+ | `FM` — FM |
| 5 | `FM` — FM | `CD` — CD |
| 6 | `Bluetooth` — Bluetooth | `USB` — USB |
| 7 | `CD` — CD | `Bluetooth` — Bluetooth |
| 8 | `OPTICAL` — Entrée optique | `LINE IN` — Line in **(refuse l'écriture)** |
| 9 | `AUXIN` — Entrée audio | — |
| 10 | `RCA` — Entrée RCA | — |

Onze sources d'un côté, neuf de l'autre, et **les mêmes clés ne désignent pas la
même chose** : la clé 4 est le DAB+ du Majority mais le FM du TechniSat. C'est la
preuve définitive que la page doit demander la liste à l'appareil à chaque
instance et n'écrire aucun numéro de source dans son code.

## 2. Aucune ligne de C++

La page se satisfait de l'existant :

| Besoin | Brique déjà dans le dépôt |
|---|---|
| requêtes HTTP (GET, verbe en préfixe de chemin) | `NetworkHelper.sendRequest(tag, method, url, body, headers)` et son signal `requestFinished(tag, status, body)` — `plugins/NetworkHelper/networkhelper.h` |
| liste d'instances + vue commandes | le patron de `qml/pages/Kodi.qml` et `qml/pages/kodi/InstanceList.qml` |
| secret de configuration | `SecureStore` (`plugins/SecureStore/securestore.h`), et le fait que `Main.qml` chiffre transparentement toute clé de configuration de page dont le nom contient `password` |
| état vide | `qml/components/EmptyStateMessage.qml` |
| réglages d'une page | `qml/components/SettingsPage.qml`, `SettingsCard.qml`, `SettingsSection.qml`, conventions de `docs/SETTINGS_UI.md` |

Pas de nouveau plugin, pas de dépendance nouvelle, pas de toucher aux fichiers
interdits (`AGENTS.md` règle 10), et pas de modification du bloc `Settings` de
`Main.qml` : la configuration passe par `launchermodular.getPageConfig()` /
`setPageConfig()`, comme Kodi.

**Pas d'`XmlListModel`.** Le module n'est pas garanti présent sur la cible
(`Platform.hasXmlListModelModule` existe pour cette raison, et
`docs/KNOWN_ISSUES.md` porte l'import non vérifié comme point sensible). Les
réponses de l'API sont plates, d'une ligne, produites par une machine : elles se
lisent avec deux expressions régulières dans un fichier `.js` sans état, donc
testable dans le harnais Node. Décision assumée : regex sur XML est une
mauvaise habitude générale, excellente ici, et elle fait gagner une dépendance
d'import non vérifiable.

## 3. Fichiers

```
qml/pages/HiFi.qml                  liste des instances + vue commandes (patron Kodi)
qml/pages/hifi/Settings.qml         réglages : appareils, test de connexion
qml/pages/hifi/InstanceList.qml     rangées d'appareils (patron kodi/InstanceList.qml)
qml/pages/hifi/FsApi.js             .pragma library — construction d'URL + analyse des réponses
qml/pages/hifi/HiFiConfig.js        .pragma library — modèle des instances, fromConfig/toConfig
qml/pages/hifi/assets/              icônes propres à la page
tools/tests/hififsapi.test.mjs      harnais Node existant
toolKit/hifi/hifi-control-check.sh   sonde d'appareil (cf. §7)
```

`FsApi.js` est **le seul endroit** qui connaît la grammaire : il décide du
verbe, de l'échappement, de la clé de liste, et il traduit un corps de réponse
en `{ ok, value, status, items, listEnd }`. La QML ne voit jamais une chaîne de
l'API. C'est ce qui rend la moitié intéressante testable sans radio.

## 4. File de requêtes

Le constructeur n'a pas de cadence documentée, et son application web envoie
plusieurs requêtes XHR en parallèle sans que les appareils s'en plaignent (ils
ont répondu à un rafale de trente lectures pendant les mesures). **On ne copiera
pas pour autant le parallélisme** : la page tient une **file d'attente à une
seule requête en vol**, alimentée par les taps et par le rafraîchissement, avec
un délai court entre deux écritures (celle que la référence publique observe :
0,3 s). Une écriture sur deux appareils différents ne se chevauche pas non plus.

Pourquoi c'est nécessaire quand même : `NetworkHelper` répond par un signal
global `requestFinished(tag, …)`, donc **deux requêtes en vol se reconnaissent
à leur `tag`**. La file évite aussi l'accident classique : cinq taps sur « + »
pendant que la radio met une seconde à répondre donnent cinq écritures, alors
que l'utilisateur veut dire « +5 ». La page **fusionne** les demandes de volume
successives sur une même cible (dernière valeur gagnante) au lieu de les
empiler.

### 4.1 Le rafraîchissement vient de la page (décision Q4)

Le mainteneur a choisi « pendant que la page est à l'écran ». C'est une
**divergence assumée avec la page Kodi**, qui ne sonde rien : un média center
change d'écran quand on appuie sur une touche, une radio change de morceau toute
seule, et le morceau en cours est précisément ce que l'utilisateur veut voir.

**Pourquoi ce n'est pas `DataSync`.** Le moteur de rafraîchissement partagé
(`qml/helpers/DataSync.qml`) est conçu pour « ce qu'on va chercher sur un
serveur, jamais en attendant » : sa cadence vient de `settings.dataRefreshMinutes`
(**en minutes**, une heure par défaut), il réveille **le dernier abonné d'une
clé**, et ses clés de page sont bâties par des fonctions qui refusent une clé
vide. Trois crans de trop pour un statut de radio en réseau local : une minute
est une éternité devant une page ouverte, et l'abonnancement par clé n'apporte
rien qu'une file à un seul envoi en vol n'apporte déjà. `DataSync` reste donc
hors de cette page ; si un widget est ajouté plus tard (décision Q1 : hors du
lot), la question de partager la source se reposera à ce moment-là.

**Le mécanisme retenu** :

- un **unique minuteur**, propriété de la page, qui ne tourne que pour
  **l'appareil dont la vue est affichée** ;
- une **chaîne d'un seul coup** : le cycle suivant est armé à la fin du précédent
  (pas un `Timer` à cadence fixe), pour qu'une radio lente n'empile pas les
  cycles derrière elle ;
- le cycle lit **les six scalaires utiles** (`power`, `mode`, `audio.volume`,
  `audio.mute`, `play.info.name`, `play.info.text`) : à cinq secondes, cela fait
  un peu plus d'une requête par seconde vers l'appareil. C'est l'ordre de
  grandeur observé sans incident pendant le sondage (une vingtaine de lectures à
  la suite sur les deux modèles, toutes répondues) ; l'intervalle de cinq
  secondes est une hypothèse de départ, à ajuster sur l'appareil, pas une mesure ;
- **repli** : après deux échecs consécutifs, le minuteur s'arrête et la vue
  affiche la dernière connaissance avec son horodatage (spécifications §3). Une
  pression sur Rafraîchir remet le compteur à zéro ;
- **arrêt** dès que la page n'est plus la page affichée, en quittant la vue
  commandes, et dans `Component.onDestruction`.

**La page sait qu'elle est la page affichée de la même façon que les autres :
`running: <idDeLaPage>.visible`.** C'est la tâche T4ter, et elle n'a rien inventé
ni rien eu à vérifier : la convention existe, elle est **prouvée par journal sur
l'appareil** depuis le 29 décembre 2026.

| Où | Ce qui est en place |
|---|---|
| `qml/pages/Clock.qml:53-57` | `running: clock.visible`, avec un log `DEBUG_MODE` sur `onRunningChanged` |
| `qml/pages/TvHeadend.qml:568-572` | `running: tvheadend.visible`, `triggeredOnStart: true` |
| `qml/pages/TvGuide.qml:816-820` | idem |
| `qml/pages/clock/Settings.qml:86` | le minuteur d'aperçu, même forme |

La preuve, dans `docs/work/refacto-qualite/tasks-refacto-qualite.md:512-533` :
sur l'appareil `72acb974`, `demarre` à l'arrivée sur la page et `arrete` à
15:14:00 quand la page horloge est quittée. `docs/ARCHITECTURE.md` §8.1 le résume
et en donne la raison (la ligne « Ce qu'il ne fait pas » de sa table : « la page
voisine du pager restant vivante hors écran »), corrigé le 27 décembre parce que
ces minuteurs réveillaient le fil graphique pendant un glissement. **Cité par
section et non par numéro de ligne** : `doc-line-drift.py` relit une citation d'un
document neuf comme une coordonnée de `HEAD`, et il a déplacé ici le numéro que
j'avais écrit à la main en pointer de l'arbre (mesuré le 31 décembre, `624` est
parti à `632`, une ligne de titre de section) ; un numéro dans un document qui
n'a pas de version de base est donc une erreur en attente.

Donc : **la liaison `launchermodular.currentPageItem === hifi` étudiée ici est
écartée.** Elle reposait sur une hypothèse fausse — que `visible` resterait vrai
d'une page hors champ. Le pager est un `ListView` plein écran dont les voisines
sont hors du viewport, et le journal de l'appareil dit le contraire de
l'hypothèse. Utiliser une identité d'objet en plus aurait créé un deuxième
chemin pour dire la même chose, non tenu par les trois pages existantes.
`triggeredOnStart: true` est repris lui aussi : c'est ce qui rend une heure juste
à l'arrivée sur la page au lieu d'attendre le premier cycle.

Pièges connus d'`AGENTS.md` à respecter ici, parce que ce sont exactement les
endroits où ils mordent :

- les gestionnaires du signal `requestFinished` s'écrivent `onRequestFinished: { … }`
  (Qt 5.12) — `tools/debug/connections-syntax-check.sh` ;
- ne pas lire une propriété **dérivée** de celle qu'un signal annonce dans son
  propre gestionnaire (`docs/KNOWN_ISSUES.md` §2.41) : recalculer la valeur au
  moment de la lecture ;
- les lignes de la liste des appareils sont des modèles : toute mise à jour passe
  par une copie recopiée puis réaffectée, jamais par `push`/`splice` sur une
  propriété ;
- la page ne touche **à aucun** `ListModel` racine de `Main.qml` : son état est
  le sien.

## 5. Différences entre les deux cibles maintenues

- **Qt 5.12 (20.04)** : les gestionnaires `Connections` s'écrivent
  `onSignale: { … }`, jamais `function onSignale() { … }` (`AGENTS.md`, mesuré,
  tenu par `tools/debug/connections-syntax-check.sh`). Cette page est faite de
  connexions de signaux réseau : c'est exactement là que le piège coûte cher.
- Aucun import nouveau : la page n'importe que ce que `Kodi.qml` importe déjà,
  plus `SecureStore`. Vérifié par
  `tools/debug/qml-compile-check.sh` sur les deux frameworks après un
  `clickable build`.
- Le protocole ne dépend pas du framework : c'est du HTTP. Un firmware de radio
  plus ancien (**V4.6.10** sur le Majority contre **V4.6.15**) omet en
  revanche des nœuds : la page tolère l'absence (`FS_NODE_DOES_NOT_EXIST`) en
  masquant la commande, sans journal d'erreur.

## 6. Sécurité, parce que la page parle à un réseau local

- **Le PIN est un secret** : clé de configuration nommée `password` (donc
  chiffrée par `SecureStore` via `protectSecrets`/`revealSecrets` de `Main.qml`),
  jamais de PIN en clair dans un réglage, un journal ou le texte d'une
  question. La page de réglages refuse d'enregistrer si `SecureStore.keyReady()`
  est faux, comme `qml/pages/kodi/Settings.qml`.
- **Adresse non fiable** : une IP ou un nom saisis par l'utilisateur passent
  par les mêmes garde-fous que le reste du lanceur (`qml/helpers/UrlGuard.js`
  pour ce qui ressemble à une URL) ; la page ne construit jamais une commande
  shell avec cette valeur. Le code n'est jamais transmis autrement que comme
  paramètre de requête à l'appareil configuré.
- **Réponses non fiables** : les libellés de sources et les titres viennent du
  réseau, ils sont affichés comme texte (`Label.text`), jamais interpolés dans
  du HTML ni utilisés comme nom de fichier ou commande.
- **Aucun secret remonté dans les logs** : le `pin` est masqué dans tout
  journal de debug, y compris dans la sonde (§7).
- La page n'ajoute **aucun** `policy_groups` : le lancement en HTTP est déjà
  couvert par la confinement actuel de l'application.

## 7. Vérification

Dans l'ordre, du moins coûteux au plus coûteux :

1. **`node tools/tests/run.mjs`** sur `FsApi.js` et `HiFiConfig.js` : grammaire
   des URL, analyse des corps (les cinq statuts vus sur les appareils),
   pagination par clé jusqu'à `listend`, bornes du curseur de volume à partir
   de `volumeSteps`, coalescence des demandes de volume, migration et
   robustesse de la configuration. Fixtures = les réponses **réellement reçues**
   (§1.1), recopiées dans `tools/tests/fixtures/`.
2. **`sh tools/debug/connections-syntax-check.sh`** avant chaque relecture.
3. **`toolKit/hifi/hifi-control-check.sh`** : la sonde du dépôt, dans l'esprit de
   `tools/debug/*-check.sh`. Elle prend l'IP et le code en paramètre, **écrit
   dans son propre fichier de configuration de test**, et prouve les écritures
   §1.2 en restaurant l'état lu avant : `power` (éteindre puis rallumer, avec
   accord explicite du mainteneur à chaque exécution), `mode` (passer d'une
   source à l'autre puis revenir), `mute` (aller-retour). Elle se prouve elle-même
   d'abord : un mutant de copie doit être refusé, sinon la sonde ne dit rien.
   Elle sort `exit 1` sur l'absence de rapport, comme les autres sondes.
4. **`tools/debug/qml-compile-check.sh`** sur les deux frameworks (après un
   `clickable build` du même framework).
5. **Desktop** (`clickable desktop`) **contre les deux radios réelles** : c'est
   la seule façon de voir les états hors-ligne, la rotation, les cibles
   tactiles. À ne pas vendre comme une validation sur appareil.
6. **Appareil réel** : dernier mot, à la main. `docs/UI_VALIDATION.md` est à
   cocher et à recopier dans le rapport.

## 8. Comment revérifier le protocole

Dans l'ordre de coût croissant, tous en lecture seule hors mention :

```
curl -s http://<hôte>/device                                        # l'endpoint, la version
curl -s "http://<hôte>/fsapi/GET/netRemote.sys.audio.volume?pin=<pin>"
curl -s "http://<hôte>/fsapi/LIST_GET_NEXT/netRemote.sys.caps.validModes/4294967295?pin=<pin>&maxItems=12"
curl -s "http://<hôte>/fsapi/SET/netRemote.sys.audio.volume?pin=<pin>&value=<valeur déjà en cours>"   # écriture à identique
```

La grammaire a été lue dans `/web/js/common-1.0.3.js` de l'appareil, fonction
`getUrl` ; une mise à jour de firmware peut changer cela, et le premier curl de
cette liste est ce qui le révèle.
