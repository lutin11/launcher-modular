# Design — Carrousel circulaire de la barre de pages

Implémentation dans `qml/Main.qml`, bloc « DEBUT DE LA BARRE EN BAS »
(`bottomBarLayout`, `iconsViewport`, rangée `iconsRow`, `MouseArea` de la barre).
Le `PageIndicator` de QtQuick Controls 2 qui portait les icônes a été remplacé
par un `Row` + `Repeater` : le carrousel a besoin de dessiner la rangée deux
fois et de piloter lui-même sa translation.

## Géométrie partagée (`iconsViewport`)

- fenêtre = bord gauche de la barre jusqu'au bouton trois points, `clip: true` ;
- `iconWidth = gu(3)`, `iconGap = gu(2)`, `pitch = iconWidth + iconGap` ;
- `rowWidth = pageCount × pitch − iconGap` ; **période** `period = pageCount × pitch` ;
- `overflowing = pageCount > 1 && rowWidth > width` ;
- `centerOffset` (rangée qui tient) centre sur `bottomBarLayout.width`, donc sur
  l'écran, avec un `min()` qui garde le bord droit hors du bouton trois points.

## Position de la rangée : un décalage que seul le doigt déplace

`carouselX` est l'état du carrousel, maintenu dans `(-period, 0]` par
`wrapped()` : l'image est périodique, donc chaque position est équivalente à une
seule de cet intervalle, et la fenêtre ne tombe jamais hors des deux rangées
dessinées. Trois voies seulement le modifient :

| Voie | Code | Effet |
|---|---|---|
| glissement horizontal sur la barre | `shiftBy(dx)` | défile sous le doigt |
| fin d'un défilement ou du geste du pager | `snap()` | cale sur un multiple de `pitch` |
| balayage d'une page **sous le doigt** | `onDragStarted` / `onPageProgressChanged` | tourne d'un pas par page |

Le suivi du pager est mesuré depuis le début du geste :

```
pageProgress = view.contentX / view.width          // 1 = première page réelle
carouselX    = wrapped(gestureBaseX − (pageProgress − gestureBaseProgress) × pitch)
```

- il commence à `Flickable.dragStarted` et s'arrête à `movementEnded` (qui appelle
  `snap()`) : il couvre donc aussi la glisse inertielle après le relâchement ;
- un balayage qui n'aboutit pas revient de lui-même à son point de départ (les
  deltas se compensent) ;
- le saut invisible clone → page réelle, distant de `pageCount` pages, vaut une
  période entière : `wrapped()` en fait aucun mouvement ;
- **choisir une page ne déplace rien** : un toucher d'icône, une touche ou le
  clavier changent `currentIndex` sans que le pager soit traîné, donc sans
  jamais toucher `carouselX`. C'est la règle demandée par le mainteneur ; elle
  a fait abandonner un premier modèle où `carouselX` était calculé depuis
  `pageProgress` (le clic faisait alors couler la rangée d'un pas).

L'animation de translation (`Behavior`, 150 ms) est désactivée pendant le
défilement du doigt (`dragging`) et pendant que le pager est en mouvement
(`view.moving`), pour que la rangée suive sans retard.

**Piège QML rencontré** : dans un `Connections` écrit à la syntaxe moderne
`function onDragStarted() { … }`, la portée est celle de la racine du composant,
pas celle de l'objet où le bloc est écrit — les propriétés de `iconsViewport`
n'y sont pas visibles et l'on obtient `ReferenceError: pagerSettled is not
defined`, seulement visible dans le journal d'exécution (`qmllint` ne dit rien).
Tout y est donc nommé par l'id : `iconsViewport.pagerSettled`,
`iconsViewport.snap()`.

## Rangée dessinée deux fois

`Repeater { model: pageCount × (overflowing ? 2 : 1) }`, delegate unique (un
`Rectangle` + `Icon` + `ColorOverlay`) qui lit sa page par
`realIndex = index % pageCount`. La copie n'est **pas** atteignable au clavier
(`activeFocusOnTab: index < pageCount`) ni à l'accessibilité
(`Accessible.ignored` au-delà de `pageCount`) : une page doit se trouver une
fois.

## Gestes (`MouseArea` plein cadre de `bottomBarLayout`)

- glissement vers le haut → panneau de réglages (inchangé) ;
- si `overflowing` : le delta horizontal alimente `shiftBy(dx)` (donc `userX`)
  et **ne change jamais la page** ; à `onReleased` (et `onCanceled`), `snap()`
  cale la rangée sur l'icône la plus proche ;
- sinon : glissement horizontal = changement de page circulaire par pas de
  `gu(4)` (comportement antérieur conservé) ;
- un touchdown qui n'a pas bougé (`≤ gu(1)` depuis le point d'enfoncement,
  et aucun autre geste reconnu grâce à `gestureHandled`) sélectionne la page de
  l'icône sous le doigt : `realIndexAt(pressMouseX)` convertit une coordonnée
  de barre en index de page réel, en tenant compte du décalage courant et des
  deux rangées — le pas entier appartient à l'icône, espacement compris, donc la
  cible fait `pitch` de large et non les seuls `gu(3)` du glyphe. C'est la barre
  qui mesure le toucher (les delegates n'interceptent plus la pression) ; un
  glissement ne déclenche donc jamais de changement de page.
- le toucher annonce la sélection par `selectionFromTap = true` autour de
  l'appel, le temps que `currentReal` réagisse : la rangée ne voyage alors pas
  d'un pixel, y compris pour l'icône à moitié coupée par le bord (règle du
  mainteneur : un clic ne doit pas déplacer les icônes).

## Ramener l'icône courante (`keepCurrentVisible`)

Déclenché sur le changement de page (via `currentReal`, écouté ici car le pager
est déclaré plus haut dans le fichier), sur la largeur de la fenêtre, de la
rangée et sur l'entrée/sortie en débordement — mais **pas** tant que le pager
n'est pas posé (`pagerSettled` : `pagesReady` et pas de reconstruction en
cours) : pendant la reconstruction, le `ListView` gare son index sur 0, le clone
de la dernière page, et obéir à ce transitoire ferait défiler la rangée sur la
dernière page à chaque démarrage. **Pas davantage quand la sélection vient d'un
toucher** (`selectionFromTap`).

- rangée qui tient : borne `scrollX` (comportement antérieur) ;
- rangée qui déborde : l'icône courante est dessinée deux fois, à une période
  d'écart ; si aucune copie n'est entièrement dans la fenêtre, la rangée va à la
  position **alignée sur un pas d'icône** la plus proche qui l'amène entièrement
  visible — le bord de la fenêtre n'est pas un multiple du pas, s'y arrêter
  laissait la rangée de travers (mesuré ±5 px) —, distance mesurée **modulo la
  période**. Jamais elle n'est recentrée sur la page courante.

## Contraintes vérifiées

- Qt 5.15 / Lomiri.Components 1.3 : rien de nouveau côté imports (`Translate`,
  `Behavior`, `Repeater`, `Connections` existent déjà dans l'application).
  Aucun `Loader`, aucun asynchrone dans la barre (règle §6.5 d'`ARCHITECTURE.md`).
- Coût mémoire : une rangée supplémentaire de `pageCount` `Rectangle`+`Icon`,
  négligeable (la rangée n'était déjà pas recyclée).
- `qmllint` ne détecte ni les gestionnaires de signal déclarés deux fois
  (« Property value set multiple times ») ni les références hors portée dans un
  `Connections` (`ReferenceError` au seul exécutoire) : seul le démarrage
  desktop les signale.

## Alternatives écartées

- **S2 — `Flickable` horizontal** avec contenu dupliqué et repositionnement
  aux bords : apporte l'inertie mais réintroduit les pièges de cycle de vie des
  delegates (le défaut de la musique vient de là) et plus de code.
- **S3 — bouton « plus » ouvrant la liste des pages cachées** : plus simple
  mais n'offre pas le geste demandé et ajoute une modale.
- **`carouselX` calculé depuis `pageProgress`** (deuxième jet) : le pager étant
  la source de la position, tout changement de page entraînait la rangée — y
  compris un simple toucher d'icône, ce que le mainteneur a refusé. Le modèle
  retenu n'écoute le pager que pendant son déplacement sous le doigt.
- **Accumuler des pas de carrousel sans référence de geste** (premier jet) :
  un balayage de page qui n'aboutissait pas laissait la rangée décalée de la
  fraction parcourue.
