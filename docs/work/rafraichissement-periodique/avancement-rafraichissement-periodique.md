# Journal d'avancement — Rafraîchissement périodique

## 26 décembre 2026 — demande et décisions

Demande de l'utilisateur, en deux phrases :

> Le passage de page à page ne devrait pas bloquer.
> La synchronisation ne doit pas être systématique mais au déclenchement du
> rafraîchissement doit se faire soit après une période 1h00 ou manuellement.

Réponses aux questions posées :

| # | Question | Réponse |
|---|---|---|
| 1 | Périmètre | **Tout ce qui demande une synchronisation** |
| 2 | 1 h fixe ou réglable | **1 h par défaut, paramétrable dans les réglages de Home** |
| 3 | Redémarrage | **Conserver un cache pour un redémarrage plus rapide** |
| 4 | Après un échec | **Message affiché, on attend 1 h**, sauf rafraîchissement manuel |
| 5 | Simultanéité | **Ne pas déclencher toutes les mises à jour en même temps**, mais après un laps de temps |

## Constat fait avant conception (lu dans le code)

- `qml/pages/NextcloudCalendar.qml:111-116` : `onVisibleChanged` →
  `NextcloudCalendarModel.refresh(60, 180)`, soit 8 mois d'événements par
  compte, **à chaque arrivée sur la page**.
- `qml/pages/NextcloudFolders.qml:61-67` : re-PROPFIND du dossier courant à
  chaque arrivée.
- `qml/pages/Rss.qml:139-160` : rechargement à chaque arrivée, déjà tempéré par
  `CachedHttpRequest` et un réglage `rssRefreshMinutes` (15 min) + minuteur.
- `qml/widgets/Event.qml` : lit le modèle d'agenda partagé.
- Le réseau lui-même est **asynchrone** (`NetworkHelper`, minuterie 30 s) : ce
  n'est pas l'appel qui gèle, c'est le **traitement de la réponse en
  JavaScript sur le fil graphique** (`CalDav.js:248`, regex sur un corps
  accepté jusqu'à 8 Mo).
- **Honnêteté** : ce gel n'a pas été mesuré. Le profil de test n'a aucun compte
  Nextcloud, et le projet n'a pas de tests automatisés. L'hypothèse est forte
  (elle est lue dans le code) mais pas établie ; seul un appareil avec un vrai
  compte tranche.

## 26 décembre 2026 — build desktop cassé (signalé par l'utilisateur)

`Run mkdir -p .ci-tools desktop-artifacts` sortait en erreur 22 : `curl -sfL`
échouait sur `appimagetool-954-x86_64.AppImage`, épinglé dans la release
`continuous` de `probonopd/go-appimage`. Vérifié le 26/12 :

- `…/continuous/appimagetool-954-x86_64.AppImage` → **404** ;
- la release `continuous` a été **remplacée** par le build 955 le 22/12 ;
- `…/832/appimagetool-823-x86_64.AppImage` → **200** (les actifs d'une release
  numérotée sont conservés).

Correction apportée à `.github/workflows/desktop.yml` : tag de release épinglé
(`APPIMAGETOOL_TAG: "832"`, `APPIMAGETOOL_VERSION: "823"`) + contrôle que
chaque `.AppImage` téléchargé n'est pas vide, pour que l'échec pointe la
téléchargement et non la suite de la construction. Les deux autres outils
(`linuxdeploy`, `linuxdeploy-plugin-qt`) restent sur `continuous` : leurs
actifs portent un nom fixe, vérifiés en 200.

Note : `.github/workflows/` est dans la liste des fichiers à ne pas toucher
sans lien avec la tâche — ici la tâche est ce build, le lien est direct.
**Aucune vérification possible en local** : le workflow s'exécute sur GitHub,
et les tests locaux sont des `curl -I`.

## 26 décembre 2026 — code du moteur et des branchements (compile, pas encore
### testé)

`qml/helpers/DataSync.qml` est écrit et branché ; les sources listées au §3 du
design sont inscrites. `qmllint` passe sur les quatorze fichiers touchés :

```
docker run --rm -v "$PWD":/src -w /src clickable/amd64-ut24.04-1.x-arm64-…:latest \
  qmllint qml/helpers/DataSync.qml qml/Main.qml qml/pages/Rss.qml \
          qml/pages/rss/Settings.qml qml/pages/home/Settings.qml \
          qml/pages/NextcloudFolders.qml qml/pages/TvGuide.qml \
          qml/pages/TvHeadend.qml qml/widgets/Weather.qml qml/widgets/Event.qml \
          qml/pages/NextcloudCalendar.qml qml/pages/nextcloudcalendar/Settings.qml \
          qml/pages/nextcloudcalendar/NextcloudCalendarModel.qml
```

Sortie vide. **Cela ne prouve que « ça compile au sens linter »** : aucun
lancement desktop ni appareil n'a encore été fait avec le moteur.

Écarts assumés par rapport aux tâches, découverts à l'écriture :

- **Agenda** : le modèle `NextcloudCalendarModel` n'a pas de signal de fin, il
  abaisse seulement `syncing`. La fin est donc connue du modèle, qui a reçu
  `refreshWith(finir, …)` et une file `finishers` : la page et le widget
  Événement partagent le même modèle, et dupliquer une surveillance de `syncing`
  dans deux fichiers en aurait cassé une des deux à la première synchro lancée
  par l'autre.
- **Horodatage du cache d'agenda** : `NextcloudCalendarModel` gardait un cache
  (`nextcloudCalendarCacheJson`) **sans date**. Une date y est ajoutée
  (`cachedAt`, écrit par `persistCache()`, relu par `restoreCache()`) ; sans
  elle, chaque redémarrage ait été une synchro, ce que la demande
  « conserver un cache pour un redémarrage plus rapide » refuse.
- **Flux** : un lot n'a pas de fin — une douzaine de GET répondent un par un. La
  réponse unique attendue par le moteur est fabriquée par un compteur
  (`pendingFeeds`), decrementé aussi sur `requestError` : un flux mort sans
  compteur aurait retenu la file jusqu'à la minuterie de garde.
- **Fourchette « forcée »** : le moteur dit à son handler si la demande vient de
  l'utilisateur (`forced`). Sans ce drapeau, « Recharger » aurait répondu avec
  la copie en cache de la page précédente, la fenêtre de cache étant maintenant
  égale à la période.
- **Échec d'une source** : aucune bannière système n'a été ajoutée —
  `Notifications` n'est utilisé nulle part dans l'application et `AGENTS.md`
  règle 7 interdit une importation non vérifiée sur la cible. Le message passe
  par les libellés d'erreur déjà présents sur chaque page et par l'état «
  dernière mise à jour / échec » de la section « Données à distance » des
  réglages de la page d'accueil.
- **Mutations TvHeadend** (programmer / supprimer un enregistrement) : elles
  rechargent la vue localement et **immédiatement** plutôt que par le moteur,
  qui peut être occupé ailleurs et répondrait cinq secondes plus tard. Un
  retour d'action directe n'est pas une synchro planifiée.
- **Météo** : la première réponse vient du chargement naturel des deux
  `XmlListModel` à la création du widget ; l'inscription se fait donc avec un
  horodatage « maintenant » pour que le moteur n'ajoute pas une deuxième requête
  derrière.

## 26 décembre 2026 — premier lancement desktop avec le moteur

Deux lancements, `clickable desktop` sur `DISPLAY=:1`, fenêtre 457×760, le
profil de test (Home, Calendar, Music, Rss, Todo ; un seul flux RSS,
`http://127.0.0.1:8043/feed.xml` ; météo non configurée, `apiOpenWeatherMap`
vide).

**Le premier lancement a trouvé un défaut bloquant, le second l'a confirmé
corrigé** :

```
qml/Main.qml:997:5: Type Helpers.DataSync unavailable
qml/helpers/DataSync.qml:267:5: Cannot assign to non-existent default property
        Timer {
```

`QtObject` **n'a pas de propriété par défaut** : trois `Timer` enfants n'ont
aucun endroit où se mettre, tout le type devient indisponible et aucune page
n'a de planificateur. `qmllint` ne le dit pas. Corrigé en nommant les trois
minuteries (`property Timer pumpTimer: Timer { … }`, etc.). Leçon à retenir :
**un `QtObject` déclaré dans `Main.qml` ne se prouve qu'au lancement**.

Après correction, journal complet du second lancement : plus aucune ligne
`unavailable` / `Cannot assign`, et pour seules remarques les avertissements
déjà connus du projet (`Implicitly defined onFoo`, image PNG non décodable du
profil, D-Bus absent sur le bureau). Les pages et widgets créés au démarrage,
dont le widget Événement et `NextcloudCalendarModel`, se sont inscrits sans
erreur.

**Ce que le bureau ne peut pas prouver** : le profil de test n'a pas de compte
Nextcloud, et surtout `Lomiri.Connectivity` annonce `Offline` sur le bureau —
`updateFeed()` sort alors sans envoyer de requête (comportement antérieur à
cette fonctionnalité ; les émissions d'erreur du cache sont dans
`qml/helpers/CachedHttpRequest.qml`, garde identique depuis le 27 décembre).
Un aller-retour répété sur la page Flux, mesuré avec un serveur de flux local
qui note chaque requête (`/home/david/tmp/opencode/feed_mock.py`), donne donc
**zéro requête avant comme après** : la mesure ne dit rien du moteur, seulement
que le bureau est hors ligne pour l'application. **La preuve du « un aller-retour
= zéro requête, un bouton = une requête » ne peut se faire que sur l'appareil.**

Effet de bord vérifié, lui : le fichier de profil du bureau
(`~/.clickable/home/.config/launchermodular.lut11/launchermodular.lut11.conf`)
contient désormais `dataRefreshMinutes=60` — le réglage est bien écrit par
`Qt.labs.settings`. Les clés `rssAutoRefresh=true` et `rssRefreshMinutes=15` y
restent : `Qt.labs.settings` ne supprime pas ce qui n'est plus déclaré, et plus
rien ne les lit, donc pas de migration à écrire.

Note d'environnement : `clickable desktop` (comme le build arm64) **réécrit
`po/*.po`** à chaque construction (`Updating po/…`, reformatage et dates). Le
« churn » des 62 fichiers `.po` vu dans `git status` vient de là, pas des
modifications de code ; il reviendra à chaque build tant que rien n'est décidé
(`git checkout -- po/` avant une commit, ou les ignorer).

## 26 décembre 2026 — trois défauts signalés sur l'appareil, corrigés

L'utilisateur a installé la version avec le moteur sur le N10 et signalé :

1. **« News feeds perd ses données (page vide) une fois que la page n'est plus
   affichée »** (mesuré en faisant un tour de toutes les pages). **Défaut de
   mon moteur** : l'état « déjà récupéré à telle heure » vivait dans le moteur,
   qui survit aux pages ; la page Flux détruite emportait ses articles (ils ne
   sont qu'en mémoire), et le moteur croyait la clé fraîche pour l'heure → la
   page recréée restait vide. Corrigé : **ce que le moteur sait d'une source est
   ce que ses abonnés détiennent** — à la dernière désinscription, l'état de la
   clé est supprimé, et le réinscrit décide avec l'horodatage qu'il apporte (le
   cache d'agenda avec sa date n'est pas redemandé, une liste de dossiers en
   mémoire l'est). Une réponse qui arrive alors que plus personne n'est abonné
   n'est plus enregistrée non plus.
2. **« Nextcloud files, pas de chargement »** et **« après l'ajout d'une
   configuration, le chargement devrait avoir lieu »**. **Défaut de mon
   branchement** : la clé était construite à partir du compte lu dans la page,
   or `pageUid` est injecté par `Main.qml` **après** `Component.onCompleted`
   (`Main.qml:1771`) — la page s'inscrivait donc sous une clé vide avec
   `configured()` faux, répondait « rien à faire », et le moteur notait une
   tentative : plus rien ne partait, et le bouton visait une clé que plus
   personne ne tenait. Corrigé : clé assise sur l'**uid de page**
   (`dataSync.foldersKey(uid)`), réinscription quand l'uid arrive, `loadAccount()`
   au début du handler (un compte modifié en réglages est relu), arrivée sur une
   page **vide** = demande immédiate (une page de dossiers vide n'est jamais une
   réponse), et `saveConfig()` des réglages de page déclenche `now()`. Même
   correction de clé pour `TvGuide` et `TvHeadend`.
3. **`Weather.qml:268: Unable to assign [undefined] to QString`** (ligne
   `text: {` du vent). **Défaut ancien, que mon rafraîchissement rend visible**
   : OpenWeatherMap **omet tout le bloc `<wind>` quand l'air est calme**, donc le
   rôle `windspeed` est absent ; de plus les paliers laissent des trous (0,21 à
   0,29). Sans valeur de retour, la liaison renvoie `undefined`. Corrigé par un
   test d'entrée (`if (!(windspeed >= 0)) return ""`) et une valeur de repli en
   fin de liaison : pas de vent, pas de phrase, plus de message dans le journal.
4. **`u1db: Failed to get document [object Object]: No document`** (vu en
   passant sur la page Kodi, mais produit par le `CachedHttpRequest` de la page
   Flux, seul utilisateur du store). **Provoqué par mon astuce de
   rafraîchissement forcé** : passer `cachingTimeMiliSec` à 0 le temps d'un envoi
   re-programmait la minuterie de nettoyage du store, qui alors supprimait
   **toutes** les réponses (fenêtre × 1,25 = 0), y compris celles en train
   d'écrire — d'où l'index qui liste un document disparu. Corrigé dans
   `qml/helpers/CachedHttpRequest.qml` : une fenêtre à 0 veut dire « rien n'est
   frais », pas « tout supprimer », et un document déjà parti n'est pas une
   erreur.

Vérifications de cette passe : `qmllint` propre sur les huit fichiers touchés ;
`clickable build --arch arm64` sort en 0 et produit le `.click`. **Rien de ce
qui précède n'est encore vérifié sur l'appareil** : la correction du point 1,
surtout, ne se prouve qu'en refaisant le tour des pages avec un vrai flux.

## 27 décembre — passe T15 interrompue par cinq défauts, tous corrigés

Le mainteneur a installé la version avec le moteur et fait un tour des pages.
Cinq remontes, dont **quatre proviennent de mes changements** ; le détail des
causes est dans `tasks-…md` (T17 à T23). Résumé de ce qui compte pour la suite :

* **Le moteur survivait aux pages, pas les pages au moteur** : une clé « déjà
  récupérée » sans abonné voulait dire « page recréée mais fraîche ». Désormais
  l'état d'une clé vit avec ses abonnés, et ce qui survit au fichier est rendu
  en `stamp` à la réinscription. C'est aussi ce qui règle le deuxième défaut
  signalé (« un chargement à chaque changement de page ») pour les dossiers
  Nextcloud, qui n'avaient aucune copie durable.
* **`pageUid` arrive après `Component.onCompleted`** (`Main.qml:1771`) : trois
  pages (dossiers, guide TV, TvHeadend) avaient une clé assise sur l'uid et
  s'inscrivaient donc d'abord sous une clé vide. Corrigé par une réinscription
  à l'arrivée de l'uid, et `subscribe()` refuse de s'exécuter avant (sinon la
  page se planifie sous une clé que la page finale ne tient pas, et part avec
  le compte global). C'est un point du contrat de page qui n'était écrit
  nulle part : il est maintenant dans `docs/ARCHITECTURE.md` §8.1.
* **Un gestionnaire écrit deux fois tue une page** : `onPageUidChanged` en
  double dans `TvHeadend.qml` → `Failed to load component … Property value set
  multiple times` → « This page is not available ». `qmllint` ne le dit pas. Un
  scan ad hoc (propriétés, `Component.on*`, `onXxxChanged` à la profondeur du
  composant racine) a été passé sur les 15 fichiers touchés : plus de doublon.
  À refaire avant toute validation.
* Deux corrections de fichiers anciens, rendues visibles par le
  rafraîchissement : le bloc `<wind>` absent d'OpenWeatherMap
  (`Weather.qml:268`) et le `Row` sans `verticalAlignment` (`ChangeLogs.qml`).
* **Le store `CachedHttpRequest`** (utilisé par la page Flux seule) perdait ses
  documents pendant un rafraîchissement forcé, et lisait `documents` là où le
  test portait sur `results` : d'où les lignes
  `u1db: Failed to get document [object Object]: No document` vues en passant
  sur la page Kodi — ces lignes venaient de la page Flux, pas de Kodi.

Question du mainteneur sur les lignes `Receive contactId` / `Contact map to
return` vues en allant à la page Nextcloud files : elles viennent de
`plugins/ContactHelper/contacthelper.cpp:13,18,35` (`qDebug`, sans filtre),
appelé par les widgets « Derniers messages » et « Derniers appels » de la page
d'accueil (`qml/widgets/Lastmessage.qml`, `qml/widgets/Lastcall.qml`), qui
résolvent l'expéditeur de chaque ligne d'historique. Deux lignes par salve =
les deux widgets. Elles sont déclenchées par `refreshHomePage()`
(`qml/pages/Home.qml:340-361`, appelé par le tirevers, après une désinstallation
et après l'édition d'une icône) ou par `onCountChanged` du modèle d'historique
(`qml/widgets/Lastmessage.qml:173`) — pas par la page Nextcloud, qui ne lit pas
les contacts. Ce bavardage est antérieur à cette fonctionnalité ; le rendre
muet (retirer les `qDebug` ou ne les garder que derrière `DEBUG_MODE`) est une
modification à part, à décider.

État des vérifications à ce moment : `qmllint` propre sur les 15 fichiers
touchés ; le scan de doublons propre ; build arm64 vert ; installés et lancés
sur le N10. **Aucun des points T17 à T23 n'est encore vérifié sur l'appareil.**

## 27 décembre — commit 548a286, et ce que le journal de l'appareil dit vraiment

`548a286` sur `develop` (local, **non poussé**) : 24 fichiers — le moteur et ses
13 fichiers branchés, 3 fichiers de documentation générale, les 4 fichiers du
dossier de chantier. Volontairement **hors** commit : `po/*.po` (64 fichiers
réécrits par `clickable` à chaque build, voir plus haut), `tools/debug/*`
(outillage de conduite bureau, temporaire) et `docs/work/barre-pages-carrousel/`
(dossier de la fonctionnalité livrée avant celle-ci, à caser séparément).

Le mainteneur a validé la passe sur l'appareil par un « c'est bon », **sans
détailler les sept points** demandés. Ils ne sont donc **pas** portés comme
vérifiés un à un dans `tasks-…md` : T15 reste ouverte tant que le détail n'est
pas noté (contenu revenu après destruction de la page, chargement déclenché par
un enregistrement, page TvHeadend ouverte, bouton forcé).

**Mesure contradictoire à garder en tête** : la capture de journal de 5 minutes
(`clickable logs`, qui rejoue l'historique journald — d'où les anciens pid)
montre, sur la version corrigée installée (pid 111157, puis 114466 et 115684
après deux redémarrages, **aucune trace de plante**), **8 + 10 + 10 lignes**
`u1db: Failed to get document [object Object]: No document`, dont les plus
récentes à 00:10:49 et 00:13:11–16. Le fichier installé contient bien les deux
garde-fous (`retrieveFromCache` qui marche sur `results`, nettoyage refusé quand
la fenêtre est à 0).

Lecture : le message est émis **par le module U1db lui-même**, avant de rendre
`undefined` — le code QML ne peut pas le taire, seulement l'éviter en ne
demandant pas un document que le store ne tient plus. Les deux appels connues
sont gardés, donc la conséquence est du bruit de journal, pas une perte : la
page Flux garde ses articles et aucune erreur fonctionnelle n'apparaît autour.
L'hypothèse restante est structurelle et **antérieure** à cette fonctionnalité :
plusieurs instances de `CachedHttpRequest` se partagent un même store nommé
(le clonage de page à l'enroulement peut dupliquer la page Flux, et deux
instances de l'application qui se croisent partagent la base), donc deux
minuteries de nettoyage qui se voient l'une l'autre.

Trois suites possibles, à décider séparément : (a) une seule instance partagée du
gestionnaire (le plus propre, touche à la structure de la page Flux) ; (b) une
version unique du nom de base (`dbname`) pour abandonner l'index orphelin laissé
par les builds précédents (le bruit disparaît, les copies locales sont perdues
une fois) ; (c) accepter le bruit, qui ne coûte qu'une ligne par document déjà
parti dans le journal.

## 27 décembre (matin) — deuxième passe de l'appareil : trois points de plus

Le mainteneur a repris les sept points un à un. Ce qui a marché : page Flux
retrouvée après trois pages d'écart (1), page Nextcloud files (2), bouton de
rechargement des flux (4), page TvHeadend ouverte (5), accueil (7). Ce qui a
donné lieu à une correction : T24 (indicateur qui tourne sur du contenu déjà
là, et bouton qui ne montre rien), T25 (dossier de départ masqué par la copie
durable), T26 (fond des pages composé sur blanc). Reste mesuré sans correction :
`u1db: Failed to get document` sur la page Kodi vide de configuration, qui est
le point 6 — le store est partagé, la cause est structurelle et antérieure
(voir la note du 27 décembre plus haut) ; trois suites possibles y sont listées.

**Sur le point 1, être précis sur ce qui est demandé au serveur** : au retour
sur la page Flux, le moteur relit les flux, mais `CachedHttpRequest` rend la
copie locale et ne part pas en réseau tant que la copie a moins que
`période × 0.9` (`qml/helpers/CachedHttpRequest.qml:24-27`, `recachingFactor`).
Ce qui gênait était donc l'indicateur, pas une requête. Le relever sur
l'appareil avec un serveur qui note les requêtes reste la seule preuve directe ;
sur le bureau c'est impossible (`Lomiri.Connectivity` y annonce `Offline`).

**Sur le point T26, ce qui est un fait et ce qui est une déduction.** Fait lu
dans le code : `Rectangle { id: background }` (`qml/Main.qml:1222`) n'a pas de
`color`, donc blanc par défaut ; `components/SettingsPage.qml:52` pose
`color: "#000000"` en écrivant « same base as Home » ; `backgroundTextColor`
calcule la luminance à partir du seul voile, en supposant le fond sombre
(`Main.qml:569-574`). Déduction : c'est ce qui fait différer le rendu réglages /
pages quand on baisse l'opacité du fond d'écran. Le correctif n'est **pas encore
vu sur l'appareil** — il assombrit les pages pour tout le monde, donc le
contrôle §4 (trois fonds, texte clair et sombre) n'est pas optionnel.

## 27 décembre (après-midi) — choix « a » pour le store de réponses

Le mainteneur a retenu la solution (a) : **une seule instance** du gestionnaire
de réponses en cache. Elle est créée dans `Main.qml` (`launchermodular.feedCache`)
et la page Flux s'y branche. Deux conséquences qui n'étaient pas évidentes et
qui sont traitées dans le code :

* **toutes les instances de la page entendent désormais chaque réponse** ;
  `onResponseDataUpdated` ignore donc celles d'une page qui n'a pas de lot en
  cours (`pendingFeeds === 0`), sinon un enroulement écrit les mêmes articles
  deux fois dans le modèle partagé ;
* **la configuration suit l'objet** : `isResultJSON`, `onlyReturnFreshCache`,
  `cachingTimeMiliSec` (la période), `recachingFactor` et
  `cachedResponseIsEnough` sont maintenant écrits dans `Main.qml`. Le facteur
  utilisé par les flux est **0.25**, pas 0.9 : une copie qui a dépassé le
  quart de la période est rendue **et** recharge en parallèle. La phrase de la
  note du matin (« aucune requête dans la fenêtre de la période ») était donc
  inexacte pour les flux : elle ne l'était que pour un aller-retour dans le
  quart de la fenêtre. Corrigé ici plutôt que laissé comme une affirmation
  fausse dans le journal.

Trouvé en relisant le même fichier, indépendant du choix : `selfCleaningTimer`
avait `interval: Math.max(0, cachingTimeMiliSec / 2)` avec `repeat: true` et
`running: true`. Période sur « Jamais » = intervalle 0, donc un minuteur qui
déclenche sans répit ; et la page Flux met elle-même la fenêtre à 0 le temps
d'un rechargement forcé. Borné à 60 s et arrêté à 0 (T28). Ce défaut existait
avant la fonctionnalité dans sa forme (`running: true` sans borne basse) mais la
période unique l'a rendu atteignable.

Le point 6 de la passe (message u1db sur la page Kodi vide de configuration) est
donc traité à la source ; ce qui reste possible, c'est **deux processus** de
l'application partageant le même store (une instance qui démarre pendant que
l'ancienne vit encore) — le module écrit son message avant de rendre
`undefined`, donc on ne peut que ne pas poser la question.

Signalement neuf, consigné et **non mesuré** : venir de la page TvHeadend à la
page Kodi coûte plus de 10 s au premier affichage. `docs/KNOWN_ISSUES.md`
item 16, tâche T29.

## 27 décembre (soir) — l'hypothèse « deux instances » était fausse

L'instance unique du gestionnaire (T27, choix « a » du mainteneur) est en place
et vaut d'être en place : une minuterie de nettoyage au lieu de deux, un seul
point d'ecriture du store. Mais **le message u1db est revenu** sur l'appareil après
l'installation (pid 148603 : à 00:47:36 dès le démarrage, puis 00:48:18, 37, 41).

Le détail qui tranche est venu du profil : `grep rss_uri` sur
`~/.config/launchermodular.lut11/launchermodular.lut11.conf` renvoie **zéro
occurrence**. Cet appareil n'a donc aucun flux configuré (**faux**, voir le
§11 des tâches : les flux sont dans une base LocalStorage, pas dans le `.conf`;
l'appareil en a deux). Il ne peut
consécutivement s'agir ni de réponses de flux, ni d'une course entre deux pages
Flux. Ce qui tourne quand même au démarrage, c'est la passe de nettoyage
elle-même : `triggeredOnStart: true`, `query = ["*"]`, et un index qui liste
encore des documents supprimés par les builds précédents (ceux qui nettoyaient
avec une fenêtre à 0). Le module U1db écrit sa ligne avant de rendre
`undefined`, donc aucun garde en QML ne peut l'empêcher.

Conséquences écrites dans le code : le store est renommé
`cached-requests-db-v2` (abandon de l'index périmé, T30), et le commentaire de
`Main.qml` sur l'instance unique dit maintenant ce que la mesure a donné —
l'instance unique est utile, mais elle n'était pas la cause.

Leçon de méthode, à garder : j'avais présenté « plusieurs instances partagent le
store » comme l'explication, en la présentant comme structurelle et ancienne.
Elle était plausible et **non testée**; le test décisif (le nombre de flux
configurés sur l'appareil) coûtait une commande et il l'a réfutée. Une
explication de bruit de journal doit être cherchée du côté de ce qui tourne
quand rien n'est configuré, pas du côté du scénario le plus compliqué.

## 27 décembre (fin de journée) — la cause était dans notre appel, pas dans le store

Deux mesures du mainteneur ont clos l'affaire : « les articles ne doublent pas
après rechargement » (l'instance unique du gestionnaire est donc correcte), et
« erreur u1db toujours présente, même avec la période sur *Jamais* ». La seconde
réfute l'hypothèse de l'index périmé de T30 : avec la période sur *Jamais*, la
minuterie de nettoyage ne tourne pas (`running: cachingTimeMiliSec > 0`), donc
rien ne lit le store — et le message revient quand même.

La lecture du source du module installé (`u1db-qt` 0.1.8, déposé sur
gitlab.com/ubports/development/core/u1db-qt, `src/query.cpp` et
`src/database.cpp`) a tranché sans mesurer davantage :

* `Query.documents` est documenté « the docId's of all matched documents »,
  `Query.results` « the results of the query as a list » — et les rôles du
  modèle sont `docId` et `contents` : **`results` sont les contenus** ;
* `Database::getDoc(docId)` attend un `QString`. Notre
  `getDoc(results[i])` lui passait un objet ; le message vient de
  `setError("Failed to get document %1: No document")` appelé par `qWarning`,
  et `%1` est l'argument converti en chaîne, d'où `[object Object]`.

Ce qui change le diagnostic en profondeur : `retrieveFromCache` ratait
**systématiquement** (le `continue` sur une réponse vide sautait chaque entrée),
donc le cache HTTP n'a jamais servi — chaque visite de la page Flux repartait en
réseau. C'est exactement ce que le mainteneur observait sur l'indicateur de
chargement, et cela ne tenait pas à l'affichage. La passe de nettoyage ne
supprimait rien non plus, et si elle l'avait fait, `deleteDoc(contenu)`
n'aurait rien supprimé du tout (le module rejette un docId non conforme à
`^[a-zA-Z0-9.%_-]+$`).

Deux détails du module, notés parce qu'ils surprennent : `deleteDoc()` est
`putDoc("")`, donc une ligne supprimée **reste** et répond un objet vide (le
garde correct est `timestamp === undefined`, pas la vérité de l'objet) ; et un
`path` relatif est rangé sous `QStandardPaths` de l'application, ce qui est ce
qu'exige le confinement.

Corrigé par T31. Le renommage du store (T30) est annulé : il reposait sur une
hypothèse réfutée et jetait une fois les copies locales. Le commentaire de
`Main.qml` sur l'instance unique dit maintenant ce qui est mesuré et ce qui ne
l'est pas.

**Ce que j'ai mal fait, à ne pas recommencer** : j'ai successivement annoncé
« deux instances qui se partagent le store », puis « index périmé », deux
explications **plausibles et non testées**, alors que la source du module
répondait en une lecture. Le bon réflexe était de lire le module (ou son
`plugins.qmltypes`, déjà présent sur l'appareil) avant de proposer trois suites
à un problème dont je ne connaissais pas la cause.

## 27 décembre (fin de soirée) — deux de mes « mesures » étaient fausses

En préparant l'installation du correctif T31, deux vérifications ont été faites
properment, et elles cassent deux affirmations que j'avais présentées comme des
mesures plus haut :

* les **flux sont au nombre de deux** sur l'appareil :
  `sqlite3 ~/.local/share/launchermodular.lut11/Databases/<hash>.sqlite
  'SELECT count(*) FROM rss'` → `2`. Le `grep rss_uri` sur le fichier de profil
  qui m'avait fait dire « aucun flux » ne pouvait rien trouver : la liste des
  flux vit dans une base **LocalStorage** (`qml/pages/rss/RssModel.qml`), pas
  dans le `.conf` ;
* **le store renommé n'a jamais été ouvert** : le répertoire de données ne
  contient que `cached-requests-db`, aucun `cached-requests-db-v2`. Donc le
  « le renommage n'a pas suffi » du paragraphe précédent reposait sur une
  instance qui faisait encore tourner la version d'avant.

Les deux paragraphes concernés sont corrigés en place (l'historique reste
lisible), et les tâches portent un §11 qui les explique. Le diagnostic retenu
— `getDoc()` appelé avec un contenu au lieu d'un docId — ne dépend plus
d'aucune de ces deux affirmations : il est établi par le source du module, et
le fait que l'appareil ait deux documents stockés suffit à produire une ligne
de journal par lecture.

Reste à faire, dans cet ordre : installer, **vérifier que l'instance qui tourne
est la bonne** (comparer un repère du fichier installé, et l'heure), puis
relever le journal et le nombre de requêtes réellement parties.


## 27 décembre (nuit) — le cache était encore inerte, et deux trous de « sauvegarder »

Deux choses ont été mesurées cette nuit, et la première annule une conclusion
de la veille (T31) : la copie locale HTTP **ne servait toujours pas** après le
correctif. La preuve n'est pas dans le journal mais dans la base elle-même et
dans le source du module :

* `sqlite3 ~/.local/share/launchermodular.lut11/cached-requests-db` : les deux
  documents sont bien écrits (`doc_id` = `md5(url)`, contenu avec `request` et
  `timestamp`) — les écritures n'ont jamais été en cause ;
* `src/index.cpp` du module (`generateIndexResults`, `appendResultsFromMap`) :
  l'index fabrique `{ docId, result }` où `result` ne contient **que les champs
  de l'expression de l'index**. `Query.results` ne peut donc pas montrer
  `timestamp`, et le garde-fou `timestamp === undefined` de T31 écartait chaque
  ligne en silence. Le seul chemin vers un contenu est `documents` +
  `getDoc(docId)`.

Leçon de méthode, la deuxième en deux jours : le nom du rôle (`contents` dans un
délégué) et le commentaire d'en-tête de la classe ne décrivent pas la même chose
que le code qui remplit la liste. Une propriété d'un module binaire se vérifie
dans la fonction qui l'écrit, sinon on corrige à côté — et un correctif qui ne
change rien au journal ressemble à un succès.

Au passage, une mesure qui a failli faire chercher une fausse piste : deux flux
différents journalisaient le même « Cached response with ID ». `putDoc()` rend la
**révision** du document (`replicaUid:1`), pas son identifiant — les deux écritures
étaient bien distinctes, `doc_id` en base le montre.

Le second sujet de la nuit est le rapport du mainteneur : modifier le dossier de
départ d'une page « Nextcloud Fichiers » ne s'applique qu'au redémarrage. En
lisant le code, la chaîne paraissait complète (les réglages appellent le moteur,
le handler relit le compte) — et pourtant l'effet manquait, sans un seul mot dans
le journal pour dire où la demande avait disparu. Deux corrections : la page
ouverte relit sa configuration quand une configuration est enregistrée (le hook
`pageConfigRevision`, comme Kodi et TvHeadend — le guide TV avait le même trou,
sans même l'appel au moteur), et le moteur dit enfin ce qu'il fait d'une demande
manuelle. Lequel des deux expliquait le comportement, le journal du prochain
essai le dira ; les deux sont justifiés indépendamment.


## 27 décembre (fin de nuit) — la copie locale sert enfin ; la clé de la page, non

Installation du build contenant T32 et T33, et première fois depuis le début du
projet que le journal de l'appareil montre le comportement demandé :

* passe déclenchée par l'utilisateur → `Sending request to URL:` (réseau) ;
* passe planifiée, 12 s après → `Loading cached response for:` pour les deux flux,
  **sans aucune requête** ;
* zéro ligne `u1db:` depuis le correctif, et la passe de nettoyage tourne sans
  erreur.

Mais le rapport du mainteneur a un deuxième volet, plus fin que le premier :
après l'enregistrement du dossier de départ, la page affiche **le bon dossier**
et **rien d'autre** ; un aller‑retour sur une autre page la remplit. Le journal
donne la cause immédiate — `demande ignoree, aucune page inscrite sous
nextcloud-folders:<uid>` : la page à l'écran n'était plus abonnataire de sa clé.

Ce qui reste non élucidé, et écrit comme tel : **comment** la clé a été rendue.
Les hypothèses qui semblaient évidentes (deux instances dont l'une rend la clé,
binding de `syncKey` figé à une évaluation antérieure) ne résistent pas à la
lecture de `unregister()` et du cycle du pager, et je ne vais pas en écrire une
troisième sans trace. Les abonnements et les rendus de clé sont donc journalisés ;
le prochain essai le dira. En attendant, la correction ne dépend pas du
diagnostic : `requestListing()` souscrit avant de demander, donc une page visible
reprend sa clé au lieu de parler dans le vide — ce qui, précisément, était le
geste que le swipe faisait à la main.


## 27 décembre (matin) — la clé reprise : validé ; et le coût d'un démarrage

Le geste du mainteneur refait sur le build installé (10:36, pid 315986) : changer
le dossier de départ, enregistrer, revenir sur la page → **la liste du nouveau
dossier s'affiche, sans swipe**. Le journal donne l'enchaînement prévu, y compris
le garde-fou qui refuse la seconde demande manuelle pendant que la même clé
tourne (`deja en cours`). T34 est coché.

Les traces d'abonnement ont payé leur jour même : la ligne
`plus aucun abonne pour nextcloud-folders:, cle rendue` n'est pas la perte d'une
clé, c'est le **repli de désinscription** d'une page détruite avant d'avoir son
uid, qui rend une clé qu'elle n'a jamais tenue. Code mort, mais exactement le
type de ligne qui fait poursuivre une cause imaginaire — la leçon vaut plus que
la ligne.

Autre mesure, venue d'une remarque du mainteneur (« l'application est très longue
à se lancer ») : le premier lancement qui suit une installation met environ cent
secondes entre la charge des polices et la fin de `Component.onCompleted`, et le
second lancement est nettement plus rapide. Le cache de compilation QML de l'app
(`~/.cache/launchermodular.lut11/qmlcache`, 172 fichiers) est invalidé à chaque
installation : **le premier démarrage après un `clickable` paie la recompilation**.
Toute comparaison de temps de démarrage qui part d'une installation toute faite
mesure donc la compilation, pas l'application.

Le journal de ce même démarrage montre par ailleurs une charge qui n'a rien à
voir avec le rafraîchissement : `qml/pages/Folders.qml` construit son index de
fichiers dans `Component.onCompleted` (mesuré : 1 928 fichiers, 173 dossiers),
sans condition de visibilité — donc à chaque recréation de la page par le pager.
Constaté, pas encore corrigé : la page « Fichiers » est hors du périmètre de ce
chantier.


## 27 décembre (matin, suite) — trois titres identiques, et le point qui n'était pas à toi

Le contrôle restant de T33 (pas d'article dupliqué après un enroulement) a donné :
« Le JT de la Parisienne … » apparaît trois fois. La réponse était dans le XML que
le lanceur a lui-même stocké, pas dans le code : quinze items, quinze guid uniques,
trois émissions différentes dont le titre commun tient sa différence à la fin.
Rien à corriger côté rafraîchissement. La ligne de journal qui aurait permis de le
savoir plus vite, `Cached response stored under:`, n'existait pas hier ; elle
existe maintenant, et le document en base se relit avec `sqlite3`.

Ce que je n'ai pas mesuré, en revanche : si l'affichage sur deux lignes règle la
confusion. Ce sera pour un autre geste, et il change la hauteur de toutes les
lignes de la page Flux — je ne le fais pas sans ton accord (T37).

Deux nettoyages faits au passage, tous deux nés des mesures de la nuit : le repli
de désinscription qui rendait une clé jamais tenue (T35), et l'index de la page
« Fichiers » qui balayait le système de fichiers à chaque création de la page et
ne sert qu'à la recherche (T36). Le second est un vrai changement de comportement
— l'index se construit à la première recherche — validé par la lecture du code
(`searchModel` n'est lu que par `searchFile`, la liste affichée vient d'ailleurs)
mais pas encore par l'appareil.
