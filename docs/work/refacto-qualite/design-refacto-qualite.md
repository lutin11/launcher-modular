# Design — Refactorisation qualité

**Chantier** : `refacto-qualite` · **Branche** : `feature/refacto`
**Statut** : cadre posé, contenu technique **en cours**. Les sections 4 à 7
seront remplies par les trois revues commandées le 27 décembre (voir §8).

## 1. Ce fichier, et ses voisins

- Ce que l'utilisateur doit obtenir : `specifications-refacto-qualite.md`.
- Ce qui est fait, décidé, reporté : `tasks-refacto-qualite.md` et
  `avancement-refacto-qualite.md`.
- L'architecture générale du lanceur, seule source de vérité sur la
  structure : `docs/ARCHITECTURE.md`. Ce fichier ne la redécrit pas, il
  s'y branche.
- Les défauts connus et leurs causes vérifiées : `docs/KNOWN_ISSUES.md`.

## 2. Ce qui est déjà en place (état daté, vérifié dans le code)

- **Moteur de rafraîchissement** : `qml/helpers/DataSync.qml`, un
  `QtObject` créé dans `Main.qml` et exposé en `launchermodular.dataSync`.
  Une source à la fois, file d'attente pour les demandes manuelles, clé
  = identité de la source (les clés par page portent l'`uid` de la page),
  période `settings.dataRefreshMinutes`. Signal `synced`.
  Détail complet : `docs/work/rafraichissement-periodique/`.
- **Cache HTTP avec copie locale** : `qml/helpers/CachedHttpRequest.qml`
  + son `WorkerScript`, base `u1db` (`cached-requests-db`), une seule
  instance pour tout le lanceur (`launchermodular.feedCache`).
- **Autres voies de données, indépendantes du moteur** : WebDAV Nextcloud
  en JavaScript, CalDAV, `LocalStorage` (notes, tâches, flux),
  `FolderListModel` (photos, vidéos, fichiers), contacts et médias via
  les modules du bureau, `Terminalaccess` (un `QProcess` partagé, appels
  bloquants), plugins C++ (`Platform`, `SecureStore`, `CalculatorHelper`,
  etc.).
- **Persistance** : réglages dans le fichier de profil, sauvegarde des
  `ListModel` racines en `Component.onDestruction` de `Main.qml` ;
  instantanés JSON dans les réglages pour ce qui doit survivre.
- **Pages** : chargeées par `Qt.createComponent` dans le contexte de
  `Main.qml` (`qml/pages/NamePage.qml` + `qml/pages/name/Settings.qml`),
  `pageUid` injecté **après** la création de la page.

## 3. Principes directeurs du chantier

1. **Une décision = un endroit.** Un besoin transversal (construire une
   URL, nettoyer un texte de flux, afficher un état vide, lire la
   configuration d'une page) est implémenté une fois, puis utilisé.
2. **La page ne décide pas du quand, elle décide du quoi.** Le *quand*
   appartient au moteur ; la page fournit son *comment* (la fonction qui
   va chercher) et rend la main quand c'est fini.
3. **Une page n'attend jamais le réseau.** Elle affiche d'abord ce
   qu'elle a, jamais rien sans le dire.
4. **On ne déplace pas la logique entre C++ et QML** sans demande : le
   C++ reste un fournisseur de services.
5. **Mesurer avant de croire.** Toute optimization annoncée a une mesure
   avant/après avec le même protocole, sinon elle est écrite comme
   hypothèse.
6. **Petites étapes réversibles.** Pas de grande réécriture ; chaque
   lot se livre, se valide sur l'appareil, puis on enchaine.

## 4. Le problème central : les voies de chargement sont parallèles

L'inventaire (en cours) doit chiffrer : combien de voies distinctes
vont chercher des données, combien court-circuitent le moteur, combien
de minuteurs tournent en permanence, et quels besoins sont codés en
double. Trois options seront évaluées sur ces chiffres, **puis proposées
au mainteneur avant tout code** :

| Option | Principe | Coût | Risque |
|---|---|---|---|
| A — Moteur unique | Tout rafraîchissement passe par `DataSync` ; les voies hors moteur (minuteurs de page, rechargements à la création) sont supprimées une à une | Faible, progressif | Le moteur doit connaître quelques cas de plus (prévisualisations, flux d'images) |
| B — Moteur + couche d'accès | En plus de A, une seule couche d'accès par protocole (HTTP, WebDAV, CalDAV, fichiers locaux) partagée par toutes les pages | Moyen | Toucher beaucoup de pages ; nécessite un protocole de validation appareil |
| C — Descente en C++ | Réseau, cache et parsing dans les plugins C++ ; QML n'affiche que | Élevé | Contredit « le C++ est un fournisseur, pas un cerveau » ; breaking change sur deux cibles |

Recommandation initiale (non encore validée) : **A d'abord, B ensuite
et partiellement**, jamais C pour l'ensemble. À confirmer avec les
chiffres de l'inventaire.

## 5. Fluidité (à compléter)

Points déjà mesurés et consignés : `docs/KNOWN_ISSUES.md` §17 (coût d'un
démarrage froid, balayage de fichiers à la création d'une page — corrigé,
non validé sur l'appareil), §16 (une passe réseau reste chère en
JavaScript sur le thread GUI). Restes à chiffrer par la revue plateforme.

## 6. Emprise mémoire (à compléter)

Protocole de référence à écrire avant toute amélioration : mesure de
`VmRSS` après 30 s au repos sur la page d'accueil, debug désactivé, même
build, même appareil, trois lancements. Puis pistes classées par gain
attendu.

## 7. Préparation Qt6 / plateforme 26.04 (à compléter)

À partir de la critique de `docs/QT6.md` par la revue plateforme :
petites étapes réversibles, en gardant 20.04 (Qt5) fonctionnel.

## 8. Revues commandées (27 décembre)

| Revue | Attendu | Intégrée dans |
|---|---|---|
| UI/UX (navigation) | carte de navigation, matrice des incohérences entre les 15 pages, propositions classées A/B/C (C = non réalisable sans preuve) | § ci-dessous + `tasks` lot UX |
| Plateforme UBports (20.04 / 24.04 / 26.04) | audit des imports et de leur disponibilité, feuille de route Qt6, contraintes cycle de vie/confinement, mesures de performance | § 5 à 7 + `tasks` lot plateforme |
| Inventaire des chargements | tableau de toutes les voies de données, minuteurs, doublons, points bloquants | § 4 + `tasks` lot uniformisation |

> Les conclusions de ces revues seront recopiées ici **avec leur
> preuve** (fichier:ligne) et leur statut : *vérifié dans le code*,
> *déduit*, *à vérifier sur l'appareil*. Une proposition sans preuve de
> faisabilité n'entre pas dans les tâches.

## 9. Décisions actées

Aucune pour l'instant. Chaque décision prise par le mainteneur est
notée ici en une ligne avec sa date, et consignée avec son contexte dans
`avancement-refacto-qualite.md`.
