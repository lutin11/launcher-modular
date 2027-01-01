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
- [ ] **Un `Loader` dimensionné par son contenu** prend `item.implicitHeight`,
      pas `item.height` : un positionneur (`Column`, `Row`, `Grid`) garde une
      `height` à **0** et ses enfants se peignent par-dessus la section suivante.
      Vu sur l'appareil le 30 décembre sur la liste des agendas du téléphone
      (`docs/KNOWN_ISSUES.md` §2.40) ; aucune sonde ne le voit — un mauvais
      layout n'imprime rien, ce sont des pixels, donc **une capture** reste
      seule juge de la hauteur réservée à une liste montée par `Loader`.
- [ ] **Des éléments posés par un positionneur sont-ils côte à côte ?** Deux touches
      côte à côte qui se recouvrent viennent souvent d'une largeur qui vaut 0 : le
      positionneur les empile alors au même `x`. Chercher dans le delegate toute
      lecture d'une propriété de l'item contenant (`spacing`, `columns`,
      `contentWidth`…) **sans qualifiant** : un delegate ne voit ni l'item où le
      `Repeater` est posé, ni ses propriétés (mesuré 2026-12-30, dans les deux
      images, `tools/debug/delegate-scope-check.sh` — la liaison imprime un
      `ReferenceError` une seule fois et rend 0). Le contrôle est visuel, mais la
      cause est dans le texte du delegate. Voir `docs/KNOWN_ISSUES.md` §2.43.
- [ ] **Un conteneur décoratif n'est pas dimensionné par ses enfants** : un
      `Rectangle` (carte, encadré) laissé sans `height` fait 0 px, son contour ne
      se peint pas et son texte passe **par-dessus les éléments voisins**. Le
      piège se referme quand sa `Column` de contenu est ancrée par `fill` : la
      hauteur ne peut plus se déduire de ce contenu sans dépendre d'elle-même. Vu
      le 30 décembre sur l'encadré « ce qui est lu » de la page Kodi, dont le
      premier rendu débordait sur le pavé de navigation — ni un log, ni la sonde
      de compilation ne le disent. Placer le contenu par `x`/`y` et écrire
      `height: contenu.height + 2 * marge`.
- [ ] **Contenu plus large que sa colonne** : soit il est réduit jusqu'à une
      largeur **lisible** et borné, soit il déborde et se **glisse** — jamais
      coupé sans geste. Décidé le 30 décembre pour les colonnes météo
      (`minColumnWidth`, `scrollsHorizontally`) ; le glissement se vérifie du
      doigt sur l'appareil, un `Flickable` immobile à l'écran ne prouve pas
      qu'il glisse.
- [ ] **Action en ligne qui apparaît** : un contrôle qui n'existe qu'à certains
      états (retour à « aujourd'hui », effacement…) doit garder sa **place
      réservée** (masqué, pas retiré) et la ligne une **hauteur fixe** (une
      seule ligne de texte, élidée plutôt que repliée) ; un `Button` textuel
      Lomiri est plus haut que le texte qu'il accompagne. Vu le 30 décembre sur
      l'en-tête de la page « Aujourd'hui » : le changement de jour poussait
      toute la page vers le bas. Comparer deux captures avant/après changement
      d'état, à hauteur d'un même repère.

## 2. Interaction

- [ ] **Une zone, une cible** : chaque pixel cliquable n'appartient qu'à un
      seul contrôle. Vérifier par un **vrai clic** (XTEST/`toolKit/x11/xact.py sclick`)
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
- [x] **Effet visible d'une action qui change un modèle ordonné** (décembre 2026,
      suppression et réordonnancement de pages) : vérifier **trois choses** — le
      modèle (ordre lu dans les traces ou le `ListModel`), la vue qui affiche cet
      ordre (liste du dialogue), et ce que deviennent les vues **dérivées** de la
      position (page affichée, engrenage d'en-tête, icône surlignée de la barre).
      Mesuré sur bureau à 457×760, cinq pages : supprimer Calendar pendant que
      Pictures est affichée garde Pictures et l'engrenage ouvre « Picture
      settings » ; la flèche montante de « Picture » donne `Home, Calendar, Music,
      Picture, Clock` dans le dialogue **et** dans la barre du bas, la page
      affichée reste Horloge et le surlignage suit l'horloge à sa nouvelle
      cinquième place (`pageModelRevision`, `KNOWN_ISSUES.md` items 14 et 15). Le
      même contrôle se fait sans traces : l'icône courante de la barre est orange
      (§9). **Non certifié** : la série de balayages *juste après* un
      réordonnancement, la session desktop étant devenue trop lente pour le pilote
      (§9) ; les mouvements obtenus étaient conformes au nouvel ordre sans le
      prouver.

- [ ] **Déplacement du jour sur la page « Aujourd'hui » (demande du 30 décembre)** —
      quatre vérifications d'un même geste. **Faites le 30 décembre dans le container
      de demo 24.04** (`lm-demo`, pilote `clickable_debut_tool_kit`, journal seedé les
      18 et 19 décembre, 30 décembre = jour sans activity) ; **à refaire sur
      l'appareil**, où le geste se fait au doigt et le journal est le vrai :
      - [x] toucher une flèche de l'en-tête change **les quatre sections** (vu au
            container le 30 décembre : onze touches vers l'arrière posent
            « Saturday 19 December · 19 Dec 2026 », l'agenda passe à « Nothing
            scheduled on this day. » alors que le 30 en affiche deux, les appels et
            les messages ne listent plus que des lignes du 19 avec leur contact et
            leur texte ; une touche vers l'avant pose « Tomorrow · 31 Dec 2026 » et
            l'agenda ne montre plus que l'événement du 31) ;
      - [x] un jour **sans** activité affiche « Nothing scheduled on this day. »,
            « No calls on this day », « No messages on this day » — vu les 30 et 31
            décembre au container, sans que l'activité du 19 remonte pour remplir ;
      - [x] la météo de ce jour **n'a aucune colonne encadrée ni en gras**, et sa
            vue semaine aucune rangée marquée ; revenu à aujourd'hui, la colonne
            traversée reprend encadré et gras — vu au container en vue semaine : la
            rangée « Wed 30 » est encadrée et teintée le 30, **aucune** rangée ne
            l'est le 31, et l'encadré revient au retour ;
      - [x] l'**accueil est inchangé** : ses widgets Appels et Messages listent
            toujours l'historique récent, sans jour réclamé — vu au container après
            y avoir rallumé les deux widgets (`widgetVisibleLastcall`,
            `widgetVisibleLastmessage`, profil rendu juste après) : trois appels et
            deux messages, les plus récents du journal seedé. Le contraste avec la
            page est net et voulu : l'accueil prend **une ligne par conversation**
            (Anais à 10:54, Demo Support à 08:42), la page du jour prend **une ligne
            par message** de ce jour ; le texte vide du chemin accueil reste
            « No recent calls » / « No recent messages » dans le code (les deux
            widgets ayant des lignes, cet état n'a pas été vu à l'écran).
      Ce qui est vérifié ailleurs que sur l'écran : `tools/debug/history-day-check.sh`
      (les listes comparées à SQL, dans les deux images) et
      `tools/debug/weather-section-check.sh` (la surbrillance, avec ses deux
      mutants). Ces verts ne remplacent pas l'œil sur le téléphone, seul juge du
      confort des cibles tactiles des flèches.

- [ ] **En-tête élargi, jour nommé, bilan en icônes, alarmes du jour (retours du
      30 décembre au soir)** — cinq points, vus dans le même container
      (`lm-demo`, 24.04, journal d'alarmes posé à la main, `toolKit/docs/DEBUG_README.md`
      §6.1septi) ; **à refaire sur l'appareil**, où les flèches se visent au pouce
      et où le téléphone porte son propre nom de jour :
      - [x] la ligne de date **nomme le jour** au lieu de dire *Today* : « Wednesday
            · 30 Dec 2026 » dans le container réglé en anglais, donc « Mercredi » là
            où le téléphone est réglé en français — le nom vient de la locale Qt du
            système, pas d'une chaîne traduite ;
      - [x] les deux flèches et l'icône de retour occupent une **zone de `gu(4)`**
            sur toute la hauteur de la ligne, écart de `gu(2)` entre `›` et le
            retour, et la ligne ne bouge pas quand le jour change (le contrôle
            « aucune hauteur qui danse » du lot précédent tient) ;
      - [x] la carte **Alarms** existe, sous l'agenda, avec l'icône `alarm`, l'heure
            de sonnerie et le nom ; une alarme **désactivée n'y paraît pas**, et
            celle posée pour un autre jour non plus — vu le 30 décembre avec cinq
            alarmes de test (trois retenues ce mercredi-là) ;
      - [x] les alarmes d'une journée se lisent **du matin vers le soir** (défaut
            trouvé le 30 décembre à la capture : la carte rendait 18:30, 06:15,
            09:25, l'ordre où le service les avait écrites) — revu le soir même
            après le correctif : la carte du mercredi se lit 06:15 Réveil, 09:25
            Revue de code, 18:30 Course (`today-a8-tri-alarms.png`) ;
      - [x] la carte du **lendemain** ne porte que les alarmes du lendemain (défaut
            trouvé le 30 décembre à la capture : le jeudi portait les trois alarmes
            du mercredi, la section lisant une propriété dérivée de `dayOffset` dans
            son gestionnaire — `docs/KNOWN_ISSUES.md` §2.41) — revu le soir même :
            le jeudi 31 ne porte plus que la quotidienne « 06:15 Réveil »
            (`today-a5-jeudi-alarms.png`), et le vendredi 1er janvier 2027, joint avec deux
            touches vers l'avant, ne porte que la ponctuelle « 10:40 Ponctuelle
            janvier » (`today-a8-premier-janvier-alarms.png`) ;
      - [x] le **bilan** du jour de l'horloge se lit en **icônes et nombres**, et
            **n'apparaît pas** sur un jour atteint avec les flèches — vu le 30 décembre
            dans le container (journal d'alarmes vidé, ligne « 0 0 0 » sous
            « Wednesday · 30 Dec 2026 », `today-a8-vide-header.png` ; absente les
            31 et 1er janvier) ; l'agenda étant éteint dans ce container, la ligne ne
            porte que trois icônes — ce qui est aussi ce que demande la règle : une
            section éteinte n'est pas comptée ;
      - [x] les réglages de la page présentent une **cinquième ligne « Alarms »**
            avec son interrupteur et son « ? », entre Agenda et Last calls
            (`today-a5-reglages.png`) ; le texte « This page only reads » qui nomme
            l'horloge est derrière le « ? » de la ligne « About this page » ;
      - [x] l'énoncé du texte vide de la carte, dans ses deux sens : « No alarm is
            set on this phone. » avec un journal vide (`today-a7-aucune.png`),
            « No alarm rings on this day. » quand le téléphone en porte deux
            qu'aucune ne sonne ce jour-là (`today-a8-vide-alarms.png`) ;

      Les deux cases du milieu sont les deux défauts trouvés par cette tournée de
      captures et corrigés le soir même : ils ne se voyaient ni à la compilation
      (les fichiers compilent dans les deux images), ni au journal (aucune ligne),
      ni à la lecture du code. **Ce qui reste à l'appareil** : viser les flèches au
      pouce (le container prouve la zone, pas le confort), le nom du jour dans la
      langue du téléphone, et un vrai journal d'alarmes posé par l'horloge.

- [ ] **Touche pilotant un lecteur distant : l'effet ne se juge pas à l'écran du
      téléphone.** La page envoie la commande, c'est le serveur qui décide de ce que la
      touche fait (mesuré le 31 décembre sur un Kodi 21.3 réel : `<` et `>` déplacent
      la ligne du launcher à l'accueil Kodi et **rien** dans une liste verticale ni
      pendant un film). Avant de conclure à une touche « qui ne marche pas », relire
      l'état côté serveur (`XBMC.GetInfoLabels`, `Player.GetActivePlayers`,
      `toolKit/docs/DEBUG_README.md` §6.1noni).
- [ ] **Un message de refus reste à l'écran** : une commande refusée écrit sa propre
      phrase ; si une relecture suit cet échec, elle la remplace (mesuré le 31 décembre
      : « Kodi refused this jump » effacé en 1,5 s par un « Connected, nothing playing »
      honnête mais hors sujet). La relecture après une touche ne s'arme donc qu'après
      une commande **acceptée** ; le contrôle se fait avec deux captures, à ~1 s et ~5 s
      après l'appui, pas une seule.
- [ ] **Pavé des mémorisations (page Hi-Fi)** — un clavier de télécommande, 3 colonnes sur
      4 rangées (`1`–`9`, puis `Muet` `10` `Marche/arrêt`), **posé dans le panneau sous la ligne
      Sources et toujours affiché** (deux décisions du mainteneur du 31 décembre : pas de modale,
      parce qu'une feuille qui recouvre le panneau cache ce que joue la radio ; plus de touche
      « Memories »). Sur le téléphone : les quatre rangées **atteignables** (le pavé étend le
      contenu faisant défiler de la vue commandes, il ne doit rien écraser ni se faire couper), la
      ligne du bas (`Muet` `10` `Marche/arrêt`) accessible sans chercher, le **nom dans la touche
      sous le numéro** (demande du 31 au soir : contour, nom inclus, zone de contact entière),
      une position que l'appareil n'a pas nommée **visiblement
      éteinte** plutôt qu'une touche qui ne répond pas — et, sur une source sans mémorisation, les
      dix touches éteintes **avec la phrase qui le dit**, pas un pavé qui a l'air cassé ; la touche
      muet qui **change d'apparence** quand le son est coupé, la marche/arrêt **verte quand le
      poste est éteint et rouge quand il est en marche** (demande du 31 décembre, jetons du thème
      `positive` / `negative`) ; **les trois libellés du pavé lisibles dans les deux réglages de
      couleur du texte** (celui du thème est sombre et le fond du lanceur est un réglage : un
      `Label` sans couleur explicite est invisible sur une partie des configurations — c'est
      justement ce que la compilation ne peut pas dire) ; et l'armement qui **s'éteint avec la
      page** : glisser vers une autre page puis revenir — la navigation de la radio n'est pas
      restée armée (à lire au journal de l'application) et aucune erreur QML n'apparaît au passage.
      Le contrôle qui ne se fait qu'au bord du poste : presser la touche 2 de la radio, lire la
      touche marquée 2 du pavé.

- [ ] **Ligne d'état de la page Hi-Fi : deux états, pas un message figé** (demande du
      31 décembre : « on a toujours l'indication Connecting… »). Trois captures : à l'ouverture
      sur un poste **allumé**, « Connected » ; le poste éteint **de sa propre télécommande**,
      attendre quelques secondes, « Disconnected » ; le poste rallumé, « Connected » revient
      d'elle-même. Ce que ce contrôle attrape vraiment : un état qui ne se remet à jour que sur un
      appel du pied, ou une phrase de commande (« Switching source… ») qui resterait affichée
      comme si elle était l'état de la liaison.

- [ ] **Panneau de la page Hi-Fi, après la suppression de la ligne Switch on/off + Mute** : il ne
      reste que la barre de volume, la ligne Sources, la barre de lecture réduite et le pavé.
      Vérifier qu'aucun espace vide ne
      reste à la place de la ligne ôtée, que la marche/arrêt et le muet sont bien atteignables
      **par le pavé** — un appui sur chacune, effet attendu à l'écran et au journal — et que la
      marche/arrêt répond encore **poste éteint** (c'est la seule touche qui le peut : une radio en
      veille répond aux commandes, et c'est la raison pour laquelle elle reste active quand
      l'appareil ne répond pas).

- [ ] **Barre de volume de la page Hi-Fi, présentation Kodi** : pastille d'icône à gauche, curseur,
      nombre à droite. Quatre contrôles, dont deux que seul le geste donne : la **glissade rapide**
      commencée sur la barre ne tourne pas la page (le balayage du lanceur est verrouillé pendant
      l'appui, BUGS n°17) ; la **pastille du muet** prend le contour et le fond d'alerte quand le
      son est coupé, et son icône passe de `audio-volume-high` à `audio-volume-muted` ; le nombre à
      droite suit le doigt sans clignoter quand la radio est réglée **de sa propre télécommande**
      (une lecture qui arrive ne doit pas arracher le curseur des doigts) ; relâcher sur une valeur
      et vérifier au journal que la valeur écrite est bien celle du doigt.

- [ ] **Barre de lecture réduite de la page Hi-Fi (31 décembre au soir)** : sous la ligne Sources,
      deux touches `■` et `▶` de la forme des touches Kodi, jamais de flèches. Sur le téléphone :
      appui sur `■` avec un CD en lecture (le son s'arrête, le libellé de lecture disparaît),
      puis `▶` (le son repart, le libellé revient), touches désactivées et estompées quand le
      poste ne répond pas ; `■` puis `▶` restent côte à côte sans se recouvrir ; clavier et
      lecteur d'écran annoncent « Stop » et « Play ».

- [ ] **Pavé des mémorisations, contour, nom et zone de contact (31 décembre au soir)** : chaque
      touche est un rectangle bordé dont **le numéro et le nom mémorisé sont à l'intérieur** ;
      un appui sur le **nom** déclenche la mémoire comme un appui sur le numéro ; le muet garde
      son fond orange et la marche/arrêt son icône verte/rouge, avec sous l'icône **« On »**
      quand le poste est éteint, **« Off »** quand il est en marche, « Power » avant toute
      lecture ; **changer de source depuis le poste** (CD → FM) puis vérifier que le pavé se
      remplit tout seul des mémorisations de la nouvelle source (et se vide sur CD), et qu'un
      appui sur Reload relit les mémoires ajoutées sur le poste.

- [ ] **Volume de la page Hi-Fi avec « - » et « + » (31 décembre au soir)** : deux touches de
      chaque côté du curseur, un pas par appui, cumul rapide puis relecture de la valeur du
      poste avant écriture (le nombre affiché ne saute pas pendant qu'un doigt glisse) ;
      désactivées quand le poste ne répond pas.

- [ ] **Libellé de lecture de la page Hi-Fi : plus de « Nothing is playing » à tort** (retour du
      31 décembre au soir, CD en cours sur le Majority). Quatre contrôles : CD en lecture, la
      ligne sous le titre affiche **« Lecture CD en cours »** (`%1 playing` avec le nom que
      l'appareil donne à la source, ou `Playing` tant que la table des sources n'a pas encore
      répondu) et **jamais « Nothing is playing »** ; la radio en FM dont l'appareil publie le
      nom de station affiche **ce nom**, comme avant ; un poste en veille ou injoignable n'affiche
      **aucune** phrase de lecture (la ligne reste vide ; « Standby » dit déjà l'état) ; le
      libellé reste lisible dans les deux réglages `textColor`. Ce que seul le téléphone montre :
      le mot « CD » vient de l'appareil (`LIST Mode`), pas d'une table de la page — changer de
      source et vérifier que le mot suit.

## 3. États

- [ ] **Données à distance (`qml/helpers/DataSync.qml`)** — contrôles de la
      période unique de rafraîchissement, à refaire après tout branchement d'une
      source :
      - [ ] Aller **cinq fois** sur une page synchronisée (agenda, flux,
            dossiers) sans bouton : **aucune requête** ne part après la
            première, et la page affiche ce qu'elle avait (pas de vidage, pas
            de spinner permanent).
      - [ ] Le **bouton de rechargement** de l'en-tête et le **tirevers** vers
            le bas fonctionnent dans tous les cas, y compris période réglée sur
            « Jamais » et juste après une synchro automatique (ils forcent : pas
            la copie de tout à l'heure).
      - [ ] **Échec visible** : couper le réseau (ou mettre une URL fausse),
            déclencher un rechargement manuel → le message de la page est lu,
            l'application ne tourne pas en boucle de retries, et le même
            rechargement n'est pas retenté dans la minute.
      - [ ] **Aller par-dessus deux pages puis revenir** (la page est détruite et
            reconstruite, voir `keepAlive` dans `Main.qml`) : le contenu est
            revenu sans requête nouvelle pour les sources qui gardent une copie
            (agenda, dernier dossier listé) ou depuis le cache local (flux), et
            la page n'est jamais restée vide en attendant l'heure suivante.
      - [ ] **Enregistrer la configuration d'une page** (compte Nextcloud, adresse
            XMLTV, flux) déclenche le chargement **sans** toucher au bouton de
            rechargement, et l'état affiché correspond au nouveau compte.
      - [ ] **Toutes les pages s'ouvrent** : aucune ne tombe sur « This page is
            not available » (un gestionnaire écrit deux fois dans un fichier de
            page fait échouer `Qt.createComponent` sans que `qmllint` le signale).
      - [ ] Un **aller-retour dans les réglages** de la page d'accueil section
            « Données à distance » : la valeur choisie est retrouvée après
            relance, et l'état « dernière mise à jour / échec » par source est
            lisible sans chevaucher le sélecteur.
      - [ ] Après une **suppression puis recréation** de la page réglée sur
            l'heure, la section des réglages ne reste pas sur une valeur fantôme.
- [ ] **Vide** : page sans contenu (aucune page ajoutée, aucune image, aucun
      favori) reste présentable et utilisable.
- [ ] **Chargement** : les contenus distants (RSS, Nextcloud, photos) ont un
      état en cours de chargement et ne laissent pas un trou noir.
- [ ] **Erreur** : erreur réseau/fichier affichée, pas de plante ni de page
      blanche silencieuse.
- [ ] **Refus du serveur** (pages Kodi, TvHeadend, Hi-Fi) : une commande refusée est
      dite dans les mots de l'application, pas avec la phrase brute du serveur
      (« Failed to execute method. » n'apprend rien à l'utilisateur), et l'encadré de
      contenu ne prétend pas que quelque chose est lu. Voir `docs/KNOWN_ISSUES.md`
      §2.45 à §2.47.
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

### Capturer l'écran de l'appareil (mesuré le 29 décembre 2026)

`mirscreencast` échoue par défaut (`Failed to load hybris linker … cannot
allocate memory in static TLS block`), `/system/bin/screencap` échoue
(`library "libandroidicu.so" not found`) et `/dev/fb0` n'existe pas. La capture
marche **avec le réglage du chargeur** :

```sh
GLIBC_TUNABLES=glibc.rtld.optional_static_tls=1048576 \
  mirscreencast -m /run/mir_socket -n 1 -f /tmp/devshot.rgba
```

`--query` confirme ce que rend la capture (ici `RGBA`, `1080x2400`) ; le fichier
n'est **pas** un PNG, il faut le convertir (`PIL.Image.frombytes("RGBA",
(1080, 2400), brut)`). Vérifié le 30 décembre : **l'image brute est déjà droite**
en portrait, une rotation appliquée « par réflexe » la couche sur le côté. Le
binaire `screencap` n'est d'ailleurs **pas dans le PATH** de l'appareil
(`screencap: command not found`), seule cette commande capture. La capture est
une lecture : elle ne dérange pas l'utilisateur qui navigue, contrairement à tout
geste injecté. Deux précautions mesurées le même jour :

- **un geste injecté n'agit que si le device `uinput` existe avant le
  démarrage de l'application** (le brancher après le démarrage donne
  `QObject: Cannot create children for a parent that is in a different
  thread`) ;
- **les coordonnées se mesurent dans le fichier converti** : l'aperçu renvoyé
  dans la conversation est redimensionné **sans rapport constant**, donc tout
  repère lu à l'œil sur cet aperçu tombe à côté, et un tap raté peut lancer une
  application du téléphone.

### Mesurer un gel signalé sur l'appareil (mesuré le 30 décembre 2026)

Un « l'application est figée » rendu par l'utilisateur ne dit pas **quel** thread
consomme, et la réponse décide de tout le diagnostic. Quatre lectures en lecture seule
(répondez à l'utilisateur avant d'ouvrir le code) :

```sh
adb shell "pidof launchermodular"
adb shell "cat /proc/<pid>/status | grep State"      # S ou T = vivant, pas planté
adb shell "top -H -b -n1 -p <pid>"                   # quel thread consomme
adb shell "journalctl --user --no-pager --since '-3 min' | grep -iE 'binding loop|error|typeerror'"
```

Ce qui a tranché, le 30 décembre, c'est **le journal** : il nomme le fichier et la ligne
(`QML CheckBox: Binding loop detected for property "checked"`, treize fois par seconde
ici). Le signalement pointait la vue semaine de la météo ; la cause était la liste des
agendas du téléphone, dans les réglages de la page (`docs/KNOWN_ISSUES.md` §2.39).

**Le partage par thread n'est pas une preuve, et je l'ai lu à l'envers.** Le thread QML à
0 % pendant que `QSGRenderThread` affichait 45 % m'a fait écarter le code QML ; or la
faute était du QML. Deux raisons mesurées le même jour : le pourcentage de
`top -H -b -n1` est une moyenne sur la **vie entière** du thread (il ne dit rien de
l'instant), et une page qui boucle reconstruit sa scène à chaque tour, donc le coût du
rattrapage se retrouve aussi du côté du rendu. La seule répartition qui veuille dire
quelque chose est une **différence entre deux relevés**, pas une ligne de `top` :

```sh
cat /proc/<pid>/task/*/stat | awk '{s+=$14+$15} END {print s}'   # 100 jiffies = 1 coeur a 100 %
```

Mesuré avec deux relevés espacés de 20 s : le lanceur corrigé au repos à **0 jiffy**,
contre 40 s de CPU par minute quand la page fautive était à l'écran.

Deux choses à faire pendant la mesure, pas après :

- **compter les lignes par fenêtre de 6 s** (`journalctl --user --since '-6 seconds' |
  grep -c 'Binding loop'`) et relever le CPU sur le même pas : une boucle qui part une
  fois n'est pas un gel, une boucle à treize par seconde l'est ;
- **ne rien écrire sur l'appareil** pour provoquer l'état. C'est l'utilisateur qui
  navigue, l'instrument ne fait que lire. Un `lomiri-app-launch` lancé depuis adb peut
  s'interrompre (`Lost our connection with the registry`) et laisse l'application fermée.

## 8. Cycle de vérification obligatoire (avant livrable)

1. `qmllint -I qml <fichiers touchés>` : aucun **nouveau** warning par
   rapport à l'état de référence (les warnings d'environnement connus sont
   exclus). **Et cela ne suffit pas** : `qmllint` n'a pas les imports Lomiri
   sous la main, il valide donc la forme, pas les types.
2. **`sh tools/debug/qml-compile-check.sh <chem/inde.qml>` sur chaque fichier de
   page touché** (dans les deux images maintenues). C'est la seule sonde qui charge
   le fichier **avec les imports de l'application résolus**, donc la seule qui voie
   une propriété qui n'existe pas sur le composant visé. Mesuré le 31 décembre sur
   un téléphone : `qml: Failed to load component: pages/HiFi.qml … Cannot assign to
   non-existent property "onClosed"` — `onClosed` est un signal du `Popup` de
   QtQuick.Controls 2, le `Dialog` de Lomiri en descend de bien plus loin
   (`PopupBase`, un `OrientationHelper` à états, sans signal de fermeture), et
   **`qmllint` est resté silencieux** : une seule de ces lignes empêche **toute la
   page** de se charger, ce n'est pas un détail de rendu. Le contrôle se fait sur
   l'arbre de build (`clickable build` ou `clickable desktop` d'abord), sinon la
   sonde dit qu'elle n'a rien à lire.
3. Lancement desktop (`clickable desktop`) : aucune nouvelle erreur QML dans
   le journal (rechercher `qml:`, `TypeError`, `ReferenceError`,
   `failed to compile`, et **`Failed to load component`**).
4. **Capture de chaque vue affectée** (pas seulement la vue principale) :
   écran d'accueil, réglages de la page concernée, chaque modale/tiroir
   ouvert, chaque état du contrôle modifié.
5. **Comparaison croisée maquette ↔ capture**, zone par zone, avec zoom sur
   les zones dures (texte, bords, coins, superpositions) ; mesurer les
   alignements sur les pixels (`magick ... txt:-`) quand l'alignement est
   requis.
6. **Tests de clic réels** sur chaque élément interactif nouveau ou déplacé
   (bouton, pastille, lien, geste), avec vérification de l'effet à l'écran.
7. Les captures sont conservées hors dépôt et les
   fichiers temporaires de debug (console.log, `cursor.shape`, etc.) sont
   retirés du diff final.
8. Cocher cette checklist **dans le rapport** livré à l'utilisateur, avec
   pour chaque ligne non cochée la raison (« non testable sur desktop »,
   « à valider sur appareil »).

## 9. Pièges connus de l'environnement de test

- Le gestionnaire de fenêtres **déplace la fenêtre** de l'app entre le
  lancement et la capture : toujours relire l'origine courante
  (`toolKit/x11/xact.py size`, via `_NET_FRAME_EXTENTS`) avant tout clic XTEST en
  coordonnées absolues ; sinon les clics tombent à côté et font croire à une
  régression.
- Assurer **une seule instance** de `launchermodular` (tuer les résidus) :
  plusieurs fenêtres faussent la lecture de `_NET_CLIENT_LIST`.
- `toolKit/x11/xgrab.py` capture la fenêtre cliente exactement → coordonnées de capture =
  coordonnées de clic dans la fenêtre.
- Les captures d'écran se lisent **avant** de conclure ; ne jamais cocher un
  contrôle « capture prise » sans avoir regardé la capture.
- **Une mise en page ne se valide que sur une capture de l'écran entier** (mesuré
  le 29 décembre, page « Aujourd'hui »). Deux sections qui se dessinent l'une sur
  l'autre ne passent dans aucune sonde : `qml-compile-check.sh` charge le fichier
  et ne pose rien à l'écran, `node tools/tests/run.mjs` ne connaît que les règles
  pures, `connections-syntax-check.sh` ne lit que la forme. La cause était une
  **boucle de hauteur** : l'hôte d'une section prenait sa hauteur de l'item chargé
  (`height: sectionLoader.item.height`) **et** l'hôte imposait sa hauteur à ce
  même item par `anchors.fill: parent` de la `Loader`. Le cycle ne tombe pas à 0,
  il se cale sur la valeur que chaque enfant tenait quand la colonne s'est posée —
  donc un rendu **partiellement** juste, encore plus difficile à voir qu'un écran
  vide. Règle écrite dans `qml/pages/Today.qml` : un hôte prend
  `sectionLoader.height`, la `Loader` n'ancre rien, et la largeur d'une vue
  hébergée est **re-liée** (`Qt.binding`) à la colonne, jamais assignée (une
  assignation gèle la largeur et ne suit pas la rotation).
- **`Qt.file` vaut `undefined` dans cette application** (moteur `QQmlEngine`
  nu, pas `QQmlApplicationEngine`) : `Qt.file.exists(...)` échoue à l'exécution
  par `TypeError: Cannot read property 'exists' of undefined`, sans que
  `qmllint` le signale. Pour tester l'existence d'un fichier depuis le QML,
  utiliser `Terminalaccess.fileExists(chemin)` (un `QFile::exists`, sans
  `QProcess`).
- Une icône de page absente ne journalise **rien d'autre** que
  `Cannot open: file:///…` : la présence de cette ligne est le test de
  l'état « vide » d'une icône, et son absence valide le repli.
- **Fenêtre réduite = fausses régressions** : quand le gestionnaire de fenêtres
  a réduit la fenêtre de l'application, les entrées XTEST n'atteignent plus
  l'application (le pointeur est ailleurs) et la capture montre une image figée
  — on croit voir un geste qui ne réagit pas. Vérifier l'état de la fenêtre et
  la remonter avec `toolKit/x11/xraise.py` (`raise_all()`) avant toute capture
  ou mesure ; `toolKit/x11/xgrab.py` imprime `map_state` (1 = visible).
- Les entrées XTEST (`toolKit/x11/xraw.py`) peuvent cesser d'être livrées alors que
  l'application tourne : `toolKit/x11/xact.py` (`sclick`, `sdrag`, via `XSendEvent`) sert de
  repli. Dans les deux cas, la **source de vérité d'un geste est le journal**
  (`console.log` temporaires sur l'état piloté) ; les captures ne servent qu'à
  juger l'apparence.
- **Ne pas capturer pendant un geste** : une pause de quelques centaines de
  millisecondes bouton encore presse (pour « voir » la page voisine) donne une
  capture identique à la précédente, y compris quand le glissement a bien eu
  lieu — rien n'est repeint tant que l'application tient la prise du pointeur.
  Un diff de 0 entre deux captures de geste ne prouve donc rien ; mesurer le
  geste dans le journal, et capturer une fois reposé. Même reposée, une capture
  peut revenir **identique octet pour octet** alors que la page a changé (fenêtre
  non repeinte) : vu sur le profil à 2 pages, où le journal donnait l'alternance
  correcte Home/Todo pendant qu'une capture prétendait le contraire. Toute
  conclusion de navigation se prend donc dans le journal.
- **Un diff de pixels n'est pas un oracle de navigation** : les pages contiennent
  un contenu vivant (horloge, météo, flux), si bien que « de retour sur Home » se
  lit avec un écart de quelques centaines à quelques milliers de pixels. Pour
  répondre à « quelle page est affichée », lire l'index dans le journal ; garder
  la comparaison d'images pour l'apparence (alignement, chevauchement, fond).
- Un glissement synthétique marqué d'une longue pause a mi-course n'est pas
  toujours reconnu comme un mouvement lancé (« flick ») : pour mesurer un
  comportement de navigation, utiliser un glissement continu (`xact.sdrag`) et
  multiplier les essais plutôt que d'allonger la pause.
- **Lire la page courante sans traces** : dans la barre du bas, l'entrée courante
  est orange (`#E95420`) et les autres blanches (`#FFFFFF`). Une lecture de
  pixels sur la bande
  `y ≈ 742-748` donne donc l'index courant, ce qui valide une navigation sans
  remettre de `console.log` (les traces temporaires sont sorties du projet). Le
  même signal fait reconnaître un **geste perdu** : si l'icône surlignée n'a pas
  changé après un glissement, le refaire au lieu de conclure. Le geste est avalé
  quand l'application est occupée (ouverture ou fermeture du modal, reconstruction
  d'une page après un réordonnancement).
- **Ne jamais répéter un clic de confirmation à l'aveugle** : dans « Gérer les
  pages », retirer une page **fait remonter la liste « Available pages »** de la
  hauteur d'une ligne. Un second clic aux coordonnées du bouton « Supprimer »,
  pour « être sûr » qu'il a agi, tombe alors sur une ligne de cette liste — et
  **toute la ligne ajoute une page** (sa `MouseArea` couvre la ligne, pas
  seulement le « + ») : mesuré le 26/12, retirer Picture avait ajouté
  NextcloudCalendar. Le contrôle correct est « le bouton rouge a disparu »,
  vérifié **une seule fois**, puis on passe à la suite.
- **Latence des entrées synthétiques** : l'application peut mettre **plusieurs
  secondes** à réagir à un clic envoyé par `xact`/`xraw` (mesuré le 26/12 : le clic
  sur l'icône Home de la barre ne se voyait qu'après plus de deux secondes, et une
  attente fixe de 1 à 2 s lisait un état **d'avant** le geste). Une attente fixe
  fait donc passer un succès pour un échec. Règle : après chaque action, **attendre
  l'effet attendu par balayage** (sonder l'état toutes les ~1 s jusqu'à un
  délai maximal) et **imprimer le délai observé** — un geste qui finit par réussir
  après 6 s n'est pas un geste perdu, mais ce n'est pas non plus un comportement
  normal à taire.
- **Taille de fenêtre = premier contrôle de toute mesure** : la fenêtre de test
  est conduite à `457×760`. Le gestionnaire de fenêtres la fait parfois passer en
  plein écran (double clic sur sa barre de titre), en cours de route et sans
  prévenir : toutes les coordonnées de gestes sont alors fausses et les captures
  prennent `1920×1080`. Vérifier la taille de la **capture** avant de conclure
  quoi que ce soit d'un geste (`xact.size()`, ou `im.size`), et réparer avec
  `toolKit/x11/xstate.py remove fullscreen`, un redimensionnement, puis
  `xraw.refresh_offset()`. Une passe dont les captures ne font pas la taille
  attendue n'a **aucun** résultat, dans un sens comme dans l'autre.
- **Le panneau modal est centré verticalement** : ses coordonnées dépendent du
  **nombre de lignes affichées**, donc du nombre de pages disponibles. Des
  ordonnées relevées à la main (lignes à 133, 172, 212, 252, 292 avec onze pages
  disponibles) font cliquer à côté dès qu'on ajoute ou retire une page. Mesurer
  le bord haut du panneau (colonne `x = 425`, première couleur grise `r ≈ g ≈ b`)
  et en déduire les lignes ; de même, détecter l'ouverture du modal par
  **l'assombrissement du titre de page** (`(60, 60)` rendu gris) **et** la
  couleur du panneau au centre, jamais par un pixel de texte : le titre du modal
  se déplace avec le panneau.

- [ ] **Indicateur de chargement et moteur** (`qml/helpers/DataSync.qml`) :
      - [ ] Une **passe planifiée** (l'échéance arrive pendant que la page est
            ouverte, ou sa lecture depuis la copie locale au retour sur la page)
            ne fait **pas** tourner d'indicateur au-dessus d'un contenu déjà
            affiché.
      - [ ] Un **rechargement demandé** (bouton de l'en-tête, tirevers) montre
            un indicateur **dès l'appui**, y compris quand la source attend
            derrière une autre (`activity(key)` vaut `"forced"` dès la mise en
            file) ; il s'arrête quand la réponse est revenue, y compris en cas
            d'échec.
- [ ] **Même rendu entre les réglages et les pages** : régler
      « Wallpaper opacity », le flou et l'opacité du voile dans les réglages de
      la page d'accueil doit donner, **sur les pages**, ce que montre la carte
      de réglages (les trois couches sont composées sur noir dans
      `Main.qml`, `components/SettingsPage.qml` et la carte). Vérifier le texte
      lisible dans les deux encres, fond d'écran à opacité 0.3 et voile à 0.2.

### Lire l'état sans aucune trace dans le projet

Le projet n'a pas d'oracle automatisé de navigation sans traces : lire l'index
de page dans `console.log` oblige à instrumenter, donc à modifier l'arbre.
Trois lectures sur pixels suffisent à s'en passer ; elles ont servi le
29 décembre sur les deux conteneurs d'exécution (Qt 5.15 et Qt 5.12.8) avec le
code livré, aucun `console.log` ajouté :

- **quelle page est affichée** : construire en début de campagne une référence
  de l'en-tête partagé (`y 25-115` d'une capture 720×1156) par page, en faisant
  défiler les pages une fois ; la page courante est ensuite la référence la
  plus proche, et un écart de 0 signifie « exactement cette page ». Imprimer
  l'index **et** la distance : une page poussée par `pageStack` ne correspond à
  aucune référence, c'est ainsi qu'on prouve qu'un réglages est ouvert sans
  lire de journal. L'orange de la barre du bas (§ plus haut) ne suffit pas : la
  barre défile, la position d'une icône n'est pas l'identité d'une page ;
- **le point de lecture** : la largeur du bleu du curseur de progression
  (lignes `1034-1037` d'une capture 720×1156), seul bleu du bandeau du lecteur
  — compter les pixels bleus par ligne et prendre le maximum. Une piste qui finit
  et la suivante qui démarre dessinent une **dents de scie** : c'est l'oracle de
  l'enchaînement des pistes. `max(x) − min(x)` est faux (l'anti-aliasing des
  libellés de temps donne 682 px constants) ;
- **le plein écran** : la part de pixels parfaitement noirs (0 en mode normal,
  0.999 page Horloge en plein écran une fois l'en-tête masqué, bandeau du bas
  inclus).

**Le libellé de piste n'est pas une ligne fixe** : le bloc du lecteur suit la
hauteur de la liste, et la ligne de titre relevée à la scène 498 sur un runtime
est remontée de quarante pixels sur l'autre (mesuré 29 décembre). Un écart de
0 px sur une ligne de titre mal placée ne veut donc pas dire « piste inchangée »
— la rainure du curseur, elle, est toujours à la même ligne d'image parce
qu'elle est accrochée en bas de la page.

Le clavier (`Left`/`Right`) reste le déplacement le plus fiable entre deux
mesures — mais il ne passe ni quand un champ a le focus, ni en plein écran (le
pager est verrouillé à dessein, `Main.qml:1686-1687`).

### Ce qui casse la mesure, pas l'application

- **Double appui** : deux appels séparés au pilote (deux `docker exec` dans le
  toolkit) arrivent plus de 500 ms l'un après l'autre et Qt n'y voit **pas** un
  double clic (mesuré 24.04 : la page ne bascule pas). Les deux clics doivent
  partir du même shell côté conteneur :
  `bash -c "demo.py click X Y 25; demo.py click X Y 25"`.
- **Capture trop tôt après un redémarrage** : `shot.sh` (comme `import`) ne
  produit **aucun fichier** tant que la fenêtre n'est pas cartographiée, et
  `set -e` avale l'erreur. Un fichier manquant n'est pas un échec de
  l'application : relancer la capture (avec un nombre d'essais borné et une
  exception explicite au bout).
- **Un conteneur fatigué n'est pas une régression** : après plusieurs heures et
  des dizaines de lancements, `lm-demo-2004` a cessé de répondre au clavier
  **et** aux glissements, sans rien journaliser ; `NAME=… ./run.sh` (qui relance
  Xvfb et les faux services) l'a remis d'aplomb. Avant d'écrire « le pager ne
  répond plus », vérifier la fenêtre (`driver/xwins` : la fenêtre de
  l'application doit être `viewable`) et refaire un geste de contrôle sur une
  page connue.
- **Un tap ne se lit pas sur une capture** (mesuré 2026-12-29, **repris le
  2026-12-30**) : `shot.sh` passe `OFF_Y = 44` à la capture, et le pilote divise
  les coordonnées par `DEMO_SCALE` ; selon l'endroit où commence la scène de
  l'application dans la fenêtre X, ce recadrage **décale ou non** la
  correspondence entre un pixel de la capture et un point de tap. Ne pas
  retenir une formule : **calibrer**. Le geste est simple — taper, capturer, et
  regarder **où le pointeur est dessiné** ; l'écart entre le point visé et le
  pointeur donne le décalage réel, en pixels de scène. Mesure du 30 décembre
  dans `lm-demo` à `SCALE=2` : le pointeur tombe à `2 ×` la coordonnée de scène
  demandée, donc `y_scène = y_capture / 2` ; la forme `+ 44` relevée le 29
  décembre frappait 22 px plus bas et **ne déclenchait rien** sur une icône de
  3 `gu` (trois tapes ratées sur la ligne « About this page » avant la mesure).
  Dans les deux cas, conclure sur l'**effet** (le journal, le fichier de profil,
  le changement d'écran), jamais sur la seule capture suivante.
- **Compter « des pixels d'encre » sur un PNG ne marche pas** (mesuré
  2026-12-30) : les captures sont en RGBA, `px[x, y]` rend **quatre** valeurs, et
  `max(px[x, y])` vaut toujours 255 à cause de l'alpha. Un test écrit ainsi
  annonce « 0 pixel sombre » sur une page parfaitement lisible. Convertir d'abord
  (`im.convert('RGB')`), puis mesurer. Le même piège guette toute moyenne de
  couleur calculée sur le quadruplet.
- **Éditer le profil avec `docker exec` sans `-i` ne change rien** (mesuré
  2026-12-30) : le script Python passé en heredoc ne reçoit pas son programme, ne
  fait donc rien, et le fichier reste à ses valeurs d'avant. Deux réglages
  météorologiques ont été crus « perdus par l'application » pendant une matinée
  pour cette seule raison — relus après un vrai lancement, ils tenaient. Une
  écriture dans le conteneur se **vérifie** (`grep` du fichier relu après
  l'édition, avant d'accuser qui que ce soit).
