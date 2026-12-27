# Spécifications — Carrousel circulaire de la barre de pages

Fonctionnalité : rendre accessibles les icônes de pages qui dépassent de la
barre du bas, par un glissement horizontal circulaire, et faire tourner ces
icônes avec les pages.

## Contexte utilisateur

La barre du bas montre une icône par page du lanceur. Quand le nombre de
pages est grand, la ligne d'icônes est plus large que l'écran : les pages du
bout ne sont pas visibles et il est difficile d'atteindre une icône éloignée
(le glissement actuel sur la barre change de page, il ne fait pas défiler les
icônes elles-mêmes).

## Comportement attendu

1. **Tant que toutes les icônes tiennent** dans la barre, rien ne change :
   les icônes sont centrées sur l'écran, un glissement gauche/droite sur la
   barre passe à la page suivante/précédente.
2. **Quand les icônes ne tiennent plus**, un glissement horizontal sur la
   barre fait défiler la ligne d'icônes (et non plus la page courante) :
   l'utilisateur amène l'icône coupée sous son doigt, puis la touche pour
   aller à la page.
3. Le défilement est **circulaire** : après la dernière icône apparaissent
   la première, puis la deuxième, etc. ; avant la première apparaît la
   dernière. On peut « tourner » indéfiniment dans les deux sens, sans jamais
   voir de vide dans la rangée.
4. Quand le défilement s'arrête, la ligne se place **alignée sur une
   icône** (pas d'icône à cheval entre deux positions).
5. **Défiler les icônes ne change jamais la page affichée** : la page ne
   change que lorsque l'utilisateur touche une icône (ou glisse sur la page
   elle-même).
6. **Un glissement sur une page entraîne la rangée d'icônes** : les icônes
   suivent le doigt, une page = un pas d'icône, dans le même sens ; l'icône de
   la page courante garde ainsi sa place pendant que la rangée tourne. Un
   glissement de page qui n'aboutit pas (retour en place) ne laisse pas la
   rangée de travers.
7. **Toucher une icône ne déplace aucune icône** : la rangée reste exactement où
   elle est, même si l'icône touchée était coupée par le bord ; elle devient
   simplement la page courante (icône orange). Seuls les gestes (barre, page)
   et la navigation clavier déplacent la rangée.
8. La page courante reste signalée par son icône orange. Si l'icône courante
   sort du champ (changement de largeur de fenêtre, de nombre de pages,
   sélection au clavier), la ligne l'amène **juste assez** pour qu'elle soit
   visible, sans jamais être recentrée sur elle.
9. Les gestes voisins inchangés : glisser vers le haut depuis la barre ouvre le
   panneau de réglages ; le bouton trois points ouvre la gestion des pages ; le
   clavier (Tab, Entrée) atteint chaque page une seule fois.
10. Le parcours guidé (tutoriel) décrit le nouveau comportement.

## Hors périmètre

- Pas de changement d'apparence des icônes ni de la barre.
- Pas de modification de la gestion des pages (ordre, ajout, retrait).
- Pas de défilement vertical ni d'inertie physique élaborée : un glissement
  simple, suivi d'un alignement animé court.
