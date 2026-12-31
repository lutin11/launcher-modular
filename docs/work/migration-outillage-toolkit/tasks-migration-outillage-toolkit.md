# Tâches — migration de l'outillage de débogage vers le dépôt toolKit

## 1. Copie vers toolKit

- [x] Créer l'arborescence toolKit (`x11/`, `profile/`, `mocks/`,
      `hifi/`, `demo/`, `docs/`).
- [x] Copier les 14 outils.
- [x] Copier `DEBUG_README.md` dans `toolKit/docs/` et adapter les
      chemins (`tools/debug/...` → nouveaux chemins) ; préciser à quoi
      renvoient les chemins du dépôt launcherModular.
- [x] Corriger `xraise.py` (chemin codé en dur `/home/david/...` →
      répertoire du script ; `import os` manquant ajouté), `xraw.py`
      (recherche de `xgrab.py` à côté du script ; sortie dans
      `/tmp/opencode`) et `xgrab.py` (sortie par défaut personnelle →
      `/tmp/opencode`).
- [x] Ajouter `mocks/hifi_fake_radio.py` (faux radio Frontier Silicon,
      repris de `/tmp/opencode/`).

## 2. toolKit : inventaire, licence

- [x] `README.md` : présentation du dépôt, tableau de tous les outils
      (rôle, usage minimal, prérequis), section environnement de test
      (faux Nextcloud, faux radio ; faux Kodi et faux RSS consignés
      « à fournir »), règle « toolKit n'est jamais un prérequis du
      launcher ».
- [x] `LICENSE` : texte GPL-3.0 (copie du dépôt parent).
- [x] `.gitignore` : `.idea/`, `__pycache__/`, `*.pyc`.

## 3. Suppression côté launcherModular

- [x] `git rm` des 14 outils de `tools/debug/`.
- [x] `git rm DEBUG_README.md`.
- [x] `git rm sessionStrix` (export de session de 4,9 Mo committé par
      erreur).
- [x] `.gitignore` : remplacer `/tools/debug/__pycache__/` par une règle
      générale `__pycache__/`.

## 4. Nettoyage documentaire (launcherModular)

- [x] Réécrire les mentions des outils migrés (`tools/debug/<x>` ou
      `<x>` seuls) en `toolKit/<répertoire>/<x>` — docs vivants ET
      journaux `docs/work/*`, plus `tools/tests/fixtures/*/README.md`
      et le commentaire de `qml/widgets/weather/assets/demo-forecast.xml`.
- [x] Réécrire les mentions de `DEBUG_README.md` (le fichier n'existe
      plus ici : `toolKit/docs/DEBUG_README.md`).
- [x] Docs vivantes à relire ligne à ligne après le remplacement :
      `AGENTS.md`, `docs/README.md` (lignes DEBUG_README et « Debug
      desktop »), `docs/KNOWN_ISSUES.md`, `docs/ARCHITECTURE.md`,
      `docs/UI_VALIDATION.md`, `docs/UX_ROADMAP.md` (§ A « environnements
      de test »), `docs/SETTINGS_UI.md`, `SECU.md`.
- [x] Vérifier qu'aucune consigne de travail (AGENTS.md, UI_VALIDATION)
      n'impose plus de lancer un outil absent.

## 5. Vérifications (la preuve par l'exécution)

- [x] `grep -r` à mots pleins : plus aucun chemin `tools/debug/<outil
      migré>` dans le dépôt.
- [x] `sh tools/debug/doc-line-check.sh` → exit 0 (716 références
      testées, 29 exemptées, toutes designent une ligne existante).
- [x] `node tools/tests/run.mjs` → vert (288/288).
- [x] `python3 -m py_compile` sur chaque `.py` copié ; `sh -n` sur
      chaque `.sh` copié. Plus une exécution réelle :
      `profile/qsettings_variant.py` rend son aide, `x11/wlist.py`
      s'exécute (sans X ici, message de contrôle attendu).
- [x] grep des workflows et des fichiers de build : inchangés, aucun
      outil migré cité.
- [x] (Manuel) : outil copié depuis toolKit lancé contre l'app en
      cours — vérifié le 1ᵉʳ janvier : `python3 x11/wlist.py launcher`
      rendu depuis toolKit donne
      `0x01400016 viewable 612x821 class=launchermodular/launchermodular.lut11`
      et la ligne `export WIN_ID=…`. (Le runbook rappelle d'abord
      `export DISPLAY=:1 XAUTHORITY=/tmp/.docker.xauth`, recréé à
      chaque lancement du conteneur.)

## 6. Documentation utilisateur

- [x] L'inventaire toolKit (tâche 2) **est** la documentation
      utilisateur de l'outillage.
- [x] `docs/README.md` du launcher : la ligne « Debug desktop » de la
      table des sources de vérité renvoie à toolKit en précisant que ce
      n'est pas un prérequis.
