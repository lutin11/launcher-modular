# Avancement — Carrousel circulaire de la barre de pages

Journal des décisions et faits marquants. Le détail des cases est dans
`tasks-barre-pages-carrousel.md`.

## 2026-12-26 — ouverture du chantier

- Demande du mainteneur : avec beaucoup de pages, les icônes des extrémités
  sont difficiles à atteindre ; le glissement gauche/droite sur la barre doit
  faire défiler les icônes de façon circulaire.
- Constat code (branche `develop`, `45f0fba`) : le glissement horizontal sur la
  barre change déjà la page de façon circulaire (`Main.qml`, `MouseArea` de
  `bottomBarLayout`), mais ne fait pas défiler la ligne d'icônes elle-même ; en
  débordement la ligne est plaquée à gauche et seule l'icône courante est
  garantie visible (`keepCurrentVisible`).
- Choix S1 (voir `design-…md`) : carrousel manuel à rangée clônée et modulo,
  réutilisant le `MouseArea` existant ; pas de `Flickable`.

## 2026-12-26 — décisions du mainteneur

1. En débordement, le geste horizontal sur la barre **ne change plus la page** :
   il défile les icônes ; on va à la page en touchant l'icône ou en glissant la
   page elle-même. — OUI.
2. Tant que toutes les icônes tiennent, comportement actuel conservé
   (swipe = page, rangée centrée). — OUI.
3. Alignement en fin de glissement (`snap()`) : **ne pas changer la page sélectionnée
   tant qu'il n'y a pas eu de clic dessus** (l'alignement ne sélectionne rien).
4. Complément en cours de travail : la rangée doit rester **centrée sur
   l'écran** (et non dans la fenêtre à gauche du bouton trois points) — c'était
   déjà le cas depuis le correctif `centerOffset`, vérifié à 900 px.
5. Complément : **un balayage sur la page doit aussi faire défiler les
   icônes** — la rangée suit le pager, une page = un pas d'icône.

## 2026-12-26 — implémentation et vérifications

Faits vérifiés (code lu, commandes lancées sur desktop `clickable desktop`,
`DISPLAY=:1`, profil de test à 12 pages) :

- Le `PageIndicator` est remplacé par `Row` + `Repeater` (rangée dessinée deux
  fois en débordement) ; le delegate commun lit `realIndex = index % pageCount`.
- Trois défauts ont été trouvés **par traces QML temporaires** (retirées depuis)
  et corrigés :
  - au démarrage, le pager garé sur le clone (index 0 = dernière page) faisait
    défiler la rangée sur la dernière page → la fonction est aveugle tant que
    le pager n'est pas posé (`pagerSettled`) ;
  - le test de visibilité de la copie clônée était à l'envers (`+ period` au
    lieu de `− period`) → la rangée voyageait pour rien ;
  - un glissement vers le haut (panneau de réglages) déclenchait aussi un
    « tap » et changeait de page → geste reconnu marqué (`gestureHandled`).
- Premier modèle de position (accumulation de pas) abandonné : un balayage de
  page qui n'aboutit pas laissait la rangée décalée (mesuré +16 px). Le modèle
  retenu calcule `carouselX = wrapped(userX − (pageProgress − 1) × pitch)` ;
  après le même balayage avorté, mesure −3 px (bruit de mesure de la capture).
- Vérifications desktop (captures, fenêtre remontée avant chaque capture :
  obscurcie, l'application ne repeint pas et la capture est périmée) :
  - départ aligné bord gauche, icône courante orange à 11 px, pas d'animation
    parasite ;
  - huit défilements de la rangée : zone de page strictement identique
    (0 pixel de différence) → **le défilement ne change pas la page** ;
  - toucher d'une icône non courante : la page change ; avec le couplage, la
    rangée coule et l'icône touchée prend la place de l'ancienne icône courante ;
  - balayage sur la page : suivi continu (valeurs intermédiaires relevées),
    une page = un pas, icône courante immobile ;
  - fenêtre à 900 px : rangée de 12 icônes centrée sur l'écran (premier centre
    mesuré 229 pour 230 attendus), swipe = changement de page, toucher hors
    rangée sans effet ;
  - continuité visuelle contrôlée sur captures (pas de trou, ordre correct).
- Non vérifié : accessibilité/clavier (écrit dans le code), et **tout sur
  appareil (N10)**.

## Incident pendant le travail (signalé ici sans fard)

- Le petit script python qui retirait les traces temporaires a supprimé trop de
  lignes (il remontait jusqu'au `console.log(` précédent, très loin dans le
  fichier) : ~450 lignes de `qml/Main.qml` ont disparu (chargement des pages,
  `PageStack`, en-tête, pager). Réparation : reconstruction depuis
  `git show HEAD:qml/Main.qml` + réinjection des blocs modifiés, contrôlée par
  `git diff` (le diff final ne touche que la zone de la barre basse, 1653‑2010),
  `qmllint` et redémarrage desktop. Rien n'a été perdu d'autre ; aucun commit
  n'avait été fait pendant l'incident.
- Leçon consignée : `qmllint` n'alerte pas sur un gestionnaire de signal déclaré
  deux fois ; seul le lancement desktop l'a fait remonter
  (« Property value set multiple times »).

## 2026-12-26 — deuxième tour : le toucher doit laisser la rangée en place

Retour du mainteneur sur la première version couplée : « un clic sur l'icône ne
devrait pas entraîner un déplacement de toutes les icônes ; seuls le swipe, ou la
navigation clavier en usage desktop, déplacent les icônes ».

- Le modèle `carouselX = wrapped(userX − (pageProgress − 1) × pitch)` a donc été
  abandonné (il liait la rangée à la position du pager, donc tout choix de page
  faisait couler la rangée d'un pas). Modèle retenu : `carouselX` est un état que
  **seul un doigt modifie**, le pager n'étant écouté que pendant son
  déplacement sous le doigt (`dragStarted` → `movementEnded`), avec compensation
  exacte d'un balayage avorté. Le toucher d'icône est marqué `selectionFromTap`
  pour que `keepCurrentVisible` ne se déclenche pas.
- Trois défauts trouvés **uniquement à l'exécution**, aucun par `qmllint` :
  - dans un `Connections` écrit `function onDragStarted() { … }`, les propriétés
    de l'objet englobant ne sont pas dans la portée :
    `ReferenceError: pagerSettled is not defined` dans le journal seulement, et
    le suivi du pager ne se déclenchait jamais. Corrigé en nommant tout par
    l'id (`iconsViewport.…`) — renseigné dans `docs/ARCHITECTURE.md` §6 ;
  - `keepCurrentVisible` visait le bord de la fenêtre, qui n'est pas un multiple
    du pas : la rangée se garaît de travers (mesuré −5 px). Il ne vise plus que
    des positions alignées sur un pas d'icône ;
  - le toucher d'une icône coupée par le bord faisait voyager la rangée de
    40 px pour la dégager : contraire à la règle, supprimé.
- **Méfiance sur la méthode de mesure** (consignée dans `docs/UI_VALIDATION.md`
  §9) : une grande partie de cette session a mesuré des régressions qui
  n'existaient pas. Le gestionnaire de fenêtres avait **réduit** la fenêtre de
  l'application (`map_state=2`) : les entrées XTEST n'arrivaient plus à
  l'application et les captures étaient figées. `toolKit/x11/xraise.py`
  (`raise_all()`) remonte la fenêtre ; `toolKit/x11/xact.py` (`XSendEvent`) sert de repli
  quand XTEST n'est plus livré. La preuve des gestes a finalement été faite dans
  le **journal** (traces temporaires sur `carouselX` et `currentReal`), les
  captures ne servant plus qu'à l'apparence.
- Vérifications desktop finales (12 pages, fenêtre 457 px, traces puis
  captures) :
  - démarrage : rangée alignée bord gauche (centres 11, 51, … 410) ;
  - glissement de 240 px sur la barre : `carouselX` = −240, calé sur un pas,
    page inchangée, glyphes différents sur capture (défilement continu) ;
  - toucher une icône **coupée par le bord droit** : page changée, `carouselX`
    inchangé ; toucher une icône **entièrement visible** : idem ;
  - balayage de page : `carouselX` −240 → −280 (un pas exactement), page
    suivante ; balayage inverse : −280 → −240, page précédente ;
  - fenêtre à 900 px : rangée centrée à l'écran (premier centre mesuré 229 pour
    230 attendus), swipe = changement de page ;
  - journal propre : aucune `ReferenceError`, `TypeError`, « Property value set
    multiple times » ; `qmllint` OK ; traces temporaires retirées.
- Non vérifié : accessibilité/clavier (écrit dans le code) et **tout sur
  appareil (N10)**.

## Reste à valider

- N10 : les mêmes cas, le geste réel étant le critère (desktop ≠ matériel).
- Checklist `docs/UI_VALIDATION.md` à renseigner avant de considérer la tâche
  livrée.
- Le profil desktop de test est laissé à 12 pages (pages ajoutées avec
  `toolKit/profile/set-pages.py`) : à ramener à 5 pages sur demande.

## Suites données le 26 décembre 2026 (hors carrousel, même barre)

- L'icône surlignée de la barre est devenue un **instrument de mesure** : elle est
  orange (`#E95420`) pour la page courante, grise sinon. La passe de vérification
  de ce jour lit donc la navigation dans les pixels de la bande `y ≈ 742-748`,
  sans remettre de traces dans le code (règle et pièges : `docs/UI_VALIDATION.md`
  §9).
- Trois défauts touchant la même « position » de page ont été corrigés et sont
  documentés dans `docs/KNOWN_ISSUES.md` : engrenage de configuration décalé après
  une suppression (item 13, ancrage par `uid`), chevrons de réordonnancement
  inertes puis semi-appliqués (item 14, `ListModel.move` muet appelé en chaîne,
  puis relecture forcée par `pageModelRevision`), pages lisant leur configuration
  par numéro (item 15, `pageDataFor(pageUid, pageIndex)`).
- Le profil desktop de test est **ramené à 5 pages** (Home, Calendar, Music,
  Clock, Picture), l'avertissement « laissé à 12 pages » ci-dessus est caduc.
- Rien de ce qui précède n'est vérifié sur **N10** : le téléphone tourne encore la
  construction instrumentée d'il y a deux jours.
