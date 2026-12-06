# Checklist de validation UI/UX

Règles de contrôle applicables **avant tout livrable touchant l'interface**
(QML, assets, styles). Elles sont nées des défauts réellement observés pendant
le chantier « ergonomie » (2026-11/12) : texte qui déborde d'une pilule de
recherche, icônes visibles sous le bouton trois points, engrenage mal centré,
placeholder illisible sur fond clair, icônes de thème ignorant la couleur
demandée.

Le cycle de vérification de la section 8 est **obligatoire** : le rapport
final d'une modification d'UI recopie cette checklist avec ✓/✗/N/A et le
résultat de chaque contrôle. Un contrôle non exécuté est indiqué « non fait »,
jamais coché par défaut.

---

## 1. Géométrie et alignement

- [ ] **Alignements croisés** : deux éléments qui se font face (ex. engrenage
      en haut à droite ↔ champ de recherche) partagent la même marge et la
      même ligne médiane vérifiées en pixels sur capture zoomée, pas « à l'œil »
      sur la capture entière.
- [ ] **Proportions relatives** : la taille d'un élément se juge par rapport à
      ses voisins (les 3 points vs les icônes `gu(2)` de la barre du bas ;
      l'engrenage vs le champ de recherche). Un élément décoratif doit rester
      visuellement subordonné aux éléments d'action voisins.
- [ ] **Unités** : dimensions et marges en `units.gu(...)` (sauf traits fins :
      `units.dp(1)` pour les contours).
- [ ] **Arrondis cohérents** : une « pilule » a `radius: height / 2` ; les
      cartes gardent le rayon des conventions (`SettingsCard`, voir
      `docs/SETTINGS_UI.md`).
- [ ] **Pas de débordement** : aucun texte, image ou anneau ne dépasse le
      bord de son conteneur, **avec la traduction la plus longue** (voir §5)
      et dans les deux marges réservées (engrenage à droite de la recherche).
- [ ] **Réserves de zone** : un élément fixe (engrenage, bouton 3 points)
      réserve sa place dans les éléments voisins (`rightMargin` de la rangée
      de recherche quand l'engrenage est visible ; `anchors.right` du
      `PageIndicator` borné par le bouton trois points).

## 2. Interaction

- [ ] **Une zone, une cible** : chaque pixel cliquable n'appartient qu'à un
      seul contrôle. Vérifier par un **vrai clic** (XTEST/`xact.py sclick`)
      sur le centre ET les bords de chaque nouvel élément interactif, puis
      vérifier l'effet attendu à l'écran — pas seulement « le code semble bon ».
- [ ] **Contrôle flottant au-dessus d'un contenu mobile** : fond **opaque**
      (couleur du conteneur sous-jacent), `z` explicite au-dessus, et zone
      défilante **bornée ou clipée** avant lui. Pas d'icône qui « passe sous »
      un bouton et reste visible : l'utilisateur ne sait plus sur quoi il
      clique.
- [ ] **Cible tactile** ≥ `units.gu(4)` de côté (les points dessinés peuvent
      être petits, leur zone `MouseArea` reste grande).
- [ ] **Accessibilité d'un réglage** : chaque commande d'une page de réglages a
      un `Accessible.name` (ce que l'on règle) et un `Accessible.description`
      (l'effet courant, en toutes lettres) ; elle est atteignable au clavier
      (`activeFocusOnTab: true`) ; un réglage secondaire grisé est aussi
      `enabled: false`, pas seulement changé de couleur — un lecteur d'écran
      n'a pas de gris.
- [ ] **Pas de zone morte** : aucun espace qui avale les clics sans effet
      (surveiller les `MouseArea` `anchors.fill` de conteneurs parents).
- [ ] **Fermetures** : chaque pop-up/modale/tiroir a au moins un moyen de
      fermer visible (bouton) + clic hors zone si pertinent ; la fermeture
      persiste l'état attendu (ex. « Fermer » de la modale des pages écrit
      `settings.page`).
- [ ] **Régression des gestes existants** : swipe horizontal entre pages,
      swipe montant du tiroir de réglages, défilement vertical des listes
      continuent de fonctionner là où un nouvel élément a été ajouté.

## 3. États

- [ ] **Vide** : page sans contenu (aucune page ajoutée, aucune image, aucun
      favori) reste présentable et utilisable.
- [ ] **Chargement** : les contenus distants (RSS, Nextcloud, photos) ont un
      état en cours de chargement et ne laissent pas un trou noir.
- [ ] **Erreur** : erreur réseau/fichier affichée, pas de plante ni de page
      blanche silencieuse.
- [ ] **Sélection** : l'élément sélectionné (pastille de couleur, page active)
      est visible **sur fond sombre ET sur fond clair** (ex. anneau de
      sélection détaché de la pastille, jamais une simple nuance de la même
      couleur).
- [ ] **Désactivé/absent** : l'engrenage de l'en-tête est **toujours présent**
      (sa position ne change jamais) mais **grisé** quand la page courante n'a
      pas de `Settings.qml`, et son clic ouvre un message indiquant où créer la
      configuration ; les éléments conditionnels (`visible`) ne laissent pas
      leur place vide de façon incohérente.

## 4. Thème, fond et contraste

- [ ] **Trois fonds testés** pour chaque vue modifiée : image (photo claire et
      photo sombre si possible), couleur unie sombre, couleur unie claire
      (`#ECEFF1`) ; plus le fond système.
- [ ] **Contraste** : tout texte reste lisible sur ces fonds ; un fond
      translucide sur image est proscrit pour le texte de corps — préférer une
      surface opaque (`#111111`) ou un voile assez dense.
- [ ] **Couleur des icônes** : les icônes de thème (`Icon`) ignorent
      `color` ; forcer la teinte via `ColorOverlay` peint avec
      `settings.textColor` quand l'icône doit suivre le thème.
- [ ] **Fond unie / modes de fond** : tout changement de mode (image, couleur,
      système) se teste **dans l'ordre des transitions** (image → couleur →
      supprimer → système) et survit au rechargement de la page.
- [ ] **Palette** : les couleurs proposées sont exactement celles validées
      (liste dans `qml/pages/home/Settings.qml`) ; la sélection immédiate est
      visible sans recharger.

## 5. internationalisation

- [ ] Toute chaîne visible passe par `i18n.tr(...)` ; aucun HTML ni couleur
      codée en dur dans une chaîne.
- [ ] **Test en français ET dans une traduction plus longue** (l'allemand ou
      l'anglais allongent souvent de 30 %) : rien ne déborde, tout est
      élidé (`elide: Text.ElideRight`) ou retourne à la ligne (`wrapMode`).
- [ ] Les `.po` ne sont **jamais** édités à la main ; un `msgmerge` cassé
      (référence `#: :55`) se répare par `git checkout -- po/<fichier>.po`.

## 6. Rendu et cohérence visuelle

- [ ] Le **z-order** est vérifié sur capture, pas supposé : ce qui doit
      masquer masque (barre du bas sur le contenu, bouton sur les icônes,
      modale sur tout).
- [ ] Un seul style de surface pour un même rôle (les barres et pilules
      sombres partagent `#111111` ; les cartes suivent `docs/SETTINGS_UI.md`).
- [ ] Les animations/transform (translate de la barre du bas) ne laissent
      pas d'espace fantôme ni d'élément coupé.
- [ ] Comparaison **élément par élément avec la maquette** de référence
      (croquis utilisateur), en zoomant les zones difficiles : bords droits,
      angles, jonctions barre/contenu.
- [ ] **Nouvel asset SVG** : une seule couleur plate (les icônes sont teintées
      par `Icon.color`/`ColorOverlay`), **sans `<text>` ni dégradé** (QtSvg ne
      les rend pas — un point d'interrogation se dessine en tracé), gabarit des
      icônes de page (96×96, `#808080`) ; rastériser l'asset hors de l'app et
      vérifier le rendu **gris / blanc / orange** avant de l'utiliser.

## 7. Cible d'exécution

- [ ] Rappeler que la validation **desktop ≠ appareil** : confinement
      AppArmor, services Lomiri, densité d'écran et thème d'icônes diffèrent.
- [ ] Lister explicitement ce qui ne peut être validé qu'appareil (tactile
      réel, rotation, pleine luminosité, thème d'icônes du device, Lomiri
      `Platform.isTouch`).
- [ ] Si un doute subsiste sur la disponibilité d'un module QML
      (`QtGraphicalEffects`, `QtOrganizer`…), le vérifier sur le framework
      cible avant de livrer.

## 8. Cycle de vérification obligatoire (avant livrable)

1. `qmllint -I qml <fichiers touchés>` : aucun **nouveau** warning par
   rapport à l'état de référence (les warnings d'environnement connus sont
   exclus).
2. Lancement desktop (`clickable desktop`) : aucune nouvelle erreur QML dans
   le journal (rechercher `qml:`, `TypeError`, `ReferenceError`,
   `failed to compile`).
3. **Capture de chaque vue affectée** (pas seulement la vue principale) :
   écran d'accueil, réglages de la page concernée, chaque modale/tiroir
   ouvert, chaque état du contrôle modifié.
4. **Comparaison croisée maquette ↔ capture**, zone par zone, avec zoom sur
   les zones dures (texte, bords, coins, superpositions) ; mesurer les
   alignements sur les pixels (`magick ... txt:-`) quand l'alignement est
   requis.
5. **Tests de clic réels** sur chaque élément interactif nouveau ou déplacé
   (bouton, pastille, lien, geste), avec vérification de l'effet à l'écran.
6. Les captures sont conservées (`/home/david/tmp/opencode/`) et les
   fichiers temporaires de debug (console.log, `cursor.shape`, etc.) sont
   retirés du diff final.
7. Cocher cette checklist **dans le rapport** livré à l'utilisateur, avec
   pour chaque ligne non cochée la raison (« non testable sur desktop »,
   « à valider sur appareil »).

## 9. Pièges connus de l'environnement de test

- Le gestionnaire de fenêtres **déplace la fenêtre** de l'app entre le
  lancement et la capture : toujours relire l'origine courante
  (`xact.py size`, via `_NET_FRAME_EXTENTS`) avant tout clic XTEST en
  coordonnées absolues ; sinon les clics tombent à côté et font croire à une
  régression.
- Assurer **une seule instance** de `launchermodular` (tuer les résidus) :
  plusieurs fenêtres faussent la lecture de `_NET_CLIENT_LIST`.
- `xgrab.py` capture la fenêtre cliente exactement → coordonnées de capture =
  coordonnées de clic dans la fenêtre.
- Les captures d'écran se lisent **avant** de conclure ; ne jamais cocher un
  contrôle « capture prise » sans avoir regardé la capture.
- **`Qt.file` vaut `undefined` dans cette application** (moteur `QQmlEngine`
  nu, pas `QQmlApplicationEngine`) : `Qt.file.exists(...)` échoue à l'exécution
  par `TypeError: Cannot read property 'exists' of undefined`, sans que
  `qmllint` le signale. Pour tester l'existence d'un fichier depuis le QML,
  utiliser `Terminalaccess.fileExists(chemin)` (un `QFile::exists`, sans
  `QProcess`).
- Une icône de page absente ne journalise **rien d'autre** que
  `Cannot open: file:///…` : la présence de cette ligne est le test de
  l'état « vide » d'une icône, et son absence valide le repli.
