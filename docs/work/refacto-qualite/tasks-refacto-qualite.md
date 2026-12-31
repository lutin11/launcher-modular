# Tâches — Refactorisation qualité

**Chantier** : `refacto-qualite` · **Branche** : `feature/refacto`

Règles de suivi :

- une tâche se coche quand son **critère de vérification** est atteint,
  pas quand le code est écrit ;
- le critère dit où est la preuve (journal, mesure, capture, diff relu) ;
- aucune tâche des lots 4 et 5 n'est lancée sans que le lot 2 (mesures)
  ait donné une base de référence ;
- rappel du dépôt : **la CI ne fait que compiler**. Chaque livraison
  sépare *compile* / *passe les harnais existants* / *testé sur bureau* /
  *testé sur l'appareil* ;
- **règle du mainteneur (27 décembre)** : toute évolution doit construire
  et passer sur les deux cibles maintenues, `ubuntu-touch-24.04-1.x`
  (référence) et `ubuntu-sdk-20.04`.

## 1. Cadrage et documentation

- [x] Créer la branche `feature/refacto` à partir de `develop`.
- [x] Créer le dossier de chantier avec ses 4 fichiers.
- [ ] Faire l'inventaire documentaire : pour chaque `.md` de `docs/`,
  vérifier qu'il dit la vérité sur le code d'aujourd'hui
  (`ARCHITECTURE.md`, `KNOWN_ISSUES.md`, `UX_ROADMAP.md`, `QT6.md`,
  `SETTINGS_UI.md`, `UI_VALIDATION.md`, `LIGHT_DARK_WORK.md`,
  `PACKAGING_*.md`).
  → vérif : tableau dans `design-…` avec, par fichier, *à jour* ou la
  liste des affirmations fausses, corrigées à la source.
  **Première passe faite le 27 décembre** : 6 contradictions trouvées,
  corrigées (détail au §11 du design).
- [x] Consigner la convention « carte du projet » : `AGENTS.md` +
  `docs/ARCHITECTURE.md` tiennent lieu de `PROJECT-CONTEXT.md` ; ne pas
  dupliquer. → vérif : la règle est écrite dans `docs/README.md` §5.
- [ ] Mettre `docs/README.md` en conformité (index, statut, source de
  vérité unique), y compris les nouveaux chantiers.
- [x] **Signaler et trancher une contradiction normative** : `AGENTS.md`
  (§ Build, tests and review) affirmait que le projet n'a aucun test
  automatisé, alors que `tests/run.sh`, `tools/tests/run.mjs` et
  `tools/debug/qml-compile-check.sh` existent et que `docs/README.md`
  documente le premier.
  → vérif : accord du mainteneur, puis correctif d'`AGENTS.md` (fichier
  normatif : modification proposée, jamais implicite). **Tranché le
  27 décembre** (accord explicite) : `AGENTS.md` déclare les trois
  dispositifs, la règle « toute évolution doit construire et passer sur
  les deux cibles maintenues », et les tests d'une fonction pure se font
  dans le harnais qui correspond à la langue du code touché.

## 2. Mesures de référence (avant toute optimisation)

- [ ] Écrire le protocole de mesure dans ce fichier (rédigé au §7.1 du
  design) : état de l'appareil (debug désactivé, même build, même charge),
  définition de « prêt », nombre de répétitions.
- [ ] Mesurer l'empreinte mémoire au repos : `VmRSS` du processus,
  30 s après l'affichage de la page d'accueil, 3 lancements, médiane.
  → vérif : 3 valeurs + médiane notées avec le hash du build.
- [ ] Mesurer le temps d'affichage utilisable (journal horodaté, du premier
  message du processus au premier état « page rendue »), hors premier
  lancement après installation (recompilation QML, ~100 s mesurées).
- [ ] Compter les requêtes réseau d'un scénario fixe (ouvrir l'app, visiter
  6 pages, revenir) avec le mode débogage, puis sans.
  → vérif : compte consigné ; le surcoût du mode débogage est chiffré.
- [ ] Recenser les frames lentes (`Last frame took`) d'une tournée de pages
  type. **Capture fortuite le 28 decembre** (§6.1 du design), build identifie
  `1f4a6fb` : 29 lignes en 12 minutes d'usage reel, de 34 a **116 ms**, puis le
  moniteur du scene graph s'arrete de lui-meme (`Too many warnings were given`).
  This bounds the method: a run slower than ~30 hitches prints nothing more.
  La tache reste ouverte parce que l'etat de l'ecran n'etait pas controle et
  qu'aucune tournee definie n'a ete suivie.
- [ ] Établir la même base sur le bureau (`clickable desktop`) pour ce qui
  s'y transpose, en écrivant explicitement ce qui ne s'y transpose pas
  (réseau, confinement, mémoire, rendu).

## 3. Uniformisation du chargement des données

Choix du mainteneur à trancher : option A (moteur unique), B (moteur +
couche d'accès) ou C (descente en C++) du §4 du design. **Recommandation :
A, puis B partiellement.** Les tâches 3.2 à 3.8 ne dépendent pas de ce
choix et peuvent avancer seules.

- [ ] 3.1 Retirer les rafraîchissements qui court-circuitent le moteur, un
  par un, chacun avec sa note *avant* / *après* / *ce qui reste
  volontairement hors moteur*. État des lieux fait : plus aucune source
  distante ne rafraîchit en continu depuis que Kodi ne sonde plus à
  l'affichage (`Kodi.qml:128`) ; les minuteurs « maintenant » des pages de
  guide TV ne sont pas des synchronisations (traités en 4.2).
- [x] 3.2 **Centraliser l'en-tête d'authentification Basic — fait le
  28 décembre.** Les 7 constructions inline relevées la veille (l'inventaire en
  annonçait 10) appellent désormais `HttpAuth.authLine(user, password)` de
  `qml/helpers/HttpAuth.js`, l'utilitaire **existant** (ajouté par `b2ac2f7` :
  `basicAuthHeader()`, `authLine()`), avec l'import relatif ajouté dans chaque
  fichier : `NextcloudCalendarModel.qml:194`, `NextcloudNotes.qml:68` (son
  `authHeader()` local est supprimé), `Kodi.qml:210`,
  `kodi/Settings.qml:240`, `kodi/TvGrid.qml:70`, `TvHeadend.qml:101`,
  `tvheadend/Settings.qml:104`. Les deux entrées déjà centralisées restent
  `NextcloudFolders.qml:563-564` (`basicAuthHeader`, pour le téléchargement
  binaire) et `nextcloudfolders/Settings.qml:169` (`authLine`) ; les citations
  fausses de l'inventaire (`TvHeadend.qml:94`, `NextcloudFolders.qml:382`) ont
  été corrigées la veille.
  → vérif : `grep -rn "Qt\.btoa\|Basic " qml/` ne rend plus aucune
  construction inline hors `qml/helpers/HttpAuth.js` (seuls deux commentaires
  subsistent, `NextcloudFolders.qml:399` et
  `nextcloudfolders/Settings.qml:139`) ; `node tools/tests/run.mjs` :
  99/99, dont les tests `HttpAuth` sur les deux-points, les accents, les
  paires de substitution et l'absence d'identifiants ; builds 24.04 et 20.04 ;
  `qml-compile-check.sh` sur les 6 fichiers ordinaires dans les deux images ;
  le singleton `NextcloudCalendarModel`, hors portée de la sonde
  (`QQmlComponent` refuse `pragma Singleton`), vérifié par une sonde jetable
  `qmlscene` hors écran par module `qmldir` dans les deux images, avec un
  mutant de chemin d'import qui échoue comme attendu. Non vérifié sur
  l'appareil : pour des identifiants ASCII l'en-tête produit est identique à
  l'ancien, pour des identifiants non ASCII il passe en UTF-8 (RFC 7617) au
  lieu de `Qt.btoa`, ce qu'un serveur réel reste à confirmer.
- [ ] 3.3 Centraliser la construction d'URL WebDAV et le parsing de réponse
  PROPFIND — **code et tests faits le 28 décembre, case laissée ouverte pour
  la capture réelle.** Nouveau module `qml/helpers/WebDav.js` :
  `davPath`/`davUrl` (sortis de `HttpAuth.js`, qui ne garde que
  l'authentification), `parsePropfind` (`qml/helpers/WebDav.js:130`),
  `isMultistatus` (`:109`) et `stripDavPrefix` (`:101`). Les trois
  constructions d'URL délèguent : `NextcloudFolders.qml:365`,
  `NextcloudNotes.qml:185`, `nextcloudfolders/Settings.qml:125` ; les deux
  parseurs maison (`parseWebDavEntries` et la boucle de `listRemote`) sont
  supprimés au profit de `NextcloudFolders.qml:432` et
  `NextcloudNotes.qml:276`, et les deux tests « 207 lisible » passent par
  `WebDav.isMultistatus` (`NextcloudFolders.qml:431`,
  `nextcloudfolders/Settings.qml:148`). Le parseur rend les entrées dans
  l'ordre du document, sans l'entrée du dossier demandé, `path` décodé,
  `mtime` à 0 si absent ou illisible ; la page Fichiers trie toujours dossiers
  puis noms.
  Le passage corrige au passage un défaut de l'ancien parseur de la page
  Fichiers : `split()` coupait aussi la balise fermante et la boucle partait
  de l'indice 1, donc une réponse à **un seul objet** était avalée (le test
  `single.xml` le couvre). Les hrefs XML-entités puis percent-décodés sont
  lus sans lever sur un `%` cassé, et les installations sous sous-chemin ou
  les hrefs absolus ramènent bien au chemin du compte.
  → vérif : `node tools/tests/run.mjs` rend 113/113, dont
  `tools/tests/webdav.test.mjs` (20 tests : URL, entités XML, réponse vide,
  un seul objet, noms avec espaces et accents, réponse tronquée, sous-chemin,
  préfixe de namespace omis, date invalide, `stripDavPrefix`). **Il manque le
  PROPFIND réellement capturé** exigé par le critère : les fixtures de
  `tools/tests/fixtures/webdav/` sont représentatives du format Nextcloud,
  pas une capture d'un serveur réel (leur `README.md` le dit), et l'appareil
  reste débranché. Reste donc à enregistrer une vraie réponse et à refaire le
  test dessus, puis à voir sur l'appareil la liste Fichiers et la synchro
  Notes.
- [ ] 3.4 Factoriser le triplet « FolderListModel + copie du modèle +
  debounce 200 ms » en un helper partagé — **code, sonde et builds faits le
  28 décembre, case laissée ouverte pour le contrôle sur l'appareil.**
  `qml/components/FolderSearch.qml` porte le `FolderListModel`, la copie du
  dossier courant dans le `ListModel` affiché (`initSearchModel`), l'index
  récursif et le debounce de 200 ms (`scheduleSearch`, `cancelSearch`).
  `Folders.qml:38` l'instancie en mode `lazy` : la liste reste sur le
  `FolderListModel` de navigation, et un `Loader` inactif ne crée le modèle
  d'index qu'à la première recherche non vide (le terme tapé pendant le
  balayage est gardé en `pendingSearch` et rejoué à la fin) ; `Music.qml:136`
  et `Videos.qml:36` l'instancient en mode `eager` (un seul modèle, parcours
  au chargement puis recherche sur l'index). Les pages gardent leurs
  `ListModel` (`searchResults` pour la vue, `searchModel` pour l'index), leurs
  messages vides nommés et leurs gestes (dossier, retour parent, effacement) ;
  `Qt.labs.folderlistmodel` n'est plus importé que par le composant pour ces
  trois pages.
  **Défaut trouvé par la sonde** : l'ancien `searchIndexModel` de
  `Folders.qml`, sans `folder`, chargeait le répertoire courant du processus
  et passait `Ready`, ce qui lançait `parseForder()` à la création de la page
  malgré le retrait de `startSearchIndex()` de `Component.onCompleted`
  (T36 incomplet) ; le `Loader` inactif du mode `lazy` le corrige. Preuve :
  `tools/debug/folder-search-check.sh` (fixtures créées par le script) :
  41 contrôles PASS sur l'arbre réel dans les deux images, et mutant où le
  `Loader` est actif dès le chargement **refusé** (`lazy-idle-index-empty
  FAIL` : 7 fichiers déjà indexés).
  → vérif : `node tools/tests/run.mjs` 113/113 (aucun JavaScript modifié) ;
  `folder-search-check.sh` sortie 0 sur `ubuntu-touch-24.04-1.x` et
  `ubuntu-sdk-20.04` ; builds amd64 des deux cibles sortie 0, `po/` restauré ;
  `qml-compile-check.sh` sur les 4 fichiers dans les deux images : 4
  compilent. **Reste le contrôle sur l'appareil** : recherche, miniatures et
  message vide nommé des trois pages.
- [ ] 3.5 Généraliser les trois états (chargement / vide **avec cause** /
  erreur **avec action**) aux pages qui n'ont pas les leurs : pas
  d'indicateur pendant les vignettes (`Picture`), la musique et les
  fichiers ; pas d'erreur pour un agenda système muet (`Calendar.qml`) ni
  pour une erreur audio noyée dans `DEBUG_MODE`
  (`music/MusicPlayer.qml:129`) ; un dossier absent traité comme « vide »
  (`Videos`, `docs/KNOWN_ISSUES.md` §5.13).
  **Fait le 28 décembre** : `Rss.qml:100-111`, `:174-180` et `:408-463`
  séparent désormais chargement, vide et erreur avec Reload (l'ancien
  panneau ne s'affichait jamais dès qu'un flux était configuré) ;
  `Folders.qml:41`, `:420-437`, `Music.qml:139`, `:454-472` et
  `Videos.qml:39`, `:242-259` branchent `rootAvailable` sur
  `MySettings.isDirectory()`, masquent leur état vide pendant
  `loading`/`indexing` et affichent « Folder not found: … » ; `Picture.qml`
  affiche un `ActivityIndicator` pendant `FolderListModel.Loading`. Restent :
  erreur d'agenda système, états d'erreur/action des autres pages (voir
  6.2).
- [ ] 3.6 Généraliser « configuration enregistrée → effet immédiat » aux
  pages qui ne l'ont pas (l'ont déjà : Nextcloud Fichiers, Kodi, TvHeadend,
  guide TV). → vérif : journal montrant l'application sans redémarrage,
  page par page.
- [ ] 3.7 Vérifier qu'aucune page ne garde un abonnement ou un minuteur
  après sa destruction. → vérif : journal d'une tournée complète sans
  `plus aucun abonne` pour une clé jamais souscrite, sans passe pour une
  page fermée (dépend du solde 10.1).
- [x] 3.7bis **Defaut fonctionnel corrige le 27 decembre**, trouve en relisant les
  handlers d'abonnement : sur `TvGuide.qml` et `TvHeadend.qml`, le handler du
  moteur **cloturait la course sans rien telecharger** quand aucune requete
  n'etait en vol. Consequences : le bouton « Reload » ne telechargeait rien, et
  la passe periodique enregistrait un **succes mensonger** (`done()` note
  `attempt: Date.now()`), donc le guide affiche gardait son age et la passe
  suivante attendait une periode entiere. Le handler demande desormais le
  telechargement, **adopte** une passe deja en vol (jamais un second
  telechargement d'un guide de plusieurs centaines de megaoctets), et repond
  lui-meme quand rien n'est configure (pas d'URL XMLTV, pas de serveur) au lieu
  de tenir la file jusqu'au watchdog. Les autres sites ont ete relus (`Rss.qml`,
  `NextcloudFolders.qml`, `Weather.qml`, `Event.qml`, `NextcloudCalendar.qml`) :
  ils appellent bien leur chargement. A confirmer sur l'appareil : l'age de la
  derniere passe visible apres un « Reload ».
- [x] 3.7ter **Corrigé le 28 décembre : une page dont la clé dérive de
  `pageUid` s'inscrivait sous une clé vide.** L'appareil journalisait
  `DataSync: enregistrement refuse, cle vide (uid de page manquant)` et
  TVHeadend ne gardait pas son guide. Mesure `qmlscene` : dans
  `onPageUidChanged`, le binding `syncKey` lit encore `""` alors qu'une
  fonction relisant `pageUid` rend déjà la clé. `TvHeadend.qml`,
  `TvGuide.qml` et `NextcloudFolders.qml` passent par `currentSyncKey()`
  dans `subscribe()` et `requestListing()` ; sonde `datasync-key-check.sh`
  étendue ; validation toolkit `lm-demo` (6 chaînes TVHeadend, retour après
  deux pages sans refus). Paquet arm64 installé et lancé sur l'appareil
  (pid 23881, 23:18) : le journal ne montre plus aucun refus de clé vide au
  démarrage ; le retour manuel sur TVHeadend à l'écran reste à faire.
- [ ] 3.8 **Aucune non-uniformisation sans justification écrite.** La règle
  du mainteneur (27 décembre) : dès que c'est possible, on uniformise ; si ce
  n'est pas possible, la raison est consignée avec **ce qui la lèverait**. Le
  tableau complet est au §10.1 du design. Il en resulte quatre taches
  supplementaires, qui n'existaient pas dans la version precedente (classees
  « hors moteur » sans justification) :
  - [x] 3.8.a Plier les 3 usages d'`XMLHttpRequest` brut vers
    `NetworkHelper` (`NextcloudFolders.qml` et `nextcloudfolders/Settings.qml`,
    3 sites ; un seul reste, `NextcloudFolders.qml:560`) : la troisieme voie n'a ni cache, ni
    delai borne, ni erreurs normalisees. Coût : S.
    **Fait le 27 decembre, plie a 2 sur 3.** Les deux PROPFIND (liste de
    dossiers, « Save and test ») passent desormais par
    `NetworkHelper.sendRequest`, avec les erreurs normalisees (reseau ou delai,
    401, 4xx/5xx, **et reponse 207 illegible**, ce qui manquait : un HTML
    d'erreur rendu en 207 affichait un dossier vide sans dire d'erreur). Le
    GET binaire (`downloadNextFile`) **garde son `XMLHttpRequest`, raison
    ecrite au §13.1 du design** : `sendRequest` rend le corps en `QString`
    UTF-8 et plafonne a 8 Mio, un binaire passerait corrompu ou refuse. Ce qui
    leverait l'exception : un mode binaire dans le plugin. Nouvelle
    centralisation : `qml/helpers/HttpAuth.js` (en-tete Basic et URL WebDAV,
    14 tests Node) — **un en-tete passe sans son nom de champ est jete en
    silence par le plugin**, d'ou `authLine()` et son test de non-regression.
  - [ ] 3.8.b Uniformiser le pattern LocalStorage (4 implementations :
    `rss/RssModel.qml:8`, `todo/TodoModel.qml:6`, `notes/NotesModel.qml:9`,
    `music/PlaylistManager.qml:18`) dans un helper partage (ouverture,
    creation de table, modele miroir). L'API reste synchrone : l'uniformisation
    porte sur la facon de coder, pas sur le threadage. Coût : M.
    **Analyse faite le 27 decembre, helper volontairement SURSIS** (§10.1 du
    design) : les quatre implementations ont ete comparees une a une et
    divergent sur sept points — nature de l'objet (3 `pragma Singleton`, 1
    composant instancie par `Music.qml:39`), ouverture (immediate en
    initialiseur vs differee avec gardes `if (!db)`), cardinalite du schema
    (1 table vs 2 avec cle etrangere et cle TEXT dans `PlaylistManager`),
    granularite des transactions (1 instruction vs lots de `executeSql`),
    strategie d'erreur (`try/catch` a l'init seulement, par operation, ou
    aucun), resynchronisation du modele (`insert`/`remove` chirurgical vs
    `buildModel()` complet), declencheur de la lecture (`Component.onCompleted`
    du singleton, de la page, ou du composant). Un helper qui n'aurait porte ni
    les lots ni les gardes aurait unifie trois fichiers sur quatre **en en
    disant quatre** — ce que la regle du mainteneur interdit de presenter comme
    une uniformisation. **Ce qui leverait le sursis** : (a) 5bis.4 (numero de
    schema + migration), qui impose deja un point d'entree d'ouverture ;
    (b) un cinquieme magasin local ; (c) 3.8.i ci-dessous.
    Deux corrections ponctuelles ont ete codees seance tenante, parce que
    **mesurees** (`tools/debug/localstorage-capabilities-check.sh`, §10.2) :
    la valeur d'une colonne se lit sur la ligne et non sur l'objet resultat
    (`count()` renvoyait `NaN`), et l'identifiant d'une ligne inseree est
    demande par son nom (`SELECT last_insert_rowid() AS id`) au lieu de
    `result.insertId` lu sur un SELECT — cette derniere forme fonctionne sous
    Qt mais ne repose sur aucune regle, et un 0 y serait **silencieux** (un
    UPDATE ou un DELETE sur un identifiant faux ne leve rien :
    `rowsAffected = 0`).
  - [ ] 3.8.i **Proteger les transactions en lot de `PlaylistManager`**
    (`qml/pages/music/PlaylistManager.qml:32` et `:134`). Mesure du 27 decembre
    dans les deux images : une exception levee dans le corps d'une
    `transaction()` remonte a l'appelant **sans defaire** ce que cette
    transaction a deja ecrit. `savePlaylist` supprime les pistes puis insere
    les nouvelles dans la MEME transaction, sans aucun `try/catch` dans le
    fichier : un echec en chemin laisse une playlist sans pistes et sans
    nouvelle liste. Consigne dans `docs/KNOWN_ISSUES.md` §2.18. Coût : S-M.
    **Bloque appareil** : la sonde a mesure le moteur, pas la page Musique —
    reproduire l'echec et valider la reprise se fait sur un telephone (ajouter
    une piste, couper la requete au milieu, rouvrir la page).
  - [x] 3.8.j **Réparer les trois fonctions locales** — **fait le 28 décembre**
    sur décision du mainteneur. `RssModel.update` et `TodoModel.update`
    utilisent `data.id` (le nom `rss`/`todo` n'existait pas), refusent une
    adresse sans hôte / un nom vide / un index hors modèle et vérifient
    `rowsAffected` avant de mettre à jour le modèle miroir ; ils rendent un
    booléen. `RssModel.populateModel` est désormais le corps de
    `buildModel()` (plus de copie sans appelant). Côté gestes :
    `rss/Settings.qml` gagne une icône d'édition et une `CardDialog`
    (validation de format + vérification `NetworkHelper` via une action
    en attente), `Todo.qml` une action de glissement « Edit » et une
    `CardDialog` de renommage. Tests : `tools/debug/rss-model-guard-check.sh`
    étendu (update refusé/valide/index invalide, `populateModel`,
    `buildModel` après update) et nouveau `tools/debug/todo-model-check.sh`
    (update vide/valide/index invalide + persistance), verts sur 24.04 et
    20.04 ; `qml-compile-check.sh` 89 fichiers / 0 erreur ; builds amd64 des
    deux cibles. Geste validé sur le desktop toolkit `lm-demo` (crayon Flux
    → fiche Édition → Save ; glissement Tâches → Edit → fiche → Save, sans
    erreur au journal) ; reste l'appareil.
  - [ ] 3.8.c Piloter l'inventaire applicatif par le moteur et en persister
    une copie (`Home.qml:938-953` et `:340-367`, scan C++
    `apphandler.cpp:82-85`), comme l'agenda et les dossiers. Bénéfice :
    accueil utilisable sans balayage a chaque creation de page. Coût : M.
    **Cartographie faite le 27 decembre (lecture seule, lignes verifiees) ;
    bloquee sur quatre decisions et deux mesures, pas sur la comprehension.** Les
    decisions sont ecrites avec leur recommandation au §13.4 du design :
    destination de la copie (D1 la veut hors du profil, les deux modeles cites y
    derogent), contenu et borne de la copie, ce qui declenche le rafraichissement
    d'une source **locale** (recommandation : exception d'uniformisation ecrite —
    la periode globale ne doit pas balayer le disque), et la cle, avec la question
    deja signalee de l'uid vide, **soldee le 28 decembre** (`DataSync.qml:53-63`
    rendent une chaine vide sans uid, voir 10.3). Les deux mesures sont
    appareil : nombre de `.desktop` vus sur l'appareil de reference, et `VmRSS` du
    lot 2 (§7.1). Sans elles, ni le benefice ni la borne ne sont chiffres.
    Ce que la cartographie a etabli sans decision attendre est au meme §13.4
    (un seul balayage a la construction, aucun cache cote C++, cinq emissions a la
    creation de la grille, rien au changement de page, aucun role du cache u1db).
    Un defaut adjacent signale au passage : `AppHandler` declare `hideFav()` sans
    la definir — symbole non defini dans le module livre,
    `docs/KNOWN_ISSUES.md` §4.15.
    **Decide le 28 decembre (D11) et mesure le meme jour** : copie **hors du
    profil**, rafraichissement **evenementiel** (la periode globale ne balaye pas
    le disque — exception ecrite au §13.4), regle d'uid vide rendue
    mecaniquement vraie, copie aux champs d'affichage. **La question 4 est codee le
    28 decembre** (garde d'uid vide dans le moteur et aux trois boutons
    Rechargement, defaut trouve par la sonde : voir 10.3). La mesure appareil donne
    79 `.desktop` (40 systeme + 39 utilisateur, **aucun doublon**), 214 336
    octets, 0 conteneur Libertine : le balayage est un parsing d'environ 210 kB,
    pas un aller-retour reseau. **La duree reelle du balayage manque** (elle
    demande de relancer l'application avec le journal, action sur l'appareil) ;
    sans elle le cout « M » de la tache n'est pas confronte a son gain, et le §13.4
    le dit au lieu de le supposer favorable. Un bruit de l'inventaire note au
    passage : le journal de l'appareil rend `No path for: "X support"
    "xwayland.qtmir.desktop"` (`plugins/AppHandler/apphandler.cpp:153`) — une
    entree sans `Exec` passe par la boucle.
  - [ ] 3.8.d Aligner la **politique d'echeance** du cache XMLTV sur celle du
    moteur (`xmltvhelper.cpp`, cache fichier propre), sans remonter les corps
    de guides geants dans le cache HTTP u1db (double stockage). Coût : M.
    **Empreinte mesuree le 28 decembre** sur l'appareil : `xmltv` 9,6 Mio en
    3 fichiers (7 902 361 + 1 043 550 + 1 027 908 octets), `xmltv-icons` 2,5 Mio —
    soit le **premier poste disque** de l'application (devant `qmlcache` 3,4 Mio).
    Le calcul fait sur l'absence de purge reste donc entier, avec un chiffre a la
    place d'une crainte.
    **Analyse faite le 27 decembre, code non ecrit — bloque appareil, pas
    conception** (§14 du design). Ce que l'etablissement en code a donne :
    - **rien ne supprime jamais rien.** L'interface publique
      (`plugins/XmltvHelper/xmltvhelper.h`) n'expose aucune epuration ; changer
      l'URL du guide dans les reglages laisse l'ancien fichier. Premier poste :
      un fichier de plusieurs centaines de Mo par URL abandonnee, pour toujours
      (l'en-tete du plugin dit « hundreds of megabytes » pour un flux national) ;
    - trois familles s'accumulent : le guide (`xmltv/<sha1(url)>.xml`), les
      copies filtrees par fenetre (`xmltv/<sha1(url|debut|fin)>.xml`, clee par
      pas d'heure reel de la page — `resetWindow()` arrete a l'heure, donc
      ≈ `24 / heures-par-fenetre` par jour, la aussi sans purge), les icones
      (`xmltv-icons/`) ;
    - **le double stockage u1db n'existe pas** : le guide ne passe pas par
      `CachedHttpRequest`, la crainte de l'enonce est donc deja ecartee ;
    - la forme retenue : `pruneCaches(keepSourceUrls, maxAgeSeconds)` +
      **sous-repertoire par URL** (`xmltv/<sha1(url)>/guide.xml` et
      `…/fenetre-<debut>-<fin>.xml`), parce qu'avec les noms actuels on ne sait
      pas a quelle URL appartient une copie filtree — epurger en gardant l'URL
      active supprimerait ses propres fenetres ; + `rename()` de migration.
    Ce qui bloque : la migration d'un cache de plusieurs centaines de Mo ne se
    valide pas sans un vrai cache sur un vrai appareil. Ajoute au passage
    appareil du lot 2 : `du -sh` du repertoire de cache (il donnera l'urgence).
    Tests : harnais QtTest existant (`tests/run.sh`), a etendre, pas d'autre.
  - [x] 3.8.h **D9 — tranche par le mainteneur le 27 decembre : le guide a un age
    a lui, vingt-quatre heures**, un rechargement manuel forçant toujours
    le téléchargement. **Appliqué** par `guideMaxAgeSeconds` de
    `qml/pages/TvGuide.qml` (raison ecrite au point d'appel, ligne XMLTV du §10.1
    du design, §14 pour le detail). Le texte ci-dessous reste la question telle
    qu'elle a ete posee. Depuis `548a286`, l'age maximum du guide suivait la
    periode globale (une heure par defaut) :
    jusqu'a 24 telechargements **complets** par jour pour une page restee a
    l'ecran ou voisine (le pager garde les pages adjacentes vivantes), chacun
    ecrivant le guide **decompresse** — plusieurs centaines de Mo, donc plusieurs
    Gio ecrits sur le flash par jour pour une seule page. Les grilles sont
    publiees a l'avance. Le bouton « Reload » force deja, lui, un telechargement.
    **Recommendation** : plancher a six heures (`max(periodMs, 6 h)`), raison
    ecrite au point d'appel et ligne au §10.1 — la periode garde la main sur la
    *commande* (quand reveiller la page), le plancher porte sur la *taille du
    corps*. Ne rien faire est possible si le cout est connu de celui qui regle
    sur 15 minutes. **Recommandation restee sans suite telle quelle** : la valeur
    retenue est 24 h, et elle ne depend plus de la periode.
  - [x] 3.8.e Verifier si `U1db` s'importe dans un `WorkerScript` : c'est la
    seule contrainte technique qui empeche d'uniformiser le **transport** du
    cache des flux. Si oui, tâche de pliage ; si non, la raison est écrite et
    le reste du cache (fenetre, instance) reste aligne. Coût : S pour la
    verification.
    **Repondu le 27 decembre, par la mesure et non par souvenir** : **non**.
    Sonde garde dans le depot, `sh tools/debug/worker-capabilities-check.sh`
    (les deux images, meme resultat) : dans un worker, `Qt` existe mais
    `Qt.createComponent` est `undefined` — donc **aucun module QML n'est
    atteignable d'un worker**, U1db compris. Temoin fait sur le fil principal
    avec le MEME fichier : status Ready et objet cree, ce qui etablit que
    c'est le contexte et non le module. Deux decouvertes de la meme sonde,
    toutes deux utiles :
    - le **transport est deja** dans un `WorkerScript`
      (`qml/helpers/CachedHttpRequest.js`), et une requete y va **jusqu'au
      bout** sur les deux cibles (pret a 4, statut 200, corps recu, gestionnaire
      execute) : `XMLHttpRequest` est disponible dans un worker ;
    - donc ce qui reste sur le fil graphique est la **lecture du store suivie
      du parse**, et elle **ne peut pas en sortir** : le contenu n'existe que la
      ou U1db est joignable. Le plafond de 4 Mio est desormais, plus
      explicitement, la seule protection de ce chemin.
    Consequence appliquee seance tenante (rien de deplace, decision prise avant
    le corps) : voir 3.8.f.
  - [x] 3.8.f **Ne plus analyser une copie qui ne sera pas servie**
    (`qml/helpers/CachedHttpRequest.qml`, `retrieveFromCache`). Le code
    faisait `JSON.parse` du corps **puis** decidait de le servir : sur la passe
    periodique du moteur avec une copie perimee et l'appareil en ligne — le cas
    normal d'un flux deja telecharge — des centaines de millisecondes etaient
    payees sur le fil graphique pour une reponse qui n'allait nulle part. La
    decision vit dans `qml/helpers/CachePolicy.js` (`serveDecision`, trois
    etats `fresh` / `stale` / `none`) et le parse n'a lieu que dans les deux
    branches qui rendent quelque chose. Effet de bord heureux et consigne : un
    document stocke illisible ne casse plus une demande qui allait de toute
    facon au reseau.
    → verifie : `node tools/tests/run.mjs` **69/69** (dont 8 nouveaux sur
    `serveDecision`, dont « une copie refusee en ligne ne se parse pas ») ;
    comparateur jetable ancienne boucle / nouvelle boucle sur 192 scenes
    (8 ages x 4 fenetres x en ligne-hors ligne x 1 a 3 documents) : **0 ecart
    sur la decision rendue**, et 255 parse payes ramenes a 129 ; builds des deux
    cibles exit 0, sonde QML 87 fichiers / 0 erreur sur les deux images, QtTest
    2/2 par cible.
    **Non verifie, appareil seul** : le gain ressenti (le parse d'un vrai flux
    sur un vrai telephone), et le comportement u1db reel derriere la boucle.
    Le comparateur lui-meme a d'abord annonce 129 ecarts : il n'avait pas charge
    les constantes `SERVE_*` et comparait a `undefined`. Un dispositif qui
    annonce un resultat faux est un defaut comme un autre - d'ou la garde ajoutee
    dans le comparateur (les trois constantes doivent exister).
  - [ ] 3.8.g **Decider (sur la base appareil) si le parse du chemin RESEAU
    passe dans le `WorkerScript` existant.** **Un premier releve appareil existe
    le 28 decembre** (§7.3 du design) : VmRSS de 238 a 389 Mio, mediane ~312 Mio
    sur 5,3 Gio, non monotone, `RssAnon` seul mouvant (138 a 242 Mio) — donc pas
    une fuite dans cette fenetre, mais une empreinte qui monte et redescend, avec
    le guide TV (fichier de 7,9 Mio) et l'apercoit d'horloge comme candidats non
    etablis. La base du §7.1 (3 relances, 30 s apres le rendu, repos) reste a
    faire : elle demande une action sur l'appareil. Cette decision-ci reste
    suspendue a cette base. Ce que la mesure du 27 decembre a
    etabli, sur bureau (conteneur, donc chiffres indicatifs mais meme machine
    pour les deux routes, corpus de 4 000 entrees / 1,46 Mio) : parse 20 ms,
    clonage de l'objet vers le fil principal **moins de 1 ms**, clonage de la
    chaine 5 ms, parse sur le fil principal 17-19 ms. Le deplacement est donc
    techniquement possible et son cout de passage est negligeable. **Ce qui
    l'arrete** : il faudrait passer l'objet **et** la chaine (le store ne prend
    que du texte), et vivre un instant avec **deux** copies du graphe — sur un
    projet ou l'empreinte memoire est le premier axe, la decision se prend avec
    la base `VmRSS` du lot 2, pas avec un rapport de gains. Coût : S (le worker
    existe). Ne rien faire est une option assumee.
  - Exceptions **maintenues, avec raison** (a ne pas « uniformiser » par
    principe) : Notes en montante (consentement : une synchro automatique
    enverrait des donnees non demandees), Kodi (un etat de media diffuse ne se
    met pas en cache, il se lit a l'interaction ; le transport est plie en
    3.2), `ContactHelper` (appel C++ synchrone : le passer derriere une periode
    gelerait le thread GUI a chaque echeance ; levable par une methode
    asynchrone dans le plugin), et les modeles QML locaux
    (`FolderListModel`, `OrganizerModel`, `ContactModel`, `HistoryThreadModel`,
    `AlarmModel`) qui ne sont pas des synchronisations mais dont **le code
    d'affichage est uniformise** (3.4, 3.5).

- [x] 3.9 **Refuser d'envoyer une ligne de flux sans URI utilisable** — **codé
  le 27 décembre**. Ouvert puis réduit le même jour : les lignes
  `Feed URL: unknown URL` qu'il visait venaient d'un autre défaut, le handler qui
  lisait `data` (10.3, `docs/KNOWN_ISSUES.md` §2.21, corrigé indépendamment).
  L'énoncé qui reste tenait sur le code : `RssModel.save()` insérait sans garde
  et la table ne contraint pas `rss_uri` (`qml/pages/rss/RssModel.qml:18`,
  `rss_uri TEXT`), donc une ligne vide est possible.
  - **À l'entrée** : `save()` refuse une adresse qui ne nomme aucun hôte,
    n'insère rien et rend `false` (`qml/pages/rss/RssModel.qml:74`) ;
    `qml/pages/rss/Settings.qml:237` lit ce rendu et affiche
    « That address could not be saved » au lieu de laisser l'utilisateur sans
    réponse. Depuis le 28 décembre, `update()` (réparé, tâche 3.8.j) applique
    le même garde d'hôte et rend aussi un booléen lu par la fiche d'édition.
  - **À la boucle** : `qml/pages/Rss.qml:265-299` juge chaque ligne **avant** de
    toucher à l'écran, n'envoie que les adresses envoyables, et ne compte dans
    `pendingFeeds` que les requêtes parties — une ligne sautée ne retient donc
    plus le lot jusqu'au watchdog. Les lignes sautées sont comptées à
    `failedFeeds`, donc rendues par le message qui existe déjà
    (« %1 feed(s) could not be loaded ») : pas de nouvelle chaîne à traduire.
    Si aucune ligne n'est envoyable, la page ne vide pas sa liste d'articles et
    rend `false`, ce qui ferme le lot en échec (`fetchFeeds`, `:321-324`).
  - **Le prédicat** est une fonction pure de plus dans le garde qui existe déjà,
    `UrlGuard.hasHttpHost` (`qml/helpers/UrlGuard.js`), avec `hostOf` extrait
    pour que la règle du réseau local et celle-ci lisent l'autorité au même
    endroit — deux jugements séparés finissent par diverger. `isHttpUrl` seul ne
    suffisait pas : il juge le schéma, donc `https://` passe et ne répond jamais.
  - **Vérifié** : `node tools/tests/urlguard.test.mjs` (15 cas, dont `hostOf` et
    `hasHttpHost`), montré en échec avant l'implémentation ; dispositif nouveau
    `tools/debug/rss-model-guard-check.sh`, qui charge le singleton `RssModel` et
    vérifie les quatre refus, l'absence d'écriture en base et l'insertion d'une
    adresse valide — vert dans les deux images (Qt 5.12.8 et 5.15.13), et montré
    capable de tomber sur deux copies (import absent, garde neutralisée) ;
    `qml-compile-check.sh` sur les trois fichiers touchés dans les deux images.
  - **Reste à voir sur un profil réel** (desktop puis appareil) : une ligne vide
    ajoutée à dessein dans la liste des flux — la page doit l'ignorer, afficher
    « 1 feed(s) could not be loaded » et continuer à charger les autres flux.
    C'est l'observation qui manque, la sonde ne couvrant pas la boucle d'envoi.

## 4. Fluidité

- [ ] 4.1 Exécuter le lot 2 avant toute tâche de ce lot.
- [x] 4.2 Caler les minuteurs « maintenant » des pages de guide TV sur la
  visibilité de leur page (`TvGuide.qml:816-828`, `TvHeadend.qml:568-580`), sur le
  modèle de `qml/widgets/Clock.qml:49-50`. **Le code est en place depuis
  `1077833`** : les deux minuteurs portent `running: <page>.visible` avec
  `triggeredOnStart: true` (les numéros cités le 27 décembre ne désignaient pas
  ces minuteurs, citation fausse dans la base, corrigée le 28 décembre).
  **Étendu le 28 décembre** : le minuteur de `qml/pages/Clock.qml` est lié à
  `clock.visible` et celui de `qml/pages/clock/Settings.qml` à
  `clockSettingsPicture.visible`. **Preuve par journal faite le 29 décembre**,
  après accord du mainteneur pour instrumenter : une ligne `DEBUG_MODE` sur
  `onRunningChanged` des quatre minuteurs, construite sur les deux cibles
  (arm64 et amd64 sous 24.04, amd64 sous 20.04, rc=0), `qml-compile-check.sh`
  vert dans les deux images (90 fichiers / 0 erreur), `connections-syntax-check.sh`
  vert (la forme `function onRunningChanged()` ne se connecte à rien sous Qt 5.12),
  `node tools/tests/run.mjs` 153/153. Sur l'appareil (`72acb974`) :
  `demarre` à l'arrivée sur la page, `arrete` à 15:14:00 quand la page horloge est
  quittée, `TvHeadend: minuteur maintenant demarre` à 15:14:05 à l'arrivée sur
  TVHeadend. **La page Guide TV n'a pas été atteinte pendant la session** : son
  minuteur n'a pas sa preuve par journal sur l'appareil, seulement le code commun
  avec TVHeadend. Journal détaillé, avec le paquet nettoyé et trois faits
  d'outillage (gestes injectés et second lancement), dans
  `avancement-refacto-qualite.md` du 29 décembre.
- [ ] 4.3 Lightbox de la galerie : `asynchronous: true` et `sourceSize`
  multiplié par `Screen.devicePixelRatio` (`Picture.qml:46-57`, motif déjà
  utilisé `Home.qml:708`, `Weather.qml:87`). → vérif : netteté et attente
  perçue comparées sur l'appareil.
- [ ] 4.4 Parsing CalDAV hors du thread GUI dans un `WorkerScript`
  (`CalDav.js`, gabarit `CachedHttpRequest.qml:46`) **ou** borné par pages.
  → vérif : la page agenda reste manœuvrable pendant une synchro sur le
  compte réel du mainteneur ; les 28 tests Node restent verts.
- [ ] 4.5 Borner les rendus synchrones identifiés : vue année du calendrier
  (504 cellules × scan d'événements, `NextcloudCalendar.qml:1148`), vue mois
  (`:806-816`), relecture de configuration à chaque visibilité
  (`:133-231`), tri des flux avec `JSON.parse`/`stringify` par élément
  (`components/FeedsModel.qml`, **supprimé le 27 décembre**, décision D10).
  → vérif : mesure avant/après sur un même scénario (même compte, même mois).
- [ ] 4.6 Regler la page de reglages de l'horloge : un `Column` ancre
  (`anchors.fill: parent`) dans un `Flickable`, avec des enfants ancores sur leurs
  freres — Qt refuse et le repete 292 fois en 35 secondes sur l'appareil ; et son
  minuteur d'apercoit tourne sans condition de visibilite. Voir
  `docs/KNOWN_ISSUES.md` §2.23 (relevé du jour).
  **Code corrigé le 28 décembre** : `Column` large de `flickable.width`, enfants
  empilés par le `Column` (plus d'ancres verticales), minuteur lié à
  `clockSettingsPicture.visible`, largeur de `clockFormat` corrigée et condition
  `LightItalic` réparée. Capturé sur le toolkit `lm-demo` (page Horloge, réglages
  ouverts) : aucune ligne `Column will not function` / `Cannot specify ...` dans
  le journal, tous les contrôles visibles à l'écran. **Reste la validation
  appareil** (petit écran/rotation/lecture du bas) avant de cocher.
  Couts : 1 fichier, classe A.
- [ ] 4.6 Alléger les délégués et borner les listes non virtualisées :
  grille d'accueil (`Home.qml:861-919`), grilles EPG par `Repeater`
  (`TvHeadend.qml:648` pour les chaînes, `TvHeadend.qml:693` pour l'en-tête
  d'heures et `TvHeadend.qml:706` pour les lignes, chacune portant son `Repeater`
  de programmes à `TvHeadend.qml:714`, le tout dans le `Flickable` ouvert à
  `TvHeadend.qml:630`, et `kodi/TvGrid.qml` ; la plage citée le 27 décembre
  commençait sur un `EmptyStateMessage` et les deux derniers numéros du 28
  décembre désignaient `contentHeight` et une hauteur, citations fausses dans la
  base, corrigées le 29 décembre avec le nom de fichier à chaque numéro).
  **Contrainte absolue** :
  aucun changement des invariants du pager, jamais de
  `Loader { asynchronous: true }` (deadlock mesuré sur le N10).
- [ ] 4.7 Contrôler à chaque livraison l'absence de régression de
  glissement sur l'appareil (tournée de pages, aller-retour, enroulement).
  **Un équivalent desktop existe depuis le 29 décembre** (hors dépôt, dans
  l'outillage du toolkit : `bandmatrix_clean.py`, `pager_alive.py`,
  `fs_check.py`, `chaining_check.py`, `offchain_check.py`) : identité de page
  lue sur les pixels de l'en-tête partagé, glissements de ~260 px avec dérive
  verticale, mesure de l'enchaînement musical par la barre bleue du curseur,
  y compris **hors de la page** (sortie 28 s puis retour : la position doit être
  redescendue et repartie de l'avant). À discuter : en faire une sonde
  `tools/debug/` officielle (elle dépend du toolkit externe).
- [x] 4.8 **Ne plus copier une piste sur le thread GUI** : `loadTrack()` passe
  par `copyToCache()` (`qml/pages/music/MusicPlayer.qml`,
  `Terminalaccess.copyFile` → `QFile::copy`) et copie le fichier entier avant
  de poser `audioPlayer.source`, donc à chaque changement de piste. Mesuré le
  29 décembre sur le toolkit avec un fichier de 184 Mo : interface sans
  réponse 3-4 s après l'appui sur Lecture, glissement parti 400 ms après
  l'appui reçu 2,2 s plus tard (il arrive bien à destination). Voir
  `docs/KNOWN_ISSUES.md` §2.31.
  **Essai du 29 décembre, réfuté sur appareil** : une première version
  supprimait la copie et posait directement une URL `file://` encodée par
  segment. Sur le toolkit elle passait tout (16 échantillons, deux
  redémarrages aux échantillons 6 et 12 dans les deux images, accents,
  fichier de 192 Mo glissé à +0,4 s), mais **sur l'appareil MediaHub la
  refuse** : `mpris.Player.Error.InsufficientAppArmorPermissions` (« Client is
  not allowed to access: file:///home/phablet/Music/… »), puis `Audio error`
  et aucune lecture. La copie dans `~/.cache/launchermodular.lut11/` est donc
  la condition d'accès de MediaHub/AppArmor ; le code de `loadTrack()` a été
  rétabli sur `copyToCache()` (`qml/pages/music/MusicPlayer.qml:331-352`),
  `cleanupCache()` reste au démarrage (`:461-463`). Sur appareil, le build
  restauré joue de nouveau depuis le cache (`Alone.mp3` 0:09 / 2:38 puis
  `Lily.mp3`), le bouton suivant et la fin de piste enchaînent sans rester à
  0:00, sans erreur AppArmor.
  **Lien dur ajouté le 29 décembre** : `copyToCache()` essaie d'abord
  `Terminalaccess.linkFile()` (`::link`) sous
  `~/.cache/launchermodular.lut11/`, puis retombe sur `copyFile` seulement
  si le lien échoue (systèmes de fichiers différents). Aucun octet n'est donc
  copié sur le fil graphique pour une musique et un cache sur `/home`.
  Vérifié sur les deux toolkits : le fichier du cache partage l'inode source
  et a `nlink=2` pendant la lecture ; l'arrêt supprime le lien (`nlink=1`,
  source intacte), l'enchaînement et la lecture restent verts, sans
  `Audio error` ni boucle de liaison. Nouvelle suite QtTest
  `tests/terminalaccess/` verte sur Qt 5.15.13 et Qt 5.12.8.
  **Validation appareil faite le 29 décembre** après reconnexion `adb`
  (`72acb974`, build arm64 avec lien dur, pid 29394) : `Alone.mp3` lu depuis
  `0_Alone.mp3` partage l'inode source (`5572569`) avec `nlink=2` ;
  `Lily.mp3` suivant (`1_Lily.mp3`), `Alone.mp3` précédent (`2_Alone.mp3`)
  et l'enchaînement automatique vers `3_Lily.mp3` conservent le même inode
  et `nlink=2` ; le bouton stop supprime le lien et ramène les sources à
  `nlink=1` ; aucune ligne `InsufficientAppArmorPermissions`, `Audio error`,
  `Failed to open` ou `Binding loop` dans le journal. Le repli copie
  subsiste uniquement pour un dossier musique situé sur un autre système de
  fichiers que le cache (non mesuré ici). Le différé `EndOfMedia` reste en
  place.

## 5. Emprise mémoire

- [x] 5.1 Exécuter le protocole §7.1 du design (médiane de 3 `VmRSS` au
  repos) et consigner la base avec le hash du build. **Préalable du lot.**
  **Base établie le 29 décembre** sur l'appareil `72acb974` (build `d829f7f`,
  paquet arm64 md5 `c64c1e3d82c05bd1e88e27d3ffbc22af`, binaire installé md5
  `caf467f74a149da739616ae34b0506a0`), profil fixe 13 pages, portrait,
  `debugLoggingEnabled = false` (valeur temporaire, restaurée à `true` après
  mesure), 3 lancements Lomiri normaux, lecture 30 s après une attente de
  démarrage de 8 s : `VmRSS` = 206 368 / 206 824 / 207 332 kB, **médiane
  206 824 kB (~202 Mio)** ; `RssAnon` = 69 604 / 71 708 / 70 860 kB
  (médiane 70 860) ; `RssFile` = 136 628 / 134 980 / 136 336 kB (médiane
  136 336) ; `VmHWM` = 206 480 / 206 936 / 207 420 kB ; 25 threads. Détail au
  §7.4 du design. **Les deux points secondaires sont mesurés le 29 décembre
  après-midi**, sur le même appareil et le même profil, build `34038ef`, avec
  `debugLoggingEnabled = true` (les chiffres sont donc **majorés** par rapport à
  la base ci-dessus, prise journal coupé) :
  - **repos de 10 min** : `VmRSS` à 334 608 kB pendant les dix minutes, à
    4 kB près (un seul échantillon à 334 612), `VmSwap` à 0 — aucune dérive
    pendant que personne ne touche à rien. CPU : 966 ticks sur 601 s, soit
    422 ticks la première minute (travail résiduel de la tournée) puis
    **60 ticks par minute**, environ **1 % d'un cœur** ;
  - **tour des pages** : 206 824 kB au démarrage à froid, 334 608 kB après avoir
    découvert les 13 pages une première fois. Puis, par tour complet de
    13 pages : **+19 084 / +3 128 / +3 168 / +2 328 / +2 304 / +2 072 /
    +1 872 kB** — la croissance décroît mais ne s'annule pas ; fin de série à
    368 564 kB (~360 MiB, 6,4 % des 5,6 Gio de l'appareil) ;
  - **ce qui sépare un cache d'une fuite, mesuré** : 12 aller-retours entre
    **deux pages seules** font **+40 kB**, `RssAnon` inchangé au kilo près.
    Créer et détruire une page ne retient donc rien : ce qui monte pendant un
    tour de 13 pages est du **contenu gardé**, pas un cycle de vie qui fuit.
    **Conséquence pour 5.2** : la piste utile n'est pas « détruire les pages »
    mais « borner ce que chaque page garde », et le premier candidat visible au
    journal est la Guide TV (849 entrées EPG et 584 programmes reconstruits à
    chaque visite).
- [ ] 5.2 Réduire ce que la base désigne, dans l'ordre des 5 pistes du
  §7.2 (index Fichiers, CalDAV hors GUI, instantanés JSON bornés,
  vignettes, cache u1db d'abord mesuré).
  **Pistes complémentaires consignées le 29 décembre, non prioritaires** :
  cibler les gros consommateurs plutôt que paginer à l'aveugle —
  - vignettes de la galerie : `cacheBuffer`, résolution de décodage et
    relâchement des images hors écran ;
  - modèle XMLTV parsé et coût des pages voisines ;
  - composants QML compilés conservés dans `pageComponents` : envisager
    une libération LRU des composants des pages lointaines, avec mesure du
    coût de rechargement ;
  - `keepAlive` de Musique : le rendre conditionnel à la lecture active
    serait une piste, à condition de mesurer le gain réel et de préserver
    la playlist et l'état de sélection.
- [ ] 5.3 Borer les instantanés JSON des réglages
  (`nextcloudCalendarCacheJson`, `nextcloudFoldersCacheJson`,
  `pageConfigsJson`) : plafond d'entrées, ou déplacement vers
  `~/.cache/launchermodular.lut11/` (chemin déjà utilisé et inscriptible,
  `MusicPlayer.qml:42`).
  → vérif : taille du fichier de profil mesurée avant/après ; affichage
  hors réseau inchangé (l'instantané reste la source d'affichage).
- [ ] 5.4 Vérifier que les copies locales (cache HTTP, instantanés) restent
  bornées et nettoyées. → vérif : nombre de documents du store u1db et
  taille des fichiers de données après une session type, avant/après.
- [ ] 5.5 Mesurer le coût réel du clonage de pages par le pager (deux
  instances coexistent pendant l'enroulement) : ce qui est dupliqué, ce qui
  pourrait être partagé. **Ne pas toucher `keepAlive` sans preuve** :
  l'`Audio` de la musique meurt sans lui (`Main.qml:1827`).

## 5 bis. Persistance (paramètres, données, secrets)

Étude au §8 du design (constats chiffrés, trois architectures cibles,
recommandation **B : trois aires** — configuration / données / code). Aucun
déménagement de donnée n'est engagé avant la tâche 5bis.2.

- [x] 5bis.1 **Cartographier les écritures** — **fait le 27 décembre, à
  l'exception de la taille observée sur l'appareil** (aucun appareil connecté) :
  table des propriétés au **§8.5 du design** (85 au relevé, 84 depuis que le tri
  est supprimé le même jour — 5bis.10), avec pour chacune les sites
  d'écriture, le déclencheur, la classe de fréquence, la taille que la structure
  permet et l'aire. Chiffres mesurés par deux extractions indépendantes :
  **131 écritures**, 73 propriétés écrites, 12 jamais écrites. Le comptage de
  départ est repris : **87 propriétés** (bloc `qml/Main.qml:853-1022` au 30 décembre au soir, après `todayShowAlarms` ; 85 au comptage initial, 84 après la suppression du tri des favoris, 83 depuis que `todayShowFavorites` est sorti avec sa section le 29 décembre au soir, 87 depuis les quatre réglages météo du 30, 86 après `todayAgendaDays`, 87 depuis la section alarmes), et
  non « ~94 » — les 134 lignes `property` de `Main.qml` incluent celles hors
  bloc. Top écritures : `home/Settings.qml` 30, `Main.qml` 24,
  `clock/Settings.qml` 16. Deux pièges relevés au passage : un motif
  `=[^=]` **rate 11 écritures sur 131** (le `=` finit la ligne) ; et le champ du
  tri RSS n'existe pas (5bis.10).
- [x] 5bis.2 **Mesurer sur l'appareil** la taille du fichier de profil, des 4
  blobs et du store u1db — **mesuré le 28 decembre**, telephone branche, build
  identifie par md5 (`1f4a6fb`). Chiffres au §8.1 du design : profil de
  35 559 octets dont **une ligne de 14 930** (`nextcloudCalendarCacheJson`, 42 %
  du fichier), store u1db de 118 784 octets pour **2 documents** et 49 902 octets
  de corps, LocalStorage 44 kB (flux 2 lignes dont **0 vide**, taches 1, notes 1,
  playlists 0), cache 16 Mio dont **xmltv 9,6 Mio en 3 fichiers**. Ce que le
  chiffre tranche : l'argument de 5bis.3 n'est **pas** la taille mais
  l'amplification d'ecriture (chaque reglage reecrit les 35 kB, dont 42 % de
  cache qui change a chaque passe de l'agenda) ; et le cache u1db, petit sur ce
  profil, ne se justifie pas comme cible de reduction aujourd'hui. Ce qu'il ne
  tranche **pas** : une borne d'instantane — 14,9 kB pour un compte ne dit rien
  de la croissance, donc aucune limite d'entrees ne sera inventee sur cet
  echantillon.
- [x] 5bis.3 **Sortir les caches du fichier de profil** :
  `nextcloudCalendarCacheJson` et `nextcloudFoldersCacheJson` vont dans
  `~/.cache/launchermodular.lut11/` (chemin déjà utilisé et inscriptible,
  `MusicPlayer.qml:42`), avec date de péremption et seuil d'entrées ; à terme
  la même question se pose pour `cached-requests-db` (déjà hors du profil, mais
  sans borne). → vérif : journal prouvant l'affichage hors réseau depuis le
  nouveau support, profil qui ne grossit plus après une passe de synchro.
  **Fait le 29 décembre, avec un écart de support assumé** (analyse au §8.6 du
  design) : le fichier n'est **pas** atteignable en lecture depuis le QML
  embarqué (`Terminalaccess` écrit sans lire ; `worker-capabilities-check.sh` :
  aucun module QML depuis un worker), donc la copie est allée dans une base
  `QtQuick.LocalStorage` du même aire des données —
  `qml/helpers/SnapshotStore.qml`, `launchermodular-snapshots`, une ligne par
  instantané, exposée par `launchermodular.snapshotStore`. Péremption de
  **sept jours vérifiée à la lecture** (la copie périmée est effacée par la
  lecture qui la trouve : pas de minuteur de plus) ; plafond **réutilisé** du
  cache HTTP (`CachePolicy.MAX_STORED_BODY_BYTES`), refus **sans effacer** la
  copie précédente ; borne d'entrées des dossiers conservée (400). Reprise du
  profil d'une version antérieure au premier appel, **avec la date qu'il porte**,
  puis la propriété du profil est remise à `''` (elle reste déclarée : règle 1
  d'AGENTS.md).
  Vérifications : sonde `tools/debug/snapshot-store-check.sh` **verte dans les
  deux images** (16 assertions : rendu d'une copie fraîche, péremption à huit
  jours, plafond accepté/refusé, copie précédente conservée, reprise du profil
  datée, suppression comptée) et **montrée capable d'échouer** sur deux mutants
  (plafond neutralisé : le refus manque ; péremption neutralisée : deux attentes
  échouent) ; builds amd64 **24.04 et 20.04** et arm64 24.04 `rc=0` ;
  `qml-compile-check.sh` 91 fichiers/0 erreur dans les deux images,
  `helpers/SnapshotStore.qml` compilé ; `tools/tests/run.mjs` 145/145 ;
  `connections-syntax-check.sh` 0 handler inline. Affichage hors réseau et
  profil qui redescend **vérifiés dans le conteneur de démonstration 24.04**
  (faux backends arrêtés, page Calendrier affichant son mois,
  `nextcloudCalendarCacheJson=` vide dans le fichier de profil).
  **Puis validé sur l'appareil le 29 décembre** (build `34038ef`, 24.04, sur le
  vrai fixture : 14 930 octets de copie dans le profil de l'utilisateur) : à
  l'ouverture des deux pages Nextcloud le journal imprime
  `SnapshotStore: nextcloud-calendar repris du fichier de profil`, puis la même
  ligne pour `nextcloud-folders` ; la base LocalStorage est créée avec deux
  lignes, `nextcloud-calendar` 13 534 o et `nextcloud-folders` 1 697 o ;
  **l'horodatage repris est celui que le corps portait** — le `stamp` de la
  ligne égale celui du JSON du profil (10:30 locales ce jour-là, l'appareil
  étant en CET), et non l'heure de la visite, ce qui est exactement le contrat :
  une copie reprise datée de « maintenant » ferait croire au moteur de
  rafraîchissement qu'elle est fresh ;
  les deux propriétés du profil sont revenues vides sans intervention.
  **Reste à valider sur l'appareil** : la cible 20.04 (le téléphone du
  mainteneur est en 24.04) et l'affichage en mode avion — le hors-réseau a été
  vu en conteneur, le basculer sur le téléphone est une action visible.
  Seconde moitié reportée : `cached-requests-db` n'est pas touché (volume mesuré
  sans problème, §8.1), sa surveillance reste D2.
- [ ] 5bis.4 **Versionner les structures persistées** : un numéro de schéma
  dans le fichier de profil, et une migration explicite au démarrage pour
  `page`, `customIcon`, `favoriteApps`, `pageConfigsJson`,
  `nextcloudAccountsJson`. Actuellement seul `migrateCredentials()` existe
  (`Main.qml:235`), le reste se compatibilise en lecture défensive multi-formes
  (`Main.qml:258`, `:296`, `:306`). → vérif : **test** (harnais Node
  `tools/tests/`) sur un profil ancien écrit en fixture, qui doit produire la
  structure attendue ; un profil inconnu n'est pas écrasé.
- [ ] 5bis.5 **Uniformiser l'accès aux préférences** : un point d'entrée unique
  de lecture/écriture, pour que la déclaration obligatoire dans `Main.qml`
  n'impose plus de toucher trois fichiers à chaque préférence ajoutée. **Sans
  changer de backend** (`Qt.labs.settings` reste le magasin des deux cibles).
  → vérif : une préférence nouvelle ajoutée sans modifier `Main.qml` ;
  `qml-compile-check.sh` vert.
- [x] 5bis.6 **Secrets** : vérifier sur **les deux cibles** si le trousseau du
  bureau (`org.freedesktop.secrets`) est joignable depuis une application
  click. S'il l'est, proposition de l'utiliser (le secret ne vivrait plus dans
  le fichier de configuration) ; sinon `SecureStore` est **conservé** avec ses
  limites documentées. Dans les deux cas : **aucun repli en clair**, la
  sauvegarde est refusée si le chiffrement est indisponible (comportement
  actuel, `kodi/Settings.qml:80`, `nextcloudfolders/Settings.qml:63`,
  `tvheadend/Settings.qml:60`, `weather/Settings.qml:95` — à conserver).
  → vérif : inventaire DBus dans les deux conteneurs **puis** sur l'appareil ;
  en cas de migration, test de reprise des secrets déjà chiffrés.
  Corollaire : `AGENTS.md` dit « Nextcloud credentials are stored in clear
  text » : **faux aujourd'hui**, correction à proposer (fichier normatif).
  **Inventaire fait le 29 décembre — pas de migration** (détail au §8.2.1 du
  design) : sur l'appareil 24.04 (`72acb974`), `gnome-keyring-daemon` tourne
  et `org.freedesktop.secrets` est joignable depuis le profil click
  (`GetNameOwner` : `:1.22`, `Peer.Ping` OK) ; le conteneur 24.04 l'expose
  aussi ; le conteneur 20.04 a le fichier service mais son activation échoue
  (`Spawn.ExecFailed: Operation not permitted`, aucun propriétaire du nom).
  Le trousseau n'est donc **pas garanti sur les deux cibles maintenues** ;
  `SecureStore` reste la solution de référence, aucun repli en clair n'est
  introduit et aucune migration n'est engagée.
- [ ] 5bis.7 **Vue « mes accès »** : lister les serveurs et identifiants
  enregistrés (Nextcloud, Kodi, TvHeadend, OpenWeatherMap) et permettre de les
  supprimer. C'est une exigence de lisibilité pour une application qui stocke
  des accès, pas une fonctionnalité de confort.
  → vérif : la suppression d'un accès retire la valeur chiffrée **et** sa
  configuration de page.
- [ ] 5bis.8 **Ne pas déplacer dans un magasin** : notes de version, chaînes
  traduites, catalogue de pages et capacités, valeurs par défaut (§8.4 du
  design) — ils doivent changer avec la version, être relus en revue et traduits
  par Weblate. À corriger en méthode, pas en lieu : l'entrée de changelog et
  l'incrément de version se font à trois endroits (`manifest.json.in`,
  `appVersion`, `ChangeLogs.qml`) → contrôler la cohérence (CI ou script), pas
  base de données.
- [ ] 5bis.9 **Ne pas** migrer toute la persistance sur SQLite (option C du
  §8.3 du design) : casserait l'interopérabilité desktop et `QSettings`,
  réécrirait 4 bases et 85 propriétés, sans bénéfice utilisateur. Écrite ici
  pour que la décision ne soit pas reprise plus tard par erreur.
- [x] 5bis.10 **Supprimé le 27 décembre (option B — décision D10)** :
  `qml/components/FeedsModel.qml` lisait `appSettings.mainFeedSortField` (15
  occurrences sur 8 lignes) sans qu'aucune propriété de ce nom soit déclarée, ce
  qui rendait `sort()` inerte
  (retour avant `clear()`, démontré ligne à ligne, non observé à
  l'exécution) — `docs/KNOWN_ISSUES.md` §2.20. Ce qui est parti : les 80 lignes du
  modèle (il ne reste qu'un `ListModel` en `dynamicRoles`), le minuteur
  `listSortingTimer` de `qml/pages/Rss.qml` avec ses deux garde-fous, et
  `mainFeedSortAsc` que plus rien ne lisait. Le champ n'ayant **jamais** été
  écrit, aucun profil ne porte de choix à respecter. **Ce que la suppression fait
  perdre, écrit noir sur blanc** : le minuteur servait sans le savoir de fenêtre
  d'une seconde après le dernier canal analysé, pendant laquelle un nouveau lot
  n'était pas lancé ; le garde restant est `_mainFeed.refreshing` (les requêtes
  encore en vol). Si une reprise de lot en cours d'ajout d'articles est un jour
  observée, la correction est un compteur de canaux en cours d'analyse, pas un
  retour du minuteur. → vérifié : `qml-compile-check.sh` vert sur les deux images
  (87 fichiers), builds des deux cibles, `tools/tests/run.mjs` 84/84. **Reste sur
  l'appareil** : un coup d'œil sur l'ordre de la page Flux (le « il ne triait pas »
  reste un raisonnement statique).
- [x] 5bis.11 **Trier les 11 propriétés jamais écrites** — **fait le
  28 décembre** sur décision du mainteneur. Cinq mortes supprimées :
  `playlistNames`, `clockFontWordSpacing`, `clockTimeFormat`,
  `newsBackgroundOpacity`, `nextcloudCalendarName`. Les six figées :
  `iconSize` → constante `launchermodular.iconScale` (plus de lecture du
  profil) ; `backgroundColor` → constante `launchermodular.surfaceColor`
  (lavis des barres et voile sombre par défaut) ; `clockFontFamily` →
  constante `launchermodular.clockFontFamily` ; `formatHours` → exposé par
  un interrupteur « Use 12-hour clock » dans `widgets/clock/Settings.qml` ;
  `itemsToLoadPerChannel` → exposé par un sélecteur « Articles » dans
  `rss/Settings.qml` ; `nextcloudCalendarHref` → lecture supprimée (seules
  les configurations de page `config.href`/`data.href` restent).
  Profil : **75 propriétés déclarées, 0 jamais écrite** (134 écritures
  statiques). Vérifié : `grep` ne trouve plus les noms supprimés ;
  `qml-compile-check.sh` vert sur les deux images ; builds amd64 24.04 et
  20.04 ; démarrage toolkit sans erreur de propriété. Aucune préférence
  utilisateur réelle supprimée : ces propriétés n'avaient aucun site
  d'écriture.

## 6. Navigation et UX

- [x] 6.1 **Un seul chemin vers les réglages d'une page** — **fait le
  28 décembre**. `Pagemanagement.qml:565` et `PagesSetup.qml:280` appellent
  `launchermodular.openPageSettings(index)`, `Rss.qml:460` appelle
  `openCurrentPageSettings()` ; les deux fonctions vérifient désormais
  `pageHasSettings()` (`Main.qml:479-505`, `:532-543`) et injectent
  `pageIndex/pageName/pageUid`. → vérif : relecture des six entrées, aucune
  ne pousse plus `Settings.qml` directement ; `qml-compile-check.sh` vert
  sur les 89 fichiers dans les deux images ; builds amd64 24.04 et 20.04
  sortie 0. `qml/pages/Kodi.qml:185` et `qml/pages/Kodi.qml:191` gardent un push direct justifié par
  `requestEditId`/`requestAdd` (contexte complet fourni) ; contrôle tactile
  desktop/appareil non fait.
- [ ] 6.2 Généraliser le motif « message centré **et** bouton d'action » :
  ajouter au composant `EmptyStateMessage` (aujourd'hui un simple `Label`)
  un bouton optionnel, et l'utiliser dans Calendar, NextcloudFolders,
  TvGuide, NextcloudCalendar, Notes et Picture ; aligner le bouton de Kodi
  (`Kodi.qml:544-561`, couleur codée en dur, hors motif). Plan déjà écrit :
  `docs/UX_ROADMAP.md` §1.D.
  **Audit UI/UX du 28 décembre** : actions proposées et vérifiées — Picture
  « Open settings », Notes « New note », NextcloudCalendar « Open
  settings »/« Reload »/« New event » selon la cause, TvGuide
  « Open settings »/« Reload »/« Now », NextcloudFolders
  « Open settings »/« Reload », Calendar « Open settings », TvHeadend
  « Open settings »/« Reload ». Ne pas déplacer le bouton Kodi dans le
  composant (il sert aussi quand des instances existent).
- [x] 6.3 Bouton « Reload » désactivé et grisé pendant un fetch sur TvGuide
  et TvHeadend, sur le modèle exact de `Rss.qml:23-29`. **Code en place**
  (`TvGuide.qml:39-49`, `TvHeadend.qml:36-47`) et **actions d'en-tête
  désormais inertes au clavier quand elles sont désactivées**
  (`Main.qml:1506-1520`, corrigé le 28 décembre : focus et Entrée/Espace
  étaient encore actifs). Vérifié par lecture et compilation des deux
  cibles ; clic/touche réel et clavier externe restent à confirmer.
- [ ] 6.4 Harmoniser l'indicateur d'activité sur `ActivityIndicator`
  (remplacer la `ProgressBar` de `QtQuick.Controls` de `Rss.qml:384-407`)
  et la couleur d'erreur d'agenda (`#ED3146` → `#E95420`,
  `NextcloudCalendar.qml:715`). **Code fait le 28 décembre** :
  `Rss.qml:415` utilise `ActivityIndicator` (plus aucune `ProgressBar` dans
  `qml/`), `NextcloudCalendar.qml:715` et `:1381` sont en `#E95420` ;
  compile-check vert sur les deux images. Reste la validation visuelle
  (captures desktop, contraste) et le contrôle des `#ED3146` restants
  (réglages agenda/Notes, hors périmètre initial).
- [ ] 6.5 Migrer les 5 pages de réglages restantes vers le cadre partagé
  (`SettingsPage`/`SettingsSection`/`SettingsCard`) : calendar, clock,
  notes, nextcloudcalendar, nextcloudfolders. → vérif : `docs/SETTINGS_UI.md`
  à jour, aucune régression de saisie, contrôlée page par page.
  Au passage : retirer les `<font color="#ffffff">` des chaînes traduisibles
  (`pages/clock/Settings.qml:68`, `nextcloudfolders/Settings.qml:209`,
  `widgets/favoritecontact/Settings.qml:50`, `lastcall/Settings.qml:50`,
  `lastmessage/Settings.qml:50`, `Autostart.qml:45`, déjà signalés dans
  `KNOWN_ISSUES.md` §4.4) et traiter `clock/Settings.qml` avec la
  validation visuelle de 4.6.
- [ ] 6.6 Chantier « encre » : remplacer les blancs et gris codés en dur des
  pages par l'encre thématique (`launchermodular.backgroundTextColor`,
  `settings.textColor`, `Main.qml:580-585`). **207 occurrences de
  `#ffffff`/`#FFFFFF` mesurées le 27 décembre** → à dérouler page par page,
  avec captures avant/après en mode clair, jamais dans un seul commit.
- [ ] 6.7 Accessibilité des contrôles internes des pages : `Accessible.name`,
  `activeFocusOnTab`, `FocusFrame` (composant existant, déjà aux actions
  d'en-tête) sur les flèches de `TvGuide.qml:861-868` et `TvGuide.qml:896-903`
  (icône `go-previous` à `TvGuide.qml:865`, `go-next` à `TvGuide.qml:900`,
  chacune sous un `MouseArea` ;
  la plage citée le
  27 décembre ouvrait sur le minuteur « maintenant », citation fausse dans la base, corrigée le 28 décembre), les boutons de mode
  de `NextcloudCalendar.qml:671+`, les lignes des listes (Music, Videos,
  Folders, Rss).
- [ ] 6.8 **Décisions à rendre, pas du code** : le titre tronqué qui rend
  deux éléments indiscernables (décision du 26 décembre : laisser en
  l'état), et la priorité de geste swipe diagonal vs tirage pour rafraîchir
  (`docs/KNOWN_ISSUES.md` §2.11). Le tirage-pour-rafraîchir étendu aux
  pages synchronisées est **suspendu** à cette seconde décision.
- [ ] 6.9 **Tiroir du bas : geste et accessibilité** (audit UI/UX du
  28 décembre) : les entrées (`Main.qml:2639`, `:2606`, `:2647`, `:2682`,
  `:2717`) déclenchent sur `onPressed`, donc un glissement commencé sur une
  entrée navigue déjà ; les passer sur `onClicked` (relâchement), ajouter
  `Accessible.role/name`, l'accès clavier et `FocusFrame` comme sur les
  actions d'en-tête, puis vérifier qu'un glissement de fermeture partant
  d'une entrée ne navigue pas. → vérif : clic + glissement desktop, puis
  appareil ; aucun changement de comportement tactile sur appareil.
- [ ] 6.10 **Reload et indicateurs uniformisés** (même audit) :
  **Fait le 28 décembre** : `NextcloudFolders` et `NextcloudCalendar`
  désactivent/grisent leur Reload pendant `loading`/`syncing`, `Rss` lit
  `dataSync.activity(...) !== "forced"` (un appui pendant une passe
  automatique reste possible et met en file une demande forcée). Reste à
  ajouter un `ActivityIndicator` discret à `NextcloudCalendar` (texte
  « Synchronising… » seul aujourd'hui) et éventuellement au bandeau Notes,
  sans spinner sur un contenu déjà affiché ; double appui à revérifier
  desktop/appareil.
- [ ] 6.11 **Un glissement de page qui commence sur une saisie de texte ou sur
  le curseur de progression ne fait rien** (mesuré le 29 décembre sur le
  toolkit, les deux images, code livré, identité de page lue sur pixels ; voir
  `docs/KNOWN_ISSUES.md` §2.29) : la barre de recherche de la page Musique
  (`qml/pages/Music.qml:219`, un `TextInput`) occupe toute la largeur et prend
  l'appui qu'elle ait le focus ou non ; le curseur de progression le prend
  aussi dès qu'une piste joue (`qml/pages/music/MusicPlayer.qml:685-687`,
  `enabled: musicPlayer.currentDuration > 0`), sur toute la hauteur de sa ligne
  (mesuré scène 542-556 pendant la lecture, la même bande étant glissable à
  l'arrêt) ; la ligne « Select all » et les lignes de liste laissent passer le
  glissement dans les deux images. Une bande inerte à partir de la scène 560 a
  d'abord été comptée comme un geste avalé : balayée aussi sur l'accueil et sur
  Musique à l'arrêt, c'est le haut de la barre du bas (`bottomBarHeight:
  units.gu(5)`, `qml/Main.qml:409`), donc le comportement normal de la barre.
  Le même motif de saisie est un
  `QControls.TextField` sur cinq pages (`Home.qml:29`, `Todo.qml:148`,
  `Videos.qml:101`, `Folders.qml:164`, `NextcloudCalendar.qml:1204`) — lecture
  de code, pas mesure.
  **Contrainte** : `DragHandler` (le filtre d'orientation qui réglerait le
  problème proprement) n'existe pas dans Qt 5.12. **Décision du 29 décembre** :
  rester sur Qt 5.12 pour l'instant, laisser ce point de côté et le reprendre
  au passage Qt 6. Lien avec 6.9 (les mêmes entrées déclenchent une navigation
  sur `onPressed`).
- [ ] 6.12 **Un double appui sur l'horloge, ou un appui sur une photo, verrouille
  la navigation sans commande visible** (mesuré le 29 décembre sur le toolkit, les deux images ;
  voir `docs/KNOWN_ISSUES.md` §2.30) : `settings.fullScreen` met le pager
  `interactive: false` (`qml/Main.qml:1686-1687`) et masque la barre du bas
  (`qml/Main.qml:1947`) ; il ne reste que le même appui pour sortir, et une
  page qui n'est pas gelée mais sans sortie visible ressemble à « impossible de
  changer de page ».
  **Précisions et correctifs du 29 décembre** : le plein écran est le mode
  voulu, basculé par un double appui de l'horloge ou un appui sur une photo ;
  l'en-tête partagé y est masqué et sa bande rendue à la page
  (`qml/Main.qml:385-386`, `:1390`) — mesuré 0,999 de pixels noirs sur
  l'horloge dans les deux images, au lieu de 0,902 quand l'en-tête restait
  dessiné ; la veille n'est bloquée qu'en plein écran par un `ScreenSaver`
  unique (`qml/Main.qml:1099-1102`) et rétablie au retour en mode fenêtré,
  alors que l'ancien code de `Clock.qml` la désactivait dès que la page était
  visible et ne la réactivait jamais au retour du plein écran. La remise à zéro
  au lancement (`qml/Main.qml:1197`) est en place et vérifiée. Le plein écran
  de l'horloge et de l'image a été validé sur appareil par le mainteneur le
  29 décembre ; **reste la validation appareil** de la mise en veille réelle
  avant de cocher.

## 6 bis. Nouvelles pages (propositions instruites, **à décider par le
## mainteneur avant tout code**)

Le dossier complet (cinq conditions de recevabilité, preuves, motifs
d'écart) est au §11 du design. Rappel de la consigne : **rien qui ne soit
réalisable n'est proposé**, et une page doit être meilleure que le geste
qu'elle remplace (lancer l'application depuis la grille).

- [ ] 6bis.1 **P1 — Page Téléphone** (classe A, la seule entièrement
  réalisable avec ce qui est déjà dans le dépôt) : favoris, derniers appels,
  derniers messages, recomposer. Les quatre morceaux existent en widgets
  (`qml/widgets/FavoriteContact.qml`, `Lastcall.qml`, `Lastmessage.qml`,
  `SearchContact.qml`) ; `Platform` expose déjà `hasHistoryModule`,
  `hasContactsModule`, `hasQtContactsModule` (`plugins/Platform/platform.h:62-64`)
  pour dégrader proprement ; le geste de composeur existe tel quel
  (`SearchContact.qml:231` et `:243`, `Lastcall.qml:288-289`).
  → vérif avant code : `Platform.diagnostics()` sur l'appareil prouvant que le
  service d'historique répond sur 24.04 **et** sur 20.04 ; procédure d'ajout de
  page suivie (`docs/ARCHITECTURE.md`) ; état vide avec cause si le module
  manque.
- [ ] 6bis.2 **P2 — Page Batterie et stockage** (classe B) : propriété DBus
  asynchrone dans `Platform`, sur le modèle de `plugins/MySettings`
  (`accountsservice.cpp`, `desktopwallpaper.cpp`) qui fait déjà du QtDBus en
  lecture. **Ni commande shell, ni secret, ni permission nouvelle.**
  → vérif avant code : noms exacts du service et des propriétés sur **les deux
  cibles** (vérifiés dans les conteneurs puis sur l'appareil). Sans cette
  vérification, la page n'est pas codée.
  **Relevé 24.04 du 28 décembre** (lecture seule) : `power_supply` expose
  `battery` (`capacity`, `status`, `voltage_now`, `current_now`, `temp`,
  `health`) et `bms` (`time_to_empty_avg`) ; `upowerd` et l'arbre
  `org.freedesktop.UPower` (`DisplayDevice`, `battery_battery`) sont
  présents (`busctl`, `qdbus`, `upower` installés). **Reste 20.04** avant
  code ; détail au §11.5 du design.
- [ ] 6bis.3 **P3 — Raccourcis du tiroir du bas** (lanterne, muet, capture
  d'écran, verrouillage) : découper selon la preuve. Classe A pour ce qui
  passe par `application:///…desktop` (mécanisme de `AppHandler`, déjà utilisé
  `Lastcall.qml:288`) ; classe B pour la lanterne (DBus à confirmer) ; classe
  C (donc abandon) pour le muet sans API confirmée.
- [ ] 6bis.4 **Écartées, à ne pas relancer sans element nouveau** :
  notifications (classe C, aucun service vérifié, spike `qdbus` préalable
  exigé par `docs/UX_ROADMAP.md` §1.H), messages en fil complet (classe C,
  aucun module), appareil photo / horloge / minuteur / calculatrice / notes
  rapides (**déjà couverts** : grille d'applications, page `Clock.qml` +
  widget `Alarm.qml`, widget `Calculator.qml`, page `Notes.qml`), podcasts
  (réalisable mais hors rôle et non demandé), page météo seule (le widget
  suffit).
- [ ] 6bis.5 **P4 — Page « aujourd'hui »** (agenda du jour + météo + derniers
  appels/messages + favoris) : la seule agrégation qui n'introduit **ni
  module, ni permission, ni donnée** nouvelle. Notée pour décision sur pièce,
  **pas au programme** des lots 1 à 7.

## 7. Plateforme (imports, CI, Qt6 / 26.04)

- [ ] 7.1 **Job CI des trois dispositifs existants** sur les deux frameworks
  de la matrice (`.github/workflows/main.yml:9-10`) : `tests/run.sh`,
  `node tools/tests/run.mjs`, `tools/debug/qml-compile-check.sh`. Rien à
  créer. → vérif : un job rouge quand un module manque, vert sinon, sur les
  deux cibles. `.github/workflows/` est **gelé** par `AGENTS.md` :
  **proposition soumise au mainteneur, rien n'est modifié sans son accord**.
  **Redige le 27 decembre (decision D4 = accord explicite pour etendre)** : un job
  `verify` s'ajoute au job `build`, lequel reste intact (`Upload Artifacts`
  compris), sur les deux frameworks en `fail-fast: false`, amd64 seulement — le
  job `build` couvre deja arm64 et armhf. Etapes : `node tools/tests/run.mjs`,
  `clickable build --libs --app --arch amd64`, puis `qml-compile-check.sh` avec
  `QML_PROBE_IMAGE` de la cible (la sonde lit l'arbre installe : **elle doit
  suivre un build du meme framework**), puis `tests/run.sh` sous `script -qec`
  (Clickable attend un terminal). La sonde a ete rendue configurable pour cela.
  **Ce qui n'est pas prouve** : le YAML est valide (`yaml.safe_load`) mais **le
  job n'a jamais tourne sur GitHub Actions**. Durees mesurees le 27 decembre dans
  cet ordre (node 1 s, sonde **5 s pour 90 fichiers**, QtTest 6 s ; build 16-19 s
  mais **incrementaux** — un runner vierge paie le premier build) : le surcout du
  job est un build de plus par cible, pas la sonde. **Inconnues qui restent** :
  l'image 20.04 est-elle trouvable par le runner, `script` est-il present.
  **Tant que ce n'est pas fait, `AGENTS.md` garde sa phrase disant que la CI ne
  lance pas ces dispositifs** : la regle ne devient fausse qu'avec un job vert.
  **Une quatrieme etape ajoutee le 27 decembre (voir 7.1bis)** : le garde de
  syntaxe des gestionnaires `Connections`, lance avant meme d'installer
  Clickable.
- [x] 7.1bis **Garde de la regle « gestionnaires `Connections` en forme
  classique »**, ajoute le 27 decembre avec la decision **D8 (rester compatible
  `ubuntu-sdk-20.04`, Qt 5.12)**. La regle etait deja ecrite dans
  `docs/ARCHITECTURE.md` et **n'avait empeche aucun cas** : deux gestionnaires
  de `qml/Main.qml` (la rangee d'icones qui suit le glissement du pager) etaient
  ecrits `function onDragStarted()`, forme qui n'existe qu'a partir de Qt 5.15.
  **Mesure dans les deux images** avec une sonde emettant un signal devant deux
  `Connections`, un ecrit dans chaque forme : sous **Qt 5.12.8** la forme inline
  **ne se connecte pas et n'affiche rien** ; sous **Qt 5.15.13** elle se
  connecte, et la forme classique recoit un avertissement de deprecation. Donc
  faux fonctionnement silencieux sur 20.04 seule — corrige en forme classique,
  qui se connecte sur les deux (mesure). Prix assume : l'avertissement sur
  24.04, avec sa sortie ecrite dans `docs/QT6.md` (**43 gestionnaires dans 25
  fichiers** a reprendre au port Qt 6, comptage du 27 decembre). Le garde,
  `sh tools/debug/connections-syntax-check.sh`, lit l'arbre de travail : ni
  Docker ni arbre de build, donc en debut de relecture — et premiere etape du
  job `verify`. → verifie : builds des deux cibles (exit 0), sonde QML sur les
  deux images, le garde lui-meme (0 cas). **Non verifie, appareil seul** : le
  mouvement corrige (la rangee suit un doigt sur le pager puis se range a
  l'arret).
- [ ] 7.2 Alias `QControls` dans les **29 fichiers** qui importent
  `QtQuick.Controls 2.x` sans alias à côté de `Lomiri.Components 1.3`,
  fichier par fichier, avec contrôle visuel de chaque page (le rendu de
  `Controls` est parfois celui qui est voulu). **Fait pour `Todo.qml` le
  28 décembre** : `import QtQuick.Controls 2.2 as QControls`, seul
  `QControls.CheckBox` reste utilisé ; 28 fichiers restent.
- [x] 7.3 Harmoniser les versions d'imports — **fait le 28 décembre** sur
  décision du mainteneur. `PlaylistManager.qml` en `QtQuick 2.12`, les 7
  `QtQuick.Window` en `2.12`, `Lastcall.qml`/`Lastmessage.qml` en
  `Popups 1.3`, et **`pages/Clock.qml` en `QtQuick.Controls 2.2`** (tous
  les imports `QtQuick.Controls` sont désormais en `2.2`, vérifié par
  compilation sur les images 5.12.8 et 5.15.13 et par les builds amd64 des
  deux cibles). `QtQml.Models 2.2` de `Rss.qml` reste isolé (version
  standard Qt, sans divergence de cible).
- [x] 7.4 Croiser l'inventaire d'imports réel avec `PageRequirements.js` et
  les booléens `Platform.has*Module`, et compléter les trous. → vérif : tout
  module importé est connu de l'un ou de l'autre.
  **Audit plateforme du 28 décembre** : `hasOrganizerModule` et
  `hasQtContactsModule` désormais nommés dans `MODULES`
  (`PageRequirements.js`) ; restait `QtQuick.XmlListModel` (6 imports :
  `Rss.qml:3`, `TvGuide.qml:6`, `Weather.qml:6`, `Feed.qml:4`,
  `RssChannel.qml:1`, `RssChannelItems.qml:1`) sans booléen
  `Platform.hasXmlListModelModule` ni exigence dans `PageRequirements`, et
  les dépendances dures de `Main.qml` à documenter comme telles plutôt que
  promettre une dégradation.
  **Fait le 29 décembre** : `Platform` expose `hasXmlListModelModule`
  (détection `QtQuick/XmlListModel`, ligne dans `diagnostics()`),
  `PageRequirements` le mappe vers `QtQuick.XmlListModel` et l'exige pour
  `Rss.qml` et `TvGuide.qml` ; le `Loader` Météo de `Home.qml` n'est actif
  que si le module est présent (et l'horloge reprend toute la largeur sinon).
  `docs/ARCHITECTURE.md` liste les dépendances dures (`Main.qml` et
  `QtQml.Models` pour `Rss.qml`). Un test Node parcourt désormais tous les
  `.qml` et échoue si un module importé n'est ni dans `MODULES` ni dans cette
  liste dure ; `node tools/tests/run.mjs` passe à **145/145**. Nouvelle suite
  QtTest `tests/platform/` (module présent/absent + diagnostics), 1/1 sur
  Qt 5.15.13 et Qt 5.12.8 ; builds amd64 24.04/20.04 et arm64 rc=0 ; sondes
  QML 89 fichiers / 0 erreur sur les deux images. Paquet arm64 installé sur
  l'appareil : l'accueil affiche toujours horloge et météo côte à côte,
  aucune erreur QML dans le journal.
- [ ] 7.5 Consigner la couture musique : `QtMultimedia` confiné à
  `music/MusicPlayer.qml`, type `Audio` interdit ailleurs (l'invariant
  `keepAlive` du pager en dépend).
- [x] 7.6 Recenser les 27 imports de `QtGraphicalEffects` (18 instances
  dans 10 fichiers, 17 imports inutilisés) par effet et **documenter** le
  remplacement, sans toucher les imports (étape 7 du §9.4 du design).
  **Fait le 28 décembre** : tableau par effet et par fichier ajouté à
  `docs/QT6.md` §Graphical effects inventory ; aucun import modifié.
- [ ] 7.7 **Ne pas anticiper** (liste §9.4 du design) : pas de Qt5Compat ni
  de retrait de `QtGraphicalEffects`, pas d'imports sans version, pas de
  réécriture du lecteur de musique, pas de sortie de `Qt.labs.settings`,
  pas de retrait de la cible 20.04.

## 8. Tests (harnais existants, aucune infrastructure nouvelle)

**Constat corrigé le 27 décembre** : contrairement à ce qu'affirmait
`AGENTS.md`, le dépôt a **trois** dispositifs de vérification — aucun
lancé par la CI.

| Dispositif | Couvre | Commande |
|---|---|---|
| `tests/run.sh` (QtTest, fixtures XMLTV réelles) | le C++ de l'aide XMLTV, sur les deux frameworks | `CLICKABLE_FRAMEWORK=… clickable run tests/run.sh` (exige un TTY) |
| `tools/tests/run.mjs` (Node) | le JavaScript pur chargé par l'app (`CalDav.js`, `Duration.js`) | `node tools/tests/run.mjs` |
| `tools/debug/qml-compile-check.sh` | la compilation du QML **avec les imports de l'app résolus**, dans l'image Clickable | `sh tools/debug/qml-compile-check.sh` |

- [x] 8.1 Exécuter `tests/run.sh` sur les **deux** frameworks : **fait le
  27 décembre, base de référence** — `100 % tests passed, 0 tests failed out
  of 2` sur `ubuntu-touch-24.04-1.x` (`xmltvcore` 0,06 s, `xmltvhelper`
  1,51 s) **et** sur `ubuntu-sdk-20.04` (0,07 s / 1,52 s), référence de
  code `13bd5e6`.
- [x] 8.2 Exécuter `node tools/tests/run.mjs` : **fait le 27 décembre,
  référence `10f4a95` — 28/28 tests passent** (CalDAV, durées d'événements).
- [x] 8.3 Exécuter `tools/debug/qml-compile-check.sh` sur l'arbre complet :
  **fait le 27 décembre, base de référence** — après `clickable build` dans
  la même séance (référence `0ba7565`), **87 fichiers compilent, 0 erreur**
  (`exit=0`), 3 hors portée : `pages/NextcloudCalendar.qml`,
  `pages/nextcloudcalendar/Settings.qml` et
  `pages/nextcloudcalendar/NextcloudCalendarModel.qml`, que
  `Qt.createComponent` refuse à cause de leur `pragma Singleton`. Le total
  des fichiers de `qml/` est donc de 90. **Ce que la sonde ne prouve pas
  pour ces trois-là** : rien. Ils sont chargés par leur module (`qmldir`),
  hors de la portée du dispositif ; un défaut de syntaxe y resterait
  invisible jusqu'à l'ouverture de la page agenda.
  consigner le résultat. **Contrainte découverte le 27 décembre** : la sonde
  compile `build/x86_64-linux-gnu/app/install/qml/`, pas `qml/` — donc
  `clickable build` puis la sonde **dans la même séance**, sinon un arbre
  périmé fait remonter des défauts corrigés (mesuré : un arbre du 25 décembre
  faisait échouer `ChangeLogs.qml:366`, corrigé dans la source). Ne lire que
  le total final (`^ERREUR`) : la ligne par lot compte les fichiers hors
  portée (`pragma Singleton`) dans « ne compilent pas ».
- [ ] 8.4 Étendre **les harnais existants** aux fonctions pures touchées par
  les lots 3 à 5 : parsing WebDAV et PROPFIND, tri de flux, comparaison de
  versions, construction d'URL, nettoyage de texte (Node pour le JavaScript
  de runtime, QtTest pour le C++). Pas de seconde infrastructure.
  **Fait le 28 décembre** : `markdown.test.mjs` (12 cas, échappement HTML
  et schémas d'URL), `kodicconfig.test.mjs` (11 cas, migration et
  endpoint), `pagerequirements.test.mjs` (7 cas, disponibilité et modules
  manquants ; a révélé `hasOrganizerModule` non nommé, corrigé dans
  `PageRequirements.js:45`) ; `node tools/tests/run.mjs` passe à
  **143/143**. Restent `FeedItemsParser.js` (WorkerScript) et les cas
  limites de 8.7.
- [ ] 8.5 Pour toute fonction pure touchée à l'occasion d'un défaut : test
  écrit **avant** la correction, avec jeu de données dédié.
- [x] 8.6 Durcir `tests/run.sh` : le suffixe du répertoire de build
  (`$(basename "$CLICKABLE_FRAMEWORK")`) est **vide dans le conteneur**,
  donc les deux frameworks écrivent dans le même `/tmp/xmltvhelper-tests-`
  et l'isolation des deux exécutions n'est pas prouvée. Dériver le nom de
  l'environnement réellement visible et afficher la version de Qt.
  → vérif : deux répertoires distincts, deux versions de Qt affichées.
  **Fait le 29 décembre** : `tests/run.sh` lit `qmake -query QT_VERSION` et
  nomme chaque répertoire `*-qt${QT_VERSION}`. Preuve dans les deux
  exécutions du 29 décembre après ajout de Terminalaccess :
  `Tests XmltvHelper - Qt=5.15.13` / `/tmp/xmltvhelper-tests-qt5.15.13`
  puis `Tests XmltvHelper - Qt=5.12.8` /
  `/tmp/xmltvhelper-tests-qt5.12.8` (même distinction pour ContactHelper et
  Terminalaccess).
- [ ] 8.7 Cas limites à couvrir systématiquement : réponse vide, réponse hors
  délai, hors réseau, configuration incomplète, page sans `uid`, modèle à 0
  et à 5000 entrées.
- [ ] 8.8 Ce que les tests ne couvrent pas (comportement QML, rendu, réseau
  réel, gestes) reste une **grille manuelle** dans `docs/UI_VALIDATION.md`.

## 9. Documentation

- [ ] 9.1 Inventaire documentaire (voir 1.4) : première passe faite le
  27 décembre, 6 contradictions corrigées (§11 du design).
  → vérif : tableau par fichier, *à jour* ou corrigé à la source.
  **Deuxième passe le 28 décembre** : corrigés à la source —
  `docs/README.md` (ligne tests, convention carte du projet),
  `docs/ARCHITECTURE.md` (CI build+verify, desktop, modules et singletons,
  engrenage grisé, couture musique), `docs/QT6.md` (comptages XmlListModel
  et QtGraphicalEffects, CI), `docs/SETTINGS_UI.md` (cadre partagé,
  migration, comptage 207), `docs/UI_VALIDATION.md` (couleur des icônes de
  barre), `docs/KNOWN_ISSUES.md` §4.3 (tests existants), specs §5 et
  commentaire de `tools/tests/run.mjs`. Le tableau fichier par fichier
  reste à compléter ; voir l'audit plateforme et UI/UX du 28 décembre.
- [ ] 9.2 Faire acter par le mainteneur le correctif d'`AGENTS.md` sur les
  tests (reçu le 27 décembre ; complété le jour même après la découverte de
  `tools/tests/` et `qml-compile-check.sh`) en commit séparé.
- [x] 9.3 Rendre `docs/README.md` exhaustif (index, statut, source de vérité
  unique), y compris ce chantier et `barre-pages-carrousel`. **Fait le
  28 décembre** : ligne tests corrigée, convention carte du projet ajoutée
  et exemples de chantiers `docs/work/` cités dans la cartographie.
- [ ] 9.4 Mettre `docs/ARCHITECTURE.md` à jour à la fin de chaque lot qui
  change une mécanique (§8.1 moteur, §8 persistance, chargement des pages).
- [x] 9.9 Appliquer au §8 de `docs/ARCHITECTURE.md` la même relecture qu'au §8
  du design : **fait le 27 décembre**. Le §8 annonce les propriétés du bloc
  `qml/Main.qml:853-1022` (bornes reprises le 30 décembre au soir : huit clés de plus le 29, quatre le 30, une retirée et une ajoutée le soir même), nomme les quatre bases LocalStorage avec leur identifiant,
  sort les playlists de « Fichiers », énonce les trois comportements mesurés de
  `QtQuick.LocalStorage` et renvoie à la carte des écritures (§8.5 du design).
  Le « ≈65 réglages » qui restait au §6.1 est corrigé, et suit le même nombre
  que le §8 (83 depuis que la clé `todayShowFavorites` est sortie avec sa section, le 29 décembre au soir).
- [ ] 9.5 Tenir `docs/KNOWN_ISSUES.md` : un défaut réparé y est marqué
  corrigé avec sa preuve ; un défaut découvert y entre avec sa cause
  vérifiée.
- [ ] 9.6 Rendre `docs/UI_VALIDATION.md` utilisable tel quel pour la
  validation appareil des lots 4, 5 et 6.
- [ ] 9.7 Mettre à jour la partie utilisateur du `README.md` si un geste
  change.
- [x] 9.8 Consigner dans `docs/README.md` la convention « carte du projet » :
  `AGENTS.md` + `docs/ARCHITECTURE.md` tiennent lieu de
  `PROJECT-CONTEXT.md` et se tiennent à jour (pas de duplication). Fait dans
  `docs/README.md` §5.

## 10. Restes du chantier précédent, à solder ici

- [ ] 10.1 **T35 et T36** de `docs/work/rafraichissement-periodique/` :
  **installés et vérifiés dans l'artefact** le 27 décembre (`grep` sur le
  fichier installé : 3 × `searchIndexStarted` dans `Folders.qml`,
  `subscribedKey` dans les trois pages concernées) ; **journal d'un
  démarrage propre : 0 déclenchement d'index de recherche, 0 erreur QML,
  0 désabonnement fantôme**. Reste le geste sur l'appareil : ouvrir
  Fichiers (attendu : aucun `### START SEARCH INDEX`), puis taper un nom de
  fichier (attendu : des résultats, puis la liste affinée quand le balayage
  finit).
  **Correction du 28 décembre (tâche 3.4).** L'ancien `searchIndexModel` de
  `Folders.qml`, sans `folder`, chargeait le répertoire courant du processus
  et passait `Ready` ; son `onStatusChanged` appelait `parseForder()` sans
  regarder `searchIndexStarted`, donc l'index continuait de se construire à la
  création de la page. Le journal sans `DEBUG_MODE` ne montrait rien (les
  traces du balayage sont gardées par `DEBUG_MODE`). `FolderSearch.qml` crée
  désormais le modèle d'index dans un `Loader` inactif, activé seulement par
  la première recherche non vide ; `tools/debug/folder-search-check.sh` le
  prouve et refuse le mutant actif au chargement. Le geste sur l'appareil
  reste à faire.
- [ ] 10.2 T33 : dernier contrôle (pas d'article dupliqué après un
  enroulement). Le cas signalé a été expliqué (trois émissions distinctes
  du même flux, `qml/components/FeedItem.qml:10`), la mesure directe reste
  à faire.
- [ ] 10.3 Points hérités : trois des quatre **expliqués le 27 décembre**,
  un seul reste une question ouverte.
  - `ContactHelper` qui journalise hors `DEBUG_MODE` — **corrigé** : les traces
    passent par `verboseLogs()` (`QT_DEBUG` ou `LAUNCHERMODULAR_DEBUG=1`), comme
    `Terminalaccess` ; suite QtTest `tests/contacthelper/` verte sur les deux
    frameworks et **prouvée capable d'échouer** ; `SECU.md` §S11.
  - Lignes `Feed URL: unknown URL` — **la première explication était fausse**,
    tombée le 27 décembre grâce à une sonde. Elle disait : l'appelant transmet
    toujours `{"url": url.rss_uri}`, donc la branche ne peut se prendre que sur
    une ligne sans `rss_uri` en base. Elle supposait que le handler **lit**
    l'argument émis ; or il lisait `data`, nom que ni le signal
    (`responseDataUpdated(var response, var id)`,
    `qml/helpers/CachedHttpRequest.qml:10`) ni le fichier ne déclarent. La sonde
    `tools/debug/signal-param-probe-check.sh`, dans les deux images, a montré ce
    que le moteur en fait : aucune exception, `data` résout sur la liste
    `Item.data` héritée, donc sans clé `url` — la ligne sortait pour **chaque**
    flux, et avec elle le domaine de chaque article, que le parseur dérive de
    cette valeur (`qml/Jslibs/Processing/FeedItemsParser.js:6-12`). Corrigé en
    lisant le paramètre déclaré (`qml/pages/Rss.qml:551`), consigne écrite dans
    `AGENTS.md`, défaut consigné à `docs/KNOWN_ISSUES.md` §2.21. La ligne vide en
    base reste possible et reste à garder : tâche 3.9, réduite à cet énoncé.
  - [x] Passe périodique vue sous clé `tvheadend:` **sans uid** — **expliquée
    puis corrigée le 28 décembre** (décision D11, question 4 de 3.8.c). La clé
    venait de `tvHeadendKey(pageUid)` (`qml/pages/TvHeadend.qml:469`) et
    `pageUid` vaut `""` par défaut (`qml/pages/TvHeadend.qml:16`) ; le fabricant
    acceptait l'uid vide et fabriquait une clé plate partagée, pendant que son
    propre commentaire du bloc `subscribers` affirmait le contraire. Désormais les
    trois fabricants rendent une chaîne vide (`qml/helpers/DataSync.qml:53-63`),
    `register()`, `unregister()` et `now()` refusent une clé vide et le disent
    hors `DEBUG_MODE` (`qml/helpers/DataSync.qml:142-150`, `:189-194`,
    `:235-244`), et les trois boutons Rechargement sont grisés tant que la page ne
    tient pas sa clé (`qml/pages/TvHeadend.qml:42`, `qml/pages/TvGuide.qml:45`,
    `qml/pages/NextcloudFolders.qml:44-48`) — un refus muet aurait perdu la demande
    de l'utilisateur, ce qui est une désynchronisation, pas un détail. Trois
    choses trouvées en route, par la sonde et non à la relecture : `activity("")`
    répondait `forced` (entre deux passes `engine.running` vaut `""`, donc
    `"" === ""`), ce qui aurait fait tourner un spinner éternel sur une page sans
    clé — la règle nouvelle rendait ce chemin atteignable
    (`qml/pages/NextcloudFolders.qml:732`) ; et le test de `requestListing()`, qui
    comparait la clé à `subscribedKey`, ne voyait plus l'uid absent puisque les
    deux sont vides (`qml/pages/NextcloudFolders.qml:147-162`). Vérifié par
    `tools/debug/datasync-key-check.sh` (deux images maintenues, deux cibles,
    monté capable de tomber) ; **non vérifié sur l'appareil** : le bouton grisé et
    l'absence réelle de passe sous une clé plate demandent l'écran.
  - Coût de la première ouverture de Kodi (T29) : **attend l'appareil**.
- [x] 10.4 **`UrlGuard.isLocalHostUrl()` jugé sur des préfixes de nom — corrigé
  le 27 décembre**, trouvé en écrivant sa première suite de tests : la règle
  `indexOf("10.") === 0` appelait « hôte local » un nom public comme
  `10.evil.example`, et les trois pages de serveur taisaient pour lui
  l'avertissement « http non chiffré » ; inversement `http://[::1]:8080` était
  averti parce que `split(":")` laissait `[` pour tout nom d'hôte. Désormais les
  quatre plages privées sont jugées sur les octets (quatre étiquettes numériques
  exigées) et un littéral IPv6 est lu entre ses crochets. Coût écrit noir sur
  blanc : un nom DNS joker devant une adresse réelle de réseau local
  (`192.168.1.50.nip.io`) est averti — le distinguer d'un nom choisi par un
  attaquant demanderait de résoudre le DNS dans un garde qui juge ce qui a été
  tapé, hors ligne. **Rien ici ne pilote l'envoi des identifiants** : seul
  l'avertissement bouge. → vérifié : `tools/tests/urlguard.test.mjs` (12 cas,
  **montrés en échec 2/12 sur le code d'avant**), `node tools/tests/run.mjs`
  96/96. **Reste sur l'appareil** : voir l'avertissement réapparaître pour un
  serveur http public et disparaître pour `http://[::1]:8080`.
