# Avancement — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · `specifications-page-aujourdhui.md` ·
`design-page-aujourdhui.md` · `tasks-page-aujourdhui.md`

Ce fichier est le journal du chantier : les décisions du mainteneur et les faits
mesurés, datés, dans l'ordre. Il ne résume pas le design.

## 29 décembre 2026 — ouverture et décisions du mainteneur

Le mainteneur a répondu sur les quatre points posés à l'ouverture :

1. **Gérer les abonnements dans la page de réglages de la page d'Aujourd'hui.**
   Compris ainsi : les réglages de la page sont **le lieu où l'utilisateur choisit
   ce que la page affiche** — quelles sections, et parmi quelles origines. D'où
   le §4 des specifications et le §5 du design : la page a ses propres réglages
   (`qml/pages/today/Settings.qml`). Ils ne déplacent pas ceux des autres pages,
   ils **sélectionnent**.
   **À dire avant de coder** : « gérer les abonnements » ne peut pas vouloir dire
   que la page **crée** des comptes — elle n'a ni l'écran ni le droit d'écrire
   dans la configuration d'une autre page (spec §3.5). Ce qu'elle peut faire :
   présenter ce qui existe déjà, cocher ce qui est affiché, et renvoyer vers les
   réglages concernés pour ce qui n'existe pas encore. Si l'attente est plutôt de
   créer un compte Nextcloud depuis cette page, c'est une autre fonctionnalité,
   plus large.
2. **L'affichage des éléments (Agenda, Météo, appels, messages, favoris) doit
   être optionnel.** Acté : un booléen par section, par défaut affiché (§5 du
   design). Il ne reste sur ce point que **Q2** : une section masquée doit-elle
   continuer à se rafraîchir ? Position proposée : **non** (ne pas consommer pour
   une section que personne ne lit), sauf si le mainteneur veut la section
   immédiatement à jour à la réouverture.
3. **Agenda : choisir parmi les agendas d'Ubuntu Touch et ceux de la page
   Nextcloud Calendar.** Acté, et c'est déjà ce que fait le widget Agenda de
   l'accueil (`qml/widgets/Event.qml` fusionne les deux moitiés). Deux faits du
   code, vérifiés le 29 décembre, en découlent et **ouvrent Q5** :
   - la sélection des agendas **du téléphone** est un réglage existant et
     **unique** (`Main.qml:949 selectedCalendarIds`), utilisé par le widget de
     l'accueil (le filtre vit depuis M2 dans `qml/components/AgendaFeed.qml:51`) :
     cocher dans les réglages d'Aujourd'hui changerait donc aussi le widget ;
   - la sélection côté **Nextcloud n'existe pas** : le modèle travaille sur un
     `href` par entrée configurée, il n'y a rien à cocher aujourd'hui.
   **Q5** (design §10) demande laquelle des deux sémantiques est voulue, avec la
   position proposée : sélection **commune** au lanceur, annoncée comme telle
   dans les réglages, plutôt qu'une copie propre à la page qui divergerait du
   widget.
4. **Le reste de la page** (Météo, appels et messages, favoris) reste soumis à
   **Q1** (ordre des sections), **Q3** (état « journée vide ») et, pour le
   Nextcloud, à la question de savoir si le filtre s'applique dans le modèle
   (donc aussi à la page Calendrier) ou seulement dans la page.

## 29 décembre 2026 — une note du design `refacto-qualite` est inexacte

`docs/work/refacto-qualite/design-refacto-qualite.md` §11.3 notait le
27 décembre qu'un profil « Aujourd'hui » sans page calendrier montrerait un
agenda vide, au motif que `NextcloudCalendarModel` ne se configure que quand une
page calendrier l'appelle. **C'est inexact** : `qml/widgets/Event.qml`, qui est
un widget de l'accueil et non une page, appelle `configureAccounts(list)`
(`:197`), s'abonne à `calendarKey` (`:201`), et le fait dès
`Component.onCompleted` (`:214`). Une vue sans page calendrier peut donc
configurer le modèle et s'inscrire — c'est ce qui rend M2 possible sans toucher
à la persistance. Le §11.3 sera corrigé au lot M2.

Ce que le widget ne prouve pas : ce qui se passe quand **deux** vues appellent
`configureAccounts` avec des listes différentes (la page Aujourd'hui et la page
Calendrier Nextcloud). C'est la tâche M2.3, et c'est le vrai risque de la
fusion.

## 29 décembre 2026 — comment se fera la validation appareil de cette page

Mesuré le 29 décembre sur le téléphone du mainteneur (`72acb974`, 24.04), en
préparant les validations de `refacto-qualite` :

- **capture d'écran possible, mais seulement avec un réglage du chargeur** :
  `mirscreencast` seul échoue (`Failed to load hybris linker … cannot allocate
  memory in static TLS block`), `/system/bin/screencap` échoue
  (`libandroidicu.so not found`), `/dev/fb0` n'existe pas. **Marche** (mesuré le
  29 décembre dans le lot M1.6) :
  `GLIBC_TUNABLES=glibc.rtld.optional_static_tls=1048576 mirscreencast -m
  /run/mir_socket -n 1 -f /tmp/devshot.rgba`, qui rend 1080×2400 en RGBA brut
  (`--query` confirme taille et colorspace) ; la recette est dans
  `docs/UI_VALIDATION.md`. **Ce que la capture ne rend pas** : un aperçu reçu
  par messagerie est redimensionné sans rapport constant, donc les coordonnées
  lues à l'œil sur cet aperçu sont fausses — mesurer les cibles dans le fichier.
  La validation appareil garde donc le journal, le fichier de profil et SQL comme
  preuves principales, la capture comme confirmation ;
- **un device `uinput` branché pendant que l'application tourne ne lui parvient
  pas** : le composeur le voit (`Input device added: … TouchScreen`) mais
  l'application imprime, à chaque geste, `QObject: Cannot create children for a
  parent that is in a different thread. (Parent is QInputInfoManagerMir …)` et ne
  reçoit rien. **Méthode qui marche** : créer le device, le **garder vivant**
  (helper `/tmp/keep_touch.py` sur l'appareil, file d'attente `/tmp/inject.q`),
  puis démarrer l'application, qui l'énumère à son démarrage ;
- **sur Guide TV et TVHeadend, un glissement horizontal pris au milieu de
  l'écran ne change pas de page** : il est avalé par la grille (`Flickable` en
  `HorizontalFlick`, `qml/pages/TvGuide.qml:1015`, `qml/pages/TvHeadend.qml:686`).
  Un geste qui part de la colonne des chaînes (x ≈ 120) atteint le pager. Consigné
  au point **J** de `docs/UX_ROADMAP.md` : ce n'est pas un défaut de cette page-ci,
  mais cela conditionne toute validation qui traverse la Guide TV.

Ces trois faits ont coûté la première heure de validation appareil du
29 décembre ; ils sont écrits ici pour ne pas la reperdre.

## État à la fin du 29 décembre 2026

| Élément | État |
|---|---|
| Documentation (4 fichiers) | ouverte |
| Code | **M1 fait** (source météo partagée) ; M2, M3, M4 **aucun** |
| Décisions attendues | **Q5** (sélection d'agendas commune ou propre à la page) ; **Q1** ordre des sections ; **Q2** rafraîchir une section masquée ; **Q3** état « journée vide » ; **Q4** filtre Nextcloud dans le modèle ou dans la page |
| Mesure bloquante pour l'échelle horaire | **M0.3** : fuseau des attributs `from` de la réponse forecast (design §7). Sans elle, les créneaux s'affichent sans heure |
| Prérequis technique | **M1 fait** : la source météo partagée `qml/helpers/WeatherSource.qml` tient les deux modèles (`:194`, `:209`) et l'unique abonnement (`:95`) ; une vue ne fait que s'y `attach` (`:61`) |

## M1 — La source météo partagée (29 décembre)

**Ce qui a été écrit.** Trois fichiers :

- **`qml/helpers/WeatherSource.qml`** (nouveau) — un `Item` non visuel possédant
  les deux `XmlListModel` et le `Connections` du moteur. Il expose
  `attach(view)` / `detach(view)` et `enroll()` / `leave()`. Les règles sont dans
  `qml/helpers/WeatherRules.js` (`.pragma library`) : `endpoint(ville, modeDemo)`,
  `language(locale)`, `modelSource(attachee, ville, modeDemo)` — **une vue qui
  n'est pas attachée n'a pas de source**, et `attachView` ne recharge que si la
  source est prête et configurée.
- `qml/widgets/Weather.qml` réduite à une vue : plus de modèles, plus
  d'abonnement, plus de règles ; elle s'`attach` à l'arrivée, se `detach` au
  départ (`Component.onDestruction`) et lit `launchermodular.weatherSource`.
- `qml/Main.qml` instancie la source sous le nom `weatherSource` à côté de
  `snapshotStore`.

**L'écart au design §3, assumé.** La source n'est pas derrière un `Loader` :
un `Loader` ne peut pas conditionner son activité à « une vue est attachée »
puisque c'est la source qui compte les attaches. Ce qui protégeait le réseau est
à la place la **source vide** des modèles, garantie par `WeatherRules.modelSource`
et vérifiée par test. La source instanciée coûte un `Item` et deux modèles vides.

**Ce que le code garantit, et comment c'est prouvé.**

| Ce qui doit rester vrai | Preuve |
|---|---|
| La source ne charge rien tant qu'aucune vue n'est attachée | `tools/tests/weatherrules.test.mjs` (8 tests) : `modelSource` renvoie `""` non attaché, sur une ville configurée comme en démo |
| L'URL construite n'a pas changé d'un caractère | même test : l'expression inline d'avant le lot est recopiée dans le test et comparée sur une matrice de villes, unités et locales |
| La langue n'a pas changé | même test (`language("fr_FR")` → `fr`, locales vides et mal formées) |
| Deux `attach` d'une même vue ne comptent pas double ; un `detach` vue absente ne fait rien | même test ; les règles manipulent une **liste** de vues, pas un compteur |
| Une vue qui s'attache alors que la source n'est pas prête ne déclenche aucune requête | même test (`attachView` renvoie `false`) |
| Le widget reste le **seul** abonné à `weatherKey` | `dataSync.register` n'apparaît qu'à `qml/helpers/WeatherSource.qml:95` pour cette clé (les autres enregistrements portent `calendarKey` ou une clé de page) ; vérifié au journal sur le conteneur de démonstration : une seule ligne `DataSync: subscription weather`, puis `plus aucun abonne pour weather, cle rendue` quand le widget est caché |

**Ce qui a été réellement couru.**

| Commande | Cible | Résultat |
|---|---|---|
| `node tools/tests/run.mjs` | JS d'exécution + les 8 tests météo | **153 / 153** |
| `sh tools/debug/connections-syntax-check.sh` | le dépôt | 0 gestionnaire en `function onX()` |
| `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64` | 24.04 / x86_64 | **rc = 0** |
| `CLICKABLE_FRAMEWORK=ubuntu-sdk-20.04 clickable build --arch amd64` | 20.04 / x86_64 | **rc = 0** |
| `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch arm64` | 24.04 / bras du téléphone | **rc = 0** |
| `tools/debug/qml-compile-check.sh` (image 24.04 par défaut) | QML compilé, imports résolus | **90 fichiers / 0 erreur**, dont `helpers/WeatherSource.qml` |
| `QML_PROBE_IMAGE=clickable/amd64-20.04-amd64 bash tools/debug/qml-compile-check.sh` | même contrôle sur l'autre image | **90 fichiers / 0 erreur** |

Le nom de l'image de sonde n'est pas un détail : lancé avec
`QML_PROBE_IMAGE=clickable/amd64-24.04-amd64` (nom inventé), le contrôle a rendu
« 0 fichier compilent / 10 ne compilent pas » et `rc = 1`. Il échoue donc bruyamment
plutôt que de rendre un vert de complaisance, mais il faut lire le nom de l'image
dans l'en-tête du script (`clickable/amd64-ut24.04-1.x-amd64`).
| `sh tools/debug/doc-line-check.sh` | 598 références | 0 erreur |
| `python3 tools/debug/doc-line-drift.py` | citations déplacées par le lot | appliqué ; trois citations du chantier clos exemptées avec raison, une réécrite à la main |
| conteneur `lm-demo` (Qt 5.15.13) | scénario `04-weather` du toolkit de démo, puis jeu manuel | voir ci-dessous |

**Le widget validé à l'écran (24.04, conteneur de démonstration, faux service
OpenWeatherMap).** Le scénario `04-weather` n'a pas été cru sur parole : il part
d'un profil déjà guidé, il a donc été rejoué à la main sur un profil remis à zero.

| Attente | Résultat |
|---|---|
| Météo activée sans ville ni clé → « pas encore configurée », aucune requête | ✓ (capture `meteo-attend-reglage`) |
| Clé saisie (mot de passe chiffré au journal : `apiOpenWeatherMap=enc:v1:…`) → la ville, l'icône et la température apparaissent | ✓ (capture `meteo-regle`) |
| Appui sur le widget → le détail vent / humidité / direction s'affiche | ✓ (capture `meteo-detail`, même disposition qu'avant le lot) |
| Le journal ne montre **qu'un seul** abonné météo | ✓ `DataSync: subscription weather` : 1 occurrence |
| Cacher le widget rend la clé | ✓ `DataSync: plus aucun abonne pour weather, cle rendue` |

**Reste à valider sur l'appareil.** Que le rafraîchissement à la période du
moteur touche bien la vue : la section « Remote data » des réglages de l'accueil
a bien rendu `Weather: 1 minutes ago` (l'horodatage de la clé voyage avec la
réponse), mais le conteneur n'a pas tourné jusqu'à l'échéance suivante. Et le
même parcours sous 20.04, qui n'est pas l'image du téléphone du mainteneur.



## 29 décembre 2026 — M1.6, la source météo partagée sur l'appareil

Appareil `72acb974` (24.04, Qt 5.15, `debugLoggingEnabled=true`), paquet
`launchermodular.lut11_2.5.0_arm64.click` construit depuis l'arbre du lot M1 et
installé avec `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable` (le paquet
est poussé, désinstallé, réinstallé, puis lancé ; **l'échec affiché à la fin,
`ADB_COMMAND_FAILED`, vient du lanceur adb**, pas de l'application : le wrapper
`lomiri-app-launch` rend la main en criant `Lost our connection with the
registry` alors que le processus tourne — vérifié par `pidof`). Relancée depuis
une session adb avec `XDG_RUNTIME_DIR=/run/user/32011`, l'application démarre
normalement.

**Ce qui est vérifié sur l'appareil.**

| Attente | Comment | Résultat |
|---|---|---|
| Le widget rendu avec des données réelles (ville, icône, température) | capture d'écran (recette `docs/UI_VALIDATION.md`) | ✓ « Nantes », nuages, température, à la place du widget |
| Une exécution = **un seul** abonné à `weatherKey` | journal, quatre demarrages (`74097`, `75584`, `77443`, `78646`) | ✓ un seul `DataSync: subscription weather` par pid, jamais un second |
| Installation **sans** météo = aucune demande au service | `widgetVisibleWeather=false` (fichier de profil sauvegardé avant, `true` restauré après), redémarrage (`76806`) | ✓ **zéro** ligne météo dans le journal pour ce pid, et rien d'autre à retirer : sans abonné il n'y a pas de clé |
| Aucune erreur QML introduite | journal des quatre demarrages, filtre `is not defined\|TypeError\|Cannot assign\|ReferenceError` | ✓ aucune ligne |

**Ce qui n'est pas vérifié sur l'appareil, et pourquoi.**

- **le détachement à chaud** (masquer le widget alors que l'application tourne →
  `plus aucun abonne pour weather, cle rendue`) n'a pas pu être déclenché ici :
  la page Accueil est `keepAlive` (`qml/Main.qml:1821`), donc s'éloigner de
  l'accueil ne détruit pas le widget — vérifié, trois changements de page ne
  rendent aucune ligne de rendu de clé. Il reste donc la page de réglages, et je
  n'ai pas placé le tap sur l'interrupteur « Météo » avec certitude (voir plus
  bas le piège des aperçus). **Ce chemin reste validé sur le conteneur de
  démonstration 24.04**, avec le même QML ;
- **le rafraîchissement à l'échéance du moteur** sur l'appareil : la période est
  de trois heures, l'appareil n'a pas tourné jusque-là ;
- **le détail vent / humidité après un appui** sur le widget : non retenté sur
  l'appareil (validé sur le conteneur). **Correction d'une lecture fausse tenue
  plus haut dans ce journal** : les premières captures envoyées depuis le
  téléphone montraient une autre fenêtre par-dessus le lanceur (un maquette avec
  « Nantes 14.66 °c », l'humidité et le vent, thème clair). Ce n'était pas le
  widget de l'application ; le widget réel rend « Nantes » et une température
  arrondie, sur le fond sombre de l'accueil.

**Une observation consignée, non corrigée** : sur l'écran du téléphone, l'icône
de la météo est rognée sur sa gauche (mesure sur fichier : glyph 355 × 300 px,
coupé net). Le lot M1 n'a touché aucune géométrie du widget (`git diff` du lot
sans aucune ligne `width`/`height`/`anchors`), donc ce n'est pas une régression
de ce lot ; consigné au point **33** de `docs/KNOWN_ISSUES.md`.

**Trois pièges de mesure, écrits pour ne pas les repayer.**

1. `journalctl --since "3 min"` ne rend **rien** et ne dit pas que le filtre est
   invalide : la forme correcte est `--since "3 min ago"` (ou une heure
   absolue). Une première conclusion « cette exécution n'a rien imprimé » venait
   de là ;
2. `grep -a "aa-exec[$pid]"` est une **classe de caractères**, pas une
   recherche littérale : le compte de lignes était faux. Avec `grep -aF`, le
   même filtre est juste ;
3. **un aperçu d'image reçu par messagerie n'est pas à l'échelle** : il est
   redimensionné sans rapport constant, donc toute coordonnées lue sur l'aperçu
   tombe à côté. Les cibles de geste doivent être mesurées dans le fichier
   (`getpixel`), pas estimées à l'écran.

## 29 décembre 2026 — les six décisions du mainteneur sont reçues

M2 et M3 sont donc **débloqués**. Ce qui change dans le design (consigné en son
§10, avec la colonne « ce que le design en tire ») :

- **la sélection des agendas est propre à la page** (Q5) : une clé nouvelle
  `todayCalendarIds`, et `selectedCalendarIds` (le réglage du widget Agenda de
  l'accueil, `qml/Main.qml:949`) n'est **pas** écrite par cette page. Le design
  proposait l'inverse ; la raison du renversement est notée, avec la conséquence
  assumée que deux vues des mêmes événements peuvent différer — d'où une ligne
  visible dans les réglages pour que ce ne soit pas pris pour une perte de données ;
- **le filtre Nextcloud est lui aussi propre à la page** (Q4, qui suit Q5) et
  s'applique dans la page, pas dans `NextcloudCalendarModel` ;
- **l'ordre des sections est réglable** (Q1) : une clé `todaySectionOrder`, et un
  geste de réordonnancement repris de `qml/Pagemanagement.qml` plutôt qu'inventé ;
- **une section masquée ne se rafraîchit pas** et garde son cache (Q2) ; le cycle
  est celui des réglages de l'accueil (`settings.dataRefreshMinutes`) ou manuel.
  C'est le contrat déjà appliqué à la météo : pas de vue, pas d'abonnement ;
- **une journée vide affiche le bilan chiffré** (Q3) : « 0 rendez-vous, 0 appels,
  0 messages… », donc la ligne de compteurs est permanente et le mot « journée
  libre » ne peut pas apparaître ;
- **« gérer les abonnements » = activer / désactiver**, avec une aide « ? » par
  section (ce que la section lit, d'où vient la donnée, ce qu'elle coûte). Pas de
  création ni d'édition de compte Nextcloud depuis cette page.

Reste, avant d'afficher des heures dans l'échelle horaire, la **mesure du fuseau
des attributs `from`** (§7 du design) : le mainteneur demande une heure fiable,
pas la valeur documentée. C'est la tâche M0.3, et elle passe par une ligne
`DEBUG_MODE` temporaire qui n'imprime que les heures (`timefrom`), jamais l'URL.

## 29 décembre 2026 — M0.3 : les heures du forecast sont en UTC (mesure)

Le mainteneur demande « une heure fiable » avant d'afficher une échelle
horaire. La question ne se réglait pas à la lecture du code, donc elle a été
réglée par mesure : une ligne `DEBUG_MODE` **temporaire** dans
`qml/helpers/WeatherSource.qml`, imprimant les trois premières valeurs
`timefrom`, l'heure UTC courante et le décalage local — **jamais l'URL**, qui
porte la clé. La sonde a tourné dans le paquet arm64 installé sur `72acb974`
(clé du mainteneur, ville Nantes) et a été **retirée** du code depuis : le
paquet livré ne contient pas cette ligne.

```text
qml: WeatherSource: 3 premiers creneaux 2026-12-29T12:00:00 | 2026-12-29T15:00:00 |
     2026-12-29T18:00:00 | maintenant UTC 2026-12-29T14:12:24.269Z | decalage local 60 min
```

L'heure locale de l'appareil était 15:12 (Europe/Paris, +60 min). Le premier
créneau est le bloc de 3 h qui contient **l'heure UTC** (14:12 → bloc
12:00–15:00) ; si les heures étaient locales, ce bloc serait 15:00 et le premier
créneau se lirait `15:00`. **Donc : UTC, sans `Z` ni décalage écrit.** Ce que ça
change pour la page, avec les deux pièges, est consigné au §7 du design ; la
tâche M3.0 est créée pour refaire un fixture à la forme réelle du service, parce
que `demo-forecast.xml` (journalier, figé en 2030, séparateur espace) ne peut
rien prouver sur ce sujet.

**Ce que la mesure a fait voir d'autre, consigné et non corrigé** : le
séparateur de jours du widget compare `timefrom` à `new Date()` local
(`qml/widgets/Weather.qml:312`, ligne de 2024, absente du lot M1) — point **34**
de `docs/KNOWN_ISSUES.md`. Le widget n'affiche aucune heure, donc personne ne le
voit aujourd'hui ; l'afficher sans convertir le rendrait visible.

## 29 décembre 2026 — précision du mainteneur : la page ne dépend pas des widgets de l'accueil

Le mainteneur a écrit : « Il faut que l'utilisateur puisse voir ses informations
même si tous les widgets sont désactivés sur la page Home. » C'est consigné
comme **critère d'acceptation** (spec §3.8), **décision 6** du design §10, et
exigence technique de M2/M3.

Ce que la lecture du code dit le jour même — trois points déjà acquis, un seul
vrai dépendant :

- **sur l'accueil, un widget n'existe que si son interrupteur est vrai**
  (`qml/pages/Home.qml:538-617`, `Loader { active: settings.widgetVisibleX }`) :
  la page ne peut donc pas s'appuyer sur l'instance de l'accueil, elle monte ses
  propres composants ;
- **aucun composant de section ne lit `widgetVisible*`** : le drapeau n'apparaît
  que dans `qml/Main.qml:942-947`, `qml/pages/Home.qml`, ses réglages et
  `qml/components/Tutorial.qml:107-126`. `Lastcall.qml`, `Lastmessage.qml` et
  `FavoriteApp.qml` ne lisent que des réglages de contenu (`numberOfCallWidget`,
  `numberOfMessageWidget`, `favoriteAppsModel`) : une section de la page les
  héberge tels quels ;
- **la météo est déjà acquise par M1** : la source partagée s'active par **vue
  attachée** (`qml/helpers/WeatherSource.qml:58-59`, `:61-80`), pas par le
  widget d'accueil. Avec `widgetVisibleWeather=false`, c'est la vue de la page
  qui `attach()` et prend l'abonnement ; sans aucune vue, rien n'est demandé. Le
  contrat « pas de vue, pas d'abonnement » reste entier ;
- **l'agenda, lui, dépendait encore du widget d'accueil** (état d'avant le lot
  M2, corrigé depuis par `AgendaFeed`) : le `Component.onCompleted` du widget
  `qml/widgets/Event.qml` appelait `NextcloudCalendarModel.configureAccounts` et
  inscrivait `calendarKey` ; la copie d'événements était lue et écrite par la
  page Calendrier Nextcloud. Widget désactivé **et** page Calendrier jamais
  ouverte → le modèle n'avait **ni comptes ni copie** (`configured` restait
  faux). C'était la seule vraie dépendance ; elle est devenue une exigence de
  **M2.3** : `AgendaFeed` porte le démarrage (comptes, copie, abonnement). Le
  choix de l'inscription à `calendarKey` a été tranché en M2 : plusieurs abonnés
  sont sans danger, chaque abonné rafraîchissant le même modèle partagé (design
  §4 point 4).

**Rédaction remise d'accord avec les décisions du même jour, dans le même lot** :
la spec §4 disait encore que la sélection des agendas du téléphone était
partagée avec le widget (renversé par Q5), que la fenêtre reprenait « les mêmes
bornes que le widget Agenda » et que l'ordre était « à trancher » ; sa §8
listait trois questions ouvertes sur cinq. Le design §4 gardait une « première
conséquence » qui était l'ancienne position (barrée, renvoi à Q5). Un reste de
frappe non latin dans `tasks` M2.2 (« moitié absente容忍ante ») est corrigé.

**Reste à vérifier quand la page existera** : le scénario M3.8 (desktop) et sa
contrepartie appareil M5.6 — profil avec tous les `widgetVisible*` à faux, page
Calendrier jamais ouverte, la page montre ses sections, le journal ne montre ni
second abonné météo ni seconde inscription `calendarKey`.

## 29 décembre 2026 — lot M2 : la fusion d'agenda est extraite (`AgendaFeed`)

**Ce qui a été écrit.**

- `qml/pages/nextcloudcalendar/AgendaMerge.js` (nouveau, `.pragma library`) :
  `expandAccounts` (un calendrier par entrée, compte sans calendrier choisi
  gardé tel quel), `collectAccounts` + `pageAccounts` (comptes des pages
  `NextcloudCalendar.qml` puis replis globaux), `accountKey` (`url|href`),
  `dayBaseline` / `windowEnd` (la base de 00:01 du widget, inchangée),
  `mergeEvents` (les deux moitiés, fenêtre, tri, limite, filtre de
  calendriers). **Trois copies** du même code d'expansion / de collecte sont
  remplacées : `Event.qml`, `qml/pages/NextcloudCalendar.qml:172-178` et
  `qml/pages/nextcloudcalendar/Settings.qml:228` appellent la bibliothèque.
- `qml/components/AgendaFeed.qml` (nouveau, `Item` invisible) : `Loader` de
  l'`OrganizerModel` (`active: Platform.hasCalendarFeature`), `CollectionFilter`,
  `ListModel` de sortie, paramètres de vue (`calendarIds`, `days`, `maxItems`,
  `nextcloudFilter`), `rebuild()`/`updateModel()`, et **le démarrage du modèle
  partagé** : comptes, copie, `configureAccounts`, abonnement `calendarKey`.
- `qml/helpers/AgendaSnapshot.qml` (nouveau) : la lecture et l'écriture de la
  copie d'événements dans `snapshotStore`, sorties de `NextcloudCalendar.qml`
  pour être partagées avec les feeds (une seule règle : reprise unique du
  profil, ne pas réécrire la copie relue, effacer le réglage historique).
- `qml/widgets/Event.qml` devient une vue : le feed, `updateModel()` relayé,
  delegates / hauteur / libellé vide **inchangés**. `NextcloudCalendarModel.upcoming()`
  ajoute `account` à ses entrées (pour le filtre `url|href`), sans rien retirer.
- `tools/tests/agendamerge.test.mjs` (14 tests, suite à **167/167**) et
  `tools/debug/agenda-feed-check.sh` + `tools/debug/agendafeedprobe/main.qml`.

**Deux choix, écrits pour que le design dise la même chose que le code.**

1. **Plusieurs abonnés à `calendarKey` sont sans danger** — la règle « une seule
   inscription à la fois » du design §4 point 4 était trop large : le moteur ne
   réveille que le dernier abonné, mais cela ne casse une source que si son
   rafraîchissement n'écrit que dans le modèle du dernier. Pour `calendarKey`,
   chaque abonné rafraîchit le **même** `NextcloudCalendarModel` que toutes les
   vues lisent (`docs/ARCHITECTURE.md` §8.1, `qml/helpers/DataSync.qml:77-88`) ;
   la page Calendrier et le widget vivaient déjà ainsi. Chaque `AgendaFeed`
   s'inscrit une fois pour lui-même (le moteur garde une entrée par
   propriétaire) et se désinscrit à sa destruction. Design §4 point 4 et §11.3
   du design `refacto-qualite` corrigés dans ce lot.
2. **Chaque vue démarre le modèle elle-même** (via `AgendaFeed`) plutôt qu'une
   instance partagée dans `Main.qml` : le feed porte aussi le modèle système,
   qui dépend des calendriers cochés et de la fenêtre **propres à chaque vue**
   (`selectedCalendarIds` du widget, `todayCalendarIds` de la page). Le coût est
   que, quand deux feeds existent, chacun lit la copie et l'écrit si le modèle
   en produit une nouvelle — même corps, même horodatage, ligne identique
   (`INSERT OR REPLACE`) ; `configureAccounts` ne fait rien sur une liste
   inchangée (`NextcloudCalendarModel.qml:78`). C'est dit dans `AgendaFeed.qml`.

**Niveaux de vérification, séparés.**

| Niveau | Ce qui a tourné | Résultat |
|---|---|---|
| Compile | `clickable build` 24.04 amd64 et arm64, 20.04 amd64 | rc=0 sur les trois |
| Sonde QML | `tools/debug/qml-compile-check.sh` dans les deux images | 91 fichiers compilent, 0 erreur, 4 hors portée (`AgendaFeed` utilise le singleton, invisible à `QQmlComponent`) |
| Forme | `sh tools/debug/connections-syntax-check.sh` | 0 handler inline |
| Tests purs | `node tools/tests/run.mjs` | 167/167 (14 nouveaux `agendamerge`) |
| Sonde dédiée | `tools/debug/agenda-feed-check.sh` (24 contrôles par cible, 2 images) | 24/24 PASS dans les **deux** images ; mutant (sans `loadAccounts()`) refusé : `configure-appels` à 0, 20 échecs |
| Desktop | conteneur de démo, profil vierge, scénarios 01/02/03 en `--dry`, faux CalDAV réamorcé | widget Événements : les événements Nextcloud, triés, dates/descriptions (capture `m2-after-03`) ; faux serveurs **arrêtés** puis relance à chaud : mêmes événements, lus de la copie (capture `m2-warm-offline`) ; journal 1 puis 2 abonnés (widget + page Calendrier chargée), aucune erreur QML |
| Appareil | paquet arm64 installé, `72acb974` (24.04) | widget Événements : événements réels du téléphone, triés (capture `m2-device-home`) ; une seule ligne `DataSync: subscription nextcloud-calendar` ; aucune erreur QML |

**Ce que la sonde mesure, et ce qu'elle ne peut pas.** Avec un faux
`NextcloudCalendarModel` et le vrai moteur `DataSync.qml` (copié en `Engine.qml`,
`DEBUG_MODE` neutralisé) : comptes collectés puis développés (2 entrées),
`configureAccounts` une fois, copie lue **avant** les comptes, legacy effacé,
copie relue non réécrite, nouvel `cacheJson` écrit une fois, modèle
trié/fenêtré/limité/filtré (changements à chaud), abonnement (1, puis 2 feeds,
puis 0 et clé rendue), rafraîchissement passé par le moteur, `configured` faux →
modèle vide sans lever. **La moitié `QtOrganizer` n'est pas atteignable dans
l'image** (pas de fournisseur) : la sonde l'écrit dans son rapport ; le code du
modèle système est repris à l'identique de l'ancien widget (seul le porteur
change), et l'appareil voit ses événements système.

**Trois faits d'outillage neufs.**

1. **le ramassage des données de démo CalDAV doit être relancé** après un
   changement de jour : `seed-data.py` date ses événements depuis « maintenant »
   (les nôtres dataient du 19–28 décembre, donc « No events » était *correct*
   le 29). `python3 /work/tools/seed-data.py --root /work/demo --media
   /work/media --force` dans `lm-demo` remarque les 10 `.ics` ; relancer ensuite
   01/02/03 en `--dry` suffit à reconstruire un profil avec compte Nextcloud.
2. **profil nettoyé = journal éteint** : `CLEAN=1` remet
   `debugLoggingEnabled=false` ; l'écrire pendant que l'application tourne est
   perdu (elle réécrit le fichier en sortant) — tuer d'abord
   (`pgrep -x launchermodular | xargs -r kill -9`), puis `sed`, puis relancer.
3. **la sonde `agenda-feed-check.sh` crée le composant par
   `Qt.createComponent` depuis son `main.qml`** : c'est ce qui met les ids de la
   racine (`launchermodular`) dans le contexte du composant créé, comme
   `Main.qml` les met dans celui des pages — un fichier importé directement ne
   verrait pas `launchermodular` (mesuré : la première version rendait
   `Cannot assign [undefined] to QString` sur `stored.body`, parce que la fausse
   `snapshotStore.read` rendait une chaîne au lieu de `{ stamp, body }`).

## 29 décembre 2026 — précision du mainteneur : origines séparées dans les réglages, liste mêlée sans doublon

Le mainteneur écrit : « Dans la page de settings de Today, distinguer la
sélection des calendriers issus du calendrier d'Ubports de ceux issus du
Nextcloud. Mais dans l'affichage des événements d'aujourd'hui, afficher
l'ensemble des événements pour tous les calendriers, (ne pas mettre d'événement
en doublons, si l'heure et le nom de l'événement sont identiques). »

Deux règles, consignées et déjà partiellement en code :

1. **réglages : deux groupes distincts et nommés**, « Calendriers du téléphone
   (Ubuntu Touch) » (`todayCalendarIds`) et « Calendriers Nextcloud »
   (`todayNextcloudCalendars`, une clé `url|href` par case), chacun avec son
   état vide propre (spec §4, design §5, tâche M3.3). Ils restent propres à la
   page (Q5/Q4) et ne touchent pas au widget de l'accueil.
2. **affichage : une seule liste**, celle des calendriers cochés des deux
   origines (spec §2, §3.8, design §4 point 5), et **pas de doublon** : même
   heure de début et même nom → une seule ligne. « Tous les calendriers » veut
   dire tous ceux qui sont **cochés** — le filtre de la page reste la sélection,
   il n'est pas ignoré.

**En code dès ce lot (bibliothèque pure et option du feed)** :
`AgendaMerge.mergeEvents` reçoit `dedupe` (défaut faux) — l'occurrence système
est gardée (elle est lue la première), le retrait se fait **avant** la limite
pour qu'un doublon ne prenne pas une place, et la règle s'applique aussi aux
doublons d'une même moitié (deux comptes Nextcloud). Six cas ajoutés dans
`tools/tests/agendamerge.test.mjs` (20 tests ; suite **173/173**) : doublon
entre moitiés → une ligne (système gardée), sans `dedupe` les deux restent,
même nom à une autre heure ou même heure sous un autre nom → deux, doublon dans
une même moitié, journée entière, doublon puis limite, filtre puis doublon.
`AgendaFeed.qml` gagne la propriété `dedupe` (faux par défaut : le widget
`Event.qml` reste inchangé, personne ne l'a demandé pour lui) ; la page
`Today.qml` la passera à vrai (tâche M3.1).

Niveaux : `node tools/tests/run.mjs` **173/173** ; `qml-compile-check.sh` 0
erreur ; sonde `agenda-feed-check.sh` 24/24 sur l'arbre reconstruit ; builds
24.04 et 20.04 amd64 rc=0.

## 29 décembre 2026 — précision confirmée : l'origine ne s'affiche pas sur la page

Le mainteneur confirme les deux règles du paragraphe précédent : « Réglages : si
c'est la partie Settings oui, c'est ça. Affichage : si c'est sur la page TODAY
oui c'est ça mais pas besoin d'indiquer si l'événement provient du calendrier
Ubports ou Nextcloud. » Consigné : le delegate de la page **ne lit pas** le rôle
`source` — ni texte, ni badge, ni couleur ne distinguent les origines ; seuls
les réglages les séparent (spec §3.8, design §4 point 6, tâche M3.1, décision 7
complétée). Le rôle `source` reste dans le `ListModel` (tests, et le widget ne
l'a jamais affiché non plus) : rien à changer dans `AgendaFeed` ni dans
`AgendaMerge`.

## 29 décembre 2026 — lot M3 : la page « Aujourd'hui » est écrite et vue à l'écran

**Ce qui a été écrit.**

| Fichier | Rôle |
|---|---|
| `qml/pages/Today.qml` (294 lignes) | la page : en-tête partagé (titre + recharge), `Flickable`, bilan chiffré, sections montées par `Loader` **sur URL**, conditionnées à une capacité machine et à un booléen de réglage |
| `qml/pages/today/AgendaSection.qml` | vue d'agenda de la page : un `AgendaFeed` (`dedupe: true`, `todayCalendarIds`, `todayNextcloudCalendars`, `todayAgendaDays`), une seule liste, **l'origine jamais affichée**, ligne d'état de copie (fraîche / ancienne datée / erreur), état vide **avec sa cause** |
| `qml/pages/today/WeatherSection.qml` | vue météo : l'actuel puis les créneaux du jour **convertis** (`WeatherRules.daySlots`, `firstDaySlots` en mode tutoriel), créneaux passés gardés et grisés, bouton d'accès aux réglages météo quand ni ville ni clé |
| `qml/pages/today/Settings.qml` (496 lignes) | les réglages de la page : interrupteur + aide « ? » par section, réordonnancement, jours d'agenda, **deux groupes nommés** (téléphone / Nextcloud, clé `url|href`), renvoi vers les réglages de la page Calendrier |
| `qml/pages/today/PhoneCalendars.qml` | la liste des agendas du téléphone (cochés = `todayCalendarIds`), case « tous » incluse |
| `qml/pages/today/TodayRules.js` | `.pragma library` : quelles sections, dans quel ordre, quel état de copie, que dit le bilan |
| `qml/components/ActionLauncher.qml` (156 lignes) | le lancement des raccourcis et favoris, **extrait de `pages/Home.qml`** pour que la page lance les mêmes icônes avec les mêmes règles et les mêmes cartes de refus ; instancié dans `Main.qml`, atteint par `launchermodular.actionLauncher` |
| `qml/widgets/Lastcall.qml`, `qml/widgets/Lastmessage.qml` | un `readonly property int count` (le bilan de la page en a besoin) ; `qml/widgets/FavoriteApp.qml` appelle maintenant l'`ActionLauncher` |
| `qml/pages/today/assets/{icon.svg,page.png}`, entrée de catalogue `qml/PagesSetup.qml`, `UrlGuard.BUNDLED_PAGES`, huit clés dans `qml/Main.qml:958-965` | intégration |

`page.png` (l'aperçu de la page dans « Choisir une page ») est un **dessin
provisoire fait à la main** : il rend les formes de la page, pas un rendu réel.
Un vrai captura d'écran de la page sur l'appareil le remplacera au lot M4.

**Quatre défauts trouvés en validant desktop, tous corrigés dans le lot.** Le
point commun : aucun des quatre ne se voyait à la lecture du code, et deux ne
sortaient de rien dans le journal.

1. **un `Button` pour l'aide « ? » est une dalle grise.** Cinq icônes d'aide dans
   une même carte prenaient deux fois la hauteur de leur ligne (capture
   `m3-set-01`). Remplacé par une `Item`+`Icon`+`MouseArea` avec l'`Accessible`
   et le focus clavier conservés — le nom d'icône est celui que `Main.qml`
   emploie déjà pour sa propre action d'aide.
2. **un `Switch` dont `onClicked` écrit `!checked` n'écrit rien.** L'interrupteur
   s'éteint à l'écran et le réglage garde sa valeur : la section météo restait
   sur la page (mesuré : `todayShowWeather=true` dans le fichier de profil après
   l'extinction). La convention du dépôt (`qml/pages/home/Settings.qml:393-398`)
   est de relire le réglage, pas le contrôle. Corrigé en `toggleSectionShown`.
3. **attacher une source à la construction abonne une page qui n'est pas à
   l'écran.** Le pager instancie une page dès qu'elle est voisine de l'entrée
   courante (`qml/Main.qml:1844`), donc l'ajout de la page causait `subscription
   weather` **et** `subscription nextcloud-calendar` au démarrage, accueil à
   l'écran. D'où `viewActive`, injecté par la page depuis `pageOnScreen`
   (`qml/pages/Today.qml:135`, `qml/pages/Today.qml:559`) ;
   `AgendaFeed` (défaut vrai, le widget de
   l'accueil ne dit rien) rend et reprend `calendarKey`, `WeatherSection`
   (défaut faux) attache et détache la source. Contrat écrit dans
   `docs/ARCHITECTURE.md` §8.3.
4. **`onViewActiveChanged` testait `active`, un nom que le fichier ne déclare
   pas** (reste du renommage `active` → `viewActive`). Rien n'est levé : le nom se
   résout plus haut dans la chaîne de portée et la clé n'était jamais rendue.
   C'est `docs/KNOWN_ISSUES.md` §2.21, reproduit sur mon propre code quatre jours
   après que le dépôt l'a documenté. Qui l'a vu : `qml-compile-check.sh`
   (« Cannot assign to non-existent property "onActiveChanged" » puis, pour le
   corps du test, le journal du conteneur qui ne rendait plus la clé). Qui ne l'a
   pas vu : `connections-syntax-check.sh` (0 handler inline, il ne cherche que la
   forme `function onX()`), et la lecture du fichier, qui ne dit rien.

**Deux faits de mesure, écrits pour ne pas les repayer.**

- **`visible` vaut `true` pendant toute la construction d'une page.** `Main.qml`
  écrit le `false` forcé *après* que les enfants existent
  (`qml/Main.qml:1906`), donc un `attach` conditionné à `visible` part quand même
  au démarrage. Le premier signal de visibilité est le seul fiable, d'où
  `visibilityTold` ;
- **la dernière page du modèle est tenue pour l'entrée courante le temps d'une
  instanciation au démarrage** : avec la page en position 18 sur 19, le journal
  rend une paire `subscription` / `cle rendue` avant tout geste. Consigné au point
  **35** de `docs/KNOWN_ISSUES.md` (et ligne 30 du sommaire), **non corrigé** :
  le correctif est dans la liaison `visible` du pager et change le moment où les
  crochets de toutes les pages partent.

**L'état des lieux desktop, séparé par niveau.**

| Niveau | Ce qui a couru | Résultat |
|---|---|---|
| Compile | `clickable build --arch amd64` 24.04 (plusieurs fois) et 20.04 ; `--arch arm64` 24.04 | rc = 0 ; `po/` rendu à son état après chaque build |
| Compile | `--arch arm64` 20.04 | **n'a pas abouti, et ce n'est pas un résultat** : l'image focal de traversée n'a pas de `/usr/bin/gmake` (CMake abandonne à `CMakeLists.txt:2 (project)`) ; avec un lien `gmake → make` dans une image dérivée locale, la configuration passe et la **liaison** échoue sur `qrc_resources.cpp.o: undefined reference to qt_resourceFeatureZlib` (symbol interne de Qt5Core, produit par tout `rcc`). Aucun lot antérieur n'a couru ce chemin |
| Sonde QML | `qml-compile-check.sh` (quatre fichiers du lot) dans les deux images | 4 compilent, 0 hors portée, 0 erreur — c'est cette sonde qui a refusé le défaut 4 |
| Sonde QML | même sonde sur **tout l'arbre**, image 20.04 | 95 compilent, 0 erreur, 6 hors portée (imports absents de l'image) |
| Forme | `connections-syntax-check.sh` | 0 handler inline |
| Tests purs | `node tools/tests/run.mjs` | **190 / 190** (dont `todayrules.test.mjs` et les heures météo) |
| Sonde dédiée | `agenda-feed-check.sh` | 24 contrôles PASS sur l'arbre, mutant refusé |
| Desktop | conteneur `lm-demo`, faux OWM au format corrigé, faux CalDAV | page rendue (agenda, météo convertie, appels, messages), réglages utilisables (aide, interrupteur qui masque, chevron qui réordonne), scénario M3.8 : six `widgetVisible*` à faux → la page montre tout ; journal : abonnement à l'arrivée, `cle rendue` au départ, aucune souscription météo sans la page |

**Ce que le conteneur ne peut pas prouver, et qui reste dû.**

- **les cases des agendas du téléphone** : le conteneur n'a aucun agenda EDS
  (`OrganizerModel` avec `manager: "eds"` → `COLLECTIONS {}`, et
  `alarm manager "eds" not installed, using "memory"`), donc « aucun agenda sur ce
  téléphone » y est l'état honnête ; les cases, la case « tous » et leur effet ne
  seront vus que sur l'appareil (M5.6) ;
- **la moitié Nextcloud mélangée à la moitié système dans une même liste**, le
  dédoublonnage sur des événements réels (l'effet de `todayAgendaDays` > 1 n'a
  plus à être vu : la fenêtre est devenue un seul jour le 30 décembre, M4.12) ;
- **le détachement quand l'application tourne vraiment** (ici le pager détruit la
  page voisine, ce qui rend la clé ; sur l'appareil il faut vérifier aussi le cas
  où la page reste chargée) ;
- **20.04 sur appareil**, qui n'est pas l'image du téléphone du mainteneur.

**Faits d'outillage.** Le faux OpenWeatherMap du toolkit renvoyait des horodatages
en forme ICS (`20261229T150000Z`), que le service réel n'envoie jamais : la copie
**du conteneur** a été corrigée (`iso_owm` → `%Y-%m-%dT%H:%M:%S`), pas la copie de
l'hôte (hors dépôt, à corriger avec l'accord du mainteneur). Le pilote de démo
recadre ses captures sous le bandeau de titre (`OFF_Y = 44`) : un tap doit être
converti (soustraire 44 en y avant de diviser par `DEMO_SCALE`), sinon il tombe
une ligne plus bas et la conclusion tirée est fausse — deux lectures erronées de
cette session viennent de là.

## 30 décembre 2026 (suite) — la page entre dans la visite guidée, et elle explique elle-même

Le lot météo livré, trois tâches de M4 restaient ouvertes sur l'écran : la page
devait être proposée au catalogue (M4.1), exposer ses cibles à la visite guidée
(M4.2) et porter son mode d'emploi (M4.4). Les trois sont faites ; la deuxième a
trouvé un **trou de conception** dans la visite, et la troisième a décidé d'un
choix de documentation à consigner.

### M4.1 — le catalogue était déjà la bonne réponse

`qml/PagesSetup.qml:80-84` portait l'entrée depuis le lot M3 (titre, description,
`needsSetup: false`). Ce qui restait à prouver n'était pas le fichier mais le
comportement : la page est bien sur le pager du conteneur (elle s'ouvre par dix-huit
glissements depuis le lancement) et la visite guidée y est arrivée aujourd'hui par
le pager. Coché sans changer une ligne.

### M4.2 — exposer des cibles ne suffisait pas : la visite ne changeait jamais de page

Le contrat de la visite (règle 2 d'`AGENTS.md`) dit qu'une page *peut* exposer une
carte `tutorialTargets`. En lisant `qml/components/Tutorial.qml`, une cible de «
Aujourd'hui » ne pouvait être éclairée par **personne** : `onVisibleChanged` sautait
sur Home au démarrage, aucun mécanisme ne changeait de page ensuite, et une étape
dont les cibles ne se résolvent pas est **sautée**. Exposer la carte aurait donc
été du code mort — ou pire, une promesse.

Trois choses ont été faites :

1. `qml/pages/Today.qml` expose la carte (`day` = l'en-tête daté, `agenda`,
   `weather`), les cartes des sections étant retrouvées dans le `Repeater` par leur
   nom (`sectionCard()`), avec le `count` lu exprès dans la liaison : c'est ce qui
   la refait quand une section s'allume ou s'éteint.
2. Une **étape peut nommer la page qu'elle explique** (`page: "Today.qml"`), et
   `showPage()` saute sur cette page **avant** que la visite décide de montrer
   l'étape — dans l'autre ordre, l'étape serait jugée « ne pointe rien » sur la page
   d'à côté et sautée. Le saut passe par `launchermodular.gotoRealPage`, le chemin
   des icônes de la barre du bas, qui connaît les deux entrées de clone du
   glissement circulaire ; le saut forcé vers Home du démarrage passe par le même
   chemin (le code qui recalculait `+ 1` à la main disparaît). Une page que
   l'utilisateur n'a pas ajoutée n'est pas proposée et l'étape qui la nommait est
   écartée — la règle habituelle, un cran plus tôt.
3. **Trois étapes, une cible chacune.** La première version en pointait deux
   (`["day", "agenda"]`) : le cadre de la visite est la **boîte englobante** des
   cibles d'une étape (`updateGeometry`), et la capture a montré un cadre unique
   qui enveloppait l'en-tête, l'agenda **et la météo**, pour une étape qui ne
   parlait pas de la météo. Un cadre qui montre plus que ce que le texte dit est une
   étape qui ment. Découpée, la visite fait onze étapes et chacun des trois cadres
   entoure exactement une carte.

**Niveaux.** `qml-compile-check.sh` (les quatre fichiers touchés, 0 erreur) ;
**vu dans le conteneur** : onze étapes, les étapes 6, 7 et 8 arrivent sur la page et
encadrent l'en-tête daté, la carte Agenda, la carte Météo (`tour2-day.png`,
`tour2-agenda.png`, `tour2-weather.png`) ; sortie du conteneur sans erreur QML
nouvelle (seules les dépréciations `Connections` déjà connues).

**Une section éteinte, mesurée le soir même.** La première capture ne prouvait
rien de ce cas (les quatre sections étaient allumées). `todayShowWeather=false`
dans le profil du conteneur : l'étape « The weather, hour by hour » ne trouve plus
de carte, et le compteur passe de 7 à 9 — l'étape est écartée, la visite continue
sur l'accueil, le journal de l'application ne dit aucune erreur (`tour-noweather.png`).
C'est `showStep` qui décide les deux choses : il saute sur la page nommée par
l'étape, **sinon sur l'accueil** (`steps[index].page || "Home.qml"`), puis juge si
l'étape offre une cible. Une conséquence mérite d'être écrite : l'étape qui suit
celles de « Aujourd'hui » n'a pas de `page:`, donc **elle remet l'accueil à
l'écran**. Ce n'est pas un défaut de plus mais un choix — la visite explique
l'accueil sauf quand une étape dit le contraire —, et c'est ce que l'utilisateur
voit depuis le 30 décembre. Un détail du compteur, relevé par la même capture :
« Step 9 of 11 » est lu comme la **place dans la liste**, non comme le nombre
d'étapes montrées, donc la numérotation saute un numéro quand une étape est
écartée — l'utilisateur voit 7 puis 9, et rien n'est perdu entre les deux.

**Non jugé** : le passage par « Précédent » à travers le saut de page, et le
ressenti du glissement de 200 ms sous le voile — l'appareil.

### M4.4 — le mode d'emploi est dans l'application, pas dans `docs/`

La tâche demandait « une section dans `docs/README.md` et le mode d'emploi de la
page ». Le mode d'emploi a été écrit **là où il se lit** : une ligne
« About this page » sous les sections de `qml/pages/today/Settings.qml`, qui ouvre
le même dialogue d'aide que les points d'aide par section, et dit trois choses — la
page **ne fait que lire** (elle ne crée, n'envoie, ne supprime rien) ; une section
absente de la liste est une section que **la machine ne peut pas fournir**, pas une
section éteinte ; l'agenda et la météo peuvent être **une copie** d'une réponse plus
ancienne, qu'un réseau muet laisse à l'écran.

Le choix est assumé et écrit : aucun fichier de `docs/` n'atteint un utilisateur du
paquet OpenStore, et un mode d'emploi par page (dix-sept pages) aurait doublonné
`ARCHITECTURE.md` §6.2 sans jamais être lu. `docs/README.md` porte maintenant une
ligne de plus dans ses sources de vérité — « ce qu'une page dit d'elle-même à
l'utilisateur », avec pour source les textes de l'application — pour que la
question ne rouvre pas un second endroit.

**Niveaux.** **vu dans le conteneur** : la ligne dessinée sous les quatre sections
(`today-settings.png`), le dialogue ouvert avec ses trois paragraphes
(`today-about-dialog3.png`), refermé par « Close ». Une limite de ce qui a été vu :
le texte est en anglais tant que Weblate n'a pas repris les nouvelles chaînes
(règle 9), et le troisième paragraphe, le plus long, n'a été lu que sur un écran de
720 px de large.

### Une mesure de pilotage reprise (et une formule fausse corrigée)

Trois taps ont raté la ligne « About this page » avant que le dialogue s'ouvre. La
règle de conversion notée le 29 décembre (`y_scène = (y_capture + 44) / 2`) frappait
22 px trop bas : la mesure d'aujourd'hui, faite en regardant **où le pointeur est
dessiné** après un tap, donne `capture = 2 × scène` dans cette configuration. La
formule n'est pas la leçon — **calibrer l'est** : un `OFF_Y` de capture et une
fenêtre X décorée peuvent se compenser ou non selon la configuration. `docs/
UI_VALIDATION.md` §9 réécrit ce point avec la mesure des deux jours au lieu d'une
seule formule, et les taps « qui marchaient » avec la fausse règle n'étaient que
des boutons assez hauts pour l'absorber.

### Une passe humaine sur les citations de lignes

`tools/debug/doc-line-drift.py --apply` a été lancé avec le code, comme d'habitude.
Puis le `tutorialTargets` a été réécrit deux fois (le `count` du `Repeater` repris
en dépendance explicite), donc les lignes visées ont bougé **une deuxième fois
dans la journée** — et un second `--apply` a répondu « 0 citation repositionnée »,
sans bruit. C'est son garde documenté : une citation que la version de base du
document ne contenait pas déjà est refusée, parce qu'elle a été écrite à la main
(ou par le propre passage de ce jour) et désigne l'arbre courant. Le garde est
juste, mais il rend la relecture humaine obligatoire après un second déplacement.

Ce que la relecture a trouvé, vérifié ligne par ligne dans l'arbre du 30 décembre :

| Citation | Ce qu'elle désignait | Réécrite en |
|---|---|---|
| `Today.qml:125` (trois documents) | un commentaire sur `visibilityTold`, pas la propriété | `Today.qml:135` (`readonly property bool pageOnScreen`) |
| `Today.qml:547` | le commentaire au-dessus de l'injection | `Today.qml:559` (`item.viewActive = Qt.binding(...)`) |
| `Today.qml:306` (sans nom de fichier, dans deux documents) | une ligne d'`Icon` du bandeau de date — donc **fausse déjà dans la base** | `qml/pages/Today.qml:559`, nom de fichier à chaque numéro |
| `today/Settings.qml:391-419` | le premier chevron seulement, pour une phrase qui parle des deux | `380-439`, les deux `Item` |

`doc-line-check.sh` passe (675 références, 26 exemptées). La leçon des numéros
**sans nom de fichier** se répète pour la troisième fois : eux, aucun outil ne les
voit, et deux des quatre corrections venaient de là.

### Ce que ces trois tâches laissent dû

- Appareil : le tact des trois nouvelles étapes et du saut de page sous le voile,
  et le mode clair du dialogue d'à-propos. Une section éteinte pendant la visite a
  été vérifiée dans le conteneur le 30 au soir (l'étape disparaît, elle ne se vide
  pas).
- Traduction : les nouvelles chaînes de la visite et du mode d'emploi attendent
  Weblate ; aucun `.po` n'a été touché.
- Rien de M5 n'avance ici : glissement, hors ligne, cycle de vie et cases des
  agendas du téléphone restent à l'appareil, et le 20.04 reste sans arbre sur ce
  poste (les deux sonde et compile-check de ce lot n'ont tourné que sur 24.04).

## 30 décembre 2026 — lot météo : la journée devient des colonnes


Le mainteneur a demandé, le 29 au soir, que la météo de la page se lise **heure
par heure** avec le vent et l'humidité, que le découpage et la fenêtre horaire se
règlent, que le jour affiché se déplace, que la météo passe en tête, que chaque
section soit encadrée, et que l'ensemble se lise aussi bien sur fond sombre que
sur fond clair — avec un jeu d'essai imposé : **24 heures de réponse du service,
affichées de 06:00 à 21:00**. Le code était en place le 30 au matin ; ce journal
revient sur ce qui a été **mesuré** pour l'affirmer, et sur trois défauts que
seule la mesure a vus.

### Ce qui est fait, et à quel niveau c'est prouvé

| Ce que la page montre | Niveau où c'est jugé |
|---|---|
| Une colonne par tranche : heure d'ouverture en en-tête, dessin du ciel teinté de l'encre du thème, température moyenne, vent **le plus fort de la tranche avec sa propre orientation**, humidité moyenne | sonde `weather-section-check.sh` (33 contrôles) ; captures du conteneur en sombre et en clair |
| Repli en **liste verticale** quand la colonne mesurée descend sous `gu(3.4)` | sonde (décision jugée sur la largeur mesurée) ; capture à 24 tranches, la liste dépasse le bas de la carte. **Emporté le soir même par le plancher de largeur et le glissement horizontal** (M4.9, section de fin de journée) : cette largeur n'existe plus |
| Vue **semaine** (le jour lu puis six), basculée par l'icône de fin de titre | sonde ; captures en sombre et en clair, ligne du jour en gras et encadrée |
| **Flèches de jour** + en-tête daté + bouton « Today », sans requête de plus | sonde (mutant « sans-jour » refusé) ; capture du 31 décembre, agenda du 31 rendu |
| Réglages `todayWeatherSlices` / `StartHour` / `EndHour` / `Weekly` | `Main.qml` (bloc `settings`, règle 1 du projet) ; sonde (un réglage change le dessin à lui seul) ; valeur relue dans le profil du conteneur |
| Cartes encadrées, météo en tête | `qml-compile-check.sh` ; captures (quatre cartes bordées) |

Les niveaux restent distincts dans tout ce qui suit : **compilé** (`clickable
build` amd64, `rc=0`), **jugé par une sonde** (`node tools/tests/run.mjs`
**214 / 214**, `weather-section-check.sh` `checks=33 failures=0` et trois mutants
refusés, `qml-compile-check.sh` 5 fichiers / 0 erreur), **vu dans le conteneur de
démonstration** (captures), **vu sur l'appareil** (rien de nouveau ce lot :
l'appareil du mainteneur n'a pas été redéployé).

### Trois défauts que la lecture du code ne pouvait pas voir

**1. Une journée coupée en moins de colonnes que sa fenêtre se dessinait vide.**
Réglage 1 tranche et fenêtre 06:00–21:00 : la carte affichait son titre et rien
d'autre. `sliceDay` gardait les tranches ouvrant *dans* la fenêtre — ce que le
texte des réglages promet — mais la tranche de 24 heures ouvre à minuit, donc
avant. Corrigé dans la règle pure : les tranches qui **traversent** la fenêtre
sont tenues à part et ne servent qu'en dernier recours, si bien que la règle
documentée garde son sens partout où elle peut (07:00–13:00 sur des données à
trois heures reste 09:00 et 12:00) et qu'une journée n'est jamais vide. Deux cas
ajoutés aux tests. `docs/KNOWN_ISSUES.md` §2.38.

**2. Ouvrir les réglages de la page effaçait le choix de l'utilisateur.** Un
`todayWeatherSlices=24` enregistré revenait à **1** après un passage dans les
réglages, sans qu'on y touche. La liste du sélecteur n'est pas fixe :
`allowedSliceCounts` suit la précision que le service a réellement donnée, donc
elle change quand la réponse météo arrive. L'écriture pendait sur
`onSelectedIndexChanged`, qui est une **liaison** : pendant que la liste était
encore provisoire, le 24 n'y figurait pas, `indexOf` rendait `-1`, le
`Math.max(0, …)` produisait l'index 0, et sa valeur était écrite comme si
l'utilisateur l'avait choisie. Seul `delegateClicked` écrit désormais. Deux
choses vérifiées dans le fichier de l'image au passage : l'`OptionSelector` de
Lomiri n'a **pas** de signal `activated`, et la leçon vaut au-delà de cette page —
un écran de réglages ne doit jamais écrire un réglage parce que **son propre
modèle** a changé. `docs/KNOWN_ISSUES.md` §2.37.

**3. Trois `ColorOverlay` empêchaient Qt de poser leurs rangées.** Un `Image` et
son `ColorOverlay { anchors.fill: ... }` comme enfants directs d'un `Row` : Qt
imprime « Cannot specify left, right, horizontalCenter, fill or centerIn anchors
for items inside Row. Row will not function » et ne pose rien. Le fichier
compile, la page s'affiche, et ce texte ne contient **ni « error » ni « warning
»** — le filtre de sortie de la sonde laissait donc passer un composant qui ne
dessinait pas. Chaque dessin voyage maintenant dans un `Item` de sa taille, et la
sonde refuse toute ligne sur ce motif. `docs/KNOWN_ISSUES.md` §2.36.

### Ce qui s'est révélé faux dans mes propres mesures

Quatre « découvertes » de ces deux jours n'étaient pas des défauts de
l'application, et chacune tenait à un geste de mesure, pas au code.

- **Les heures de fenêtre « ne s'enregistraient pas »** (06 et 21 écrits, 0 et 24
  relus quelques secondes plus tard). Cause : mes éditions du profil passaient
  par `docker exec` **sans `-i`**, donc le script Python ne recevait pas le
  programme et ne touchait pas au fichier. Avec `docker exec -i`, les valeurs
  écrites sont relues après lancement et conservées. Une édition qui n'a pas eu
  lieu ne peut pas conclure à une perte.
- **Une capture « en tableau alors qu'une liste était attendue »** : c'était la
  grille EPG de TvGuide, pas la page Aujourd'hui (le conteneur avait passé minuit
  et la page à l'écran n'était pas celle crue). Le titre de la page, lu sur la
  capture, tranchait en dix secondes ; il a fallu les perdre.
- **`0 pixel d'encre foncée` sur une capture en mode clair** : le test comparait
  `max(px[x,y])`, et le PNG porte un canal alpha à 255 — la mesure était fausse
  avant toute conclusion. Le texte était bien sombre et lisible. Sur une image
  RGBA, `px[x, y]` rend un quadruplet : convertir en `RGB` avant de mesurer l'encre.
- Un `Button` Lomiri dans une sonde **vide son core** sans contexte GL
  (`UCLomiriShape::updatePaintNode` → `QOpenGLContext::functions()`, mesuré avec
  `gdb`, y compris `visible: false` ; `xvfb-run` n'y change rien, l'image n'a pas
  de pilote GL logiciel). La sonde remplace donc le bouton de la section par un
  `Item` dans ses copies, **le dit dans le script**, et refuse une copie qui en
  garde un. Ce que la sonde ne juge pas : l'apparence et le tactile du bouton,
  qui restent à l'appareil.

### Le jeu de données, et un défaut de plus (côté fixture)

`toolKit/demo/make-demo-forecast.py` régénère le fichier de démonstration avec le
premier jour local **à l'heure** (24 relevés) et quatre jours à trois heures, pour
que la page puisse montrer une journée entière en 24 colonnes et une semaine de
sept jours. La vague d'humidité du générateur montait à **116 %** : la page
l'affichait telle quelle (elle montre ce qui est répondu, et c'est le bon
comportement), mais un jeu de démonstration qui ment habitue l'œil à lire
« 111 % ». Le générateur est ramené à 60–96 % et le faux service du conteneur avec
lui ; vérifié à la source (valeurs relues de la réponse) et à l'écran.

### Ce qui reste dû à ce lot

- **20.04** : `weather-section-check.sh` et `qml-compile-check.sh` dans l'image
  20.04 — non faits à la livraison de ce lot, faute d'arbre 20.04 (son image
  d'arm64 n'a pas de `gmake`, et l'image dérivée échoue à l'édition de liens).
  **Levé le soir même** : un arbre **amd64** 20.04 se construit
  (`CLICKABLE_FRAMEWORK=ubuntu-sdk-20.04 clickable build --arch amd64`), et les
  deux outils y passent (`qml-compile-check.sh` 4/4, sonde 37 PASS / quatre
  mutants refusés). Ce qui reste non vu est **l'appareil en 20.04**, pas l'image.
- **Appareil** : collisions tactiles des flèches de jour et de l'icône de
  bascule, rotation avec 24 colonnes, rendu réel du liseré de carte sur un fond
  clair choisi par l'utilisateur, et la liste verticale à 24 colonnes en mode
  clair (vue seulement en sombre) — cette vue n'existe plus depuis M4.9 le soir
  même, remplacée par le glissement horizontal.
- Les validations M5 déjà ouvertes (glissement, hors ligne, cycle de vie, cases
  des agendas du téléphone) ne sont pas avancées par ce lot.

## 29 décembre 2026 — premier lancement sur l'appareil : trois correctifs

Le mainteneur a ouvert la page sur son téléphone le 29 décembre et a envoyé la
capture. Elle dit deux choses, et aucune des vérifications du lot M3 ne les
disait.

**1. La page tourne sur l'appareil.** En-tête « Today » avec le bouton de
rafraîchissement et l'engrenage, ligne d'état « Calendars last answered at 20:04 »
(la copie ancienne est donc bien datée, critère du §3), rendez-vous, appels et
messages locaux rendus, et la page atteignable par glissement depuis l'accueil.
C'est le premier niveau « vu sur l'appareil » de la page, que le conteneur ne
pouvait pas donner.

**2. Ses sections se dessinent les unes sur les autres.** Le titre « Applications
favorites » est posé sur « Agenda », la grille d'icônes sur la météo, la rangée
horaire en colonne à gauche sous les chiffres de l'agenda. Cause, lue dans
`qml/pages/Today.qml` : le délégué de section calculait sa hauteur depuis l'item
chargé (`height: sectionLoader.item ? sectionLoader.item.height : 0`) **et**
ancrait la `Loader` avec `anchors.fill: parent`, donc les ancres imposaient la
hauteur de l'hôte à l'item dont l'hôte tirait sa hauteur. Le cycle ne tombe pas
toujours sur 0 : il s'installe sur la valeur que chaque section tenait au moment
où la colonne s'est posée, ce qui explique que certaines sections (appels,
messages) soient espacées et les autres empilées.

Ce défaut traversait **les quatre niveaux de vérification** du lot : la sonde de
compilation charge le fichier et ne pose rien à l'écran ; les tests purs ne
connaissent que `TodayRules.js` ; le conteneur de démonstration avait rendu la
page **avant** que l'empilement ne se voie (la page y était ouverte d'une autre
façon, et la lecture en a été faite trop vite) ; seul l'appareil l'a montré. La
règle est écrite à deux endroits — dans le fichier (commentaire de l'hôte) et au
§11 du design — et leçon est reprise dans `docs/UI_VALIDATION.md` : **une
capture de la page entière fait partie de la validation d'une mise en page**,
aucune sonde ne la remplace.

**Corrections, dans l'ordre où elles ont été faites.**

| # | Correction | Niveau où elle est prouvée |
|---|---|---|
| C.2 | l'hôte prend `sectionLoader.height`, la `Loader` n'ancre plus rien ; la largeur est **re-liée** à la colonne (`Qt.binding`) au lieu d'être assignée (une assignation gèle la largeur à la valeur de l'instant et ne suit pas une rotation) | `qml-compile-check.sh` 24.04 sur 6 fichiers (0 erreur, arbre reconstruit) ; **capture du conteneur** : agenda, météo, appels, messages empilés sans recouvrement |
| C.1 | la section favoris sort de la page : `Today.qml` ne monte plus `FavoriteApp.qml`, `todayShowFavorites` quitte le bloc `settings` de `Main.qml` (une propriété de moins, 83), les réglages n'en parlent plus, `TodayRules.DEFAULT_ORDER` l'ignore (donc un ordre enregistré par une version antérieure la perd, cas ajouté aux tests). `qml/widgets/FavoriteApp.qml` et `components/ActionLauncher.qml` restent : l'accueil s'en sert | `node tools/tests/run.mjs` ; `qml-compile-check.sh` 24.04 ; capture du conteneur (quatre sections, aucune icône d'application) |
| C.3 | la tuile horaire se lit **dessin / heure / température**, le dessin en tête, avec les fichiers d'icônes du widget (jamais un second jeu) ; le créneau traversé porte le mot « Maintenant » au lieu de son heure, par `TodayRules.nowSlotIndex` (le premier créneau non passé ; `-1` le soir, où la rangée garde ses heures plutôt que de mentir) | `node tools/tests/run.mjs` **193 / 193** (trois cas pour la règle) ; `qml-compile-check.sh` 24.04 ; capture du conteneur : la tuile rendue dans le nouvel ordre, atténuée parce que passée |

**Ce que la capture du conteneur ne montre pas, et qui reste dû.** Le mot
« Maintenant » : à l'heure de la démonstration, tous les créneaux du jour sont
passés, donc la rangée affiche ses heures — c'est exactement la branche `-1`, et
elle est couverte par les tests, mais le mot lui-même n'a pas été vu à l'écran.
Une capture en journée le montrera (M5.3). Reste aussi, inchangé de la liste du
lot M3 : les cases des agendas du téléphone, la rotation, le hors-ligne, et le
20.04 sur appareil.

## 30 décembre 2026 (fin) — « l'application est figée » : la cause n'était pas la météo

Le mainteneur a signalé, sur son téléphone (24.04) : « j'ai pu basculer la section
météo de la vue journée à la vue semaine, mais maintenant l'application est figée ».
La bascule n'y était pour rien. Ce que la mesure a donné, dans l'ordre où elle a été
faite, parce que chacune a fermé une hypothèse que la lecture du code ne fermait pas.

| Ce qui a été mesuré | Résultat | Ce que ça écarte |
|---|---|---|
| `/proc/<pid>/status` | `State: S` puis `T` (suspendue par le cycle de vie), le téléphone répond | un plantage : le processus vivait |
| thread principal QML (`top -H`) | 0 % affiché — **et cette ligne ne prouvait rien** : le pourcentage de `top -H -b -n1` est une moyenne sur la vie entière du thread. Je l'ai lue comme « donc pas notre JavaScript », ce qui était faux : la faute était du QML | rien du tout (mention gardée parce que c'est l'erreur à ne pas refaire) |
| `top -H`, même lecture | le temps cumulé le plus haut dans `QSGRenderThread` (2 min 31 s) | une attente ou un processus oisif : quelque chose reconstruit la scène sans s'arrêter |
| différence de deux relevés de `/proc/<pid>/task/*/stat`, 20 s d'écart | la page fautive à 40 s de CPU par minute, la corrigée à **0 jiffy** | tout le reste : c'est la seule mesure de rythme qui veuille dire quelque chose |
| vue semaine forcée dans le conteneur (`todayWeatherWeekly=true`, six lignes rendues) | **0 jiffy sur 12 s** | la semaine comme cause, au moins en rendu logiciel |
| `uptime` avant / après avoir coupé le lanceur | 1,50 → 0,14 sur 15 minutes | un autre processus que le lanceur |
| journal de l'application | `qml/pages/today/PhoneCalendars.qml:76: QML CheckBox: Binding loop detected for property "checked"`, **treize fois par seconde** | tout le reste : le défaut est nommé, avec son fichier et sa ligne |

**La faute, écrite telle qu'elle était.** La liste des agendas du téléphone, dans les
réglages de la page, liait `checked` à `todayCalendarIds` **et** écrivait ce même réglage
dans `onCheckedChanged`. Un signal de changement n'est pas réservé au doigt : il part
aussi quand la liaison se recalcule, et `OrganizerModel { autoUpdate: true }` rend un
nouveau `collections` à chaque rafraîchissement du téléphone, donc chaque case recréée
passe de `false` à `true`, écrit, et annule la liaison qui vient de lire. Qt imprime une
ligne par boucle et la page reconstruit sa scène sans fin tant qu'elle est à l'écran. Le
rapport avec la bascule météo est l'heure à laquelle elle a été faite, pas une dépendance.

**Ce qui a été dit avant de le savoir, et qui ne tenait pas.** Une tempête de rendu
liée aux `ColorOverlay` de la section météo : la piste était cohérente avec le thread
concerné, elle n'a pas résisté à la ligne du journal. Rien n'est changé de ce côté —
`cached` reste à son défaut — parce que la boucle explique la mesure sans avoir besoin
de cette hypothèse. Le défaut des cases était de toute façon réel et indépendant.

**Correction, et son niveau de preuve.** Le garde est celui déjà utilisé pour les chaînes
de la télévision (`qml/pages/tvguide/Settings.qml:380`) : écrire seulement quand `checked`
ne correspond pas au réglage, ce qu'un rafraîchissement du modèle ne fait jamais et un
tap fait toujours.

| Fichier corrigé | Ce qui écrit maintenant le réglage | Niveau où c'est prouvé |
|---|---|---|
| `qml/pages/today/PhoneCalendars.qml` (agendas du téléphone) | un tap qui contredit le réglage | `qml-compile-check.sh` **4/4** avec l'image 24.04 (Qt 5.15) puis avec l'image 20.04 (Qt 5.12), arbre reconstruit pour chacune ; **sur l'appareil** : **0 ligne** de boucle de liaison pour le lanceur sur une fenêtre de 5 min 22 de navigation, contre **135** sur 2 min 30 avant le correctif, et **0 jiffy sur 20 s** au repos contre 40 s de CPU par minute |
| liste Nextcloud de `qml/pages/today/Settings.qml` | idem | idem — et c'est bien un second défaut mesuré : `qml/pages/today/Settings.qml:728` portait **33** des 135 lignes d'avant |
| `qml/pages/calendar/Settings.qml` | idem | compilation ; la page a été ouverte pendant la mesure, 0 ligne |
| `qml/widgets/event/Settings.qml` | idem | compilation seulement (réglages du widget non ouverts pendant la fenêtre) |

Le détail des 135 lignes d'avant : 102 à `qml/pages/today/PhoneCalendars.qml:76`, 33 à
`qml/pages/today/Settings.qml:728`. Les deux seules lignes « Binding loop » de l'après-coup
sont celles de Lomiri lui-même (`/usr/share/lomiri//OrientedShell.qml:297: QML Shell:
Binding loop detected for property "atDesktop"`), pas du lanceur. Pendant la navigation
(réglages ouverts, météo éteinte puis rallumée, réglages de la page Calendrier), le CPU du
lanceur monte par instants de 0 à 47 % — le travail réel d'un changement de page et d'un
rafraîchissement — et **revient à 0** dès la page posée. Il n'y a plus d'état où la page
consomme sans qu'on y touche.

**Leçon pour les lots suivants, écrite dans `docs/UI_VALIDATION.md`.** Un gel signalé sur
l'appareil se lit avant de se deviner : `top -H -b -n1 -p <pid>` dit **quel** thread
consomme, et le journal de l'application (`journalctl --user`) nomme le fichier et la
ligne. Ces deux lectures sont en lecture seule et ne demandent rien au téléphone ; elles
ont répondu en dix minutes à une question qui, par la lecture du code, en demandait
plusieurs heures — et la réponse n'était pas là où le signalement pointait.
Le point aveugle du conteneur est ici structurel : sans QtOrganizer, **la liste en cause
n'existe pas** à l'écran, donc aucun niveau de vérification disponible ne pouvait la
voir boucler.

**Ce que la même fenêtre a montré et qui reste ouvert.**
- `qml/components/AgendaFeed.qml:133: TypeError: Type error (exception occurred during
  delayed function evaluation)` : **une** occurrence sur l'appareil (07:12), plus **aucune**
  pendant les six minutes d'après correctif, et jamais dans le conteneur. Non expliqué,
  non reproduit ; à reprendre si elle revient, en sachant que c'est le `Qt.callLater` de
  `onModelChanged` qui porte l'exception.
- `qml/widgets/Alarm.qml:50: TypeError: Cannot read property 'width' of null` : quatre
  occurrences, défaut ancien du widget Alarme (le `parent` d'un délégué de `ListView`
  pendant sa destruction), sans rapport avec ce chantier. Écrit au carnet
  (`docs/KNOWN_ISSUES.md`, ligne 36 du filet priorisé), pas corrigé ici.
- Les cases des agendas du téléphone restent à voir **en action** : la page a été ouverte
  sans boucle, mais l'effet d'un décochage sur la liste de la page n'a pas été vérifié.

**Les deux autres écritures non gardées qui restent dans l'application, regardées et
laissées.** Le balayage des `onCheckedChanged` a trouvé deux endroits qui lisent et
réécrivent la même valeur : `qml/pages/home/Settings.qml:856` (un seul interrupteur, hors
`Repeater` : la valeur converge après l'écriture, aucune ligne de boucle dans le journal de
la journée) et `qml/pages/Todo.qml:204` (la case réécrit le rôle `done` du modèle avec la
valeur qu'il vient de rendre : pas de recréation de délégué donc pas de boucle, mais une
écriture en base pour rien à chaque case). Ni l'un ni l'autre n'est une faute mesurée ; ils
sont notés ici pour que le prochain balayage ne reparte pas de zéro. La règle, elle, est
écrite : **une case dont `checked` vient d'un réglage ne compare d'abord avec ce réglage
avant d'écrire** (`docs/KNOWN_ISSUES.md` §2.39).

## 30 décembre 2026 (fin de journée) — quatre défauts d'affichage signalés sur l'appareil

Le mainteneur a renvoyé deux captures et six phrases. Deux se lisaient comme un
réglage qui désobéit, quatre comme un dessin raté. Les deux premières ont été
**mesurées avant d'être touchées**, et ce n'est pas un réglage cassé.

### Ce que le profil du téléphone répondait

`todayWeatherSlices=8`, `todayWeatherStartHour=3`, `todayWeatherEndHour=21` : la
fenêtre est **appliquée**, elle va bien de 03:00 à 21:00. La journée dessinée sur la
capture allait de 06:00 à 18:00 — cinq colonnes sur huit — parce que la réponse du
service, en pas de trois heures, **démarre à 06:00** : la tranche 03:00 existe dans
la fenêtre et n'a aucun relevé, et `WeatherRules.sliceDay` refuse de dessiner une
colonne sans relevé (règle écrite le 30 décembre, sous test). Le réglage n'était
donc pas ignoré ; **le texte d'aide ne le disait pas**, et se lisait comme une
promesse non tenue. Réécrit (`qml/pages/today/Settings.qml`) : il nomme maintenant
la seconde raison des colonnes manquantes.

Ce que le mainteneur attend à la place de cette règle **reste à dire** (tâche
M4.10) : dessiner une colonne vide pour une heure sans relevé change `sliceDay`, ses
tests et le design §12.2 — ce n'est pas un ajustement de largeur. Je n'ai pas pris
la décision à sa place.

### Ce qui a été corrigé

- **La liste des agendas du téléphone se peignait sur la section Nextcloud**
  (« les calendriers se superposent »). Le `Loader` de `qml/pages/today/Settings.qml`
  prenait `item.height`, et la racine de `qml/pages/today/PhoneCalendars.qml` est une
  `Column` : la hauteur propre d'un positionneur reste **0**, ses enfants ne sont
  comptés que dans `implicitHeight`. Le Loader réservait donc 0 px pendant que ses
  cases s'affichaient là où elles voulaient. Corrigé par `item.implicitHeight`, écrit
  à `docs/KNOWN_ISSUES.md` §2.40 (ligne 37 du filet priorisé). **Aucun outil de
  `tools/` ne voit cette classe de défaut** : un layout faux n'imprime ni erreur ni
  avertissement, ce sont des pixels. C'est une capture qui l'a montré, une capture
  qui le vérifiera.
- **Une colonne ne descend plus sous ce qui se lit** (`minColumnWidth` `gu(4)`, la
  ligne la plus longue étant le vent) : la journée déborde de la section et le doigt
  la **glisse** horizontalement. Cela remplace le repli vertical du 29 décembre, que
  ce plancher rendait inaccessible — plus de largeur où il se déclencherait. Le bloc
  n'est pas détruit sans trace : il vit dans le commit `6271c20` et son contrôle
  (`repli-vertical` dans la sonde) est remplacé par trois contrôles de largeur et un
  quatrième mutant (`sans-plancher`), pas supprimé en silence.
- **La taille** : icône de la journée `gu(2.5)` → `gu(3.4)`, heure `gu(1)` → `gu(1.1)`,
  température `gu(1.2)` → `gu(1.4)`, table `gu(8)` → `gu(11)` ; la semaine suit
  (icône `gu(2.4)`, rangée `gu(2.6)`).
- **Le vent se dessine, il ne s'épelle plus** : `qml/pages/today/WindArrow.qml`,
  tourné par `WeatherRules.windArrowRotation`. La convention est écrite dans la règle
  pure et sous test : le code du service dit **d'où** vient le vent, une flèche pointe
  **où va l'air**, donc au cap à l'envers — `S` ne tourne pas, `N` fait demi-tour,
  `SW` part de 45 degrés à droite. Un code inconnu ou absent répond `null` et la vue
  ne dessine **rien** : une direction inventée se lirait une relevée réussie. Le
  dessin est fait de quatre `Rectangle` : un caractère `↑` dépendrait d'une police
  portant ce codepoint sur les deux images (rien ne l'a vérifié), un `Canvas` serait
  une surface de peinture par colonne (24 au réglage le plus large), et un asset ne
  pourrait pas suivre l'encre du thème.

### Les niveaux de vérification, tenus séparés

| Niveau | Ce qui a tourné | Résultat |
|---|---|---|
| Compilé | `clickable build --arch amd64` dans l'image 24.04, puis dans l'image 20.04 | `rc=0` dans les deux ; `po/` restitué après chaque build |
| Règles pures | `node tools/tests/run.mjs` | **216 / 216** (deux cas de plus : les seize codes de la boussole, et `constructor` / `toString` qui ne doivent pas répondre un cap par le prototype) |
| Sonde de section | `sh tools/debug/weather-section-check.sh`, image 24.04 **et** image 20.04 | **`checks=37 failures=0`** dans les deux, quatre mutants refusés dans les deux (`sans-reglage` 9 échecs, `sans-jour` 4, `sans-abonnement` 1, `sans-plancher` 3) |
| Compilation QML avec imports | `tools/debug/qml-compile-check.sh` sur les trois fichiers touchés | **3/3** avec l'image 24.04 ; **4/4** avec l'image 20.04 (arbre reconstruit avec `CLICKABLE_FRAMEWORK=ubuntu-sdk-20.04`) |
| Conteneur de démonstration | build neuf copié dans `lm-demo`, application lancée, deux captures | **la page n'y a pas été revue** : le profil de ce conteneur n'a pas la page « Aujourd'hui » dans sa liste (`page=` vide), les deux taps visés sont restés sur l'accueil, et écrire ce profil serait une écriture — la capture ne montre donc que la météo de l'accueil |
| Appareil | capture **en lecture seule** (`mirscreencast`, aucun geste injecté) à 09:32, sur le build installé (vérifié : `WindArrow` cité deux fois et `minColumnWidth: units.gu(4)` à la ligne 209 du fichier installé) | la journée en colonnes avec ses flèches, à l'écran sur le téléphone du mainteneur — section suivante |

Un détail de la sonde, parce qu'il a faussé une lecture : `checks=37` n'a pas été
trouvé en comptant les `check("…")` du fichier, il est venu du **rapport** d'une
cible réelle. Écrire `EXPECTED=36` d'après le diff a fait échouer la première passe
avec un message disant que la cible réelle ne rendait pas le compte — c'est le
message qui a raison, et le diff qui ment sur ce que le fichier évalue.

## 30 décembre 2026 (soir) — la journée en colonnes est vue sur l'appareil, et l'application meurt une fois

Le mainteneur a relancé l'application après le lot et a signalé une mort brutale.
Le journal de l'appareil (28 décembre 15:47 → maintenant, lecture seule) et une
**capture en lecture seule** (`mirscreencast`, aucun geste injecté, aucun fichier
écrit sur le téléphone) répondent aux deux points séparément.

### Ce que la capture de 09:32 montre du lot météo

Le build installé est bien celui du lot : `WindArrow` est cité deux fois dans le
`WeatherSection.qml` installé et `minColumnWidth: units.gu(4)` s'y trouve à la
ligne 209. Sur l'écran, en portrait et en mode sombre, à ses réglages
(`8` tranches, `3` à `21`) :

- la carte météo tient sa largeur avec **cinq colonnes** (06:00, 09:00, 12:00,
  15:00, 18:00), chacune à l'heure d'ouverture, l'icône du ciel teintée de
  l'encre du thème, la température moyenne (`11° 11° 10° 9° 7°`), le vent et
  **sa flèche** (`5.15`, `6.95`, `4.04`, `4.95`, `6.02`), l'humidité moyenne
  (`93 94 94 92 85 %`) ; la colonne traversée (09:00) est encadrée ;
- **les flèches tournent** : trois orientations distinctes sur les cinq
  colonnes (vers le haut-droite, vers la droite, vers le bas-droite). C'est la
  première fois qu'une direction de vent se voit sur un écran réel, et elle
  vient du code du service, pas d'un dessin fixe ;
- la carte est **lisible** aux tailles neuves (`gu(3.4)` pour l'icône du jour,
  table à `gu(11)`) — le « trop petit et peu visible » du signalement ne se
  retrouve pas à cinq colonnes ;
- **cinq colonnes alors que la fenêtre demande `3` à `21`** : c'est exactement
  le diagnostic de M4.10, confirmé sur l'appareil — la réponse en trois heures
  commence à 06:00, donc `03:00` et `21:00` n'ont pas de relevée et
  `sliceDay` les laisse tomber. Le texte d'aide réécrit dit cette chose-là.

Ce que la capture ne dit pas, parce qu'elle ne le montre pas : le glissement du
doigt d'une journée à 24 colonnes (à cinq colonnes rien ne déborde, donc rien ne
se glisse), la vue semaine (le téléphone est en vue du jour), le mode clair, la
rotation, et la taille des cibles tactiles des flèches.

### La mort par `SIGSEGV` de 09:28:02

Une seule dans tout le journal conservé (les sorties du 29 décembre sont
`status=9/KILL`, des tueries délibérées pendant les installations). Les faits,
dans l'ordre :

1. 09:28:00-02 — navigation : les abonnements `nextcloud-calendar` montent et
   descendent (2 → 3 → 2 → 3), les frames coûtent 69 à 72 ms ;
2. 09:28:01 — le lanceur résout l'application Agenda
   (`qml: Agenda`, `calendar.ubports_calendar_1.3.1`, son icône) : le
   mainteneur a touché un événement ;
3. 09:28:02 — la dernière ligne de l'application est
   `qml/widgets/Alarm.qml:50: TypeError: Cannot read property 'width' of null`,
   `qtmir.sessions: onSessionStopping` est imprimée **avant** la mort, et
   `ApplicationManager` déclare ensuite l'application « not managing » ;
4. `Main process exited, code=killed, status=11/SEGV`, `Consumed 17.198s CPU`.

Ce que cela ne dit pas : **la cause**. L'appareil n'a ni core, ni `/var/crash`,
ni `coredumpctl` — il n'y a donc pas de pile. Le même `TypeError` est apparu 30
fois aujourd'hui et 57 fois la veille sans tuer l'application, il n'est pas une
preuve. Ce qui est mesuré, c'est le contexte : l'application est morte **pendant
l'arrêt de sa session**, une seconde après le lancement d'une autre application.
Rien dans le journal ne rattache cette mort à la page « Aujourd'hui ».

Suite proposé au mainteneur (lecture seule de mon côté) : `adb shell
"journalctl --user -f"` pendant qu'il refait « ouvrir Aujourd'hui → toucher un
événement → laisser Agenda passer au premier plan → revenir ». Si cela se
reproduit, l'ordre de destruction de `qml/widgets/Alarm.qml` (dont le délégué
lit `parent.width`) est le premier suspect, et c'est un défaut de l'accueil, pas
de ce chantier (`docs/KNOWN_ISSUES.md` lignes 36 et 38).

## 30 décembre 2026 (nuit) — le « ? » des heures, et l'en-tête qui ne saute plus

Deux retours du mainteneur, reçus après la capture de 09:32 :

- **M4.10 tranché** : « si l'absence de colonne est due à des données du back
  manquantes alors le comportement actuel est bon », et la page de réglages doit
  porter un **« ? »** qui l'explique. La règle `sliceDay` ne bouge donc pas (les
  tests restent ceux du 30 décembre). `today/Settings.qml` gagne
  `weatherHoursHelp()` et une icône `help` au bout de la phrase « From 0 to 24… » :
  le dialogue `CardDialog` de la page, titré « Weather day », dit que la fenêtre
  choisit les heures mais n'invente pas de relevé, et que le service ne répond que
  pour les heures qu'il couvre (souvent toutes les trois heures à partir de 06:00).
  Vu au conteneur : le « ? » est dessiné à côté de la phrase, le dialogue s'ouvre,
  se lit et se ferme (`helpdlg`).
- **En-tête de journée refait (M4.11)** : « revoir le bouton Today lorsqu'on
  change de jour pour la météo… le remplacer par une icône, le placer à droite et
  respecter la hauteur de ligne pour ne pas avoir un décalage vers le bas au
  changement de jour ». L'ancien en-tête était un `Row` dont l'enfant *Today* était
  un `Button` textuel qui n'apparaissait qu'en changeant de jour, plus haut que la
  date : la ligne grandissait et toute la page descendait. Le nouvel en-tête est un
  `Item` ancré, haut d'une seule ligne (`dayLabel.implicitHeight`) ; la date est
  élidée sur une ligne (`elide: Text.ElideRight`, `maximumLineCount: 1`) ; le
  retour à aujourd'hui est l'icône `calendar-today` (présente dans le thème Suru
  des deux images, vérifié), **au bout droit**, posée en permanence et masquée
  (`visible: dayOffset !== 0`) plutôt que retirée — la flèche « suivant » reste
  donc à la même place. Clavier : `activeFocusOnTab`, Entrée et Espace,
  `Accessible.name`, `FocusFrame` (d'où l'import `../components`, absent de ce
  fichier jusqu'ici).
  **Vu au conteneur** : « Today · 30 Dec 2026 » -> « Tomorrow · 31 Dec 2026 » ->
  « Sunday 27 December · 27 Dec 2026 », la carte météo et la ligne d'en-tête aux
  mêmes pixels dans les trois états, l'icône présente seulement quand le jour lu
  n'est pas aujourd'hui, et un clic dessus ramène à « Today » (`back1`, `dayp2`,
  `daym3`, `backtoday`).
  **Reste à l'appareil** : le même geste au doigt.

## 30 décembre 2026 (dernier lot) — tout ce que dit la page ne parle que du jour choisi

**La demande, telle quelle.** « points observer à corriger : # Page Today :
L'agenda, les appels et messages doivent être uniquement ceux du jour choisi. Si
le jour choisi n'est pas aujourd'hui alors dans l'encadré météo, il ne faut pas
mettre en surbrillance une colonne en particulier. » Deux règles, chacune appliquée
là où la décision se prend, et chacune avec son moyen de vérification.

**Ce qui a été écrit.**

| Fichier | Ce que ça change |
|---|---|
| `qml/pages/today/AgendaSection.qml` | `days: 1` : la page montre la journée de son en-tête, pas les suivantes ; l'état vide dit « Nothing scheduled on this day. » |
| `qml/pages/today/Settings.qml`, `qml/Main.qml` | le groupe « Calendar window / Days shown », la fonction `applyAgendaDays` et la clé `todayAgendaDays` disparaissent avec la règle (règle 1 d'`AGENTS.md` : une clé lue ou écrite doit être déclarée — ici elle n'est plus ni lue ni écrite) |
| `qml/widgets/Lastcall.qml`, `qml/widgets/Lastmessage.qml` | `dayScoped` (faux par défaut) et `dayOffset` : quand la page allume le premier, la liste vient d'un `HistoryEventModel` filtré sur les bornes du jour, le `HistoryThreadModel` restant la source des noms ; éteint, le widget d'accueil est inchangé, et les bornes posées à `""` ne réclament au daemon qu'un ensemble vide |
| `qml/pages/Today.qml` | la page allume `dayScoped` et injecte `dayOffset` sur ce qui déclare ces propriétés (même précaution que pour `count`, §2.21) ; le commentaire qui assumait « les appels et messages ne suivent pas la date » est remplacé par la règle contraire |
| `qml/pages/today/TodayRules.js` | `highlightedIndex(index, dayOffset)` (rend `-1` hors du jour de l'horloge, et pour tout index qui n'est pas un nombre positif) et `historyDayRange(now, dayOffset)` (les bornes SQL du jour local) |
| `qml/pages/today/WeatherSection.qml` | `nowIndex` passe par `highlightedIndex` ; `weekNowIndex` apparaît, et la vue semaine compare `index === weekNowIndex` au lieu de `index === 0` pour son fond, son liseré et son gras |
| `tools/debug/history-day-check.sh`, `tools/debug/historydayprobe/main.qml` | la sonde neuve qui compare le filtre de jours à SQL, jour par jour, dans le container de demo (voir plus bas) |
| `tools/tests/todayrules.test.mjs` | les bornes du jour et la surbrillance, sous tests purs |

**Une hypothèse fausse, démontée par mesure avant d'être livrée.** `historyDayRange`
avait d'abord été écrit en **UTC** (« le service stocke en UTC »). Trois mesures
dans le container de demo, le 30 décembre, ont dit l'inverse :

- le module `Lomiri.History` ne lit **pas** le fichier SQLite : une base posée dans
  un `HOME` de rechange ne rend rien, alors que la même base au `HOME` réel rend ses
  lignes — c'est le daemon (`/usr/libexec/lomiri-history-daemon`, `history-daemon`
  sur 20.04) qui répond, avec la base qu'il a ouverte ;
- les horodatages comparés sont des **chaînes en heures locales** : une plage
  `2026-12-19 00:00:00`–`2026-12-20 00:00:00` rend les lignes du 19 telles qu'elles
  sont écrites, à `TZ=UTC` comme à `TZ=Asia/Tokyo` ;
- `HistoryFilter {}` — le filtre vide que les widgets posent sur leurs
  conversations — **ne rend aucune ligne** sur un `HistoryEventModel` (0, quand un
  filtre avec valeur rend 5). C'est ce qui impose de garder le modèle de
  conversations non filtré pour l'accueil, et de vider les bornes du modèle de jours
  tant que `dayScoped` est faux.

Le fichier écrit compare donc des champs **locaux** (`getFullYear`, `getHours`),
seul chemin qui suive ce que le daemon stocke ; `setDate` traverse le changement
d'heure d'été au lieu d'ajouter 24 heures.

**La sonde du jour, et ce qu'elle a fallu pour qu'elle prouve quelque chose.**
Elle ne pouvait pas s'inventer une fixture (le daemon répond pour sa base) : elle
lit donc le journal réellement seedé du container et compare, pour chaque jour où
SQL compte des lignes plus « aujourd'hui » et « demain », le nombre de lignes que
rend le modèle au nombre que compte SQL. Elle est verte dans les deux images
(15 contrôles chacun, `lm-demo` et `lm-demo-2004`), frontière de minuit comprise :
le message du 29 à 00:03 n'est pas du 28. Deux mutants la refusent, comme il faut
: borne haute retirée (le 18 rend « messages n=5 attendu=0 ») et filtre posé sur
les **conversations** au lieu des événements — et ce second mutant dit plus que
prévu : le `HistoryThreadModel` a rendu les lignes du surlendemain pour la veille,
**comme si le filtre d'intersection n'avait jamais été appliqué**. Un jour ne se
filtre donc que sur les événements ; c'est ce que font les deux widgets.

Deux trappes de fabrication, mesurées le même jour : `new Date(a, m, j)` attend le
**mois à zéro base** (avec 12, la sonde comparait janvier 2027 et passait à côté de
tout), et une erreur QML ne doit jamais être filtrée à la source du rapport — la
sonde imprime ses `CHECK` et le script refuse toute ligne d'erreur.

**Un troisième contrôle né d'un doute sur les noms.** La sonde ne prouvait que le
**nombre** de lignes du jour ; or une ligne s'affiche avec un contact, et les deux
widgets le cherchent dans le `HistoryThreadModel`. Le contrôle
`rattachement-conversations` vérifie donc que **chaque événement du journal retrouve
sa conversation** (`threadId` présent et présent dans le modèle de conversations),
avec un délai d'attente mesuré — sinon un modèle vide rendrait « aucun orphelin »
par accident. Il est vert à 15 contrôles dans les deux images et refusé par un mutant
qui cherche la jointure du côté des conversations **d'appels** quand les événements
comparés sont des SMS (`orphelins=5`).

Ce doute a été vidé par deux sondes ponctuelles dans les containers, et il a trouvé
un défaut que la lecture du code laissait passer (mesuré 30 décembre, §3.6 de
`docs/KNOWN_ISSUES.md`) :

- un **événement** porte `threadId`, `senderId`, `textMessage` et le `contactId` d'un
  appel, mais le `participants` d'un SMS y est **vide** — le contact d'un message ne
  vient donc que de sa conversation ;
- une **conversation** rend ses participants en **numéros nus** (`["33612345678"]`)
  là où l'événement écrit `tel:+336…`, et les délégués construisent
  `tel:///…`/`message:///…` avec cette chaîne.

Les deux widgets ont donc été corrigés : ils demandent maintenant la conversation
avec le `threadId` porté par l'événement (et non seulement celui de `properties`),
et le repli sur l'événement **retire `tel:`** — sans quoi le lien devient
`tel:///tel:+…`. C'est le genre de détail qu'aucune compilation ni aucune capture
d'écran d'une page vide ne montre.

**Ce qui a été vérifié, et à quel niveau.**

| Niveau | Commande | Résultat |
|---|---|---|
| Nœud | `node tools/tests/run.mjs` | 218/218 (dont les deux règles pures) |
| Sonde QML | `sh tools/debug/history-day-check.sh` | conforme dans `lm-demo` ; conforme dans `lm-demo-2004` |
| Sonde QML | `sh tools/debug/weather-section-check.sh` | à relancer sur l'arbre reconstruit (41 contrôles attendus, six mutants) |
| Syntaxe | `sh tools/debug/connections-syntax-check.sh` | 0 handler en forme inline |
| Build | `CLICKABLE_FRAMEWORK=... clickable build --arch amd64` | en cours sur les deux frameworks |
| Container de demo | `clickable_debut_tool_kit` + `driver/scenario.py` | les deux demandes vues à l'écran dans `lm-demo` (24.04), voir ci-dessous |
| Appareil | — | rien de ce lot n'est vu sur un téléphone |

**Vu à l'écran dans le container de demo (24.04), pas sur le téléphone.** Le build
amd64 du lot a été recopié dans `lm-demo`, l'application relancée, et le pilote de
scénario a fait le geste du mainteneur : onze touches sur la flèche arrière posent
« Saturday 19 December · 19 Dec 2026 », l'agenda passe de deux rendez-vous à
« Nothing scheduled on this day. », les appels et les messages ne listent plus que
des lignes du 19 avec leur contact **et** leur texte (l'appel de 10:47 à Demo Support
Lutin Labs, le SMS de 10:54 d'Anais Bernard). Une touche vers l'avant pose
« Tomorrow · 31 Dec 2026 » : la vue semaine garde ses cinq rangées mais **aucune
n'est encadrée ni en gras**, alors que la rangée « Wed 30 » l'était trente secondes
plus tôt, et l'agenda ne montre plus que l'événement du 31. Le 30 décembre, jour sans
activité du journal seedé, les deux widgets disent bien « No calls on this day » et
« No messages on this day » sans faire remonter le 19.

Pour contrôler l'accueil il a fallu rallumer ses deux widgets (`widgetVisibleLastcall`
et `widgetVisibleLastmessage` passés à vrai dans le fichier de settings du container,
application arrêtée avant et profil rendu après) : ils listent leur historique récent
sans jour réclamé, **une ligne par conversation** là où la page du jour prend une
ligne par message. Le profil du container est donc revenu à son état d'avant.

**Signalement au mainteneur (corriger ici dépasserait la page).** La fenêtre
d'agenda commune au widget d'accueil s'ouvre à **00:01** (`AgendaMerge.dayBaseline`)
et se ferme 24 h plus tard : un rendez-vous posé entre 00:00 et 00:01 du jour
choisi manque, et un rendez-vous exactement à 00:01 du lendemain y entre. C'est le
comportement du widget depuis toujours ; y toucher changerait la liste de
l'accueil, ce que la page « Aujourd'hui » ne décide pas. C'est écrit dans
`design-page-aujourdhui.md` §13.1 plutôt que corrigé en passant.

## 30 décembre 2026 (deuxième soirée) — l'en-tête se vise, le jour se nomme, la journée liste ses alarmes

Le mainteneur a refait la tournée de la page sur l'écran et rendu cinq points :

> rendre la zone sensible des chevron < > un peu plus large et augmenter l'écart à
> droite entre > et l'icône d'aujourd'hui. Indiquer le jour « Mercredi - 30 déc.
> 2026 » à la place de « Today - 30 déc. 2026 ». pareille pour « Tomorrow… ». Pour
> les jours autres que le jour actuel ne pas mettre la ligne nb event, nb calls, nb
> messages. Pour la date du jour revoir la ligne nb event, nb calls, nb messages en
> remplaçant le text par les icônes. Sur la page Today et dans les settings,
> ajouter la possibilité de lister les alarmes du jours.

Le lot est écrit le soir même (`tasks-page-aujourdhui.md` M4.16 à M4.20, conception
`design-page-aujourdhui.md` §14) : trois zones de `gu(4)` pour les commandes du
jour avec `gu(2)` d'écart, `Qt.formatDateTime(shownDay, "dddd")` à la place de
*Today / Yesterday / Tomorrow*, bilan réservé au jour de l'horloge et rendu en
icônes, et une cinquième section, `today/AlarmsSection.qml`, qui lit `AlarmModel`
de `Lomiri.Components` sans rien écrire.

### Ce que la couche alarme a répondu avant qu'on écrive la règle

Rien de ce qui suit n'est déduit des en-têtes : `docker exec` dans `lm-demo`, un
`AlarmModel` posé par `qmlscene`, et `plugins.qmltypes` des deux images.

| Ce qui était demandé | Ce que le service a rendu |
|---|---|
| les valeurs des bits de jours | lundi `1` … dimanche `64`, `Daily 127`, `AutoDetect 128`, `OneTime 0`, `Repeating 1` — conformes aux deux images |
| une répétée « lundi + mercredi » | `daysOfWeek=5` écrit, relu `5`, `date` = la prochaine occurrence (lundi 4 janvier 09:25) |
| une ponctuelle | `type=0` **et `daysOfWeek` renseigné** (16, le vendredi de sa date) : la règle regarde donc le `type` **avant** les bits |
| une alarme posée dans le passé | refusée à l'écriture, deux ponctuelles du matin n'ont jamais atteint le modèle |
| l'heure d'une répétée | l'heure murmurée à `date`, sans réinterprétation (une quotidienne de 11:55 posée le 30 ressort le 31 à 11:55) |
| `refresh()` | présent sur le modèle des deux images |

La page ne écrit pas : après une session du launcher avec le fichier de test en
place, son md5 est inchangé.

### Et la tournée d'écrans a trouvé deux défauts (M4.21)

C'est la partie utile du lot. Deux captures dans `lm-demo`, mercredi et jeudi, avec
cinq alarmes de test :

| Attendu | Vu | Ce que c'était |
|---|---|---|
| le jeudi ne porte que la quotidienne | le jeudi portait les **trois** alarmes du mercredi | la section lisait `shownDay`, une propriété **dérivée** de `dayOffset`, dans `onDayOffsetChanged` : le gestionnaire s'exécute avant que le moteur ne recalcule la liaison, il lit le jour d'avant. Mesuré dans les **deux images** (`tools/debug/derived-property-lag-check.sh`), et la sonde refuse une copie où la valeur revient fraîche |
| une journée lue du matin vers le soir | « 18:30 Course / 06:15 Reveil / 09:25 Revue de code » | le service répond dans l'ordre où les alarmes ont été écrites. Corrigé par `TodayRules.sortAlarmRows`, sur les minutes locales et non sur l'instant |

Ni l'un ni l'autre ne se voyait à la compilation, au journal, ou à la lecture du
code : les fichiers passaient la compilation dans les deux images et aucune ligne n'était
imprimée. Consignes écrites dans `AGENTS.md` (ne pas lire une propriété dérivée de
son signal dans son gestionnaire) et `docs/KNOWN_ISSUES.md` §2.41.

### Les niveaux de vérification, tenus séparés

| Niveau | Commande | Résultat |
|---|---|---|
| Nœud | `node tools/tests/run.mjs` | **227/227**, dont cinq cas `alarmRingsOnDay` et quatre cas `sortAlarmRows` |
| Mesure de moteur | `sh tools/debug/derived-property-lag-check.sh` | conforme dans les deux images (24.04 et 20.04) ; montré refusant une copie où la valeur revient fraîche |
| Syntaxe | `sh tools/debug/connections-syntax-check.sh` | 0 handler en forme inline |
| Mesure de couche | `docker exec` dans `lm-demo`, quatre sondes QML | le tableau ci-dessus |
| Container de demo (24.04) | `clickable_debut_tool_kit` + `driver/scenario.py`, trois tournées | le nom du jour, les zones de l'en-tête, la carte Alarms avec ses trois alarmes du mercredi **dans l'ordre des heures**, celle du lendemain réduite à la quotidienne, celle du 1er janvier réduite à la ponctuelle, le bilan du jour vide rendu en trois icônes et zéros, les deux textes vides de la carte, la cinquième ligne des réglages |
| Build | `clickable build --arch amd64` (24.04) | vert, `AlarmsSection.qml` installé |
| Build + sonde QML | les deux frameworks, `qml-compile-check.sh` | à relancer sur l'arbre portant les deux correctifs |
| Appareil | — | rien de ce lot n'est vu sur un téléphone |

### Ce que la seconde tournée d'écrans a rendu (30 décembre, après les correctifs)

Trois tournées dans `lm-demo` (24.04), avec le journal d'alarmes remplacé à la main
pendant que l'application est arrêtée — et le bon fichier : c'est
`~/.local/share/launchermodular.lut11/alarms.json` que le launcher lit, celui sous
`QtProject/` ne change rien à l'écran (mesure du soir même, consignée dans
`toolKit/docs/DEBUG_README.md` §6.1septi).

| Attendu | Vu | Ce que ça ferme |
|---|---|---|
| une journée lue du matin vers le soir | « 06:15 Réveil / 09:25 Revue de code / 18:30 Course » (`today-a8-tri-alarms.png`) | le premier des deux défauts |
| le lendemain pour le lendemain | jeudi 31 : une ligne, « 06:15 Réveil » ; vendredi 1er janvier 2027 : une ligne, « 10:40 Ponctuelle janvier » (`today-a5-jeudi-alarms.png`, `today-a8-premier-janvier-alarms.png`) | le second défaut, et au passage qu'une ponctuelle ne paraît que le jour qu'elle porte |
| le bilan du jour de l'horloge en icônes | « Wednesday · 30 Dec 2026 » suivi de trois icônes et de leurs zéros (`today-a8-vide-header.png`) ; la ligne absente les 31 et 1er | la demande « remplacer le texte par les icônes », et le fait qu'elle ne paraisse pas ailleurs |
| le texte vide, dans ses deux sens | « No alarm rings on this day. » quand le téléphone porte deux alarmes qui ne sonnent pas ce jour-là ; « No alarm is set on this phone. » journal vide (`today-a8-vide-alarms.png`, `today-a7-aucune.png`) | les deux phrases promises par la spécification |
| la cinquième ligne des réglages | « Alarms » avec son interrupteur et son « ? », entre Agenda et Last calls (`today-a5-reglages.png`) | la seconde moitié de la demande (réglages) |

L'agenda était éteint dans ce container (`todayShowAgenda=false`, remis depuis), pour
que le jour de l'horloge soit vide : la ligne de bilan n'y porte donc que trois
icônes — ce qui est la règle, une section éteinte n'est pas comptée. Le quatrième
icône (l'agenda) reste à voir sur un téléphone où la journée est vide.

## L'appareil rebranché (30 décembre au soir)

Le téléphone était connecté et le build du lot installé dessus (paquet arm64,
version 2.5.0). Trois choses à en dire, dans l'ordre de ce qu'elles valent :

- **le gel du matin n'est pas revenu.** Le journal de la session installée ne
  contient **plus une seule** ligne `QML CheckBox: Binding loop detected for
  property "checked"` de `qml/pages/today/PhoneCalendars.qml:76`, quand les sessions
  du 29 décembre et du matin du 30 décembre en comptaient des salves de 17 à 34
  (`docs/KNOWN_ISSUES.md` §2.39). C'est la validation **sur l'appareil** du correctif
  de boucle de hauteur — la seule qui comptait pour cette ligne.
- **un défaut trouvé là, corrigé le soir même** : `qml/widgets/Lastcall.qml:312:
  TypeError: Cannot call method 'toLocaleString' of undefined`. Une ligne de
  l'historique du téléphone n'avait pas d'horodatage, et le delegate commun des deux
  widgets d'historique l'appelait sans garde. La ligne reste, son heure est laissée
  vide, dans les deux widgets (§2.44, tâche M6.2). Les conteneurs de demo ne peuvent
  pas tomber là-dessus : leur journal seedé horodate tout.
- **un défaut vu sur le même écran, hors du chantier** : le widget Événements de
  l'accueil coupe les titres au bord de l'écran, sans élision (backlog §5 ligne 41).
  Consigné, pas corrigé ici.

Reste à l'appareil après ce correctif : la revue M6.3 (relancer, ouvrir l'accueil et
la page du jour, vérifier que la ligne a disparu du journal), et les points M5.1 à
M5.7 déjà listés — dont le nom du jour dans la langue du téléphone, que seul son
écran donne.
