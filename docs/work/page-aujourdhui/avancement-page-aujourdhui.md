# Avancement — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · `specifications-page-aujourdhui.md` ·
`design-page-aujourdhui.md` · `tasks-page-aujourdhui.md`

Ce fichier est le journal du chantier : les décisions du mainteneur et les faits
mesurés, datés, dans l'ordre. Il ne résume pas le design.

## 29 décembre 2026 — ouverture et décisions du mainteneur

Le mainteneur a répondu sur les quatre points posés à l'ouverture :

1. **Gérer les abonnements dans la page de réglages de la page d'Aujourd'hui.**
   Compris ainsi : les réglages de la page sont **le lieu où l'utilisateur choisit
   ce que la page affiche** — quelles sections, et parmi quelles origines. D'où
   le §4 des specifications et le §5 du design : la page a ses propres réglages
   (`qml/pages/today/Settings.qml`). Ils ne déplacent pas ceux des autres pages,
   ils **sélectionnent**.
   **À dire avant de coder** : « gérer les abonnements » ne peut pas vouloir dire
   que la page **crée** des comptes — elle n'a ni l'écran ni le droit d'écrire
   dans la configuration d'une autre page (spec §3.5). Ce qu'elle peut faire :
   présenter ce qui existe déjà, cocher ce qui est affiché, et renvoyer vers les
   réglages concernés pour ce qui n'existe pas encore. Si l'attente est plutôt de
   créer un compte Nextcloud depuis cette page, c'est une autre fonctionnalité,
   plus large.
2. **L'affichage des éléments (Agenda, Météo, appels, messages, favoris) doit
   être optionnel.** Acté : un booléen par section, par défaut affiché (§5 du
   design). Il ne reste sur ce point que **Q2** : une section masquée doit-elle
   continuer à se rafraîchir ? Position proposée : **non** (ne pas consommer pour
   une section que personne ne lit), sauf si le mainteneur veut la section
   immédiatement à jour à la réouverture.
3. **Agenda : choisir parmi les agendas d'Ubuntu Touch et ceux de la page
   Nextcloud Calendar.** Acté, et c'est déjà ce que fait le widget Agenda de
   l'accueil (`qml/widgets/Event.qml` fusionne les deux moitiés). Deux faits du
   code, vérifiés le 29 décembre, en découlent et **ouvrent Q5** :
   - la sélection des agendas **du téléphone** est un réglage existant et
     **unique** (`Main.qml:949 selectedCalendarIds`), utilisé par le widget
     (`qml/widgets/Event.qml:110`) : cocher dans les réglages d'Aujourd'hui
     changerait donc aussi le widget ;
   - la sélection côté **Nextcloud n'existe pas** : le modèle travaille sur un
     `href` par entrée configurée, il n'y a rien à cocher aujourd'hui.
   **Q5** (design §10) demande laquelle des deux sémantiques est voulue, avec la
   position proposée : sélection **commune** au lanceur, annoncée comme telle
   dans les réglages, plutôt qu'une copie propre à la page qui divergerait du
   widget.
4. **Le reste de la page** (Météo, appels et messages, favoris) reste soumis à
   **Q1** (ordre des sections), **Q3** (état « journée vide ») et, pour le
   Nextcloud, à la question de savoir si le filtre s'applique dans le modèle
   (donc aussi à la page Calendrier) ou seulement dans la page.

## 29 décembre 2026 — une note du design `refacto-qualite` est inexacte

`docs/work/refacto-qualite/design-refacto-qualite.md` §11.3 notait le
27 décembre qu'un profil « Aujourd'hui » sans page calendrier montrerait un
agenda vide, au motif que `NextcloudCalendarModel` ne se configure que quand une
page calendrier l'appelle. **C'est inexact** : `qml/widgets/Event.qml`, qui est
un widget de l'accueil et non une page, appelle `configureAccounts(list)`
(`:197`), s'abonne à `calendarKey` (`:201`), et le fait dès
`Component.onCompleted` (`:214`). Une vue sans page calendrier peut donc
configurer le modèle et s'inscrire — c'est ce qui rend M2 possible sans toucher
à la persistance. Le §11.3 sera corrigé au lot M2.

Ce que le widget ne prouve pas : ce qui se passe quand **deux** vues appellent
`configureAccounts` avec des listes différentes (la page Aujourd'hui et la page
Calendrier Nextcloud). C'est la tâche M2.3, et c'est le vrai risque de la
fusion.

## 29 décembre 2026 — comment se fera la validation appareil de cette page

Mesuré le 29 décembre sur le téléphone du mainteneur (`72acb974`, 24.04), en
préparant les validations de `refacto-qualite` :

- **pas de capture d'écran possible sur cet appareil dans cet environnement** :
  `mirscreencast` échoue (`Failed to load hybris linker … cannot allocate memory
  in static TLS block`), `/system/bin/screencap` échoue (`libandroidicu.so not
  found`), `/dev/fb0` n'existe pas. La validation appareil de cette page
  s'appuiera donc sur le journal, le fichier de profil et SQL, ou sur une capture
  que le mainteneur fait lui-même ;
- **un device `uinput` branché pendant que l'application tourne ne lui parvient
  pas** : le composeur le voit (`Input device added: … TouchScreen`) mais
  l'application imprime, à chaque geste, `QObject: Cannot create children for a
  parent that is in a different thread. (Parent is QInputInfoManagerMir …)` et ne
  reçoit rien. **Méthode qui marche** : créer le device, le **garder vivant**
  (helper `/tmp/keep_touch.py` sur l'appareil, file d'attente `/tmp/inject.q`),
  puis démarrer l'application, qui l'énumère à son démarrage ;
- **sur Guide TV et TVHeadend, un glissement horizontal pris au milieu de
  l'écran ne change pas de page** : il est avalé par la grille (`Flickable` en
  `HorizontalFlick`, `qml/pages/TvGuide.qml:1010`, `qml/pages/TvHeadend.qml:681`).
  Un geste qui part de la colonne des chaînes (x ≈ 120) atteint le pager. Consigné
  au point **J** de `docs/UX_ROADMAP.md` : ce n'est pas un défaut de cette page-ci,
  mais cela conditionne toute validation qui traverse la Guide TV.

Ces trois faits ont coûté la première heure de validation appareil du
29 décembre ; ils sont écrits ici pour ne pas la reperdre.

## État à la fin du 29 décembre 2026

| Élément | État |
|---|---|
| Documentation (4 fichiers) | ouverte |
| Code | **aucun** |
| Décisions attendues | **Q5** (sélection d'agendas commune ou propre à la page) ; **Q1** ordre des sections ; **Q2** rafraîchir une section masquée ; **Q3** état « journée vide » ; **Q4** filtre Nextcloud dans le modèle ou dans la page |
| Mesure bloquante pour l'échelle horaire | **M0.3** : fuseau des attributs `from` de la réponse forecast (design §7). Sans elle, les créneaux s'affichent sans heure |
| Prérequis technique | **M1** : source météo partagée (le widget Météo est le seul abonné à `weatherKey`, `qml/widgets/Weather.qml:89`) |
