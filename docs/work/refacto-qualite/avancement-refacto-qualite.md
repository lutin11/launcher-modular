# Avancement — Refactorisation qualité

**Chantier** : `refacto-qualite` · **Branche** : `feature/refacto`

Journal : les décisions du mainteneur, les faits mesurés, les raisons
d'un report. Ni un historique de commits, ni une redite du code.

## 27 décembre — ouverture du chantier

### Décisions du mainteneur

1. Le rôle de **responsable de projet** est confié : tenir le périmètre,
   les priorités, la cohérence du code et de la documentation, et le
   suivi fait/à faire.
2. Une branche dédiée : `feature/refacto`, créée depuis `develop`.
   Ni push, ni merge sans demande (règle du dépôt : jamais sur
   `develop`, `master`, `main`).
3. Deux regards d'expert sont **obligatoires** dans la méthode, pas
   optionnels : un expert **UI/UX** pour la navigation (avec l'ordre
   explicite de ne rien proposer qui ne soit pas réalisable), un expert
   **plateforme UBports** pour 20.04, 24.04 et la suite.
4. Les cibles de préconisation sont nommées : **empreinte RAM**,
   **fluidité**, et **uniformisation des mécanismes de chargement** —
   avec la contrainte permanente : **une page ne bloque pas** quand la
   donnée n'est pas encore là.

### Ce qui a été fait ce jour

- Branche `feature/refacto` créée. Dossier de chantier ouvert (les
  4 fichiers) ; spécifications écrites, design en cadre à compléter.
- Trois revues lancées en parallèle (UI/UX, plateforme, inventaire des
  chargements), en lecture seule, avec consigne d'honnêteté : distinguer
  *vérifié dans le code*, *déduit*, *à vérifier sur l'appareil*, et
  rendre « rien à signaler » plutôt que d'inventer.
- Outillage demandé par le mainteneur — `lutin11/clickable_debut_tool_kit`
  — **inexploitable en l'état** : le dépôt GitHub est vide (vérifié sur
  la page du dépôt le 27 décembre). Question posée : s'agit-il d'un
  chemin local ?

### Choix de méthode actés

- **Pas de `PROJECT-CONTEXT.md`** dans ce dépôt : `AGENTS.md` (règles,
  points sensibles) et `docs/ARCHITECTURE.md` (structure, procédures
  d'extension) en tiennent déjà lieu, et la règle du projet est de ne
  pas dupliquer. La règle de maintenance de cette « carte » est donc
  reportée sur ces deux fichiers (tâche 1.3).
- **Mesurer avant d'optimiser** : aucun lot de fluidité ou de mémoire ne
  démarre sans la base de référence du lot 2. Un gain non mesuré s'écrit
  comme une hypothèse.
- **Aucun code de refactoring avant validation** : les options
  d'uniformisation (A moteur unique / B moteur + couche d'accès / C
  descente en C++) sont posées dans `design-…` §4 avec une
  recommandation (A puis B partiel), à trancher par le mainteneur.

### Héritage au moment de l'ouverture (état réel, non soldé)

- `docs/work/rafraichissement-periodique/` : chantier en cours de
  soldation. T34 validé sur l'appareil. **T35 et T36 installés mais non
  validés** : le téléphone s'est déconnecté d'`adb` pendant
  l'installation, le paquet est en place, le contrôle n'a pas pu être
  fait. Reporté dans les tâches 10.1 de ce chantier.
- La lenteur de démarrage signalée par le mainteneur est expliquée en
  partie (recompilation QML après installation, confirmée par un second
  lancement plus rapide) et en partie mesurée (balayage du système de
  fichiers à la création de la page Fichiers, corrigé — correctif non
  validé). Détail : `docs/KNOWN_ISSUES.md` §17.
- Un cas de « trois entrées identiques » dans la page Flux a été
  démêlé : le flux contient bien trois émissions distinctes ; la
  confusion vient du titre tronqué. Décision du mainteneur :
  **laisser en l'état** (tâche 6.3).

### Contradiction normative relevée pendant l'ouverture (importante)

`AGENTS.md` §Build, tests and review : « The project has no automated
tests ». **Faux** : `tests/run.sh` lance deux suites QtTest
(`tests/xmltvhelper/tst_xmltvhelper.cpp`, `tst_xmltvcore.cpp`) sur des
flux XMLTV réels, dans le conteneur Clickable, pour les deux frameworks
cibles ; `docs/README.md` les documente comme « seuls tests du dépôt ».

Ce n'est pas une nuance : pendant des jours, la règle « aucun test » a
servi à justifier de ne rien exécuter et de tout valider à la main sur
l'appareil. Le chantier prend donc pour base de référence le harnais
existant (tâches 1.5 et 8), et la correction d'`AGENTS.md` est soumise au
mainteneur plutôt que faite en douce — le fichier est normatif.

Ce que la règle gardait de vrai, à ne pas jeter avec l'eau du bain : la
CI n'exécute pas ces tests, et **rien ne vérifie les imports QML** avant
l'exécution sur l'appareil.


### 27 décembre (après-midi) — décisions reçues

- **Multi-cibles, sans exception** : le mainteneur pose comme règle que
  toute évolution proposée **construise et passe** sur les versions
  spécifiées et construites — `ubuntu-touch-24.04-1.x` (référence) et
  20.04. La règle entre dans les spécifications (§5) et dans `AGENTS.md`.
- **`AGENTS.md` corrigé** (accord explicite) : le harnais `tests/run.sh`
  est reconnu comme existant, la mention « le projet n'a aucun test
  automatisé » disparaît ; les tests d'une fonction pure se font dans ce
  harnais, et une infrastructure nouvelle reste soumise à accord.
- **Outillage** : le tool kit `lutin11/clickable_debut_tool_kit`, relu en
  local sur autorisation, **ne contient aucun commit** (`git log --all`
  vide ; seuls `.idea/.gitignore` et `.idea/misc.xml` à l'index). Rien à
  exploiter en l'état ; la question du contenu attendu reste ouverte.

### Un piège d'outillage à connaître avant de vouloir « prouver » un test

`clickable run tests/run.sh` **exige un TTY** : lancé dans un pipeline ou
un contexte sans terminal, il échoue sur `the input device is not a TTY`
après avoir préparé l'image, ce qui ressemble à un échec des tests alors
que rien n'a été exécuté. Le contournement qui marche : allouer un
pseudo-terminal (`script -qec "…" /dev/null`). À écrire quelque part avant
que quelqu'un ne conclue « les tests sont cassés » sur ce seul message.
