# Design — migration de l'outillage de débogage vers le dépôt toolKit

## 1. Frontière tests / débogage

Le critère retenu : un outil **reste** s'il vérifie le code ou les
bibliothèques embarquées par l'application (il fait partie des tests, la
CI ou `AGENTS.md` s'appuie dessus) ; il **part** s'il pilote l'app depuis
l'hôte, édite un profil de test, imite un service ou interroge un
appareil réel.

| Reste dans launcherModular | Part dans toolKit |
|---|---|
| `tools/tests/` (harnais Node, tests, fixtures) | pilotage X11 : `xact.py`, `xgrab.py`, `xraise.py`, `xraw.py`, `xstate.py`, `wlist.py` |
| sondes de la CI : `connections-syntax-check.sh`, `signal-param-probe-check.sh`, `probe-generation-check.sh`, `qml-compile-check.sh`, `rss-model-guard-check.sh`, `datasync-key-check.sh` | profil de test : `qsettings_variant.py`, `set-pages.py`, `seed-customicon.py` |
| sondes hors CI sur le code de l'app : `weather-section-check.sh`, `history-day-check.sh`, `todo-model-check.sh`, `snapshot-store-check.sh`, `folder-search-check.sh`, `agenda-feed-check.sh`, `delegate-scope-check.sh`, `derived-property-lag-check.sh`, `worker-capabilities-check.sh`, `localstorage-capabilities-check.sh` et leurs répertoires `*probe/` | serveurs factices : `caldav-mock.py` (+ faux radio Frontier Silicon `hifi_fake_radio.py`, repris de `/tmp/opencode/`) |
| outils de tenue de la doc : `doc-line-check.sh`, `doc-line-drift.py`, `doc-line-check.ignore` | sondes matériel radio : `hifi-nodes-check.sh`, `hifi-control-check.sh`, `hifi-transport-check.sh` |
| | générateur d'asset de démo : `make-demo-forecast.py` |
| | runbook de pilotage desktop : `DEBUG_README.md` |

Cas limites tranchés :

- `make-demo-forecast.py` régénère un asset **livré**
  (`qml/widgets/weather/assets/demo-forecast.xml`) : le script part
  (c'est un outil de fabrication), l'asset reste ; le commentaire de
  l'asset renvoie désormais à l'outil dans le dépôt toolKit.
- Les sondes hifi ne lisent aucune fixture en dur (vérifié par grep) :
  rien à copier avec elles. Le corpus `tools/tests/fixtures/hifi/`
  reste donc uniquement dans launcherModular, où il sert les tests
  Node.

## 2. Mécanique

Deux dépôts distincts, pas d'historique à transporter (décision : copie
simple ; l'historique des fichiers reste consultable dans le git de
launcherModular) :

1. copie des fichiers vers toolKit avec la nouvelle arborescence ;
2. suppression côté launcherModular (`git rm`, y compris
   `DEBUG_README.md` et `sessionStrix`) ;
3. nettoyage documentaire : toute mention d'un outil migré, chemin
   compris, s'écrit `toolKit/<répertoire>/<outil>` — jamais un chemin
   local inexistant ; le dépôt toolKit est ainsi nommé sans être un
   prérequis (aucune commande de build ou de test du launcher n'en
   dépend) ;
4. toolKit reçoit un `README.md` inventaire (rôle + usage de chaque
   outil + environnement factice), une `LICENSE` GPL-3.0, un
   `.gitignore`, et le runbook `docs/DEBUG_README.md` adapté aux
   nouveaux chemins.

## 3. Arborescence toolKit

```
toolKit/
├── README.md            inventaire de tous les outils + environnement
├── LICENSE              GPL-3.0 (copie du texte du projet parent)
├── .gitignore
├── docs/
│   └── DEBUG_README.md  runbook de pilotage desktop (chemins adaptés)
├── x11/                 xact.py xgrab.py xraise.py xraw.py xstate.py wlist.py
├── profile/             qsettings_variant.py set-pages.py seed-customicon.py
├── mocks/               caldav-mock.py hifi_fake_radio.py
├── hifi/                hifi-nodes-check.sh hifi-control-check.sh
│                        hifi-transport-check.sh
└── demo/                make-demo-forecast.py
```

## 4. Indépendance vérifiée

- `.github/workflows/main.yml` et `desktop.yml` ne citent aucun outil
  migré (vérifié par grep) : la CI est inchangée.
- `CMakeLists.txt`, `clickable.yaml`, `tests/run.sh` ne citent pas
  `tools/debug` : le build est inchangé.
- Les scripts restants de `tools/debug/` ne référencent aucun outil
  migré.
- Après nettoyage : `doc-line-check.sh` vert, `node tools/tests/run.mjs`
  vert, et un grep à mots pleins ne trouve plus aucun nom d'outil migré
  sous une forme exploitable (chemin ou commande).
