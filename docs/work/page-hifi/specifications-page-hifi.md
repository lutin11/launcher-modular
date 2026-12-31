# Spécifications — page Télécommande Hi-Fi

**Fonctionnalité** : `page-hifi` · **Portée** : une nouvelle page de contrôle à
distance de deux systèmes de musique du commerce, plus leur configuration
· **Statut** : questions Q1–Q4 tranchées par le mainteneur le 30 décembre 2026
(réponses en §5) ; **la sonde d'écriture a été autorisée et exécutée le
30 décembre 2026**, ses résultats sont dans `design-page-hifi.md` §1.2 et §1.3.

Demande du mainteneur, reçue le 30 décembre 2026, recopiée telle quelle :

> penses tu qu'une page offrant UNDOK de contrôle à distance de matériel HIFI
> soit implémentable ?

Puis, interrogé sur le matériel :

> Le matériel que je possède est un système de musique Majority Quadriga et
> Technisat DIGITRADIO143CD

Ce fichier dit **ce que la page fait pour l'utilisateur**. Les choix techniques
sont dans `design-page-hifi.md`.

## 1. Le besoin

Deux systèmes de musique dans la maison, chacun avec sa télécommande physique.
Pour changer de station, monter le son, passer de la radio Internet au DAB+ ou
éteindre une radio partie avec les clés de la voiture, il faut retrouver la
bonne télécommande, dans le noir, et viser l'appareil.

Le téléphone ou la tablette Ubuntu Touch est déjà dans la main, déjà sur le
réseau Wi-Fi, et le lanceur est déjà sur l'écran d'accueil. Une page du lanceur
peut faire le geste à la place de la télécommande : **une seule interface pour
les deux appareils**, avec le nom que l'utilisateur leur donne (« Salon »,
« Cuisine »), pas une adresse IP.

Deux faits du matériel commandent toute la conception, et ils ont été mesurés
sur les deux appareils (preuve et façon de revérifier dans
`design-page-hifi.md` §1) :

- les deux appareils **parlent le même langage de contrôle** ;
- ils indiquent **eux-mêmes** ce qu'ils savent faire (nom des sources, nombre
  de crans de volume), et ils **n'affichent pas la même liste** : le TechniSat
  propose un lecteur CD, le Majority un lecteur média USB.

La page ne doit donc **jamais proposer une commande que l'appareil ne connaît
pas** : elle présente ce que l'appareil répond. C'est la règle structurante.

## 2. Ce que la page montre et commande

### 2.1 Ouvrir la page

Comme la page Kodi : la page s'ouvre sur la **liste des appareils configurés**,
sans aucune connexion. Une rangée par appareil, avec le nom choisi par
l'utilisateur, et dessous ce que l'appareil est en train de faire quand on l'a
vu pour la dernière fois. Tap sur une rangée : les commandes s'connectent à cet
appareil.

Cas particuliers :

- **aucun appareil configuré** : le message d'état vide partagé (« Add a
  Hi-Fi device ») et rien d'autre ;
- **un seul appareil configuré** : la liste s'affiche quand même. Y aller
  directement ferait disparaître le seul endroit où l'on voit quel appareil on
  est en train de piloter ;
- **un appareil mal configuré** (mauvaise adresse, mauvais code) : la rangée
  reste visible et dit ce qui ne va pas. Une configuration ne disparaît pas
  parce qu'elle ne répond pas.

### 2.2 Les commandes

| Commande | Comportement attendu |
|---|---|
| Marche / arrêt | Allume ou éteint l'appareil. Mesuré : l'appareil bascule en 2 à 3 secondes dans les deux sens. L'état est relu après la demande, la page affiche ce que l'appareil dit, pas ce qu'on lui a demandé. |
| Volume | Une barre continue de 0 au nombre de crans **de cet appareil** (33 sur les deux modèles actuels), plus deux touches − / + pour ajuster au pouce sans viser. Toujours calculée depuis la **valeur relue** : la télécommande physique reste utilisée, et une valeur ancienne écraserait son réglage. |
| Muet | Bascule, avec l'état visible. |
| Source | Une liste de choix **construite à partir de ce que l'appareil renvoie**, avec ses libellés tels qu'il les écrit. La page relit la source après l'avoir changée : il est mesuré qu'une source annoncée sélectionnable peut refuser de l'être (l'entrée *Line in* du TechniSat). Dans ce cas la page dit ce que l'appareil a fait, et n'affiche pas une source qu'il n'a pas prise. Aucun libellé inventé par la page. |
| Ce qui est lu | Le nom de la station et, quand l'appareil le fournit, le morceau en cours (deux lignes, « aucune information disponible » sinon). |
| Rafraîchir | Relit l'état de l'appareil à la demande. |

Le réglage du minuteur d'arrêt (`sleep`) et l'égaliseur sont **hors de ce lot**
: possibles sur le papier, mais ils ajoutent un écran et n'étaient pas demandés.
Ils sont notés dans `tasks-page-hifi.md` en suite naturelle.

### 2.3 Ce que la page ne fait pas

- **Elle ne pilote pas le son du téléphone** : le volume réglé est celui de la
  radio, jamais celui de l'appareil qui tient en main.
- **Elle n'invente pas de station** : ni liste de favoris maison, ni recherche
  de stations. Elle **reprend en revanche les mémorisations de la source courante**,
  depuis le 31 décembre : la phrase qui figurait ici (« toutes les voies sont
  refusées par le firmware ») était **fausse**, elle reposait sur six tentatives
  menées sans armer la navigation, étape que la page web du fabricant écrit avant de
  lister (`design-page-hifi.md` §1.3 et §1.3bis). Ce que la page montre est donc
  **la liste de l'appareil, sous les noms de l'utilisateur**, et jamais une liste
  maison ni une grille numérotée inventée ici : deux mémorisations du Majorité
  portaient le même nom dans des ensembles DAB distincts, si bien qu'une numérotation
  faite par la page aurait pu désigner deux stations différentes. La touche
  n'apparaît que quand l'appareil dit que sa source a des mémorisations
  (`nav.caps & 0x2`, relu à chaque changement de source), et la page **ne réécrit
  jamais** une mémorisation.
- **Elle n'a pas de widget d'accueil dans ce lot** (réponse du mainteneur à Q1 :
  « page seule »). Tout ce qui est nécessaire pour piloter une radio se trouve
  donc dans la page, y compris voir la station en cours.
- **Elle ne découvre pas les appareils toute seule** : les deux modèles testés
  ne répondent pas à la sollicitation de découverte du réseau (mesuré).
  L'utilisateur donne l'adresse, comme pour Kodi.
- **Elle ne remplace pas l'appairage Bluetooth** : basculer sur la source
  Bluetooth est une commande de la liste des sources ; envoyer de la musique
  depuis le téléphone vers la radio reste du ressort de Android/Ubuntu Touch.

### 2.4 Pendant que la page reste à l'écran

Réponse du mainteneur à Q4 : la page **se met à jour toute seule tant qu'elle
est à l'écran**. Concrètement, du point de vue de quelqu'un qui la regarde :

- la station, le morceau, le volume et la source affichés restent à jour sans
  qu'on touche à rien : quelqu'un qui change la station avec la télécommande
  physique, ou le réveil de la radio, se voit dans la page en quelques secondes ;
- **la page qui tourne ne questionne plus personne** : posée sur le côté, elle
  ne consomme plus les appareils et ne les réveille pas ;
- un appareil qui ne répond plus **cesse d'être interrogé** au bout de quelques
  tentatives, au lieu d'essayer indéfiniment : la ligne d'état garde la trace de
  la dernière connaissance, avec son heure ;
- deux appareils ne se gênent pas : seul celui dont la vue est affichée est
  interrogé (le mainteneur a répondu à Q3 : **au moins deux** appareils à
  demeurer, donc ce cas n'est pas une hypothèse d'école) ;
- le bouton Rafraîchir garde son sens : il dit « tout de suite », pas « quand
  ce sera possible ».

## 3. Les états, parce que le matériel réel est capricieux

Une radio éteinte ne refuse pas poliment une commande : elle ne répond pas.
Chaque état doit être visible, sinon l'interface a l'air gelée.

| Situation | Ce que voit l'utilisateur |
|---|---|
| Demande en cours | La page reste maniable ; la ligne d'état dit « Réglage du volume… » et la touche en attente n'accumule pas les clics. |
| Radio éteinte ou hors réseau | « Appareil injoignable » + la dernière connaissance de son état, avec l'heure de cette dernière connaissance. La touche Marche reste proposée (elle peut le rallumer) ; les autres commandes qui n'ont pas de sens sont grisées. |
| Code refusé | « Code refusé par l'appareil » et un accès direct à la configuration, sans boucler sur la demande. |
| Appareil qui ne connaît pas une commande | La commande n'apparaît pas, plutôt qu'une erreur après le tap. |
| Deux appareils qui répondent en même temps | Chaque vue d'appareil n'agit que sur son appareil : aucune commande ne part vers le mauvais salon. |

## 4. Configuration d'un appareil

Dans la page de réglages de la page, une liste d'appareils avec, pour chacun :

- un **nom** saisi par l'utilisateur (obligatoire, c'est ce que la page affiche) ;
- une **adresse** (IP ou nom réseau), l'appareil n'étant pas découvert
  automatiquement ;
- un **code d'accès** : c'est un secret, il est stocké chiffré comme les autres
  mots de passe du lanceur, et la page de réglages le dit. Un code par défaut
  existe côté matériel ; la page ne le pré-remplit pas et laisse l'utilisateur
  le saisir une fois.

Un bouton **Tester** vérifie l'adresse et le code avant d'enregistrer et
distingue « adresse injoignable » de « code refusé » : ce sont deux pannes
différentes, avec deux remèdes différents.

## 5. Questions tranchées par le mainteneur (30 décembre 2026)

| Question | Réponse | Ce qu'elle devient |
|---|---|---|
| Q1 — widget d'accueil « radio du salon » ? | **« page seule »** | aucun widget dans ce lot ; la station en cours doit donc être visible dans la page elle-même |
| Q2 — préréglages, ou hors lot ? | **« essayer »** | **résolu le 31 décembre : dans le lot.** L'expérience de déblocage a réussi (`nav.state=1`, design §1.3bis) ; la page affiche les mémorisations de la source et en permet le choix. Ce qui restait en suspens par manque de mesure (l'armement sur le second poste, le `SET` de sélection sur un poste réel) est T33 et T34 |
| Q3 — combien d'appareils ? | **« au moins 2 »** | la liste n'est pas un ornement : la vue d'un appareil n'interroge et ne commande que son appareil, et la page reste lisible avec trois ou quatre entrées |
| Q4 — rafraîchissement spontané ? | **« pendant que la page est à l'écran »** | §2.4 de ce fichier. C'est une **divergence assumée avec la page Kodi**, qui ne sonde rien et n'agit que sur le tap de l'utilisateur ; la raison et le mécanisme sont au design §4.1 |

Reste en attente : l'autorisation d'exécuter la sonde d'écriture (tâche T3), qui
éteint et rallume chaque radio et change de source avant de la remettre. Le
mainteneur a répondu à ce point « à mon feu vert ».

## 6. Retours du mainteneur (31 décembre au soir)

Six retours après usage sur le téléphone. Cinq sont de la page, le sixième attend
une mesure.

| # | La demande | Ce qui est fait |
|---|---|---|
| 1 | « sous Hifi on a toujours l'indication Connecting… », la faire passer à **Connecté / Déconnecté** | la ligne d'état est l'état de la liaison : « Connected » à chaque lecture qui a réussi, « Disconnected » quand l'appareil ne répond plus. Le mot « Connecting… » ne reste que le temps du premier `GET /device`, avant toute réponse |
| 2 | retirer la ligne **Switch On** et **Mute**, « fonctionnalité présente dans le clavier » | la ligne est ôtée. Les deux commandes restent, portées par les deux touches du bas du pavé ; ce sont les mêmes fonctions, pas un second chemin d'écriture |
| 3 | barre de volume : **reprendre la présentation de la page Kodi** | pastille d'icône à gauche (le muet, avec son contour d'alerte quand le son est coupé), barre à curseur, nombre à droite — la géométrie et le code de `qml/pages/Kodi.qml`, y compris le verrouillage du balayage de page pendant la glissade. Les touches « − » et « + » avaient disparu le matin ; **redemandées le soir de chaque côté du curseur** (§6.3) |
| 4 | retirer la touche **Memories** et **toujours afficher le clavier**, grisé là où les mémoires ne peuvent pas servir ; « dans le doute laisser actif » | le pavé est en permanence sous la ligne Sources. Ce qui reste interruptible, c'est l'**armement** de `nav.state` (une écriture que l'utilisateur ne demande pas) : il court pendant la fenêtre du rafraîchissement, pas plus. Une position que l'appareil ne nomme pas est éteinte — et une source sans mémorisation ne nomme rien, donc ses dix touches sont éteintes, avec la phrase qui le dit. Aucun nom de source n'est écrit dans le fichier : c'est la réponse de l'appareil qui grise. **Contour, nom mémorisé dans la touche et zone de contact entière** ajoutés le 31 au soir (§6.3) |
| 5 | l'icône **Marche/arrêt verte** pour passer de OFF à ON, **rouge** dans l'autre sens | couleur de l'icône prise dans le thème réellement servi : `Theme.palette.normal.positive` quand l'appareil est éteint (l'appui va l'allumer), `Theme.palette.normal.negative` quand il est en marche. Le 31 au soir s'y ajoute le mot de l'action : **« On » quand l'appareil est éteint, « Off » quand il est en marche**, « Power » tant que son état n'a jamais été lu (§6.3) |
| 6 | sur les sources où l'on parcourt une playlist (CD, USB…), la **barre de lecture de Kodi** (`\|< \|<< carré > >>\| >\|`), placée sous la ligne Sources | **mesuré, matière réfutée en partie — voir §6.1** ; le libellé faux « Nothing is playing » est corrigé, voir §6.2. Après réponse du mainteneur (« 1 barre réduite ») : **deux touches seulement**, `■` (arrêt, valeur 2) et `▶` (lecture, valeur 1), sous la ligne Sources, sans flèches (§6.3) |

### 6.1 Ce que la mesure du 31 décembre au soir a rendu (point 6)

Le téléphone a été branché, le code de la page lu dans son fichier de configuration
(chiffré, jamais affiché), et un CD chargé sur le Majority. Détail des mesures :
`design-page-hifi.md` §1.3ter. Ce que cela change pour la demande :

* **le transport existe**, mais ce n'est pas une famille de nœuds : **un seul nœud
  scalaire**, `netRemote.play.control`, que l'on écrit, et `play.status` qui rend l'état
  (2 pendant la lecture, 3 après la valeur 2). Les `control.play`, `control.next` que la
  première version de la sonde cherchait n'existent sur aucun des deux postes ;
* **les touches de piste n'existent pas sur ce poste** : les valeurs qui leur
  correspondraient sont **refusées (`FS_FAIL`) pendant que le CD lisait la piste 6**, donc
  ce n'est pas un refus d'état. La barre `|< |<< ■ > >>| >|` ne peut pas être conduite ici
  — quatre de ses six touches n'ont rien à écrire ;
* **aucune progression n'est possible sur CD** : l'appareil ne publie ni numéro de piste,
  ni position, ni durée (`play.position` et `play.info.duration` à 0 pendant la lecture,
  `info.name`/`album`/`artist` vides, et aucun des 198 noms balayés ne rend la valeur 6
  que la piste est à l'oreille). La ligne de progression de la page Kodi est donc exclue
  de cette page : sur ces données, elle afficherait une barre à zéro éternelle ;
* en revanche la page tient un **état du lecteur** honnête (`play.status`) : quand
  l'appareil rend **2** — la seule valeur entendue pendant que ça joue, sur les deux
  postes —, elle le dit par un libellé, `%1 playing` avec le nom que l'appareil donne
  lui-même à la source (« CD » chez lui) ou `Playing` à défaut (§6.2). Pour toute autre
  valeur, elle ne dit rien : le 3 vu après l'écriture de la valeur 2 n'a jamais été
  entendu, et l'appeler « arrêté » serait une interprétation.

Ce qui reste à établir, et **par l'oreille** (le réseau ne rend rien de ces valeurs) : le
nom des trois valeurs acceptées qui ne changent pas l'état relu. La sonde
`toolKit/hifi/hifi-transport-check.sh` les écrit une à une et relit l'état ; la table
définitive est consignée au §1.3ter dès que la mesure auriculaire est faite.

La page ne fera pas : deviner un nom de nœud, écrire une valeur qu'aucun des deux postes
n'a acceptée, décider d'une capacité de transport d'après le libellé que l'appareil donne
à une source (ce texte est choisi par le poste et sa langue — la page le répète tel quel
dans le libellé, sans jamais en tirer une commande), ni dessiner une touche sans valeur à
écrire.

### 6.2 « Nothing is playing » était faux (retour du 31 décembre, le soir)

Signalé depuis le téléphone, avec le CD en train de jouer : la page affichait « Nothing is
playing ». Le libellé lisait `play.info.name`, que ce poste **laisse vide sur CD** (§6.1),
et en concluait que rien ne jouait. Deux corrections, dans cet ordre :

* la page lit désormais `play.status` (`FsApi.NODE.playStatus`, `FsApi.isReading`) et ne
  l'interprète que sur la valeur **2**, entendue en lecture sur les deux postes ;
* le libellé « Nothing is playing » est retiré de la page : quand elle ne sait pas, elle
  ne dit rien plutôt que d'affirmer à tort. Le texte affiché est `%1 playing` avec le nom
  de la source rendu par l'appareil (`FsApi.sources`, la même ligne que la ligne Sources),
  ou `Playing` quand l'appareil n'a pas encore nommé la source.

Ce que cela ne change pas : la page n'a toujours aucune position, aucune durée ni numéro
de piste sur CD.

### 6.3 Les cinq retours du 31 décembre au soir

1. **Barre de lecture réduite** (choix du mainteneur : « 1 barre réduite »). Sous la ligne
   Sources, une rangée à deux touches de la forme de Kodi : `■` écrit `netRemote.play.control`
   = **2** (arrêt), `▶` écrit **1** (lecture). Pas de flèches : les valeurs 5 à 8 sont
   refusées par l'appareil. Aucune progression : l'appareil ne publie ni position ni durée.
   L'état lu reste `play.status` (`FsApi.isReading`, valeur 2) et ne sert qu'au libellé.
2. **Pavé** : chaque touche est un rectangle **bordé** qui porte son numéro **et** le nom que
   l'appareil a donné à la mémorisation ; la **zone de contact est toute la touche**, nom
   compris. Une position sans nom reste éteinte (grisée par transparence), le muet garde son
   fond d'alerte quand le son est coupé.
3. **Actualisation des mémoires** (« le pavé n'actualise pas toujours bien ») :
   `nav.caps` est relu **à chaque changement de source**, y compris quand c'est la radio
   elle-même qui change de source (lu par le cycle), et **Reload** relit caps et mémoires. Une
   seule marche à la fois (`walkEpoch`, `walkBusy`) : une réponse d'une marche abandonnée ou
   d'une autre source est jetée, elle ne peint pas les touches d'une autre source.
4. **Volume** : la touche **« - »** à gauche du curseur et **« + »** à droite, un pas par appui,
   cumulés tant que l'appareil n'a pas répondu ; la valeur écrite est calculée depuis la
   valeur relue de l'appareil, jamais depuis celle affichée, comme le voulait déjà la première
   version de la page.
5. **Marche/arrêt** : le libellé de la touche dit ce que l'appui va faire — **Off** si le poste
   est allumé, **On** s'il est éteint, **Power** tant que son état n'a jamais été lu.

## 7. Ce qui ne sera pas prouvé par ce lot

Rien de ce qui concerne le rendu sur l'écran du téléphone ne peut être validé
avant une installation sur l'appareil, et la conformité du comportement quand
un modèle de radio omet une commande (les deux firmwares ne sont pas à la même
version) ne sera établie que sur les deux appareils réels. Le rapport de
livraison devra le dire, conformément à `AGENTS.md`.
