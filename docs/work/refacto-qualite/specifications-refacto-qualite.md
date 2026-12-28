# Spécifications — Refactorisation qualité (navigation, données, fluidité)

**Chantier** : `refacto-qualite` · **Branche** : `feature/refacto`
**Rôle tenu** : responsable de projet (périmètre, priorités, cohérence, suivi)
**Ouvert le** : 27 décembre 2026

Ce fichier décrit **ce que le lanceur doit faire pour son utilisateur**.
Aucune considération technique ici : tout le technique est dans
`design-refacto-qualite.md`.

## 1. Le besoin

Le lanceur a grandi page par page. Chaque page est arrivée avec sa façon
de charger ses données, d'afficher un chargement, un vide ou une erreur,
et d'ouvrir ses réglages. Le chantier doit obtenir l'inverse : **un seul
comportement, partout**, sans jamais punir l'utilisateur d'une donnée
absente ou d'un serveur lent.

Deux faits de terrain ont déclenché ce chantier :

- des pages qui semblaient figées (mesuré : la cause était bien le
  réseau payé à chaque geste, corrigé par le moteur de rafraîchissement,
  voir `docs/work/rafraichissement-periodique/`) ;
- un démarrage perçu comme long, « qui dépend des démarrages » (mesuré :
  la recompilation QML après une installation, plus un balayage du
  système de fichiers déclenché par la création d'une page).

## 2. Pour qui

Une personne qui remplace l'écran d'accueil de son téléphone par ce
lanceur, sur un téléphone modeste (mémoire et processeur limités), avec
des connexions variables (Wi‑Fi, données mobiles, avion, hors réseau).
Elle ouvre le lanceur des dizaines de fois par jour.

## 3. Ce qui doit être vrai à la fin du chantier

### 3.1 Navigation

1. Une même intention a un seul chemin. Ouvrir les réglages d'une page,
   revenir en arrière, rafraîchir, ajouter une page : un seul geste
   possible pour chacune, avec le même vocabulaire d'icônes et de
   libellés partout.
2. Toutes les pages présentent les trois mêmes états : **chargement**,
   **rien à afficher** (avec la cause : non configuré, hors réseau,
   refusé), **erreur** (avec ce que l'utilisateur peut faire).
3. Aucun texte visible n'est tronqué au point de rendre deux éléments
   différents indiscernables (cas mesuré : trois émissions d'un même flux
   dont le titre tronqué se ressemblait).
4. Les zones tactiles, les contrastes et les hauteurs de ligne sont
   compatibles avec un usage debout d'une main.

### 3.2 Données

5. Une source de données qui vient d'un serveur est rafraîchie selon
   **une seule règle** : la période choisie dans les réglages de
   l'accueil, ou la demande explicite de l'utilisateur.
6. Passer d'une page à l'autre ne déclenche **aucune** attente réseau.
   Une page toujours vide n'est jamais une réponse acceptable : elle
   affiche ce qu'elle a (copie locale), sinon un chargement, sinon un
   message utile.
7. Une configuration enregistrée s'applique **sans redémarrer**
   l'application (comportement déjà exigé et validé pour deux pages, à
   généraliser à toutes).
8. Les données déjà obtenues sont conservées d'une session à l'autre
   quand c'est possible, pour qu'un redémarrage affiche quelque chose
   immédiatement.

### 3.3 Fluidité et mémoire

9. Le temps entre l'ouverture du lanceur et la page d'accueil
   utilisable est **mesuré**, et ne se dégrade pas d'une version à
   l'autre. Une base de référence est établie, puis respectée.
10. L'empreinte mémoire au repos est **mesurée** et ne se dégrade pas.
11. Aucun balayage de disque, aucun parsing volumineux et aucune
    conversion d'image ne se fait alors que l'utilisateur ne l'a pas
    demandé.

### 3.4 Périmètre d'exécution

12. Le résultat fonctionne sur les deux cibles maintenues :
    `ubuntu-touch-20.04` et `ubuntu-touch-24.04-1.x` (référence).
13. Le travail fait aujourd'hui **réduit** le coût d'un passage futur sur
    la plateforme suivante (Qt6 / Lomiri 2.x), sans le faire maintenant.
14. Les branches `*-xenial` ne reçoivent rien.

## 4. Hors périmètre

- Changer le niveau de confinement de l'application, ou ajouter des
  permissions : décisions documentées, non remises à plat.
- Ajouter une dépendance tierce sans preuve qu'elle existe sur la cible.
- Refonte graphique (thème, style) : l'objectif est la cohérence, pas un
  nouvel habillage.
- Toute nouvelle page ou fonctionnalité qui n'aurait pas été validée par
  le mainteneur après étude de faisabilité.
- Réécrire en C++ ce qui fonctionne en QML : le C++ reste un fournisseur
  de services.

## 5. Comment une tâche sera déclarée finie

Décision du mainteneur (27 décembre) : **toute évolution proposée doit
construire et passer sur toutes les cibles spécifiées et construites**,
c'est-à-dire `ubuntu-touch-24.04-1.x` (référence) et la cible 20.04. Une
amélioration qui ne tient que sur une cible n'est pas livrée : elle est
reportée, ou remplacée par une variante compatible.

Une tâche est finie quand, et seulement quand :

- la **mesure** qui la justifiait a été refaite, avant/après, avec le
  même protocole, sur le même appareil ;
- le diff est relu, limité à ce qu'exigeait la tâche ;
- les chaînes visibles passent par la traduction ;
- la documentation (`docs/ARCHITECTURE.md`, `docs/KNOWN_ISSUES.md`, le
  présent dossier) dit la vérité après le changement ;
- le rapport final sépare : *compile* / *testé sur bureau* /
  *testé sur l'appareil*.

Des dispositifs de vérification automatisés existent (`tests/run.sh`,
`node tools/tests/run.mjs`, `tools/debug/*-check.sh`, listés dans
`AGENTS.md`) ; le job `verify` est écrit mais n'a jamais tourné sur GitHub
Actions, donc il ne compte pas encore comme preuve. « Ça compile » ne
prouve ni le comportement, ni la présence d'un module QML à l'exécution.

## 6. Ce qui ne peut être jugé que sur l'appareil

Le temps de démarrage réel, la fluidité des enroulements de pages, le
comportement réseau (le bureau se déclare hors réseau), la mémoire, la
confinement, les gestes, la disponibilité réelle d'un module QML.
Toute conclusion sur ces points sans appareil est une hypothèse, et doit
être écrite comme telle.
