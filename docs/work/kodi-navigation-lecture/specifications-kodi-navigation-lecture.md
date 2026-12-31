# Spécifications — navigation et contenu lu de la page Kodi

**Fonctionnalité** : `kodi-navigation-lecture` · **Portée** : la vue « contrôles »
de la page Kodi (`qml/pages/Kodi.qml`), et elle seule · **Statut** : documentation
ouverte, une question en attente du mainteneur (Q1 ci-dessous).

Demande du mainteneur, reçue le 30 décembre 2026, recopiée telle quelle :

> remplacer les boutons back par < et Home par > pour mettre une vrai navigation
> < gauche > droit
> Ajouter les boutons << fast revind >> fast forward
> Déplacer le bouton Home à gauche de <, remplacer Home par l'icône Home
> Dans l'espace sous la barre de volume mettre un encadré avec une description du
> contenue lu si disponible, sinon aucune information disponible sur ce contenu.

Ce fichier dit **ce que la page fait pour l'utilisateur**. Les choix techniques
sont dans `design-kodi-navigation-lecture.md`.

## 1. Le besoin

La page Kodi est une télécommande. Deux choses y manquent aujourd'hui :

- **Aller à gauche et à droite.** Les touches proposées sont Haut, Bas, OK, Back,
  Home. Dans Kodi, beaucoup d'écrans (onglets d'un menu, listes horizontales,
  champs d'un formulaire, barre OSD) ne se parcourent **que** de côté : sans
  flèche gauche/droite, l'utilisateur est bloqué sur place et ne peut que sortir
  de l'écran avec Back.
- **Rattraper ou avancer dans la lecture.** Les touches de lecture sont
  précédent / lecture-pause / stop / suivant : elles changent de **piste**, elles
  ne déplacent pas dans la piste en cours. Une publicité, un générique, un passage
  à revoir : l'utilisateur doit reprendre la télécommande du téléviseur ou l'app
  Kodi.

Et le lanceur affiche le **titre** de ce qui est lu, rien d'autre. Devant un film
ou un épisode lancé depuis Kodi, l'utilisateur qui a oublié ce qu'il regardait
n'a pas de quoi retrouver le fil.

## 2. Ce que la page montre et commande

### 2.1 Les touches de navigation

Le pavé devient une navigation à quatre directions. Home et Back ne sont plus
dessus : le mainteneur a répondu le 30 décembre, « dans ce cas, créer une ligne
avec le bouton Home (logo) et Back ». La page présente donc **trois rangées de
touches de même forme** (le composant `kodi/RemoteKey.qml`) :

| Rangée | Touche | Ce qu'elle fait |
|---|---|---|
| pavé | `^` / `v` | monte / descend (inchangé) |
| pavé | `<` / `>` | va à gauche / à droite dans l'écran Kodi |
| pavé | `OK` | valide (inchangé) |
| ligne du bas | Accueil (icône) | retour à l'écran d'accueil de Kodi |
| ligne du bas | Back | sort de l'écran Kodi (sous-liste, menu, OSD) |

Trois règles :

- **Les touches agissent sur Kodi, jamais sur le lanceur.** Un geste horizontal
  sur ces touches ne tourne pas les pages du lanceur.
- **Une touche qui ne peut rien faire le dit.** Aucune de ces touches n'a de sens
  sans connexion ni sans lecteur : la page l'indique dans sa ligne d'état au lieu
  de faire semblant d'avoir agi.
- **Nom lisible pour l'accessibilité et le clavier.** Les quatre symboles sont de
  simples caractères ; chacune de ces touches porte en plus un nom de mot
  (« Gauche », « Droite », « Accueil », « Retour arrière ») pour la lecture
  d'écran, et le clavier physique agit sur elle comme avant.

### 2.2 Le saut dans la lecture (`<<` et `>>`)

L'ordre de la ligne de lecture est celui qu'a écrit le mainteneur le 30 décembre :
« |< |<< carré (stop) triangle (lecture) >>| >| ». Six touches :

| Position | Touche | Effet attendu sur Kodi |
|---|---|---|
| 1 | |< | piste précédente |
| 2 | |<< | recule d'un saut dans ce qui est lu |
| 3 | carré | stop |
| 4 | triangle | lecture / pause |
| 5 | >>| | avance d'un saut dans ce qui est lu |
| 6 | >| | piste suivante |

- **Un saut, pas une position** : l'utilisateur ne dit pas « à 12 min 30 », il dit
  « reviens en arrière ». C'est Kodi qui choisit la taille du saut, comme avec sa
  propre télécommande.
- **Ce qui ne peut pas être sauté le dit.** Un flux en direct, une webradio :
  Kodi refuse, et la page rapporte ce refus au lieu d'afficher un faux
  « c'est fait ».
- Les touches précédent / suivant gardent leur sens : elles changent de piste.

### 2.3 L'encadré « ce qui est lu »

Sous la barre de volume, un encadré, **toujours présent quand les contrôles sont
affichés** :

| Cas | Contenu de l'encadré |
|---|---|
| un film ou un épisode est lu, avec résumé affiché par Kodi | le titre, puis ce résumé |
| de la musique est lue | le titre, puis les informations que Kodi connaît (interprète, album, année, genre — celles qui sont là) |
| un direct (chaîne de télévision ou de radio) est lu | le nom du programme, puis celui de la chaîne, puis le résumé que Kodi connaît |
| ce qui est lu ne porte aucune information, ou une seule ligne de titre | « Aucune information disponible sur ce contenu. » |
| rien n'est lu | l'encadré dit que rien n'est lu (même ligne d'état que la page) |

Trois règles :

- **Aucune invention** : l'encadré ne montre que ce que Kodi a répondu. Il n'y a
  ni recherche sur le net, ni reprise d'un fichier local, ni texte du lanceur.
- **Il se rafraîchit quand la page se rafraîchit** : au branchement sur une
  instance, et quand l'utilisateur appuie sur « Recharger ». La page ne sonde pas
  Kodi en continu (choix existant, `docs/ARCHITECTURE.md`).
- **Un texte long ne casse pas l'écran** : l'encadré prend la largeur disponible,
  s'agrandit sur plusieurs lignes dans le volume qui défile, et ne repousse pas
  les touches hors de l'écran.

### 2.4 Le direct (télévision, IPTV)

Ajout du 31 décembre, demandé par le mainteneur : « il n'y a pas de serveur
tvheadend ou iptv sur cette instance mais les autres en ont donc prévoir le
support ». Ce qui est tenu ici :

- l'encadré demande à Kodi le **nom de la chaîne** (`channel`, nom que le serveur
  publie lui-même dans l'enum `List.Fields.All`) et le pose sur la ligne de détail,
  là où un film montre son année et ses genres ; le résumé vient du même champ que
  pour un film (`plot`), et rien d'autre n'est demandé pour le direct ;
- un saut impossible sur un direct (pas de timeshift) ne fait pas semblant : la ligne
  d'état dit que Kodi a refusé ce saut ;
- **ce que cette instance ne permet pas de voir** : aucun serveur TV n'est joignable
  ici, ni TvHeadend ni extension IPTV. La forme exacte d'une réponse de direct (qui
  remplit `channel`, qui remplit `plot`) et le refus sur un programme réel restent à
  observer sur un Kodi avec backend TV (`tasks` K9.10, design §11.4). Le nom du champ
  est le seul point assuré, et il est assuré par le serveur, pas par une supposition.

## 3. Ce qui ne change pas

- La liste des instances, leur édition dans les réglages, le guide TV, le volume,
  la muet : inchangés.
- Aucune connexion n'est faite avant que l'utilisateur choisisse une instance.
- Le fond de la page reste celui du lanceur (pas d'opacité ajoutée).

## 4. Questions

- **Q1 — que devient « Retour arrière » (Back) ?** **Répondu le 30 décembre par le
  mainteneur : « dans ce cas, créer une ligne avec le bouton Home (logo) et Back ».**
  Home et Back quittent donc le pavé, qui garde les quatre directions et `OK`. C'est
  une quatrième issue, meilleure que (A) : les deux touches qui font sortir d'un
  écran sont ensemble, sous le pavé, et le pavé retrouve sa forme de croix.
- **Q2 — où vont `<<` et `>>` ?** **Répondu le 30 décembre : dans la ligne de
  lecture, à l'ordre écrit en §2.2.** Le saut encadre donc stop et lecture-pause, et
  les deux changements de piste restent aux extrémités.

## 5. Critères d'acceptation

1. Le pavé montre `^`, `<`, `OK`, `>`, `v`, la ligne du bas montre l'icône
   d'accueil et Back, et la page commande bien gauche / droite / accueil / retour
   dans Kodi. **Vu sur le serveur réel le 31 décembre** : les quatre commandes
   partent et Kodi y répond — accueil qui change de fenêtre, flèches qui déplacent la
   ligne du launcher à l'accueil. Ce que Kodi fait de `<` et `>` dépend de sa vue :
   dans une liste verticale, il n'écoute que `^` et `v` (`KNOWN_ISSUES.md` §2.46).
2. Une longue-pression n'est nécessaire nulle part : chaque touche agit au tap.
3. `<<` et `>>` déplacent la lecture d'un film ou d'un épisode en cours ; sur un
   direct, un message l'explique. **Vu sur le serveur réel** : ±30 s mesurés à la
   position du lecteur, et le refus (code `-32100`) affiché tel que voulu. Le refus
   **sur un direct** reste à voir, aucun serveur TV n'étant joignable (§2.4).
4. L'encadré du bas affiche le résumé quand Kodi le donne, et la phrase
   « Aucune information disponible sur ce contenu. » quand il ne le donne pas.
5. Un résumé de plusieurs phrases reste lisible et ne masque aucune touche.
6. Les textes visibles passent par la traduction ; les symboles `<`, `>`, `<<`,
   `>>` ne sont pas traduits, mais leurs noms accessibles le sont.
7. Aucun comportement nouveau sur l'accueil ni sur les autres pages.
