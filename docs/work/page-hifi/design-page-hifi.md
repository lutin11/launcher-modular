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
| `netRemote.sys.caps.validModes` | Radio Internet, Podcasts, Spotify, DAB+, FM, CD | Radio, Podcasts, Spotify, Lecteur Média, DAB+, FM | **liste des sources, libellés de l'appareil** |
| `netRemote.nav.presets` | `FS_NODE_BLOCKED` | `FS_NODE_BLOCKED` | question Q2 des spécifications |
| `netRemote.nav.caps` | `7` | `3` | capability de navigation, à décoder si Q2 = oui |

**Conséquence directe** : les listes de sources des deux appareils ne sont pas
les mêmes. La page construit ses choix à partir de la réponse, elle ne peut pas
porter de table de sources en dur.

La correspondance entre la valeur de `sys.mode` et la clé de
`validModes` est **une inférence** cohérente avec les mesures (`0` = Radio
Internet sur le TechniSat qui jouait une station internet, `4` = DAB+ sur le
Majority qui jouait France Inter en DAB+) ; elle n'est pas prouvée. La page
devra la vérifier sur l'appareil, et en attendant afficher la source par son
libellé seulement si la clé est bien présente dans la liste lue.

### 1.2 Écrire : ce qui est prouvé, ce qui ne l'est pas

Prouvé : `SET/netRemote.sys.audio.volume?pin=…&value=<valeur déjà en cours>` →
`FS_OK` sur les deux, valeur relue inchangée. C'est la seule écriture testée,
exprès : elle ne changeait rien d'audible.

**Non prouvé** : `SET/netRemote.sys.power`, `SET/netRemote.sys.mode`,
`SET/netRemote.sys.audio.mute`. Elles suivent la même grammaire, mais rien ne
les garantit. La première tâche de codage est donc une **sonde d'écriture**
(§7), qui les teste une par une, avec remise de l'état antérieur, sur les deux
appareils. Aucun code de la page n'est écrit « pour » une commande non sondée.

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
tools/debug/hifi-control-check.sh   sonde d'appareil (cf. §7)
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
3. **`tools/debug/hifi-control-check.sh`** : la sonde du dépôt, dans l'esprit de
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
