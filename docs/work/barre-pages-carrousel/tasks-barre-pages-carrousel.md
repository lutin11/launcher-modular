# Tâches — Carrousel circulaire de la barre de pages

Le projet n'a pas d'infrastructure de tests automatisés (la CI ne fait que
compiler, cf. AGENTS.md). Aucun test automatique n'est introduit sans accord
du mainteneur ; le protocole manuel ci-dessous tient lieu de vérification,
desktop puis appareil. Le détail des vérifications faites est dans
`avancement-barre-pages-carrousel.md`.

## Implémentation

- [x] Poser la rangée dans un `Row` + `Repeater` porté par `iconsViewport`
      (géométrie commune : largeur d'icône, espacement, pas, période), le
      delegate ne dépend d'aucun id de rangée.
- [x] Dessiner la rangée deux fois en débordement ; la copie hors focus clavier
      et ignorée de l'accessibilité.
- [x] Calculer la translation en valeur calculée (`userX`, `pageProgress`,
      `wrapped()`) et la garder dans `(-période, 0]` ; conserver
      `centerOffset − scrollX` quand la rangée tient.
- [x] Dans le `MouseArea` de la barre : en débordement, alimenter le défilement
      avec le delta horizontal au lieu de changer de page ; mesurer le toucher
      d'icône au `onReleased` (`realIndexAt`), neutre pour les autres gestes
      (`gestureHandled`) et pour un grab perdu (`onCanceled`).
- [x] Alignement sur un pas d'icône à la fin du glissement (`snap()`), animé
      (150 ms), animation désactivée pendant le défilement du doigt et du pager.
- [x] Coupler la rangée au pager : un balayage de page **sous le doigt** tourne
      la rangée d'un pas par page, l'icône courante garde sa place, un balayage
      avorté revient à son point de départ.
- [x] Faire qu'**aucun choix de page ne déplace la rangée** : le toucher d'icône
      le signale (`selectionFromTap`) et la restauration de visibilité s'efface ;
      la navigation clavier, elle, peut amener l'icône courante dans le champ.
- [x] Ne caler `keepCurrentVisible` que sur des positions alignées sur un pas
      d'icône (le bord de la fenêtre n'est pas un multiple du pas).
- [x] Garder la rangée centrée sur l'écran tant qu'elle tient (`centerOffset`
      calculé sur la largeur de la barre).
- [x] Vérifier glissement haut (panneau), toucher d'icône, bouton trois points,
      y compris glissement commencé sur une icône.

## Vérification manuelle (protocole)

- [x] Desktop, rangée tenant (5 pages, puis fenêtre à 900 px avec 12 pages) :
      centrage sur l'écran, swipe = page, haut = panneau, toucher hors rangée
      sans effet.
- [x] Desktop, 12 pages (débordement) : swipe = défilement circulaire, dans les
      deux sens, sans trou ni saut ; alignement sur une icône à la fin.
- [x] Défiler la rangée ne change pas la page (pixels de la zone de page
      identiques sur huit défilements).
- [x] Toucher une icône amenée par le carrousel va à la bonne page.
- [x] Toucher une icône (entière ou coupée par le bord) **ne déplace pas la
      rangée** : position `carouselX` inchangée dans le journal, centres des
      icônes identiques sur capture.
- [x] Balayage sur la page : la rangée suit d'un pas par page, dans les deux
      sens (journal : `carouselX` −240 → −280 puis retour, `currentReal`
      cohérent).
- [x] Démarrage : rangée alignée bord gauche, aucune animation parasite
      (transitoire du clone ignoré grâce à `pagerSettled`).
- [ ] Tab/Entrée : chaque page atteignable une seule fois au clavier (écrit dans
      le code, non vérifié à la main).
- [ ] N10 : mêmes cas (l'application réelle est le critère).
- [x] Renseigner la checklist `docs/UI_VALIDATION.md` (renseignée dans le
      rapport livré à l'utilisateur ; les lignes appareil restent en attente).

## Documentation

- [x] Texte du parcours guidé (`qml/components/Tutorial.qml`, étape « Moving
      between pages ») : les deux gestes, défilement circulaire en débordement
      (`i18n.tr`, aucune chaîne `.po` touchée à la main).
- [x] `docs/ARCHITECTURE.md` §6 : carrousel, période, couplage avec le pager.
- [x] Index `docs/README.md` : rien d'ajouté, le motif
      `docs/work/<fonctionnalité>/` couvre déjà le dossier.
