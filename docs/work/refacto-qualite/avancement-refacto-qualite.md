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
les « aperçus Kodi en flux continu (3 s) » d'`ARCHITECTURE.md:510` qui
n'existent plus (`Kodi.qml:116` : « no probe on display », connexion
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
   mécanisme (§9.1 du design), **quatre lignes que j'avais classées « hors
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

- **~94 propriétés** dans le bloc `Settings` de `Main.qml:852` (la documentation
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
