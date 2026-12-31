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

**Non prouvé** : `SET/power`, `SET/mode`, `SET/mute` (même grammaire, aucune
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
