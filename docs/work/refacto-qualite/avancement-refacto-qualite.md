# Avancement — Refactorisation qualité

**Chantier** : `refacto-qualite` · **Branche** : `feature/refacto`

Journal : les décisions du mainteneur, les faits mesurés, les raisons
d'un report. Ni un historique de commits, ni une redite du code.

## 27 décembre — ouverture du chantier

### Décisions du mainteneur

1. Le rôle de **responsable de projet** est confié : tenir le périmètre,
   les priorités, la cohérence du code et de la documentation, et le
   suivi fait/à faire.
2. Une branche dédiée : `feature/refacto`, créée depuis `develop`.
   Ni push, ni merge sans demande (règle du dépôt : jamais sur
   `develop`, `master`, `main`).
3. Deux regards d'expert sont **obligatoires** dans la méthode, pas
   optionnels : un expert **UI/UX** pour la navigation (avec l'ordre
   explicite de ne rien proposer qui ne soit pas réalisable), un expert
   **plateforme UBports** pour 20.04, 24.04 et la suite.
4. Les cibles de préconisation sont nommées : **empreinte RAM**,
   **fluidité**, et **uniformisation des mécanismes de chargement** —
   avec la contrainte permanente : **une page ne bloque pas** quand la
   donnée n'est pas encore là.

### Ce qui a été fait ce jour

- Branche `feature/refacto` créée. Dossier de chantier ouvert (les
  4 fichiers) ; spécifications écrites, design en cadre à compléter.
- Trois revues lancées en parallèle (UI/UX, plateforme, inventaire des
  chargements), en lecture seule, avec consigne d'honnêteté : distinguer
  *vérifié dans le code*, *déduit*, *à vérifier sur l'appareil*, et
  rendre « rien à signaler » plutôt que d'inventer.
- Outillage demandé par le mainteneur — `lutin11/clickable_debut_tool_kit`
  — **inexploitable en l'état** : le dépôt GitHub est vide (vérifié sur
  la page du dépôt le 27 décembre). Question posée : s'agit-il d'un
  chemin local ?

### Choix de méthode actés

- **Pas de `PROJECT-CONTEXT.md`** dans ce dépôt : `AGENTS.md` (règles,
  points sensibles) et `docs/ARCHITECTURE.md` (structure, procédures
  d'extension) en tiennent déjà lieu, et la règle du projet est de ne
  pas dupliquer. La règle de maintenance de cette « carte » est donc
  reportée sur ces deux fichiers (tâche 1.3).
- **Mesurer avant d'optimiser** : aucun lot de fluidité ou de mémoire ne
  démarre sans la base de référence du lot 2. Un gain non mesuré s'écrit
  comme une hypothèse.
- **Aucun code de refactoring avant validation** : les options
  d'uniformisation (A moteur unique / B moteur + couche d'accès / C
  descente en C++) sont posées dans `design-…` §4 avec une
  recommandation (A puis B partiel), à trancher par le mainteneur.

### Héritage au moment de l'ouverture (état réel, non soldé)

- `docs/work/rafraichissement-periodique/` : chantier en cours de
  soldation. T34 validé sur l'appareil. **T35 et T36 installés mais non
  validés** : le téléphone s'est déconnecté d'`adb` pendant
  l'installation, le paquet est en place, le contrôle n'a pas pu être
  fait. Reporté dans les tâches 10.1 de ce chantier.
- La lenteur de démarrage signalée par le mainteneur est expliquée en
  partie (recompilation QML après installation, confirmée par un second
  lancement plus rapide) et en partie mesurée (balayage du système de
  fichiers à la création de la page Fichiers, corrigé — correctif non
  validé). Détail : `docs/KNOWN_ISSUES.md` §17.
- Un cas de « trois entrées identiques » dans la page Flux a été
  démêlé : le flux contient bien trois émissions distinctes ; la
  confusion vient du titre tronqué. Décision du mainteneur :
  **laisser en l'état** (tâche 6.3).

### Contradiction normative relevée pendant l'ouverture (importante)

`AGENTS.md` §Build, tests and review : « The project has no automated
tests ». **Faux** : `tests/run.sh` lance deux suites QtTest
(`tests/xmltvhelper/tst_xmltvhelper.cpp`, `tst_xmltvcore.cpp`) sur des
flux XMLTV réels, dans le conteneur Clickable, pour les deux frameworks
cibles ; `docs/README.md` les documente comme « seuls tests du dépôt ».

Ce n'est pas une nuance : pendant des jours, la règle « aucun test » a
servi à justifier de ne rien exécuter et de tout valider à la main sur
l'appareil. Le chantier prend donc pour base de référence le harnais
existant (tâches 1.5 et 8), et la correction d'`AGENTS.md` est soumise au
mainteneur plutôt que faite en douce — le fichier est normatif.

Ce que la règle gardait de vrai, à ne pas jeter avec l'eau du bain : la
CI n'exécute pas ces tests, et **rien ne vérifie les imports QML** avant
l'exécution sur l'appareil.


### 27 décembre (après-midi) — décisions reçues

- **Multi-cibles, sans exception** : le mainteneur pose comme règle que
  toute évolution proposée **construise et passe** sur les versions
  spécifiées et construites — `ubuntu-touch-24.04-1.x` (référence) et
  20.04. La règle entre dans les spécifications (§5) et dans `AGENTS.md`.
- **`AGENTS.md` corrigé** (accord explicite) : le harnais `tests/run.sh`
  est reconnu comme existant, la mention « le projet n'a aucun test
  automatisé » disparaît ; les tests d'une fonction pure se font dans ce
  harnais, et une infrastructure nouvelle reste soumise à accord.
- **Outillage** : le tool kit `lutin11/clickable_debut_tool_kit`, relu en
  local sur autorisation, **ne contient aucun commit** (`git log --all`
  vide ; seuls `.idea/.gitignore` et `.idea/misc.xml` à l'index). Rien à
  exploiter en l'état ; la question du contenu attendu reste ouverte.

### Un piège d'outillage à connaître avant de vouloir « prouver » un test

`clickable run tests/run.sh` **exige un TTY** : lancé dans un pipeline ou
un contexte sans terminal, il échoue sur `the input device is not a TTY`
après avoir préparé l'image, ce qui ressemble à un échec des tests alors
que rien n'a été exécuté. Le contournement qui marche : allouer un
pseudo-terminal (`script -qec "…" /dev/null`). À écrire quelque part avant
que quelqu'un ne conclue « les tests sont cassés » sur ce seul message.


### 27 décembre (après-midi) — première base de référence, et premier
### chiffre qui change la façon de découper le chantier

`tests/run.sh` exécuté sur les deux cibles maintenues : **2 suites, 100 %
passées** sur `ubuntu-touch-24.04-1.x` comme sur `ubuntu-sdk-20.04`
(référence `13bd5e6`). Deux remarques de méthode :

- le harnais ne couvre que l'aide XMLTV : il prouve le C++, pas le QML,
  pas le WebDAV, pas le tri des flux ;
- `clickable run` **exige un terminal** (sinon `the input device is not a
  TTY`, après préparation de l'image, ce qui ressemble à un échec de test
  alors que rien n'a tourné), et le répertoire de build du script porte un
  suffixe vide dans le conteneur : les deux frameworks écrivent au même
  endroit. L'isolation des deux exécutions n'est pas prouvée, donc la
  règle « doit passer sur toutes les cibles » a besoin d'être durcie
  avant de servir de preuve (tâche 8.6).

L'inventaire des chargements est intégré au design (§4.1 et §4.2). Ce qui
ressort, et qui découpe le chantier autrement que prévu :

- le problème n'est **pas** « le moteur ne sait pas faire », il est que
  **3 voies HTTP et 8 familles de chargeurs vivent à côté de lui**, et que
  les mêmes besoins sont reconstruits à chaque page (en-tête
  d'authentification **10 fois**, URL WebDAV **3 fois**, parsing PROPFIND
  **2 fois**, pattern LocalStorage **4 fois**, triplet de recherche de
  fichiers **3 fois**) ;
- l'état vide et l'indicateur de chargement **ont déjà** un composant
  partagé (`EmptyStateMessage`, utilisé 8 fois) — deux pages font leur
  maison, et `Rss.qml` utilise un style de barre différent : c'est un
  écart de constance, pas un manque à créer ;
- 30 minuteurs, dont deux qui tournent **sans condition de visibilité**
  sur les pages de guide TV : première cible de coût évitable ;
- le gel le plus dur documenté vient de `Terminalaccess` : un
  `waitForFinished()` **sans plafond** sur le thread GUI, avec `sudo`
  appelé depuis la page d'accueil. Ce point touche un sujet sensible
  (exécution de commandes) : il ne sera pas « refactoré » sans décision
  explicite du mainteneur.

Aucun de ces points n'est chiffré en coût réel : le lot 2 (mesures) passe
avant toute optimisation.

### 27 décembre (soir) — les trois revues sont intégrées

Les trois revues commandées le matin (UI/UX, plateforme UBports, inventaire
des chargements) sont lues, **recoupées dans le code avant d'être écrites**,
et intégrées au design (§5 à §10) et aux tâches. Méthode appliquée : aucune
affirmation de revue n'entre dans les tâches sans que je la vérifie moi-même
— trois d'entre elles m'ont amené à corriger la documentation du dépôt.

**Ce que la revue plateforme a apporté, vérifié par mes soins**

- **tous** les modules importés par `qml/` sont présents dans les deux
  images Clickable (Qt 5.12.8 et 5.15.13), y compris `QtContacts`,
  `QtOrganizer`, `U1db`, `Lomiri.History/Contacts/Thumbnailer`,
  `Lomiri.Content`, `QtGraphicalEffects` ;
- réserve écrite noir sur blanc : **conteneurs amd64**, pas le rootfs arm64
  de l'appareil, et **la présence d'un module ne prouve ni le service D-Bus
  derrière ni le provider contacts/agenda** ;
- une sonde `qmlscene` module par module **ne vaut rien** (`Lomiri.Thumbnailer`
  déclenche une activation D-Bus bloquante) et le rendu Lomiri thématisé
  segfaulte dans le conteneur : **ne jamais promettre de « lancement de
  fumée » complet** ;
- l'ombrage `QtQuick.Controls` sans alias touche **29 fichiers** (mesuré :
  37 fichiers mixtes, 8 aliasés), pas `Main.qml` seul → le port Qt6 est un
  passage systématique, pas un correctif local.

**La découverte qui change le lot 7 : le dépôt a déjà ce que je voulais
créer.** En cherchant comment « rendre visible un import manquant avant
l'appareil », j'ai trouvé **trois** dispositifs existants, **aucun lancé par
la CI** :

| Dispositif | Couvre | État au 27 décembre |
|---|---|---|
| `tests/run.sh` (QtTest) | le C++ de l'aide XMLTV, sur les deux frameworks | 2/2 verts sur 24.04 **et** 20.04 |
| `tools/tests/run.mjs` (Node) | le JavaScript pur chargé par l'app (`CalDav.js`, `Duration.js`) | **28/28 verts** |
| `tools/debug/qml-compile-check.sh` | **la compilation du QML avec les imports de l'app résolus**, dans l'image Clickable | non exécuté ce jour (exige un arbre de build) |

Le troisième est précisément la réponse à la question que je posais : il
attrape un module QML manquant **avant** l'appareil. Le lot 7.1 devient donc
« brancher l'existant sur la CI », pas « écrire un outil ». `AGENTS.md`, que
j'avais corrigé le matin sur les seuls tests C++, **restait faux par
omission** : complété dans la foulée (les deux correctifs sont du même jour,
sous accord du mainteneur sur le principe).

Conséquence de méthode : quand une revue propose de créer quelque chose, je
cherche d'abord dans le dépôt. Deux fois sur deux aujourd'hui, ça existait
(`EmptyStateMessage` pour l'état vide, `qml-compile-check.sh` pour les
imports, `openPageSettings()` pour le chemin unique vers les réglages).

**6 contradictions documentation/code corrigées** (détail au §10 du design) :
les « aperçus Kodi en flux continu (3 s) » qui figuraient dans
`docs/ARCHITECTURE.md` (ligne 510 à ce moment-là, aujourd'hui `:539`, où il est
écrit que la page ne sonde plus rien) n'existent plus
(`Kodi.qml:128` : « no probe on display », connexion
uniquement au tap) ; l'item 15 de `KNOWN_ISSUES.md` (mipmaps de l'horloge)
**déjà corrigé dans le code** ; trois chiffres faux dans `QT6.md` ; le nombre
de plugins (10, pas 11).

**Ce que les revues ne changeront pas** : le gel du point le plus coûteux du
dépôt (`Terminalaccess`, `waitForFinished()` sans plafond sur le thread GUI,
appelé avec `sudo` depuis l'accueil) n'est **pas** une cible de refactoring —
il touche une décision documentée et sera proposé séparément. Les propositions
de nouvelles pages classées C (notifications, messages) sont écartées faute
de module confirmé, et les évidentes (photo, chronomètre, calculatrice) sont
**déjà couvertes**.

### Appareil — T35/T36 : l'artefact est bon, le geste manque

Le téléphone est rebranché en fin de journée. Installation faite (le
paquet construit et posé ; `clickable` sort encore en erreur en tuant
l'ancienne instance, sans effet sur l'installation), app relancée pid
419007. Contrôle de l'artefact **avant** toute conclusion — c'est l'erreur
que j'avais commise : `Folders.qml` installé contient bien 3 ×
`searchIndexStarted`, et `subscribedKey` est présent dans `NextcloudFolders`,
`TvGuide` et `TvHeadend`.

Premier journal propre : **0 déclenchement d'index de recherche, 0 erreur
QML, 0 module manquant, 0 désabonnement fantôme**. Ce n'est qu'un démarrage
sans interaction : la preuve attendue est un geste (ouvrir Fichiers, puis
taper un nom de fichier). Tant que le geste n'est pas fait, T35/T36 restent
non cochés.

Note d'outillage : `journalctl --no-pager -o short-iso _PID=<pid>` ne
remonte que 3 lignes sur cet appareil (le service n'est pas dans journald
sous ce filtre) — reprendre la méthode des sessions précédentes, filtrer le
journal complet par le pid.

### Une faute de méthode commise et corrigée le soir même (à ne pas refaire)

Le commit `f275e00` annonçait « corrige 6 contradictions » et incluait
`ARCHITECTURE.md`, `KNOWN_ISSUES.md` et `QT6.md` dans son message… alors que
**ces trois fichiers n'avaient pas été modifiés** : le script qui devait les
corriger avait été placé dans un `execute` imbriqué, sa sortie n'avait pas
été lue, et ses `assert` échoués n'ont rien empêché. Le commit a été fait sur
la foi du script préparé, pas sur la vérification du résultat.

Corrigé par `82147f1` (`git show` des trois fichiers vérifié après coup).
Règle rappelée, la même que celle du chantier précédent sur les mesures :
**un commit ne dit pas ce qui a été préparé, il dit ce qui a été vérifié**.
Avant d'écrire « corrigé », relire le fichier dans `HEAD`.

### Premier lancement de `tools/debug/qml-compile-check.sh` : deux pièges d'outillage

La sonde a été exécutée pour établir la base de référence (tâche 8.3). Elle a
remonté `exit=1` avec « 1 fichier ne compile pas », et ce résultat était
**vrai mais inutilisable en l'état** :

- le défaut cité (`ChangeLogs.qml:366`, `Cannot assign to non-existent
  property "verticalAlignment"`) **est corrigé dans la source depuis le
  chantier précédent** — la ligne 366 est aujourd'hui un commentaire qui
  explique justement que `Row` n'a pas cette propriété ;
- la cause : la sonde lit `build/x86_64-linux-gnu/app/install/qml/`, et cet
  arbre datait du **25 décembre**. Un fichier de plus de 48 h peut dire faux.

Deux règles en sortent :

1. **La sonde compile ce qui est construit, pas ce qui est écrit.** Base de
   référence = `clickable build` (desktop) **puis** la sonde, dans la même
   séance. C'est écrit dans la tâche 8.3.
2. Un lot affiche « *N* fichier(s) ne compilant pas sur 10 » **en comptant
   les fichiers hors portée de la sonde** (`pragma Singleton`, que
   `Qt.createComponent` refuse par nature). Le seul chiffre qui vaille est le
   total final (`^ERREUR`), seul à piloter le code de sortie. Le libellé du
   lot est un piège pour celui qui lit la sortie rapidement : correction
   proposée dans `tools/debug/` (outillage, hors application), pas encore
   faite.

### Recadrage du mainteneur : deux livraisons étaient insuffisantes

Le mainteneur a relevé, à juste titre, deux défauts de ma livraison :

1. **Les nouvelles pages étaient noyées.** Elles existaient (§9 du design),
   mais sur trois lignes d'un tableau de 17 préconisations : pas présentées
   pour décision. Elles ont maintenant leur section (§10 du design) avec les
   conditions de recevabilité, les preuves, et les motifs d'écart ; et un lot
   propre (6bis) dans les tâches.
2. **« Ne pas uniformiser » n'était pas une décision, c'était une
   constatation.** Consigne reçue : *dès que c'est possible on uniformise, et
   toute non-uniformisation doit être justifiée*. En reprenant mécanisme par
   mécanisme (§10.1 du design), **quatre lignes que j'avais classées « hors
   moteur » sans justification étaient en fait uniformisables** : les appels
   `XMLHttpRequest` bruts, le pattern LocalStorage recopié 4 fois,
   l'inventaire applicatif (`AppHandler.reload`), et la politique d'échéance du
   cache XMLTV. Elles deviennent les tâches 3.8.a à 3.8.d. La distinction qui
   manquait : **axe « quand rafraîchir » (le moteur) ≠ axe « avec quel
   transport et quel code » (façade, helpers)** — on peut plier le second sans
   falsifier le premier.

### Deux affirmations que j'avais écrites et qui étaient fausses

- **« `UrlGuard.js` est à étendre aux schémas `tel`/`message` »** pour une
  page Téléphone. Faux : la liste blanche de `UrlGuard.js` ne protège que les
  URL **non maîtrisées** (flux RSS, playlists, icônes personnalisées). Un
  numéro venant du modèle de contacts n'y transite pas, et le geste existe
  déjà dans les widgets (`SearchContact.qml:231`, `:243`).
- **« Page batterie = passer par `Terminalaccess`, donc écarter ».** Faux :
  le dépôt fait déjà du **QtDBus en lecture** dans `plugins/MySettings`
  (`accountsservice.cpp`, `desktopwallpaper.cpp`). Une propriété DBus
  asynchrone dans `Platform` (classe B) n'ajoute ni shell, ni secret, ni
  permission. La page batterie redevient donc **une option réelle**, à
  décider, pas à écarter.

Leçon : les conclusions d'une revue, même recoupées, restent des hypothèses
tant que je n'ai pas lu le fichier qui les dément. Ici, deux sur vingt.

### Extension du périmètre : la persistance (demandée par le mainteneur)

Le mainteneur a ajouté la façon dont sont stockés les paramètres (fichier de
configuration, base de données,/code en dur) et demandé une étude sur quatre
critères : efficacité, modularité, évolution, sécurité. Elle est au §8 du
design et au lot 5bis des tâches. Ce que l'inventaire a donné, mesuré dans le
dépôt :

- **~94 propriétés** dans le bloc `Settings` de `Main.qml:860` (la documentation
  en annonce « ≈65 »), dont **4 blobs JSON** et 3 listes ;
- **7 voies de stockage** coexistent (profil QSettings, 4 bases SQLite, store
  u1db, fichiers de cache, secrets chiffrés, code, et le plugin `MySettings`
  qui **n'est pas** un magasin de réglages mais un wrapper DBus — son nom
  entretient la confusion) ;
- **aucun versionnement ni migration** des structures persistées : seul
  `migrateCredentials()` existe. Partout ailleurs la compatibilité se paie en
  lecture défensive multi-formes à chaque point de lecture ;
- les **secrets sont déjà chiffrés** (AES‑256‑GCM, clé `0600`, refus du repli
  en clair) : **`AGENTS.md` est faux** quand il dit que les identifiants
  Nextcloud sont en clair. Le vrai défaut est ailleurs — le secret chiffré vit
  dans le même fichier que tout le reste, et il n'existe aucune vue « mes
  accès » pour voir et révoquer.

Décision proposée (non encore prise) : **option B, trois aires** —
configuration (petites préférences + secret, avec numéro de schéma), données
(tout ce qui est resynchronisable : les deux instantanés JSON quittent le
fichier de profil pour `~/.cache/…`), code (notes de version, traductions,
catalogue : ils doivent changer avec la version, donc y rester). L'option
« tout SQLite » est **écartée** et écrite comme telle : elle casserait
l'interopérabilité desktop pour un gain purement esthétique.

Ce qui reste une hypothèse, faute d'appareil : la **taille réelle** du profil,
des blobs et du cache. Tâche 5bis.2, et aucune décision de seuil ne la
précède.

### 27 décembre (fin de journée) — deux lots d'agents intégrés, un défaut
fonctionnel trouvé sous le nez de tout le monde

Deux lots menés en parallèle par des agents, avec liste fermée de fichiers, sans
Git ni Docker (méthode §13.2 du design) : **durcissement du cache HTTP** et
**pliage des `XMLHttpRequest` bruts de Nextcloud folders** (tâche 3.8.a). Le
lot « lumière » avait été rendu plus tôt dans la journée : minuteurs des guides
TV conditionnés à `visible`, boutons « Reload » désactivés pendant un
chargement, et lightbox de `Picture.qml` rendue asynchrone avec
`sourceSize` à la résolution réelle de l'écran.

**Le défaut : sur les deux pages TV, « Reload » ne rechargeait rien.** Le
handler d'abonnement au moteur faisait `syncFinir = finir; if (!loading)
finishSync()`. Autrement dit : quand aucune requête n'était déjà en vol — le cas
normal — il **clôturait la course sans rien demander**, et `done()` enregistrait
`attempt: Date.now()`. Trois conséquences, toutes silencieuses : le bouton ne
téléchargeait pas, la passe périodique non plus, et le moteur croyait à un
succès, donc attendait une période entière avant de réessayer. Corrigé sur
`TvGuide.qml` et `TvHeadend.qml` (tâche 3.7bis) : le handler appelle
désormais `load()`, **adopte** une passe déjà en vol au lieu d'en lancer une
seconde, et répond lui-même quand rien n'est configuré (sinon la file attend le
watchdog). Les cinq autres abonnés (`Rss`, `NextcloudFolders`, `Weather`,
`Event`, `NextcloudCalendar`) ont été relus un par un : eux appellent bien leur
chargement.

**Deux défauts trouvés dans le travail des agents** (preuve que le §13.2 est
utile) :

- l'en-tête d'authentification était passé **sans son nom de champ** :
  `basicAuthHeader()` renvoie `"Basic …"`, que `NetworkHelper` découpe en lignes
  `Nom: valeur` et **jette** faute de deux-points. La demande partait
  **anonymement**, Nextcloud répondait 401, et rien ne disait que l'en-tête
  n'avait jamais été envoyé. Corrigé par `HttpAuth.authLine()`, avec un test de
  non-régression qui **rejoue le parseur du plugin** et vérifie que le nom
  survit. Le GET binaire garde `basicAuthHeader()`, lui, parce que
  `setRequestHeader` attend une valeur sans nom : les deux formes sont
  maintenant expliquées sur place ;
- le garde anti-doublon proposé sur les pages TV laissait une course du moteur
  **sans réponse** ; c'est l'adoption de la passe en vol qui remplace ça.

Et un défaut **dans ma propre première correction** : elle lançait `load()` sans
regarder si `Component.onCompleted` avait déjà démarré le téléchargement — soit
un second guide de plusieurs centaines de mégaoctets en mémoire, exactement ce
que le chantier cherche à éviter. Corrige dans la foulée.

### Vérifications réellement exécutées (et ce que vaut chacune)

| Dispositif | Résultat | Portée réelle |
|---|---|---|
| `node tools/tests/run.mjs` | **61/61** | 19 tests `CachePolicy` + 14 `HttpAuth` (dont les deux nouveaux de non-régression) + 28 préexistants. Hôte, pas de Docker |
| `clickable build` `ubuntu-touch-24.04-1.x` | exit 0 | Compile, amd64. Ne dit rien du comportement |
| `clickable build` `ubuntu-sdk-20.04` | exit 0 | Idem, Qt 5.12.8 |
| `qml-compile-check.sh` sur 24.04 | **87 fichiers compilent, 0 erreur**, 3 hors portée (`pragma Singleton`) | Imports de l'app résolus : c'est le seul dispositif qui attrape un module QML manquant avant l'appareil |
| `qml-compile-check.sh` sur 20.04 | **0 erreur** | Même sonde, `QML_PROBE_IMAGE=clickable/amd64-20.04-amd64` — la valeur pour la cible basse est désormais mesurée, pas supposée |
| `tests/run.sh` (QtTest C++) | **2/2 sur les deux frameworks**, d'après les logs `v_qttest_*.log` | Exécuté **avant** la correction de `tests/run.sh` ci-dessous |
| Embarquement des nouveaux `.js` | `CachePolicy.js` et `HttpAuth.js` présents dans `build/x86_64-linux-gnu/app/install/qml/helpers/` | Le `install(DIRECTORY qml …)` de `CMakeLists.txt` les prend ; l'appareil reste à confirmer |

**Un faux vert dans mon propre outil de compte rendu** : le script qui récapitulait
les lots affichait `0 PASS, 0 FAIL` pour les suites QtTest alors que `exit=0`.
`ctest` écrit « Passed », pas « PASS » : le compteur était faux, pas les tests.
Lu dans le log, `1/2` et `2/2` sont bien passés sur les deux cibles. Retenue :
**un code de sortie ne prouve pas ce qu'un compteur annonce** — relire la ligne
de résultat.

### `tests/run.sh` corrigé, et son statut exact

`BUILD` portait le suffixe `$(basename "$CLICKABLE_FRAMEWORK" || echo local)` :
Clickable n'exporte pas cette variable dans le conteneur, `basename ""` **réussit
en renvoyant vide**, et le repli `|| echo local` ne se déclenche jamais. Les deux
cibles écrivaient donc dans `/tmp/xmltvhelper-tests-`, le même répertoire. Sans
conséquence mesurée (les deux logs montrent une compilation complète : le
système de fichiers du conteneur est éphémère), mais le piège est réel hors
conteneur. Corrigé : suffixe `${CLICKABLE_FRAMEWORK:-local}`, plus une ligne qui
affiche le framework et `qmake -query QT_VERSION`.

**Corrige en deux temps, et le second temps est le bon.** La première version du
correctif (`${CLICKABLE_FRAMEWORK:-local}`) **n'atteignait pas son but** :
Clickable n'exporte pas cette variable dans le conteneur, donc les deux cibles
écrivaient toujours dans `…-tests-local`. La ligne que le script imprime pour le
dire l'a montré (`framework=non renseigné`). Le répertoire porte maintenant la
**version de Qt**, lue dans l'outil même de la chaîne (`qmake -query
QT_VERSION`) : elle est juste sur l'hôte et dans le conteneur.

Exécuté sur les deux frameworks après cette seconde version :

```
Tests XmltvHelper - Qt=5.15.13   Répertoire: /tmp/xmltvhelper-tests-qt5.15.13   2/2 Passed
Tests XmltvHelper - Qt=5.12.8    Répertoire: /tmp/xmltvhelper-tests-qt5.12.8    2/2 Passed
```

C'est la première fois que le dépôt **prouve** quelle version de Qt a exécuté ses
suites : avant cette ligne, un vert ne le disait pas.

### CI : job `verify` rédigé (D4), pas encore exécuté

`.github/workflows/main.yml` reçoit un second job, `build` restant inchangé (les
six combinaisons arch × framework et `Upload Artifacts` sont intacts). `verify`
tourne sur les deux frameworks en `fail-fast: false`, amd64 seulement — arm64 et
armhf sont déjà compilés par `build` — et dans l'ordre : `node tools/tests/run.mjs`,
`clickable build --libs --app --arch amd64`, `qml-compile-check.sh` avec
`QML_PROBE_IMAGE` de la cible, `tests/run.sh` sous `script -qec`. La sonde a été
rendue configurable (`IMAGE=${QML_PROBE_IMAGE:-…}`) pour que l'on puisse
résoudre les imports avec le Qt de la cible vérifiée.
Vérifié : YAML parse par `yaml.safe_load`, les deux jobs et leurs étapes sont
bien structurés. **Non vérifié : le job n'a jamais tourné sur GitHub Actions**
(image 20.04 trouvable par le runner, présence de `script`, durée de la sonde
dans le délai d'un runner).

**Durées mesurées le 27 décembre**, dans le même ordre, sur les deux cibles —
elles répondent à la question du délai :

| Étape | Durée |
|---|---|
| `node tools/tests/run.mjs` | **1 s** |
| `clickable build` | **19 s** et **16 s** — mais **incrémenteaux** : un premier build d'un runner vierge est payant, c'est lui qu'il faudra lire dans le premier run |
| `qml-compile-check.sh` (90 fichiers, 9 conteneurs) | **5 s** |
| `tests/run.sh` | **6 s** |

Le coût du job `verify` est donc celui d'un build de plus par framework, pas de
la sonde. **Ce qui reste inconnu** : l'image de la cible 20.04 est-elle trouvable
par le runner, et `script` est-il présent. `AGENTS.md` continue donc d'affirmer
que la CI ne lance pas ces dispositifs ; on ne corrigera cette phrase qu'avec un
job vert.

### Autre geste de la journée, à ne pas perdre

`clickable build` réécrit les 64 fichiers de `po/` (date du POT et numéros de
ligne des références). Ils ont été **restaures** (`git checkout -- po/`) : ces
fichiers appartiennent à Weblate (`AGENTS.md`, règle 10). Le geste est à refaire
après chaque build avant un commit.

### Trois dérives documentaires créées par les lots, corrigées à la source

Un lot qui change un contrat rend faux l'endroit où ce contrat était écrit.
Relu et repris :

- `docs/ARCHITECTURE.md` (§ moteur de rafraîchissement, ligne « Copie locale
  HTTP ») décrivait la **mise à 0 de la fenêtre** pendant la boucle de la page
  Flux : remplacé par `bypassCache` par requête, avec le plafond de 4 Mio et la
  référence à `CachePolicy.js` ;
- même tableau, « Ce qu'il ne fait pas » affirmait que les minuteurs « maintenant »
  des deux guides « tournent sans condition de visibilité » : c'est l'inverse
  depuis le lot lumière, et les lignes de code citées (`TvGuide.qml:774`,
  `TvHeadend.qml:541`) avaient bougé — la phrase renvoie maintenant aux
  propriétés `running:` ;
- `docs/KNOWN_ISSUES.md` item 5 faisait suivre la fenêtre de cache de
  `rssAutoRefresh`/`rssRefreshMinutes` : c'était vrai sur la branche `ergonomie`,
  plus depuis l'alignement sur le moteur — `cachingTimeMiliSec` est écrit **une
  fois** dans `Main.qml` à `dataRefresher.periodMs` (période globale
  `dataRefreshMinutes`) et **aucune page ne le touche**. L'item sur l'éviction à
  `× 1,25` mentionne maintenant `EVICT_GRACE_FACTOR` et le plafond de corps.

Retenue pour les prochains lots : **la liste des fichiers à relire fait partie
du lot**, pas des suites.

### Une correction de revue qui annule une partie d'un lot livré

La lightbox de `Picture.qml` avait reçu deux choses : le décodage **asynchrone**
avec `sourceSize` à la résolution physique (viewfinder pleine page), et le même
facteur appliqué aux **vignettes de la grille**. La seconde partie est
**annulée**, et c'est écrit pour qu'on ne la « ré-uniformise » pas mécaniquement :

- la grille garde environ **trente vignettes vivantes** (`cellWidth ≈
  iconbasesize`, `cacheBuffer: height * 2`) ;
- `devicePixelRatio` ≈ 2,6 sur le téléphone multiplie le bitmap décodé par
  ≈ 6,8 : une vignette 180×180 passe d'environ **130 Ko à 875 Ko**, soit
  **+22 Mo pour la seule page Photos** ;
- l'axe « empreinte mémoire » est premier dans ce chantier, et la netteté d'une
  vignette est un gain cosmétique : le prix est inversé.

Restent en place dans la lightbox : `asynchronous: true`, le décodage physique de
l'image **unique** affichée en pleine page, l'`ActivityIndicator` et le message
d'erreur (chaîne **déjà traduite**, « Picture unavailable », aucun texte
nouveau). Le motif « résolution physique » est correct pour Home.qml — quelques
icônes — et pour l'image affichée — une seule ; il ne l'est pas pour une grille.
**Ce qui rouvrirait le point** : la mesure de `VmRSS` de cette page sur l'appareil
(base §7), puis, si la netteté doit y passer, un facteur borné plutôt que
`devicePixelRatio` brut.


### Une hypothèse de défaut vérifiée puis abandonnée (moteur de rafraîchissement)

En préparant la page « Aujourd'hui », j'avais repéré que `subscriber()`
(`qml/helpers/DataSync.qml:415`) ne réveille que **le dernier** abonné d'une
clé, et j'en concluais un défaut : deux vues météo vivantes en même temps, et
l'une des deux ne se rafraîchirait plus. **Vérifié fichier par fichier, et
faux** : les widgets sont des `Loader` uniques de l'unique page d'accueil
(`qml/pages/Home.qml:558`), `PagesModal.qml:63` **refuse un second Home**, et
`RssModel` est un `pragma Singleton` (`qml/pages/rss/RssModel.qml:1`). Je
n'ai donc rien « corrigé » : le risque n'était pas dans le code.

Ce qui a été écrit à la place, c'est **l'invariant qui rend licite de ne
réveiller qu'un abonné** : le `refresh` d'une clé doit écrire dans un état lu
par toutes les vues de cette clé. Consigné dans le commentaire de
`subscribers` (la liste clé par clé, avec `weatherKey` marquée comme la seule
qui dépende d'un fait d'architecture — un `Loader` unique — et donc la première
à casser si un second widget arrive), et dans le tableau du moteur de
`docs/ARCHITECTURE.md`. La voie pour une vue qui garde ses données pour elle y
est écrite : **écouter `synced(key)`**, pas réclamer la clé — le signal est émis
pour la clé, donc entendu par toutes les connexions à `dataSync`, pas seulement
par celle qui a téléchargé. C'est ce qui débloque « Aujourd'hui » et Téléphone.

En `DEBUG_MODE`, la souscription journalise maintenant le nombre d'abonnés dès
qu'il dépasse 1 : c'est le signal mesurable qu'un arrivant ne lit pas le même
état, et le seul moyen de le voir sans relire les fichiers.

### Décision D8 : rester compatible `ubuntu-sdk-20.04` — et le défaut qu'elle a fait trouver

Le mainteneur a demandé pourquoi deux Qt, puis tranché : **on reste compatible
20.04**. La réponse à la question n'est pas un choix du projet —
`clickable.yaml` ne fixe aucun framework, `manifest.json.in` en déclare un seul
par paquet, et l'application n'embarque pas Qt : il y a deux Qt parce qu'il y a
deux populations d'appareils. Consigné au §13.3 du design, avec le comptage de
ce que la décision immobilise (réponse mesurée, pas supposée).

Ce comptage a trouvé un défaut, et c'est le seul du chantier qui soit
**invisible sur la cible où il se produit** : `qml/Main.qml`, deux gestionnaires
écrits `function onDragStarted()` / `function onMovementEnded()` dans un
`Connections`. Cette forme n'existe qu'à partir de Qt 5.15. Mesuré dans les
deux images de la chaîne, avec une sonde qui émet un signal devant deux
`Connections`, un écrit dans chaque forme :

| | Qt 5.12.8 (20.04) | Qt 5.15.13 (24.04) |
|---|---|---|
| `function onSignale() { … }` | **ne se connecte pas**, aucun message | se connecte |
| `onSignale: { … }` | se connecte | se connecte + **avertissement de dépréciation** |

Sur 20.04, la rangée d'icônes ne suivait donc pas le doigt qui glisse le pager,
sans un mot dans les journaux. Réécrite en forme classique, qui se connecte sur
les deux (mesuré ci-dessus). Le prix assumé est l'avertissement sur 24.04 ; sa
sortie est écrite dans `docs/QT6.md` : **43 gestionnaires dans 25 fichiers** à
reprendre au port Qt 6 (comptage par accolades, 27 décembre).

La règle n'était pas neuve — `docs/ARCHITECTURE.md` la donnait déjà. Ce qui
manquait était un **dispositif** : la documentation n'avait empêché aucun des
deux cas. `tools/debug/connections-syntax-check.sh` la tient maintenant, sans
Docker ni arbre de build, et il est la **première étape** du job CI `verify`.

Un geste de méthode à garder : ma première sonde affichait « aucune sortie » —
`Connections` enfant d'un `QtObject`, qui n'a pas de propriété par défaut, donc
le fichier ne compilait pas. **Rien affiché n'était pas un succès** ; sans le
`echo sortie=$?` ajouté pour comprendre, ce silence se lisait comme une absence
de défaut — exactement l'erreur que ce chantier signale ailleurs.

Vérifié : builds `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` (exit 0), sonde
QML sur les deux images, garde `connections-syntax-check.sh` (0 cas), YAML du
workflow relu par `yaml.safe_load`. **Non vérifié, appareil seul** : le
mouvement lui-même — la rangée qui suit un doigt sur le pager, puis se range à
l'arrêt du glissement. C'est le défaut que je corrige, donc c'est là que la
preuve manque le plus.

### Ce qui peut quitter le fil graphique : 3.8.e mesurée, et ce qu'elle a produit

La tâche 3.8.e valait « S » : est-ce qu'`U1db` s'importe dans un `WorkerScript`.
Elle fermait la seule question technique qui empêchait d'uniformiser le transport
du cache des flux. Elle est **répondue par la mesure**, dans les deux images, et
la sonde est restée dans le dépôt (`sh tools/debug/worker-capabilities-check.sh`)
parce que la refaire à la main a coûté quatre corrections de sonde.

| Observation | Qt 5.12.8 | Qt 5.15.13 |
|---|---|---|
| `Qt` dans le worker | objet | objet |
| `Qt.createComponent` dans le worker | **absent** | **absent** |
| `U1db` instancié dans le worker | impossible (module QML hors de portée) | idem |
| `U1db` instancié sur le fil principal (témoin) | Ready, objet créé | idem |
| `XMLHttpRequest` dans le worker | fonction, **requête menée à son terme** (prêt 4, statut 200, corps reçu) | idem |

Trois conséquences, dans l'ordre où elles comptent :

1. **le transport était déjà dans un worker** — `qml/helpers/CachedHttpRequest.js`
   est chargé par un `WorkerScript`. La mesure explique pourquoi cela fonctionne,
   ce que personne n'avait écrit ;
2. **la lecture du store et le `JSON.parse` qui la suit ne peuvent pas sortir du
   fil graphique** : le contenu n'existe que là où `U1db` est joignable. Ce
   n'est pas une dette à rembourser, c'est une limite — donc le plafond de 4 Mio
   posé plus tôt est bien la seule protection de ce chemin, et il ne faut plus
   chercher à le remplacer par un déport ;
3. une porte ouverte mais **non décidée** (3.8.g) : le parse du chemin *réseau*
   pourrait aller dans le worker existant. Mesuré sur bureau, même machine pour
   les deux routes, corpus de 4 000 entrées / 1,46 Mio : parse 20 ms, clonage de
   l'objet vers le fil principal **moins de 1 ms** (`Date.now()` a une
   résolution de 1 ms : « moins de 1 » et non « 0 »), clonage de la chaîne 5 ms,
   parse sur le fil principal 17-19 ms. Le passage ne coûte donc rien de
   mesurable. Ce qui arrête la décision : il faudrait passer l'objet **et** la
   chaîne (le store n'avale que du texte) et vivre un instant avec deux copies du
   graphe — sur un projet dont le premier axe est l'empreinte mémoire, ça se juge
   avec la base `VmRSS` du lot 2, pas avec un gain isolé.

Ce qui pouvait être gagné sans rien déplacer est appliqué (**3.8.f**) : la
décision de servir est prise **avant** de lire le corps. L'ancien code faisait
`JSON.parse` puis décidait ; sur la passe périodique avec une copie périmée et
l'appareil en ligne — le cas normal d'un flux déjà téléchargé — des centaines de
millisecondes étaient payées sur le fil graphique pour une réponse qui n'allait
nulle part. La décision est devenue une fonction pure à trois états
(`CachePolicy.serveDecision`, `fresh`/`stale`/`none`), testée, et le parse
n'arrive que dans les deux branches qui rendent quelque chose. Effet de bord
heureux : un document stocké illisible ne casse plus une demande qui allait de
toute façon au réseau.

**Le comparateur qui devait le prouver était d'abord faux.** Il annonçait 129
écarts sur 192 scènes et une économie de 24,7 %. Il ne chargeait pas les
constantes `SERVE_*` dans `loadLibrary`, donc comparait à `undefined` : toutes
les scènes « fresh » tombaient dans la branche par défaut. Corrigé, et une garde
ajoutée dans le comparateur même (les trois constantes doivent exister, sinon il
lève), le rejeu donne : **0 écart sur la décision rendue**, et 255 parses payés
ramenés à 129 sur la matrice. Le cas réel isolé (copie périmée, en ligne) passe
de 1 parse à 0.

C'est la deuxième fois en deux jours qu'un dispositif de ce chantier annonce un
résultat faux et que sa sortie ressemble à un fait (`ctest` qui écrit « Passed »
là où mon compteur cherchait « PASS » ; `basename ""` qui réussit avec une sortie
vide). La règle appliquée ici : un comparateur se teste en vérifiant qu'il
**pourrait** échouer — d'où la garde sur les constantes, qui est le seul énoncé
de ce fichier qui ait empêché une erreur.

Vérifié : `node tools/tests/run.mjs` **69/69** (8 nouveaux tests sur
`serveDecision`, dont « une copie refusée en ligne ne se parse pas ») ; builds
`ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` exit 0 ; sonde QML sur les deux
images, 87 fichiers compilent, 0 erreur ; QtTest 2/2 par cible. La sonde de
capacités des workers a été exécutée sur les deux images avec rapport reçu
(code retour 0 du script, qui vaut 1 si une image ne répond pas).

Non vérifié, appareil seul : le gain ressenti (parse d'un vrai flux sur un vrai
téléphone), le comportement u1db réel derrière la boucle, et la base mémoire qui
décidera 3.8.g.


### Le cache XMLTV ne se purge jamais (3.8.d analysée, pas codée), et la question D9

La tâche 3.8.d demandait d'aligner la politique d'échéance du cache XMLTV sur
celle du moteur. Établie en code avant de toucher quoi que ce soit, elle s'est
révélée plus simple et plus grave que prévu : **il n'y a pas de politique, et
l'application ne supprime jamais rien**. L'interface publique de `XmltvHelper`
n'expose aucune épuration, et trois familles s'accumulent sans borne :

| Ce qui s'écrit | Clé | Borné par |
|---|---|---|
| guide décompressé | `xmltv/<sha1(sourceUrl)>.xml` | le nombre d'URL **vues** — pas de purge |
| copie filtrée par fenêtre | `xmltv/<sha1(url\|début\|fin)>.xml` | le pas d'heure réel de la page, sans purge |
| icônes de chaîne | `xmltv-icons/<sha1(remoteUrl)>.<suffix>` | le nombre d'icônes rencontrées |

Le premier poste n'est pas une optimisation : **changer de source de guide laisse
derrière soi un fichier de plusieurs centaines de mégaoctets, pour toujours**
(l'en-tête du plugin documente « hundreds of megabytes » pour un flux national).
En revanche, la seconde partie de l'énoncé de la tâche — ne pas remonter les
corps de guides dans le cache HTTP u1db — est déjà respectée : le guide ne passe
pas par `CachedHttpRequest`.

**Elle n'est pas codée**, et le motif est consigné plutôt que masqué : la forme
correcte est pourtant claire (`pruneCaches(keepSourceUrls, maxAgeSeconds)`), mais
avec les noms de fichiers actuels on ne sait pas à quelle URL appartient une
copie filtrée — une épuration qui garde l'URL active supprimerait ses propres
fenêtres. Le rangement correct est un sous-répertoire par URL, donc un
déplacement des caches existants, donc une migration (`rename()`) qui ne se
valide pas sans un vrai cache sur un vrai appareil. Le blocage est la validation
de la migration, pas la conception : c'est ajouté au passage sur l'appareil
(`du -sh` du répertoire de cache, avec la base `VmRSS` du lot 2).

**D9, à trancher : la période globale s'applique-t-elle vraiment au guide ?**
Depuis `548a286`, l'âge maximum du guide suit `dataSync.periodMs` — une heure par
défaut. C'était uniformiser, ce que la règle du projet demande, et personne
n'avait écrit la conséquence : jusqu'à 24 téléchargements **complets** par jour
pour une page restée à l'écran ou voisine de l'écran (le pager garde les pages
adjacentes vivantes), chacun écrivant le guide **décompressé** sur le flash —
plusieurs gigaoctets écrits par jour pour une seule page, alors qu'une grille TV
est publiée à l'avance. Avant ce commit, l'âge maximum était de six heures.
Recommandation écrite au §14 du design : plancher à six heures, la période gardant
la main sur la commande (quand réveiller la page) et le plancher portant sur la
taille du corps ; le bouton « Reload » continue de forcer. Aucun changement de
comportement fait ici : c'est une décision du mainteneur, pas un retour en
arrière à appliquer en passant.

Une nuance est écrite dans le design et pas seulement ici, parce qu'elle borne le
défaut : `cacheDir()` est un `QStandardPaths::CacheLocation`, donc un répertoire
de *cache* au sens de Qt, qu'un système peut purger sous pression de stockage.
**Je n'ai pas vérifié qu'Ubuntu Touch le fait pour un paquet click** — c'est
justement une des raisons pour lesquelles aucune taille n'est affirmée ici. Ce qui est
établi sans appareil, c'est que l'application ne retire rien elle-même (les seuls
`remove()` du fichier portent sur un `QSet` mémoire).

Vérifié : l'accumulation est établie en lisant `xmltvhelper.cpp` (`:99`, `:270`,
`:107`) et `TvGuide.qml` (`resetWindow:151`, `shiftWindow:159`), l'absence
d'épuration en lisant `xmltvhelper.h`, l'absence de double stockage en vérifiant
que le guide n'appelle pas `CachedHttpRequest`. Les tailles citées viennent de
l'en-tête du plugin, **aucune taille n'a été mesurée sur appareil** — c'est
précisément ce qui manque.

### Le stockage local mesuré : trois hypothèses tombent, deux lignes corrigées

La tâche 3.8.b (uniformiser les quatre magasins locaux) reposait sur une idée
simple : même `openDatabaseSync`, même schéma miroir, donc un helper. Avant
d'écrire une ligne, j'ai fait deux choses qui n'avaient pas été faites : **mesurer
ce que rend `QtQuick.LocalStorage`** avec un nouveau dispositif
(`tools/debug/localstorage-capabilities-check.sh`, les deux images, même rapport),
et **comparer les quatre implémentations une à une**.

**Trois de mes hypothèses sont fausses, et c'est le résultat utile.**

1. « `save()` est cassé » : non. `parseInt(result.insertId)` lu sur un
   `SELECT last_insert_rowid()` **donne la bonne valeur sous Qt** — le résultat
   porte le dernier rowid de la connexion, en chaîne. J'avais écrit ce défaut dans
   un brouillon du registre ; il n'y est pas entré.
2. « écrire dans l'objet rendu par `ListModel.get(index)` est perdu » : non.
   Après `data = modele.get(0); data.nb = 42`, `modele.get(0).nb` vaut 42 (le
   témoin `setProperty` comparé dans la même étape). `RssModel.update`,
   `TodoModel.update` et `TodoModel.done` écrivent par ce chemin : ils marchent.
3. « les trois fonctions sans appelant ne sont que du code mort » : **faux dans un
   sens utile** — `RssModel.update` et `TodoModel.update` ne *peuvent pas* marcher
   (`rss.id` et `todo.name` référencent un nom qui n'existe pas dans leur portée,
   seule occurrence de ce nom dans leur fichier, aucun `id:` correspondant). Elles
   n'ont jamais échoué devant un utilisateur parce que personne ne les appelle.

**Ce qui est vrai et mesuré** (design §10.2, `AGENTS.md` règle 11) : une valeur de
colonne se lit sur la **ligne** (`rows.item(0).nb`) — sur l'objet résultat elle est
`undefined`, donc `NaN` après `parseInt` ; un identifiant de ligne erroné ne lève
rien (`rowsAffected = 0`), donc **une suppression qui rate est silencieuse** ; une
exception dans le corps d'une `transaction()` remonte à l'appelant **sans défaire**
ce que cette transaction a déjà écrit.

**Ce qui a été codé** (commit `7b08b26`) : quatre lignes dans deux fichiers, la
correction des deux lectures fausses (`count()` renvoyait `NaN`, sans appelant — un
piège tendu au premier qui s'en servirait) et l'identifiant inséré demandé par son
nom (`SELECT last_insert_rowid() AS id`, forme mesurée équivalente à l'ancienne,
étapes 8a/8b de la sonde) pour ne plus dépendre d'un champ que la règle WebSQL ne
promet pas. Ni tables ni noms de bases touchés : une base LocalStorage est
identifiée par son nom et sa version, les renommer ouvrirait une base vide.

**3.8.b est volontairement en sursis**, §10.1 du design, et la raison tient en une
phrase : comparées une à une, les quatre implémentations divergent sur **sept**
points (nature de l'objet, ouverture immédiate ou différée avec gardes, cardinalité
du schéma — `PlaylistManager` a deux tables avec clé étrangère et clé TEXT —,
granularité des transactions, stratégie d'erreur, resynchronisation du modèle,
déclencheur de la lecture). Un helper qui n'aurait porté ni les lots ni les gardes
aurait uniformisé trois fichiers sur quatre **en annonçant quatre fichiers
uniformisés**. Trois conditions de levée sont écrites (5bis.4 qui impose déjà un
point d'entrée d'ouverture ; un cinquième magasin ; 3.8.i).

**Deux tâches nouvelles**, conséquences directes de la mesure :
- **3.8.i** — protéger les transactions en lot de `PlaylistManager`
  (`savePlaylist:32`, `renamePlaylist:134`, aucun `try/catch` dans le fichier) :
  l'absence de retour arrière est mesurée sur le moteur, donc **bloqué appareil**
  pour ce qui est de la reproduire et de valider la reprise.
- **3.8.j** — sortir les trois fonctions qui ne peuvent pas marcher, avec la
  question au mainteneur : **réparer ou supprimer** ? « modifier l'URL d'un flux »
  et « modifier une tâche » sont peut-être des gestes prévus ; dans ce cas il faut
  les coder, pas les effacer.

Corrigé au passage, et c'était une faute à moi : les sous-sections du design
n'étaient pas numérotées comme leur section (§8.1-8.4 sous le §9, §9.1 sous le
§10), alors que les références déjà écrites dans les trois fichiers visaient la
numérotation attendue. Les titres ont suivi les références (§9.1-9.4, §10.1-10.2),
et les deux références qui désignaient la table d'uniformisation avec eux.

Vérifié : builds `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` exit 0 ; sonde QML
sur les deux images, 87 fichiers compilent, 0 erreur ; sonde LocalStorage exit 0
avec rapport sur les deux images ; `node tools/tests/run.mjs` 84/84 ;
`connections-syntax-check` 0.

Non vérifié, appareil seul : ajouter/supprimer un flux et une tâche dans une
session réelle, ajouter une piste à une playlist. Le dispositif prouve la forme des
données que le moteur rend, pas le geste de l'utilisateur ; la différence est écrite
à chaque fois que je la franchis.

### La carte des écritures du profil (5bis.1) : 131 écritures, et un tri qui ne triait pas

Trois extractions du même objet — un agent pour la table complète, un agent pour
un contrôle indépendant des compteurs, et ma propre extraction par script — ont
convergé sur les mêmes nombres : **85 propriétés**, **131 écritures**, 73
propriétés écrites, 12 jamais écrites. Converger a demandé à chacun de corriger
le même piège : `grep -E 'settings\.[A-Za-z_]+=[^=]'` donne **120** et **rate 11
écritures** dont le `=` termine la ligne (`qml/pages/home/Settings.qml:396`,
`:419`, `:928`, `:1140`…). Le motif qui convient est le lookahead `=(?!=)`.

La prémisse de départ est tombée elle aussi : il n'existe **aucun** accès
dynamique aux réglages (`settings[...]`, `Object.keys(settings)`,
`for…in settings` sont vides). Les deux lignes qui y faisaient penser,
`qml/Main.qml:162` et `:194`, sont des comparaisons de chaînes
(`if (key === "nextcloudAccountsJson")`) dans `protectSecrets()` (`:155`) et
`revealSecrets()` (`:188`).

**Ce que la carte a donné au-delà du tableau** (§8.5 du design) :

- cinq propriétés **mortes**, dont l'unique occurrence est la déclaration
  (`playlistNames`, `clockFontWordSpacing`, `clockTimeFormat`,
  `newsBackgroundOpacity`, `nextcloudCalendarName`), et sept **lues mais jamais
  écrites**, donc figées à leur défaut : `iconSize` est lu 32 fois et ne se règle
  plus nulle part, `formatHours` rend le mode 12 h de
  `qml/widgets/Clock.qml:122` inatteignable, et le repli
  `config.href || settings.href` sur `nextcloudCalendarHref` donne toujours une
  chaîne vide ;
- `qml/components/FeedsModel.qml` lisait `appSettings.mainFeedSortField` sans
  qu'aucune propriété de ce nom soit déclarée : `getValue()` rendait `false` pour
  toute ligne, donc `sort()` revenait **avant** son `clear()`, donc **ne triait
  rien**, et son appelant de `qml/pages/Rss.qml` ne signalait rien. Raisonement
  relu ligne à ligne, **pas observé à l'exécution** : c'est écrit comme tel à
  `docs/KNOWN_ISSUES.md` §2.20, avec la tâche 5bis.10 — **cette tâche est close
  le même jour par la suppression du mécanisme** (décision D10), donc les lignes
  citées ici n'existent plus et c'est volontaire : le journal décrit l'état du
  code au moment de la carte ;
- trois grossissements **sans purge** (`page`, `customIcon`,
  `pageConfigsJson`) : retirer une page (`qml/Pagemanagement.qml:304`,
  `qml/components/PagesModal.qml:82`) ne retire rien dans `pageConfigsJson` —
  `grep "delete " qml/Main.qml` est vide ;
- le tutoriel écrit la visibilité du widget météo
  (`qml/components/Tutorial.qml:108`) et ne la rétablit qu'à `stopDemo` (`:130`) :
  une session arrêtée entre les deux laisse un choix que l'utilisateur n'a pas
  fait.

La recommandation B (trois aires) n'est pas renversée : elle se réduit aux six
propriétés de la classe « réponse serveur ou chemin programme », et au seuil,
qui attend les mesures de 5bis.2. Une carte qui n'aurait montré que « le profil
contient des réglages et des données » n'aurait rien décidé de plus.

**Nouveau dispositif de vérification**, appelé à rester :
`tools/debug/doc-line-check.sh`, avec sa liste `doc-line-check.ignore` où chaque
exemption porte sa **raison** (uniquement des journaux de chantiers clos, qui
décrivent l'état du code de leur jour). Premier passage : 277 références
testées, 6 lignes hors portée pour 5 citations distinctes, toutes réelles
(corrigées au commit `8764f79`). Le dispositif a été **prouvé capable d'échouer**
sur un fichier de contrôle hors dépôt : 2 références fausses détectées, sortie 1.
Ce qu'il ne voit pas : le **sens** d'une citation (le mode `--print` sert à la
relecture humaine), et une référence sans nom de fichier : c'est le cas des lignes de
la table du §8.5, écrites « (`:848`) » parce que le fichier est le même pour toute
la table, et que la limite est dite dans l'en-tête du dispositif.

Corrigé en passant : `docs/ARCHITECTURE.md` §6.1 annonçait encore « ≈65
propriétés persistées » alors que son §8 dit 85 ; la tâche 9.9 est close.

Vérifié : `sh tools/debug/doc-line-check.sh` sur `docs/`, `AGENTS.md`, `SECU.md`,
`README.md` → 270 références testées, 0 hors portée, sortie 0 ;
`node tools/tests/run.mjs` 84/84 ; `sh tools/debug/connections-syntax-check.sh`
0. Aucun code d'application n'est touché par ce lot : la sonde QML et les builds
ne servent pas ici, et ne sont donc pas présentés comme passés.

Non vérifié : la taille réelle du fichier de profil et des quatre blobs
(**appareil**, 5bis.2) ; le comportement du tri RSS à l'exécution ; et qu'aucune
des propriétés marquées mortes ne soit lue par une page tierce dans
`~/.launchermodular/pages/`, ce qu'un `grep` du dépôt ne peut pas voir.

### ContactHelper écrivait les noms des contacts dans le journal (10.3)

Quatrième point de la tâche 10.3 soldé, et le premier de ceux-là qui était un
**défaut réel** et non une étrangeté à expliquer. `getContactById()` écrivait
en `qDebug()`, à chaque appel, l'identifiant du contact demandé puis la carte
« prénom + nom » trouvée : une publication déposait donc les noms des
correspondants de l'utilisateur dans les journaux système, et dans tout rapport
de bug envoyé avec (`SECU.md` §S11, nouveau).

Le garde est **celui qui existe déjà dans le dépôt** : `verboseLogs()`,
`QT_DEBUG` ou `LAUNCHERMODULAR_DEBUG=1`, comme dans `Terminalaccess` (§S8).
Pas d'invention, pas de dépendance entre plugins — la règle 5 d'`AGENTS.md`
interdit de lier deux plugins C++, donc le garde de huit lignes est dupliqué
plutôt que partagé, et c'est le bon choix ici.

**Le test a demandé une machinery honnête, pas un harnais de plus.** Il est
entré dans le harnais QtTest existant (`tests/contacthelper/`, appelé par
`tests/run.sh`, donc sur les deux frameworks). Sa forme est commandée par une
contrainte mesurée : `verboseLogs()` lit la variable **une fois** (une
`static`), donc un processus ne peut démontrer qu'un des deux états — le même
binaire est enregistré deux fois dans ctest, avec et sans la variable. Sans
variable le journal doit rester muet ; avec, la trace doit exister, sinon un
debug utile est perdu et personne ne s'en apercevrait.

**Prouvé capable d'échouer**, conformément à la règle tirée des mesures de
cette journée : garde remplacé par `verboseLogs()` toujours vrai,
`contacthelper-silence` échoue avec le message qui nomme la fuite, et
`tests/run.sh` sort en erreur (sortie 8 de ctest). Le dépôt est revenu à son
état garde avant le commit, et la suite est redevenue verte.

Ce que le test **ne couvre pas**, et qui est écrit dans le fichier : le contenu
réel d'un contact (aucun gestionnaire « galera » dans l'image Clickable) et
l'affichage des widgets `SearchContact`/`FavoriteContact`. Le test prouve la
règle d'écriture du journal, pas la lecture du répertoire.

Les trois autres points de 10.3 sont **expliqués** dans la tâche, ce qui n'est
pas la même chose que réparé : les lignes `Feed URL: unknown URL` viennent d'une
ligne de flux sans `rss_uri` en base (aucun garde à `RssModel.save()`, colonne
non contrainte) — une tâche 3.9 est ouverte pour la garde ;
**[corrige le 27 décembre, plus bas : cette origine est fausse, la sonde
`tools/debug/signal-param-probe-check.sh` a montré que le handler ne lisait pas
l'argument du signal ; la ligne vide en base reste possible mais n'expliquait
pas le journal]** ; la passe périodique
vue sous clé `tvheadend:` **sans uid** vient de ce que `tvHeadendKey()` accepte
un uid vide alors que son propre commentaire affirme que ces clés portent l'uid
de la page — deux pages dans ce cas partageraient une clé ; le coût de la
première ouverture de Kodi (T29) attend l'appareil.

Vérifié : `tests/run.sh` sur les deux frameworks — Qt **5.15.13** :
`xmltvcore` + `xmltvhelper` 2/2, puis `contacthelper-silence` +
`contacthelper-traces` 2/2 ; Qt **5.12.8** : même résultat, 2/2 et 2/2 ; builds
`ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` exit 0, `ContactHelper` compilé
et installé dans les deux ; `sh tools/debug/doc-line-check.sh` 0 hors portée ;
`node tools/tests/run.mjs` 84/84.

Non vérifié, appareil seul : qu'un vrai contact se lit toujours après le
changement (le chemin n'est pas testable sans répertoire de contacts), et que
les widgets qui l'affichent ne régressent pas. Note de méthode : `clickable run`
a besoin d'un terminal (le même appel échoue « the input device is not a TTY »
sinon) ; les lancements ci-dessus passent par `script -qec`.

### D9 et D10 appliqués : le guide a un âge à lui, le tri du flux n'existe plus

Deux réponses du mainteneur, appliquées séance tenante.

**D9 — guide XMLTV : 24 heures, ou un rechargement manuel.** Une constante
`guideMaxAgeSeconds` dans `qml/pages/TvGuide.qml` remplace le calcul qui suivait
`dataSync.periodMs`. Ce qui reste aligné : le moteur décide toujours **quand** la
page est réveillée (`syncKey`, `register` intacts) — la décision porte sur **la
taille du corps** téléchargé, pas sur la commande. Ce qui reste accessible à
l'utilisateur : tout passage forcé (bouton « Reload », tirage-pour-rafraîchir via
`dataSync.now()`) pose `tvGuide.forced` avant la comparaison d'âge, donc télécharge ;
et « jamais » (`periodMs = 0`) continue de vouloir dire jamais. La valeur choisie
diffère de la recommandation (un plancher à six heures) sur un point utile : elle
ne dépend plus du réglage global, donc régler la période sur « 15 minutes » ne
déclenche plus 96 guides complets par jour. Exception écrite à la ligne XMLTV du
§10.1, avec la condition qui la lèverait.

**D10 — le tri du flux principal est supprimé, pas réparé.**
`qml/components/FeedsModel.qml` passe de 96 lignes à 20 (un `ListModel` en
`dynamicRoles`, plus un en-tête qui explique que l'ordre est l'ordre d'arrivée).
Sont partis avec lui : le minuteur `listSortingTimer` de `qml/pages/Rss.qml` et
ses deux garde-fous, et `mainFeedSortAsc`, que plus rien ne lisait — la carte des
écritures passe donc de **85 à 84 propriétés** (131 écritures, 11 jamais écrites),
et tout ce qui est déclaré après la ligne 951 de `qml/Main.qml` est décalé de
deux lignes.

**Ce que la suppression coûte, écrit au lieu d'être tu.** Le minuteur servait
sans le savoir de fenêtre d'une seconde après le dernier canal analysé : pendant
cette fenêtre, `updateFeed()` refusait de repartir. Le garde restant est
`_mainFeed.refreshing`, qui ne couvre que les requêtes encore en vol, pas les
ajouts d'articles qui continuent après la dernière réponse. Ce n'était pas une
protection conçue — elle commençait au premier canal analysé, pas au dernier, et
le lot suivant pouvait déjà repartir juste après son expiration. Si une reprise
de lot en cours d'ajout est observée un jour, la correction est un **compteur de
canaux en cours d'analyse** (`channelItems` créé → relâché), pas un retour du
minuteur : la version « compteur » est ce que le code aurait dû dire.

Le « ce tri n'a jamais trié » reste un **raisonnement statique** : les deux
commits ne changent rien d'observable si le raisonnement est juste, donc
l'observation qui clôture est un coup d'œil à l'ordre de la page Flux, desktop ou
appareil — pas une compilation.

### La dérive que le contrôle des références ne voit pas (36 citations)

Le retrait des lignes a produit ce que `doc-line-check.sh` ne peut pas détecter :
une ligne décalée **existe**, donc le contrôle reste vert, mais elle ne dit plus
la même chose. Le premier passage du nouveau
`tools/debug/doc-line-drift.py` a repositionné **36 citations** dans sept
documents (contenu de la ligne, puis contexte de cinq lignes quand le contenu est
commun), et en a signalé **dix** dont le code n'existe plus — réécrites à la main
: le hotspot « tri avec `JSON.parse`/`stringify` » du §4 du design, la ligne du
journal du matin sur `FeedsModel`, les deux lignes du §2.20 de `KNOWN_ISSUES.md`,
et une du chantier clos `rafraichissement-periodique` (`qml/Main.qml:1240` →
`1222`).

Deux choses apprises en l'écrivant :

- **la base est le commit précédent, donc l'ordre des opérations fait partie du
  dispositif.** Relancé après la correction, l'outil a redemandé de déplacer 22
  citations (mode rapport, rien d'écrit) : c'est la preuve mesurée de la limite,
  et la règle « code et documents au même commit » est écrite dans son en-tête
  avec le nombre qui la justifie ;
- **les références sans nom de fichier lui échappent aussi**, comme au contrôle :
  dix-sept lignes de documentation citent `:980`, `:497`, `:33`… sans fichier. Le
  balayage a été fait à part, et seuls les cinq qui visaient les quatre fichiers
  touchés ont été corrigés (dont `nextcloudCalendarName` `:980` → `:978`).

Vérifié : builds `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04`, **amd64 et
arm64** (4 builds, sortie 0) ; `qml-compile-check.sh` sur l'arbre des deux
images — 87 fichiers compilent, 3 hors portée de la sonde (les `pragma Singleton`),
0 échec, y compris les quatre fichiers touchés ; `sh tools/debug/doc-line-check.sh`
— 388 références testées, 0 hors portée, 5 exemptées, sortie 0 ;
`node tools/tests/run.mjs` 84/84 ; `sh tools/debug/connections-syntax-check.sh` 0.

Non vérifié, appareil seul : l'ordre de la page Flux après la suppression du tri ;
et le téléchargement réel du guide à 24 heures (nécessite une page TvGuide
configurée et une journée). Le `du -sh` du cache XMLTV (3.8.d), qui dirait si
vingt-quatre heures est généreux ou nécessaire, attend toujours l'appareil.

### Un garde d'URL sans test trouvait public une adresse privée (10.4)

Préparer la tâche 3.9 (ne pas envoyer une ligne de flux sans URI exploitable)
voulait réutiliser `UrlGuard.isHttpUrl`. Cette fonction n'avait **aucun test**,
comme tout le fichier — et la règle du projet est qu'une fonction pure sans test
en reçoit un dans le harnais existant. `tools/tests/urlguard.test.mjs` ajoute
donc douze cas, et deux d'entre eux sont **tombés en échec sur le code en place**
avant toute correction :

- `isLocalHostUrl()` décidait les plages privées avec `indexOf("10.") === 0` et
  ses voisins. Un nom public comme `10.evil.example` — auquel n'importe quelle
  zone DNS peut répondre — passait donc pour un hôte de réseau local, et les
  trois pages de serveur (agenda Nextcloud, fichiers Nextcloud, TvHeadend)
  **taisiaient** pour lui l'avertissement « ce serveur est atteint en http non
  chiffré ». L'inverse aussi était faux : le nom d'hôte était découpé avec
  `split(":")` avant d'être lu, ce qui laissait `[` pour tout l'hôte de
  `http://[::1]:8080`, donc un serveur de bouclage était **averti**.
- corrigé en jugeant les quatre plages sur les octets analysés (quatre étiquettes
  numériques exigées : un nom n'est jamais pris pour une adresse) et en lisant un
  littéral IPv6 entre ses crochets.

Ce que la correction coûte, écrit au lieu d'être tu : un nom DNS joker placé
devant une adresse réellement locale (`192.168.1.50.nip.io`, usage d'atelier pour
les NAS et les caméras) reçoit désormais l'avertissement. Le distinguer d'un nom
choisi par un attaquant demanderait de résoudre le DNS — dans un garde dont le
travail est de juger ce qui a été tapé, hors ligne. Le choix est donc assumé et
le cas est épinglé dans la suite.

Ce que cette fonction **ne fait pas** importe pour la lecture du défaut : elle ne
pilote aucun envoi d'identifiants, les champs enregistrent ce que l'utilisateur a
tapé dans les deux cas. Seul l'avertissement bouge — c'est la seule retenue qui
restait à l'écran, donc sa suppression valait la correction, pas un incident.

Vérifié : `node tools/tests/run.mjs` 96/96 (84 + 12), avec l'échec préalable
2/12 sur le code d'avant ; `sh tools/debug/doc-line-check.sh` sortie 0 ;
`python3 tools/debug/doc-line-drift.py qml/helpers/UrlGuard.js` — 0 citation
repositionnée, aucun document ne cite de ligne de ce fichier ; node relit le
fichier corrigé, ce qui tient lieu de contrôle de syntaxe pour une
`.pragma library`.

Non vérifié : l'affichage réel de l'avertissement sur les trois pages (desktop ou
appareil — c'est un `visible:` de `Label`), et `Qt.openUrlExternally` derrière
`isHttpUrl`, qui relève du device. Le lot 3.9 attend de son côté le résultat de
la trace du `data` dans la chaîne de cache, qui dira si le journal
« Feed URL: unknown URL » vient bien d'une ligne de flux sans URI.

### Le handler lisait un nom que le signal ne déclare pas (mesuré)

La trace demandée sur la chaîne de cache a répondu autre chose que la question.
Elle excluait d'abord la piste « le cache perd le contexte » — chaque émission de
`qml/helpers/CachedHttpRequest.qml` (`:103`, `:107`, `:110`, `:220`) transporte
l'objet reçu par `send()`. Mais elle montrait que le handler de
`qml/pages/Rss.qml` ne lit **pas** l'argument émis : il lit `data`, alors que le
signal déclare `responseDataUpdated(var response, var id)`
(`qml/helpers/CachedHttpRequest.qml:10`).

Ce que devient ce `data` est une règle de portée du moteur, donc une question de
mesure, pas de lecture. `tools/debug/signal-param-probe-check.sh`, dans les deux
images maintenues :

- **aucune exception** — `data` résout sur la liste `Item.data` héritée de la
  racine, un objet sans clé `url` ;
- lire le paramètre déclaré rend bien l'objet émis, **y compris quand ce
  paramètre s'appelle `id`** (`id-est-emetteur:false`, `id-est-racine:false`) ;
- un paramètre renommé (`requestId`) rend la même chose, ce qui laissait le
  choix de la forme au correctif.

Le coût du défaut n'était pas le journal. `channelData.feedUrl` portait « unknown
URL » jusqu'à `qml/Jslibs/Processing/FeedItemsParser.js:6-12`, où le **domaine**
d'un article se dérive de cette valeur : chaque article affichait donc le domaine
« unknown », et un flux sans titre portait le nom « unknown ». C'était invisible
hors `DEBUG_MODE`, et aucune erreur n'était levée.

Corrigé en lisant le paramètre déclaré (`qml/pages/Rss.qml:551`), consigne écrite
dans `AGENTS.md` : dans un gestionnaire d'abonnement, on ne lit que les noms que
le signal déclare.

### Un `send()` répondait deux fois (démontré en lisant, corrigé)

Le même fichier rendait un second service : une copie périmée servie depuis le
magasin émet `responseDataUpdated` **et** rend 1, « au-delà de la fenêtre, va
donc aussi sur le réseau » (`qml/helpers/CachedHttpRequest.qml:243`). Le succès
réseau est volontairement tu quand une copie a déjà répondu (`:102`), mais les
**deux chemins d'erreur ne l'étaient pas** : la retente ratée émettait
`requestError` pour une requête déjà répondue. Or `qml/pages/Rss.qml:358` compte
**une réponse par requête** et refuse toute réponse qui arrive après que son
compteur atteint 0 (`:458`). Dans un lot de plusieurs flux, la retente ratée d'un
flux qui avait une copie stockée pouvait donc clore le lot et **faire disparaître
silencieusement les articles d'un autre flux**. Garde symétrique appliquée aux
deux émissions (`:116`, `:121`).

État de la preuve, dit tel quel : la séquence est **établie en lisant**, pas
observée. Ce qui la clôture est un appareil avec deux flux dont un a une copie
stockée, réseau coupé, et vérifier que les articles de l'autre flux arrivent
quand même. La sonde QML ne suffit pas ici : il faut le magasin U1db, donc une
vraie configuration de flux.

Ce que la carte du chantier avait manqué, et qui vaut règle : la première
explication des lignes « unknown URL » tenait sur une prémisse non vérifiée —
« l'appelant transmet toujours `{"url": ...}` » ne dit rien du soin que le
**destinataire** prend pour le lire. Une explication qui commence par « X est
toujours transmis » doit d'abord regarder ce que le code appelé lit.

Vérifié : builds `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` amd64, sortie 0 ;
`qml-compile-check.sh` sur les deux images pour les deux fichiers touchés
(`pages/Rss.qml`, `helpers/CachedHttpRequest.qml`), 2 compilent, 0 échec dans
chacune ; la sonde de signal rend 0 dans les deux images et un rapport de quatre
lignes par image ; `node tools/tests/run.mjs` 96/96 ;
`sh tools/debug/connections-syntax-check.sh` 0 ; `sh tools/debug/doc-line-check.sh`
sortie 0.

Non vérifié : un lot réel de flux RSS (desktop ou appareil) montrant les domaines
corrects ; le scénario réseau coupé ci-dessus ; et le fait que la sonde ne
couvre que le fil principal, pas le trajet `WorkerScript` — ce trajet est déjà
mesuré par `tools/debug/worker-capabilities-check.sh` pour la disponibilité de
`XMLHttpRequest`, pas pour la fidélité de l'`id` à travers la sérialisation.

### La boucle d'envoi ne part plus sans adresse (3.9), et une croyance sur la
### sonde de compilation est tombée en route

Trois choses, dans l'ordre où elles se sont présentées.

**1. Le prédicat, et pourquoi `isHttpUrl` ne suffisait pas.** `UrlGuard.isHttpUrl`
juge le schéma et rien d'autre — c'est exactement ce qu'il faut derrière
`Qt.openUrlExternally`, mais `https://` y passe et ne répond jamais. La boucle
d'envoi avait besoin de « cette adresse nomme-t-elle un hôte », donc
`hostOf` a été extrait du garde du réseau local (il y découpait déjà
l'autorité) et `hasHttpHost` posé dessus : les deux règles lisent maintenant
l'autorité au même endroit. Les quinze cas de `tools/tests/urlguard.test.mjs` ont
été écrits avant l'implémentation et montraient l'échec (`ReferenceError: hostOf
is not defined`), et la suite `isLocalHostUrl` est restée verte après l'extraction
— c'est elle qui prouve que le découpage n'a pas bougé.

**2. La boucle, jugée avant l'écran.** `qml/pages/Rss.qml` construit maintenant
la liste des adresses envoyables **avant** de vider `feedList` : une ligne vide
ne peut plus effacer les articles pour une requête qui ne partira pas, et
surtout `pendingFeeds` ne compte que les requêtes parties. C'était le point
délicat de la tâche : la formulation d'origine disait « sautée et comptée », et
compter une ligne qu'on n'envoie pas, c'est retenir le lot jusqu'au watchdog. Les
lignes sautées vont donc à `failedFeeds`, qui a déjà un message
(« %1 feed(s) could not be loaded ») — pas de nouvelle chaîne à traduire pour ça.
À l'entrée, `RssModel.save()` refuse et rend `false`, et la page de réglages le
lit : si les deux contrôles se contredisent un jour, l'utilisateur voit un
message au lieu d'un champ qui se vide sans que le flux apparaisse.

`update()`, l'autre écriture de `rss_uri`, n'a **pas** reçu la garde, et la
raison est dans le fichier : elle lève un `ReferenceError` avant d'y parvenir et
n'a aucun appelant (`docs/KNOWN_ISSUES.md` §4.11). Ajouter une ligne qu'aucun
chemin ne court n'aurait rien gardé du tout.

**3. Ce que la sonde de compilation ne voyait pas.** En ajoutant
`import "../../helpers/UrlGuard.js"` dans le singleton `RssModel`, le risque
signalé par la règle 7 d'`AGENTS.md` était un import introuvable. La sonde de
compilation a été essayée sur ce cas, dans l'arbre de build : **un fichier
`RssModel.qml` dont l'import pointe vers un module inexistant laisse
`pages/rss/Settings.qml`, qui utilise ce singleton, compiler vert** — le moteur
ne résout les imports d'un singleton qu'à son premier usage. `AGENTS.md`
affirmait que cette sonde était « le seul dispositif qui voie un module QML
manquant avant l'appareil » ; l'affirmation est maintenant bornée, la ligne est
au tableau de §12, et la règle 7 dit le cas particulier du `pragma Singleton`.

Cela a fait `tools/debug/rss-model-guard-check.sh`, qui charge le singleton par
un répertoire de module avec `qmldir` (`QQmlComponent` refuse un fichier
singleton : « pragma Singleton files cannot be used by QQmlComponent », mesuré),
appelle les quatre refus, vérifie qu'aucune ligne n'écrit en base, et fait
l'insertion d'une adresse valide. Deux cibles : le fichier tel que le build le
livre, et le même avec `DEBUG_MODE` remplacé par `false` — `DEBUG_MODE` est une
propriété de contexte du C++ (`debugflags.cpp:33`) que `qmlscene` ne fournit pas,
et c'est `Component.onCompleted` du singleton, qui appelle `buildModel()`, qui le
montre en une ligne d'erreur attendue. Sans le mutant, le chemin d'insertion
serait inaccessible et la sonde ne prouverait que les refus.

Elle est verte dans les deux images maintenues et **montrée capable de tomber**
sur deux copies : import absent (aucun rapport du tout — c'est ce que fait un
module introuvable, et le script le dit), garde neutralisée (`refuse-vide:true`
et quatre lignes écrites en base). La version initiale de la sonde était trop
silencieuse pour servir de preuve : une exception dans un appel emportait
`Component.onCompleted` et faisait disparaître les onze lignes suivantes, donc le
diagnostic devenait « rien ne vient » au lieu de « cet appel lève » ; chaque appel
est maintenant seul dans son `try`, et une levée est une ligne nommée.

Vérifié : builds `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` amd64, sortie 0 ;
`qml-compile-check.sh` sur `pages/Rss.qml`, `pages/rss/Settings.qml`,
`pages/rss/RssModel.qml` dans les deux images (les trois compilent dans chacune, 0 échec) ;
`rss-model-guard-check.sh` sortie 0 dans les deux images, sortie 1 sur les deux
copies ; `node tools/tests/run.mjs` 99/99 ;
`sh tools/debug/connections-syntax-check.sh` 0 ; `sh tools/debug/doc-line-check.sh`
398 références, 0 hors portée, sortie 0 ; `doc-line-drift.py` sur les quatre
fichiers de code touchés — 20 citations repositionnées, 1 réécrite à la main (la
ligne de la carte §8.5, décalée par l'`if` ajouté autour de l'écriture de
`rssFeedChanged`), les non résolus signalés étant soit la tâche 3.9 elle-même
(réécrite), soit des citations déjà anciennes portées par `.ignore` avec leur
raison ; `po/` restauré après chaque build.

Non vérifié : un profil réel contenant une ligne vide (desktop puis appareil) —
c'est l'observation qui ferme la tâche côté page, la sonde ne couvrant pas la
boucle d'envoi ; l'affichage du message d'ajout refusé (le cas exige que les deux
contrôles de la page se contredisent) ; et la nouvelle chaîne « That address could
not be saved » n'est dans aucun `.po` avant la prochaine passe d'extraction.

Le `verify` de `.github/workflows/main.yml` reçoit les deux dispositifs nouveaux
(sonde de signal, garde `RssModel`) avec la limite de la sonde de compilation
écrite à côté — le job n'a toujours jamais tourné sur GitHub Actions.

### Inventaire applicatif : cartographie, quatre decisions, et trois lignes de
### documentation qui disaient faux

La tâche 3.8.c (inventaire piloté par le moteur + copie persistée) a été cartographiée
en lecture seule, puis les affirmations vérifiables ont été revérifiées à la main.
Trois choses en sortent.

**1. Quatre décisions, écrites avec leur recommandation (§13.4).** Destination de
la copie, contenu et borne, déclenchement d'une source locale, et la clé. La plus
substantielle est la troisième : la consigne « uniformiser par défaut » dirait
« enregistrer l'inventaire sur la période globale », mais un balayage de disque
récurrent toutes les N minutes est un coût sans donnée nouvelle — l'invalidation
d'une source locale est événementielle (installation, désinstallation, tire-vers).
C'est donc une exception d'uniformisation, et la règle du projet veut qu'elle
soit écrite avec la condition qui la lève, pas seulement décidée. La deuxième est
un piège de cohérence : les deux modèles cités en exemple (agenda, dossiers)
derogent à D1 en écrivant leur copie dans `Qt.labs.settings`; les imiter ferait
entrer 3.8.c comme dette, à corriger par 5bis.3.

**2. Deux mesures manquent et elles sont appareil** : le nombre de `.desktop` vus
sur l'appareil de référence et le `VmRSS` du lot 2. Sans eux, la borne de la copie
et le bénéfice attendu restent des estimations — §4.2 du design le dit déjà
(« constaté, non mesuré ») et je ne l'ai pas chiffré davantage.

**3. Trois lignes de documentation disaient faux, corrigées.** `ARCHITECTURE.md`
plaçait `subscriber()` à la ligne 340 de `DataSync.qml` (cette ligne est un
`return` dans `start()` ; la fonction est ailleurs dans le fichier,
`qml/helpers/DataSync.qml:415` au 28 décembre) et listait `FavoriteApp` comme
utilisateur
d'`AppHandler` alors que ce fichier n'en a **que l'import** (comptage : 0 usage) —
tandis que `components/Tutorial.qml` l'utilise et n'y figurait pas. Le design §4.1
décrivait encore les minuteurs « maintenant » des guides TV « sans condition de
visibilité » : le code porte `running: tvGuide.visible` (`:805`) et
`running: tvheadend.visible` (`:556`) depuis la correction, et §8.1 citait les
quatre blobs JSON du profil à `:964/:967/:973/:979` alors qu'ils sont à
`:962/:965/:971/:977`.

Ces quatre erreurs passaient `doc-line-check.sh` : toutes désignent des lignes
qui existent. C'est la deuxième fois en deux jours que la borne est atteinte par
un chemin différent (hier une citation fausse déjà dans la base, aujourd'hui des
citations justes devenues fausses sur des fichiers que le lot ne touchait pas,
donc que `doc-line-drift.py` ne regarde pas). Ce que ça vaut comme méthode : la
revue de sens reste le seul contrôle qui voie ces erreurs-là, et elle se fait
quand on relit la documentation contre le code, pas quand on lance un outil.

**4. Défaut adjacent signalé, pas réparé** : `plugins/AppHandler/apphandler.h:38`
déclare `Q_INVOKABLE void hideFav();` sans définition nulle part. Le build est
vert parce qu'un module QML est un objet partagé et tolère un symbole de fonction
non défini — mesuré : `nm -D --undefined-only` sur le `libAppHandler.so` construit
rend `U _ZN10AppHandler7hideFavEv`. Consigned `docs/KNOWN_ISSUES.md` §4.15, avec la
frontière de la preuve écrite : ce qui est vérifié (déclaration, absence de
définition et d'appelant, symbole non défini dans le module) et ce qui ne l'est
pas (ce que fait le chargeur au moment de l'appel — une erreur de recherche de
symbole n'a pas été provoquée volontairement).

Vérifié : `nm -D` sur le module construit (aarch64) ; comptage des usages
d'`AppHandler` par fichier ; emplacements relus (`DataSync.qml:415`,
`TvGuide.qml:819`, `TvHeadend.qml:571`, `Main.qml:991/965/971/977`,
`Home.qml:931`, `apphandler.cpp:39-43/57-68/426-435`) ; après corrections,
`sh tools/debug/doc-line-check.sh` sortie 0 et `git diff` relu.

Non vérifié : tout le reste de la cartographie qui demande l'appareil (coût du
scan, nombre de `.desktop`, `VmRSS`) ; et le comportement d'un appel à `hideFav()`,
volontairement pas provoqué.

### L'appareil est revenu : premieres mesures, quatre decisions gravees, et deux
### defauts que seul un journal d'appareil montre

Le telephone etait branche et l'application ouverte. J'ai pris ce qui etait
prenable en **lecture seule** (aucune installation, aucun relancement, aucune
ecriture sur l'appareil), et le mainteneur a tranche les quatre questions que la
cartographie de 3.8.c posait (D11).

**La premiere chose utile etait d'identifier le build.** Le paquet installe est
`2.5.0`, et les quatre fichiers que j'avais touches dans le lot 3.9 ont le **même
md5** sur l'appareil et dans l'arbre de `1f4a6fb`. Sans ça, aucun des chiffres qui
suivent ne serait imputable à quelque chose : la documentation dit souvent
« mesuré sur l'appareil » sans dire quelle machine et quel code.

**Ce que je pensais savoir sur la taille des choses était faux dans le sens
intéressant.** Le fichier de profil fait 35 559 octets — il n'est pas gros. Mais
**une seule de ses 85 lignes en fait 14 930** (l'instantané d'agenda), donc 42 %
du fichier est réécrit à chaque passe de synchronisation alors qu'il s'agit d'un
cache. L'argument de la tâche 5bis.3 change de nature : ce n'est pas « le fichier
est trop gros » (il ne l'est pas), c'est l'amplification d'écriture. Et à
l'inverse, l'empreinte XMLTV, que je décrétais en « centaines de Mo par URL
abandonnée », est de 9,6 Mo sur ce profil — 3 fichiers, dont un de 7,9 Mo — donc
le premier poste disque de l'application, mais à une échelle qui ne demande pas
d'agir en panique. J'écris les deux chiffres, y compris celui qui fait moins
grave que prévu.

**Deux défauts que je n'aurais pas trouvés en lisant le code.** D'abord
`qml/pages/clock/Settings.qml:61` : un `Column` avec `anchors.fill: parent` dans
un `Flickable`, et des enfants ancrés sur leurs frères. Qt l'annonce mot pour mot
— « Column will not function » — et le téléphone en a imprimé **292 en
trente-cinq secondes** (01:19:38 → 01:20:13, le reste de la session etant silencieux sur
ce point), soit ~8 par seconde. Le mécanisme est lisible dans le fichier (`:63` l'ancre, `:72` et
`:100` les enfants, `:57` le `contentHeight` qui devient la hauteur du
viewport) ; en revanche **je n'affirme pas que le bas de la page soit
inatteignable**, je l'infère, faute d'avoir pris une capture d'écran ni touché
l'écran. C'est consigné §2.23 avec la frontière écrite, et la tâche 4.6 porte en
préalable qu'une validation visuelle est obligatoire — un avertissement de
mise en page ne dit pas à quoi la page doit ressembler.

Sur ce flot, **j'ai écrit deux chiffres faux avant d'avoir le bon**. La première
comptabilisation, agrégée par seconde dans le journal, montrait des groupes de
11 à 30 lignes entre 01:19 et 01:20 ; j'en ai déduit « 292 en 8 minutes », puis,
en voyant que ma fenêtre de recherche commençait à 01:12, « 292 en 12 minutes ».
La commande qui a tranché, lancée en dernier parce qu'elle était la plus lente,
dit : 292 au total, première à 01:19:38, dernière à 01:20:13. **Trente-cinq
secondes.** Les deux chiffres précédents n'étaient pas imprécis, ils changeaient
la nature du fait : 292 avertissements en 8 minutes décrit un bruit de fond ; 292
en 35 secondes décrit un burst à ~8 par seconde pendant une visite de page, ce
n'est pas le même diagnostic ni la même urgence. Leçon tenue : sur un comptage,
la requête qui donne le premier et le dernier horodatage fait partie de la mesure,
pas de la précision après coup — et une correction déjà écrite dans trois fichiers
se corrige six fois dans quatre fichiers (design, trois fois dans
`KNOWN_ISSUES.md`, tâche, journal) : corriger une mesure, c'est refaire le tour de
ses citations, pas seulement le paragraphe où on l'a lue.

Ensuite six `QObject::startTimer: Timers cannot be started from another thread`
et cinq `killTimer` en douze minutes d'usage réel, sans nom de fichier ni ligne.
Les deux seuls `QTimer` des plugins (`networkhelper.cpp:97`,
`xmltvhelper.cpp:374`) sont atteints depuis des gestionnaires de `QNetworkReply`
sur le thread de l'objet : **rien ne prouve que l'un des deux soit en cause**, et
§2.24 ne le dit pas. Ce que vaut l'observation : un minuteur démarré du mauvais
thread ne se déclenche jamais, donc le symptôme est une fonctionnalité silencieuse
en panne — précisément la classe de défaut invisible dans l'interface et
indétectable à la lecture. Le consigner sans l'attribuer, c'est laisser le point
de départ d'une reproduction ciblée.

**Le `VmRSS` n'est pas la base de référence et je ne l'appelle pas ainsi.** Neuf
lectures, 238 à 389 Mio, médiane ≈ 312 Mio pour 5,3 Gio de RAM, soit ~6 % de la
mémoire pour un lanceur. La courbe n'est pas monotone (+88 Mio en deux minutes,
puis −155 Mio) : dans cette fenêtre ce n'est pas une fuite. `RssFile` est stable
(165-172 Mio), c'est `RssAnon` qui bouge — donc la mémoire que le processus
alloue lui-même. Mais l'état de l'écran n'était pas contrôlé (le mainteneur
naviguait, TvHeadend et les réglages d'horloge ouverts), et le protocole §7.1
veut trois relances au repos, 30 s après le rendu. Une relance est une action sur
l'appareil : la tâche 5.1 reste ouverte, avec ce relevé comme point de départ, et
j'écris les deux ce qui manque plutôt que de faire passer 9 nombres pour une
base.

**D11, et une conséquence qui ne m'arrange pas.** Copie hors du profil,
rafraîchissement événementiel (l'exception d'uniformisation est actée et écrite),
règle d'uid vide rendue mécaniquement vraie. La mesure de Q2 donne 79 `.desktop`
(40 système + 39 utilisateur, aucun doublon), 214 336 octets, 0 conteneur
Libertine. Donc le balayage est un **parsing d'environ 210 kB**, pas un
aller-retour réseau : le bénéfice de 3.8.c n'est pas de la même nature que pour
l'agenda ou les dossiers, et la durée réelle du scan — qui seule permettrait de
confronter le coût « M » de la tâche à son gain — n'est pas mesurée, car elle
exige de relancer l'application avec le journal. Je l'écris au §13.4 au lieu de
laisser l'hypothèse favorable tenir la tâche.

**Également noté, en bas de page** : le moniteur de performance du scene graph
s'arrête tout seul après ~30 avertissements de frame lente (`Too many warnings
were given`), ce qui **borne la méthode** de la tâche de recensement des frames
lentes — un usage plus saccadé que ça n'imprime plus rien. Et `AppHandler` passe
par sa boucle pour une entrée sans `Exec` (`No path for: "X support"
"xwayland.qtmir.desktop"`, `apphandler.cpp:153`).

Vérifié : identification du build par md5 (4 fichiers, appareil contre `1f4a6fb`) ;
comptages et tailles lus sur l'appareil en lecture seule (`du`, `wc`,
`sqlite3 -readonly`, `/proc/<pid>/status`) ; mécanismes relus dans le code
(`qml/pages/clock/Settings.qml:57/61/63/72/87/100`, `networkhelper.cpp:97`,
`xmltvhelper.cpp:374`, `apphandler.cpp:153`) ; `sh tools/debug/doc-line-check.sh`
après les ajouts, sortie 0 ; `git diff` relu.

Non vérifié : la base §7.1 (3 relances au repos — action sur l'appareil
nécessaire) ; la durée du balayage d'inventaire sur l'appareil ; la cause des
minuteurs inter-threads (aucune reproduction ciblée faite) ; ce que voit
l'utilisateur sur la page de réglages de l'horloge (aucune capture) ; les frames
lentes en scénario défini (la capture était fortuite) ; et tout ce qui demande un
profil différent de celui du mainteneur (le cache u1db à 2 documents est un état
donné, pas une moyenne).
### La règle d'uid vide est codée, et la sonde a trouvé la régression avant
l'appareil

Quatre décisions du mainteneur (D11) portaient sur l'inventaire applicatif ; la
quatrième — rendre mécaniquement vraie la règle « ces clés portent l'uid de la
page » — était indépendante de la copie d'inventaire et donc codable séance
tenante. Elle est codée. Ce qui s'est passé pendant qu'on la codait vaut d'être
écrit, parce que ce n'est pas ce qu'une relecture aurait donné.

**La consigne du mainteneur a changé le design de la garde, pas seulement sa
formulation.** Sa réponse à ma question était : pas de clé vide, « sinon tu
désynchronise ». J'avais écrit un moteur qui refuse une clé vide. Lui a lu ce que
ça voulait dire pour l'utilisateur : une demande perdue. La nuance est réelle et
le code en dépend — refuser une clé vide est juste **à condition qu'aucune demande
de l'utilisateur ne soit mangée par ce refus**. D'où deux choses que je n'aurais
pas faites sans cette phrase : les refus sont en `console.warn` hors `DEBUG_MODE`
(un refus muet est une demande perdue), et surtout les trois actions Rechargement
sont `enabled` seulement si la page tient sa clé (`qml/pages/TvHeadend.qml:42`,
`qml/pages/TvGuide.qml:45`, `qml/pages/NextcloudFolders.qml:44-48`). Un bouton grisé
se voit ; une pression qui ne fait rien se lit « bouton mort », et c'est
exactement la plainte du 27 décembre sur la page d'actualités. Le moteur n'est
plus qu'un filet sous cette décision des pages.

**La sonde a trouvé une régression que mon propre changement introduisait.**
`activity("")` répondait `forced`. Rien dans la relecture ne criait : entre deux
passes, `engine.running` vaut `""`, donc comparer une clé vide à l'état du moteur
donne `"" === ""` → vrai → « resynchronisation forcée en cours ». Avant mon
changement, aucune page ne manipulait de clé vide (les fabricants en fabriquaient
une plate), donc le chemin était mort. Après, il devient le chemin normal d'une
page dont l'uid n'est pas encore arrivé — et `qml/pages/NextcloudFolders.qml:732`
lit `activity(syncKey)` sans condition. Le bout du chemin : une barre de
chargement éternelle sur une page non configurée. La sonde l'a rendu à sa première
exécution (`activite-vide:forced`), avant tout build sur appareil ; la garde est
maintenant dans `activity()` (`qml/helpers/DataSync.qml:311-320`) et l'attente
`activite-vide:none` est dans le script.

**La sonde s'est aussi trompée elle-même une fois, utilement.** Sa première
version passait `moteur.refreshStub` — une fonction *déclarée* sur l'objet — comme
gestionnaire de rafraîchissement. Le moteur l'a traitée comme absente :
`register()` sortait sur `!refresh`, aucune clé n'était enregistrée, et le rapport
concluait « le moteur refuse une clé valide ». C'était faux, et le diagnostic
ressemblait à un défaut du moteur. Deux corrections : la sonde passe une fermeture
tenue dans une propriété `var`, et elle rend `typeof` de son gestionnaire **avant**
toute attente (`stub-appelable:function`) — sinon un harnais cassé se confond avec
une décision du moteur. C'est la deuxième fois en trois jours qu'un dispositif de
preuve doit d'abord prouver qu'il fonctionne (l'autre fois : la version muette de
`rss-model-guard-check.sh`, qui acceptait tout et le disait aussi bien).

**Un troisième défaut, ni à moi ni visible avant la garde.** Le test de
`requestListing()` comparait `subscribedKey !== syncKey` pour détecter « pas encore
d'uid ». Avec des fabricants qui rendent `""`, les deux sont vides : la comparaison
ne voyait plus rien et la demande tombait jusqu'au moteur. Test réécrit sur la clé
elle-même (`qml/pages/NextcloudFolders.qml:147-162`).

**Ce qui sert de preuve.** `tools/debug/datasync-key-check.sh` charge le
`DataSync.qml` que le build livre (copié à côté de la sonde, instancié sous le nom
`Engine`), dans les deux images maintenues, sur deux cibles : le fichier tel que
livré, et le même avec `DEBUG_MODE` remplacé par `false`. La mutation n'est pas un
ornement : sans elle `register()` lève sur la propriété de contexte (fait déjà
mesuré le 27 décembre) et le chemin d'une souscription **valide** — inscription,
drapeau `forced`, horodatage de la réponse, désinscription — est inatteignable,
donc une sonde qui ne vérifierait que les refus laisserait passer un moteur qui
refuse tout. Dix-sept attentes rendues sur les deux cibles, six de plus sur la
cible mutante.

Vérifié : builds `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` en amd64, sortie 0
(`po/` restauré après chacun, `clickable build` réécrit les 64 fichiers) ;
`tools/debug/datasync-key-check.sh` **sortie 0 dans les deux images** (Qt 5.15.13
et 5.12.8), avec sur la cible mutante `register-valide-cles:1`, `now-valide:force`,
`reponse-horodatee:horodate`, `cle-plate-absente:oui` ; **sortie 1 sur deux copies
montées pour tomber** — fabricant plat restauré (`cle-guide-vide:'tvguide:'`,
sortie 1) et garde d'activité retirée (`activite-vide:forced` dans les deux cibles,
sortie 1) ; `tools/debug/qml-compile-check.sh` sur les quatre fichiers touchés,
dans les deux images (4 compilent, 0 échec) ; `node tools/tests/run.mjs` 99/99 ;
`sh tools/debug/connections-syntax-check.sh` : 0 handler en forme inline ;
`python3 tools/debug/doc-line-drift.py --apply` sur les quatre fichiers de code —
**58 citations repositionnées dans 7 documents**, et 8 non résolues reprises à la
main parce que le code cité n'existe plus : les fabricants d'avant (`:49-51`), le
commentaire du bloc `subscribers` (`:78-79`), et deux citations de `subscriber()`
qui visaient déjà faux (la fonction est à `:415`) ; dont une phrase de ce journal
qui *raconte* cette erreur et qui ne devait donc pas voir son numéro bouger — le
drift l'a signalée comme ambigu `[387, 388]` au lieu de la déplacer, ce qui est le
bon comportement mais ne se repère qu'à la lecture. Job `verify` de
`.github/workflows/main.yml` recevant le nouveau dispositif (décision D4).
Documentation : design §13.4 (Q4 réécrit : ce que la correction fait, les trois
boutons, le défaut trouvé par la sonde), tâches 10.3 soldée et 3.8.c signalée,
`docs/KNOWN_ISSUES.md` §2.25 + ligne 25 du backlog, `AGENTS.md` (dix dispositifs).

Non vérifié : ce que voit l'utilisateur — l'action Rechargement grisée pendant le
court instant sans uid, et l'absence réelle de passe périodique sous une clé plate
— les deux demandent l'écran de l'appareil, toujours débranché ; et la
non-régression des trois pages complètes (la sonde juge le moteur, pas les pages).
Aucune chaîne traduisible ajoutée : les deux logs de refus sont des diagnostics
moteur, hors `i18n.tr`, comme les autres lignes de `DataSync.qml`, donc `po/` n'a
pas à bouger.

### La revue humaine des citations : le dérive ne voit pas ce qui était déjà faux

Le dérive a repositionné 58 citations, puis sa liste de « non résolus » en signalait
huit à reprendre à la main. En les reprenant, une question s'est imposée : le dérive
déplace une citation **sans juger son sens**, donc une citation déjà fausse dans la
base a été déplacée comme les autres — et elle reste fausse avec un numéro qui
existe. `doc-line-check.sh` ne la voit pas non plus : il prouve qu'une ligne
existe, pas qu'elle dit ce qu'on avance. J'ai donc relu à la main, pour toutes les
citations des quatre fichiers touchés par le lot, la phrase qui cite et la ligne
désignée.

**Huit phrases dans trois documents désignaient à côté depuis avant ce lot :**

- `docs/UX_ROADMAP.md` §E citait la ligne 64 de `qml/pages/TvGuide.qml` et la
  ligne 56 de `qml/pages/TvHeadend.qml` pour `timeWidth = Math.max(…)` : c'étaient
  des commentaires. La déclaration est à
  `qml/pages/TvGuide.qml:108` et `qml/pages/TvHeadend.qml:77`, et le `Repeater` de
  l'en-tête d'heures à `qml/pages/TvGuide.qml:1024-1037` (délégué à
  `width: tvGuide.hourWidth` à `:1013`), pas à `:727-740`.
- `design-refacto-qualite.md` §4 (« appels de sélection dans des bindings ») citait
  les lignes 731, 752 et 761 de `qml/pages/NextcloudFolders.qml` : des ancres et une
  ligne vide. Les appels de
  `isFileSelected()` dans des bindings de délégué sont à `:779`, `:806`, `:815`.
- `design-refacto-qualite.md` §11.3 citait la ligne 340 de
  `qml/helpers/DataSync.qml` pour `subscriber()` : ce numéro était un `return` de
  `start()` ; la fonction est à `qml/helpers/DataSync.qml:415`.
- tâches 3.2 : l'inventaire annonçait **10 constructions** de l'en-tête Basic. Trois
  étaient déjà centralisées depuis `b2ac2f7` (`qml/helpers/HttpAuth.js` : le
  téléchargement binaire appelle `HttpAuth.basicAuthHeader` à
  `qml/pages/NextcloudFolders.qml:563-564`, les réglages `HttpAuth.authLine` à
  `qml/pages/nextcloudfolders/Settings.qml:169` — la ligne citée ne contenait plus
  d'en-tête), et deux numéros ne désignaient ni un en-tête ni même du code : la
  ligne 94 de `qml/pages/TvHeadend.qml` était une accolade, la ligne 412 de
  `qml/pages/NextcloudFolders.qml` un commentaire.
  Liste réécrite à **7**, chaque entrée vérifiée au grep.
- tâches 4.2 citait la ligne 760 de `qml/pages/TvGuide.qml` et la ligne 526 de
  `qml/pages/TvHeadend.qml` pour « caler les minuteurs maintenant sur la visibilité » :
  les deux minuteurs sont à `qml/pages/TvGuide.qml:816-828` et
  `qml/pages/TvHeadend.qml:568-580`, et ils portent **déjà** `running: <page>.visible` avec
  `triggeredOnStart: true` depuis `1077833`. La case reste ouverte pour la seule
  raison qui manque — la preuve par journal — et la phrase le dit, au lieu d'un
  « fait » qu'aucun journal ne soutient.
- tâches 4.6 ouvrait sa plage EPG sur un `EmptyStateMessage` (ligne 601 en base) ;
  les `Repeater` de la grille sont à `qml/pages/TvHeadend.qml:648` (chaînes),
  `qml/pages/TvHeadend.qml:693` (en-tête d'heures) et
  `qml/pages/TvHeadend.qml:706` (lignes, programmes de chaque ligne à
  `qml/pages/TvHeadend.qml:714`) dans le `Flickable` ouvert à
  `qml/pages/TvHeadend.qml:630`. Les deux numéros écrits le 28 décembre (679 et
  692) désignaient `contentHeight` et une hauteur : faux déjà dans la base, et
  hors de portée de l'outil de dérive, qui ne voit pas une citation écrite sans
  nom de fichier — d'où le nom de fichier à chaque numéro ici.
- tâches 6.7 ouvrait sur le minuteur « maintenant » ; les deux flèches de fenêtre
  sont à `qml/pages/TvGuide.qml:861-868` et `qml/pages/TvGuide.qml:896-903`
  (icônes `go-previous` à `qml/pages/TvGuide.qml:865`, `go-next` à
  `qml/pages/TvGuide.qml:900`, chacune sous un `MouseArea`). Ces numéros ont
  suivi les cinq lignes `DEBUG_MODE` ajoutées au minuteur du même fichier le
  29 décembre ; écrits sans nom de fichier, l'outil de dérive les aurait laissés
  sur place, et c'est la revue humaine qui les a rattrapés.

**Le piège du second passage est fermé dans l'outil, pas seulement dans la
procédure.** Relancé après ma reprise manuelle, le dérive demandait de déplacer
**79 citations** : celles que je venais d'écrire à la main (`docs/UX_ROADMAP.md`
attendait la ligne 113 pour une citation de `qml/pages/TvGuide.qml` déjà juste à la
ligne 108) et les six citations des journaux du chantier clos
« rafraîchissement périodique », qui ne sont pas une dérive mais l'état du
26 décembre. Un `--apply` de trop avait d'ailleurs déjà touché ces deux documents ;
ils sont ramenés à HEAD dans ce lot. Le dérive compare des numéros, pas des
intentions : il lisait mon `108` comme un numéro de la base. Deux garde-fous ont été
ajoutés à `tools/debug/doc-line-drift.py` : refuser une citation absente de la
version de base du document (elle a été écrite dans ce lot et pointe déjà l'arbre),
refuser celles listées dans `tools/debug/doc-line-check.ignore`, et **rendre chaque
refus**, sinon l'outil paraît vert en ne faisant rien. Six citations de journal ont
été ajoutées à ce fichier d'exemptions, chacune avec ce qu'elle désignait ce jour-là
et où le lire aujourd'hui.

**Ce qui sert de preuve pour les garde-fous.** Un document de contrôle absent de la
base (créé pour la mesure, détruit après) : le dérive a toujours repositionné la
ligne 64 de `qml/pages/TvGuide.qml` à la ligne 69, la détection est intacte ; le même
document portant une citation exemptée (ligne 113 et plage 155-160 de
`qml/pages/TvHeadend.qml`) a rendu les deux refus. Sur l'arbre réel : **0 repositionnée**, les refus listés un par un, et plus
aucun « non résolu ». `sh tools/debug/doc-line-check.sh` : 460 références testées,
11 exemptées, sortie 0. `AGENTS.md` dit maintenant la même chose que le comportement
mesuré.

Non vérifié : la revue humaine reste humaine — elle a porté sur les citations des
quatre fichiers de ce lot, pas sur les 460 du dépôt ; une citation fausse dans la
base **et** hors de ces quatre fichiers n'est toujours vue par personne. Aucun code
n'a changé dans ce passage (documents, `tools/debug/doc-line-drift.py`, le fichier
d'exemptions), donc les builds et les sondes acquis au passage précédent le restent.

### L'en-tête Basic n'est plus construit qu'à un endroit (tâche 3.2)

Les sept constructions inline qui restaient le 28 décembre appellent désormais
`HttpAuth.authLine(user, password)` de `qml/helpers/HttpAuth.js` :
`qml/pages/nextcloudcalendar/NextcloudCalendarModel.qml:194`,
`qml/pages/notes/NextcloudNotes.qml:68` (son `authHeader()` local est supprimé),
`qml/pages/Kodi.qml:210`, `qml/pages/kodi/Settings.qml:240`,
`qml/pages/kodi/TvGrid.qml:70`, `qml/pages/TvHeadend.qml:101` et
`qml/pages/tvheadend/Settings.qml:104`, chacun avec l'import relatif ajouté.
Les deux appels déjà centralisés depuis `b2ac2f7` restent
`NextcloudFolders.qml:563-564` (`basicAuthHeader`, pour l'`XMLHttpRequest` de
téléchargement binaire) et `nextcloudfolders/Settings.qml:169` (`authLine`).
`grep -rn "Qt\.btoa\|Basic " qml/` ne rend plus rien hors
`qml/helpers/HttpAuth.js`, sinon deux commentaires
(`NextcloudFolders.qml:399`, `nextcloudfolders/Settings.qml:139`).

Ce que le passage change sur le fil : `Qt.btoa` disparaît des pages, au profit
de l'encodage UTF-8 explicite de `HttpAuth.js` (RFC 7617). Pour des identifiants
ASCII, l'en-tête produit est identique à l'ancien ; pour des accents ou des
paires de substitution, il est désormais correct au lieu de dépendre de la
conversion interne du moteur.

**Vérifications réellement exécutées.** `node tools/tests/run.mjs` : 99/99,
dont les tests `HttpAuth` (deux-points, accents, paires de substitution,
identifiants absents, forme `authLine` relue comme le parseur du plugin) ;
`connections-syntax-check.sh` : 0 ; `doc-line-check.sh` : sortie 0. Builds
`ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` (amd64) : sortie 0 tous les
deux. `qml-compile-check.sh` sur les sept fichiers dans les deux images :
6 compilent, 0 erreur, et `NextcloudCalendarModel.qml` est **hors portée** de
la sonde (`QQmlComponent` refuse un `pragma Singleton`), comme prévu.

Ce singleton a donc été vérifié à part, par une sonde jetable hors dépôt :
le fichier est chargé par un **module** (`qmldir` dans un répertoire, comme
pour `rss-model-guard-check.sh`) sous `qmlscene` hors écran (`-platform
offscreen`), avec un module `NetworkHelper` factice qui capture les en-têtes.
Dans les deux images, la cible « arbre » charge le singleton, appelle `request`
et rend `Authorization: Basic Ym9iOm1vdCBkZSBwYXNzZQ==` (soit `bob` / `mot de
passe` en UTF-8). Le **mutant** du chemin d'import
(`../../helpers/HttpAuth.js` → `../helpers/HttpAuth.js`) échoue dans les deux
images avec `Script file .../helpers/HttpAuth.js unavailable` : la sonde est
capable de voir précisément le défaut qu'elle devait couvrir.

**Non vérifié** : l'appareil. L'en-tête est strictement le même pour des
identifiants ASCII ; le cas non ASCII (corrigé) demande un serveur Nextcloud
réel pour être constaté de bout en bout, et la sonde jetable n'a pas été
ajoutée aux dispositifs versionnés — c'est une vérification de structure
ponctuelle, pas un garde-fou permanent.

### WebDAV : une seule URL, un seul parseur PROPFIND (tâche 3.3, code fait, capture réelle en attente)

`qml/helpers/WebDav.js` rassemble désormais l'adresse WebDAV et la lecture
d'une réponse `PROPFIND`. `davPath` et `davUrl` sortent de `HttpAuth.js` (qui
ne garde que l'authentification Basic) ; les trois pages qui construisaient
l'URL délèguent par un mince appel (`NextcloudFolders.qml:365`,
`NextcloudNotes.qml:185`, `nextcloudfolders/Settings.qml:125`). Les deux
parseurs maison, celui de `NextcloudFolders.qml` et la boucle de `listRemote`
dans `NextcloudNotes.qml`, sont supprimés : la page Fichiers appelle
`WebDav.parsePropfind` (`NextcloudFolders.qml:432`), la synchro Notes aussi
(`NextcloudNotes.qml:276`), et les deux tests « 207 lisible » passent par
`WebDav.isMultistatus` (`NextcloudFolders.qml:431`,
`nextcloudfolders/Settings.qml:148`).

Le parseur partagé change trois choses par rapport aux copies :

- **un défaut de l'ancien parseur Fichiers tombe.** Il coupait la réponse sur
  `response` avec `split()`, ce qui coupait aussi la balise fermante, puis sa
  boucle partait de l'indice 1 : la première réponse était toujours sautée.
  Cela ne se voyait pas sur Nextcloud, où l'entrée du dossier demandé vient
  en premier et sert de première entrée à sauter ; une réponse à **un seul
  objet** ressortait vide. Un test sur `single.xml` couvre ce cas ;
- **les hrefs sont décodés dans le bon ordre** (entités XML puis
  percent-decoding, avec repli si l'échappement est cassé) et comparés au
  dossier demandé après retrait du préfixe `/remote.php/dav/files/<user>`,
  ce qui marche aussi pour une installation sous sous-chemin ou un href
  absolu ; `getlastmodified` illisible rend 0, jamais `NaN` ;
- **un bloc `<response>` incomplet en fin de réponse tronquée est ignoré**
  au lieu d'être à moitié lu, et les préfixes de namespace omis ou en
  majuscules sont acceptés.

**Vérifications réellement exécutées.** `node tools/tests/run.mjs` : **113/113**
(les 6 tests d'URL déplacés de `httpauth.test.mjs` vers
`tools/tests/webdav.test.mjs`, plus 14 nouveaux cas : entités XML, réponse
vide, un seul objet, espaces et accents, réponse tronquée, sous-chemin,
namespace omis, date invalide, `stripDavPrefix`). Builds
`ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` en amd64 : sortie 0, `po/`
restauré après chacun, `WebDav.js` présent dans les deux arbres installés.
`qml-compile-check.sh` sur les trois fichiers touchés dans les deux images :
3 compilent, 0 erreur. `grep -rn "remote\.php/dav/files" qml/` ne trouve plus
de construction que dans `qml/helpers/WebDav.js` (plus un commentaire de
rappel dans `NextcloudFolders.qml:362`), et plus aucun parseur
`<...:response>` hors de ce fichier dans les pages Nextcloud.
`connections-syntax-check.sh` : 0.

**Citations et outil de dérive.** Le déplacement de lignes dans
`NextcloudFolders.qml`, `nextcloudfolders/Settings.qml` et
`NextcloudNotes.qml` a fait tourner `tools/debug/doc-line-drift.py` sur toutes
les pages. Deux défauts de l'outil sont apparus et corrigés le même jour :
d'abord une citation était rapprochée par simple suffixe, si bien que
`Notes.qml:175` était déplacée selon `NextcloudNotes.qml` et `Folders.qml:61`
selon `NextcloudFolders.qml` (deux pages intactes) — le rapprochement exige
désormais une frontière de chemin ; ensuite la garde « citation absente de la
base » comparait la chaîne seule, et une citation déjà déplacée vers un numéro
présent ailleurs dans la base était déplacée une seconde fois — la garde
compare maintenant la ligne entière. Contrôle : sur un document d'essai, l'ancien
outil déplaçait les trois citations (dont les deux fausses), le corrigé ne
déplace que `NextcloudNotes.qml:180` ; sur le dépôt, il rapporte 0 déplacement
et refuse les citations écrites à la main dans ce lot. La relecture humaine des
lignes a aussi corrigé deux citations déjà fausses dans la base : la balise HTML
obsolète de `nextcloudfolders/Settings.qml` est à `:209` (et non `:167`) et le
seul `XMLHttpRequest` de page restant est à `NextcloudFolders.qml:560` (les
lignes citées au constat initial visaient des commentaires ou une autre ligne).

**Ce qui manque pour cocher la tâche.** Le critère dit « testé par un test
Node sur un **PROPFIND réel capturé** ». Les fixtures de
`tools/tests/fixtures/webdav/` suivent le format Nextcloud mais ne sont pas
une capture d'un serveur réel ; leur `README.md` le dit explicitement.
L'appareil est débranché et aucune réponse réelle n'avait été enregistrée dans
le dépôt. La tâche reste donc `[ ]` : il faut enregistrer une vraie réponse
`PROPFIND Depth: 1` (dossier avec espaces et accents), la passer aux tests, et
constater sur l'appareil la liste Fichiers et la synchro Notes. Non vérifié :
le comportement des pages sur l'appareil et le job `verify` de CI, toujours
jamais exécuté sur GitHub Actions.

### Recherche fichiers partagée : `FolderSearch` (tâche 3.4, code et sonde faits, appareil en attente)

Le triplet « `FolderListModel` + copie du dossier courant dans le modèle
affiché + debounce de 200 ms » n'existe plus qu'à un endroit,
`qml/components/FolderSearch.qml`. Les trois pages gardent leurs `ListModel`
(`searchResults` pour la vue, `searchModel` pour l'index) et leurs gestes, mais
ne construisent plus ni `FolderListModel`, ni minuterie de debounce, ni
fonctions d'index :

- `Folders.qml:38` l'instancie en mode `lazy` : un `FolderListModel` liste le
  dossier courant et remplit `searchResults` à chaque `Ready` ; l'index est un
  second modèle, créé par un `Loader` inactif. La première recherche non vide
  active le `Loader` ; un terme tapé pendant le balayage reste en
  `pendingSearch` et est rejoué à la fin (`parseNextFolder`), comme avant.
  L'index conserve les dossiers uniques et ne relit pas deux fois le même
  chemin (`scannedFolders`), et le minuteur de reprise après `Qt.application`
  n'existe que dans ce mode.
- `Music.qml:136` et `Videos.qml:36` l'instancient en mode `eager` : un seul
  modèle parcourt l'arbre une fois au chargement, puis les recherches filtrent
  l'index ; le retour à la racine compare désormais les deux URL sans slash
  final (la règle de `Music` étendue à `Videos`, là où `Videos` comparait la
  chaîne exacte). Les messages vides nommés et les libellés de recherche
  restent ceux des pages (`folderSearch.searchTerm`).

Deux petits changements internes sans effet visible : la trace
inconditionnelle `### *** FOUND 74C DURING INDEX ***` de l'ancien `parseForder`
a disparu avec la factorisation, et les pages ne déclarent plus de propriété
`parentFolder` morte (seule `FolderSearch.parentFolder` sert au bouton retour).
Toutes les traces d'index passent par `debugMode`, que les pages relient à
`DEBUG_MODE` : la sonde peut ainsi tourner sans la propriété de contexte.

**Un défaut trouvé en chemin : T36 était incomplet.** Une sonde `qmlscene`
hors dépôt a mesuré qu'un `FolderListModel` sans `folder` charge le répertoire
courant du processus (`folder=file:///work`, `status=Ready`, `count=3` dans le
conteneur) ; l'ancien `searchIndexModel` de `Folders.qml`, qui n'avait ni
`folder` ni `rootFolder`, atteignait donc `Ready` à la création de la page, et
son `onStatusChanged` appelait `parseForder()` sans regarder
`searchIndexStarted`. Le retrait de `startSearchIndex()` de
`Component.onCompleted` (commit `91aa815`, T36) n'avait pas rendu l'index
paresseux : le journal sans `DEBUG_MODE` restait muet parce que les traces de
`parseForder`/`parseNextFolder` sont gardées par `DEBUG_MODE`. Le mode `lazy`
corrige cela par un `Loader` inactif, activé seulement par la première
recherche non vide ; il n'y a plus de `FolderListModel` d'index vivant avant ce
geste.

**Vérifications réellement exécutées.** Sonde versionnée
`tools/debug/folder-search-check.sh` (fixtures créées par le script, aucune
dépendance hors Qt) :

- dans `ubuntu-touch-24.04-1.x` avec l'arbre construit de la même cible :
  **41 contrôles PASS, 0 échec** ; le mutant où le `Loader` est actif dès le
  chargement est refusé (`lazy-idle-index-empty FAIL`, 7 fichiers déjà
  indexés ; 17 échecs au total) ;
- dans `ubuntu-sdk-20.04` avec l'arbre construit de la même cible : **41
  contrôles PASS, 0 échec**, même refus du mutant ;
- les contrôles couvrent les deux modes : index `eager` à 7 fichiers et liste
  racine à 5 entrées, debounce non immédiat, recherche `mp3` à 4 résultats,
  navigation sous-dossier/parent, retour hors racine à la racine, effacement
  et recopie du dossier ; en `lazy`, index vide et `initialParsingDone` faux
  au repos, liste racine prête, première recherche qui démarre le balayage
  (7 fichiers, 5 dossiers, 4 résultats), seconde recherche sans nouveau
  balayage, effacement sans perdre l'index, et terme `f` tapé pendant le
  balayage rejoué en `f.txt`.

Builds amd64 : `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` sortie 0 tous les
deux, `po/` restauré après chacun, `FolderSearch.qml` présent dans l'arbre
installé. `tools/debug/qml-compile-check.sh` sur
`components/FolderSearch.qml`, `pages/Folders.qml`, `pages/Music.qml` et
`pages/Videos.qml` dans les deux images : 4 compilent, 0 échec.
`tools/debug/connections-syntax-check.sh` : 0 — la sonde a d'abord signalé la
fonction d'index du composant, nommée `onIndexStatusChanged` ; elle est
devenue `handleIndexStatusChanged` pour ne pas se confondre avec un
gestionnaire `Connections` écrit en forme inline. `node tools/tests/run.mjs` :
113/113 (aucun JavaScript n'a changé ; le composant QML est couvert par la
sonde, pas par le harnais Node). Le composant est inscrit dans
`docs/ARCHITECTURE.md`, dans la liste des dispositifs de `AGENTS.md` (onze
dispositifs) et dans le tableau du §9.3 du design. Deux citations historiques
ont reçu une exemption motivée dans `tools/debug/doc-line-check.ignore` :
`docs/ARCHITECTURE.md:512` (ligne du tableau §12 qui cite une affirmation
retirée d'ARCHITECTURE.md, déplacée à 517 par ce lot) et `Folders.qml:61`
(exemple historique du défaut de `doc-line-drift.py`, ancien Timer de debounce
supprimé par la tâche 3.4). `doc-line-drift.py` ne repositionne plus rien
(0 déplacement) et refuse ces deux citations ; `doc-line-check.sh` sort 0
(501 références testées, 14 exemptées).

**Non vérifié** : l'appareil. Le critère de la tâche 3.4 (« recherche,
miniatures, message vide nommé des trois pages, contrôlé sur l'appareil »)
reste donc à faire, ainsi que le geste T36/T35 de la tâche 10.1 ; la tâche 3.4
reste `[ ]`. Le job `verify` de CI n'a toujours jamais tourné sur GitHub
Actions.

## 28 décembre (session suivante) — base de référence, deux audits, et
## quatre défauts d'état corrigés

### Base de référence établie sur les deux frameworks (commit `2a9f518`)

`tests/run.sh` lancé sous pseudo-terminal (`script -qec`, Clickable exige un
TTY) sur les deux cibles maintenues :

- `ubuntu-touch-24.04-1.x` (Qt **5.15.13**) : XmltvHelper 2/2, ContactHelper
  2/2 (dont silence/traces) ;
- `ubuntu-sdk-20.04` (Qt **5.12.8**) : XmltvHelper 2/2, ContactHelper 2/2.

État initial également relevé : `node tools/tests/run.mjs` 113/113,
`connections-syntax-check.sh` 0 handler inline, `doc-line-check.sh` 501
références / 0 hors portée. Les builds et sondes sont refaits après les
changements ci-dessous (résultats en fin d'entrée).

### Deux revues d'experts demandées (lecture seule, sans Git ni Docker)

- **UI/UX** : a relu les chemins des réglages, les états, les gestes et la
  doc UI. A trouvé trois défauts réels : l'overlay de la page Flux était
  `visible` quand *aucun flux* n'est configuré alors que son indicateur et
  son texte de chargement étaient liés à la présence de flux (donc écran
  vide sans message ni spinner dès qu'un flux existait, et aucune erreur
  affichée) ; les actions d'en-tête désactivées restaient focusables et
  déclenchables au clavier ; `FolderSearch.rootAvailable` n'était branché
  par aucune des pages Fichiers/Musique/Vidéos, qui affichaient « vide »
  pendant le chargement ou pour un dossier inexistant. A aussi relevé les
  états encore incomplets (vignettes Photos, calendrier, réglages) et
  contredit `docs/SETTINGS_UI.md`, `docs/UI_VALIDATION.md` et
  `docs/ARCHITECTURE.md` sur plusieurs points (détail ci-dessous).
- **Plateforme UBports** : a confirmé les comptages 7.2-7.7 (29 fichiers
  `QtQuick.Controls` non aliasés sur 37 mixtes, 8 aliasés ; 36 imports
  `Controls 2.2` contre 1 en `2.12`, cible de 7.3 à trancher ; 6 imports
  `XmlListModel` ; 27 imports `QtGraphicalEffects` pour 18 instances dans
  10 fichiers et 17 imports inutilisés ; 43 handlers `Connections` dans
  25 fichiers), a relevé `hasQtContactsModule` absent de `MODULES`
  (`PageRequirements.js`), `QtQuick.XmlListModel` non couvert par
  `Platform`, et plusieurs affirmations fausses de docs (CI « compile
  seule » alors que le job `verify` est écrit, versions desktop « non
  réalisées » alors que `packaging/desktop` et `desktop.yml` existent,
  4 singletons QML et non 2, `NextcloudFolders` déjà passé à
  `NetworkHelper` + `WebDav.js`, compte `XmlListModel` 6 et non 7).
  Il a aussi pointé que déplacer les instantanés hors du profil exige une
  primitive C++ (aucune lecture générique de fichier en QML), et que les
  pages Musique/Vidéos restent en mode `eager` (parcours lancé pour une
  page voisine) — non changé sans décision.

### Code corrigé et vérifié

1. **6.1 — chemins uniques vers les réglages** : `Pagemanagement.qml:565`,
   `PagesSetup.qml:289` et `Rss.qml:460` passent par
   `launchermodular.openPageSettings()` / `openCurrentPageSettings()` ;
   `Main.qml:540-551` vérifie désormais aussi `pageHasSettings()` (l'autre
   chemin le faisait déjà). `qml/pages/Kodi.qml:185` et `qml/pages/Kodi.qml:191` gardent un push direct
   justifié par `requestEditId`/`requestAdd`.
2. **Actions d'en-tête désactivées inertes au clavier** :
   `Main.qml:1506-1520` — `activeFocusOnTab` et les gestionnaires
   Entrée/Espace vérifient `actionData.enabled !== false`, comme la
   `MouseArea`. Corrigé dans le même lot que 6.3.
3. **États de la page Flux** (`Rss.qml:100-111`, `:174-180`, `:408-463`) :
   `hasArticles` (articles affichés) est distingué de `isFeeds` (flux
   configurés) ; `loadingArticles` couvre l'attente, la passe en cours et
   une demande forcée en file ; le signal `synced` copie `success`/`message`
   dans `syncError` (l'état du moteur n'est pas observable par binding).
   L'overlay affiche soit « No feed configured… » + « Add a feed », soit
   l'`ActivityIndicator` centré, soit l'erreur + « Reload », soit « No
   article to display. ». L'ancienne `ProgressBar` (import `QControls`
   devenu inutile, donc retiré) est remplacée par `ActivityIndicator`
   (tâche 6.4).
4. **États Fichiers / Musique / Vidéos** : `rootAvailable` est lié à
   `MySettings.isDirectory(...)` (`Folders.qml:41`, `Music.qml:139`,
   `Videos.qml:39`), l'état vide est masqué pendant
   `folderSearch.loading || folderSearch.indexing`, un
   `ActivityIndicator` discret n'apparaît que sans résultat, et
   « Folder not found: %1 » nomme le dossier manquant
   (`Folders.qml:420-437`, `Music.qml:454-472`, `Videos.qml:242-259`).
   Le mode `eager` de Musique/Vidéos n'est pas changé (décision à prendre
   sur mesure ; piste notée dans `KNOWN_ISSUES.md` §2.27).
5. **Couleur d'erreur agenda** : `NextcloudCalendar.qml:715` et `:1381`
   passent de `#ED3146` à `#E95420` (tâche 6.4).
6. **`PageRequirements.js`** : `hasOrganizerModule` (révélé par un test
   écrit avant le correctif) et `hasQtContactsModule` sont désormais mappés
   vers `QtOrganizer`/`QtContacts` dans `MODULES` ; les pages `Picture`,
   `Calendar`… restent inchangées.
7. **Tests Node ajoutés** (harnais existant, 143/143 au lieu de 113) :
   `markdown.test.mjs` (12 cas : échappement HTML, liens `javascript:`/
   `data:` refusés, attributs échappés, code inline protégé, tableaux,
   listes, blocs de code, CRLF), `kodicconfig.test.mjs` (11 cas :
   migration d'une URL unique, instances invalides ignorées, `activeId`,
   miroir des clés legacy, endpoints), `pagerequirements.test.mjs` (7 cas :
   disponibilité, `hasOrganizerModule`, modules manquants nommés). Le
   commentaire de `tools/tests/run.mjs` qui disait « aucune infrastructure
   au-delà » est corrigé.

### Documentation remise d'accord avec le code

- `docs/README.md` : ligne tests (job `verify` écrit/jamais exécuté,
  commande QtTest avec TTY), convention `PROJECT-CONTEXT.md` (§5) et
  exemples de chantiers `docs/work/` ; tâches 1.3, 9.3, 9.8 cochées.
- `docs/ARCHITECTURE.md` : CI build + `verify`, versions desktop
  réellement livrées par `packaging/desktop`, modules QML et chemin
  d'import, `NextcloudFolders` (`NetworkHelper` + `WebDav.js`), les quatre
  singletons QML, engrenage grisé/message, couture `QtMultimedia`/`Audio`
  dans `MusicPlayer`, §8.1/§10 alignés. `docs/KNOWN_ISSUES.md` §4.3 ne
  prétend plus l'absence totale de tests.
- `docs/QT6.md` : comptages rectifiés (`XmlListModel` 6 imports,
  `QtGraphicalEffects` 27 imports / 18 instances / 10 fichiers / 17
  imports inutilisés, `QtSystemInfo` Musique et Horloge, `Controls`
  36 mixtes / 7 aliasés après retrait de `Rss.qml`), tableau par effet
  ajouté (tâche 7.6 cochée), CI rectifiée.
- `docs/SETTINGS_UI.md` : cibles 20.04/24.04, tableau des composants
  partagés (fond des pages, `backgroundTextColor`), état de migration
  réel (Kodi/TV guide/TvHeadend migrés ; 5 pages restantes), ordre de
  migration aligné sur 6.5, comptage 207 `#ffffff`/`#FFFFFF`.
- `docs/UI_VALIDATION.md` : les icônes non courantes de la barre sont
  blanches (`#FFFFFF`), pas grises.
- `docs/work/refacto-qualite/specifications-refacto-qualite.md` : §5 dit
  le job `verify` écrit/non exécuté au lieu de « la CI ne fait que
  compiler ».
- `docs/KNOWN_ISSUES.md` §2.26 (défauts ci-dessus corrigés, avec preuves
  et limites) et §2.27 (restes d'états vérifiés : vignettes Photos,
  `eager` Musique/Vidéos, calendrier, horloge). `tasks-refacto-qualite.md` :
  6.1 et 6.3 cochées, 3.5/6.2/6.4/7.6/8.4/9.1 annotées, 7.6 cochée.
- `docs/work/refacto-qualite/design-refacto-qualite.md` : tableaux §4.1,
  §5.2, §5.3 et §9.2 remis à l'état du 28 décembre ; citations
  repositionnées par `doc-line-drift.py --apply` (31 déplacements dans 7
  documents) puis reprises à la main pour les blocs supprimés
  (`Rss.qml`, chemins de réglages, couleur agenda, `QtGraphicalEffects`).

### Vérifications et limites de ce lot

- `node tools/tests/run.mjs` : **143/143** (dont le test
  `hasOrganizerModule`, vu rouge avant le correctif).
- `sh tools/debug/connections-syntax-check.sh` : **0** handler inline.
- `sh tools/debug/doc-line-check.sh` : toutes les références désignent une
  ligne existante (après corrections).
- Builds **amd64** `ubuntu-touch-24.04-1.x` et `ubuntu-sdk-20.04` :
  sortie 0 ; `po/` restauré après chaque build (64 fichiers réécrits par
  Clickable).
- `tools/debug/qml-compile-check.sh` sur les deux images (QML 5.15.13 et
  5.12.8) : **89 fichiers compilent, 2 hors portée (`pragma Singleton`),
  0 échec**.
- `tests/run.sh` refait sur les deux frameworks après les changements :
  Qt 5.15.13 et Qt 5.12.8, XmltvHelper **2/2** et ContactHelper **2/2** à
  chaque fois (le C++ n'est pas modifié, les tests sont relancés pour la
  règle des deux cibles).
- Versions d'imports harmonisées (tâche 7.3) : `PlaylistManager` en
  `QtQuick 2.12`, les 7 `QtQuick.Window 2.10` en `2.12`, les 2 `Popups 1.0`
  en `1.3` ; `pages/Clock.qml` est aligné ensuite sur `QtQuick.Controls 2.2`
  (réponse du mainteneur), tous les imports `Controls` sont en `2.2`.
- Sonde `tools/debug/folder-search-check.sh` relancée sur l'arbre 20.04 :
  59 contrôles PASS dans le rapport réel, mutants refusés (13 échecs
  attendus) ; l'arbre du composant n'a pas changé.
- Build **arm64** `ubuntu-touch-24.04-1.x` : sortie 0. Build **arm64**
  `ubuntu-sdk-20.04` : **échec de l'environnement**, pas du code —
  `CMake Error ... /usr/bin/gmake -f Makefile ... No such file or directory`
  (`aarch64-linux-gnu-gcc` ne peut pas lier le programme de test). À
  relancer avec une image 20.04-arm64 pourvue de `make` ; non compté comme
  passé.
- **Non vérifié** : rendu visuel, clic/touche et clavier réel (desktop et
  appareil) ; l'appareil n'est pas connecté dans cette session. La nouvelle
  chaîne « Folder not found: %1 » et « No article to display. » n'est dans
  aucun `.po` avant la prochaine extraction (les `.po` ne sont pas édités à
  la main).
- **Propositions UI/UX non implémentées** (à décider/tester desktop puis
  appareil) : étendre `EmptyStateMessage` d'un bouton d'action et l'utiliser
  dans Picture/Notes/NextcloudCalendar/TvGuide/NextcloudFolders/Calendar/
  TvHeadend (actions listées en tâche 6.2) ; indicateur discret dans
  NextcloudCalendar et Picture ; déclencher le tiroir sur `onClicked` et
  l'équiper accessibilité ; uniformiser les Reload (NextcloudFolders,
  NextcloudCalendar, Rss via `activity`) ; migrer les 5 réglages restants
  (6.5) et traiter le minuteur/l'ancre de `clock/Settings.qml` (4.6) ;
  brancher `rootAvailable`/`loading` dans `FolderSearch` déjà fait, mais
  décider du mode `lazy` pour Musique/Vidéos ; `QtQuick.XmlListModel` à
  couvrir par `Platform` ou documenter comme dépendance dure.

## 28 décembre (soir) — TVHeadend ne gardait pas son guide : la clé d'une
## page était lue avant la réévaluation de son binding

Signalement du mainteneur, appareil connecté : la page TVHeadend ne garde pas
les informations chargées et le journal répète `qml: DataSync: enregistrement
refuse, cle vide (uid de page manquant)` (22:08 à 22:11). Le paquet installé a
été identifié par `md5sum` : `TvHeadend.qml`, `TvGuide.qml`,
`NextcloudFolders.qml`, `DataSync.qml` et `Main.qml` sont identiques à
l'arbre de travail (build du 28 décembre).

**Cause racine, mesurée.** `TvHeadend.qml` (et les deux autres pages à clé
par uid) garde bien `if (pageUid.length === 0) return` dans `subscribe()`,
mais passe ensuite le binding readonly `syncKey` à
`DataSync.register()`. Une sonde `qmlscene` minimale dans l'image Qt 5.15
montre l'ordre réel quand `pageUid` est assigné :

```
SONDE initial uid= key=
SONDE handler uid=abc key=
SONDE after uid=abc key=tvheadend:abc
```

Le handler `onPageUidChanged` s'exécute **avant** la réévaluation du binding :
il passait donc une chaîne vide, `register()` la refusait, `subscribedKey`
restait vide, la page n'était jamais inscrite auprès du moteur et perdait son
état au retour. Le même motif existait dans `TvGuide.qml` et
`NextcloudFolders.qml`.

**Correction.** Les trois pages exposent `currentSyncKey()` (qui relit
`pageUid` à l'appel) et `subscribe()` / `requestListing()` l'utilisent pour
l'inscription, le désabonnement et la demande ; `syncKey` reste le binding
pour l'interface. La sonde `tools/debug/datasync-key-check.sh` vérifie
désormais l'ordre (`handler-syncKey-vide:true`,
`handler-key-fraiche:tvheadend:abc`, `binding-apres:tvheadend:abc`).

**Validation demandée avec l'outillage existant.**
- Toolkit `clickable_debut_tool_kit` / `lm-demo` (image 24.04, faux serveur
  TvHeadend) : build copié avec `APP=… build.sh`, lancement sans profil
  vidé, capture de la page TVHeadend montrant ses **6 chaînes**, passage par
  navigation clavier à deux pages voisines puis retour : le guide est
  toujours affiché et `/work/app.log` ne contient **plus aucun**
  `DataSync: enregistrement refuse`. Le contrôle a aussi été fait sur Home,
  Flux RSS et le retour TVHeadend.
- `qml-compile-check.sh` sur les deux images : 89 fichiers compilent,
  2 hors portée (`pragma Singleton`), 0 échec ; builds amd64 24.04 et 20.04
  sortie 0 ; `datasync-key-check.sh` vert sur les deux images ; `node
  tools/tests/run.mjs` 143/143 ; `connections-syntax-check.sh` 0.
- `po/` restauré après les builds, aucun `.po` modifié à la main.
- **Non fait** : installation du build corrigé sur le téléphone (l'appareil
  porte encore le build d'avant la correction) ; le journal ne sera
  recontrôlé qu'après cette installation. La validation toolkit est un
  bureau, pas un appareil.

Le premier lot de la journée a été commité avant ce correctif (`41abd19`) ;
le correctif TVHeadend, sa sonde et sa documentation font l'objet du commit
suivant.

### Questions posées au mainteneur (28 décembre, en attente de réponse)

1. **Installation sur le téléphone connecté** : le build corrigé n'est pas
   encore installé (l'appareil porte le build de 21:32). M'autorises-tu à
   l'installer (24.04, arm64) pour vérifier la disparition de
   `enregistrement refuse, cle vide` et la persistance TVHeadend ? Les
   builds suivants du chantier suivraient la même autorisation si tu la
   donnes.
2. **Tâche 7.3 — cible de `QtQuick.Controls`** : l'énoncé donne 2.12 comme
   cible tout en citant `pages/Clock.qml` en 2.12 comme exception ; les 36
   autres imports sont en 2.2. Recommandation : aligner `pages/Clock.qml` sur
   `2.2` (un fichier, contrôle visuel d'une page), plutôt que passer les
   36 fichiers en 2.12.
3. **Tâche 3.8.j — fonctions sans appelant** : `RssModel.update`,
   `TodoModel.update` (qui ne peuvent pas fonctionner : `rss.id`/`todo.name`
   inexistants) et `RssModel.populateModel` (sans appelant) : **réparer**
   (modifier l'URL d'un flux, modifier une tâche) ou **supprimer** ?
4. **Tâche 5bis.11 — 11 réglages jamais écrits** : supprimer les cinq
   propriétés mortes (`playlistNames`, `clockFontWordSpacing`,
   `clockTimeFormat`, `newsBackgroundOpacity`, `nextcloudCalendarName`) et,
   pour les six figées (`iconSize`, `backgroundColor`, `clockFontFamily`,
   `formatHours`, `itemsToLoadPerChannel`, `nextcloudCalendarHref`), rendre
   le réglage accessible quand il a un intérêt ou supprimer la lecture ?

### Réponses du mainteneur (28 décembre)

- **Q1 — installation sur le téléphone** : **oui**, et les builds suivants
  du chantier suivent la même autorisation.
- **Q2 — tâche 7.3** : **ok** pour aligner `pages/Clock.qml` sur
  `QtQuick.Controls 2.2`, à condition que cet import existe dans tous les
  frameworks ciblés (à vérifier sur les deux images et dans les builds).
- **Q3 — tâche 3.8.j** : **réparer et tester** les fonctions
  `RssModel.update`, `TodoModel.update` et `RssModel.populateModel` (avec le
  geste utilisateur prévu : modifier l'URL d'un flux, modifier une tâche).
- **Q4 — tâche 5bis.11** : **ok**, supprimer les cinq propriétés mortes et,
  pour les six figées, trancher cas par cas entre rendre le réglage
  accessible et supprimer la lecture ; **tester**.

Ces réponses sont actées dans `tasks-refacto-qualite.md` aux tâches
correspondantes.

### Réponses appliquées (28 décembre, second lot)

**Tâche 7.3 — imports.** `pages/Clock.qml` passe de
`QtQuick.Controls 2.12` à `2.2` ; tous les imports `QtQuick.Controls` sont
maintenant en `2.2` (36 imports : 28 non aliasés, 8 `as QControls`),
`QtQuick` en `2.12` (89 fichiers), `QtQuick.Window` en `2.12` (9),
`Lomiri.Components.Popups` en `1.3` (14). Les imports existent dans les deux
images (compilation 5.12.8 et 5.15.13) et les builds amd64 des deux cibles
sortent 0. Au passage `Todo.qml` aliasé (`QControls.CheckBox`) : 28 fichiers
restent pour 7.2.

**Tâche 3.8.j — réparer et tester.** `RssModel.update` et
`TodoModel.update` utilisent `data.id`, refusent une entrée invalide ou un
index hors modèle et ne mettent à jour le modèle miroir que si
`rowsAffected > 0` ; `RssModel.populateModel` est devenu le corps de
`buildModel()`. Côté interface : icône d'édition et `CardDialog` dans les
réglages Flux (avec le même contrôle de format et de joignabilité que
l'ajout, via une action en attente), action de glissement « Edit » et
`CardDialog` dans Tâches. Tests : `tools/debug/rss-model-guard-check.sh`
étendu (update refusé/valide/index invalide, `populateModel`, `buildModel`
après update) et nouveau `tools/debug/todo-model-check.sh`, verts dans les
deux images ; `qml-compile-check.sh` 89 fichiers / 0 erreur sur les deux
images ; builds amd64 24.04 et 20.04 sortie 0. **Validation toolkit
(`lm-demo`, image 24.04)** : la page de réglages Flux montre la nouvelle
icône crayon et le sélecteur « Articles » à 7 ; la fiche « Edit feed »
s'ouvre avec l'URL, « Save » sur une URL inchangée passe par
`NetworkHelper` puis `RssModel.update` et referme la fiche sans erreur. La
page Tâches montre l'action « Edit » au glissement ; la fiche « Edit task »
s'ouvre sur « Easter eggs », « Save » met à jour et referme sans erreur.
Aucune `ReferenceError`/`TypeError`/`Cannot assign` dans `/work/app.log`.
Reste à contrôler sur l'appareil.

**Tâche 5bis.11 — propriétés jamais écrites.** Cinq propriétés mortes
supprimées (`playlistNames`, `clockFontWordSpacing`, `clockTimeFormat`,
`newsBackgroundOpacity`, `nextcloudCalendarName`). Les six figées traitées :
`iconSize` → `launchermodular.iconScale`, `backgroundColor` →
`launchermodular.surfaceColor`, `clockFontFamily` →
`launchermodular.clockFontFamily` (constantes, plus de lecture du profil) ;
`formatHours` → interrupteur « Use 12-hour clock » dans les réglages du
widget Horloge ; `itemsToLoadPerChannel` → sélecteur « Articles » (3/5/7/10/20)
dans les réglages Flux ; `nextcloudCalendarHref` → lecture supprimée
(`config.href`/`data.href` seulement). Le bloc `Settings` compte **75
propriétés, 0 jamais écrite** (134 écritures statiques). Vérifié : `grep`
sans référence aux noms/lectures retirés, compilation des deux images,
builds amd64 des deux cibles, démarrage de l'application toolkit sans
erreur de propriété. Aucune préférence utilisateur réelle n'est perdue
(aucune de ces propriétés n'avait de site d'écriture). Sur le toolkit,
les réglages Flux affichent le sélecteur « Articles » à 7 (valeur par
défaut) et le démarrage/la navigation Home, Flux, TVHeadend, Tâches ne
journalisent aucune erreur de propriété supprimée ; le test d'un
interrupteur 12 h dans le widget Horloge reste à faire à l'écran.

**Appareil.** Le relevé batterie 24.04 en lecture seule est consigné au
§11.5 du design (`/sys/class/power_supply`, `upowerd` et arbre UPower).
Le paquet arm64 `2.5.0` contenant le correctif TVHeadend et le second lot
(md5 des fichiers installés identiques à l'arbre) a été installé avec
`clickable install` (exit 0, profil conservé). Un premier lancement a
échoué parce que l'appareil a disparu d'ADB ; après reconnexion, le
lancement via `clickable launch` a démarré l'application (pid 23881 à
23:18, l'erreur `Lost our connection with the registry` de
`lomiri-app-launch` n'empêchant pas le démarrage). Le journal de
l'appareil ne contient **plus aucun**
`DataSync: enregistrement refuse, cle vide` depuis ce démarrage ; le
retour manuel sur la page TVHeadend à l'écran n'a pas pu être observé
(l'application a été suspendue par l'appareil peu après).

### Dernier lot UI (horloge, Photos, Reload) — 28 décembre

- **Minuteurs** : `pages/Clock.qml:56` porte `running: clock.visible` (les
  affectations impératives dans `onVisibleChanged` sont retirées, seul
  l'écran de veille reste piloté par la visibilité) ; le minuteur d'aperçu de
  `pages/clock/Settings.qml:89` est lié à `clockSettingsPicture.visible`.
- **Réglages Horloge (4.6)** : `Column` prend la largeur du `Flickable` et
  empile ses enfants sans ancres verticales ; largeur de `clockFormat`
  calculée sur son propre libellé ; condition `LightItalic` réparée. Capturé
  sur le toolkit `lm-demo` (profil copié avec Home+Clock puis restauré) :
  la page de réglages s'affiche entièrement, et `/work/app.log` ne contient
  aucun `Column will not function` ni `Cannot specify ...` (avant
  correction : 292 occurrences/35 s sur l'appareil).
- **Photos (3.5)** : `ActivityIndicator` pendant
  `FolderListModel.Loading` (`Picture.qml:143-149`).
- **Reload (6.10)** : `NextcloudFolders` et `NextcloudCalendar` désactivent et
  grisent leur action pendant `loading`/`syncing` ; `Rss` utilise
  `dataSync.activity(...) !== "forced"`, ce qui laisse forcer un chargement
  pendant une passe automatique tout en bloquant une seconde demande
  utilisateur déjà en cours.
- Vérifié : builds amd64 24.04 et 20.04 sortie 0 ; `qml-compile-check.sh`
  89 fichiers / 0 erreur sur les deux images ; captures toolkit ci-dessus ;
  aucune erreur QML dans `/work/app.log`. Non vérifié : appareil pour le
  minuteur/l'écran des réglages Horloge et le double appui Reload.

## 29 décembre — trois retours d'utilisateur : fond de l'horloge, enchaînement
## des pistes, « impossible de changer de page pendant la lecture »

Le mainteneur transmet trois retours : le fond de l'horloge doit rester noir en
plein écran (page tenue allumée = batterie), la musique doit enchaîner les
pistes même quand on a quitté la page, et « il n'est plus possible de changer de
page une fois la lecture de musique déclenchée ». Les deux premiers sont corrigés
et vérifiés. Le troisième **n'a pas été reproduit** ; la journée a établi à la
place, par la mesure, ce qui pendant la lecture ne répond vraiment pas au
glissement, et ce qui n'a jamais été observé.

### Ce qui est changé

- **`qml/pages/Clock.qml:71-73`** — le fond reprend
  `color: launchermodular.settings.fullScreen ? "#000000" : "transparent"`. En
  mode normal le fond choisi pour l'accueil passe derrière l'horloge comme sur
  les autres pages ; en plein écran la page est noire, ce qu'attend un écran
  resté allumé. Le commentaire qui promettait « jamais de fond opaque » est
  réécrit avec la règle.
- **`qml/pages/music/MusicPlayer.qml:104-122`** — le traitement `EndOfMedia` est
  reporté d'un tour de boucle par `Qt.callLater` : `seek(0)` + `play()` en
  répétition unique, `advanceTrack()` sinon. Modifier `Audio.source` et rappeler
  `play()` **dans** le handler d'état laissait le moteur arrêté à 0:00 sur la
  piste suivante : le titre apparaissait, rien ne jouait.

### Ce qui est vérifié, sans une ligne de journal

Les traces de diagnostic de la veille ont été retirées (`grep -rn DIAG qml/`
vide) et les contrôles du jour sont faits **sur le code livré**, dans les deux
conteneurs d'exécution du toolkit : `lm-demo` (base `ubuntu-touch-24.04-1.x`,
Qt 5.15) et `lm-demo-2004` (base `ubuntu-sdk-20.04`, Qt 5.12.8 ; image et
profil créés le 29 décembre). Les lectures d'état sont désormais des lectures
de pixels (see `docs/UI_VALIDATION.md` §9) : identité de page par comparaison
de l'en-tête partagé à neuf références, point de lecture par la largeur du bleu
du curseur, plein écran par la part de pixels noirs.

- **Horloge, les deux images** : page normale 0,0 de pixels noirs et fond
  `(35,9,28)` (le fond d'écran) ; après double appui **0,902** de pixels noirs,
  bandeau du bas `(0,0,0)` inclus — l'en-tête partagé restait encore dessiné
  à ce moment, corrigé ensuite (mesure suivante : **0,999**, voir la section
  « Réponses du mainteneur » ci-dessous) ; un glissement là ne change pas la
  page (292 pixels d'écart = les chiffres de l'horloge) ; second
  double appui : 0,0 et l'en-tête correspond de nouveau à la référence Horloge.
  Après un `kill -9` en plein écran, le redémarrage revient en mode normal
  (0,0, bandeau `(17,17,17)` visible) et le premier glissement change la page
  (211 870 pixels d'écart) : la remise à zéro de `settings.fullScreen` à
  `qml/Main.qml:1197` tient.
- **Enchaînement, les deux images** : largeur du bleu du curseur échantillonnée
  toutes les 2 s, 26 échantillons. `lm-demo` : 88, 167, 246, 324, 429, 509,
  **63**, 140, 218, 322, 402, 480, **40**, 124, 202, 281, 386, 465, **13**, 94,
  174, 280, 358, 437, 516, **92**. `lm-demo-2004` : 96, 176, 256, 333, 413,
  519, **68**, 148, 228, 304, 411, 491, **39**, … — quatre retours à zéro en
  ~90 s (quatre pistes de 20 s) et la lecture continue après le dernier. Le
  défaut d'avant le correctif (moteur arrêté à 0:00) ne revient donc pas sur
  les deux runtimes. L'enchaînement **hors de la page Musique** est établi le
  29 décembre **sans traces**, par un pilote dédié (`offchain_check.py`) : une
  piste lancée et dont la position monte (165 px puis 427 px), puis sortie de la
  page pendant 28 s — plus long qu'une piste de 20 s — et retour. Au retour, la
  position est **redescendue** (172 px sur `lm-demo`, 175 px sur `lm-demo-2004`)
  et repartie de l'avant (460 px, puis nouveau retour à 170 px). Une position qui
  remonte après avoir franchi la fin d'une piste pendant l'absence ne peut venir
  que d'un moteur passé à la piste suivante lui-même : **l'enchaînement survit
  donc à la sortie de la page, sur les deux runtimes**. Le point de lecture est
  lu sur la rainure du curseur, toujours à la même ligne d'image (elle est
  accrochée au bas de la page) ; sur `lm-demo`, le libellé de piste a de plus
  changé entre les deux passages (209 px d'écart sur sa ligne), seconde preuve
  indépendante. **Ce que ce second contrôle ne dit pas** : sur `lm-demo-2004` la
  ligne de titre est remontée de quarante pixels (le bloc du lecteur suit la
  hauteur de la liste), donc 0 px d'écart y est un artifice de mesure et **non**
  une piste inchangée. `MPRIS` n'est pas joignable depuis un `docker exec` (pas
  de `DBUS_SESSION_BUS_ADDRESS` dans l'environnement du processus), ce n'est
  donc pas passé par là.
- **Pager vivant après chaque geste musical (`lm-demo`, 24.04)** : réglages de
  page ouverts pendant la lecture (l'en-tête ne correspond à aucune référence =
  page poussée), glissement dessus sans effet (normal, la page poussée couvre le
  pager), **retour par le chevron visible**, puis glissement → la page suivante
  change ; les trois points ouvrent le tiroir, glissement sans effet dessus,
  fermeture, glissement → la page change ; un appui sur une icône de la barre
  pendant la lecture change de page. Aucun état « pager figé ».
- **Le même scénario sur `lm-demo-2004` (Qt 5.12.8) donne le même résultat**,
  ligne à ligne : glissement après `Chevron` → la page change (`Music` →
  `NextcloudCalendar`), glissement après le tiroir → la page change
  (`NextcloudCalendar` → `TvHeadend`), appui sur une icône de la barre pendant
  la lecture → la page change. Le point de lecture montait de 92 à 277 px entre
  les deux premières mesures, donc **une piste jouait pendant tout le
  scénario**. La première exécution sur ce conteneur, avant `./run.sh`
  (voir plus bas), affirmait le contraire : c'est le harnais qui était mort.
- **Le même enchaînement sur `lm-demo-2004` (Qt 5.12) donne le même résultat**,
  ligne pour ligne (réglages : page poussée puis `Music` après le chevron puis
  glissement qui mène à `NextcloudCalendar` ; tiroir : ouvert, couvert, refermé,
  glissement qui mène à `TvHeadend` ; barre du bas pendant la lecture : mène à
  `Rss`). Le point de lecture montait de 92 à 277 px pendant la manœuvre, donc
  la piste tournait. Cette seconde série n'a été obtenue qu'après `NAME=… ./run.sh`
  (voir plus bas) : les tentatives d'avant, sur un conteneur fatigué, disaient
  le pager mort et étaient fausses.

### Ce qui ne reproduit pas le défaut demandé, et ce qui a été mesuré à la place

Une matrice de bandes (onze hauteurs de la page Musique, glissement de ~260 px
avec la dérive verticale d'un doigt, aller et retour, identité de page lue sur
pixels) donne, **identique dans les deux images** : trois bandes prennent
l'appui et le pager ne le voit jamais — la barre de recherche (`TextInput`,
`qml/pages/Music.qml:219`), le curseur de progression **pendant la lecture**, et
la bande à partir de la scène 560 qui est le haut de la barre du bas (mesuré
aussi sur l'accueil et sur Musique à l'arrêt, donc sans rapport avec la
musique). Toutes les autres bandes changent de page pendant la lecture. Le
détail est à `docs/KNOWN_ISSUES.md` §2.29, avec la contrainte Qt 5.12
(`DragHandler` indisponible) ; la décision est la tâche 6.11.

Deux autres candidates, mesurées aussi, expliquent un « ça ne répond plus »
sans être un pager bloqué :

- **le plein écran** (`docs/KNOWN_ISSUES.md` §2.30) : un double appui sur
  l'horloge (`qml/pages/Clock.qml:104`, handler `onDoubleClicked`) ou un appui
  sur une photo bascule `settings.fullScreen`, qui met le pager
  `interactive: false` (`qml/Main.qml:1686-1687`) et masque la barre
  (`qml/Main.qml:1947`) ; il ne reste qu'un tap pour sortir, et la page
  n'est pas gelée, elle n'a plus de commande visible ;
- **la copie de la piste sur le thread GUI** (`docs/KNOWN_ISSUES.md` §2.31,
  tâche 4.8) : `loadTrack()` copie le fichier entier avant de poser la source
  audio. Avec un fichier de 184 Mo dans le dossier, l'interface ne répond plus
  3-4 s après l'appui sur Lecture et un glissement parti 400 ms après l'appui
  est reçu 2,2 s plus tard — il arrive à destination et change la page. La
  copie retarde le pager, elle ne le casse pas ; sur l'appareil, avec un
  stockage plus lent, l'attente serait plus longue.

**Ce qui reste à demander** : le scénario exact du rapport (framework, appareil
ou bureau, ce qui était à l'écran, glissement ou barre du bas, si le son
continuait). Sans cette précision, les trois candidates ci-dessus sont tout ce
que deux images et un appareil 24.04 ont produit, et aucune n'est « le pager ne
répond plus ».

### Matériel et harnais de la journée

- Second conteneur d'exécution `lm-demo-2004` (Qt 5.12.8) avec le même profil
  neuf pages, pour que les contrôles du jour portent sur les deux runtimes.
- Le conteneur s'est dégradé en fin de journée (le pager ne répondait plus ni
  au clavier ni aux glissements, et `shot.sh` ne produisait plus de fichier) :
  `NAME=lm-demo-2004 ./run.sh` l'a remis d'aplomb. Un tel état n'est **pas**
  une preuve sur l'application — c'est le harness, l'absence de superviseur de
  Xvfb dans le conteneur après un `docker restart`. Toute conclusion sur un
  « pager figé » exige donc de vérifier d'abord que la fenêtre est là
  (`xwins`) et qu'un geste de contrôle change la page.
- Deux pièges ajoutés à `docs/UI_VALIDATION.md` §9 : une capture demandée
  pendant que la fenêtre n'est pas encore cartographiée ne produit pas de
  fichier (il faut relancer la capture, pas conclure), et deux `docker exec`
  distincts pour un double appui tombent hors de l'intervalle de double clic de
  Qt — les deux clics doivent partir du même shell conteneur.
- Les pilotes de ces mesures (`verify_clean.py`, `chaining_check.py`,
  `bandmatrix_clean.py`, `fs_check.py`, `pager_alive.py`, `bottomband.py`)
  restent hors du dépôt, dans `/tmp/opencode` : ils dépendent du toolkit
  externe. En faire une sonde `tools/debug/` est à décider (règle du dépôt :
  aucune infrastructure de test nouvelle sans accord).

### Réponses du mainteneur (29 décembre) — plein écran réel, veille liée au plein écran, essai de lecture sans copie

Le mainteneur a tranché les quatre points laissés ouverts : **Musique validé**
(horloge : « pas complètement en plein écran, la barre de titre reste visible »
= l'en-tête partagé restait dessiné) ; **6.11** : rester en Qt 5.12 pour
l'instant, laisser ce point de côté et le noter à reprendre au passage Qt 6 ;
**6.12** : un double clic sur l'horloge ou une image bascule fenêtré/grand
écran, l'extinction de l'écran n'est bloquée **qu'en grand écran** et le retour
en mode fenêtré doit rétablir la veille — ce qui ne marchait pas ; **4.8** :
supprimer la copie des pistes si c'est possible. L'appareil a été annoncé
branché, puis a disparu de l'USB avant l'installation (voir plus bas).

- **Horloge plein écran** : `pageHeader` est maintenant masqué en plein écran
  et `pageHeaderHeight` vaut 0 (`qml/Main.qml:385-386`, `:1390`), donc la bande
  de l'en-tête revient à la page. `fs_check.py` sur le code livré, sans traces,
  dans les deux images : mode normal 0,0 de pixels noirs, fond `(35,9,28)`
  (fond d'écran) ; après double appui **0,999** de pixels noirs (contre 0,902
  avant), bandeau du bas `(0,0,0)` ; un glissement en plein écran ne change
  que les chiffres de l'horloge (362 px sur `lm-demo`, 223 px sur
  `lm-demo-2004` = secondes écoulées), pas la page ; le second double appui
  ramène le fond d'écran et la référence Horloge ; un `kill -9` en plein écran
  puis relance revient en mode normal (0,0, bandeau `(17,17,17)`) et le
  premier glissement change la page.
- **Veille** : l'ancien `ScreenSaver` de `qml/pages/Clock.qml` était désactivé
  dès que la page était visible (`onVisibleChanged`) et le double appui ne
  change pas la visibilité : la veille n'était donc jamais rétablie en sortant
  du plein écran. Il est remplacé par un `ScreenSaver` unique dans
  `qml/Main.qml:1099-1102` avec `screenSaverEnabled: !fullScreen` ;
  `qml/pages/Music.qml:33-35` garde le sien pendant la lecture. Sur le bureau
  le service d'écran de Lomiri n'existe pas dans le conteneur (pas de bus de
  session) : le comportement de veille reste **à valider sur l'appareil**.
- **Lecture sans copie** (commit `e028777`, annulé sur appareil le même jour,
  voir la section suivante) : `loadTrack()` pose directement l'URL `file://` du
  fichier, encodée par segment, et
  `copyToCache()`/`currentCacheFile`/`copyIndex`/`sanitizeName()` sont
  supprimés ; `cleanupCache()` au démarrage enlève seulement les
  copies des versions antérieures. **Piège mesuré** : avec la source directe,
  poser `source` puis appeler `play()` dans le même tour laissait le moteur
  arrêté à 0:00 au premier changement de piste, dans les deux images (la
  première série tombait à 13 px après l'échantillon 6 et n'en bougeait plus) ;
  différer `play()` d'un tour (`Qt.callLater`) rétablit
  l'enchaînement : 16 échantillons, deux redémarrages aux échantillons 6 et 12,
  lecture continue après, sur `lm-demo` comme sur `lm-demo-2004`. Le même
  enchaînement a été rejoué avec une piste nommée
  `00 - Été à l'école (test).mp3` placée en tête (accents, apostrophe,
  parenthèses) : deux redémarrages aux échantillons 6 et 12 dans les deux
  images. Aucun `.mp3` n'est plus écrit dans `~/.cache/launchermodular.lut11/`. Avec un fichier de
  192 Mo ajouté au dossier, un appui sur Lecture suivi d'un glissement montre
  la vue déjà en mouvement à +0,4 s (la copie de 184 Mo bloquait 3-4 s).
  **Reste la validation appareil** (AalMediaPlayer, chemins accentués,
  fichier ≥ 50 Mo).
- **Contrôles** : `node tools/tests/run.mjs` 143/143 ;
  `connections-syntax-check.sh` 0 handler inline ; `qmllint` sur
  `Main.qml`, `Clock.qml`, `MusicPlayer.qml` rc=0 dans les images 20.04 et
  24.04 ; builds amd64 rc=0 sur les deux frameworks ;
  `qml-compile-check.sh` 89 fichiers / 0 erreur sur Qt 5.15 et Qt 5.12.8 ;
  aucun `TypeError`/`ReferenceError` dans les journaux des deux conteneurs
  (une erreur `units.g(7)` introduite puis corrigée en `units.gu(7)` avait
  été relevée par le journal du premier essai).
- **Appareil** : `adb devices` a vu `72acb974` (24.04.5, aarch64) le temps de
  lire le répertoire musique, puis l'appareil n'a plus été listé par `adb`
  ni par `lsusb` avant l'installation : le build arm64 et la passe appareil
  restent donc à faire au retour du téléphone.

Documents mis à jour : `docs/KNOWN_ISSUES.md` §2.29 (décision Qt 6), §2.30
(plein écran réel, veille), §2.31 (copie supprimée), backlog lignes 26-28 ;
`docs/work/refacto-qualite/tasks-refacto-qualite.md` 4.8, 6.11, 6.12 ;
`docs/QT6.md` ligne System info ; `docs/ARCHITECTURE.md` page Musique et
plein écran dans `Main.qml`.

### Retour appareil du 29 décembre — MediaHub refuse la source directe, la copie revient

Le build arm64 installé sur `72acb974` a joué le rôle de juge du 4.8 : côté
interface, l'horloge et l'image passent bien en plein écran ; côté musique,
plus rien ne se lit. Le journal de l'appareil au moment de l'appui donne :

- `mpris.Player.Error.InsufficientAppArmorPermissions` — « Warning: Failed to
  authenticate necessary apparmor permissions to open uri: Client is not
  allowed to access: file:///home/phablet/Music/Eric_Serra-The dark side of
  time.mp3 » ;
- puis `qml: Audio error:` avec le même message et
  `qml: onDurationChanged:-140462611`.

La copie dans `~/.cache/launchermodular.lut11/` n'était donc pas une
précaution de performance mais **la condition d'accès posée par
MediaHub/AppArmor sur Ubuntu Touch** : un `file://` hors du cache applicatif
est refusé au client. Le gain mesuré sur le toolkit (source directe, 192 Mo,
glissement à +0,4 s) reste vrai sur le backend desktop, mais n'est pas
obtenable tel quel sur l'appareil.

`qml/pages/music/MusicPlayer.qml` est rétabli sur `copyToCache()` /
`deleteFromCache()` / `currentCacheFile` / `copyIndex` /
`sanitizeName()` (commit `e028777` annulé pour ce seul fichier), avec un
commentaire au-dessus de l'appel qui cite l'erreur MediaHub et renvoie à
`KNOWN_ISSUES.md` §2.31. Le correctif d'enchaînement `EndOfMedia` de
`73654bf` et `cleanupCache()` au démarrage restent. La tâche 4.8 n'est pas
close : supprimer la copie sur le fil graphique demande une copie asynchrone
ou un chemin autorisé par MediaHub, à trancher.

Documents corrigés en conséquence : `KNOWN_ISSUES.md` §2.31 et backlog ligne
28, tâche 4.8, `ARCHITECTURE.md` ligne Musique.

### Validation appareil du 29 décembre — lecture rétablie par la copie dans le cache

Le build arm64 restauré, installé sur `72acb974`, a été relancé proprement
(profil `launchermodular.lut11_launchermodular_2.5.0`, configuration
conservée). Sur l'appareil, Musique ouvre le dossier `Allan Walker`, puis :

- un double appui sur `Alone.mp3` crée
  `~/.cache/launchermodular.lut11/0_Alone.mp3` ; le journal montre
  `setMedia() media: QUrl("file:///home/phablet/.cache/launchermodular.lut11/0_Alone.mp3")`
  et `media-hub: Engine: playing uri: ...`, la capture affiche `0:09 / 2:38`
  et le bouton lecture en pause ;
- l'ajout de `Lily.mp3` à la playlist active le bouton piste suivante : il
  crée `1_Lily.mp3`, supprime la copie précédente et joue à son tour ; le
  bouton précédent recharge `Alone.mp3` dans `2_Alone.mp3` ;
- un glissement du curseur près de la fin de `Alone.mp3` laisse le lecteur
  enchaîner seul sur `Lily.mp3` (`3_Lily.mp3`, capture à `0:16 / 3:15`) sans
  rester arrêté à 0:00 ;
- aucune ligne `InsufficientAppArmorPermissions`, `Audio error` ou
  `AppArmor` refusée n'apparaît dans le journal de l'appareil, ni au
  démarrage, ni au changement de piste, ni à la fin de piste.

La copie dans le cache est donc bien la condition d'accès de MediaHub sur
l'appareil et la lecture y est rétablie. Non rejoués sur l'appareil dans ce
passage : un chemin accentué et un fichier de plus de 50 Mo (la copie reste
sur le fil graphique, tâche 4.8 ouverte).

### Correctif des erreurs QML de lecture (29 décembre)

Le journal de l'appareil, pendant la lecture et à l'arrêt, contenait encore
trois erreurs côté application :

- au démarrage d'une piste,
  `MusicPlayer.qml:660:13: QML Slider: Binding loop detected for property
  "enabled"` ; lors d'un déplacement du curseur,
  `MusicPlayer.qml:703:9: QML Rectangle: Binding loop detected for property
  "width"` — les liaisons QML lisaient directement `audioPlayer.duration` et
  `audioPlayer.position` ;
- à l'arrêt, `qml: Audio error: Warning: Failed to open uri  because it can't
  be found.` (et `** Media playback error`) : `resetPlayback()` remettait
  `audioPlayer.source = ""`, ce qui demandait à AalMediaPlayer/MediaHub
  d'ouvrir une URI vide.

`qml/pages/music/MusicPlayer.qml` ne lit plus les accesseurs `Audio` dans les
liaisons : `currentPosition` et `currentDuration` sont des propriétés locales
alimentées par les signaux `onPositionChanged` / `onDurationChanged`
(`:49-50`, `:90-101`, `:123`, `:147`). Le curseur et les libellés s'appuient
dessus ; la largeur de la barre de progression est bornée à
`progressBar.width` (`:724-725`). `resetPlayback()` ne vide plus la source
(`:360-381`), arrête aussi `seekGuardTimer` et remet position, durée et état
de glissement à zéro ; `loadTrack()` fait de même avant de poser la nouvelle
source (`:346-349`).

Vérifié sur l'appareil avec le build arm64 reconstruit (pid 26387) : aucune
ligne `Binding loop`, `Audio error` ou `Failed to open uri` au démarrage, au
bouton suivant, au bouton précédent, au glissement près de la fin qui enchaîne
seul sur `Lily.mp3`, ni à l'arrêt ; la capture d'écran montre `0:11 / 3:15`
et la barre remplie. Une capture du moniteur PulseAudio de 21,9 s sur
`Alone.mp3` correspond à l'enveloppe du MP3 décodé sans fenêtre de 10 ms
manquante (la capture de 31,1 s d'avant correctif était elle aussi sans
coupure mesurée). Les microcoupures entendues par le mainteneur restent donc
à réécouter avec ce build : seules les erreurs QML ci-dessus ont été
reproduites dans les journaux, aucune coupure n'a été mesurée dans le flux
PulseAudio.

Contrôles : builds amd64 20.04 et 24.04 rc=0, build arm64 rc=0,
`qml-compile-check.sh` 89 fichiers / 0 erreur sur les deux images, `qmllint`
sans nouveau message, `connections-syntax-check.sh` 0, tests JS 143/143 ;
`chaining_check.py` sur les deux conteneurs : la barre de progression avance
et le bouton stop ne produit plus d'`Audio error`.

### Tâche 4.8 — lien dur dans le cache au lieu de la copie

La copie dans `~/.cache/launchermodular.lut11/` ne peut pas être supprimée
tant que MediaHub/AppArmor exige ce chemin, mais elle n'a pas besoin d'être
une copie : sur l'appareil `/home/phablet/Music` et le cache sont sur le même
système de fichiers (`device 2063`). `Terminalaccess` expose désormais
`linkFile(source, destination)` (`::link()` sous `Q_OS_UNIX`, échec renvoyé
sans bruit si le système de fichiers diffère) ; `copyToCache()` l'essaie
avant `copyFile()`. Le chemin du cache et le nom du fichier ne changent pas,
donc le contrôle AppArmor de MediaHub voit toujours un URI sous le cache, et
le repli copie reste disponible si le lien échoue. `deleteFromCache()` et
`cleanupCache()` suppriment le lien sans toucher au fichier source.

Nouvelle suite QtTest dans le harnais existant : `tests/terminalaccess/`
(vérifie le lien sans copie, `isSymLink()` faux, contenu lu, remplacement
d'une destination existante, refus d'une source absente) ; `tests/run.sh`
l'exécute après XmltvHelper et ContactHelper.

Vérifié sur le toolkit dans les deux images :

- `lm-demo` (Qt 5.15.13) et `lm-demo-2004` (Qt 5.12.8) : `chaining_check.py`
  joue la première piste ; le fichier du cache a le même inode que
  `/work/demo/Music/01 - Astra Vox - Solar Drift.mp3` avec `nlink=2` ; après
  le bouton stop, le cache est vide et la source repasse à `nlink=1` ;
  aucune ligne `Audio error`, `Failed to open` ou `Binding loop` ;
- `tests/run.sh` : XmltvHelper 2/2, ContactHelper 2/2, Terminalaccess 1/1
  sur Qt 5.15.13 et Qt 5.12.8 ; les en-têtes affichent
  `/tmp/xmltvhelper-tests-qt5.15.13` puis `-qt5.12.8` (et de même pour les
  deux autres suites), ce qui ferme la tâche 8.6 : les deux cibles
  n'écrivent plus dans le même répertoire de build ;
- builds amd64 24.04 et 20.04 rc=0 ; build arm64 rc=0 (paquet produit) ;
  `po/` restauré après chaque build.

**Validation appareil du 29 décembre (après reconnexion `adb`)** : le
téléphone `72acb974` avait lâché `adb`/libusb avant l'installation du build
arm64 avec lien dur ; une fois revenu, le paquet a été installé (rc=0,
configuration conservée), relancé (pid 29394), puis joué avec ses fichiers :

- `Alone.mp3` : `0_Alone.mp3` partage l'inode `5572569` avec la source et
  `nlink=2` ; `Alone.mp3` reste à `nlink=2` pendant la lecture ;
- ajout de `Lily.mp3` puis bouton suivant : `1_Lily.mp3` partage l'inode
  `5572570` avec `Lily.mp3` (`nlink=2`), `Alone.mp3` retombe à `nlink=1` ;
- bouton précédent : `2_Alone.mp3`, même inode ; glissement près de la fin :
  enchaînement automatique vers `3_Lily.mp3`, même inode ;
- bouton stop : plus aucun `.mp3` dans le cache, `Alone.mp3` et `Lily.mp3`
  reviennent à `nlink=1`, tailles intactes ;
- aucune ligne `InsufficientAppArmorPermissions`, `Audio error`, `Failed to
  open` ou `Binding loop` dans le journal de l'appareil.

La tâche 4.8 est validée sur l'appareil pour le cas réel `/home` (musique et
cache sur le même système de fichiers) ; le repli `copyFile` reste pour un
dossier musique situé sur un autre système de fichiers, non mesuré par cette
passe.

### Tâche 7.4 — `QtQuick.XmlListModel` couvert par Platform et PageRequirements

`Platform` expose `hasXmlListModelModule` (détection `QtQuick/XmlListModel`,
ligne ajoutée à `diagnostics()`), `PageRequirements` le mappe vers
`QtQuick.XmlListModel` et l'exige pour `Rss.qml` et `TvGuide.qml`. Le `Loader`
du widget Météo de `Home.qml` reste inactif sans ce module, et l'horloge
reprend alors toute la largeur. Les dépendances dures de `Main.qml` et
`QtQml.Models` pour `Rss.qml` sont écrites dans `docs/ARCHITECTURE.md`.

Un test Node parcourt maintenant tous les `.qml` et refuse tout module importé
qui ne serait ni dans `PageRequirements.MODULES` ni dans la liste des
dépendances dures documentées : `node tools/tests/run.mjs` **145/145**.
Nouvelle suite `tests/platform/` dans `tests/run.sh` (présent/absent +
diagnostics) : **1/1** sur Qt 5.15.13 et Qt 5.12.8. Builds amd64 24.04/20.04
et arm64 rc=0 ; `qml-compile-check.sh` 89 fichiers / 0 erreur sur les deux
images. Paquet arm64 installé sur `72acb974` (pid 33254) : l'accueil affiche
toujours horloge et météo côte à côte, aucune erreur QML dans le journal.

### Pistes mémoire futures consignées le 29 décembre (non prioritaires)

Le mainteneur demande de consigner, sans les prioriser, quatre cibles
d'optimisation ciblée plutôt qu'un mécanisme de décharge RAM → disque :

- vignettes de la galerie (`cacheBuffer`, résolution de décodage, relâchement
  hors écran) ;
- modèle XMLTV parsé et coût des pages voisines ;
- libération LRU éventuelle des composants QML de `pageComponents`, avec
  mesure du rechargement ;
- `keepAlive` de Musique conditionnel à la lecture, en préservant playlist et
  sélection.

Elles sont inscrites dans la tâche 5.2 et au §7.5 du design. La conclusion
retenue reste : pas de pagination RAM → disque générique des pages QML.

### Tâche 5bis.6 — trousseau système inventorié, `SecureStore` conservé

Inventaire DBus du 29 décembre (détail au §8.2.1 du design) :

- appareil `72acb974` (24.04.5) : `gnome-keyring-daemon` tourne,
  `org.freedesktop.secrets` est joignable depuis le profil click
  (`GetNameOwner` → `:1.22`, `Peer.Ping` OK) ;
- toolkit 24.04 `lm-demo` : `gnome-keyring-daemon` présent, `Peer.Ping` OK ;
- toolkit 20.04 `lm-demo-2004` : fichier service présent mais activation
  refusée (`Spawn.ExecFailed: Operation not permitted`), aucun propriétaire
  du nom.

Le trousseau n'étant pas garanti sur la cible 20.04 maintenue, `SecureStore`
reste la solution de référence ; aucune migration de secret ni repli en clair
n'est engagé. La tâche 5bis.6 est fermée sur son critère d'inventaire et de
recommandation ; une migration future demanderait une dépendance
supplémentaire (`libsecret`/QtKeychain) et une décision du mainteneur.

### Tâche 5.1 — base `VmRSS` au repos établie le 29 décembre

Protocole §7.1 exécuté sur `72acb974` avec le paquet arm64 `d829f7f` (md5
`c64c1e3d82c05bd1e88e27d3ffbc22af`, binaire md5
`caf467f74a149da739616ae34b0506a0`), profil 13 pages, portrait,
`debugLoggingEnabled=false` (valeur restaurée à `true` ensuite), trois
lancements normaux, lecture 30 s après une attente de démarrage de 8 s :

- `VmRSS` : 206 368 / 206 824 / 207 332 kB, **médiane 206 824 kB (~202 Mio)** ;
- `RssAnon` : 69 604 / 71 708 / 70 860 kB (médiane 70 860) ;
- `RssFile` : 136 628 / 134 980 / 136 336 kB (médiane 136 336) ;
- `VmHWM` : 206 480 / 206 936 / 207 420 kB ; 25 threads à chaque fois.

Une série complémentaire à ~70 s après lancement donne 206 548 / 207 732 /
210 244 kB : l'ordre de grandeur est stable. L'ancien relevé de 312 Mio
(§7.3) datait d'un usage réel avec le débogage actif ; l'écart n'est pas
attribué. Les points secondaires (tour des pages puis retour, repos de 10 min)
restent à mesurer. Détail et tableau au §7.4 du design.

### Tâche 5bis.3 — les copies de réponse serveur quittent le fichier de profil (29 décembre)

**Le support prévu par la tâche n'existe pas, et c'est une contrainte mesurée.**
La tâche écrivait « `~/.cache/launchermodular.lut11/`, chemin déjà utilisé et
inscriptible ». Inscriptible, oui : `Terminalaccess` expose `writeBytes` et
`fileExists`, mais **aucune lecture** (`plugins/Terminalaccess/terminalaccess.h`),
`MySettings` est un wrapper DBus du système, et `worker-capabilities-check.sh` a
mesuré qu'un `WorkerScript` n'atteint **aucun module QML**. Un fichier JSON dans
le cache aurait donc fallu le relire soit par une API bloquante nouvelle (règle 5
d'AGENTS.md : `Terminalaccess` tient un `QProcess` partagé et bloquant), soit par
une dépendance. La copie est allée dans la cinquième base LocalStorage de
l'application, déjà l'aire des données (flux, tâches, notes, playlists), dont la
disponibilité est mesurée sur les deux images (`Platform.hasLocalStorageModule`).

**Ce qui est écrit.** `qml/helpers/SnapshotStore.qml`, instancié dans `Main.qml`
et exposé par `launchermodular.snapshotStore` (un singleton QML ne verrait pas
l'export, comme pour `DataSync`) ; une ligne par instantané dans
`launchermodular-snapshots`, base ouverte à la première utilisation et jamais au
démarrage. Péremption de sept jours **vérifiée à la lecture**, la copie périmée
étant effacée par la lecture qui la trouve — pas de minuteur de plus. Plafond
**réutilisé** de `CachePolicy.MAX_STORED_BODY_BYTES` (refuser un corps trop gros
**sans effacer** la copie en place, seul affichage hors ligne de la page) plutôt
que d'inventer un deuxième nombre pour la même question. Un corps vide supprime
la ligne : une page qui a listé un dossier vide ne doit pas afficher le contenu
du dernier dossier non vide. Écriture contre les trois pièges mesurés de
`localstorage-capabilities-check.sh` : colonne lue sur la ligne, une instruction
par transaction, ouverture de base attrapée (le magasin rend alors « pas
d'instantané », le lancement n'est pas engagé).

**Migration : aucune.** `read()` accepte la valeur que le profil d'une version
antérieure portait encore et l'écrit **avec la date qu'elle contient** (une copie
datée d'avant la péremption n'est pas reprise : écrite puis jetée dans le même
appel), puis l'appelant remet sa propriété à `''`. Les deux propriétés restent
déclarées dans `Main.qml` (règle 1), commentées comme vestigiales.

**Vérifications réellement exécutées.**

- sonde nouvelle `tools/debug/snapshot-store-check.sh`, **verte dans les deux
  images** (`clickable/amd64-ut24.04-1.x-amd64`, `clickable/amd64-20.04-amd64`) :
  16 assertions, dont rendu d'une copie d'une heure, péremption à huit jours
  avec effacement, plafond accepté à sa valeur exacte et refusé au caractère
  suivant, copie précédente conservée après un refus, reprise du profil gardant
  sa date, suppression comptée par `rowsAffected`. La sonde **lit le plafond dans
  `CachePolicy`** au lieu de le répéter, et son harnais crée ses propres clés
  (« sonde-… ») dans le conteneur : aucune donnée de l'application n'est lue.
- montrée **capable d'échouer** sur deux mutants d'un arbre copié : plafond
  neutralisé (`if (false)`) → `plafond-refuse` en échec ; péremption neutralisée
  (cent ans) → `perimee-lecture` et `reprise-perimee` en échec, `rc=1` dans les
  deux cas.
- builds `rc=0` : amd64 `ubuntu-touch-24.04-1.x`, amd64 `ubuntu-sdk-20.04`,
  arm64 `ubuntu-touch-24.04-1.x`. `po/` restauré après chaque build.
- `sh tools/debug/qml-compile-check.sh` : **91 fichiers compilent, 0 erreur**
  dans les deux images (`helpers/SnapshotStore.qml` compile, imports résolus) ;
  `node tools/tests/run.mjs` **145/145** ; `connections-syntax-check.sh`
  **0 handler inline**.
- **affichage hors réseau et profil qui redescend, vus en desktop** (conteneur
  `lm-demo`, Qt 5.15.13, paquet copié dans `/opt/app`) : ouverture de la page
  Calendrier → la base contient `nextcloud-calendar` (3 006 octets) et
  `nextcloudCalendarCacheJson=` est revenu **vide** dans le fichier de profil.
  Deuxième essai, **faux backends arrêtés** puis relance : la page affiche
  toujours son mois de décembre avec « The server did not answer (timeout or
  connection error) » — la copie affichée vient donc du nouveau support. Troisième
  essai : le fichier de profil restauré à la main (valeur ancienne réintroduite)
  a été **re-nettoyé tout seul** à l'ouverture de la page.

**Limites, écrites sans les maquiller.** Rien de ce qui précède n'est une
validation sur l'appareil : le téléphone n'est pas connecté depuis la validation
de 4.8, et la cible 20.04 n'a été vue que par la compilation QML et la sonde. Le
cache HTTP `cached-requests-db` n'est **pas** touché (2 documents mesurés, §8.1) ;
sa surveillance reste D2. Aucun gain de temps de démarrage n'est revendiqué : il
n'a pas été mesuré.

**Effet de bord heureux pour 3.8.c** : la question Q1 de l'inventaire applicatif
(« où va la copie ») est tranchée par les faits — son conteneur existe, un
fichier serait injoignable en lecture, la copie d'inventaire entre dans le
magasin.

---

## 29 décembre 2026 (après-midi) — validation appareil de 5bis.3, mesure mémoire, et trois faits d'outillage

**Installation.** `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable` (build +
installation + lancement, commande du README) : le build et l'installation
passent, le **lancement** échoue d'abord par un `Segmentation fault`. Cause
constatée, pas devinée : l'instance du paquet **précédent** était encore vivante
à l'état `T` (stopmée) sur un répertoire `(deleted)` — `clickable` avait printé
« Could not kill app ». Après `kill -9` de cette instance et relance,
l'application démarre et prend le focus (`com.lomiri.Shell.FocusInfo
isPidFocused` répond `true`). **À retenir** : après une installation par adb,
vérifier qu'il ne reste pas d'ancienne instance avant de conclure à un crash.

**5bis.3 validé sur l'appareil** (24.04, build `34038ef`, sur le fixture réel de
l'utilisateur : 14 930 octets de copie d'agenda dans le fichier de profil) :

- ouverture de la page Calendrier Nextcloud → le journal imprime
  `SnapshotStore: nextcloud-calendar repris du fichier de profil` ; même ligne
  pour `nextcloud-folders` à l'ouverture de la page Dossiers ;
- la base LocalStorage est créée avec deux lignes : `nextcloud-calendar`
  13 534 octets, `nextcloud-folders` 1 697 octets ;
- **l'horodatage repris est celui du corps** : le `stamp` de la ligne égale le
  `stamp` du JSON repris du profil (10:30 locales ce jour-là), pas l'heure de la
  visite. C'était le point de contrat le plus facile à rater (une copie reprise
  datée de « maintenant » ferait croire au moteur de rafraîchissement qu'elle
  est fraîche) ; il est maintenant vu sur l'appareil, pas seulement en sonde ;
- les deux propriétés du profil (`nextcloudCalendarCacheJson`,
  `nextcloudFoldersCacheJson`) sont revenues **vides** sans intervention.

**Trois faits d'outillage qui ont coûté une heure** (écrits pour ne pas la
reperdre, repris dans `docs/work/page-aujourdhui/avancement-…`) :

1. **pas de capture d'écran possible sur cet appareil ici** : `mirscreencast`
   échoue (`Failed to load hybris linker … cannot allocate memory in static TLS
   block`), `/system/bin/screencap` échoue (`libandroidicu.so not found`),
   `/dev/fb0` n'existe pas. **Corrigé le 29 décembre dans le même lot** : la
   capture marche avec `GLIBC_TUNABLES=glibc.rtld.optional_static_tls=1048576`
   (voir le recette de `docs/UI_VALIDATION.md`) ;
2. **un device `uinput` branché pendant que l'application tourne ne lui
   parvient pas** : le composeur le voit (`Input device added: … TouchScreen`)
   mais l'application imprime, à chaque geste, `QObject: Cannot create children
   for a parent that is in a different thread. (Parent is QInputInfoManagerMir
   …)` et ne reçoit rien. **Méthode qui marche** : créer le device, le garder
   vivant (helper `/tmp/keep_touch.py` sur l'appareil, file `/tmp/inject.q`),
   **puis** démarrer l'application ;
3. **sur Guide TV et TVHeadend, un glissement horizontal pris au milieu de
   l'écran ne change pas de page** : il est consommé par la grille
   (`TvGuide.qml:1015`, `TvHeadend.qml:686`). Pris depuis la colonne des chaînes
   (x ≈ 120), il atteint le pager. Consigné comme point **J** de
   `docs/UX_ROADMAP.md`.

**Mesure mémoire (profil 13 pages, `debugLoggingEnabled = true`, donc majorée
par rapport à la base 5.1 prise journal coupé).** Voir la tâche 5.1 pour les
chiffres. Le résultat qui change une décision : **12 aller-retours entre deux
pages font +40 kB**, alors qu'un tour des 13 pages fait 2 à 3 MB une fois le
premier tour payé. La création/destruction de page ne retient rien ; ce qui
monte est du contenu que les pages gardent. **La piste « paginer / détruire les
pages » est donc écartée par la mesure**, et 5.2 doit porter sur le bornage du
contenu gardé (premier candidat : la Guide TV, 849 entrées EPG et 584 programmes
reconstruits à chaque visite, visibles au journal).

**4.2 (minuteurs « maintenant ») — ce que l'appareil peut et ne peut pas
prouver.** La lecture du code confirme le montage : les minuteurs sont
`running: <page>.visible` (`TvGuide.qml:819`, `TvHeadend.qml:571`) et
`Main.qml:1907` lie `item.visible` de chaque page au fait d'être l'entrée
courante, donc une page voisine a son minuteur arrêté (`Main.qml:1864` détruit
au-delà de la distance 1). **Mais le minuteur n'imprime rien** : la « preuve par
journal » demandée par la tâche n'existe pas, et ne peut exister qu'en
ajoutant une ligne `DEBUG_MODE` (`onRunningChanged`). **Décision à prendre** :
instrumenter (une ligne par minuteur, quatre fichiers, deux cibles à rebuild)
pour solder 4.2, ou le solder sur la lecture du code. Le coût réel d'un tic de
60 s est de toute façon négligeable devant les 1 % d'un cœur mesurés au repos.

**Reste non validé, sans détour possible.** La cible **20.04 sur appareil** est
hors de portée ici : le téléphone du mainteneur est en 24.04. L'affichage
**hors ligne** de la copie sur l'appareil demande le mode avion (action visible
sur le téléphone). Les points **4.3** (lightbox de la galerie) et **4.6**
(réglages de l'horloge, délégués) sont visuels : sans capture d'écran
appareil, ils restent au mainteneur. Les **micro-coupures audio** demandent une
oreille.

## Écho du lot M1 de « Aujourd'hui » sur ce chantier (29 décembre)

Le lot M1 de la page « Aujourd'hui » déplace la météo du widget vers
`qml/helpers/WeatherSource.qml` : les deux `XmlListModel`, l'abonnement à
`weatherKey` et les règles ville/clé/mode démo y vivent maintenant, et le widget
de l'accueil n'en est qu'une vue qui s'`attach`. Pour ce chantier, trois choses
changent de lecture :

- un **second écran de météo ne coûtera pas un second modèle ni une seconde
  requête** : c'était l'objet de la règle « une vue qui garde ses données pour
  elle n'appelle pas `register`, elle écoute `synced(key)` » du §8.1
  d'`docs/ARCHITECTURE.md` ; la règle est appliquée, pas seulement écrite ;
- la **condition de téléchargement** de la météo n'est plus la visibilité d'une
  page mais la présence d'au moins une vue attachée. Mesuré sur le conteneur de
  démonstration : widget caché, le journal rend `plus aucun abonne pour weather,
  cle rendue`, et widget affiché une seule ligne `subscription weather`. Une
  installation sans météo ne demande donc rien au service, ce qui est le genre
  d'économie que le §5 (poids mémoire) cherchait du côté réseau ;
- le **coût fixe restant** est un `Item` et deux modèles vides, négligeable
  devant les 19 084 kB du premier tour complet mesuré plus haut, lui-même
  dominé par le contenu que les pages gardent.

Le lot a été validé par `tools/tests/weatherrules.test.mjs` (8 tests, dont l'URL
identique à l'expression remplacée), les deux builds 24.04 (amd64 et arm64) et
20.04 (amd64), `qml-compile-check.sh` sur les deux images (90 fichiers / 0
erreur), et le widget à l'écran sur le conteneur 24.04. **Reste l'appareil**
(tâche M1.6 de `docs/work/page-aujourdhui/tasks-page-aujourdhui.md`).

**M1.6 est fait depuis (29 décembre, après ce paragraphe)** : le paquet arm64 a
été installé sur le téléphone du mainteneur et la garde « pas de vue, pas de
requête » y est vérifiée par journal — widget affiché, une seule ligne
`DataSync: subscription weather` par exécution ; widget masqué, **zéro** ligne
météo pour ce pid. Détail et limites dans
`docs/work/page-aujourdhui/avancement-page-aujourdhui.md`.

## 29 décembre 2026 — 4.2 : les minuteurs « maintenant » ont leur preuve par journal

**Décision du mainteneur reçue le 29 décembre : instrumenter.** Quatre minuteurs
portent donc une ligne `DEBUG_MODE` sur `onRunningChanged` —
`qml/pages/Clock.qml`, `qml/pages/clock/Settings.qml`, `qml/pages/TvGuide.qml`,
`qml/pages/TvHeadend.qml` — écrite dans la forme ancienne (`onRunningChanged:`
 suivi d'une instruction), jamais `function onRunningChanged()` : la seconde ne
**se connecte à rien sous Qt 5.12 sans rien imprimer** (`tools/debug/
connections-syntax-check.sh` la refuse). Chaque ligne est précédée de trois lignes
de commentaire disant pourquoi elle existe, pour que personne ne la prenne pour
un bruit à supprimer.

**Niveaux de vérification, séparés.**

| Niveau | Ce qui a tourné | Résultat |
|---|---|---|
| Compile | `clickable build --arch arm64` et amd64 sous `ubuntu-touch-24.04-1.x`, amd64 sous `ubuntu-sdk-20.04` | rc=0 sur les trois |
| Sonde QML | `tools/debug/qml-compile-check.sh` dans les deux images | 90 fichiers compilent, 0 erreur, 3 hors portée (les deux images) |
| Garde de forme | `sh tools/debug/connections-syntax-check.sh` | 0 handler en forme inline |
| Tests purs | `node tools/tests/run.mjs` | 153/153 |
| Appareil | paquet arm64 installé sur `72acb974` | voir ci-dessous |

**Sur l'appareil, avec le paquet instrumenté** (pid `81398`) :

```text
15:12:21  qml: Clock: minuteur de l'heure demarre
15:12:21  qml: Clock: minuteur de l'heure arrete
15:12:23  qml: Clock: minuteur de l'heure demarre
15:12:23  qml: Clock: minuteur de l'heure arrete
15:12:57  qml: Clock: minuteur de l'heure demarre
15:14:00  qml: Clock: minuteur de l'heure arrete     ← la page quittée
15:14:05  qml: TvHeadend: minuteur maintenant demarre ← la page atteinte
```

Le montage est donc prouvé par journal sur l'appareil pour **l'horloge de la page
et pour TVHeadend** : le minuteur démarre à l'arrivée, s'arrête au départ. Deux
`demarre` à une seconde d'intervalle au démarrage (15:12:57 et 15:12:58) montrent
que deux objets `Timer` existent à ce moment — le pager précharge les voisines —
sans qu'aucun `arrete` manque ; la revue n'a pas établi lequel des deux imprimait.
**La page Guide TV n'a pas été atteinte** pendant la session, donc son minuteur
n'a pas sa preuve par journal sur l'appareil : le code est le même que TVHeadend,
ce qui est une raison de faire confiance au montage, pas une mesure.

**Le paquet nettoyé** (la sonde météo du lot « Aujourd'hui » retirée, les lignes
de minuteur conservées, pid `84709`) : les lignes `demarre` / `arrete` sortent
toujours au démarrage, l'abonnement météo est pris une fois, **plus aucune ligne
`WeatherSource:`** — la sonde n'est donc pas dans le paquet livré — et le journal
du processus ne contient aucune erreur QML (seule ligne proche d'une erreur : le
`libpng warning: iCCP: known incorrect sRGB profile` déjà connu).

**Un fait d'appareil qui intéresse le lot 5bis.** À 15:26:02, sur le processus
précédent, le journal a imprimé de lui-même :

```text
qml: DataSync: plus aucun abonne pour tvheadend:pmy6h1zzv3pjn, cle rendue
qml: DataSync: plus aucun abonne pour nextcloud-folders:pmy6h208vpdxa, cle rendue
```

C'est le chemin « dernier abonné parti » du moteur, **vu sur l'appareil**, déclenché
par la destruction de pages non `keepAlive`. Il ne prouve pas le cas météo (la page
Accueil est `keepAlive`, voir `docs/work/page-aujourdhui/avancement-…`), mais il
prouve que ce chemin s'exécute bien sur l'appareil et pas seulement dans le
conteneur.

**Trois faits d'outillage, écrits pour ne pas les repayer.**

1. **un geste injecté ne atteint pas un processus démarré après le device
   `uinput`** : `keep_touch.py` tournait depuis avant le processus `81398` et lui
   livrait bien les gestes ; après `pkill -9` et un nouveau lancement (`84709`),
   le fichier `/tmp/inject.q` est bien consommé (taille 0) mais l'application ne
   réagit pas — pas de `Retrieve page`. **Il faut donc relancer le composeur de
   gestes pour chaque nouveau démarrage de l'application**, ou faire les gestes
   avant de tuer et relancer ;
2. **lancer une seconde fois l'application pendant que la première tourne finit
   mal et ce n'est pas un bogue du lot** : `clickable` n'arrive pas à tuer
   (`Could not kill app`), puis le `lomiri-app-launch` qu'il lance rend la main
   sur `Segmentation fault` (lu dans le log de l'installation, rc=1). Le paquet
   est pourtant en place — vérifié en lisant les fichiers installés. Un lancement
   manuel, après `pkill`, démarre normalement ;
3. **les citations écrites sans nom de fichier sont hors du champ des deux
   outils** : en ajoutant cinq lignes à `TvGuide.qml`, tout ce qui vient après
   décolle de 5. `tools/debug/doc-line-drift.py` a repositionné 26 citations
   portant un nom de fichier, et a **laissé sur place** les `:891-898`, `:860`,
   `:895`, `:1010` écrits « à la suite » dans la phrase. La revue humaine les a
   rattrapés et réécrits avec le nom de fichier à chaque numéro (donc sous la
   garde du vérificateur, qui est passé de 599 à 616 références contrôlées). La
   même revue a trouvé deux numéros **faux déjà dans la base** (28 décembre) :
   `TvHeadend.qml:679` et `:692` désignaient `contentHeight` et une hauteur de
   ligne, pas les `Repeater` annoncés — corrigés en 693 et 706.

## 29 décembre 2026 — le rouge du job `verify` a une cause, et ce n'était pas celle annoncée

Le deuxième run après le durcissement de la sonde (`52612960897`, les deux frameworks)
a enfin imprimé ce que le conteneur répondait, et cela nommait la cause :

```
ARRET lot 1 sans ligne de resume (docker rc=255, code retour 255 du conteneur): Auto…
--- sortie du conteneur, 40 premieres lignes ---
file:///work/probe.qml:24 Unterminated regular expression literal
```

`probe.qml` est le fichier que `qml-compile-check.sh` **génère** pour passer sa liste de
fichiers à `qmlscene` (le binaire refuse tout autre argument). Cette génération écrivait
ses lignes avec `echo`. Or `echo` n'est pas une commande : sous bash `\n` reste deux
caractères, sous `dash` — l'`/bin/sh` d'un coureur GitHub Actions — devient un saut de
ligne. La regex du message d'erreur (`replace(/\n/g, " | ")`) partait en deux lignes, le
probe n'était plus du QML valide, et les onze lots mouraient en une seconde sans ouvrir
un fichier. Le poste du mainteneur a `/bin/sh` → `bash` : la sonde était donc verte ici,
rouge là-bas, et **aucune des vérifications du lot ne pouvait le voir**, puisqu'aucune
n'était lancée sous `dash`.

**Il faut le dire nettement : la conclusion écrite le matin même était fausse.** Le
paragraphe « la cause du rouge de CI est reproduite localement » de `toolKit/docs/DEBUG_README.md`
§6.1bis attribuait le rouge à l'abort `qmlscene` sans GPU (rc 134). C'est une classe
réelle d'interruption, mesurée pour de bon — mais ce n'était pas ce rouge : les codes
retour du CI disaient 255 et la sortie nommait une erreur de littéral de regex. Le
paragraphe est corrigé sur place, la mesure GL reste comme mesure.

**Reproduction, en une commande** (Docker, aucune image particulière) :

```sh
dash tools/debug/qml-compile-check.sh pages/Home.qml
# ARRET lot 1 … (docker rc=255) : file:///work/probe.qml:15 Unterminated regular expression literal
```

**Trois changements, dans l'ordre.**

| # | Changement | Niveau où il est prouvé |
|---|---|---|
| 1 | `write_probe()` n'écrit plus qu'avec `printf '%s\n'` (identique sous tous les shells), et prend des URL complètes — ce qui permet un lot de contrôle hors de l'arbre de build | les cinq shells du poste rendent les mêmes octets ; la sonde passe sous `dash` |
| 2 | un **lot de contrôle** ouvre toute exécution : deux QML écrits par la sonde, un qui doit se charger, un qui doit refuser (le second fait passer la branche d'erreur, c'est-à-dire la ligne que `dash` cassait). Un écart imprime le probe **tel qu'écrit** et sort `2` : un générateur cassé ne peut plus se déguiser en « 0 fichier regardé » | `rc=0` sous `bash` et sous `dash`, avec le lot de contrôle passé |
| 3 | `tools/debug/probe-generation-check.sh` : compare les octets d'un probe généré entre `sh`, `bash`, `dash`, `ash`, `ksh`, `zsh` selon ce que la machine installe ; `GEN=` autorise à le lancer sur un mutant. Il est ajouté au job `verify`, avant le build (pas de Docker, ~1 s) | montre `tous les shells trouvent la meme generation` (5 shells, 21 lignes) sur le code corrigé ; **rend 1** sur un mutant écrit comme l'ancien code, avec le diff — `dash`, `ash`, `zsh` coupent la regex, `bash` et `sh` non. Un poste à shell unique imprime « consider this check as not run » au lieu d'un OK inutile |

**Leçon pour tout `tools/debug/` qui génère du code** (écrite dans `toolKit/docs/DEBUG_README.md`
§6.1bis et dans `AGENTS.md`) : une sonde verte sur un poste ne dit rien des autres
shells. Le texte généré s'écrit avec `printf '%s\n'`, il est comparé entre shells, et il
est exécuté une fois sur une entrée dont le résultat est connu d'avance.

**Ce qui a réellement tourné le 29 décembre au soir** : `probe-generation-check.sh` vert
sur le code corrigé et rouge sur le mutant ; `qml-compile-check.sh` sous `dash` sur 2
fichiers (`rc=0`) puis sur l'arbre entier ; `qml-compile-check.sh` sous `bash` sur 7
fichiers des deux images. **Ce qui reste dû** : un run **vert** du workflow, ce qui
suppose de pousser la branche — sans push, ni cette correction ni celles de la page
« Aujourd'hui » ne peuvent être vues par CI.

## 1er janvier — les traces QML ne sortent plus qu'en mode debug

Sur la demande du mainteneur : un `console.log` s'exécutait à chaque appel,
release comprise, quel que soit le chemin (les `### …` de la recherche de
dossiers noyaient le journal à chaque frappe). La règle appliquée est celle du
§S8/§S11 côté C++, dans sa forme QML : `if (DEBUG_MODE) console.log(...)` —
la propriété de contexte déjà en place (`debugflags.cpp`, écrite par la page
« Réglages »), donc la valeur est reprise dès la trace suivante sans
redémarrer l'application.

- **Traces de déroulé** (recherche de dossiers, actionneur, accueil, horloge,
  météo, cached-HTTP, pages) : gardées par `DEBUG_MODE`. Les blocs déjà gardés
  ne l'ont pas été deux fois : ceux de `FolderSearch.qml` l'étaient déjà par
  sa propriété `debugMode` (fausse par défaut), ceux de `Home.qml:949-950` par
  leur `if (DEBUG_MODE) {` englobant, et le « Not caching » de
  `CachedHttpRequest.qml` par l'option `isLoggingEnabled` du demandeur.
- **Vraies erreurs** (bases LocalStorage impossibles à ouvrir, actions
  refusées par un garde, réponses illisibles) : basculées en `console.warn`,
  visibles même en release, comme les `qWarning` du §S8.
- **Fichiers hors garde, décidés et non subis** : les trois `.js` de worker
  (`qml/Jslibs/Processing/…`, `qml/helpers/CachedHttpRequest.js`) tournent
  dans un thread `WorkerScript` sans propriété de contexte — `DEBUG_MODE` n'y
  existe pas (mesuré par `worker-capabilities-check.sh`) ; leurs journaux sont
  de toute façon des erreurs, laissées telles quelles.

Vérifications réellement faites : inventaire occurrence par occurrence des
`console.log` non gardés (55, puis 0 hors blocs déjà gardés et workers) ;
`node tools/tests/run.mjs` 288/288 ; `connections-syntax-check.sh` vert ;
`doc-line-check.sh` vert sur 716 références ; `doc-line-drift.py --apply` a
repositionné les citations déplacées par les lignes insérées. **Reste dû** :
`qml-compile-check.sh` et les sondes qui chargent ces fichiers (Docker +
arbre de build), donc la preuve sur les deux images appartient au prochain
run CI ; trois citations de blocs (`NotesModel.qml:31-51`,
`Main.qml:141-253`, `MusicPlayer.qml:331-352`) restent signalées par le
drift-tool parce que le texte cité a changé (`log`→`warn`) alors que
l'adresse reste juste — le pointeur désigne toujours la bonne fonction.

## 1er janvier — revue de la PR #37 : deux défauts corrigés avant merge

La relecture de la PR « feature/refacto » a trouvé deux défauts que la CI
verte ne voyait pas (aucun test ne les traverse). Les deux sont corrigés ici.

- **`UrlGuard.hostOf` contournable par le fragment ou la requête.**
  L'autorité se coupait au premier `/` et le premier « @ » trouvé derrière
  passait pour un usager : `http://evil.com#@127.0.0.1` rendait l'hôte
  « 127.0.0.1 » et la règle du réseau local taisait l'avertissement
  « http non chiffré » pour un serveur public. Le découpe est maintenant
  `/ ? #` (RFC 3986) ; le même correctif ferme `http://#@1.2.3.4`, qui
  inventait un hôte là où QUrl n'en voit pas. Et `isPrivateIpAddress` refuse
  les octets à zéro initial : `010.1.1.1` est lu en octal (donc public) par
  les resolveurs de type `inet_aton`, il était classé privé.
- **`WeatherSource.modelAnswered` comptait les transitions intermédiaires.**
  `reload()` fait transiter chaque modèle par `Loading` avant
  `Ready`/`Error`, et le compteur `pendingModels` (à 2) décrémentait sur
  tout `statusChanged` : les deux « Loading » épuisaient le compteur,
  `finir(true, "")` partait **avant les données**, le message « The weather
  service did not answer » était inatteignable, et `DataSync` enregistrant
  un succès faisait reposer la clé météo une période entière après un vrai
  échec. Seuls les statuts terminaux comptent désormais.

Preuves réellement faites : test `hostOf: la requete et le fragment ne sont
pas l'autorite` **rouge avant le correctif** (287/289) et vert après
(289/289) ; `node tools/tests/run.mjs` complet vert ; `doc-line-check.sh`
vert. **Non testé ici** : `WeatherSource` n'a pas de sonde (ses modèles
touchent le réseau) — la correction est une lecture de la sémantique
`XmlListModel.reload()` ; la preuve appartient à un journal d'appareil ou de
desktop, consignée comme reste dû.
