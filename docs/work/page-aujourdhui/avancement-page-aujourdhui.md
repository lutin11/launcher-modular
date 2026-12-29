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
     **unique** (`Main.qml:949 selectedCalendarIds`), utilisé par le widget
     (`qml/widgets/Event.qml:110`) : cocher dans les réglages d'Aujourd'hui
     changerait donc aussi le widget ;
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

- **pas de capture d'écran possible sur cet appareil dans cet environnement** :
  `mirscreencast` échoue (`Failed to load hybris linker … cannot allocate memory
  in static TLS block`), `/system/bin/screencap` échoue (`libandroidicu.so not
  found`), `/dev/fb0` n'existe pas. La validation appareil de cette page
  s'appuiera donc sur le journal, le fichier de profil et SQL, ou sur une capture
  que le mainteneur fait lui-même ;
- **un device `uinput` branché pendant que l'application tourne ne lui parvient
  pas** : le composeur le voit (`Input device added: … TouchScreen`) mais
  l'application imprime, à chaque geste, `QObject: Cannot create children for a
  parent that is in a different thread. (Parent is QInputInfoManagerMir …)` et ne
  reçoit rien. **Méthode qui marche** : créer le device, le **garder vivant**
  (helper `/tmp/keep_touch.py` sur l'appareil, file d'attente `/tmp/inject.q`),
  puis démarrer l'application, qui l'énumère à son démarrage ;
- **sur Guide TV et TVHeadend, un glissement horizontal pris au milieu de
  l'écran ne change pas de page** : il est avalé par la grille (`Flickable` en
  `HorizontalFlick`, `qml/pages/TvGuide.qml:1010`, `qml/pages/TvHeadend.qml:681`).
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


