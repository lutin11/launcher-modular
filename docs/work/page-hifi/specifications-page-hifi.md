# Spécifications — page Télécommande Hi-Fi

**Fonctionnalité** : `page-hifi` · **Portée** : une nouvelle page de contrôle à
distance de deux systèmes de musique du commerce, plus leur configuration
· **Statut** : documentation ouverte, quatre questions du mainteneur en attente
(Q1–Q4 en fin de fichier).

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
| Marche / arrêt | Allume ou éteint l'appareil. L'état est relu après la demande, la page affiche ce que l'appareil dit, pas ce qu'on lui a demandé. |
| Volume | Une barre continue de 0 au nombre de crans **de cet appareil** (33 sur les deux modèles actuels), plus deux touches − / + pour ajuster au pouce sans viser. |
| Muet | Bascule, avec l'état visible. |
| Source | Une liste de choix **construite à partir de ce que l'appareil renvoie**, avec ses libellés tels qu'il les écrit (« Radio Internet », « Podcasts », « Spotify », « DAB+ », « FM », « CD », « Lecteur Média »). Aucun libellé inventé par la page. |
| Ce qui est lu | Le nom de la station et, quand l'appareil le fournit, le morceau en cours (deux lignes, « aucune information disponible » sinon). |
| Rafraîchir | Relit l'état de l'appareil à la demande. |

Le réglage du minuteur d'arrêt (`sleep`) et l'égaliseur sont **hors de ce lot**
: possibles sur le papier, mais ils ajoutent un écran et n'étaient pas demandés.
Ils sont notés dans `tasks-page-hifi.md` en suite naturelle.

### 2.3 Ce que la page ne fait pas

- **Elle ne pilote pas le son du téléphone** : le volume réglé est celui de la
  radio, jamais celui de l'appareil qui tient en main.
- **Elle n'invente pas de station** : ni liste de favoris maison, ni recherche
  de stations. Choisir une station dans l'arbre de navigation relève d'un autre
  lot (voir Q2).
- **Elle ne découvre pas les appareils toute seule** : les deux modèles testés
  ne répondent pas à la sollicitation de découverte du réseau (mesuré).
  L'utilisateur donne l'adresse, comme pour Kodi.
- **Elle ne remplace pas l'appairage Bluetooth** : basculer sur la source
  Bluetooth est une commande de la liste des sources ; envoyer de la musique
  depuis le téléphone vers la radio reste du ressort de Android/Ubuntu Touch.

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

## 5. Questions en attente du mainteneur

- **Q1** — Faut-il un widget d'accueil « radio du salon » (station en cours +
  volume + marche/arrêt), ou la page seule suffit-elle pour ce lot ?
- **Q2** — Les préréglages de l'appareil : le nœud qui les liste est refusé
  tant que la navigation de l'appareil n'est pas activée, ce qui s'obtient par
  une commande d'écriture. À tenter dans ce lot, ou à laisser hors du lot ?
- **Q3** — Deux appareils ou davantage ? La conception n'impose aucune limite,
  mais le nombre réel d'appareils conditionne l'intérêt de la liste.
- **Q4** — La page doit-elle rafraîchir l'état toute seule pendant qu'elle est
  à l'écran, ou uniquement quand l'utilisateur le demande (choix fait pour Kodi
  : uniquement à la demande) ?

## 6. Ce qui ne sera pas prouvé par ce lot

Rien de ce qui concerne le rendu sur l'écran du téléphone ne peut être validé
avant une installation sur l'appareil, et la conformité du comportement quand
un modèle de radio omet une commande (les deux firmwares ne sont pas à la même
version) ne sera établie que sur les deux appareils réels. Le rapport de
livraison devra le dire, conformément à `AGENTS.md`.
