# Avancement — Événements du calendrier Nextcloud

Journal des décisions et faits marquants. Le détail des cases est dans
`tasks-calendrier-evenements-nextcloud.md`.

## 2026-12-11 — ouverture du chantier

- Dossier créé sur la liste du mainteneur : bug ajout, clic hors fenêtre,
  refonte Durée (boutons), astérisques + validation, client CalDAV journée
  entière, deux tests.
- Constat code (branche `develop`, `4c840b4`) : la détection journée entière de
  `CalDav.js` (`indexOf("T") < 0` sur la ligne DTSTART) ne peut jamais être
  vraie — « DTSTART » contient un T ; seule la forme `VALUE=DATE` passait. Le
  `DTEND` exclusif n'était jamais réaligné à l'édition.

## 2026-12-11 — implémentation

Faits vérifiés pendant le travail (code lu, commandes lancées) :

- `pages/NextcloudCalendar.qml` **n'est pas** couvert par
  `tools/debug/qml-compile-check.sh` : il utilise le singleton
  `NextcloudCalendarModel`, donc `QQmlComponent` le refuse et la sonde le compte
  en `SKIP`. Sa compilation réelle ne s'observe que par `clickable desktop`.
- Le dialogue affichait déjà un message rouge quand le serveur refusait
  l'écriture, mais ce message était la **dernière ligne d'une `Flickable`** :
  sous le bord quand les champs dépassent la hauteur visible, et sans
  défilement automatique vers lui.
- `toolKit/mocks/caldav-mock.py` accepte n'importe quel en-tête `Basic` (il ne
  vérifie ni l'utilisateur ni le mot de passe — comportement d'outil de
  développement) et répondait 401 **sans** `WWW-Authenticate`. Comme
  `NetworkHelper` ne met les identifiants sur la ligne qu'après un défi
  (`kCredentialsAttribute`, `plugins/NetworkHelper/networkhelper.cpp`), le
  client ne pouvait jamais s'authentifier contre le mock. Le mock envoie
  maintenant le défi.
- Décisions : Durée isolée dans `Duration.js` (`.pragma library`, testable
  hors QML) ; créneau par défaut 60 min (déduit du 09:00→10:00 existant) ;
  journée entière = une journée depuis l'application, les journées multiples
  créées ailleurs restent lues ; à l'édition, « personnalisé » affiché mais
  journée **conservée** si les heures ne bougent pas (`keepsAllDay`) — sinon
  corriger un titre d'anniversaire en ferait un rendez-vous de 24 h ;
  nouvelle infrastructure `tools/tests/` (node, zéro dépendance, hors CI),
  la CI et `.github/workflows/` ne sont pas touchés.

## 2026-12-11 — cause racine du « rien ne se passe » (trouvée sur desktop)

Reproduit d'abord avec le code **d'origine** (`clickable desktop` +
`toolKit/x11/xact.py`) : le clic sur le `+` de l'en-tête ne déclenche rien,
alors que le reload du même en-tête, lui, déclenche bien un REPORT. Le câblage
du dialogue n'était donc jamais en cause : le problème est dans le shell.

Diagnostic instrumenté (journal de l'application) :

- `MouseArea onClicked` du delegate : **déclenché** (`DBG header action New
  event`) ;
- `typeof modelData.action` → `undefined` alors que `Object.keys(modelData)`
  contient bien `action` : **le modèle du `Repeater` convertit les objets du
  contrat en `QVariantMap`, et un membre fonction y devient `undefined`** ;
- `typeof launchermodular.currentPageActions[index].action` → `function` :
  la lecture directe de la propriété `var` rend la closure intacte ;
- appeler cette lecture directe ouvre le dialogue (journal + capture).

Fix : le delegate de `Main.qml` relit chaque entrée dans
`launchermodular.currentPageActions[index]` au lieu de `modelData`, pour
l'icône, le libellé, `enabled`, les touches et le clic. Le contrat des pages
(`{ icon|text, name, action }`) est inchangé. Le défaut frappait **toutes** les
`headerActions` de **toutes** les pages (Notes, Rss, Kodi, TvGuide…), pas
seulement le calendrier — c'est pour lui que le bug a été signalé.

## 2026-12-11 — validation desktop (cycle complet contre le mock)

`clickable desktop` (framework `ubuntu-touch-24.04-1.x`) + mock écoutant
`127.0.0.1` **et** `172.17.0.1` (le loopback de l'hôte n'est pas joignable
depuis le conteneur ; le profil desktop pointe maintenant sur l'adresse pont).
Le mock sert depuis lors deux événements : un timé du 11 (14:00Z) et une
journée entière `VALUE=DATE` du 12.

Prouvé sur desktop (captures dans `/tmp/opencode`, journal du mock) :

- `+` → dialogue « New event » : astérisques `Titre *` / `Durée *`, six
  pastilles, **60 min préchoisie**, lignes date/heure absentes ;
- pastille « Custom » → les deux lignes date/heure apparaissent ; en édition
  d'un événement existant, « Custom » est imposé ;
- titre vide + Save → « The title is required » en rouge **au-dessus des
  boutons**, dialogue reste ouvert (deux pressions, même comportement) ;
- clic hors du dialogue → il **reste ouvert** ;
- création : PUT `If-None-Match: *` → 201 (`DTSTART:20261211T080000Z` pour
  09:00 local, conversion UTC correcte), refresh automatique, l'événement
  apparaît en mois et en jour ;
- édition du timé : lignes 09:00 et 10:00 visibles, PUT `If-Match: "stored-…"`,
  UID conservé, 201, refresh ;
- journée entière lue du serveur : chip « All day » en vue jour ; édition :
  12/12 00:00 → 12/12 23:59 (dernier jour inclusif affiché), et Save sans
  toucher aux heures → PUT toujours `DTSTART;VALUE=DATE:20261212 /
  DTEND;VALUE=DATE:20261213` (`keepsAllDay` prouvé sur le corps de la requête) ;
- authentification de bout en bout contre le mock (401 + défi, puis requêtes
  `Basic` abouties) — la correction du mock était nécessaire pour observer
  cela.

Corrigé au passage,发现的 pendant cette validation : la ligne « Fin » du mode
personnalisé était **rognée par un plafond fixe `gu(36)`** de la `Flickable`
— le même défaut « sous le bord » que le message d'erreur. La hauteur suit
désormais l'espace fenêtre (`Screen.height`, plafonné au contenu, minimum
`gu(24)`), le reste restant scrollable.

## 2026-12-11 — second bug de synchro, trouvé sur le Nextcloud réel du mainteneur

Signalé après la livraison : compte `david` sur `https://cgdk.ovh/nextcloud`
configuré, mais « Synchronisation… » ne finit jamais, ou la page demande de
configurer le compte. Diagnostic desktop avec l'instrumentation temporaire
(retirée depuis) :

- le profil contenait bien le compte (`url`, `user`, mot de passe `enc:v1:`),
  la troncature de `/remote.php/dav` dans le champ est le comportement prévu
  (`baseUrl` le rajoute) ;
- `expandAccounts` (page, réglages, widget Event) écartait tout compte sans
  calendrier choisi **et** sans `href` — l'état exact d'un compte qui vient
  d'être saisi : le modèle ne recevait donc jamais de compte, `refresh()`
  sortait tôt, zéro requête émise, zéro journal ;
- le modèle savait pourtant faire (PROPFIND puis premier calendrier) : le
  chemin était simplement injoignable.

Fix : un compte sans calendrier choisi reste dans la liste, `href` vide
compris, et le modèle liste ses calendriers à la première synchro. Prouvé sur
desktop **contre le vrai serveur** : PROPFIND 207 après défi d'authentification,
calendrier `dcosse` retenu, REPORT 207, événements affichés. Le serveur, le
TLS, le défi 401 et le conteneur étaient hors de cause (vérifiés avant).

À discuter plus tard : l'`href` choisi par PROPFIND n'est pas persisté (une
requête de liste de plus à chaque affichage de page) — choix minimal, le
sélectionner dans les réglages le fige.

Non prouvé sur desktop, à reprendre sur l'appareil :

- le clic synthétique n'a jamais fait réagir le « Supprimer » du dialogue de
  confirmation (le dialogue s'affiche, sa wiring est du code inchangé, et le
  DELETE partage le chemin HTTP des PUT prouvés) — cycle suppression à
  refaire à la main ;
- le clavier synthétique perd des frappes et les captures X11 sous Xwayland
  sont parfois périmées d'un écran : garder un doute systématique sur une
  capture figée, forcer un resize avant de conclure ;
- rendu dans une traduction longue, thème d'icônes du device, tactile réel.

## 2026-12-12 — troisième tour : « Loading the calendars… » sans fin

Après le fix `expandAccounts`, la page synchronise (PROPFIND 207, REPORT 207,
événements affichés) mais les réglages restaient bloqués sur « Loading the
calendars… » (capture du mainteneur), comme la page l'avait été sur
« Synchronisation… ». Reproduit puis expliqué :

- la chaîne est saine : sur desktop instrumenté, « Load calendars » sur le
  vrai serveur répond **11 calendar(s) found** et la page affiche les
  événements — le compte, le mot de passe déchiffré, le sous-chemin
  `/nextcloud` et le défi 401 fonctionnent ;
- l'état bloqué correspond à une requête **émise mais jamais terminée** :
  `NetworkHelper` n'avait aucun délai maximal, donc une connexion gelée
  (veille du PC, Wi-Fi coupé, NAT expiré) laissait le `QNetworkReply` en
  attente indéfiniment — aucun `requestFinished`, donc aucun message, aucune
  erreur, le libellé « Loading… » restant affiché pour toujours. C'est
  cohérent avec le symptôme initial (page figée sur « Synchronisation… »,
  connexions TCP qui tournent, zéro journal).

Fix : délai maximal de 30 s par requête dans `sendRequest` (QTimer enfant du
reply ; l'abandon passe par le gestionnaire `finished` existant et remonte en
statut 0). Côté QML, le statut 0 n'affiche plus « HTTP 0 » mais « Le serveur
n'a pas répondu (délai dépassé ou erreur de connexion) », et les réglages
distinguent une liste vide d'un serveur muet (`lastError` en rouge) au lieu
d'annoncer « No calendar found ».

À valider sur l'appareil : mêmes points que ci-dessus, plus le comportement
réel en veille/perte de réseau (le timeout doit rendre la main en 30 s).
