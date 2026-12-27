# Tâches — Refactorisation qualité

**Chantier** : `refacto-qualite` · **Branche** : `feature/refacto`

Règles de suivi :

- une tâche se coche quand son **critère de vérification** est atteint,
  pas quand le code est écrit ;
- le critère dit où est la preuve (journal, mesure, capture, diff relu) ;
- aucune tâche des lots 3 à 7 n'est lancée sans que le lot 2 (mesures)
  ait donné une base de référence ;
- rappel du projet : **pas de test automatisé, CI = compilation seule**.
  Chaque livraison sépare *compile* / *testé sur bureau* /
  *testé sur l'appareil*.

## 1. Cadrage et documentation

- [x] Créer la branche `feature/refacto` à partir de `develop`.
- [x] Créer le dossier de chantier avec ses 4 fichiers.
- [ ] Faire l'inventaire documentaire : pour chaque `.md` de `docs/`,
  vérifier qu'il dit la vérité sur le code d'aujourd'hui
  (`ARCHITECTURE.md`, `KNOWN_ISSUES.md`, `UX_ROADMAP.md`, `QT6.md`,
  `SETTINGS_UI.md`, `UI_VALIDATION.md`, `LIGHT_DARK_WORK.md`,
  `PACKAGING_*.md`).
  → vérif : tableau dans `design-…` avec, par fichier, *à jour* ou la
  liste des affirmations fausses, corrigées à la source.
- [ ] Consigner la convention « carte du projet » : `AGENTS.md` +
  `docs/ARCHITECTURE.md` tiennent lieu de `PROJECT-CONTEXT.md` ; ne pas
  dupliquer. → vérif : la règle est écrite dans `docs/README.md`.
- [ ] Mettre `docs/README.md` en conformité (index, statut, source de
  vérité unique). → vérif : chaque fichier de `docs/` apparaît une fois.
- [x] **Signaler et trancher une contradiction normative** : `AGENTS.md`
  (§ Build, tests and review) affirme que le projet n'a aucun test
  automatisé, alors que `tests/run.sh` + `tests/xmltvhelper/` existent et
  que `docs/README.md` les documente. Proposition de reformulation :
  « le projet a un harnais de tests C++ limité (`tests/run.sh`, QtTest
  sur `XmltvHelper`), lancé à la demande dans le conteneur Clickable ;
  la CI ne les exécute pas et ne vérifie pas les imports QML ».
  → vérif : accord du mainteneur, puis correctif d'`AGENTS.md` (fichier
  normatif : modification proposée, jamais implicite). **Tranché le 27 décembre**
  (accord explicite du mainteneur) : `AGENTS.md` corrigé — le harnais
  `tests/run.sh` est déclaré, la règle devient « toute évolution doit
  construire et passer sur les deux cibles maintenues », et les tests
  d'une fonction pure se font dans ce harnais.

## 2. Mesures de référence (avant toute optimisation)

- [ ] Écrire le protocole de mesure dans ce fichier : état de l'appareil
  (debug désactivé, même build, même charge), définition de « prêt »,
  nombre de répétitions.
- [ ] Mesurer l'empreinte mémoire au repos : `VmRSS` du processus,
  30 s après l'affichage de la page d'accueil, 3 lancements.
  → vérif : 3 valeurs + médiane notées avec le hash du build.
- [ ] Mesurer le temps d'affichage utilisable (journal horodaté, du
  premier message du processus au premier état « page rendue »), hors
  premier lancement après installation (recompilation QML).
- [ ] Compter les requêtes réseau d'un scénario fixe (ouvrir l'app,
  visiter 6 pages, revenir) avec le mode débogage, puis sans.
  → vérif : compte consigné ; le mode débogage a un surcoût chiffré.
- [ ] Recenser les frames lentes (`Last frame took`) d'une tournée de
  pages type.
- [ ] Établir la même base sur le bureau (`clickable desktop`) pour ce
  qui s'y transpose, en disant explicitement ce qui ne s'y transpose
  pas (réseau, confinement, mémoire).

## 3. Uniformisation du chargement des données

Dépend de l'inventaire (§8 du design) et du choix du mainteneur entre
les options A / B / C du §4 du design.

- [ ] Retirer les rafraîchissements qui court-circuitent le moteur
  (minuteurs de page, rechargements à la création), un par un, avec
  pour chacun la note : *comportement avant*, *comportement après*,
  *ce qui reste volontairement hors moteur*.
- [ ] Généraliser les trois états (chargement / vide avec cause /
  erreur avec action) à toute page qui affiche des données serveur.
- [ ] Généraliser « configuration enregistrée → effet immédiat » aux
  pages qui ne l'ont pas (deux l'ont : Nextcloud Fichiers, guide TV).
- [ ] Centraliser les besoins recopiés (URL, nettoyage de texte, lecture
  de configuration de page, affichage d'erreur), dans l'ordre du plus
  copié au moins copié.
- [ ] Vérifier qu'aucune page ne garde un abonnement ou un minuteur
  après sa destruction (fuites). → vérif : journal d'une tournée
  complète sans `plus aucun abonne` pour une clé jamais souscrite, sans
  passe pour une page fermée.

## 4. Fluidité

- [ ] Appliquer les corrections de la revue plateforme, classées A
  (QML seul) en premier.
- [ ] Images : taille de chargement adaptée, mipmaps là où un défaut
  est documenté (`docs/KNOWN_ISSUES.md` §15).
- [ ] Listes longs volumes : `cacheBuffer`, delegates allégés, ou
  pagination, là où l'inventaire a trouvé un modèle > 1000 entrées.
- [ ] Parsing de gros corps de réponse hors du thread GUI, ou borné,
  là où l'inventaire l'a montré (dont le CalDAV de la page calendrier).
- [ ] Vérifier l'absence de régression sur la sensation de glissement
  sur l'appareil (tournée de pages, aller et retour, enroulement).

## 5. Emprise mémoire

- [ ] Réduire ce que la base de référence désigne, dans l'ordre du gain
  attendu.
- [ ] Vérifier que les copies locales (cache HTTP, instantanés JSON)
  restent bornées en taille et nettoyées. → vérif : taille mesurée des
  fichiers de données après une session type, avant/après.
- [ ] Contrôler le coût du clonage de pages par le pager (deux
  instances de la même page coexistent pendant l'enroulement) : ce qui
  est dupliqué, ce qui pourrait être partagé.

## 6. Navigation et UX (issues de la revue UI/UX)

- [ ] Traiter les incohérences à impact fort relevées par la revue,
  une par une, en lisant `docs/UI_VALIDATION.md` avant chaque livraison
  de parties visibles.
- [ ] Unifier le vocabulaire des actions d'en-tête (rafraîchir, réglages)
  sur les 15 pages.
- [ ] Traiter les titres tronqués qui rendent deux éléments
  indiscernables (décision du mainteneur : en l'état, laisser — à
  rouvrir si un autre cas se présente).
- [ ] Étudier les nouvelles pages proposées **une fois** leur faisabilité
  prouvée (module déjà utilisé dans le dépôt ou plugin existant).
  → vérif : chaque proposition retenue cite la ligne du dépôt qui
  prouve la disponibilité ; les propositions classées C sont listées
  avec la raison de l'abandon.

## 7. Préparation plateforme (Qt6 / 26.04)

- [ ] Traiter les faux positifs et les imports à risque relevés par la
  revue plateforme, en commençant par ceux qui cassent à l'exécution.
- [ ] Rendre visible l'absence d'un module QML **avant** la mise en
  production (la CI ne vérifie pas les imports).
- [ ] Petites étapes de désendettement Qt6, réversibles, sans casser
  la cible 20.04 (Qt5).

## 8. Tests

**Constat corrigé le 27 décembre** : contrairement à ce qu'écrit
`AGENTS.md` (« The project has no automated tests »), le dépôt **a une
infrastructure de tests** — `tests/run.sh`, deux suites QtTest
(`tests/xmltvhelper/tst_xmltvhelper.cpp`, `tst_xmltvcore.cpp`) sur des
flux XMLTV réels (`fixtures/` : `fr-tnt.xml`, `fr-tnt.xml.gz`,
`fr-tnt.zip`, `ar-pluto.xml`, `jp-japanterebi.xml`), exécutables dans le
conteneur Clickable des deux frameworks :

```
CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable run tests/run.sh
CLICKABLE_FRAMEWORK=ubuntu-sdk-20.04 clickable run tests/run.sh
```

`docs/README.md` (sources de vérité) documente ces tests. La
contradiction est relevée en tâche 1.5 : **les tests existants sont la
base de référence du chantier**, il n'y a pas d'infrastructure à créer.

- [ ] Exécuter `tests/run.sh` sur les **deux** frameworks et consigner le
  résultat (nombre de cas, succès/échecs, hash du build).
  → vérif : sortie complète archivée dans ce dossier.
- [ ] Étendre le harnais **existant** (même lancement, mêmes fixtures)
  aux fonctions pures touchées par les lots 3 à 5 : parsing WebDAV, tri
  de flux, comparaison de versions, construction d'URL, nettoyage de
  texte. Pas de seconde infrastructure.
- [ ] Pour toute fonction pure touchée à l'occasion d'un défaut : test
  écrit **avant** la correction, avec jeu de données dédié.
- [ ] Cas limites à couvrir systématiquement : réponse vide, réponse
  hors délai, hors réseau, configuration incomplète, page sans `uid`,
  modèle à 0 et à 5000 entrées.
- [ ] Ce que les tests C++ ne couvrent pas (comportement QML, rendu,
  réseau réel, gestes) reste une **grille manuelle** dans
  `docs/UI_VALIDATION.md` + un contrôle d'inventaire des imports résolu
  dans le conteneur des deux cibles.
- [ ] Pour toute fonction pure touchée par un lot : test écrit **avant**
  la correction quand c'est un défaut, avec jeu de données dédié.
- [ ] Cas limites à couvrir systématiquement : réponse vide, réponse
  hors délai, hors réseau, configuration incomplète, page sans `uid`,
  modèle à 0 et à 5000 entrées.

## 9. Documentation utilisateur

- [ ] Mettre à jour `docs/ARCHITECTURE.md` (§ moteur de rafraîchissement,
  § persistance, § chargement des pages) à la fin de chaque lot qui
  change une mécanique.
- [ ] Mettre à jour la partie utilisateur du `README.md` si un geste
  change (où l'on rafraîchit, où l'on configure la période).
- [ ] Tenir `docs/KNOWN_ISSUES.md` : un défaut réparé y est marqué
  comme tel avec sa preuve ; un défaut découvert y entre avec sa cause
  vérifiée.
- [ ] Rendre `docs/UI_VALIDATION.md` utilisable tel quel pour la
  validation appareil des lots 4 et 6.

## 10. Restes du chantier précédent, à solder ici

- [ ] T35 et T36 de `docs/work/rafraichissement-periodique/` : installés,
  **non validés** sur l'appareil (le téléphone s'est déconnecté pendant
  l'installation). À valider, puis cocher.
- [ ] T33 : dernier contrôle (pas d'article dupliqué après un enroulement)
  — le cas signalé a été expliqué (le flux contient trois émissions
  distinctes), la mesure directe reste à faire.
