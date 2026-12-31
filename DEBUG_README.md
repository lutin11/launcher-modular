# DEBUG_README — Piloter l'interface de Launcher Modular depuis l'hôte

Runbook pour rejouer le débogage de l'UI (captures d'écran, clics, swipe, resize)
avec `clickable desktop` dans Docker, sans outil d'automatisation installé.
Testé le 2026-11-25/26 sur l'hôte : session Wayland (KDE/Plasma), application
lancée via `clickable desktop` sur l'affichage X11 `:1` (XWayland).

## 1. Prérequis et permissions

| Besoin | Vérification | Remarque |
|---|---|---|
| Docker fonctionnel, utilisateur dans le groupe `docker` | `docker ps` | Pas de `sudo` nécessaire |
| `clickable` (clickable-ut) | `command -v clickable` | Utilise déjà les images `clickable/amd64-ut24.04-1.x-amd64` |
| Session graphique ouverte (l'app s'affiche sur l'écran de l'utilisateur) | `echo $DISPLAY` → `:1` | Le script clickable montait `/tmp/.X11-unix` |
| Xauth créée par clickable pour le conteneur | `ls /tmp/.docker.xauth` | À exporter pour les outils X11 côté hôte |
| `python3` + `libX11` + `libXtst` | `python3 -c "import ctypes.util; print(ctypes.util.find_library('Xtst'))"` | Présents sur une session desktop standard ; **aucune dépendance pip** |
| Binaire `ffmpeg` (capture d'écran) | `command -v ffmpeg` | ⚠️ `import` (ImageMagick) est éclipsé par un AppImage OpenCode sur cette machine — utiliser ffmpeg |

Pas de `sudo`, pas d'installation : les helpers n'utilisent que `ctypes` sur
`libX11`/`libXtst`. Les événements synthétiques ne sortent pas de la session X
de l'application.

## 2. Lancer l'application (desktop, framework 24.04)

```sh
cd <repo>
CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable desktop   # tourne au premier plan → le lancer en arrière-plan avec redirection
# journal :
CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable desktop > /tmp/clickable-desktop.log 2>&1 &
```

- Les modifications QML sont copiées dans `build/x86_64-linux-gnu/app/install/`
  à chaque invocation — vérifier son diff avec :
  `grep -n "texte du correctif" build/x86_64-linux-gnu/app/install/qml/Main.qml`
- Arrêt propre : `docker ps` → `docker stop <id>` (un `SIGTERM` sur le conteneur suffit).
- Journal applicatif : `tail /tmp/clickable-desktop.log` (les `console.log` QML y vont).

## 3. Localiser la fenêtre de l'application

```sh
export DISPLAY=:1 XAUTHORITY=/tmp/.docker.xauth
xprop -root _NET_CLIENT_LIST              # liste des IDs de fenêtres
xprop -id 0x2000016 WM_CLASS              # doit contenir "launchermodular.lut11"
```

L'ID change à chaque lancement → l'exporter pour les helpers : `export WIN_ID=0x2000016`.

## 4. Captures d'écran — `tools/debug/xgrab.py`

⚠️ Sous **Xwayland**, la capture du *root* (`ffmpeg -f x11grab -i :1`) est noire :
les fenêtres X sont redirigées. Il faut capturer la **fenêtre elle-même** :

```sh
python3 tools/debug/xgrab.py 0x2000016 /tmp/app.png   # PNG de la fenêtre (XGetImage)
```

Un SIGSEGV au moment de la sortie (après `saved …`) est bénin (nettoyage Xlib).

## 5. Souris clavier — `tools/debug/xact.py`

⚠️ **XTEST ne fonctionne pas sous Xwayland** (le compositeur n'injecte pas les
événements factices ; `xtest` ne lève aucune erreur mais rien n'arrive). Le
script envoie donc de vrais événements synthétiques **par fenêtre** via
`XSendEvent` (coordonnées relatives à la fenêtre de l'app) :

```sh
export DISPLAY=:1 XAUTHORITY=/tmp/.docker.xauth WIN_ID=0x2000016
python3 tools/debug/xact.py origin            # position de la fenêtre sur le root
python3 tools/debug/xact.py sclick X Y        # clic (press+release) dans la fenêtre
python3 tools/debug/xact.py sdrag X1 Y1 X2 Y2 # glisser-déposer (ex. swipe du bord bas)
python3 tools/debug/xact.py key Right         # touche clavier (voir §6.3)
python3 tools/debug/xact.py resize 900 640    # redimensionne la fenêtre
```

Modes `click`/`drag` (XTEST) conservés dans le script mais **sans effet** ici.

### Gestes utiles (fenêtre 360×600)

| Objectif | Commande |
|---|---|
| Retour (flèche haut-gauche des pages empilées) | `sclick 18 20` (ou `sclick 20 26` en grande fenêtre) |
| Ouvrir la barre du bas (item ancré au bord bas) | swipe lent : press en `y = hauteur-1`, puis motions vers le haut (voir `sdrag`) |
| Fermer la barre du bas | `sclick 180 300` (clic sur la couche de fermeture) |
| Swipe haut rapide | préférer des motions progressives de ~8 px tous les ~40 ms |

## 6. Données de test (profils)

- **Le profil utilisé par `clickable desktop` n'est pas celui de l'hôte** : le
  conteneur tourne avec `HOME=/home/phablet`, monté depuis
  `~/.clickable/home`. Le fichier de réglages est donc
  `~/.clickable/home/.config/launchermodular.lut11/launchermodular.lut11.conf`.
- **Sauvegarder avant test** : `cp <conf> /tmp/…bak` et restaurer après. La
  sauvegarde applicative n'a lieu qu'à la destruction propre
  (`Component.onDestruction` de `Main.qml`) ; un `docker stop` ou un `kill -9`
  n'écrit pas → le fichier garde l'état d'avant.
- Les listes (pages, favoris, icônes perso) sont écrites en binaire QDataStream
  échappé par QSettings : on ne les édite pas à la main. Les outils ci-dessous
  le font, avec vérification aller-retour.

### 6.1 Lire et écrire le profil — `tools/debug/qsettings_variant.py`

Format constaté (Qt 5.15, vérifié avec deux sondes C++ qui écrivent puis relisent
le fichier, hors de l'application) :

- un **scalaire** s'écrit en texte simple, sans `@Variant` : `rssAutoRefresh=true`,
  `rssRefreshMinutes=15`. Une chaîne n'est entre guillemets que si Qt y est
  obligée (vide, espace en bout, ou forme de groupe `[...]`) : `cityName=Paris`.
- une **liste** s'écrit **un bloc `@Variant(...)` par élément**, séparés par
  `", "` (forme que cette Qt écrit pour une liste de maps). Un bloc unique de
  type `QVariantList` (type 9) est **aussi bien relu** : c'est la forme que
  produisent les outils, sans les ambiguïtés de quoting de la forme multiple.
- un bloc dont la charge utile contient `"` est **entouré de guillemets**, et une
  guillemet de données s'écrit `\"` ; le `QString` null vaut `0xFFFFFFFF`
  (distinct de la chaîne vide) ; les échappements `\x` sont au plus court
  (`\x5`, et le `a` qui suit devient `\x61` pour ne pas l'absorber).
- les octets imprimables s'écrivent **tels quels** : un vrai profil contient donc
  des `(` littéraux — la longueur d'une chaîne de 40 octets est `0x28`, le
  caractère `(` — et un `)` d'un texte sort en paire `\0)`. `split_units` **ne
  compte donc pas les parenthèses** : chaque `)` est une fin candidate vérifiée en
  décodant le bloc (mesuré le 30 décembre sur le profil de démo, un `page=` de 19
  pages devenait illisible : « unbalanced @Variant( at offset 6178 »).
- le type 67 (`QColor`) est conservé **opaque** (spec 1 octet + 4×`qint16`
  a,r,g,b + 2 octets) : il n'est pas décodé mais réécrit à l'identique.

```sh
python3 tools/debug/qsettings_variant.py list           # les cles du profil
python3 tools/debug/qsettings_variant.py dump page      # une cle, en clair
python3 tools/debug/qsettings_variant.py set rssRefreshMinutes 5
python3 tools/debug/qsettings_variant.py set backgroundMode '"default"'
python3 tools/debug/qsettings_variant.py check          # tout verifier (exit 1 sinon)
```

La valeur est du **JSON** : un texte s'écrit donc entre guillemets JSON à
l'intérieur du shell (`'"default"'`, `'""'` pour une chaine vide), un tableau
comme `'[{"name":"IDEA","icon":"/absent.svg","action":"/bin/true"}]'`.

`check` décode puis réécrit chaque valeur en mémoire et n'échoue que si la valeur
changée n'est pas relue à l'identique ; une simple différence de **forme**
(échappement `\1` au lieu de `\x01`, chaîne non guillemetée) est signalée en
information, ce n'est pas une anomalie. À lancer avant d'éditer un profil créé
par une autre version de Qt.

### 6.1bis Vérifier la compilation des QML — `qml-compile-check.sh`

`clickable desktop` ne signale les erreurs de QML que pour les fichiers qu'il
charge réellement ; une page de réglages non ouverte, c'est un écran blanc au
bout du clic. La sonde compile tout `qml/` (ou une liste de fichiers) avec le
`qmlscene` du conteneur, plateforme `offscreen` :

```sh
sh tools/debug/qml-compile-check.sh                    # tout l'arbre
sh tools/debug/qml-compile-check.sh pages/Rss.qml      # ou des fichiers
```

Un fichier **JavaScript** passé en argument est ignoré et **annoncé comme tel** au
lieu d'être compilé : `QQmlComponent` lit un `.js` comme du QML et répond
« Expected token `numeric literal' », ce qui ressemble à s'y méprendre à un défaut
du fichier (mesuré le 30 décembre 2026 sur `kodi/KodiConfig.js` puis
`today/TodayRules.js`). Un `.js` se vérifie par le harnais `node tools/tests/run.mjs`
quand il est couvert par des tests ; sinon :

```sh
sed '/^\.pragma library$/d' qml/pages/kodi/KodiItem.js > /tmp/x.js && node --check /tmp/x.js
```

Deux mesures qui imposent cette forme : `node --check` sur le fichier **tel quel**
échoue sur la directive (`SyntaxError: Unexpected token '.'` sur la ligne
`.pragma library`, qui est du Qt et non du JavaScript), et `node --check /dev/stdin`
refuse un tube (Node veut un vrai fichier). La commande ci-dessus a été montrée capable
de échouer : une accolade non fermée ajoutée au fichier y est refusée.

Elle a attrapé, sur des fichiers pourtant « ouverts et fonctionnels » à
l'œil, deux erreurs que seul le compilateur voit : `Accessible.live` (propriété
attachée inexistante en Qt 5.15) et `icon.name:` au lieu de `iconName:`.

Trois pièges de `qmlscene`, toutes trois vérifiées dans ce conteneur :

- il **refuse tout argument positionnel** après le fichier (« `x` does not
  exist ») : la liste à vérifier ne peut pas passer en paramètre, elle est
  écrite dans la sonde, générée une fois par lot ;
- ses lignes `console.log` portent le préfixe `qml: ` ;
- il **ne rend pas la main** sur `Qt.quit()` (plateforme `offscreen`) et peut
  même vider son core en fin de course : le `timeout` est donc placé **dans** le
  conteneur (`timeout 240 qmlscene …`), un `timeout` sur le seul client docker
  laisserait le conteneur vivant.

La sonde passe `QT_QUICK_BACKEND=software`, comme `signal-param-probe-check.sh`
et `rss-model-guard-check.sh` : `offscreen` n'a rien à demander à un GPU. Ce
n'est pas une cause établie (voir la règle de lecture ci-dessous, qui est ce qui
permettra de la conclure), c'est l'alignement sur les deux sondes qui, elles,
passent là où celle-ci s'est tue.

D'où les règles de lecture : un lot est jugé sur sa ligne de synthèse, le
résultat est découpé en lots (`PER_BATCH`, 10 par défaut) pour qu'une page qui
bloque à son chargement ne contamine pas les autres, et une exécution sans ligne
de synthèse **n'est pas** un succès. `exit 1` = un fichier ne compile pas,
`exit 2` = sonde interrompue (à relancer), `exit 0` = tout compile.

Depuis le 29 décembre, un lot sans ligne de synthèse **dit pourquoi** : le code
de retour de `docker`, ce qu'il signifie, et les 40 premières lignes de la sortie
du conteneur sont imprimés à la fin (et le lot n'est plus compté dans « fichier(s)
ne compilent pas »). La sonde était incapable de le dire, et c'est ce qui a rendu
rouge sans explication le job `verify` de GitHub Actions à sa première exécution :
dix lots « interrompus (aucun resume) », et le résumé affirmait « 10 fichier(s) ne
compilent pas » alors qu'aucun fichier n'avait été regardé. Mesuré le même jour
avec une image muette (`QML_PROBE_IMAGE=postgres:12`) : `ARRET lot 1 sans ligne de
resume (docker rc=127, commande introuvable dans l'image (qmlscene absent?))` suivi
de `timeout: failed to run command 'qmlscene': No such file or directory`, et
`0 fichier(s) ne compilent pas`. Le code est lu parce que la sortie peut être
**vide** : un `Segmentation fault` dans le conteneur n'imprime rien du tout.
`124`/`137` = lot tué par un timeout, `125` = conteneur non démarré (image ou
montage refusé), `126`/`127` = commande introuvable dans l'image, `139` = core
vidé par `qmlscene` (sans GPU, penser au backend graphique), `134` = `qmlscene`
qui interrompt le processus.

**Le mécanisme du GL coupé est réel, mais ce n'était pas la cause du rouge.** Cette
conclusion a été écrite le 29 décembre d'après la seule coïncidence des délais ; le
durcissement de la sonde a répondu deux heures plus tard, au paragraphe « ce que la
sonde durcie a fini par dire ».

**Le mécanisme du GL coupé, mesuré.** Dans
l'image `clickable/amd64-ut24.04-1.x-amd64`, sur un fichier qui ne fait que
`console.log` puis `Qt.quit()`, avec le GL coupé
(`LIBGL_DRIVERS_PATH=/nonexistent GALLIUM_DRIVER=does-not-exist`) :

| Invocation | Sortie | `docker` rendu |
|---|---|---|
| sans `QT_QUICK_BACKEND` | `qml: SONDE-gl OK`, puis **« Failed to create OpenGL context for format QSurfaceFormat… »**, puis le core vidé | **134** |
| avec `QT_QUICK_BACKEND=software` | `qml: SONDE-gl OK`, rien d'autre | 0 |

Le mécanisme qui rendait le journal muet est donc : **l'interruption frappe
`qmlscene` en cours de lot**, avant qu'il écrive sa ligne de synthèse. C'est ce
que donne le lot `Main.qml`+`Autostart.qml` avec le GL coupé — les deux fichiers
sortent `OK`, puis l'abort, et sur un lot de dix fichiers la coupure arrive au
premier, donc aucun résumé. L'ancienne sonde, qui ne gardait que `OK`, `ERREUR` et
la ligne de synthèse, n'avait alors **rien** à imprimer. Les dix lots rougies se
terminaient en 0,2 s, ce qui est le temps de cet abort, pas d'un lot compilé.

Les neuf autres sondes de `tools/debug/` passaient déjà
`QT_QUICK_BACKEND=software`, ce qui explique qu'elles aient rendu leur rapport
dans les mêmes images. Deuxième effet du durcissement, qui compte autant que le
premier : la sortie du conteneur va dans un **fichier**, donc quand un lot est tué
par le timeout après avoir imprimé son résumé, la ligne est quand même relue — avec
l'ancien tube, un `qmlscene` qui ne rendait pas la main faisait tout perdre.

**Ce que la sonde durcie a fini par dire (même jour, run `52612960897`).** Les lots
interrompus imprimèrent enfin leur sortie, et elle nommait la cause :

```
ARRET lot 1 sans ligne de resume (docker rc=255, code retour 255 du conteneur): …
--- sortie du conteneur, 40 premieres lignes ---
QStandardPaths: XDG_RUNTIME_DIR not set, defaulting to '/tmp/runtime-root'
file:///work/probe.qml:24 Unterminated regular expression literal
```

`probe.qml`, c'est **la sonde elle-même** : la liste des fichiers ne peut pas passer
en paramètre de `qmlscene`, elle est donc écrite dans un fichier QML que le script
génère. Et générer du texte est le seul endroit du script où **le shell a une
importance** : `echo` n'est pas la même commande partout. Sous bash il rend `\n`
comme deux caractères ; sous `dash` — ce qu'est `/bin/sh` sur un coureur GitHub
Actions — il rend un **vrai saut de ligne**. La regex du message d'erreur
(`.replace(/\n/g, " | ")`) se retrouvait coupée en deux, le probe n'était plus du QML
valide, et les onze lots mouraient en une seconde sans regarder un fichier. Le poste
du mainteneur a `/bin/sh` → `bash`, c'est pourquoi la sonde était verte ici et rouge
là-bas. Reproduit le soir même en une ligne :

```sh
dash tools/debug/qml-compile-check.sh pages/Home.qml   # « probe.qml:15 Unterminated … »
```

Deux dispositifs en sortent :

| Dispositif | Ce qu'il prouve | Coût |
|---|---|---|
| `tools/debug/probe-generation-check.sh` | la génération du probe donne **les mêmes octets** sous chaque shell installé (`sh`, `bash`, `dash`, `ash`, `zsh`) ; `GEN=` permet de la lancer sur un mutant | pas de Docker, pas d'arbre, ~1 s |
| le **lot de contrôle** de `qml-compile-check.sh` | le premier lot de toute exécution est un QML écrit par la sonde elle-même — un fichier qui doit se charger, un qui doit refuser : un générateur cassé ne peut plus se cacher derrière « 0 fichier regardé ». En cas d'écart, le probe est imprimé **tel qu'écrit** | un conteneur de plus |

Mesuré le 29 décembre : la génération de référence fait 21 lignes et les cinq shells
du poste la rendent à l'octet près ; sur un mutant écrit comme l'ancien code, la
check rend `1` avec le diff — `dash`, `ash` et `zsh` coupent la regex, `bash` et `sh`
non. La sonde corrigée passe sous `dash` (2 fichiers, `rc=0`). Le mutant se relance
avec `GEN=/chemin/vers/mutant.sh sh tools/debug/probe-generation-check.sh`.

**Règle de lecture, qui vaut au-delà de cette sonde :** une sonde verte sur **un**
poste ne dit rien des autres shells ni des autres machines. Quand une sonde génère du
code, ce qu'elle génère doit être (a) écrit avec `printf '%s\n'`, (b) comparé entre
shells, (c) exécuté une fois sur une entrée dont le résultat est connu d'avance.

Les fichiers `pragma Singleton` (et ceux qui en utilisent un) sortent du champ :
`QQmlComponent` les refuse, le launcher les charge par leur module (`qmldir`).
Ils sont comptés à part, en `SKIP`. Dernier état mesuré sur l'arbre complet,
2026-12-04 : 85 fichiers compilent, 4 hors portée de la sonde
(`pages/rss/RssModel.qml`, `pages/nextcloudcalendar/NextcloudCalendarModel.qml`,
`pages/NextcloudCalendar.qml`, `pages/nextcloudcalendar/Settings.qml`), 0 échec.

### 6.1ter Tester le JavaScript de l'app — `tools/tests/run.mjs`

Les bibliothèques `.pragma library` (`pages/nextcloudcalendar/CalDav.js`,
`pages/nextcloudcalendar/Duration.js`) sont du JavaScript pur : QML les charge à
l'exécution, mais elles n'en dépendent pas. Leurs fonctions s'évaluent donc avec
node sur l'hôte, sans conteneur et sans application :

```sh
node tools/tests/run.mjs            # tous les tests
node tools/tests/run.mjs duration   # seulement les fichiers dont le nom contient « duration »
```

Le harnais (`tools/tests/harnais.mjs`) lit le fichier, retire la ligne
`.pragma library` que node ne connaît pas, et rend les noms que le test demande
(`loadLibrary(chemin, [noms])`). Aucune dépendance, rien à installer. Un test
écrit dans un `*.test.mjs` est un membre de l'objet exporté par défaut ; il
échoue en levant (les assertions viennent de `node:assert`).

Ce champ ne couvre **que** ces fonctions pures : le QML, la présence des modules
importés et le réseau s'éprouvent sur desktop puis sur l'appareil.

### 6.1quater Tester le calendrier Nextcloud — `tools/debug/caldav-mock.py`

```sh
python3 tools/debug/caldav-mock.py 8080 0.0.0.0 > /tmp/mock.log 2>&1 &
```

Le serveur de test répond au strict nécessaire (PROPFIND / REPORT / PUT /
DELETE, journal de chaque requête sur stdout) et sert deux événements datés au
démarrage : un timé du jour et une journée entière du lendemain. Les réglages
desktop (`nextcloudUrl`, `nextcloudUser`, `nextcloudPassword`, §6.1) doivent
pointer sur **`http://172.17.0.1:8080`** : depuis le conteneur, le loopback de
l'hôte n'est pas joignable, d'où le `0.0.0.0`. Le mock accepte n'importe quel
identifiant Basic (outil de développement, pas un dépôt de secrets) mais exige
le défi `WWW-Authenticate` qu'il envoie lui-même, sans quoi `NetworkHelper` ne
fournit jamais ses identifiants. Les PUT sont mémorisés puis resservis : créer,
recharger et vérifier le corps de la requête dans le journal se suffit à soi,
sans se fier à une capture.

### 6.1quinqui Sonder la météo de la page « Aujourd'hui » — `weather-section-check.sh`

`qml/pages/today/WeatherSection.qml` est le seul endroit où une journée devient
des colonnes : elle lit les deux modèles météo, demande à `WeatherRules` les
tranches et la semaine, et décide à l'écran de la largeur de chaque colonne — donc
de savoir si la journée déborde et se glisse.
Les règles pures sont couvertes par `tools/tests/run.mjs` ; la section, non, et
`qml-compile-check.sh` charge un fichier **sans jamais évaluer une liaison**. La
sonde crée donc de vrais `XmlListModel` sur des fixtures écrites à la forme du
service (horodatages ISO UTC **sans `Z`**, rôles identiques à
`qml/helpers/WeatherSource.qml`), un faux objet de réglages et un faux
`WeatherSource` qui journalise `attach`/`detach` :

```sh
CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch amd64
sh tools/debug/weather-section-check.sh          # 7 cibles, 41 vérifications
WEATHER_SECTION_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/weather-section-check.sh
KEEP=1 sh tools/debug/weather-section-check.sh   # garde le répertoire de travail
```

Sept cibles : la section telle que le build la livre (`arbre`), puis six mutants
qui doivent être **refusés** — nombre de tranches lu à une constante
(`sans-reglage`), écoute de `dayOffset` retirée (`sans-jour`), appel à `attach()`
retiré (`sans-abonnement`), plancher de largeur de colonne retiré
(`sans-plancher`, le scroll horizontal demandé sur l'appareil le 30 décembre), et
les deux règles de surbrillance du 30 décembre au soir (`sans-surbrillance-jour`
pour la colonne, `sans-surbrillance-semaine` pour la rangée : un jour qui n'est pas
celui de l'horloge ne doit rien mettre en évidence).
Un mutant qui passe veut dire que la sonde ne mesure pas ce qu'elle croit mesurer.

### 6.1sexi Sonder le jour des appels et des messages — `history-day-check.sh`

`qml/widgets/Lastcall.qml` et `qml/widgets/Lastmessage.qml` décident maintenant,
sur la page « Aujourd'hui », de ne montrer que le jour choisi. Cette décision se
prend dans le **daemon** d'historique, sur des chaînes de caractères, et aucun
autre outil ne l'atteint : `qml-compile-check.sh` compile un fichier sans évaluer
une liaison, `tools/tests/run.mjs` ne peut pas instancier `Lomiri.History`.

```sh
sh tools/debug/history-day-check.sh                       # container lm-demo
HISTORY_DAY_CONTAINER=lm-demo-2004 sh tools/debug/history-day-check.sh
HISTORY_DAY_PROBE=/chemin/copie/mutee/main.qml sh tools/debug/history-day-check.sh
```

La sonde (`tools/debug/historydayprobe/main.qml`) pose le filtre exactement comme
les widgets (`HistoryIntersectionFilter` sur `timestamp`, bornes calculées par le
vrai `TodayRules.historyDayRange`), et compare, jour par jour, ce que le modèle
rend à ce que **SQL** compte dans le même container : les attendus viennent du
journal réellement seedé, pas d'une fixture inventée. Elle garde « aujourd'hui »
et « demain » même vides — une journée vide doit se lire vide. Elle vérifie enfin
que **chaque événement du journal retrouve sa conversation** (`threadId` présent, et
présent dans le `HistoryThreadModel`) : c'est là que les deux widgets prennent le nom
du contact, un événement orphelin s'afficherait donc sans nom. Ce troisième contrôle
attend que les deux modèles aient répondu (`Timer` de 400 ms, quinze essais) — sinon
un modèle vide rendrait « aucun orphelin » par accident. Quinze contrôles PASS dans
chaque container.

Pourquoi elle tourne dans le container de demo et pas dans une image nue : le
module `Lomiri.History` ne lit pas le fichier SQLite, il parle à
`lomiri-history-daemon` (mesure du 30 décembre 2026 — une base posée dans un `HOME`
de change ne rend rien). Le daemon écrit et compare des **heures locales** ; c'est
ce que `historyDayRange` produit, et la sonde vérifie aussi ces bornes. Elle
constate au passage que `HistoryFilter {}` ne rend **aucune** ligne sur un modèle
d'événements (les widgets gardent pour cette raison leur modèle de conversations
non filtré côté accueil).

Elle est montrée refusant trois mutants : borne haute retirée (le lendemain entier
revient dans la journée), filtre posé sur les conversations au lieu des
événements, et jointure cherchée du côté des conversations **d'appels** quand les
événements comparés sont des SMS (`orphelins=5` — exactement ce qui, dans
l'application, laisserait une ligne du jour sans nom de contact). Ce troisième
mutant a été trouvé le 30 décembre en écrivant la jointure, pas en la lisant.
Voir `docs/KNOWN_ISSUES.md` §3.6 pour les mesures qui bornent ce niveau.

Deux vérifications ne regardent que le dessin ajouté le 30 décembre : la flèche de
vent tourne de 45 degrés pour le code `SW` (`fleche-vent-tour`) et ne se dessine pas
là où personne n'a relevé de vent (`fleche-vent-absente`). `WindArrow.qml` est copié
à côté de la section dans chaque cible ; sans ce fichier, chaque délégué imprime une
erreur de composant inconnu et la sonde ne mesure plus rien.

Le jeu de données de démonstration vient de
`tools/debug/make-demo-forecast.py`, qui régénère
`qml/widgets/weather/assets/demo-forecast.xml` : le premier jour local est
répondu **à l'heure** (24 relevés), les quatre jours suivants restent à trois
heures, la forme habituelle de la réponse gratuite. C'est ce qui permet de tester
24 colonnes de 06:00 à 21:00 sans un compte payant.

### 6.1septi Sonder le décalage d'une propriété dérivée — `derived-property-lag-check.sh`

```sh
sh tools/debug/derived-property-lag-check.sh
QML_PROBE_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/derived-property-lag-check.sh
```

Ni arbre de build, ni réseau : la sonde écrit elle-même un QML de vingt lignes et
demande au conteneur ce que voit un gestionnaire `onXChanged` qui lit une propriété
**calculée à partir de** `X`. Réponse des deux images maintenues, mesurée le
30 décembre 2026 :

```text
SONDE base=30
SONDE premier=30 scalaire=1
SONDE apres=31
SONDE second=31
```

C'est-à-dire : le gestionnaire s'exécute bien **après** l'écriture (`scalaire=1`),
mais la propriété dérivée qu'il lit rend encore l'ancienne valeur (`premier=30`),
et la même propriété, lue une ligne plus tard hors du gestionnaire, rend la bonne
(`apres=31`). Une seconde écriture décale de nouveau d'un cran (`second=31`), donc
ce n'est pas un artefact du premier changement.

La sonde existe parce que ce fait a produit un défaut invisible : la carte «
Alarms » de la page « Aujourd'hui » écoutait `dayOffsetChanged` et lisait
`shownDay`, une propriété dérivée — la carte du jeudi portait les alarmes du
mercredi, le fichier compilait et le journal restait propre
(`docs/KNOWN_ISSUES.md` §2.41). Elle est montrée refusant une copie où la valeur
revient fraîche (le gestionnaire recalcule au lieu de lire la liaison) : `exit 1`
sur « pas de `SONDE premier=30 scalaire=1` ».

Pour regarder le même effet dans l'application plutôt que dans une sonde, le
journal d'alarmes du conteneur se remplace à la main, tant que l'application est
arrêtée :

```sh
docker exec lm-demo pkill -f launchermodular
docker cp mes-alarms.json \
  lm-demo:/root/.local/share/launchermodular.lut11/alarms.json
```

**Ce chemin est mesuré, pas deviné** (30 décembre au soir) : c'est
`~/.local/share/<nom de l'application>/alarms.json`, ici
`~/.local/share/launchermodular.lut11/alarms.json`. Une copie posée sous
`~/.local/share/QtProject/launchermodular.lut11/` — l'autre endroit où l'on
pourrait chercher — **ne change rien à ce que la page affiche** : la carte a
continué de rendre les cinq alarmes du premier fichier tant que le second n'était
pas remplacé. Une sonde QML lancée par `qmlscene`, elle, écrit sous
`~/.local/share/QtProject/QtQmlViewer/`, du nom d'application que `qmlscene` se
donne : les trois fichiers coexistent dans `lm-demo` et chacun ne parle qu'à son
émetteur.

Le fichier porte, par alarme, `date` (forme `Wed Dec 30 09:25:00 2026`), `days`
(les bits des jours), `enabled`, `message`, `sound`, `type` — ce sont les champs
que le service écrit lui-même, vérifiés en le laissant écrire. L'application
**ne réécrit pas** ce fichier en lisant : le md5 reste le même après une session
(mesuré le 30 décembre), ce qui est la preuve attendue de « cette page ne fait
que lire ». Ce que la carte rend pour chaque contenu du fichier a été revu à
l'écran le même soir : cinq alarmes dont trois sonnent ce jour-là (les trois
lignes, dans l'ordre des heures), deux alarmes dont aucune ne sonne aujourd'hui
(« No alarm rings on this day. »), et un journal vide (« No alarm is set on this
phone. »).

### 6.1octi Sonder la portée d'un nom dans un delegate — `delegate-scope-check.sh`

```sh
sh tools/debug/delegate-scope-check.sh
QML_PROBE_IMAGE=clickable/amd64-20.04-amd64 sh tools/debug/delegate-scope-check.sh
```

Ni arbre de build, ni réseau. La sonde a deux moitiés, et c'est un retour de test
du mainteneur qui l'a fait écrire : « les boutons Home et Retour sont supperposés ».

- **RUNTIME** : elle écrit elle-même un `Row` avec un `Repeater` dont le delegate
  calcule sa largeur deux fois, une fois avec `spacing` cru, une fois avec
  `row.spacing`, et demande au conteneur ce que chaque delegate a obtenu. Réponse
  des deux images maintenues, mesurée le 30 décembre : `nu=0` et
  « ReferenceError: spacing is not defined » (une seule fois), `qualifie=95`. Le
  nom cru ne remonte donc **pas** jusqu'à l'item où le `Repeater` est posé ; la
  liaison rend 0, le positionneur pose les deux delegates au même `x`, et deux
  touches se peignent l'une sur l'autre. La moitie echoue si une image future
  rendait autre chose (la regle n'aurait plus de raison d'etre dans les
  commentaires du depot) comme si le nom qualifie ne rendait pas 95 (le harnais
  serait cassé).
- **STATIQUE** : elle relit tout `qml/` et refuse un mot `spacing` lu **cru** dans
  une zone de delegate (`Repeater {` ou `delegate:`, suivi jusqu'à l'accolade qui
  la ferme). Les controles sont écrits par la sonde a chaque execution : un fichier
  qui doit etre refuse l'est, et la lecture legitime (un `Grid` qui calcule son
  propre `cellWidth` avec son `spacing`) passe.

Ce que la moitie statique ne voit pas : une propriete de l'item contenant lue sous
un autre nom (`contentWidth`, `columns`…) — le nom `spacing` est celui qui s'est
brule, et une liste plus longue ferait des faux positifs sur les `Flickable`
declares **dans** un delegate, ou la lecture est legitime. La moitie runtime, elle,
porte la regle generale : si un doute surgit sur un autre nom, meme forme de
sonde, deux delegates, un qualifie.

### 6.1noni Interroger un vrai Kodi — et voir l'effet d'une touche sans écran

Le faux serveur du lot Kodi (`/tmp/opencode/kodifake/server.py`) journalise ce que la
page **envoie**. Un vrai Kodi est seul à dire ce qui se passe **après**. Quand un
serveur de test est fourni (le 31 décembre : Kodi 21.3, HTTP sur le poste,
authentification Basic obligatoire), trois choses se font en ligne de commande, sans
toucher au code de l'application :

```sh
# 1. Est-ce que cette méthode, ce champ, cette valeur existent ? (le serveur répond
#    son propre schéma : c'est plus sûr que de lire les sources d'une branche)
curl -s -u 'utilisateur:motdepasse' -H 'Content-Type: application/json' \
     -d '{"jsonrpc":"2.0","id":1,"method":"JSONRPC.Introspect"}' \
     http://localhost:8888/jsonrpc > introspect.json
#    result.methods  : les 174 méthodes, avec leurs paramètres requis
#    result.types    : List.Fields.All (ce que Player.GetItem accepte), PVR.Fields.Broadcast,
#                      Player.Type, et l'enum value.step de Player.Seek
# 2. La page se branche-t-elle dessus ? depuis lm-demo, l'adresse du poste est la
#    passerelle Docker 172.17.0.1 (host.docker.internal ne répond pas dans cette image).
docker exec lm-demo curl -s -m 4 -u 'utilisateur:motdepasse' \
     -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"JSONRPC.Ping"}' \
     http://172.17.0.1:8888/jsonrpc
```

**3. Voir l'effet d'une touche sans écran.** L'interface de ce Kodi n'a pas d'écran
(`VideoFullScreen` répond `false` même pendant un film), donc on ne « regarde » pas le
curseur : on le **lit**, avant et après l'appui fait sur la page du container :

```sh
curl -s -u 'utilisateur:motdepasse' -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"XBMC.GetInfoLabels","params":{"labels":["Container.Content","Container.FolderPath","Container.Position","ListItem.Label"]}}' http://localhost:8888/jsonrpc
curl -s -u 'utilisateur:motdepasse' -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":2,"method":"XBMC.GetInfoBooleans","params":{"booleans":["Player.Playing","Player.ShowInfo","Player.CanSeek"]}}' http://localhost:8888/jsonrpc
curl -s -u 'utilisateur:motdepasse' -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":3,"method":"Player.GetProperties","params":{"playerid":1,"properties":["time","speed","percentage"]}}' http://localhost:8888/jsonrpc
```

Ces trois requêtes sont écrites sur une seule ligne chacune : elles sont faites pour
être collées telles quelles dans un terminal.

C'est comme ça que les mesures du chantier `kodi-navigation-lecture` (design §11) ont
été prises : `Container.Position` et `ListItem.Label` qui bougent ou non sous `<`/`>`
(de la place dans la ligne du launcher de l'accueil, aucune dans une liste verticale),
`time` qui avance de 30 s sous `>>`, `Player.GetActivePlayers` qui passe à `[]` sous
stop. Deux pièges mesurés ce jour-là, à ne pas prendre pour des faits du média :
`Player.CanSeek` répond `false` sur un film qui se saute bien, et `Player.Open`
répond `OK` pour un film qui ne démarre pas (`docs/KNOWN_ISSUES.md` §2.45 à §2.47).

**Ces commandes pilotent un vrai lecteur multimédia.** Elles changent l'état d'une
machine : demander l'accord avant, ne rien supprimer dans une bibliothèque, rester à
volume bas si le serveur est chez quelqu'un, et remettre à la fin — lecture arrêtée,
volume trouvé au début, `Input.Home`. Les identifiants ne vont **ni dans le dépôt, ni
dans un journal, ni dans un document**.

### 6.1decies Sonder une radio du salon — lecture seule, puis écriture

Deux sondes pour le matériel Frontier Silicon (API fsapi : TechniSat DIGITRADIO,
Majority Quadriga). Elles prennent l'adresse et le code de l'appareil en arguments.
**Le code n'est écrit nulle part dans les journaux** : chaque sonde filtre `pin=<code>` de son journal
(`grep -c 'pin=' …` sur le journal doit rendre 0).

```sh
# Lecture seule : ce que l'appareil expose. Trois modes, aucun SET.
sh tools/debug/hifi-nodes-check.sh 192.168.1.32 <code>
sh tools/debug/hifi-nodes-check.sh 192.168.1.32 <code> --play

# Tâche T38 (barre de lecture) : les nœuds du lecteur, chacun en GET — lire ne change
# rien à l'appareil. La liste est celle que la mesure a rendue le 31 décembre (le
# transport est un nœud unique, `netRemote.play.control`, pas une famille) :
sh tools/debug/hifi-nodes-check.sh 192.168.1.13 <code> --transport

# Et la table des valeurs de ce nœud, qui est une écriture : elle tente les valeurs,
# relit l'état après chacune, et rend l'état lu avant. CELLE-CI PILOTE LE LECTEUR
# (lecture, arrêt…). Aucune CI ne la lance ; à un seul poste autorisé, idéalement
# devant lui, parce que seule l'oreille nomme certaines valeurs.
sh tools/debug/hifi-transport-check.sh 192.168.1.13 <code> --values "1 2 3 4 5" --hold 4

# Ce que le constructeur emploie lui-même, en lecture seule : le JavaScript que
# l'appareil sert est l'inventaire (55 nœuds netRemote.* chez Frontier Silicon).
curl -s http://192.168.1.32/web/index.html
curl -s http://192.168.1.32/web/common-1.0.3.js | grep -oE 'netRemote\.[A-Za-z0-9._]+' | sort -u

# Écriture : ce que valent réellement SET/mute, SET/mode, SET/power et le déblocage
# des préréglages. CELLE-CI CHANGE L'ÉTAT DE LA RADIO — éteindre, changer de source.
sh tools/debug/hifi-control-check.sh 192.168.1.32 <code> [--allow-sources] [--allow-power] [--allow-nav]

# Tâche T31 : une seule écriture, celle de nav.state, rendue à sa valeur lue avant.
# Ni son, ni source, ni alimentation. Elle répond à « l'armement débloque-t-il la
# liste des mémorisations, et les noms sortent-ils ? »
sh tools/debug/hifi-control-check.sh 192.168.1.32 <code> --arm-nav

# Tâche T34 : jouer une mémorisation. CELLE-CI CHANGE CE QUE LA RADIO DIFFUSE.
# Le numéro est celui de la touche frontale ; la clé écrite est déduite (base 0).
sh tools/debug/hifi-control-check.sh 192.168.1.32 <code> --select-preset 3
```

**`--arm-nav` est la sonde de la question ouverte du chantier** (mémoires 1 à 10). Le
fabricant écrit `nav.state = 1` avant de lister (`common-1.0.3.js`), et les deux postes
sont mesurés à `nav.state = 0` — donc le `FS_NODE_BLOCKED` du 30 décembre n'est pas une
preuve de voie fermée. Sorties mesurées le 31 décembre sur la fausse radio, dans les trois
cas où la réponse compte :

| copie visée | ce qu'elle imite | résultat |
|---|---|---|
| `armable` | la liste se débloque quand `nav.state` est écrit à 1 | **exit 0**, libellés rendus (`FIP;Radio Paradise Global Mix;;`) et **2 emplacements libres comptés à part**, `nav.state` **relu à 0 après** |
| `faithful` | la liste reste bloquée quoi qu'on écrive | **exit 1** : « pas de voie pour un clavier de mémorisations », `nav.state` rendu à 0 |
| `wrong-pin` | `403` sur tout | **exit 1** **avant toute écriture** (`SET/netRemote.nav.state` : 0 occurrence dans son journal) |

**`--arm-nav` a rendu sur les deux postes réels** (31 décembre) : `nav.state` 0 → écrit 1 →
`nav.presets` `FS_OK` → `nav.state` relu 0. Les deux postes nomment donc bien leurs
mémorisations, et la page du launcher les affiche (`design §1.3bis`).

**`--select-preset` est la seule commande de ce dépôt qui change ce que la radio joue**
(T34). Elle n'écrit pas une clé qu'elle ne peut pas nommer : elle relit d'abord la table
de l'appareil, et refuse si la mémoire visée n'y est pas — ou si **elle joue déjà**, parce
qu'une sélection qui ne change rien ne prouve rien. **Cinq issues mesurées** sur la fausse
radio :

| copie visée | ce qu'elle imite | résultat |
|---|---|---|
| `armable` | la mémoire se joue une fois la navigation armée | **exit 0**, `la radio annonce après (2 s) : FIP`, `nav.state` rendu à 0 et relu à 0 |
| `armable`, même touche relancée | la mémoire visée joue déjà | **exit 2 sans écrire** : « une sélection qui ne change rien ne prouve rien » |
| `armable`, `power=0` | la radio dort | **exit 2 sans écrire** (`SET …selectPreset` : 0, `SET nav.state` : 0 dans son journal) |
| `faithful` | la liste reste bloquée quoi qu'on écrive | **exit 2 sans écrire** : la mémoire visée n'a pas pu être nommée (0 occurrence de `SET …selectPreset`) |
| `wrong-pin` | `403` sur tout | **exit 1 sans aucun `SET`** dans son journal |

**Rendue sur le Majority le 31 décembre** (`--select-preset 2`, la radio jouait « FRANCE INTER ») :
`mémorisation visée : EURADIO+` (clé 1 de sa table) → `SET selectPreset=1 : FS_OK` → `la radio
annonce après (2 s) : EURADIO+`, puis `nav.state` rendu à 0 et relu à 0. La clé de la liste est
donc la valeur à écrire, et le nom de la table est celui que la radio annonce ensuite. **Relancée
le soir dans l'autre sens** (`--select-preset 1`, la radio jouait `EURADIO+`) : `SET selectPreset=0`
puis la radio annonce `FRANCE INTER`, et la clé 0 de sa table est nommée « FRANCE INTER ».

**Rendue sur le TechniSat le 31 décembre, cette fois sans conclure** (`--select-preset 1`) :
armement `FS_OK`, liste `FS_OK`, `SET selectPreset=0 : FS_OK`, `nav.state` rendu à 0 — et le nom
annoncé **ne bouge pas** (« Radio Paradise The Globe » sur les 16 lectures d'avant comme d'après).
Le journal ne dit pas si la mémoire n'a pas joué ou si le flux annonce son propre nom, et **ce
poste ne le dira jamais par ce test** : ses deux seules mémorisations nommées portent le même nom
**et la même URL**, donc aucune touche n'y produit un nom observable ment différent. La sonde a
fait ce qu'elle devait (elle a refusé d'écrire une clé innommée et a rendu la table) ; c'est le
comparateur avant/après qui est aveugle ici, et la sonde le dit dans sa conclusion.

**Le nombre d'items reçus n'est pas la taille de la table : c'est `maxItems`.** Relire les
journaux avec une demande large l'a montré : le TechniSat rend **30 emplacements** (2 nommés) et le
Majority **40** (9 nommés), et **`<listend/>` apparaît** quand la marche atteint la fin vraie — il
manquait dans les pages coupées à 12 d'une autre sonde. Une conclusion du type « la table fait
douze cases » lue dans une réponse de douze lignes est donc une lecture de sa propre requête.

Ce que la sonde ne peut pas prouver, non plus : **que la touche du panneau de la radio soit
numérotée comme la liste** (elle n'a rien pressé sur l'appareil), ni que l'**oreille** reconnaisse
la station attendue — elle compare ce que la radio annonce avant et après, donc elle dit « ça a
bougé » et rien de plus. Ces deux confirmation sont à faire devant l'appareil.

Elle refuse aussi d'armer une radio éteinte (**exit 2**) : rallumer un appareil n'est pas
sans conséquence et ce n'est pas à une sonde d'en décider. Elle rend enfin les **noms des
champs** de la réponse, pas seulement les libellés : personne ne sait d'avance comment ces
firmwares nomment une mémorisation, et un « aucun libellé » qui viendrait d'un champ appelé
autrement se lirait comme une absence de mémorisations. **Depuis la mesure du TechniSat,
la ligne « libellés » lit `name` ou `label`** — elle ne cherchait que `label`, qui est le nom
du champ des *sources*, et aurait donc rendu « aucun libellé » sur les deux postes, le même
contresens qu'évitait la ligne « champs vus ». Elle compte aussi les **emplacements libres**
(un nom vide n'est pas une mémorisation) : le TechniSat rend 28 de ses 30 emplacements sans nom
(une page de 12 d'une autre sonde en comptait 10 sur les 12 qu'elle avait demandés), et un
« 2 libellés » sans ce compte se lirait comme une liste de deux lignes sur un poste qui a
trente cases. Mesuré sur la fausse radio refaite à la forme réelle : `emplacements libres
dans la page : 2`.

**Ce détail a servi le jour même, sur le Majority.** La sonde y a rendu « libellés : »
vide avec `champs vus : name type url` : ces firmwares nomment le champ **`name`**, pas
`label`. Une sonde qui ne cherchait que `label` aurait dit « liste vide » sur un poste qui
venait de rendre douze items (clés 0 à 11 sur cette page, `name` bourré comme tout texte de
l'appareil, `url` vide sur le DAB). Deux de ces items portaient le même nom : la page du launcher
montre donc les noms rendus et **ancre chaque touche de son pavé à la clé que l'appareil a
rendue** — la grille « 1 à 10 » existe, mais ce n'est pas elle qui numérote, c'est l'appareil.

**Première chose mesurée sur le terrain, le 31 décembre : parcourir un arbre ne marche
pas sur ces firmwares.** `LIST_GET_NEXT` sur un *conteneur* (`netRemote.play`,
`netRemote.nav`, `netRemote.display`, `netRemote.sys.caps`) répond
`FS_NODE_DOES_NOT_EXIST` sur les deux postes, code accepté. Le premier mode ne rend donc
que des statuts — utile pour écarter une hypothèse, pas pour découvrir une liste. Le mode
`--play` est la voie qui répond : des noms **candidats**, un `GET` chacun, la réponse de
l'appareil en sortie, et l'origine marquée `connu` (lu dans le JavaScript du fabricant) ou
`inconnu` (nom de la même famille, hypothèse assumée). Il rend la **valeur** quand il y en
a une (forme imbriquée `<value><c8_array>…</c8_array></value>`, bourrage retiré, `(vide)`
quand l'appareil répond vraiment vide) et décode `nav.caps` (`& 0x2` = ce mode a des
mémorisations) et `nav.state` (`0` = navigation non armée, donc `nav.presets` bloqué).

Le piège de lecture vaut d'être écrit : une valeur **ne se lit que s'il y a un `<value>`**.
Sans ce garde, la réponse d'un nœud inexistant traversait le `sed` non déclenché et rendait
le texte du *statut* comme valeur — ce qui faisait annoncer « la navigation est armée » à un
poste qui n'avait pas répondu. Mesuré à l'écran le 31 décembre, sur la première exécution.

`hifi-nodes-check.sh` parcourt les arbres par pages (`LIST_GET_NEXT` , clé initiale
`4294967295`, puis la clé du dernier reçu, `<listend/>` ou `FS_LIST_END` en fin), et
extrait les noms **sans hypothèse de grammaire** : la forme des vraies radios
(`<field name="label">`) comme celle d'un item nu (`<text>`). Trois issues mesurées le
31 décembre contre la fausse radio fsapi de la session du 30 :

| copie visée | ce qu'elle imite | résultat |
|---|---|---|
| fidèle | l'appareil répond ses listes | noms extraits, **exit 0** |
| `wrong-pin` | `403 Error` sur tout (le comportement mesuré d'un code absent ou faux) | **exit 1** : « la sonde n'a rien vu parce que le code a été refusé » |
| `no-device` | `/device` en 404 | **exit 1** : « endpoint fsapi ABSENT » |

Le refus est une sortie à part, et c'est le point important : compter un `403` comme
une réponse ferait rendre « cet appareil n'a ni image ni mémoire », alors que la sonde
n'a **rien vu**. L'extraction est en plus validée sur les octets réels de
`tools/tests/fixtures/hifi/list-validmodes-majority.xml`, qui rendent
`id label modetype selectable streamable`.

Aucune des deux sondes n'est lancée par la CI, et `hifi-control-check.sh` ne se lance
**qu'avec l'accord du mainteneur** : elle a servi le 30 décembre à prouver les écritures
du chantier `page-hifi` (design §1.2 et §1.3) et n'a pas redepuis.

### 6.2 Préparer un état de départ — `set-pages.py`, `seed-customicon.py`




```sh
python3 tools/debug/set-pages.py list
python3 tools/debug/set-pages.py add Rss.qml --icon pages/rss/assets/icon.svg
python3 tools/debug/set-pages.py remove Rss.qml --all
python3 tools/debug/set-pages.py only Home.qml
python3 tools/debug/seed-customicon.py seed    # une tuile d'icone perso
python3 tools/debug/seed-customicon.py clear
```

Les deux refusent d'écrire si l'application tourne (`--force` pour passer) et
laissent une copie `.bak-<horodatage>` à côté du fichier. Utile pour reproduire
un défaut sans piloter le dialogue « Gérer les pages », ou pour mettre
plusieurs exemplaires d'une page et observer ce que fait l'enchaînement des
pages.

### 6.3 Fenêtres, molette, clavier — `wlist.py`, `xact.py`

```sh
export DISPLAY=:1 XAUTHORITY=/tmp/.docker.xauth
python3 tools/debug/wlist.py launcher     # id + classe + taille, avec la ligne export
python3 tools/debug/xact.py wheel X Y 5   # molette (Flickable), plus naturel qu'un drag
python3 tools/debug/xact.py key Right     # une touche (navigation clavier de Main.qml)
```

`wlist.py` remplace `xprop -root _NET_CLIENT_LIST` puis un `xprop -id` par
fenêtre. `key` envoie la touche par `XSendEvent` après avoir posé le focus :
si rien ne bouge, cliquer une fois dans la fenêtre puis réessayer — sous
Xwayland le focus réel de la fenêtre commande la réception. La molette passe
par XTEST (boutons 4/5) : comme tout ce qui est XTEST, sans effet garanti sous
Xwayland.

⚠️ `/tmp/.docker.xauth` est **recréé à chaque lancement** du conteneur et peut
se retrouver à 0 bytes après l'arrêt : un `_NET_CLIENT_LIST` vide ou des
propriétés illisibles viennent de là, pas de l'outil.

## 7. Limites connues de la méthode

- **Les delegates d'un `ItemSelector` (pop-up de liste Lomiri) ne reçoivent pas
  les clics synthétiques** de `xact.py sclick`, ni Escape/Flèches/Entrée du mode
  `key` : le pop-up s'ouvre bien (le clic sur la ligne y parvient), le choix au
  clavier ou à la souris synthétique non. Une seule fenêtre X est listée par
  `wlist.py`, les popups Lomiri vivent dans la même, et XTEST n'est pas honoré
  sous Xwayland. C'est une limite de l'outillage, pas des pages : le même idiom
  est utilisé dans `picture/Settings.qml` et `home/Settings.qml`. Valider le
  choix d'une option au tactile sur l'appareil.
- **`Lomiri.Connectivity` annonce `Offline` dans le conteneur** (`status = 0`,
  pas de NetworkManager). Les pages qui gardent leur cache hors-ligne — RSS en
  particulier, `updateFeed()` sort tôt si des articles sont déjà affichés —
  n'émettent donc **aucune requête réseau** en desktop : un minuteur
  d'auto-refresh qui tire sans fetch n'est pas un minuteur cassé. Vérifier
  d'abord `Connectivity.status`, puis neutraliser la garde le temps du test.
- La barre du bas n'est plus un popup (item ordinaire depuis le correctif de
  rotation, voir §8) : les clics synthétiques doivent l'atteindre comme le reste
  de la page — à re-vérifier. Les vrais popups (dialogues Lomiri, par exemple la
  sélection de page) restent à tester au tactile.
- Délai entre l'action et le contenu visible de la capture : attendre ~0,5–1 s
  (ou forcer un repaint, p. ex. `resize`) avant de capturer.
- Après tout build (`clickable desktop`, CPack), **`po/*.po` sont réécrits**
  (horodatages + n° de lignes `Main.qml`) : nettoyer avec
  `git checkout -- 'po/*.po'` (sauf demande contraire).
- `xgrab.py`/`xact.py` supposent une profondeur 24 / 32 bpp, BGRA (standard).
- `error: XDG_RUNTIME_DIR not set in the environment.` (répété) à l'ouverture
  de la page Musique : message de **libpulse** (backend `Audio` de QtMultimedia),
  pas une erreur de l'app — `clickable desktop` ne définit pas `XDG_RUNTIME_DIR`
  et le son n'y fonctionne pas. Sur appareil, la session le définit.
- **Les boutons d'un dialogue de confirmation Lomiri (valider une suppression)
  ne reçoivent pas les clics synthétiques**, comme les delegates d'`ItemSelector`
  ci-dessus : le dialogue s'ouvre, ses boutons ne réagissent ni à `sclick` ni à
  Tab/Entrée. Ce chemin (DELETE) reste à valider au tactile.
- **Le clavier synthétique perd le focus** au bout de quelques champs ou clics
  dans le conteneur : une frappe qui ne paraît nulle part n'est pas une preuve
  d'un champ mort. Vérifier l'effet du côté du serveur (journal du mock), pas de
  la capture.
- **Une capture peut être périmée d'un écran complet** sous Xwayland
  (`XGetImage` renvoie un contenu antérieur, notamment après un changement d'état
  déclenché par clic). Avant de conclure à « rien n'a changé », forcer un repaint
  (`xact.py resize` aller-retour de 1 px) puis re-capturer ; le journal du
  serveur ou celui de l'app tranche.

- **Un `Button` Lomiri fait vider son core à un `qmlscene` de sonde**, même
  `visible: false`, sous `-platform offscreen` : l'atteinte passe par
  `UCLomiriShape::updatePaintNode` → `QOpenGLContext::functions()`, et l'image
  n'a pas de pilote GL logiciel, donc `xvfb-run` n'y change rien (mesuré le
  30/12/2026 avec `gdb` pendant la mise au point de
  `tools/debug/weather-section-check.sh`). Une sonde qui monte un composant
  contenant un `Button` doit donc le remplacer dans sa copie par un `Item` de
  même taille et **le dire** dans le script ; la sonde refuse d'ailleurs une
  copie qui en garde un, pour que la neutralisation ne disparaisse pas en
  silence. Ce que la sonde ne juge pas : l'apparence et le tactile du bouton,
  qui restent à valider sur l'appareil.
- **Une liaison d'encre par `ColorOverlay` peut faire refuser toute une rangée
  à Qt** (`Row`/`Column` : « Cannot specify left, right, horizontalCenter, fill
  or centerIn anchors… Row will not function »), et ce texte ne contient ni
  « error » ni « warning » : un filtre de sonde sur ces mots laisse passer un
  composant qui ne dessine rien. Voir `docs/KNOWN_ISSUES.md` §2.36.

## 8. Exemple complet (vérification de la barre du bas, correctif `bottomBarSettings`)

```sh
CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable desktop > /tmp/clickable-desktop.log 2>&1 &
export DISPLAY=:1 XAUTHORITY=/tmp/.docker.xauth
xprop -root _NET_CLIENT_LIST && xprop -id <ID> WM_CLASS   # repérer <ID>
export WIN_ID=<ID>
python3 tools/debug/xgrab.py $WIN_ID /tmp/etat-initial.png
python3 tools/debug/xact.py sdrag 180 599 180 427         # ouvrir la barre
python3 tools/debug/xgrab.py $WIN_ID /tmp/barre-ouverte.png
python3 tools/debug/xact.py resize 900 640                # agrandir fenêtre ouverte
python3 tools/debug/xgrab.py $WIN_ID /tmp/apres-resize.png
python3 tools/debug/xact.py sclick 180 300                # refermer
python3 tools/debug/xgrab.py $WIN_ID /tmp/barre-fermee.png
docker stop <id-conteneur> ; git checkout -- 'po/*.po'
```

## 9. Reconstruire les paquets desktop (.deb / AppImage)

Les recettes canoniques (`.deb`, AppImage, RPM, outils à télécharger, version
d'`appimagetool`) sont dans `README.md`, section « Building the desktop
packages (.deb, AppImage and RPM) », et dans les scripts
`packaging/desktop/build-*.sh` exécutés par `.github/workflows/desktop.yml`.
Ne pas les recopier ici : un seul endroit à maintenir.

Vérification rapide du contenu d'un `.deb` :

```sh
ar x out/…deb data.tar.gz && tar -xzf data.tar.gz ./usr/share/launchermodular/qml/Main.qml
```

Deux points vérifiés lors des tests de paquets (novembre 2026) :

- l'AppImage doit contenir `usr/plugins/sqldrivers/libqsqlite.so` : les flux RSS
  sont stockés par `QtQuick.LocalStorage`, et sans ce pilote l'ajout d'un flux
  échoue avec `Driver not loaded` (le module QML, lui, est bien embarqué) ;
  `build-appimage.sh` le copie avant `linuxdeploy` pour que `libQt5Sql` suive ;
- l'AppImage n'embarque **pas** le thème d'icônes Suru (`usr/share/icons` ne
  contient que `hicolor`) : les `Icon { name: … }` de Lomiri affichent
  `image://theme/<nom>` vide (flèches de retour, icônes de suppression). Sans
  effet sur les icônes d'application, qui viennent de fichiers.

Les builds CI (`main.yml`) produisent en plus les 6 `.click`
(matrice arch × framework) en artefacts `Launcher-modular_<framework>_<arch>`.
