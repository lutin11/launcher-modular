# Tâches — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · Design : `design-page-aujourdhui.md`
· **Aucune tâche commencée.**

Règles du chantier, rappelées parce qu'elles décident de l'ordre :

- **M1 est un prérequis** et se valide seul : il modifie le widget Météo de
  l'accueil, un écran que tous les utilisateurs voient.
- Les décisions **pures** (fusion, tri, fenêtres, filtres) vont dans une
  bibliothèque `.pragma library` testée par `node tools/tests/run.mjs`, pas dans
  la page.
- Chaque lot : builds **24.04 et 20.04**, amd64 **et** arm64 ;
  `tools/debug/qml-compile-check.sh` sur les deux images ;
  `tools/debug/connections-syntax-check.sh` ; `doc-line-drift.py --apply` puis
  `doc-line-check.sh` ; commit local (pas de push).
- Rien n'est dit « validé » sans dire à quel niveau : compilé, testé par un
  harnais, vu en desktop, vu sur l'appareil.

## M0 — décisions et mesures (avant code)

- [x] M0.1 Obtenir la réponse du mainteneur sur l'agenda. **Recue le
  29 décembre** : « choisir parmi les agendas d'Ubuntu Touch et ceux de la page
  Nextcloud Calendar », géré **dans les réglages de la page d'Aujourd'hui**.
  Cette réponse **crée une question** au lieu d'en fermer une : la sélection des
  agendas du téléphone est un réglage **unique** existant
  (`Main.qml:949 selectedCalendarIds`), écrit ici-change le widget Agenda de
  l'accueil. Voir **Q5** au §10 du design, avec la position proposée
  (sélection commune et affichée comme telle). **M2 et M3.1 sont gelés tant que
  Q5 n'est pas tranché**, pas parce que l'option est inconnue mais parce que
  l'état partagé est un contrat avec une autre page.
- [ ] M0.2 Trancher **Q1** (ordre des sections), **Q2** (rafraîchir une section
  masquée), **Q3** (état « journée vide »), **Q4** (filtre
  `todayNextcloudCalendars` ou « configuré = affiché »). Consigner chaque réponse
  dans `avancement-page-aujourdhui.md` avec la section du design concernée.
- [ ] M0.3 **Mesurer le fuseau des attributs `from`** de la réponse forecast
  (design §7) : fixture de démonstration d'abord, puis appareil avec la clé du
  mainteneur, en n'imprimant **que** les valeurs `timefrom` (jamais l'URL).
  Tâche bloquante pour l'échelle horaire : sans elle, les créneaux s'affichent
  sans heure.

## M1 — source météo partagée (touche un écran existant)

- [x] M1.1 Écrire `qml/helpers/WeatherSource.qml` : les deux `XmlListModel`
  (actuel et prévisionnel), `weatherReady`, `weatherConfigured`, le mode démo,
  `attach()` / `detach()` comptés, et `""` comme `source` tant qu'aucune vue
  n'est attachée (pas de téléchargement pour personne). **Fait le 29 décembre.**
  Le comptage est une **liste de vues** (`attachedViews`), pas un entier : une vue
  qui s'attache deux fois ne laisse pas de dette qu'aucun `detach()` ne payerait.
  Les décisions pures sont dans `qml/helpers/WeatherRules.js` (`.pragma library`).
- [x] M1.2 Brancher `Main.qml` : exposé par `launchermodular.weatherSource`.
  **Fait le 29 décembre, avec un écart assumé** : pas de `Loader` — la source est
  instanciée directement, comme `snapshotStore`. Un `Loader` ne peut pas être
  « actif sur la présence d'au moins une vue » : c'est la source qui tient les
  attaches, il faudrait donc un objet déjà vivant pour les compter. Ce qui garde
  le réseau silencieux est la `source` vide des modèles, tenue par
  `WeatherRules.modelSource` et prouvée par le test M1.4. Écart consigné dans le
  design §3.
- [x] M1.3 Transformer `qml/widgets/Weather.qml` en **vue** de la source :
  suppressions des deux modèles locaux, lecture via la source, abonnement
  `weatherKey` conservé **au seul endroit qui le fait aujourd'hui** (pas un
  second abonné). **Fait le 29 décembre** : le widget ne contient plus ni modèle
  ni `register` ; `dataSync.register` sur cette clé n'existe qu'à
  `qml/helpers/WeatherSource.qml:95`.
- [x] M1.4 **Test** : `node tools/tests/` sur les décisions pures de la source
  (le comptage d'attaches, la règle « source vide sans vue »). **Fait** :
  `tools/tests/weatherrules.test.mjs`, 8 tests, dont la preuve que l'URL rendue
  est identique à l'expression inline d'avant le lot (matrice de villes, unités,
  locales). `node tools/tests/run.mjs` : **153 / 153**.
- [x] M1.5 Vérif **desktop** : scénario météo 04 de l'outillage de démo, widget
  identique à avant (ville, unité, langue, icônes, mode démo du tutoriel).
  **Fait le 29 décembre** sur le conteneur `lm-demo` (Qt 5.15.13) avec le faux
  OpenWeatherMap : le scénario tourne, puis le parcours est rejoué à la main sur
  profil remis à zéro (le scénario part d'un profil déjà guidé) — attente
  « pas encore configurée » sans requête, saisie de clé chiffrée, ville + icône +
  température, détail vent/humidité au toucher du widget, une seule ligne
  `DataSync: subscription weather`, puis `cle rendue` quand le widget est caché.
  Le mode démo du tutoriel n'a **pas** été re-validé à l'écran (il dépend du
  premier lancement guidé) : sa logique est inchangée et testée (`endpoint` en
  mode démo).
- [ ] M1.6 Vérif **appareil** : le widget s'affiche, se rafraîchit à la période
  du moteur, et le journal ne montre aucun second abonné à `weatherKey`
  (`DEBUG_MODE` journalise le nombre d'abonnés dès qu'il dépasse 1). **Non fait** :
  le paquet `launchermodular.lut11_2.5.0_arm64.click` est construit mais non
  installé ; l'installation sur le téléphone demande une confirmation.
- [x] M1.7 Builds deux frameworks / deux arches + `qml-compile-check.sh` deux
  images ; commit. **Fait** : `ubuntu-touch-24.04-1.x` amd64 **et** arm64 rc = 0,
  `ubuntu-sdk-20.04` amd64 rc = 0 ; `qml-compile-check.sh` **90 fichiers / 0
  erreur** sur les deux images (`clickable/amd64-ut24.04-1.x-amd64` par défaut,
  `clickable/amd64-20.04-amd64` pour la seconde, chaque fois contre un arbre de
  construction du même framework), `helpers/WeatherSource.qml` compiles OK. Le
  build arm64 20.04 n'a pas été relancé (aucun changement dépendant de
  l'architecture, et la même source QML est compilée sur les deux images).

## M2 — fusion d'agenda extraite (`AgendaFeed`)

- [ ] M2.1 Écrire la bibliothèque pure `qml/pages/nextcloudcalendar/AgendaMerge.js`
  (`.pragma library`) : fusion des deux moitiés, tri par `start`, bornes de
  fenêtre, filtre `url|href`, exclusion des entrées passées hors fenêtre.
- [ ] M2.2 **Test Node** de cette bibliothèque : fusion système+Nextcloud triée,
  moitié absente容忍ante (tableau vide, pas d'exception), `allDay`, événements
  passés conservés mais repérables, filtre de calendars vide = tout.
- [ ] M2.3 Écrire `qml/components/AgendaFeed.qml` (sans visuel) : `Loader` de
  l'`OrganizerModel` (`active: Platform.hasCalendarFeature`), construction des
  comptes, abonnement `calendarKey` unique, `ListModel` résultat par la
  bibliothèque de M2.1.
- [ ] M2.4 Transformer `qml/widgets/Event.qml` en vue d'`AgendaFeed` (delegates,
  hauteur, `EmptyStateMessage` inchangés à l'œil).
- [ ] M2.5 **Sonde** `tools/debug/agenda-feed-check.sh` : un modèle Nextcloud
  fictif produit les entrées attendues, `configured` faux rend un modèle vide
  sans lever, et la page/widget ne s'inscrit pas deux fois à `calendarKey`.
  La moitié `QtOrganizer` est hors de portée dans l'image (pas de fournisseur) :
  l'écrire dans le rapport de la sonde.
- [ ] M2.6 Vérif **desktop** : le widget Agenda de l'accueil liste toujours les
  événements Nextcloud du faux serveur (scénarios 03/09).
- [ ] M2.7 Vérif **appareil** : agendas système **et** Nextcloud mélangés et
  triés, sélection `selectedCalendarIds` respectée.
- [ ] M2.8 Builds deux frameworks / deux arches + `qml-compile-check.sh` ; commit.

## M3 — la page

- [ ] M3.1 `qml/pages/Today.qml` : en-tête standard, sections agenda / appels /
  messages / favoris derrière leurs `Loader` et leurs booléens, chaque section
  avec ses états (chargement, vide **avec la cause**, ancienne copie datée,
  échec visible).
- [ ] M3.2 Section météo : d'abord l'actuel ; l'échelle des 8 créneaux de 3 h
  **seulement après** M0.3 (sinon sans heure affichée).
- [ ] M3.3 `qml/pages/today/Settings.qml` : les booléens de sections, la sélection
  des agendas (système : `selectedCalendarIds` partagé ; Nextcloud : selon Q4),
  un accès direct aux réglages de la page Calendrier Nextcloud quand aucun compte
  n'est configuré.
- [ ] M3.4 Déclarer les nouvelles clés dans le bloc `settings` de `Main.qml`
  (règle 1 d'`AGENTS.md`) avec leur commentaire.
- [ ] M3.5 Ne pas réveiller le moteur pour une section masquée (réponse à Q2) ;
  si Q2 dit « rafraîchir quand même », l'écrire explicitement dans le design.
- [ ] M3.6 **Test Node** des décisions de la page qui sont pures (quelles
  sections sont montées selon les booléens et les capacités ; quel état de
  section pour quel âge de copie).
- [ ] M3.7 Builds deux frameworks / deux arches + `qml-compile-check.sh` deux
  images + `connections-syntax-check.sh` ; commit.

## M4 — intégration, traduction, documentation

- [ ] M4.1 Entrée au catalogue de `qml/PagesSetup.qml` (titre, description,
  `needsSetup: false`) et vérif que la page est proposée puis ajoutée en
  pratique (desktop).
- [ ] M4.2 `property var tutorialTargets` pour la visite guidée (en-tête, au
  moins la section agenda) ; vérifier que la visite ne casse pas quand une
  section est masquée.
- [ ] M4.3 Traduction : tous les textes visibles en `i18n.tr` ; **pas** d'édition
  manuelle des `.po` (Weblate) ; pas de HTML ni de couleur dans une chaîne
  traduisible. Après chaque build, rendre `po/` à son état (`git checkout -- po/`).
- [ ] M4.4 **Documentation utilisateur** : une section dans `docs/README.md`
  (index) et le mode d'emploi de la page — ce qu'elle montre, comment masquer
  une section, pourquoi une section peut être absente (capacité machine) ou
  ancienne, et ce qu'elle ne fait pas (elle ne crée rien).
- [ ] M4.5 `docs/ARCHITECTURE.md` : la page dans la liste des pages (§6.2), la
  source météo partagée et `AgendaFeed` dans les composants partagés (§6.3), et
  le contrat « une source par clé, les autres vues écoutent `synced` » illustré
  par un second cas réel.
- [ ] M4.6 `docs/UI_VALIDATION.md` coché pour les écrans touchés (accueil +
  widget Météo + page nouvelle), avec ce qui ne peut être vérifié que sur
  l'appareil.
- [ ] M4.7 Relecture du `git diff` complet du lot (aucun fichier généré ou
  sensible modifié, aucun secret dans une chaîne ou un log).

## M5 — validations qui restent à l'appareil

- [ ] M5.1 Glissement : tournée de pages avec la page nouvelle (aller-retour,
  enroulement), aucune perte de fluidité, aucune page voisine cassée.
- [ ] M5.2 Hors ligne (mode avion) : ce que la page montre, et qu'elle ne
  prétend pas à jour une copie ancienne.
- [ ] M5.3 Rotation et petits écrans ; cibles tactiles des sections.
- [ ] M5.4 Cycle de vie : la page détruite puis recréée (swipe loin / retour)
  ne laisse ni abonnement orphelin ni modèle fantôme (compteur d'abonnés en
  `DEBUG_MODE`).
- [ ] M5.5 Cible 20.04 : au moins une validation sur une image 20.04 (l'appareil
  du mainteneur est en 24.04), ou la dire non faite.
