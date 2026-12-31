# Design — Rafraîchissement périodique

Cible : Qt 5.12–5.15, Lomiri.Components 1.3, `develop`. Aucun ajout de
dépendance, aucun changement dans `plugins/`.

## 1. État de l'art mesuré (inventaire du 26/12/2026, lignes vérifiées)

Tout part de l'affichage, presque rien n'est conservé, et il n'existe aucun
ordonnanceur :

| Source | Déclencheur | Coût | Cache |
|---|---|---|---|
| Agenda Nextcloud | `NextcloudCalendar.qml:115-120` (`onVisibleChanged`) | REPORT 60 j arrière + 180 j avant **par compte** | `settings.nextcloudCalendarCacheJson`, **avec son `lastSync`** (`NextcloudCalendarModel.qml:111-127`) |
| Dossiers Nextcloud | `NextcloudFolders.qml:61-67` | PROPFIND du dossier courant | aucun |
| Flux d'actualités | `Rss.qml:150-171` + minuterie maison `Rss.qml:242-263` (numerotation du jour de la conception : ce bloc est devenu `updateFeed()`, dont la sauvegarde `listSortingTimer.running` est partie le 27 decembre, decision D10) | GET par flux | aucun |
| Notes | `Notes.qml:175-177` → `NotesModel.refresh()` | LISTserveur + liste locale (SQLite) | **oui, base locale** |
| Guide TV | `TvGuide.qml:120-111` | XMLTV complet d'une chaîne | aucun |
| TvHeadend | `TvHeadend.qml:155-160` + `:669` + minuterie `:150-160` | chaînes + EPG | mini-capture 2 s |
| Kodi / TvHeadend aperçus | minuteries 3 s par delegate visible | capture JPEG | capture 2 s (`Main.qml:917`) |

Faits structurants :

1. **Le réseau n'est jamais bloquant** : `NetworkHelper::sendRequest` utilise
   `QNetworkAccessManager`, émet `requestFinished`, timeout interne 30 s
   (`networkhelper.cpp:24`). Un seul `QNetworkAccessManager` partagé, les
   requêtes sont déjà mises en file. `QNetworkReply::waitForReadyRead` n'apparaît
   nulle part. Le seul appel bloquant des plugins est
   `ContactHelper::getContacts` (`contacthelper.cpp:66`), local, hors périmètre.
2. **Ce qui peut geler un passage de page est le traitement JavaScript de la
   réponse sur le fil graphique** : `CalDav.js:248-268` (regex sur un corps
   accepté jusqu'à 8 Mo, 8 mois d'événements), `RssModel.qml:543`,
   `NotesModel.qml:416-447`. Le portail réduit leur fréquence, il ne les déplace
   pas (voir §7).
3. **`CachedHttpRequest` est le seul cache réseau du projet** : base U1db
   `cached-requests-db`, document par URL (`Qt.md5(url)`), fenêtre
   `cachingTimeMiliSec` (défaut 10 min), `recachingFactor` 0,9 en dessous duquel
   la réponse stockée est servie **sans aller sur le réseau**
   (`CachedHttpRequest.qml:20-44`, `:114-138`), auto-nettoyage à 1,25 × la
   fenêtre, repli sur la copie périmée hors ligne (`onlyReturnFreshCache`).
   **Utilisé par une seule page : les flux d'actualités** (`Rss.qml:293`). Le
   commentaire de `Rss.qml:161-165` est donc exact.
4. **Piège d'abonnement** : les pages et les widgets sont détruits quand ils
   sortent du pager ou de l'écran. Un ordonnanceur nourri uniquement par des
   abonnés vivants peut ne plus rien avoir à interroger, ou verrouiller `busy`
   pour toujours si un handler ne rend jamais la main. Plusieurs vues peuvent
   partager une même clé (pages de calendrier + widget Événement) : une liste
   d'abonnés par clé est nécessaire, pas un handler unique.
5. **Piège de notification** : muter une carte dans une propriété `var` ne
   notifie aucune liaison (`AGENTS.md` règle 4) — donc aucun affichage ne peut
   lire l'état du moteur en s'y attachant, il faut une fonction appelée depuis un
   `onVisibleChanged`.
6. `QTimer::singleShot` (donc `Qt.callLater`) avec un objet comme contexte est
   **auto-jeté à sa destruction** : une minuterie de rattrapage portée par un
   delegate mort ne se déclenchera jamais.
7. **Deux rafraîchissements automatiques échappent aux pages** : la météo
   (`Weather.qml:70-75`, 20 min, `running: true` **sans condition de
   visibilité**) et la fenêtre de 6 h en dur sur le cache XMLTV
   (`TvGuide.qml:213`). Ils sont dans le périmètre.

## 2. Forme retenue

Un seul objet, instancié dans `Main.qml` (donc vivant toute la durée de
l'application), qui détient les horodatages, les handlers et le droit de lancer
**une** synchronisation à la fois.

**Nouveau fichier** `qml/helpers/DataSync.qml` (un `QtObject` + deux `Timer`, non
singleton : il doit recevoir les réglages, un singleton ne voit pas
`launchermodular`). Instancié dans `Main.qml` et exposé sous
`launchermodular.dataSync` :

```qml
property var dataSync: dataSyncImpl      // racine Main.qml
DataSync { id: dataSyncImpl; settings: launchermodular.settings }
```

Le choix d'un objet **dans** `Main.qml` plutôt que d'un singleton est imposé : un
singleton QML ne voit pas l'export `launchermodular` (documenté
`NextcloudCalendarModel.qml:25-28`), donc il ne lirait pas les réglages. Les
pages, elles, voient l'objet par l'export de la racine. Le projet applique déjà
ce patron à l'envers pour le cache d'agenda : le singleton expose une propriété
(`cacheJson`), et c'est la page qui la fait miroiter dans `Settings`
(`NextcloudCalendar.qml:237-239`).

Précédent retenu pour la minuterie : `clockUpdater` (`Main.qml:990-1000`), un
`Timer` permanent qui **reprogramme son propre `interval`** à chaque déclen-
chement.

### 2.1 API

```
register(cle, proprietaire, rafraichir, horodatage)  // une vue revendique une cle
unregister(cle, proprietaire)
done(cle, ok, message)                // le handler rend la main : obligation
now(cle)                              // force : bouton, geste qui modifie
fresh(cle) -> booleen                 // une mise a jour est-elle due ?
age(cle) -> ms                        // depuis la derniere reussite, -1 si aucune
error(cle) -> string                  // derniere erreur, vide si aucune
signal synced(cle, ok, message)
```

État par clé : `{ attempt: <dernière tentative>, ok: <dernière réussite>, error }`.
Abonnés par clé : une **liste** `{ owner, refresh, stamp }`, le handler retenu
étant le dernier inscrit (la vue la plus proche de l'utilisateur). Une seule
fonction ne suffirait pas : pages de calendrier et widget Événement se
partagent la clé, et le premier inscrit peut être détruit avant les autres.

État par clé : `{ attempt: <dernière tentative>, ok: <dernière réussite>, error }`.

- **Fraîcheur** : `attempt` (pas `ok`). Un succès comme un échec repose
  l'horloge → la règle 4 (« après un échec on attend l'échéance ») et
  l'absence de rafale hors réseau tiennent sans cas particulier.
- **`ok`** ne sert qu'à dire depuis quand la copie date, dans le message.
- **Une clé sans aucune réussite** est toujours due, même en mode « Jamais » :
  sinon une page ajoutée reste désespérément vide.

### 2.2 Une seule synchro à la fois, espacées (règle 5)

Un `Timer` permanent (30 s à vide, `gapMs` = 5 s quand une synchro vient de
finir et que d'autres sont en retard) choisit **une** clé en retard, dans
l'ordre d'enregistrement, et lance son handler. `busy` est vrai tant que
`done()` n'a pas été rappelé. Le moteur ne connaît donc rien du réseau et ne
peut pas lancer deux requêtes lourdes ensemble.

Le projet donne déjà le précédent d'un `Timer` qui change son propre `interval`
(`clockUpdater`, `Main.qml:989-999`).

**Filet de sécurité** : une `Timer` de garde de 40 s (> timeout de 30 s de
`NetworkHelper`) libère `busy` et compte un échec si un handler ne rend jamais
la main. Sans elle, un `onError` non branché sur une page tuerait
silencieusement toutes les synchronisations de l'application.

### 2.3 Ce que devient le code des pages

Pour chaque source, la même opération en trois points :

1. `Component.onCompleted` : `launchermodular.dataSync.register(cle, rafraichir,
   horodatageDuCache)` — l'agenda passe `NextcloudCalendarModel.lastSync`, seul
   horodatage qui survive à un redémarrage.
2. `onVisibleChanged` : **lit le cache et n'envoie rien**. Le rafraîchissement
   automatique part du moteur, jamais de la page.
3. Bouton de rechargement, et gestes qui modifient une donnée : `now(cle)`, qui
   force. Les modèles appelés sont déjà idempotents (`refresh()` appelle
   `startSync()` qui ignore si `syncing`).

Le handler appelle `done()` sur **tous** ses chemins de sortie (succès, erreur,
et erreur réseau). C'est une obligation, pas une option : la garde s'en charge
mais un `done` manquant coûte 40 s de blocage aux autres sources.

### 2.4 Clés

| Clé | Source | Handler | Sortie d'erreur |
|---|---|---|---|
| `nextcloud-calendar` | agenda, partagé par les pages de calendrier **et le widget Événement** | `NextcloudCalendarModel.refresh(60, 180)` | `syncError` du modèle |
| `nextcloud-folders:<href>` | un dossier par page | `fetchFolder(currentPath)` | `errorMessage` de la page |
| `rss` | la liste de flux est globale | `updateFeed()` de la page | `onRequestError` du `CachedHttpRequest` |
| `weather` | le widget météo, qui se rechargeait toutes les 20 min **même caché** (`Weather.qml:70-75`) | `modelWeather.reload()`, `modelWeatherNext.reload()` | `onStatusChanged` du modèle |
| `tvguide:<href>` | un guide par chaîne (`loadXmltv` + `loadM3u`) | `load()` de la page | `onError` de `XmltvHelper` |
| `tvheadend:<url>` | le serveur | `load()` de la page | réponse HTTP vide |

Les durées codées en dur disparaissent au profit de la période globale : **6 h**
pour le cache XMLTV (`TvGuide.qml:213`) et **20 min** pour la météo
(`Weather.qml:71`). C'est le sens de la demande — une seule règle — et dans les
deux cas le réseau fait **moins** souvent qu'aujourd'hui.

**Exclues, et pourquoi** :

- **Notes** (`Notes.qml:25-28`, `notes/Settings.qml:316`) : elles ne se
  synchronisent **que** sur geste explicite de l'utilisateur. Elles satisfont
  donc déjà la règle, et leur ajouter une synchro automatique serait créer un
  envoi de données que personne n'a demandé — l'inverse de l'objet.
- **Kodi** : aucun rafraîchissement périodique de contenu (le JSON-RPC part sur
  action : ouverture d'une instance, bouton, sélection d'une chaîne). Seule son
  **aperçu** est en flux continu, hors périmètre (§6).
- **Todo**, `Calendar.qml` (QtOrganizer), `Music`, `Videos`, `Folders`,
  `Picture`, `Clock`, `Home`, les widgets appels/messages et contacts : aucun
  réseau, rien à ordonner.
- `ContactHelper` (bloquant, local) : hors périmètre, signalé sans changement.
- `qml/Jslibs/Processing/FeedsUpdateWorker.js` : worker **orphelin**, aucun
  appelant. Ni branché ni supprimé ici (hors tâche), noté dans
  `docs/KNOWN_ISSUES.md`.

Deux pages identiques n'ouvrent donc pas deux requêtes : `register` sur une clé
déjà prise remplace le handler (la dernière page vivante tient la clé) et
`unregister` ne l'enlève que si c'est bien le handler de la page qui la tenait.

## 3. Réglage

Bloc `Settings` de `qml/Main.qml` (règle projet 1 : toute propriété lue ou
écrite doit y être déclarée) :

```qml
property int dataRefreshMinutes: 60
```

Une seule propriété nouvelle. La valeur `0` signifie « jamais ».

UI : section « Données à distance » dans `qml/pages/home/Settings.qml`, avec un
`ListItemHeader.ItemSelector` copié du motif existant
(`qml/pages/rss/Settings.qml:309-345`) : 15 min, 30 min, 1 h, 3 h, 6 h, Jamais.
Une ligne explicative, plus un état lisible : « Dernière mise à jour : il y a
… », « Échec : … » — lu par fonction, pas par liaison (§1.5).

Suppression (choix « a » de l'utilisateur) : le bloc `Auto refresh` + période de
`qml/pages/rss/Settings.qml` (environ lignes 250-348) est retiré, et avec lui
`settings.rssAutoRefresh`, `settings.rssRefreshMinutes`, la minuterie maison
`Rss.qml:242-263` (numerotation du jour de la conception) et `scheduleAutoRefresh()`. Les valeurs déjà écrites dans le
fichier de configuration deviennent orphelines, sans lecture : inoffensif, non
migré.

## 4. Persistance (règle 3)

Ce qui devait être conservé l'est déjà, et il n'a pas été jugé utile d'inventer
un cache de plus :

| Source | Cache après redémarrage |
|---|---|
| Agenda Nextcloud | oui (`nextcloudCalendarCacheJson`, avec son horodatage → pas de requête si l'heure n'est pas passée) |
| Notes | oui (base SQLite locale, `NotesModel.qml:281`) |
| Dossiers Nextcloud, flux, guide TV | non : la page s'affiche vide, puis se remplit dès que le moteur la traite |
| Kodi / TvHeadend aperçus | mini-captures, hors périmètre (§6) |

Écrire une persistance pour ces trois-là serait un chantier de même taille que
le portail, avec ses propres pièges (sécurité : ces caches contiennent du
contenu serveur). Il est reporté et listé à part (§8). Les horodatages, eux, ne
sont pas persistés : après un redémarrage le moteur retente une fois, ce qui est
le comportement voulu (l'horloge de l'appareil n'est pas une source de vérité
durable).

## 5. Message après échec (règle 4)

La source garde son affichage d'erreur existant (`calendarError`,
`errorMessage`, bandeaux des modèles) : c'est déjà du texte traduit, le moteur
n'a pas à le redire. Le moteur ajoute, pour les pages qui n'ont rien :

- `error(cle)` et `age(cle)` lus à l'affichage,
- un état « Dernière mise à jour il y a 3 h » sur la page de réglages de Home,
  par source, pour qu'on comprenne sans traces pourquoi une donnée est vieille.

Aucune page n'est vidée par un échec : le code appelant garde ce qu'il a.

## 6. Hors périmètre, assumé

Les pages **Kodi** (`Kodi.qml:128-133`) et **TvHeadend** (`TvHeadend.qml:568-579`)
ne sont **pas** branchées sur le moteur, et c'est assumé. Kodi est une
télécommande : la connexion part du toucher d'une instance, l'état est relu à ce
moment-là et par le bouton de l'en-tête, et rien n'y est stocké qu'une échéance
pourrait tenir en fraîcheur. TvHeadend affiche du **direct** : ses logos sont servis
par le cache d'images du serveur et son minuteur d'une minute ne suit que l'heure
courante, arrêté dès que la page quitte l'écran. Mettre ces deux pages sous une
échéance d'une heure figerait un écran qui n'a rien à copier et détruirait la
fonction. Leur coût reste à mesurer sur l'appareil (`KNOWN_ISSUES.md` à alimenter si
la mesure est mauvaise).

**Correction du 30 décembre.** Ce paragraphe écrivait jusqu'ici que ces aperçus
étaient « des captures d'écran rafraîchies toutes les 3 s par delegate visible » et
citait `Kodi.qml:120-127` et `TvHeadend.qml:113`. Les deux citations désignaient
`openInstance()` et un auxiliaire de requête, et `grabToImage` comme un intervalle
de 3000 **n'existent dans aucun des deux fichiers**, ni aujourd'hui ni au commit où
ce design a été écrit (`git log -S grabToImage -- qml/pages/Kodi.qml` : rien ;
`git show 548a286:qml/pages/TvHeadend.qml` : rien). La conclusion — hors périmètre —
tenait, la raison énoncée était fausse : réécrite sur le code.

`ContactHelper` (bloquant, local) : hors périmètre, signalé sans changement.

## 7. Ce que ce design ne résout pas

Le portail diminue la **fréquence** du travail, pas sa **place** : quand
l'échéance est atteinte, le parsing d'une réponse (agenda 8 mois multi-comptes,
XMLTV complet) se fait toujours sur le fil graphique. Le rendre réellement
non-bloquant demande `WorkerScript`, qui ne voit ni les singletons ni `i18n` :
chantier à part, entrepris seulement si la mesure sur appareil montre un gel à
l'échéance.

## 8. Risques et arbitrages

1. **Un handler qui ne rappelle pas `done()`** bloque les autres sources pendant
   40 s. Compensé par la garde ; chaque branchement est relu à la main.
2. **Aucune synchro en arrière-plan si aucune page de la source n'est vivante**
   (les delegates détruits emportent l'abonnement). Accepté : les pages déjà
   créées restent vivantes (conservation des delegates, `keepAlive`), et le
   moteur traite la clé dans les secondes qui suivent le retour d'une page. Le
   contraire — réveiller un réseau pour une page que personne ne regarde — est
   ce que la demande refuse.
3. **Deux pages identiques** : la dernière vivante tient la clé, donc la
   synchro atterrit sur elle. La page cachée reçoit `synced` et se remplit à sa
   prochaine lecture.
4. **Suppression de l'UI de réglage des flux** : choix assumé de l'utilisateur,
   cohérent avec « une période dans les réglages de Home ».
5. **Chaînes nouvelles** : toutes via `i18n.tr`, `.po` non touchés (Weblate).
6. `docs/ARCHITECTURE.md` §6 sera mis à jour : le moteur devient un élément de
   la structure, et le commentaire faux sur `CachedHttpRequest` sera corrigé.

## 9. Vérifications possibles

Le projet n'a pas de tests automatisés et le CI ne compile pas le QML. Sont
vérifiables ici : `qmllint`, diff relu, passes desktop (une page agenda avec un
faux serveur n'est pas possible sans compte → le desktop prouve le portail et le
réglage, pas le trafic réel). Le reste est à valider sur l'appareil, avec un
compte : le test décisif est **le compteur de requêtes**, pas l'impression
visible. Le branchement TvHeadend ne pourra pas être testé ici faute de serveur.
