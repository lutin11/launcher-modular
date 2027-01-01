# Design — Événements du calendrier Nextcloud

Périmètre : dialogue de création/modification d'un événement
(`qml/pages/NextcloudCalendar.qml`), logique de durée
(`qml/pages/nextcloudcalendar/Duration.js`), client CalDAV
(`qml/pages/nextcloudcalendar/CalDav.js`), tests (`tools/tests/`).

État d'avancement réel : `tasks-calendrier-evenements-nextcloud.md` ;
décisions : `avancement-calendrier-evenements-nextcloud.md`.

## 1. Bug « rien ne se passe » à l'ajout

Ce qui a été **vérifié à la lecture** (branche `develop`, `4c840b4`) : le
câblage est complet et cohérent — `headerActions` (`icon: "add"`, même nom que
`Notes.qml`, donc icône rendue) → `openNewEvent()` → `saveEvent()` →
`NextcloudCalendarModel.createEventIn()` → PUT via `NetworkHelper`, et le rappel
`done(success, code)` affichait déjà un message rouge quand le serveur refuse.
La lecture seule laissait donc le doute ; **l'exécution desktop a tranché**
(avancement, § « cause racine ») : le clic du `+` partait bien, mais le
`Repeater` de l'en-tête dans `Main.qml` passe les entrées de `headerActions`
en `QVariantMap`, où le membre `action` devient `undefined` — l'appel ne
partait jamais. Le delegate relit désormais chaque entrée dans
`launchermodular.currentPageActions[index]` (une propriété `var` rend les
valeurs JavaScript intactes). Le contrat des pages est inchangé, et le même
défaut frappait les `headerActions` de toutes les pages.

Quatre défauts réels, qui produisaient « rien ne se passe » ou le rendaient
inévitable, sont corrigés :

1. **La raison d'un échec était hors de l'écran.** Le message d'erreur était la
   dernière ligne d'une `Flickable` bornée. Quand les champs dépassent la
   hauteur visible (mode personnalisé, clavier ouvert, écran étroit), le texte
   apparaît sous le bord sans que la vue y soit amenée : l'utilisateur appuie
   sur Enregistrer, la validation refuse, et l'écran ne montre aucun changement.
   Le message est déplacé **hors de la zone défilante**, juste au-dessus des
   boutons, et affiché seulement quand il y a un texte. Le dialogue reste
   ouvert à tout échec (validation ou serveur) : il dit maintenant pourquoi.
2. **Un clic hors du dialogue jetait la saisie** (`__closeOnDismissAreaPress:
   true`). Mis à `false` : seuls Annuler, Enregistrer (en cas de succès) et
   Suppriment ferment le dialogue.
3. **Le combinat des champs dépendait du moteur.** `parseDateTime` faisait
   `new Date("yyyy-MM-ddTHH:mm:00")`, forme sans décalage horaire dont
   l'interprétation (UTC ou locale) varie selon l'implémentation ; un refus de
   parser donnait le message invisible du point 1. Les champs sont désormais
   combinés avec le constructeur local `Date` (`new Date(a, m-1, j, h, min)`),
   et les heures/minutes invalides sont refusées explicitement.

Outil : `toolKit/mocks/caldav-mock.py` répondait 401 **sans** en-tête
`WWW-Authenticate`. Or `NetworkHelper` ne met jamais les identifiants sur la
ligne avant d'avoir été interrogé (`kCredentialsAttribute`) : sans défi, aucune
authentification possible contre le serveur de test, donc aucun aller-retour
création ne pouvait être observé sur desktop. Le mock envoie maintenant le défi
comme un vrai Nextcloud (comportement vérifié avec `curl`).

Reste à valider sur l'appareil : si l'ajout échoue encore, le dialogue affichera
la raison (message du serveur, code HTTP), ce qui ouvre le diagnostic réel
(compte, calendrier destinataire, droits).

## 2. Fermeture involontaire

`eventDialog` : `__closeOnDismissAreaPress: false`. Le sélecteur de date garde
son comportement (un clic sur un jour le ferme, un clic dehors aussi) : il ne
contient aucune saisie.

## 3. Partie « Durée » : une série de petits boutons

### 3.1 Logique pure : `qml/pages/nextcloudcalendar/Duration.js`

Nouvelle bibliothèque `.pragma library`, fonctions pures, même convention que
`CalDav.js` (testable hors QML). La page garde l'état, la bibliothèque calcule.

| Nom | Rôle |
|---|---|
| `PRESET_MINUTES` | `[30, 60, 90, 120]`, les durées offertes |
| `DEFAULT_MINUTES` | `60`, le créneau préchoisi en création (l'heure que la page mettait déjà : 09:00 → 10:00) |
| `EDIT_MODE` | `"custom"`, le mode affiché en édition d'un événement existant |
| `ALL_DAY_START_TIME` / `ALL_DAY_END_TIME` | `00:00` / `23:59`, les heures affichées pour une journée |
| `isChoice(choice)` | le choix est-il applicable (journée, personnalisé, un preset) |
| `initialChoice(isEditing)` | création → `DEFAULT_MINUTES` ; édition → `EDIT_MODE` |
| `applyChoice(choice, start)` | `{ start, end, allDay }`, ou `null` en « personnalisé » (les champs restent seuls maîtres) |
| `displayTimes(start, end, allDay)` | ce que montrent les champs : une journée est stockée à fin exclusive, affichée sur son propre jour |
| `keepsAllDay(wasAllDay, startTime, endTime)` | une journée éditée en « personnalisé » reste une journée tant que les heures n'ont pas été touchées |
| `exclusiveEnd(date)` | le lendemain à minuit, la forme `VALUE=DATE` de RFC 5545 |

### 3.2 UI (`eventDialog`)

- Rangée « Durée * » : six pastilles dans un `Flow` — Journée entière, 30 min,
  60 min, 90 min, 120 min, Personnalisé. Même langage visuel que les boutons de
  mode Jour/Semaine/Mois/Année de la page (fond `#E95420` et encre blanche pour
  le choix actif, encre à 14 % sinon), rayon de pilule, `Accessible.name`,
  `activeFocusOnTab` et activation clavier avec l'anneau `FocusFrame`.
- Les lignes date + heure début et fin ne sont visibles qu'en « personnalisé » ;
  le switch « All day » et `applyAllDay` disparaissent (la pastille les
  remplace), et l'import `QtQuick.Controls 2.2` devenu inutile est retiré.
- `setDurationChoice(choice)` mémorise le choix et recalcule les quatre champs
  par `applyChoice` : un aller-retour dans les pastilles garde des champs
  cohérents, y compris après « Journée entière » (début ramené à minuit).
- `openNewEvent()` applique le créneau par défaut au jour regardé à 09:00 ;
  `openEvent()` force « personnalisé » (règle du mainteneur) ; la hauteur de la
  zone défilante suit le nombre de rangées, pour ne pas laisser de vide quand
  les champs sont masqués.

### 3.3 Astérisques et validation

- Libellés « Titre * » et « Durée * », l'astérisque **hors** de la chaîne
  traduite, pas de HTML ; le placeholder du titre est conservé.
- `saveEvent()` valide dans l'ordre des astérisques : titre non vide, puis
  choix de durée applicable (`Duration.isChoice`), puis date/heure valides,
  puis fin après début. Chaque refus écrit `eventError` (visible, §1) et laisse
  le dialogue ouvert.

## 4. Client CalDAV journée entière (`CalDav.js`)

- `isAllDayValue(value)` : une valeur de `DTSTART` à 8 chiffres est une journée,
  avec ou sans le paramètre `VALUE=DATE` (les deux formes sont conformes).
  Remplace `dtstartLine.indexOf("T") < 0`, qui ne pouvait jamais être vrai — le
  nom « DTSTART » contient un T.
- Défauts quand ni fin ni durée ne sont donnés : lendemain à minuit (exclusive)
  pour une journée, une heure pour un événement timé.
- `parseDurationMillis(value)` lit `DURATION` (`P…` / `PT…`, signe compris) ;
  les années et mois, sans longueur fixe, sont refusés plutôt que devinés.
- `buildEventIcs` ne peut plus écrire un `DTEND;VALUE=DATE` qui annule le jour
  de départ : le plus petit `DTEND` accepté est la date suivante. Une fin plus
  loin (journée multiple) est conservée.
- Page : à l'édition, les champs montrent le **dernier jour inclusif**
  (`displayTimes`), et `keepsAllDay` empêche qu'un enregistrement en
  « personnalisé » transforme une journée en rendez-vous de 24 h — sinon
  corriger une faute de titre dans un anniversaire le rendrait timé pour tous
  les autres clients, à l'encontre du point 5 du besoin.

## 5. Tests

`tools/tests/` (node sur l'hôte, zéro dépendance, hors application) :

- `run.mjs` — exécute les `*.test.mjs`, un résumé `n/n tests passent`, `exit 1`
  si un test échoue ; un filtre sur le nom de fichier est possible ;
- `harnais.mjs` — `loadLibrary(chemin, noms)` : lit une bibliothèque
  `.pragma library`, retire le pragma, rend les fonctions demandées ;
- `caldav.test.mjs` — journée entière sous les deux formes serveur, sans `DTEND`
  ni `DURATION`, avec `DURATION`, passage de fin de mois, événements timés
  (non-régression), aller simple écriture → lecture, `DTEND` exclusif défensif,
  lecture de `DURATION` ;
- `duration.test.mjs` — créneau par défaut (60 min) et ce qu'il produit dès
  l'ouverture, presets, journée exclusive et passage de mois, « personnalisé »
  passe-plat, choix et départs invalides, affichage d'une journée, aller-retour
  édition → enregistrement d'une journée, cohérence `displayTimes` ↔
  `keepsAllDay`.

La CI n'est pas modifiée : elle continue de ne faire que compiler.

## 6. Fichiers touchés

| Fichier | Changement |
|---|---|
| `qml/Main.qml` | delegate `headerActions` : relire l'action dans `currentPageActions[index]`, pas `modelData` (fonction perdue par la conversion du modèle) |
| `qml/pages/NextcloudCalendar.qml` | Durée en pastilles, astérisques + validation, dismiss, message d'erreur visible, parsing local, édition d'une journée, hauteur de `Flickable` sur l'espace fenêtre |
| `qml/pages/nextcloudcalendar/Duration.js` | nouveau (logique pure de la Durée) |
| `qml/pages/nextcloudcalendar/CalDav.js` | `isAllDayValue`, `parseDurationMillis`, `DTEND` exclusif |
| `tools/tests/run.mjs`, `harnais.mjs`, `caldav.test.mjs`, `duration.test.mjs` | nouveaux |
| `toolKit/mocks/caldav-mock.py` | défi `WWW-Authenticate` sur 401 |
| `docs/ARCHITECTURE.md`, `toolKit/docs/DEBUG_README.md` | Durée + bibliothèques pures + tests + invariant `DTEND` |
| `docs/UI_VALIDATION.md` | recochée dans le rapport de livraison |

## 7. Choix assumés

- « Journée entière » = **une** journée depuis l'application. La lecture et la
  vue des journées multiples créées ailleurs restent supportées.
- Le créneau par défaut est 60 min (comportement existant de la page).
- Le texte des pastilles est construit hors traduction (`choice + " " +
  i18n.tr("min")`) : une chaîne par durée aurait multiplié les entrées pour un
  mot ; à revoir si un traducteur signale que l'ordre est faux dans sa langue.

## 8. Ce qui reste à prouver

- Exécution desktop avec le mock (cycle créer → voir → modifier → supprimer) :
  `pages/NextcloudCalendar.qml` est **hors de portée** de
  `tools/debug/qml-compile-check.sh` (il utilise un singleton, `SKIP`), donc sa
  compilation réelle n'est vérifiée que par `clickable desktop` ;
- captures et clics réels (§2 et §8 de `docs/UI_VALIDATION.md`) ;
- écriture (création, modification, suppression) sur un vrai Nextcloud : seule
  la **lecture** y est prouvée (voir plus bas), le cycle d'écriture n'a été
  déroulé que contre le mock.

Lecture sur un vrai Nextcloud : faite sur l'installation du mainteneur
(`cgdk.ovh`, sous-chemin `/nextcloud`) — PROPFIND 207 après défi 401, premier
calendrier retenu, REPORT 207, événements affichés, et « Load calendars » des
réglages répond « 11 calendar(s) found ». La relecture par un autre client
reste à faire.

## 9. Une réponse qui n'arrive jamais

Un `QNetworkReply` qui ne se termine pas (connexion gelée : veille du client,
NAT expiré, réseau coupé) n'émet aucun signal : les libellés « Synchronisation… »
et « Loading the calendars… » restaient affichés indéfiniment, sans erreur et
sans journal — c'était exactement le blocage observé.

Choix : `NetworkHelper.sendRequest` arme un `QTimer` de 30 s, enfant du reply,
qui appelle `abort()`. L'abandon passe par le gestionnaire `finished` existant
et remonte le statut 0 ; le QML transforme ce 0 en « Le serveur n'a pas répondu
(délai dépassé ou erreur de connexion) » au lieu d'un « HTTP 0 » technique. Les
réglages, eux, ne confondent plus un serveur muet avec un compte sans
calendrier (`lastError` en rouge).

Pourquoi le plugin et pas le QML : c'est le seul endroit qui voit le cycle de
vie de la requête, et le correctif profite à tous les appelants (`Rss`,
TVHeadend, Kodi, notes Nextcloud).
