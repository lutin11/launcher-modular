# Documentation — index et sources de vérité

Point d'entrée unique de la documentation (créé le 2026-12-01). Il répond à
trois questions : **quel fichier lire**, **qui fait autorité sur quoi**, et
**quels doublons ont été supprimés**. En cas de doublon ou de contradiction,
corriger à la source et mettre à jour cet index — ne pas recopier le texte
dans un second fichier.

## 1. Cartographie

| Fichier | Rôle | Statut | Lire quand… |
|---|---|---|---|
| `AGENTS.md` | Règles de travail imposées à tout agent/contributeur : périmètre shell, Git, sécurité, Qt/QML, build, définition de « terminé » | Normatif, vivant | Avant toute intervention |
| `README.md` | Présentation, installation, build clickable, **recettes des paquets desktop** (`.deb`, AppImage, RPM), création de pages personnalisées | Vivant | Installer, construire, écrire une page |
| `SECU.md` | Audit de sécurité S1–S10 : constat, correction, preuve, reste à valider sur matériel | Vivant, état daté | Toucher sudo, URL, stockage, pages tierces |
| Dépôt **toolKit** (externe : `github.com/lutin11/clickable_debut_tool_kit`) | Outillage de débogage du mainteneur : pilotage de l'app desktop (`x11/`), profil de test (`profile/`), serveurs factices (`mocks/`), sondes matériel radio (`hifi/`) ; son `docs/DEBUG_README.md` en est le runbook | Externe, **jamais un prérequis** de build ou de test | Déboguer l'UI sur desktop, préparer un profil, imiter un service |
| `docs/ARCHITECTURE.md` | Référence : stack, structure, modules, données, procédures (ajouter réglage/page/widget/plugin) | Vivant | Avant tout changement de code |
| `docs/KNOWN_ISSUES.md` | Backlog : défauts connus classés par priorité, avec leur état | Vivant | Chercher si un défaut est déjà connu |
| `docs/SETTINGS_UI.md` | Conventions d'interface des pages de réglages (composants partagés, champs de chemin, clavier) | Vivant | Créer/modifier une page de réglages |
| `docs/UI_VALIDATION.md` | Checklist de validation UI/UX et **cycle de vérification obligatoire avant livrable** | Vivant, contraignant | Livrer tout changement d'interface |
| `docs/LIGHT_DARK_WORK.md` | État des lieux et plan page par page du support thème sombre/clair (couleurs en dur, jetons, régressions) | Plan de travail | Toucher aux couleurs/thèmes, préparer la bascule |
| `docs/UX_ROADMAP.md` | Analyse, points bloquants et phases du lot UX demandé (états vides « Add … », grille TV, horloge, catégories Home, widget notifications, environnements de test, tri IDEA) | Plan de travail, daté | Préparer ou reprendre un point du lot UX |
| `docs/QT6.md` | Préparation Qt 6 : ce qui est prêt, blocages, procédure | Note de préparation, datée | Toucher C++/CMake/API Qt |
| `docs/PACKAGING_DESKTOP.md` | Étude du packaging desktop : faisabilité, dépendances réelles, AppImage, détection de capacités | Référence technique, datée | Modifier `packaging/desktop/` |
| `docs/PACKAGING_WORKLOG.md` | Journal de session **figé au 24/11/2026** | Archive | Comprendre l'historique, jamais comme référence |
| `.opencode/plan/ergonomie.md` | Journal de travail de la branche `ergonomie` : audit UX du 30/11 et constats vérifiés point par point (souche de `docs/UX_ROADMAP.md`) | Journal de travail, daté | Reprendre un point d'ergonomie ou un constat desktop |
| `docs/work/<fonctionnalité>/` | Dossier de chantier : spécifications, design, tâches cochées, avancement (un sous-répertoire par fonctionnalité en cours ; ex. `refacto-qualite`, `barre-pages-carrousel`, `rafraichissement-periodique`, `calendrier-evenements-nextcloud`, `page-aujourdhui`, `kodi-navigation-lecture`, `page-hifi`) | Journal de travail, daté | Reprendre ou livrer la fonctionnalité concernée |
| `docs/work/page-hifi/api-undok-page-hifi.md` | Référence du sous-ensemble de l'API UNDOK/Frontier Silicon `fsapi` implémenté (grammaire, réponse, nœuds, limites), des sondes de découverte et des sources documentaires | Référence datée (mesures 30–31 décembre 2026) | Auditer, étendre ou rejouer la découverte de l'API Hi-Fi |

## 2. Sources de vérité

| Sujet | Source de vérité | Remarque |
|---|---|---|
| Version de l'app | `manifest.json.in`, `appVersion` de `qml/Main.qml`, `ChangeLogs.qml` | Modifiés ensemble, seulement pour une release (règle 8 d'`AGENTS.md`) ; aucun `.md` ne fait foi |
| Framework | `clickable.yaml` | 24.04-1.x = référence ; 20.04 et `*-xenial` = maintenance |
| Build clickable | `README.md` §How to build + `clickable.yaml` | `AGENTS.md` §Clickable ne fixe que les règles d'usage |
| Paquets desktop | `README.md` §Building the desktop packages + `packaging/desktop/*.sh` + `.github/workflows/desktop.yml` | Seule copie des recettes ; les autres fichiers y renvoient |
| Structure et code | `docs/ARCHITECTURE.md` | Le code prime : en cas d'écart, corriger la doc et le signaler |
| Règles de travail | `AGENTS.md` | Prime sur les autres docs pour les procédures |
| Sécurité | État : `SECU.md` — À faire : `KNOWN_ISSUES.md` §1 — Règles : `AGENTS.md` §Application security | Ne pas mélanger les trois rôles |
| UI des réglages | Conventions : `SETTINGS_UI.md` — Validation visuelle : `UI_VALIDATION.md` | Deux fichiers, deux usages |
| Pages et widgets | `ARCHITECTURE.md` §6.2/6.3 | |
| Ce qu'une page dit **d'elle-même à l'utilisateur** | Les textes de l'application : la page de réglages de la page (`qml/pages/<nom>/Settings.qml`, avec ses points d'aide et son « About this page ») et la visite guidée (`qml/components/Tutorial.qml`) | Aucun fichier de `docs/` n'atteint un paquet installé : le mode d'emploi se lit là où l'utilisateur est. Ces textes passent par `i18n.tr` et sont traduits par Weblate ; leur rôle (et non leur structure) n'est donc dupliqué dans aucun `.md`. La structure d'une page reste dans `ARCHITECTURE.md` §6.2 |
| Debug desktop | Outillage hôte : dépôt **toolKit** (non requis) ; sondes de non-régression : `tools/debug/` de ce dépôt | Le pilotage (captures, clics, profil) vit dans toolKit avec son runbook ; les sondes qui vérifient le code de l'app restent ici, la CI en lance six |
| Tests automatisés | `AGENTS.md` §Build, tests and review (liste des dispositifs) ; `tests/run.sh` + `tests/xmltvhelper/` + `tests/contacthelper/` + `tests/terminalaccess/` + `tests/platform/` (QtTest) ; `tools/tests/run.mjs` (Node) ; `tools/debug/*-check.sh` (sondes) | Le job `verify` de `.github/workflows/main.yml` les lance sur les deux frameworks mais n'a jamais tourné sur GitHub Actions ; en pratique la CI livrée n'a encore que compilé. QtTest exige un TTY : `script -qec "CLICKABLE_FRAMEWORK=<framework> clickable run tests/run.sh" /dev/null` |

## 3. Doublons supprimés

| Doublon | Traitement |
|---|---|
| Recettes de paquets recopiées dans `toolKit/docs/DEBUG_README.md` §9 (et sans le RPM) | Remplacées par un renvoi au `README.md` |
| Capture « Global settings » dans la galerie du `README.md` | Retirée : la page globale `qml/Settings.qml` a été supprimée |
| « Global settings » dans l'ordre de migration de `SETTINGS_UI.md` | Retiré, et note ajoutée sur la suppression de la page |
| `PACKAGING_WORKLOG.md` intitulé « ne pas committer » alors que le fichier est suivi | Retitré « journal archivé », figé au 24/11/2026 |
| `.rpm` « écarté » dans `PACKAGING_DESKTOP.md` §1 alors qu'un RPM est livré | Renvoi ajouté : le RPM est un emballage de l'AppImage, pas une build native |
| `VALIDATION_PACKAGES.md` (journal de tests par cible, 1300 lignes, chemins personnels) | Supprimé le 2026-12-07 : journal de livraisons daté, sans valeur de référence ; l'historique reste dans Git |

## 4. Chevauchements assumés (ne pas fusionner)

- `SECU.md` et `KNOWN_ISSUES.md` §1 : le premier est l'état daté avec preuve,
  le second le backlog actionnable. Un correctif ne se recopie pas dans le
  backlog : on y met un renvoi.
- `PACKAGING_DESKTOP.md` et `PACKAGING_WORKLOG.md` : étude vs journal. Le
  journal ne doit plus être enrichi ; toute nouvelle information va dans
  l'étude.
- `ARCHITECTURE.md` et `AGENTS.md` : l'un décrit le code, l'autre impose des
  règles. Une règle ne vit que dans `AGENTS.md`, une procédure technique que
  dans `ARCHITECTURE.md`.

## 5. Maintenance

- `PROJECT-CONTEXT.md` n'existe pas dans ce dépôt : `AGENTS.md` (règles)
  et `docs/ARCHITECTURE.md` (structure et procédures) en tiennent lieu. Les
  tenir à jour au lieu de dupliquer.
- Toute nouvelle documentation s'ajoute au tableau §1 avec son rôle, son
  statut (vivant / daté / archive) et sa source de vérité.
- Pas de copie de commandes entre fichiers : un fichier canonique, des renvois
  ailleurs.
- Une affirmation « corrigé » doit être datable et vérifiable (fichier, test,
  capture) ; sinon la marquer « à confirmer ».
- Les `.po` ne sont jamais édités à la main (Weblate) ; un `.po` corrompu par
  un `msgmerge` se restaure depuis Git.
