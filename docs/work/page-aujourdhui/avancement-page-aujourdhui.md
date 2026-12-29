# Avancement — page « Aujourd'hui »

**Fonctionnalité** : `page-aujourdhui` · `specifications-page-aujourdhui.md` ·
`design-page-aujourdhui.md` · `tasks-page-aujourdhui.md`

Ce fichier est un journal : il garde les décisions du mainteneur et les faits
mesurés, dans l'ordre, avec la date. Il ne résume pas le design.

## 29 décembre 2026 — ouverture du chantier et décisions du mainteneur

Le mainteneur a répondu sur trois points ; sa réponse sur l'agenda est arrivée
**tronquée** (« 2: Agenda, »). La réponse complète est demandée : aucune tâche
de M2 ou M3.1 qui dépend d'un choix entre les deux options du design n'est
engagée. Le reste — sections masquables, réglages, appels, messages, favoris —
n'en dépend pas.

1. **Agenda** — réponse tronquée, en attente.
2. **Gérer les abonnements dans la page de réglages de la page d'Aujourd'hui.**
   Compris et consigné : les réglages de la page sont **le lieu où l'utilisateur
   choisit ce que la page affiche** — quelles sections, et parmi quelles
   origines. D'où le §4 des specifications et le §5 du design : la page a ses
   propres réglages (`qml/pages/today/Settings.qml`), ils ne déplacent pas ceux
   des autres pages, ils **sélectionnent**.
   **À dire avant de coder** : « gérer les abonnements » ne peut pas vouloir
   dire que la page crée des comptes — elle n'a ni l'écran ni le droit d'écrire
   dans les comptes d'une autre page (spec §3.5). Ce que la page peut faire :
   présenter ce qui existe déjà, cocher ce qui est affiché, et renvoyer aux
   réglages de la page Calendrier Nextcloud pour le reste. Si l'attente est
   plutôt de **créer** un compte Nextcloud depuis cette page, c'est une autre
   fonctionnalité, plus large.
3. **L'affichage des éléments (Agenda, Météo…) doit être optionnel.** Acté :
   chaque section a son booléen, par défaut affiché (§5 du design). Il ne reste
   sur ce sujet que la question **Q2** : une section masquée doit-elle continuer
   à se rafraîchir ? Position proposée : **non** (ne pas consommer pour une
   section que personne ne lit), sauf si le mainteneur veut la section
   immédiatement à jour quand il la rouvre.
4. **Choisir parmi les agendas d'Ubuntu Touch et ceux de la page Nextcloud
   Calendar.** Acté, et c'est ce que fait déjà le widget Agenda de l'accueil
   (`qml/widgets/Event.qml` fusionne les deux moitiés). Deux faits du code,
   vérifiés le 29 décembre, en découlent :
   - la sélection des agendas **du téléphone** est un réglage existant et
     **unique** (`selectedCalendarIds`) : la page ne créera pas une seconde
     liste en parallèle de ce que le widget coche déjà ;
   - la sélection côté **Nextcloud n'existe pas** : le modèle travaille sur un
     `href` par entrée configurée. Tenir « une case par agenda Nextcloud »
     demande un filtre additionnel (question **Q4**).

## 29 décembre 2026 — un point du design `refacto-qualite` est inexact, et c'est une bonne nouvelle

`docs/work/refacto-qualite/design-refacto-qualite.md` §11.3 notait le
27 décembre qu'un profil « Aujourd'hui » sans page calendrier montrerait un
agenda vide, parce que `NextcloudCalendarModel` ne se configure que quand une
page calendrier l'appelle. **C'est inexact** : `qml/widgets/Event.qml`, qui est
un widget de l'accueil et non une page, appelle `configureAccounts(list)`
(`:197`), s'abonne à `calendarKey` (`:201`) et le fait dès
`Component.onCompleted` (`:214`). Une vue sans page calendrier peut donc
configurer le modèle et s'inscrire. Le §11.3 sera corrigé au premier lot de
code (tâche M2).

Ce que le widget ne prouve pas : ce qui se passe quand **deux** vues appellent
`configureAccounts` avec des listes différentes. C'est la tâche M2.3, et c'est
le vrai risque de la fusion.

## 29 décembre 2026 — comment se fera la validation appareil de cette page

Mesuré le 29 décembre sur le téléphone du mainteneur (72acb974, 24.04), en
préparant les validations de `refacto-qualite` :

- **les captures d'écran ne sont pas possibles sur cet appareil dans cet
  environnement** : `mirscreencast` échoue (`Failed to load hybris linker …
  cannot allocate memory in static TLS block`), `/system/bin/screencap` échoue
  (`libandroidicu.so not found`), `/dev/fb0` n'existe pas. La validation
  appareil de cette page devra donc s'appuyer sur le journal, le profil et SQL,
  ou sur une capture faite à la main ;
- **injecter un toucher pendant que l'application tourne ne fonctionne pas** :
  le device `uinput` créé à chaud est vu par le composeur (`Input device
  added: … TouchScreen`) mais l'application imprime, à chaque geste,
  `QObject: Cannot create children for a parent that is in a different thread.
  (Parent is QInputInfoManagerMir …)` et ne reçoit rien. **La méthode qui
  marche** : créer le device, le **garder vivant**, puis démarrer l'application
  (elle l'énumère à son démarrage). Le helper utilisé est `/tmp/keep_touch.py`
  sur l'appareil, avec une file d'attente `/tmp/inject.q` ;
- **sur la page Guide TV, un geste horizontal parti au milieu de l'écran est
  avalé par la grille EPG** (`Flickable` en `HorizontalFlick`,
  `qml/pages/TvGuide.qml:1004`), et le pager ne bouge plus. Un geste qui part
  de la colonne des chaînes (x ≈ 120) passe. Ce n'est pas un défaut de cette
  page-ci, mais cela conditionne toute validation qui traverse la Guide TV, et
  cela mérite un regard pour l'ergonomie (question à ouvrir, pas une
  correction de ce chantier).

Ces trois faits ont coûté la première heure de validation appareil du
29 décembre ; ils sont écrits ici pour ne pas la reperdre.

## État à la fin du 29 décembre 2026

| Élément | État |
|---|---|
| Documentation (4 fichiers) | ouverte |
| Code | **aucun** |
| Décisions attendues | réponse complète sur l'agenda ; **Q1** ordre des sections ; **Q2** rafraîchir une section masquée ; **Q3** état « journée vide » ; **Q4** filtre Nextcloud ou « configuré = affiché » |
| Mesure bloquante pour l'échelle horaire | **M0.3** : fuseau des attributs `from` de la réponse forecast (design §7). Sans elle, les créneaux s'affichent sans heure |
| Prérequis technique | **M1** : source météo partagée (le widget Météo est le seul abonné à `weatherKey`, `qml/widgets/Weather.qml:89`) |
