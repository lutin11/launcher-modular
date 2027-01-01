# Avancement — page Télécommande Hi-Fi

**Fonctionnalité** : `page-hifi`. Journal : décisions du mainteneur, mesures,
impasses. Daté, dans l'ordre.

## 2026-12-30 — la demande arrive comme une question de faisabilité

Le mainteneur demande si une page de contrôle à distance de matériel Hi-Fi est
implémentable, puis précise le matériel : **Majority Quadriga** et **TechniSat
DIGITRADIO 143 CD**. Aucun code n'a été écrit ce jour : la journée a porté sur
la vérification du protocole, puis sur ce dossier de chantier.

**Ce que la lecture du dépôt répondait avant toute mesure** : la page Kodi est
déjà une télécommande d'équipement du salon (`qml/pages/Kodi.qml`, JSON-RPC par
`NetworkHelper.sendRequest`, `kodi/RemoteKey.qml` pour les touches,
`kodi/InstanceList.qml` pour les instances). Toute la question était donc de
savoir si ce matériel-là se pilote en HTTP, ou non.

## 2026-12-30 — ce que la documentation publique ne pouvait pas répondre

`github.com` (recherche de dépôts) mène à trois projets « CONEXUS » pour
Frontier Silicon, et l'intégration Home Assistant `frontier_silicon` + sa
dépendance `wlcrs/python-afsapi` décrivent une API AFS **en HTTP**. Rien en
revanche pour le Majority Quadriga : ni document constructeur, ni dépôt. Le
moteur de recherche utilisé pendant la session était dégradé (CAPTCHA,
résultats hors sujet), donc l'absence de preuve publique n'était pas une preuve
d'absence.

Décision : **mesurer sur le réseau local du mainteneur**, avec des requêtes de
lecture seule, après son accord (les deux adresses IP ont été fournies par lui).

## 2026-12-30 — quatre sondes, et ce que chacune a appris

Les scripts de sondage ont été écrits dans `/tmp/opencode/` (outillage de
session, hors dépôt). Leur contenu utile est recopié dans
`design-page-hifi.md` §8 pour qu'on puisse revérifier sans les retrouver.

1. **`hifi-probe.sh`** (lecture seule : GET, scan TCP connect, `M-SEARCH` SSDP) :
   **les deux appareils sont des Frontier Silicon** `FS2340`, avec
   `<webfsapi>http://<hôte>:80/fsapi</webfsapi>`. Ports ouverts sur les deux :
   80 et 8080. `1900` fermé, **et le SSDP du réseau ne répond rien** → pas de
   découverte automatique possible, la configuration se fait par adresse saisie.
   8080 est un `Intel MicroStack` (serveur multimédia), redirigé vers
   `/web/index.html` : ignoré.
2. **`hifi-fsapi-probe.sh`** : `CREATE_SESSION?pin=1234` renvoie un `sessionId`
   sur les deux (donc le code d'usine est bon), mais **tous les nœuds répondent
   `404`** avec la grammaire de `python-afsapi` (nœud nu). Le premier réflexe
   eût été de conclure « API non exposée » : il restait une hypothèse de forme
   d'URL.
3. **`hifi-fsapi-probe2.sh`** : une grille de dix formes d'URL avec leur code
   HTTP, plus le téléchargement des fichiers JS de l'application web de la
   radio. Résolu à la ligne : `GET/<nœud>` répond **200 et la valeur réelle**.
   Et le code d'appel du constructeur, `getUrl`, donne la grammaire complète :
   `/fsapi/<operation>/<node>[/<key>]`, avec les verbes `GET`, `SET`, `LIST_GET`,
   `LIST_GET_NEXT`, `LIST_SET`. Leçon consignée : **sur du matériel non documenté,
   l'application web de l'appareil est la documentation**, elle est dans
   l'appareil et elle est à jour de son firmware.
4. **`hifi-fsapi-probe3.sh`** puis **`probe4.sh`** : inventaire des nœuds (le
   tableau de `design-page-hifi.md` §1.1), puis le `sid`, les listes et
   l'écriture.

## 2026-12-30 — trois décisions prises à partir des mesures

- **Pas de C++.** Tout est du HTTP GET : `NetworkHelper` suffit, la phase
  « petit plugin `QTcpSocket` » envisagée un temps est annulée, de même que la
  phase « découverte UDP/SSDP » (rendue impossible par la sonde 1).
- **Pas de gestion de session.** La lecture et l'écriture marchent avec le seul
  `pin`. Ouvrir des sessions, les horodater, les recréer sur `404` serait du
  code pour rien.
- **Pas d'`XmlListModel`.** Le module n'est pas garanti sur la cible (l'existence
  de `Platform.hasXmlListModelModule` le prouve) et les réponses tiennent en une
  ligne plate : deux expressions régulières dans un `.js` sans état, testées dans
  le harnais Node. C'est aussi ce qui garde la moitié intéressante de la page
  vérifiable sans radio.

## 2026-12-30 — deux pièges évités pendant le sondage

À consigner parce qu'ils se reproduiront au prochain matériel :

- la première version de la sonde d'écriture testait « SET d'une valeur hors
  bornes » : **si le firmware tronque au lieu de refuser, le volume part au
  max** dans le salon. Test retiré avant exécution ; la page se bornera de toute
  façon sur les 33 crans annoncés par `caps.volumeSteps`.
- la même sonde envoyait un `value=0` pour tester une écriture sans `sid` :
  **cela coupe le son de la radio**, ce à quoi le mainteneur n'avait pas
  consenti (il avait accepté une écriture *à identique*). Remplacé par un SET de
  la valeur courante, sans `sid`, puis avec. Leçon : une sonde relue **avant**
  d'être lancée sur du matériel qui fait du bruit n'est pas du temps perdu.

## 2026-12-30 — l'état réel des preuves (à ne pas lire comme « tout est sûr »)

**Prouvé sur les deux appareils** : lecture de tous les nœuds scalaires du
tableau §1.1, nom réel de l'appareil, `radioId` stable, liste des sources avec
ses libellés (différente d'un modèle à l'autre), morceau en cours, 33 crans de
volume, écriture à identique acceptée (`FS_OK`, valeur relue inchangée),
`pin` suffisant sans `sid`.

**Non prouvé** *(cette ligne est dépassée : l'entrée « le feu vert est donné, la
sonde tourne » plus bas a tranché, voir `design-page-hifi.md` §1.2)* :
`SET/power`, `SET/mode`, `SET/mute` (même grammaire, aucune
garantie) → tâche T3. `nav.presets` → `FS_NODE_BLOCKED` sur les deux : la
commande qui débloque la navigation (`nav.caps`, valeur `7` et `3` lues) reste à
décoder, c'est la question Q2. L'association entre la valeur de `sys.mode` et la
clé d'une source dans `validModes` est **une inférence** cohérente avec les
mesures, pas un fait établi.

**Jamais atteignable ici** : le rendu sur l'appareil, et le comportement d'un
firmware qui omet un nœud (le Majority est en `V4.6.10`, le TechniSat en
`V4.6.15`).

## 2026-12-30 — ouverture du dossier

Création de `docs/work/page-hifi/` avec ses quatre fichiers. Le code attend :
les questions Q1–Q4 des spécifications, et l'autorisation de la sonde d'écriture
(T0 de `tasks-page-hifi.md`).

## 2026-12-30 — les quatre réponses du mainteneur arrivent

> 1 page seule
> 2 essayer
> 2 au moins 2
> 4 pendant que la page est à l'écran
> 5 à mon feu vert

Traduit en décisions de conception, avec ce que chacune coûte :

- **Q1 « page seule »** — aucun widget. Contrepartie : la station en cours doit
  être lisible **dans** la page, elle n'est plus un détail d'appoint.
- **Q2 « essayer »** — les préréglages entrent dans le lot, mais conditionnés à
  une expérience (design §1.3, tâche T4bis). L'expérience est bornée exprès : un
  seul appareil, remise de `nav.caps` à sa valeur lue avant chaque pas,
  **aucun** nœud de réseau effleuré (`setSSID`, `setPassphrase` sont dans la même
  API, manipulés par l'appli web du constructeur avec un RSA — hors de question
  d'y toucher pour débloquer une liste de stations). Un échec est une issue
  prévue et consignée, pas une dette cachée.
- **Q3 « au moins 2 »** — la liste des appareils cesse d'être une politesse : une
  vue n'interroge et ne commande que son appareil, et ce cas doit être testé, pas
  supposé.
- **Q4 « pendant que la page est à l'écran »** — la plus coûteuse des quatre,
  traitée en design §4.1 : voir les deux points ci-dessous.
- **cinquième point, « à mon feu vert »** — la sonde d'écriture n'est pas
  lancée. Comme Q2 et Q4 reposent toutes deux sur des écritures non prouvées,
  **c'est ce feu vert qui débloque le code**, pas une formalité. Il porte sur les
  tâches T3 et T4bis.

## 2026-12-30 — deux conséquences de Q4 qu'il fallait écrire plutôt que deviner

**`DataSync` n'est pas l'outil de ce rafraîchissement.** Le moteur partagé du
lanceur (`qml/helpers/DataSync.qml`) est bâti pour « ce qu'on va chercher sur un
serveur, jamais en attendant » : sa cadence vient de `settings.dataRefreshMinutes`
(**des minutes**, une heure par défaut), il réveille le dernier abonné d'une clé,
et ses clés refusent le vide. Une minute devant une page ouverte est une
éternité, et l'abonnement par clé n'apporte rien qu'une file à un seul envoi en vol
n'apporte déjà. Le rafraîchissement de cette page reste donc **un minuteur
propre à la page**, en chaîne d'un seul coup, avec repli après deux échecs.
Décision à réexaminer seulement si un widget apparaît un jour (ce que Q1 écarte).

**La page ne sait pas, aujourd'hui, qu'elle est la page affichée.** *(Paragraphe
dépassé : la réponse était dans le dépôt, voir l'entrée « T4ter : la réponse
existait déjà » plus bas.)* C'est le
préalable technique de Q4, et **je ne l'ai pas mesuré** : le delegate du pager
crée les pages voisines (`active: displayDistance <= 1 || keepAlive`) et `visible`
ne distingue pas une page hors champ d'une page regardée. La piste retenue
(`launchermodular.currentPageItem === page`) devient la tâche T4ter, à valider
sur desktop **avant** d'écrire le minuteur : si la liaison ne se refait pas, la
page sonderait les deux radios pour quelqu'un qui la regarde de profil, ce qui
est exactement l'inverse de la décision.

Noté au passage : **cette page diverge de la page Kodi**, qui ne sonde rien et
n'agit que sur le tap. La divergence est délibérée (une radio change de morceau
toute seule, un média center non), mais elle est écrite ici pour que personne ne
la corrige « par cohérence ».

## 2026-12-30 — le feu vert est donné, la sonde tourne (10 à 15 minutes annoncées)

> ok, pour les mn
> 15mn

Interprété comme l'autorisation des écritures sur les deux appareils, exécutée
immédiatement. La sonde est écrite **dans le dépôt** (`toolKit/hifi/hifi-control-check.sh`,
tâche T3), avec trois garde-fous (`--allow-sources`, `--allow-power`,
`--allow-nav`) : sans eux elle ne fait que lire, donc elle reste utilisable sans
faire de bruit. Vérifié avant de l'écrire : le job `verify` de
`.github/workflows/main.yml` ne cite que des scripts nommément désignés, aucune
boucle sur `tools/debug/`, donc cette sonde d'état-changeant ne partira pas
toute seule en CI.

**Résultats** (détaillés dans `design-page-hifi.md` §1.2, §1.3, §1.4) :

- `SET/mute` aller et retour en `FS_OK` **sur les deux** ;
- `SET/mode` appliqué et relu sur **10 sources sur 10** au Majority, **7 sur 8**
  au TechniSat — **l'entrée « Line in » du TechniSat refuse**, alors que le nœud
  la dit `selectable=1` ;
- `SET/power` mesuré sur le Majority : **2 s** pour s'éteindre, **3 s** pour
  s'allumer (le nœud suit immédiatement ; le son, lui, n'était pas nécessairement
  revenu à ce moment-là) ;
- `nav.caps` **se lit mais ne s'écrit pas** (`FS_NODE_DOES_NOT_EXIST` en
  écriture, valeur inchangée vérifiée après coup) ; les préréglages restent
  **inaccessibles par les six voies essayées**, y compris l'écriture directe de
  `selectPreset`, refusée sans changer la station. **Ils sortent du lot.**
- les tables de sources sont **différentes des deux côtés, et les mêmes numéros
  ne désignent pas la même chose** (clé 4 = DAB+ chez l'un, FM chez l'autre) :
  c'est ce qui ferme définitivement la porte à une table de sources en dur.

## 2026-12-30 — deux choses apprises pendant la sonde qui ne sont pas neutres

**Le volume bouge entre deux lectures.** Il a été lu 6 puis 9 sur le Majority, 3
puis 13 sur le TechniSat, sans que la sonde écrive jamais le volume : la
télécommande physique a servi entre les passages. Conséquence écrite dans les
spécifications §2.2 : **toute écriture de volume part de la valeur relue**, sinon
la page écrase un réglage que l'utilisateur vient de faire sans le savoir.

**Les deux radios se mettent en veille seules**, sans minuteur d'arrêt réglé
(`sys.sleep` lu à `0`) : elles ont été trouvées endormies à plusieurs reprises
dans la session. « Ouvrir la page sur un appareil endormi » n'est pas un cas
limite, c'est l'état normal de la maison.

## 2026-12-30 — une erreur dans ma sonde, repérée et corrigée en cours de route

Le garde-fou du test d'alimentation exigeait `power=1` pour s'exécuter, au motif
« radio déjà allumée ». Résultat : sur les deux premières exécutions, les radios
étaient en veille et **le test d'alimentation ne s'est pas déroulé**, avec un
message qui donnait l'impression contraire. Corrigé depuis : la section
d'alimentation sait maintenant partir de la veille, et c'est elle qui a mesuré
les 2 s / 3 s. Leçon à écrire quelque part : **un garde-fou qui refuse en silence
est pire qu'une sonde qui échoue**, parce qu'il produit un « non testé » qui
ressemble à un « testé et conforme ».

Il en reste une à solder, ouverte en tâche **T3bis** : cette sonde n'a pas encore
montré qu'elle sait échouer (les autres sondes du dépôt sont livrées avec la
preuve qu'elles refusent une copie faussée). Tant que ce n'est pas fait, un
« tout OK » de cette sonde vaut moins que les mêmes mots ailleurs.

## 2026-12-30 — l'état dans lequel les appareils ont été laissés

Relu après la dernière écriture, pour que ce ne soit pas une supposition :

- **Majority Quadriga** : allumé, source DAB+, volume 9, non muet, France Inter —
  soit exactement ce qui avait été lu avant les écritures ;
- **TechniSat DIGITRADIO 143 CD** : en veille (son état de départ), source Radio
  Internet, non muet, **volume 12 là où la sonde avait lu 13**. Cette différence
  d'un cran, **la sonde ne l'a pas écrite** — elle n'a jamais touché le volume du
  TechniSat. Elle vient soit de la télécommande physique, soit de l'appareil lui-même
  en passant en veille. Je n'ai pas de mesure qui départage, et je ne l'invente pas.

## 2026-12-30 (nuit) — le code est écrit ; ce qui est prouvé, ce qui ne l'est pas

Sont en place : `qml/pages/HiFi.qml`, `qml/pages/hifi/{FsApi.js,HiFiConfig.js,
InstanceList.qml,Settings.qml}` avec ses `assets/`, l'entrée de `qml/PagesSetup.qml`,
les 20 fixtures réelles et les deux suites de tests. Sont cochées, avec ce qu'elles
ont réellement produit : T1 à T15, T16, T17, T19, T23 à T26.

**T3bis est soldée, et c'est la mesure du jour.** La sonde d'écriture a été lancée
contre quatre copies locales (une `http.server` Python sur `127.0.0.1`, grammaire
fsapi reproduite d'après §1.1, hors dépôt) :

| copie | ce qu'elle imite | résultat |
|---|---|---|
| fidèle | toute écriture déplace la relecture | 4 vérifications, **0 FAIL**, `exit 0` |
| `mode` entêté | `SET/mode` répond `FS_OK`, la relecture ne bouge pas | « au moins une source change » **FAIL**, `exit 1` |
| `mute` entêté | idem, sur le muet | « `SET mute=1` est lu 1 » **FAIL**, `exit 1` |
| 403 partout | le comportement mesuré d'un mauvais code (§1.1) | refuse de conclure, `exit 1` |
| `/device` en 404 | ce n'est pas cette API | « endpoint fsapi ABSENT », `exit 1` |

La première ligne est ce qui rend les quatre autres utiles : sans une copie qui
**passe**, quatre échecs ne prouvent pas la sonde, ils prouvent le harnais. Contrôle
fait au passage : aucun des cinq journaux produits ne porte `pin=<code>`.

## 2026-12-30 (nuit) — une décision de code qu'aucun test ne couvre

Un HTTP `200` dont le corps ne porte **aucun** `<status>` compte comme un échec. C'est
la forme d'une page d'erreur HTML de ces firmwares (§1.1) : la compter bonne laisserait
une box qui répond à la place de la radio garder le moteur de rafraîchissement vivant
en croyant piloter quelqu'un. **Aucune fixture ne couvre ce cas** — les deux radios
n'ont jamais répondu ainsi — donc la règle vit dans la page et non dans `FsApi.parse`,
et elle n'est pas vérifiable par le harnais node. Ce choix précis n'a pas de preuve
automatisée, seulement la mesure §1.1 : c'est écrit ici pour que ce ne soit pas un
silence.

## 2026-12-30 (nuit) — trois écarts assumés, tracés pour n'être pas « corrigés par cohérence »

1. **Pas de helper JS pour la coalescence des volumes** : trois propriétés dans la
   page (`pendingStep`, `pendingDelta`, la valeur visée au départ). Un module pur de
   plus n'aurait rien rendu de vérifiable, la QML de la page n'étant atteinte par
   aucune sonde existante.
2. **`radioId` n'est pas dans le modèle persisté** : c'est une information relue de
   l'appareil, pas un réglage. Le stocker ferait croire qu'il survit à un changement
   d'appareil, et une adresse qui pointe aujourd'hui sur une autre radio mériterait
   un `radioId` volé à la première.
3. **Pas d'entrée dans `PageRequirements.js`** : cette table répond « quels modules
   QML extérieurs à `plugins/` cette page importe-t-elle », et elle n'en importe
   aucun. Un appareil non configuré est un réglage à faire, pas une capacité absente
   de l'image ; ouvrir un état « il te manque quelque chose » sur ce motif ferait
   dire à la page qu'un module manque alors que tout est là.

## 2026-12-31 — où en est la vérification, en quatre mots

Vert et réellement lancé : `node tools/tests/run.mjs` (275/275),
`sh tools/debug/connections-syntax-check.sh`, `sh tools/debug/doc-line-check.sh`
(714 références, toutes justes), `python3 tools/debug/doc-line-drift.py --apply`
(26 citations repositionnées — cinq lignes ajoutées dans `qml/PagesSetup.qml` ont
décalé des documents d'un autre chantier — puis une seconde passe qui demande 0
déplacement).

**Jamais lancé** : `clickable build`, `tools/debug/qml-compile-check.sh`, le desktop
contre les deux radios, l'appareil (cases T18, T20, T21, T22). Ces cases disent ceci :
**rien dans ce dépôt n'a encore dit que `qml/pages/HiFi.qml` se charge**. Le `qmllint`
Qt 6 de la machine hôte vérifie la syntaxe des trois fichiers neufs (aucune erreur ;
`Settings.qml` équilibré, contrôle d'accolades appariées), mais il ne résout ni
`Lomiri.Components` ni `NetworkHelper` — `qml/pages/Kodi.qml`, qui tourne pourtant sur
l'appareil, lui rend 284 warnings. Son verdict ne porte donc pas sur les noms d'icônes
(`go-previous`, `reload`, `system-settings-symbolic`, `delete`, `help`, chacun déjà
utilisé ailleurs dans l'application, de quatre à onze fichiers) ni sur
`Theme.palette.normal.negative` (cinq fichiers existants).

Ce qui reste **incertain** après relecture, et ce que j'ai changé pour ne pas laisser
le doute courir : `property long lastSeen` est devenu `property real` — `long` n'est
pas un type de base QML que je puisse attester sur Qt 5.12, et un `double` tient une
horodatation en millisecondes sans perte (`int`, lui, déborderait). La largeur du
curseur de volume retirait deux écarts là où sa ligne en contient trois (quatre
éléments : touche −, curseur, touche +, étiquette) ; elle rend maintenant
`parent.width - 2 * gu(6) - gu(5) - 3 * gu(1)`, la même écriture que l'`Item { id:
volumeSlider }` de la ligne de volume de `qml/pages/Kodi.qml`, qui tourne sur
l'appareil. La ligne d'état garde `height: units.gu(4)` avec `wrapMode` et
`maximumLineCount: 2`, c'est-à-dire le patron du `Label { id: statusLabel }` de ce
même fichier : deux phrases de deux lignes y tiennent, et ce n'est pas ici que je
change ce contrôle. **Ces trois points ne sont pas vérifiés à l'écran**, seulement à
la lecture : T20 les regardera. (Pas de numéro de ligne pour `Kodi.qml` ici : ce
fichier est modifié dans l'arbre, et un document neuf n'a pas de version de base —
combiner les deux trompe `doc-line-drift.py`, mesuré plus haut dans la journée.)

## 2026-12-31 — l'icône de page était contre la règle, et la règle a été vérifiée

`docs/UI_VALIDATION.md` §6 impose à un asset SVG neuf **une seule couleur plate**, le
gabarit `96×96` en `#808080`, **sans `<text>` ni dégradé** (QtSvg ne les rend pas et
dessine un point d'interrogation). L'`assets/icon.svg` que j'avais écrit portait **trois**
couleurs (`#808080`, `#AEA79F`, `#E95420` pour le bouton et l'antenne). Il est réécrit
d'une seule couleur, le dessin inchangé. La raison n'est pas esthétique : les icônes de
page sont chargées comme `Image.source` et **teintées par l'application**, donc une
couleur de plus n'apparaîtrait que là où rien ne teint.

Contrôle fait hors de l'application, comme l'exige la même ligne : rastérisation à 192 px
puis teinte simulée sur le canal alpha (`magick -fill … -colorize 100`) posée sur fond
sombre. Les trois rendus (gris, blanc, orange) rendent le même silhouette lisible :
corps, grille, bouton, trois présélections, antenne.

**Une contradiction répérée, signalée et non corrigée** : `qml/pages/today/assets/icon.svg`
porte deux couleurs (`#AEA79F` et `#E95420`), ce que la ligne 303 de
`docs/UI_VALIDATION.md` refuse à un asset neuf. `qml/pages/kodi/assets/icon.svg`, lui, est
bien d'un seul `#808080`. Je ne touche pas à l'icône d'« Aujourd'hui » — hors périmètre, et
je n'ai pas mesuré ce que la teinte de l'application en fait.

## 2026-12-31 — un défaut trouvé en relisant la page, et son correctif

`openInstance()` ne vidait pas la file. Concrètement : tapé sur une **deuxième** rangée
pendant qu'une commande de la première était encore en vol, les requêtes restées dans la
file partaient quand même, **et leurs réponses écrivaient l'état de la radio B à partir
des réponses de la radio A** (volume, station, source). Même classe de défaut côté
réglages : `onConfigRevisionChanged` relit bien la liste, mais `base` — l'endpoint lu sur
l'appareil — restait celui de l'**ancienne adresse**, donc une IP corrigée n'était pas
appliquée avant de sortir et revenir.

Correctif, à un seul endroit : une **génération** (`property int epoch`) que chaque job
porte au moment où il est envoyé ; la réponse d'une génération plus ancienne est **jetée**
sans appeler son callback (`pump()`, `qml/pages/HiFi.qml`). `resetTransport()` centralise
ce qui appartient à l'appareil qu'on ne montre plus (file, génération, intentions de
volume, minuteurs de relecture), et `openInstance()` / `closeControls()` l'appellent tous
les deux. `boundHost` enregistre l'adresse sur laquelle le transport est lié ;
`reloadInstances()` compare et **redémarre la découverte** si l'adresse affichée a changé
 sous les yeux de l'utilisateur, ou ferme la vue si l'appareil a été supprimé.

Ce n'est pas une mesure : c'est de la lecture de code, sans preuve possible ici.
`NetworkHelper` répond toujours (status 0 pour une radio morte, deadline de 30 s dans
`plugins/NetworkHelper/networkhelper.cpp`), donc une réponse finit toujours par arriver et
la file ne reste jamais bloquée sur un job jeté. Ce que le correctif change se vérifiera à
T20 : enchaîner deux appareils vite, et changer une adresse pendant que les commandes sont
ouvertes. Le minuteur de rafraîchissement n'avait pas besoin de ce traitement :
`onPollAllowedChanged` l'arrête déjà dès que `showControls` passe à faux.

## 2026-12-31 — la page tourne sur l'appareil ; trois retours, une sonde neuve

Le mainteneur confirme que la page fonctionne sur son smartphone, avec une capture de
la modale des sources. C'est la première validation hors papier du chantier. Trois
choses en sortent.

**Le bouton « Annuler » n'était pas mal ordonné, il était recouvert.** La capture montre
« Annuler » posé sur les lignes « Bluetooth » et « CD », et la liste qui continue sous
lui. Mon hypothèse de lecture (le `Dialog` rangerait ses enfants dans un ordre que la
page ne maîtrise pas) était **fausse**, et la source du composant le dit : son
`default property alias contents: contentsColumn.data` fait des enfants déclarés une
`Column`, l'ordre suit donc la déclaration. (Le fichier est
`Lomiri/Components/Popups/1.3/Dialog.qml` dans l'image, hors dépôt : **cité sans numéro
de ligne**, `doc-line-check.sh` refusant justement une coordonnée qu'il ne peut pas
résoudre dans l'arbre — mesuré à l'instant, exit 1 tant que le numéro y figurait.)
Ce qui s'est passé est ailleurs : mon `Flickable` ne
demandait pas `clip`, et un `Flickable` non rogné **peint son contenu au-delà de sa
boîte**. La colonne plaçait le bouton sous une boîte plus courte que son contenu, et les
lignes venaient dessiner par-dessus. Correctif : un seul enfant à la modale, un `Item`
de hauteur bornée, la liste ancrée au-dessus du bouton, `clip: true`.

J'ai **essayé de mesurer** cette mise en page plutôt que de l'affirmer : `lm-demo` a
`xvfb-run` et `qmlscene`, mais le premier rendu d'un `Button` Lomiri imprime
`w=80 h=32` puis le processus meurt — la limite consignée dans `AGENTS.md`
(`UCLomiriShape::updatePaintNode` sans contexte GL) vaut aussi sous Xvfb. La sonde de
mise en page est donc impossible hors appareil : **T27 et T28 sont à revérifier sur le
téléphone**, et c'est le seul endroit où ils peuvent l'être.

**Rendu du volume : oui, et voici ce que ça coûte.** Le nombre et le curseur suivent
maintenant le geste, au lieu d'attendre la fusion de 400 ms, l'écriture et sa relecture.
Au passage un défaut inverse était là : rien n'empêchait un cycle de lecture (5 s) de
ramener la valeur **pendant** la glissade ; `volumeHeld` (doigt posé, ou intention pas
encore écrite) l'interdit, y compris à la relecture qui suit notre propre écriture.
Le coût assumé : si l'appareil refuse l'écriture, le nombre montré un instant n'était
pas le sien, corrigé à la relecture suivante. Sans mesure ici, mais le chemin est écrit
dans la page, pas dans une supposition.

**Les deux questions restent entières, et aucune ne se décide en codant.** « Un clavier
de mémoires 1 à 10 » et « une image de ce qui est lu » dépendent de ce que les appareils
exposent. Sans le code, ils répondent `403 Error` sur `play.info` comme sur `nav` (mesuré
ce 31 décembre, le code était vide). J'ai donc écrit `toolKit/hifi/hifi-nodes-check.sh`,
**lecture seule** : il énumère les arbres par pages et rend les noms que l'appareil
connaît, en cherchant ce qui ressemble à une mémoire ou à une image. Ce qui est mesuré
sur elle, pas sur les radios :

| copie visée | résultat |
|---|---|
| fausse radio fidèle | noms extraits (`text visible selectable`), **exit 0** |
| même copie, code refusé (`403`) | **exit 1** — « la sonde n'a rien vu parce que le code a été refusé » |
| `/device` sans `webfsapi` | **exit 1** — « endpoint fsapi ABSENT » |
| octets réels de `list-validmodes-majority.xml` | extraction rend `id label modetype selectable streamable` |

La ligne « code refusé » est la raison d'être de ces trois contrôles : sans elle, un
mauvais code se lirait comme « cet appareil n'a ni image ni mémoire », qui est une
affirmation inventée. Le code n'apparaît dans aucun des journaux produits (0 occurrence
de `pin=<code>`). Sur ce que la session d'hier a déjà mesuré, une chose est sûre côté
mémoires : `nav.action.selectPreset` écrit répond `FS_NODE_BLOCKED` sur les deux
modèles et `nav.presets` est bloqué dans les trois sources (§1.3). Une voie n'a pas
été tentée, `nav.presetId` : l'inventaire la nommera ou dira qu'elle n'existe pas.

Un point que la capture réglait sans qu'on le demande : le titre est déjà affiché — la
page montre `play.info.name` en gras et `play.info.text` en dessous, ce qui sur le
Majority en DAB+ donne bien « FRANCE INTER » et la ligne de texte du diffusionneur.
La question n'est donc pas « afficher le titre » mais **ce que l'appareil donne au-delà
de ces deux lignes**, et s'il donne une image.

## 2026-12-31 (matin) — les sondes tournent sur les deux postes : une idée meurt, une réponse arrive

Le mainteneur a lancé `toolKit/hifi/hifi-nodes-check.sh` sur les deux radios. Les journaux sont
clairs et **le code est accepté** (plus aucun `403`) : en revanche les quatre arbres
parcourus — `netRemote.play`, `netRemote.nav`, `netRemote.display`,
`netRemote.sys.caps` — répondent **`FS_NODE_DOES_NOT_EXIST` sur les deux postes**.
`LIST_GET_NEXT` ne parcourt donc **pas** un conteneur : il ne marche que sur une liste
(`sys.caps.validModes`, `nav.presets). **L'idée même d'énumérer l'appareil est morte
ce matin**, et il faut l'écrire au lieu de la faire semblant de réussir : cette API ne
se découvre pas elle-même.

La source d'inventaire qui existe vraiment, c'est **le JavaScript que l'appareil sert**.
Chemin vérifié : `/web/index.html` référence `common-1.0.3.js` en relatif, donc
`/web/common-1.0.3.js` (la page du fabricant sert une arborescence `/web/` ; un `GET`
sur `/web/js/common-1.0.3.js_` répond 404). 99 302 octets sur le TechniSat, 99 303 sur
le Majority. Ce que j'y cherche, et ce que j'y trouve :

* **image** : zéro occurrence de `graphic`, `slide`, `album`, `cover`, `artwork`,
  `<img`, `.png`, `.jpg`. Le constructeur n'affiche aucune image de la lecture, et son
  script ne contient **aucun** nœud `netRemote.play.*`. La réponse à « une image
  programme » est donc non, et elle vient du fabricant, pas d'une absence de chance côté
  sonde.
* **mémoires** : sa page « Presets » fait `read nav.caps` → **`set nav.state 1`**
  (commentaire du fabricant, « Ensure that the navigation nodes are enabled ») →
  `listGetNext nav.presets` → choisir = `set nav.action.selectPreset` avec un index
  **de base 0**. Et deux bits de `nav.caps` décident : `& 0x2` le mode a des
  préréglages, `& 0x4` on peut les réécrire.

**Cela infirme une conclusion d'hier, et c'est le point à retenir du jour.** J'avais écrit
`nav.action.selectPreset` et récolté `FS_NODE_BLOCKED`, ce que le tableau de §1.3
présentait comme « le blocage n'est pas levable ». Hier, **je n'avais pas armé
`nav.state`** — l'étape que le fabricant place avant. Mon « hors de question d'armer la
navigation à l'aveugle » était une décision de prudence légitime, mais elle n'était pas
une mesure, et le tableau la laissait lire comme une preuve. La voie est peut-être
ouverte ; le savoir est une écriture (T31), donc un feu vert.

Deux choses faites en conséquence, sans rien promettre :

1. la sonde a un mode **`--play`** : une liste de noms candidats, un GET chacun, la
   réponse de l'appareil en sortie, et l'origine marquée — `connu` (lu dans le
   JavaScript du fabricant) ou `inconnu` (nom de la même famille, hypothèse assumée).
   Contrôles mesurés sur la fausse radio : copie fidèle **exit 0** avec les statuts rendus
   par l'appareil, mauvais code **exit 1** (« elle ne peut pas dire que ces nœuds
   n'existent pas »), journal sans `pin=<code>` (0 occurrence). Au passage, la première
   exécution a cassé sur un `printf '  %-6 '` sans caractère de conversion : **une sonde
   qu'on ne lance pas n'apprend rien**, même sur une erreur de frappe.
2. `design-page-hifi.md` §1.3 porte maintenant la séquence du fabricant, le bit `0x2`,
   la base 0, et l'aveu ci-dessus, à côté du tableau d'hier plutôt qu'en remplacement :
   les six mesures d'hier restent vraies, c'est la conclusion qui ne l'était pas.

## 2026-12-31 (midi) — le `--play` répond sur les deux postes : une question fermée, une réduite

Le mainteneur a lancé le mode candidats sur les deux radios. Le code est accepté, et les
deux postes rendent **la même table**, ce qui vaut davantage qu'une mesure isolée.

**La question de l'image est fermée, et par le négatif.** `play.info.radioText`,
`.pty`, `.frequency`, `.stationTemplate`, `.unicodeName`, `.unicodeText`,
`play.stream.bufferState` : `FS_NODE_DOES_NOT_EXIST` sur les deux. Ajouté à ce que dit
le JavaScript du fabricant (§1.3 : aucun nœud `play.*`, zéro occurrence de `graphic`,
`slide`, `cover`, `<img`, `.png`), la réponse est nette : **ces firmwares ne donnent
pas d'image de ce qui joue, et ne donnent même pas la fréquence**. Ce que la page affiche
déjà — nom en gras, texte en dessous — est la totalité de ce qui existe. La seule voie
restante serait un service externe qui associerait le nom de la station à un logo : cela
sort les stations de la maison et ajoute une dépendance, donc je ne le fais pas, et je
l'écris comme hors périmètre plutôt que comme « à faire plus tard ».

Le TechniSat répondait ces deux champs **vides** (`<c8_array></c8_array>`) pendant que le
Majority rendait « FRANCE INTER » et sa ligne de texte. Ce n'est pas un défaut à corriger :
c'est la confirmation que la page doit tenir debout sans texte, ce qu'elle fait.

**La question du clavier est réduite à une écriture.** `nav.presetId` n'existe **pas** :
il n'y a donc pas d'index simple à écrire, la voie est celle du fabricant
(`nav.action.selectPreset`, base 0). Et les deux postes étaient à **`nav.state = 0`** :
la navigation n'était pas armée au moment où la session d'hier a récolté
`FS_NODE_BLOCKED`. Le blocage d'hier est donc *cohérent avec* l'absence d'armement — pas
une preuve de voie fermée. Sur ce que j'avais écrit hier soir, je laisse les deux lectures
dans §1.3 et je ne supprime pas le tableau du 30 : les six mesures restent vraies.
`nav.caps` = **7** (TechniSat) et **3** (Majority), donc `& 0x2` levé des deux côtés :
le mode courant de chacun a des mémorisations. Savoir si l'armement suffit est T31, une
écriture, donc un feu vert.

**Ce que la sonde m'a appris sur elle-même, deux fois dans la même matinée.** D'abord
`valeur=` vide partout : la valeur est imbriquée (`<value><c8_array>…`) et je lisais sous
`<value>`. Corrigé — et la correction en a montré une deuxième, plus grave : sur une
réponse sans `<value>`, le `sed` non déclenché rendait le **statut** comme valeur, et la
sonde écrivait « la navigation est armée » pour un poste qui n'avait pas répondu. Une
erreur de ce type, sur un outil dont on lit la sortie en confiance, est exactement ce qu'une
sonde est censée ne pas produire. Les deux sont corrigées (valeur lue seulement s'il y a un
`<value>`, `(vide)` explicite, bourrage retiré), et le contrôle est redonné sur la fausse
radio rapprochée des postes réels : **exit 0** avec valeurs et bits décodés, **exit 1** sur
code refusé, journal sans le code. L'application, elle, n'avait pas le défaut : `FsApi.js`
lit la forme imbriquée et `trimDeviceText` retire le bourrage, tous deux tenus par
fixtures — ce n'est pas parce que la page est juste qu'un outil annexe l'est.

## 2026-12-31 (après-midi) — l'armement fonctionne : la feuille de mémorisations est écrite

Le mainteneur a lancé `--arm-nav` sur le Majority. **L'armement débloque la liste** :
`avant : FS_NODE_BLOCKED`, `SET nav.state=1 : FS_OK, relu = 1`, `après : FS_OK`, puis
`nav.state` rendu à 0 et relu à 0. Douze items, **clés 0 à 11**, champs `name`, `type`,
`url`. C'est la fin d'une conclusion d'hier qui n'était pas une mesure.

**Le détail qui a tout changé est dans « champs vus », pas dans « libellés ».** La sonde
n'a rendu aucun libellé, et ce n'était pas un panne : **ces firmwares appellent le champ
`name`, pas `label`**. J'avais écrit l'impression des noms de champs « au cas où » ; sans
elle, la ligne vide se lisait « la liste est vide », et j'aurais conclu qu'il n'y a rien à
afficher sur un appareil qui venait d'en donner douze. Leçon écrite dans la sonde : sur une
liste inconnue, rendre les **noms** avant les valeurs.

**Deux items portaient le même nom**, dans des ensembles DAB distincts. Un clavier « 1 à 10 »
numéroté par la page n'aurait donc pas été seulement moins lisible : il aurait pu désigner
deux stations différentes selon la position qu'on lui donne. La page montre donc **les noms
que l'appareil a rendus**, et garde **sa clé** pour choisir — la clé est la valeur à écrire,
confirmé par le code du fabricant (`data[0] - 1` sur un numéro de ligne affiché depuis 1,
donc la clé 0-based). Le besoin du mainteneur, « savoir quelle station est rappelée », est
mieux servi par une liste de noms que par dix touches muettes ; s'il préfère la grille
numérotée, le changement est dans la feuille, pas dans le protocole.

Ce que j'ai écrit, en conséquence directe de la mesure :

* `FsApi.js` : les quatre nœuds de navigation, `presets(items)` (nom bourré retiré, type
  gardé, rien inventé quand le champ `name` manque) et `modeHasPresets(caps)` ;
* la page : touche « Mémoires » **visible seulement si `nav.caps & 0x2`**, relu à chaque
  changement de source (le bit est une propriété de la source : 7 sur un poste, 3 sur
  l'autre) ; à l'ouverture, **lecture de `nav.state`, puis écriture de 1, puis** lecture des
  pages jusqu'à une page courte ou `FS_LIST_END` ; à la fermeture, **`nav.state` rendu à la
  valeur lue avant** ; le choix d'une mémorisation écrit la clé de l'appareil puis relance le
  suivi qui vérifie ce que la radio joue. La feuille **ne réécrit jamais** une mémorisation ;
* la feuille des sources et celle des mémorisations sont **le même composant**, piloté par ce
  que la page lui donne : une deuxième boîte de dialogue copiée aurait dupliqué la mise en
  page que le téléphone est en train de valider ;
* `resetTransport()` oublie mémorisations, caps et valeur à rendre : tout cela appartient à
  l'appareil qu'on ne montre plus, et rendre un `nav.state` à un appareil qu'on a quitté
  serait une écriture non demandée.

**Un défaut trouvé en relisant ma propre borne, pas sur l'appareil.** La page note « caps
jamais lu » par `-1`, et `(value & 2) !== 0` est **vrai** pour `-1` en complément à deux :
la touche « Mémoires » serait apparue avant toute réponse de la radio. `modeHasPresets`
refuse maintenant les négatifs, et le contrôle le prouve — retiré, le test échoue
(`37/38`, `true !== false`), remis, il passe. C'est le seul défaut de ce lot qui n'ait pas
été vu par un appareil : les deux autres (`valeur=` vide, statut lu comme valeur) l'avaient
été par des lancements.

Vérifications lancées : `node tools/tests/run.mjs` **281/281** (dont 38 pour la page, avec
la forme réelle des mémorisations), `qmllint` 0 erreur, `connections-syntax-check.sh` 0
handler inline, `doc-line-check.sh` exit 0, `doc-line-drift.py` 0 repositionnement.
**Jamais lancé** : `clickable build`, et rien de ce lot n'a tourné sur un téléphone. La
feuille est donc à valider sur l'appareil, avec les deux retours du matin, et il reste ses
deux feux verts : armer le TechniSat (T33), faire choisir une mémorisation (T34).

## 2026-12-31 (fin d'après-midi) — le second poste confirme, et la table est à moitié vide

Le mainteneur a armé le TechniSat : `nav.state` 0 → `SET` → relu 1 → `nav.presets` `FS_OK` →
**`nav.state` relu 0 après**, mêmes champs `name` `type` `url`. L'armement n'est donc pas une
particularité d'un firmware. T33 est fermée, et la feuille de mémorisations n'est plus
« écrite pour deux, prouvée sur un ».

**Le TechniSat a donné une mesure que le Majorité n'avait pas : 10 de ses 12 items étaient
vides** — ni nom, ni type, ni URL. C'étaient des emplacements libres, sur sa source Internet.
Sans cette mesure, j'aurais écrit une feuille de douze lignes dont dix vides. Deux décisions
en découlent, toutes deux dans le code et non dans l'interprétation : `FsApi.presets()`
**écarte** les items sans nom, et la touche affiche **le numéro de l'appareil avec le nom**
(`1 · FIP`). Les deux mémorisations nommées de ce poste portaient d'ailleurs **le même nom**,
« Radio Paradise Global Mix », sous deux URL différentes : c'est la seconde fois en deux postes
qu'une numérotation faite par la page aurait désigné deux choses différentes, et la seconde
fois qu'un numéro seul serait muet. Le mainteneur a redit le besoin — « le but du clavier
numérique, est de jouer une mémorisation » — le numéro est donc celui de la radio, affiché
à côté du nom qu'elle a donné.

**La dernière écriture du chantier a sa sonde, et elle est écrite pour ne pas servir à
l'aveugle.** `--select-preset <touche>` prend le numéro de la touche frontale, relit ce que la
radio annonce, **relit la table pour nommer ce qu'elle va écrire**, et refuse dans les deux cas
où le test ne prouverait rien : mémoire absente de la table, ou mémoire **déjà en cours
d'écoute**. Ses quatre issues sont mesurées sur la fausse radio — dont celle qui compte :
poste à liste bloquée, **exit 2 et zéro occurrence de `SET …selectPreset` dans le journal**.
Un outil qui écrit une clé qu'il ne peut pas nommer est précisément ce que ce chantier a
refusé depuis le début. Elle reste à lancer sur un poste réel : c'est T34, et c'est la seule
commande du dépôt qui change ce que la radio diffuse.

Un faux pas de mon côté, trouvé par le test que j'avais écrit pour lui : j'avais asserté que
`memoryTitle` retire le bourrage d'un nom. Il ne le fait pas, et ne doit pas le faire — le
bourrage est retiré une fois, par `presets()`. **J'ai corrigé le test, pas le code**, et le
test dit maintenant pourquoi : une deuxième fois au même endroit, c'est un deuxième endroit
à garder en step. `node tools/tests/run.mjs` **282/282**.

## 2026-12-31 (soir) — ce que le numéro affiche, et une ligne de sonde encore aveugle

Deux choses restent à écrire après le run du TechniSat, parce qu'elles sont nées en relisant ce
que j'avais posé à la suite de la mesure.

**La ligne « libellés » de `--arm-nav` était aveugle au champ que les postes emploient.** Elle ne
cherchait que `label`, qui est le nom du champ des *sources* ; sur les mémorisations les deux
postes disent `name`. Elle aurait donc rendu « aucun libellé » sur les deux, exactement le
contresens que la ligne « champs vus » avait évité le matin même. Elle lit maintenant `name` **ou**
`label`, et compte à part les **emplacements libres** : le TechniSat rend 12 items dont 10 vides, et
un « 2 libellés » sans ce compte se lirait comme une liste de deux lignes sur un poste qui a douze
cases. Mesuré sur la fausse radio refaite à la forme réelle : `libellés : FIP;Radio Paradise
Global Mix;;` et `emplacements libres dans la page : 2`. C'est la seconde fois du chantier qu'un
outil de lecture conclut « rien » là où il ne lisait pas le bon nom — la première était ma propre
`toolKit/hifi/hifi-nodes-check.sh` lisant une valeur là où elle est imbriquée.

**Ce que le numéro de la touche garantit, écrit noir sur blanc.** C'est la position dans la liste
de l'appareil (sa clé plus un), pas une numérotation inventée ici ; le code du fabricant affiche la
ligne rendue et écrit `data[0] - 1`, donc la page web du poste et cette feuille disent le même
numéro pour la même mémoire. **Mais l'ordre des touches du poste lui-même n'est pas mesuré** — ce
sera le premier coup d'œil sur l'appareil. Comme la page n'écrit que la clé rendue, une hypothèse
sur l'affichage ne peut pas faire jouer la mauvaise mémoire : le risque est de se tromper de
libellé à l'écran, pas d'agir à l'aveugle.

**Un trou de même famille, trouvé en relisant `presets()` après coup.** Elle écartait les
items dont le champ `name` était absent ou vide — mais ces firmwares bourrent tout texte à
une largeur fixe, donc un emplacement libre peut arriver comme **une rangée d'espaces**, qui
est vraie en JavaScript et qui aurait donné une ligne vide à jouer. La garde teste
maintenant le nom **après** retrait du bourrage. Le contrôle qui le dit a été écrit après le
correctif, et c'est dans cet ordre qu'il a servi : avec la garde sur le champ brut il tombe
(`38/39`), avec la garde sur le nom vidé il passe.

Vérifications relancées : `node tools/tests/run.mjs` **282/282** · `qmllint` 0 erreur ·
`connections-syntax-check.sh` 0 handler inline · `doc-line-check.sh` exit 0 ·
`doc-line-drift.py` 0 repositionnement · `sh -n` sur la sonde. Rien de nouveau lancé sur un
téléphone ni sur un poste réel.

## 2026-12-31 (fin de soirée) — la touche joue : la dernière écriture est mesurée

Le mainteneur a lancé `--select-preset 2` sur le Majority, qui jouait « FRANCE INTER ». La sonde a
nommé la mémoire d'après sa propre table (**EURADIO+**, clé 1), a écrit `SET/nav.action.selectPreset`
avec cette clé, a rendu `FS_OK`, et **la radio annonçait EURADIO+ deux secondes plus tard** ;
`nav.state` est revenu à 0 et y a été relu. La boucle complète est donc mesurée sur matériel :
armer → lister → choisir → la radio joue ce que la liste disait. Ce que je tenais du seul code du
fabricant (la clé 0-based, le nom de la table) est maintenant une observation.

**Le plus utile n'est pas la sélection, c'est le nom.** `play.info.name` reprend le nom de la
mémorisation : la page peut donc dire quelle mémoire joue sans rien deviner. **Je ne surligne pas
la ligne pour autant**, pour une raison mesurée le même jour : les deux postes portent des noms en
double, donc la comparaison marquerait deux lignes à la fois, et « la 4 et la 7 jouent » est pire
que rien. C'est écrit au `design §1.3bis` comme décision possible, à trancher par le mainteneur.

**Deux choses que la sonde ne peut pas prouver et qu'elle dit elle-même ne pas prouver** : la
touche physique du panneau (elle n'a rien pressé sur l'appareil) et l'oreille (elle constate que
la radio annonce *autre chose*, pas que c'est la station voulue). Ces deux confirmations restent
devant le poste. La première se règle en pressant la touche 2 du Majority et en lisant la ligne
marquée 2 dans la feuille.

Ce que la mesure a de plus pratique : le nom est arrivé **en une relecture, 2 s après** le `SET`.
Le suivi dont la page se sert déjà pour un changement de source est donc suffisant après un choix
de mémoire — aucun délai spécial à inventer.

T34 est fermée. Reste, dans l'ordre : la **feuille de mémorisations sur le téléphone** (format
« 3 · nom », plus les deux retours du matin), le même `--select-preset` sur le **TechniSat** si le
mainteneur veut la preuve là aussi, et trois rangements (le fixture doublon, le stage de
`qml/PagesSetup.qml`, les 64 `po/*.po` du build).

Vérifications relancées après coup : `node tools/tests/run.mjs` **282/282** · `qmllint` 0 erreur ·
`doc-line-check.sh` exit 0 · `doc-line-drift.py` 0 repositionnement. **Aucun code neuf dans ce
run** : la page écrivait déjà la clé de l'appareil, ce qui était en attente était l'observation,
pas l'écriture.

## 2026-12-31 (nuit) — le TechniSat accepte la clé sans conclure, et la feuille devient un pavé 3 × 4

Le mainteneur relance la sonde de sélection sur le **second poste** (`--select-preset 1` sur le
TechniSat) et, dans le même temps, redit le but du clavier et en donne le format : « reprendre le
layout d'une télécommande, clavier de 3 \* 4 ». Deux choses en sortent, une mesure qui ne conclut
pas et une page qui change de forme.

**La mesure.** Armement `FS_OK`, liste `FS_OK`, `SET selectPreset=0 : FS_OK`, `nav.state` rendu à
0 : la voie est la même que sur le Majority. Mais le nom annoncé reste « Radio Paradise The Globe »
sur les **16 lectures d'avant comme d'après**, pendant 30 s. En relisant le journal, je comprends
pourquoi ce run ne peut pas conclure : **les deux seules mémorisations nommées de ce poste portent
le même nom et la même URL** (`http://stream.radioparadise.com/global-320`). Aucune combinaison de
touches ne peut donc y produire un nom observable ment différent — la sonde compare un nom à un
nom, et ici les deux noms possibles sont le même. Ce qui est prouvé sur ce poste s'arrête à « la
clé est acceptée ». Le reste est pour l'oreille, ou pour un poste dont les mémorisations pointent
sur des flux différents (T36).

**Deux chiffres que j'avais écrits étaient faux, et la relecture les a corrigés.** J'avais noté
« 12 items dont 10 vides » sur le TechniSat : c'était **la taille de ma demande** (`maxItems=12`),
pas la table. Avec une demande large, le TechniSat rend **30 emplacements dont 2 nommés** et le
Majority **40 dont 9 nommés** — et **`<listend/>` est présent** quand la marche atteint la fin
vraie, alors qu'il manque quand la réponse est coupée à `maxItems`. Les deux mesures se complètent ;
la marche à suivre de la page (pages de 16, reprendre tant que la page est pleine) voit la fin sur
les deux postes. J'avais aussi écrit « deux URL distinctes » pour les deux mémorisations du
TechniSat : elles sont **identiques**. Le `design §1.3bis` porte maintenant les deux nombres.

**Le Majority a confirmé une seconde fois, en sens inverse**, dans le même journal : il jouait
`EURADIO+`, `SET selectPreset=0`, il annonce `FRANCE INTER`, et la clé 0 de sa table est nommée
« FRANCE INTER ». Le premier essai avait fait l'inverse. Écrire la clé rend la mémoire que la table
nomme, mesuré dans les deux sens.

**La feuille est maintenant un pavé.** Trois colonnes, quatre rangées — `1 2 3`, `4 5 6`,
`7 8 9`, puis `Muet` `10` `Marche/arrêt`. La dernière ligne n'est pas un ornement : c'est le
format d'une télécommande, et elle rend à la page les deux commandes que le panneau avait perdues
faute de place. Le pavé est posé par `FsApi.padTable(memories, FsApi.PAD_KEYS)`, fonction pure, et
**la touche N porte la clé N-1** — pas « la Nième mémoire qui a un nom » : un poste qui répond
« clé 2 » doit être rencontré par la touche 3. Une position que l'appareil n'a pas nommée reste une
touche et reste éteinte, comme la mémoire vide d'une radio ; ce qui déborde des dix touches est
affiché comme injoignable, jamais renuméroté pour faire tenir une clé 12 sur la touche 10.

Deux mesures d'image ont tenu lieu de maquette. D'abord, le libellé d'un `Button` Lomiri est
mesuré d'**une seule ligne** (`elide: Text.ElideRight`, `Themes/Ambiance/1.3/ButtonForeground.qml`)
: numéro et nom ne passent pas dans `text`, donc le numéro est sur la touche et le nom **dessous**,
où il s'élide sans emporter le numéro. Ensuite, les icônes du muet et de la marche/arrêt doivent
exister dans le thème réellement servi — vérifié dans l'image 24.04, thème `suru` :
`audio-volume-muted` et `system-shutdown` y sont, aucun asset n'est donc ajouté à la page.

Ce qui est vérifié : `node tools/tests/run.mjs` **285/285** (quatre contrôles pour `padTable` :
positions fixes malgré un ordre de réponse mélangé, deux mémoires du même nom qui restent deux
touches, ce qui déborde rendu part et non renuméroté, rien de rendu égale dix touches éteintes),
`qmllint` 0 erreur, `connections-syntax-check.sh` 0 handler inline, `sh -n` sur les sondes. Ce qui
ne peut pas l'être en image : le rendu (un `Button` Lomiri segfaulte sans contexte GL), donc les
hauteurs en `gu` et la place sous le clavier sont **à valider sur le téléphone**, comme le reste de
la feuille. `memoryTitle` et la liste de lignes « numéro · nom » ont été supprimés : le pavé rend
la même information, et deux lignes mortes dans le modèle pur coûtent plus qu'elles n'en valent.

## 2026-12-31 (nuit, suite) — la page ne se chargeait plus, et la feuille quitte la modale

Deux retours du mainteneur dans la même demi-heure, l'un par le journal du téléphone,
l'autre par une phrase. Les deux portent sur la même modale, écrite trois heures plus tôt.

**Le téléphone ne chargeait plus la page du tout.**

```
qml: Failed to load component: pages/HiFi.qml, error:
file:///opt/click.ubuntu.com/launchermodular.lut11/2.5.0/qml/pages/HiFi.qml:1397
Cannot assign to non-existent property "onClosed"
```

**C'est moi, et c'est la feuille des mémorisations.** Le `Dialog` portait
`onClosed: hifi.forgetMemories()`. `onClosed` est un signal du `Popup` de
**QtQuick.Controls 2**. Le `Dialog` de l'application est celui de
`Lomiri.Components.Popups` : dans l'image, `Dialog.qml` a pour racine `PopupBase`, et
`PopupBase.qml` a pour racine `OrientationHelper` — un item à états (`closed` / `opened`)
et à transitions, **sans aucun signal de fermeture**. Le téléphone refuse la ligne, et
comme c'est une affectation dans le fichier, **ce n'est pas un détail de rendu : toute la
page tombe**, plus de liste d'appareils, plus rien.

**Ce que ça dit de mon lot de vérification est la partie utile.** Faute d'une ligne,
correctif d'une ligne, et **aucun de mes contrôles locaux ne pouvait la voir** : le
`qmllint` de l'hôte n'a pas les imports Lomiri sous la main, il valide la forme, et il est
resté à 0 erreur — 0 erreur que j'ai écrit dans mon rapport. Le dépôt contient pourtant la
sonde qu'il fallait, `tools/debug/qml-compile-check.sh`, qui charge le fichier **avec les
imports de l'application résolus** dans l'image, et **je ne l'ai pas lancée** parce
qu'elle demande un arbre de build. Ce n'est donc pas l'outillage qui a manqué, c'est son
usage. Deux conséquences écrites :

* la règle est devenue une étape de `docs/UI_VALIDATION.md` §8, placée entre `qmllint` et
  le lancement desktop, avec la citation de l'erreur du téléphone et la mention que
  `Failed to load component` doit être cherché dans le journal desktop autant que
  `ReferenceError` ;
* la sonde a été lancée sur l'arbre de build tel quel (celui du build du matin, donc avec
  la ligne fautive) : **elle rend exactement le refus du téléphone**, à son numéro de ligne
  à elle — `ERREUR pages/HiFi.qml : …:1362 Cannot assign to non-existent property
  "onClosed"`. L'outillage est donc montré capable de prendre cette faute avant
  l'appareil, ce qui est la seule chose qui vaille la peine d'être consignée ici.

**La modale elle-même est parties sur une phrase du mainteneur** : « Je ne souhaite pas
que Mermorise s'affiche dans une modale, il faudrait afficher sous la ligne sources ». Le
pavé 3 × 4 est maintenant **dans le panneau**, juste sous la touche qui l'ouvre, et la
`Dialog` ne sert plus qu'aux sources. Son motif ne se discute pas : une feuille qui
recouvre le panneau cache justement ce que joue la radio, ce qui est la seule chose qui
permet de juger une touche. Le pavé prend sa place dans la `Column` de la vue commandes,
qui est déjà dans un `Flickable` : il étend le contenu faisant défiler au lieu de lutter
contre une hauteur de modale, et les touches gagnent un demi-gu de hauteur au passage.

Trois choses suivent ce déménagement, et c'est là que le travail n'était pas que du
déplacement :

* **l'armement de `nav.state` garde sa limite, sinon il la perdrait.** Cette écriture
  reste la seule que la page fasse sans qu'on le lui demande ; elle était cadrée par
  l'ouverture et la fermeture de la feuille, elle est cadrée par le pavé : la touche
  l'arme (`toggleMemories`), la retouche le rend (`forgetMemories`). Comme un pavé en ligne
  peut rester ouvert pendant que l'utilisateur quitte la page — ce qu'une modale ne laissait
  pas faire — un troisième chemin a été ajouté : `padAllowed` (`visible && showControls`,
  la règle déjà éprouvée du rafraîchissement) et son `onPadAllowedChanged`, qui rendent la
  valeur lue avant dès que la page sort de l'écran. `resetTransport` ferme aussi le pavé,
  sans écrire : rendre un armement à un appareil qu'on ne regarde plus serait une
  écriture de trop.
* **la marche sur les pages de la table s'arrête avec le pavé.** Une réponse en vol qui
  arrive après la fermeture trouvait des clés qui n'existaient plus ; la garde est en tête
  du traitement, et elle est nécessaire précisément parce qu'il n'y a plus de modale pour
  faire barrière.
* `chooserKind` a disparu (il n'y a plus deux sortes de modale), remplacé par
  `memoriesOpen` ; `chooserTitle` est « Source » sans condition ; le message « aucune
  mémorisation sur cette source » et l'avertissement « dix touches, l'appareil en a plus »
  ont suivi le pavé.

Ce qui est vérifié à cette heure : `node tools/tests/run.mjs` **285/285** (le modèle pur
n'a pas bougé — `padTable` rend les mêmes touches posées sur les mêmes clés, qu'elles
soient dans une modale ou dans le panneau), `qmllint` 0 erreur, aucun `id` dupliqué dans
le fichier — le contrôle n'est pas décoratif ici, la copie du `Grid` de la modale a laissé
un second `id: memoryPad` que le second lot de greffe a effacé, et un `id` doublon est une
erreur de compilation. Ce qui reste à faire, dans l'ordre : la sonde de compilation sur
les deux fichiers de la page (elle tourne au moment où j'écris, son résultat est consigné
ci-dessous), puis le téléphone.

**Ce que le téléphone doit juger, et rien d'autre ne le jugera** : le pavé sous la ligne
Sources, les quatre rangées atteignables, les deux icônes du thème, la touche éteinte
reconnaissable comme telle, et l'ordre des touches du poste comparé aux numéros du pavé.

### La sonde de compilation, lancée cette fois

**Mesurée** : la sonde sur l'arbre de build du matin — donc avec la ligne fautive —,
`sh tools/debug/qml-compile-check.sh pages/HiFi.qml`, image `clickable/amd64-ut24.04-1.x-amd64` :

```
ERREUR pages/HiFi.qml : …:1362 Cannot assign to non-existent property "onClosed"
1 fichier(s) ne compilant pas sur 1
```

**Le même refus que celui du téléphone, au même endroit.** Cette classe de faute est donc
prenable ici, elle ne demandait que d'être lancée : c'est écrit comme étape dans
`docs/UI_VALIDATION.md` §8, et c'est la seule chose de valeur dans cet incident.

**Mesuré une fois corrigé**, le même arbre de build avec les trois fichiers de la page
copiés dedans (`pages/HiFi.qml`, `pages/hifi/Settings.qml`, `pages/hifi/FsApi.js`), même
image :

```
OK    pages/HiFi.qml
OK    pages/hifi/Settings.qml
2 fichier(s) compilent — 0 ne compilent pas — sortie 0
```

Un lot de la sonde dure plusieurs minutes (contrôle puis fichier, chacun sous
`timeout 240`) : c'est ce qui m'a fait écrire un vert avant l'heure plus haut dans cette
page, ce que le paragraphe ci-dessus corrige. Ce que ce vert ne dit toujours pas : le
**rendu à l'écran** (un `Button` Lomiri meurt sans contexte GL, `docs/KNOWN_ISSUES.md`),
et le second cadre maintenu — `ubuntu-sdk-20.04` — réclame un arbre de build de ce cadre :
un arbre 24.04 exploré par l'image 20.04 refuse des fichiers pour une raison de
bibliothèque Qt et non de QML (`AGENTS.md`, mesure du 30 décembre). Le téléphone, lui,
jugera le pavé.

### Un second défaut trouvé à la lecture des voisins, et qu'aucune sonde ne verra

En relisant le pavé posé dans le panneau, trois de mes libellés n'avaient **pas de
couleur** : l'avertissement « dix touches, l'appareil en a plus », le message « aucune
mémorisation sur cette source » et le nom sous chaque touche. Or **chaque `Label` visible de
ce panneau en porte une** — relevé sur les dix lignes autour : `launchermodular.settings.textColor`
pour ce qui est du contenu, `#AEA79F` pour ce qui est secondaire, `#E95420` pour une erreur.
Sans couleur, un `Label` prend celle du thème, qui est sombre, pendant que le fond du
lanceur est **un réglage de l'utilisateur** : mes textes seraient devenus illisibles sur une
partie des configurations, et parfaitement visibles sur une autre. Corrigé dans la foulée
(`textColor` pour le nom sous la touche — c'est le contenu du pavé —, `#AEA79F` pour les deux
messages).

Ce que ça vaut comme consigne : la sonde de compilation, celle qui a enfin vu la faute
`onClosed` de ce soir, dit si un fichier **se charge**. Elle ne dit pas si un texte sera lu.
Entre les deux il reste la lecture des voisins — regarder ce que font les éléments déjà là,
dans le même conteneur — et le téléphone. `docs/UI_VALIDATION.md` §2 porte donc désormais le
contrôle de lisibilité des libellés du pavé dans les deux réglages de couleur.

### Troisième lot de la sonde, après le correctif de couleur

`sh tools/debug/qml-compile-check.sh pages/HiFi.qml`, même image, arbre de build identique
au fichier du dépôt (`diff -q` muet) : `OK pages/HiFi.qml`, `0 fichier(s) ne compilent pas`,
sortie 0. Le fichier portant les couleurs explicites se charge donc toujours ; rappel de la
limite, la sonde dit qu'un fichier **se charge**, pas qu'un texte sera lu — la lisibilité
reste un contrôle du téléphone (`docs/UI_VALIDATION.md` §2).

## 2026-12-31 (soir) — six retours du téléphone : cinq dans le code, un dans une mesure à prendre

Le mainteneur a utilisé la page sur l'appareil et rend six points. Cinq sont de la page et
sont écrits ; le sixième est **impossible à écrire honnêtement aujourd'hui**, et la raison en
est une mesure qui n'existe pas (`specifications-page-hifi.md` §6.1).

**1. « Connecting… » ne quittait jamais l'écran.** La cause tient en une ligne et elle est
 instructive : `statusText` recevait « Connecting… » au départ du premier `GET /device` et
 **aucune branche de succès ne l'écrivait** — seules les erreurs écrivaient quelque chose. La
 page ne mentait pas, elle se taisait sur ce qu'elle avait appris. Corrigé au seul endroit où
 elle le sait, `noteSuccess()` : « Connected » ; `sayUnreachable()` : « Disconnected ». Le mot
 « Connected » est celui de la page Kodi, donc sa traduction existe déjà dans les `.po` ;
 « Disconnected » est une chaîne nouvelle que Weblate récupérera. Le mot « Connecting… » reste,
 mais pour ce qu'il décrit : le temps que `/device` réponde.

**2. La ligne Switch on/off + Mute est ôtée**, le pavé portant déjà les deux touches. Ce sont
 les mêmes fonctions (`setPower`, `toggleMute`) appelées par `pressPad`, pas un second chemin
 d'écriture. Le nettoyage réel est ailleurs : **le `nudgeVolume` que les touches « − »/« + »
 étaient seules à appeler est mort avec elles**, et le compteur `pendingDelta` qui calculait le
 pas depuis la valeur relue aussi — `volumeHeld` et `flushVolume` rendus d'autant. Laisser
 tourner une machine à pas pour trois lignes de QML, c'est exactement la dette que ce journal
 recense ailleurs.

**3. La barre de volume prend la présentation de Kodi** : pastille d'icône (le muet, avec
 contour et fond d'alerte quand le son est coupé), curseur, nombre. Largeur refaite — trois
 éléments, deux écarts, l'arithmétique de `qml/pages/Kodi.qml` — et le verrouillage du balayage
 de page pendant la glissade conservé, c'est lui qui empêche de tourner les pages en réglant le
 son. **Ce que ça produit qu'il faut assumer : le muet a deux emplacements**, la pastille de la
 barre et la touche du pavé. C'est le résultat littéral des deux demandes (point 3, et point 2
 qui retirait la ligne *texte*). Le dire plutôt que choisir à la place du mainteneur : s'il
 veut un seul emplacement, la pastille est ce qui ressemble à Kodi, la touche du pavé est ce qui
 ressemble à une télécommande.

**4. Le pavé est permanent, la touche « Memories » a disparu.** Trois conséquences, et c'est
 là qu'il y avait du travail plutôt qu'un bouton à effacer :

 * **la fenêtre de l'armement change de nature, et c'est une écriture.** `nav.state` est armé
   pour lire `nav.presets` (mesuré : `FS_NODE_BLOCKED` tant que l'appareil est à 0). Tant que
   le pavé s'ouvrait, l'armement durait le temps d'une feuille. Le pavé étant toujours là, la
   règle devient `padArmWanted` = **la fenêtre du rafraîchissement** (`pollAllowed` : page à
   l'écran, vue commandes ouverte, adresse connue, code accepté, appareil pas en échec) **et**
   source à mémorisations. Autrement dit, et c'est à connaître : **regarder cette page garde la
   navigation de la radio armée**, et la valeur lue avant est rendue dès que la page sort de
   l'écran. L'alternative — armer, lire la table, rendre aussitôt — coûtait une écriture de plus
   par source et griserait les touches quelques secondes après la lecture ; elle est écartée
   parce que personne n'a mesuré qu'un `nav.action.selectPreset` est accepté **hors** armement.
   Sur un doute le mainteneur a demandé de laisser actif : un `nav.caps` que l'appareil n'a
   jamais nommé (`-1`) ne refuse donc rien.
 * **la table appartient à la source**, donc `onSourceKeyChanged` la relit.
 * **la marche porte l'empreinte de la source** (`padWalkSource`) : une page de la table qui
   répond après un changement de source ne peint pas les touches d'une autre source. C'est la
   même classe de piège qu'une réponse arrivant après la fermeture de la modale, et elle tenait
   hier par la modale elle-même ; sans elle il a fallu l'écrire.

   Le gris demandé vient **gratis** : une position que l'appareil ne nomme pas est une touche
   éteinte, et une source sans mémorisation ne nomme aucune position — donc ses dix touches sont
   éteintes, avec la phrase qui le dit. **Aucun nom de source n'est écrit dans le fichier** :
   c'est la réponse de l'appareil qui grise, pas une liste de ce que « CD » ou « USB » voudrait
   dire selon la langue du poste.

**5. La touche Marche/arrêt est verte poste éteint, rouge poste allumé** — l'appui va dans le
 sens que la couleur annonce. Jetons du thème, vérifiés dans l'image le 31 décembre :
 `Themes/Ambiance/1.3/AmbianceNormal.qml` définit `positive: LomiriColors.green` et
 `negative: LomiriColors.red`, `SuruDarkNormal.qml` ses variantes claires. La marche/arrêt reste
 la seule touche offerte **même quand l'appareil ne répond pas** (une radio en veille répond aux
 commandes) : la raison de la ligne ôtée est conservée sur la touche, pas perdue avec elle.

### Le point 6 (barre de lecture sur CD/USB) bute sur une mesure, et la mesure dit déjà non

Une barre de lecture est six écritures, et sur ce chantier un nom de nœud n'engage que celui qui
l'a mesuré. Or l'inventaire en lecture seule du 31 décembre (`toolKit/hifi/hifi-nodes-check.sh`,
les **deux** postes) ne rend sous `netRemote.play` **que** `play.info.*` et
`play.stream.bufferState` : **aucun nœud de transport**. Et `play.status`, lui, se lit (valeur
`2`) mais sa table de significations n'a jamais été établie. Écrire la barre maintenant
voudrait dire inventer huit noms de nœuds et deviner quel nombre veut dire « lecture en cours »,
ce que `AGENTS.md` m'interdit et que rien ici ne permet de rattraper après coup.

Ce qui est fait à la place : la sonde lit maintenant huit noms candidats (`--transport`),
chacun en `GET` — **lire un nœud de commande ne change rien à l'appareil** — et la commande est
dans `toolKit/docs/DEBUG_README.md`. Elle doit être lancée **pendant qu'un CD ou une clé USB lit une
playlist**, ce que personne ne peut faire depuis ce poste de travail : il faut appuyer sur
Lecture du côté du meuble. Les deux mesures revenues, la barre est du dessin, les six icônes
étant déjà vérifiées dans le thème pour la page Kodi.

### Ce qui est vérifié à cette heure

| Contrôle | Résultat |
|---|---|
| `sh tools/debug/qml-compile-check.sh pages/HiFi.qml` (image 24.04, arbre de build identique au dépôt) | `OK`, sortie 0 |
| `qmllint -I qml qml/pages/HiFi.qml` | 0 erreur |
| `node tools/tests/run.mjs` | 285/285 |
| grep `memoriesOpen` / `toggleMemories` / `memoryButton` / `nudgeVolume` / `pendingDelta` | aucun reste |
| `sh tools/debug/connections-syntax-check.sh` | 0 handler inline |

**Pas vérifié : le rendu et le geste.** Un `Button` Lomiri meurt sans contexte GL, donc les
`docs/UI_VALIDATION.md` §2 portés ce soir (deux états de la ligne d'état, plus de ligne
Switch/Mute, barre de volume façon Kodi avec la glissade qui ne tourne pas la page, marche/arrêt
verte et rouge, pavé permanent et grisé) sont à cocher sur le téléphone. Le second cadre maintenu
(`ubuntu-sdk-20.04`) réclame un arbre de build de ce cadre, que ce poste n'a pas.

#### Deux retouches trouvées en relisant le pavé devenu permanent

* **la phrase « aucune mémorisation sur cette source » ne se disait plus que dans un cas sur
  deux.** Elle était branchée sur `presetDone`, ce qui allait avec la modale : on n'ouvrait la
  feuille que pour lire la table. Avec un pavé permanent, une source que l'appareil dit sans
  mémorisations (`nav.caps` sans le bit) **n'est pas armée du tout** — donc sa table n'est jamais
  lue, donc `presetDone` ne devient jamais vrai, donc le pavé reste dix touches grises **sans
  un mot**. La condition lit maintenant les deux origines : table relue et vide, ou caps
  nommant une source sans mémorisations.
* la marche/arrêt est passée de `!codeRefused` à `!codeRefused` **sans** exiger `reachable`,
  comme la ligne ôtée le faisait : une radio en veille répond aux commandes (mesuré le
  30 décembre, deux fois), et la rallumer est la seule chose qui vaille d'être tentée à ce
  moment-là.

Après ces deux retouches, `sh tools/debug/qml-compile-check.sh pages/HiFi.qml` relancé sur
l'arbre de build rendu identique au dépôt : **`OK`, sortie 0**.

### Ce qui a été écrit sur le Majority ce soir (registré ici parce que c'est une écriture)

Autorisation du mainteneur : tester **sur le Majority** (192.168.1.13), un CD chargé. **Le
TechniSat n'a reçu que des lectures**, aucune écriture, sa source n'ayant pas été
autorisée. Sur le Majority, les écritures ont été celles du seul nœud de transport,
`netRemote.play.control`, aux valeurs 1, 2, 3 et 4, une valeur par requête, l'état relu
après chacune, et **la valeur 1 (le lecteur repart en lecture, `status=2`) rendue à la fin
de chaque passage**. Aucune autre écriture : ni source (`sys.mode`), ni alimentation
(`sys.power`), ni volume, ni mémorisation, ni `nav.state`.

Résultat net, mesuré avec le disque en lecture (piste 6 à l'oreille du mainteneur) :

* valeurs **acceptées** : 1, 2, 3, 4 · **refusées** : 0, 5, 6, 7, 8, 9, 12 — **refusées
  aussi pendant la lecture**, donc ce n'est pas l'état du lecteur qui ferme ces valeurs ;
* **une seule valeur change l'état relu** : 2, qui mène `play.status` de 2 à 3 et
  `play.control` de 1 à 2 ;
* **l'appareil ne publie rien qui permette une barre de progression** : ni numéro de piste,
  ni position (`play.position` = 0, immobile), ni durée (`play.info.duration` = 0), et un
  sondage différentiel des 11 nœuds qui répondent, avant/après une commande, n'en voit
  bouger aucun. La ligne de progression de la page Kodi n'a donc **pas de source de
  données** sur ce poste, et ne sera pas écrite avec des zéros.

### Le libelle « Nothing is playing » etait faux (retour du 31 au soir, depuis le telephone)

CD en cours de lecture sur le Majority, la page affichait « Nothing is playing ». Le
libelle venait de `play.info.name`, que ce poste laisse **vide sur CD** : c'etait une
affirmation tiree d'un noeud muet. Corrige :

* `FsApi.NODE.playStatus` (`netRemote.play.status`) est lu au cycle de la page, a cote de
  `station` et `detail` ; une propriete `hifi.playStatus` le porte, remise a vide au reset
  et quand l'appareil ne repond pas ;
* `FsApi.isReading(value)` n'est vrai **que sur 2**, la seule valeur entendue pendant que
  ca jouait (les deux postes) ; 3, vu apres l'ecriture de la valeur 2, n'a jamais ete
  entendu et ne produit aucune phrase — la page se tait plutot que d'affirmer ;
* le libelle affiche `%1 playing` avec le nom que l'appareil donne lui-meme a la source
  (`FsApi.sources`, ex. « CD »), `Playing` s'il n'a pas encore nomme la source, et
  « Nothing is playing » est retire de la page. L'anglais source passe par `i18n.tr`.

Verifie : `node tools/tests/run.mjs` **287/287** (deux controles de plus, `isReading`) ;
`qmllint` sortie 0 (seul l'avertissement connu d'import Lomiri absent de l'hote) ;
`qml-compile-check.sh pages/HiFi.qml pages/hifi/Settings.qml` relance sur l'arbre
reconstruit. Non verifie : rendu sur le telephone, et nomination a l'oreille des valeurs
1, 3, 4 de `netRemote.play.control`.

### Les cinq retours du 31 décembre au soir (barre réduite, pavé, mémoires, volume, marche/arrêt)

Cinq demandes reçues ensemble, toutes écrites dans `qml/pages/HiFi.qml` (et les deux
constantes de transport dans `qml/pages/hifi/FsApi.js`), sans nœud nouveau ni écriture
nouvelle sur le TechniSat :

* **Barre de lecture réduite** (réponse du mainteneur : « 1 barre réduite ») : sous la ligne
  Sources, deux touches `■` et `▶` ; `■` écrit `netRemote.play.control` = 2 (arrêt), `▶`
  écrit 1 (lecture). Constantes `FsApi.TRANSPORT_STOP = 2`, `FsApi.TRANSPORT_PLAY = 1`,
  nœud `FsApi.NODE.playControl`, fonction `hifi.sendTransport(value)` qui passe par
  `writeNode` puis `followUp`. Aucune flèche : les valeurs 5–8 sont refusées par le poste.
  L'état lu reste `playStatus` (`isReading`), sans surlignage inventé.
* **Pavé** : chaque touche est un `Rectangle` bordé de `units.dp(1)` qui contient le numéro
  et le nom mémorisé ; la `MouseArea` remplit toute la touche (nom compris). Une position sans
  nom ou un poste injoignable est estompé (`opacity: 0.4`) et non cliquable ; la marche/arrêt
  reste active. Accessibilité (`Accessible.name`, Tab, Entrée/Espace, `FocusFrame`) reprise
  du modèle des touches Kodi.
* **Mémoires** : `onSourceKeyChanged` remet `navCaps = -1`, relit `nav.caps` et relance la
  marche ; `watchMemories(force)` porte `walkEpoch`/`walkBusy`, chaque réponse vérifie son
  époque et `sourceKey === padWalkSource` ; `pollNow()` (Reload) relit caps et force la
  marche. Un `nav.state` déjà à 1 n'est pas réécrit et un `navStateBefore` déjà retenu est
  conservé.
* **Volume** : `pendingDelta`, `nudgeVolume(delta)` et le calcul depuis la valeur relue sont
  revenus de la première version ; touches « - » et « + » de chaque côté du curseur ;
  `volumeHeld` inclut `pendingDelta !== 0` ; `resetTransport` remet `pendingDelta` à 0.
* **Marche/arrêt** : `hifi.powerKeyLabel` vaut `On` si le poste est éteint, `Off` s'il est
  allumé, `Power` tant que `powerKnown` est faux.

Vérifié avant déploiement : `node tools/tests/run.mjs` **288/288** (nouveau contrôle des deux
constantes de transport et de `NODE.playControl`), `qmllint -I qml qml/pages/HiFi.qml` sortie
0, `sh tools/debug/connections-syntax-check.sh` 0 inline, `doc-line-check.sh` OK,
`doc-line-drift.py` 0 repositionnement. Sondes et déploiement : voir ci-dessous.

Déploiement du 31 décembre (téléphone branché par le mainteneur, autorisation donnée) :
`CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable` a construit le paquet arm64 et
**l'a installé** sur le téléphone (`launchermodular.lut11_2.5.0_arm64.click`). Le lancement
par ADB a rendu `Lost our connection with the registry` (défaut connu de `UI_VALIDATION.md`
§7, le lanceur `lomiri-app-launch` depuis adb s'interrompt) mais l'application **tourne**
(`pidof launchermodular` = 401174) et le journal système ne montre aucune erreur QML dans
les deux minutes qui suivent son démarrage. **Le rendu de la page Hi-Fi elle-même n'a pas
encore été vérifié à l'écran** — le contrôle visuel et tactile reste à faire sur le
téléphone (checklist §8 jointe au rapport).

Sonde de compilation QML terminée après le déploiement : `sh tools/debug/qml-compile-check.sh
pages/HiFi.qml pages/hifi/Settings.qml` (image 24.04, arbre de build recopié) → **2/2 OK**,
0 fichier hors portée, 0 en erreur. La cible 20.04 n'a pas été sondée (pas d'arbre de build
20.04 présent).

### Référence API UNDOK / fsapi et sources documentaires

Demande du mainteneur : réunir dans un fichier les spécifications UNDOK
implémentées, les scripts de découverte et les liens vers les sources. Création de
`docs/work/page-hifi/api-undok-page-hifi.md` : découverte et adressage, grammaire
`GET`/`SET`/`LIST_GET_NEXT`, lecture des réponses et statuts, tableau des 17 nœuds
implémentés (dont les deux déclarés mais non lus), règles de valeur, limites
mesurées, sondes du dépôt et sondes de session hors dépôt, sources (dépôt, appareil,
projets publics). Les quatre URLs publiques ont répondu HTTP 200 le 31 décembre
(`wlcrs/python-afsapi`, PyPI `afsapi`, documentation et code Home Assistant
`frontier_silicon`) ; la recherche web générale restait dégradée, donc la
spécification officielle UNDOK n'a toujours pas été trouvée et le fichier le dit.
Index `docs/README.md` §1 mis à jour avec la ligne de ce nouveau fichier.
