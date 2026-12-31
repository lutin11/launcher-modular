# Améliorations UX/UI (guide humain UBports, inventaire 91 fichiers QML ; concepts préservés ; compat desktop Ubuntu/Mint/Mageia)

> Compte rendu d'audit collé par le mainteneur le 2026-11-30 sur la branche `ergonomie`.
> Analyse statique uniquement : aucun build ni test exécuté à la date de l'audit.

### Constats structurants (vérifiés)
1. **Mixing QtQuick.Controls 2 / Lomiri.Components dans ~41 fichiers**, dont
   ~35 **sans préfixe** : `SwipeView`, `Dialog`, `Button`, `Label`,
   `TextField`, `Switch`, `ScrollBar` résolus côté Controls puis **re-stylés à
   la main** (`Main.qml:1401-1457`, `Home.qml:606+`, `LauncherTextField.qml`
   avec fond `#E61A1A1A` et bordure `#E95420` codés en dur). Ambiguïté de
   résolution `Dialog` (Lomiri `text:`+`PopupUtils` mais type aussi dans
   Controls) dans `Pagemanagement.qml:59`, `Home.qml:24,597`, `Help.qml:117` —
   **à valider sur l'appareil**. `Rss.qml` utilise `ProgressBar/Label/Button`
   non préfixés avec import Controls préfixé seulement (résolution à valider).
2. **Thème clair quasi cassé** : `Main.qml:25-31` force le fond `#000000`
   (SuruDark épinglé, commentaire assumé) ; l'option « Dark background »
   (`Settings.qml:53-67`) ne bascule que 2 settings tandis que ~20 écrans
   gardent `#111111`/`#FFFFFF` en dur ; `Theme.palette` présent dans 7
   fichiers seulement.
3. **Typographie 100 % en dur** : 107 `font.pixelSize` hétérogènes ; **20
   `font.pointSize: units.gu(...)`** (erreur d'unité : gu traité en points —
   `Main.qml:1099-1264` tiroir, `Alarm/Event/Lastcall/Lastmessage…`) ;
   aucune échelle par noms de tailles comme l'exige le guide (x-small 1.25gu →
   x-large 3.5gu). Police DSEG7Classic chargée en C++ (`main.cpp:83-93`) — OK
   pour le desktop où la police système peut manquer.
4. **Touch targets sous 44 dp** : croix/ Recherche de `Home.qml:268-295,340-363`
   ≈ **20 dp** ; pointeurs de page `Main.qml:895-897` ≈ 24×32 dp ; flèches de
   réordonnancement `Pagemanagement.qml:263-306` et corbeille `:391-407` = 32
   dp ; sliders Controls à poignée fine (home/clock/music/videos/folders
   Settings) ; barre inférieure 40 dp ; **libellé d'app non cliquable**
   en Home (Text hors MouseArea, `Home.qml:690-699`).
5. **Textes non traduits** : `"Back"` sans `i18n.tr` dans **13+ fichiers**
   (alors que `components/SettingsPage.qml:19` le fait bien) ; `"add"`
   (`Pagemanagement.qml:47`) ; dialogue d'auth (`Home.qml:26,31`).
6. **HTML/couleurs dans les chaînes `i18n.tr`** (contre les règles projet) :
   `<font color>` (`Settings.qml:50,55`, `Main.qml:1320-1322`,
   `lastmessage/rss/nextcloudfolders Settings`), `<br>/<b>/<a href>`
   (`Help.qml:64-92`, `ChangeLogs.qml`, `Translators.qml:209`).
7. **Feedback d'erreur invisible** : erreurs de lancement Libertine/app,
   désinstallation ignorée, sélecteur d'icône indisponible → `console.log`
   seulement (`Home.qml:509,519,638`, `Main.qml:1344`). **Aucune confirmation
   de suppression de page** (`Pagemanagement.qml:409-421`) ; aucune
   `PromptDialog` dans le projet.
8. Points forts à préserver : tour guidé `Tutorial.qml` + onboarding
   `PagesSetup.qml`, `PageUnavailable.qml` (état module manquant), états vides
   RSS/Notes/NextcloudFolders, `PullToRefresh`, `Haptics`, composants récents
   `SettingsPage/SettingsCard/SettingsSection`, majorité d'icônes `Icon`
   themed, détection desktop `Platform.isTouch`.

### Recommandations UX (guide → action)

#### U1. Réparer le tiroir de configuration + accès desktop (KNOWN_ISSUES §2.8) — priorité n°1
- Le tiroir `bottomBarSettings` (`Main.qml:1031-1278`, Item custom assumé à
  cause du bug de rotation du Drawer Controls) est lié au nombre de pages :
  inaccessible à l'installation à 1 page alors que le hint « Swipe up to
  configure » s'affiche (`:938-979`) ; chaque bouton casse le binding par un
  `close()` impératif. → Ouverture/fermeture explicites, même condition pour
  le hint.
- **Desktop/souris** : le glisser vers le haut n'existe pas → ajouter un
  bouton explicite (engrenage) dans la barre inférieure ou un menu, visible
  sur toutes les cibles ; mobile garde le geste. Le tiroir a un **fond blanc
  en dur** (`:1057`) sur une app sombre — à thématiser (U2).

#### U2. Passage au thème Lomiri (system-palette) — mode sombre ET clair
- Introduire une couche de tokens (`theme.palette…`/`Colors.*`) et
  remplacer progressivement `#111111`/`#1A1A1A`/`#E95420`/`#FFFFFF`/`#AEA79F`
  (pages de réglages d'abord, puis pages de contenu). Le guide dialogue exige
  les couleurs sémantiques `theme.palette.normal.positive/negative/focus` —
  elles remplaceront avantageusement `#0E8420`/`#ED3146` des dialogs.
- Décision à trancher avec le mainteneur : soit **assumer dark-only** (retirer
  l'option « Dark background » qui ne fait que casser l'affichage), soit
  thématiser vraiment. Le guide ne fige pas de thème ; un thème clair
  cohérent est le prérequis pour le confort desktop (GNOME/Cinnamon en clair).
- Supprimer le HTML des chaînes traduites : composants dédiés (`Text`
  multiples, `StyledText`, liens via `onLinkActivated`) — `Help.qml` et
  `ChangeLogs.qml` en premier.

#### U3. Démélanger Controls/Lomiri
- Règle : tout ce qui est visible garde un type Lomiri (`Button`,
  `ListItem`, `Dialog` Lomiri, `PageHeader`) ; les exceptions Controls
  assumées (SwipeView, ScrollBar, éventuellement TextField via
  `LauncherTextField`) importées **préfixées** avec le commentaire d'existing
  dans `LauncherTextField.qml`. Vérifier sur l'appareil la résolution réelle
  des `Dialog`/`ProgressBar` ambigus avant de toucher.
- Generaliser `SettingsPage/SettingsCard/SettingsSection` à tous les réglages
  (socle existant) : marges gu(2), spacing gu(1.5-2), typographie unifiée.

#### U4. Typographie conforme (design-concepts/typography)
- Singleton `AppTypography` exposant l'échelle du guide en `units.gu`
  (xSmall 1.25 / small 1.5 / medium 1.75 / large 2.5 / xLarge 3.5) ; remplacer
  les 107 tailles en dur par ces paliers au fil des fichiers.
- **Corriger les 20 `font.pointSize: units.gu(...)`** en `font.pixelSize`
  (erreur d'unité qui rend les textes du tiroir/widgets trop petits sur
  certaines densités).
- Réutiliser le motif SettingsSection pour les titres répétés en dur
  (nextcloudcalendar, notes, TvGuide, Kodi).

#### U5. Touch targets ≥ 9gu (≈48dp)
- Recherche Home : zone tactile des icônes effacer/web portée à gu(6) minimum
  (via MouseArea élargie) ; rendre le **libellé d'app cliquable** (intégrer
  le Text dans la cellule MouseArea).
- Pointeurs de page : delegate gu(6) de haut avec zone de tap élargie ;
  flèches et corbeille de `Pagemanagement.qml` portées à gu(6) (l'icône peut
  rester gu(2-3)).
- Sliders : re-stylés avec poignée ≥ gu(4) (ou remplacer par
  `Lomiri.Components` équivalent) — sinon les réglages de taille
  icônes/police sont inutilisables au doigt.

#### U6. Icônes in-app (in-app-icons-design) et liste (presenting-data)
- Bon usage majoritaire des `Icon` themed ; remplacer les exceptions :
  `assets/back.svg`/`next.svg` de `Picture.qml:68,88` → `go-previous`/
  `go-next` ; garder les SVG de pages (`pages/<name>/assets/icon.svg`) comme
  contenu mais les dessiner dans le style guide (96×96, marge 4 px, trait
  #808080 coloriable, coins arrondis, flèches en chevron).
- Cohérence : ne pas passer `color:` en dur sur des icônes themed
  (`Main.qml:907`) — utiliser l'opacité 50 % pour l'état désactivé (règle du
  guide).
- `Pagemanagement` : appui long → **menu contextuel** (éditer/supprimer) et
  swipe leading négatif (`ListItemActions`) ; à terme drag & drop ; **clic
  droit = même menu sur desktop** (explicitement prévu par le guide — fort
  gain Ubuntu/Mint/Mageia). Suppression de page avec confirmation au format
  dialoges du guide (titre = nom de la page, bouton « Supprimer » en rouge
  sémantique, « Annuler » gris).

#### U7. Dialoges au format guide (app-layout/dialogs)
- Action principale en premier (haut en vertical), colorée sémantiquement
  (positive/negative/focus), secondaires grises ; libellés verbes ; pas deux
  boutons « principaux » colorés. Le dialog de désinstallation d'app
  (`Home.qml:597-672`) est le bon patron — l'étendre à la suppression de page
  et aux actions destructives des favoris.

#### U8. Feedback, erreurs, états vides
- Banner/inline d'erreur traduit sur les échecs de lancement
  (Libertine/app), au lieu de `console.log` (`Home.qml:509,519,638`).
- `ActivityIndicator` homogène sur Music/Videos/Picture comme sur
  Kodi/TvHeadend ; état « aucun résultat » de la recherche Home (aujourd'hui
  grille vide) ; `PullToRefresh` étendu là où un refresh a du sens.

#### U9. Icône d'application Suru (app-icon-design)
- Reprendre l'icône selon Suru : surface colorée contrastée + pictogramme
  plat « flottant », grille multiples de 4, ombre double du pictogramme
  (rgba(0,0,0,.1) offset 2 blur 1 % + rgba(0,0,0,.4) offset 4 blur 10 %),
  fold 1–10 % optionnel, détails minimaux ; livrer 128/256/512 px et vérifier
  la lisibilité à 24–48 px (tailles GNOME/Cinnamon desktop).

#### U10. Convergence et accessibilité (other-design-considerations)
- Barre de titre desktop : boutons 18×16 dp et poignées 3 dp
  (`Main.qml:1568-1670`) → porter à ~28-32 dp (clics souris précis mais
  ergonomiques) ; tiroir : textes gu(1) qui se tassent en paysage étroit —
  passer au palier small (1.5gu).
- Remplacer le `anchors.topMargin: units.gu(6)` recopié sous chaque header par
  un ancrage sur le header réel (fragile si hauteur change).
- `accessibleName`/`accessibleDescription` sur toutes les icônes-boutons ;
  voile/`Styles.dropshadow` sous le texte posé sur images utilisateur
  (fond d'accueil personnalisable).

### Priorités UX consolidées
| # | Action | Impact | Coût |
|---|--------|--------|------|
| 1 | Tiroir : binding réparé + accessible à l'install + bouton desktop | Fort | Faible |
| 2 | Unité `pointSize→pixelSize` (20 cas) + traduire « Back »/« add »/dialogue auth | Moyen+ | Très faible |
| 3 | Tokens de thème + suppression hex en dur (réglages d'abord) ; trancher dark-only vs thème clair | Fort | Moyen |
| 4 | Touch targets : recherche Home, libellé cliquable, Pagemanagement, sliders | Fort mobile | Moyen |
| 5 | Confirmation suppression de page + dialoges sémantiques | Fort perçu | Faible |
| 6 | Erreurs visibles (lancement/désinstallation) + ActivityIndicator homogènes | Fort perçu | Faible |
| 7 | Démélange Controls/Lomiri (préfixage systématique, Dialog ambigus) | Moyen | Moyen |
| 8 | Clic droit contextuel desktop (pages, favoris) | Fort desktop | Moyen |
| 9 | Icônes : go-previous/go-next dans Picture, cohérence themed/opacité | Faible | Très faible |
| 10 | Icône d'app Suru + accessibilité (accessibleName, lisibilité sur image) | Moyen | Faible |

---

## Mise en œuvre proposée (après accord, en mode agent)
1. Écrire `SECU.md` à la racine = Partie 1 (faits fichier:ligne, sévérités,
   recommandations, feuille de route, données personnelles) + mise à jour des
   statuts KNOWN_ISSUES §1 (tableau) ; renvoyer aux docs sans dupliquer.
2. Aucune correction de code sans feu vert séparé, point par point (AGENTS.md).
3. UX : branche dédiée ; priorités 1→2 immédiatement sans risque, puis 3+
   par petites MRs indépendantes ; chaque lot validé en `clickable desktop`
   puis sur appareil (le desktop ne valide ni confinement, ni modules, ni
   densités).

## Reste à valider (test réel obligatoire)
- UX : résolution réelle des types ambigus (`Dialog` Home/Pagemanagement,
  `ProgressBar` Rss) ; rendu des Sliders/Switch Controls sur la cible ; rendu
  en mode « clair » ; tailles effectives selon densité (`units.gu` suit
  pixelDensity) sur téléphone vs desktop.
- Desktop Ubuntu/Mint/Mageia : chemin home réel, sudo, disponibilité des
  modules QML legacy (KNOWN_ISSUES §3).
- Aucun build ni test exécuté **à la date de l'audit** : tout le contenu de la
  première partie est de l'analyse statique. Les sections datées qui suivent
  (« Lot courant », « Anomalie RPM », « Réglage Auto refresh », « Triage des
  rapports RPM ») rendent compte des builds et validations desktop réellement
  exécutés depuis, et de ce qui reste à valider sur l'appareil.

---

## Lot courant — en-tête unifié des pages (consignes mainteneur, 2026-12-02)

> Consignes ajoutées après le test desktop du lot Kodi/Notes. Elles remplacent
> l'approche « en-tête propre à certaines pages » et fixent la cible commune.

### Constat de départ
- 4 pages dessinent déjà un en-tête maison : **Kodi, TvGuide, TvHeadend,
  Notes** (nom de la page + icônes d'action).
- Les autres pages n'ont pas d'en-tête homogène ; plusieurs peignent un fond
  opaque (`#111111` : Kodi, Notes, TvGuide, TvHeadend, Videos) qui masque le
  fond du launcher.
- Une roue crantée **globale** (`contextGearButton`, `Main.qml`) doublait
  celle des en-têtes maison ; elle est masquée sur ces pages via l'opt-in
  `hasOwnHeaderSettings` (correctif temporaire, à remplacer par la cible
  ci-dessous).

### Cible
1. **Toutes les pages sauf Home** ont le même en-tête : nom de la page à
   gauche, rangée d'actions à droite.
2. La **roue crantée** est présente sur toutes les pages et **à la même
   position** ; elle ouvre la configuration de la page courante.
3. À **gauche de la roue crantée**, dans un ordre constant :
   - `+` pour l'ajout, si la page le permet ;
   - rafraîchir (`↻`), si pertinent : **Nextcloud, Nextcloud Calendar, Notes,
     TvGuide, TvHeadend, RSS** ;
   - `?` pour l'aide, si la page en propose une.
4. **Style unifié** entre toutes les pages : hauteur de barre, marges,
   espacements, tailles et couleurs d'icônes, typographie du titre, zones
   tactiles ≥ 9gu.
5. **Fond** : la barre d'en-tête et la fenêtre principale n'ont **aucun fond
   propre** ; elles laissent visible le fond configuré pour Home
   (`backgroundMode` : système / default / custom / couleur / none). Retirer
   les rectangles opaques des pages.
6. Lightbox **« Gérer les pages »** : ajouter une **roue crantée à gauche de
   la corbeille**, pour ouvrir directement les réglages de la page concernée.

### Décisions (2026-12-02)
- **En-tête centralisé dans `Main.qml`** : une seule instance, un seul style,
  un seul endroit à maintenir. Chaque page expose un petit contrat optionnel
  (titre + actions) ; sans contrat, l'en-tête affiche le titre déduit du nom
  de la page et la roue crantée. Les pages personnalisées restent compatibles.
  Le gain de ressources par rapport à un composant par page est marginal ;
  l'argument décisif est l'uniformité et la maintenance.
- **Fond identique à Home sur toutes les pages** : le fond global existant
  (image + `FastBlur` + voile `backgroundOpacity`) reste visible ; on retire
  les rectangles opaques des pages. Le mode `none` doit être un **vrai
  transparent** : ni couleur ni image, seulement le voile d'opacité et le
  flou configurés. Sur Ubuntu Touch la fenêtre reste opaque (contrainte
  plateforme) ; le transparent concerne le desktop. Limite technique : le
  flou ne peut porter que sur une image rendue par l'app ; flouter le bureau
  derrière la fenêtre dépend du compositeur et n'est pas portable.
- **Actions déplacées dans l'en-tête** (pas de doublon), dans l'ordre
  `+`, `↻`, `?`. Si une page n'a aucune configuration, afficher un message
  dans la page invitant à en ajouter une.
- **Home** : conserve son champ de recherche ; sa roue crantée occupe
  exactement la même position et la même taille que sur les autres pages.
- Pages sans `Settings.qml` (pages personnelles) : la roue crantée reste **à la
  même place** mais **grisée**, et son clic ouvre un message (`components/
  NoSettingsDialog.qml`) qui donne le chemin exact du fichier à créer ; la même
  roue existe dans la lightbox « Gérer les pages ». Masquer la roue ferait bouger
  les autres éléments et ne dirait pas à l'utilisateur comment corriger.

### Critères de recette (exigences mainteneur, 2026-12-02)
Chaque livraison de ce lot doit être vérifiée sur ces points, captures à
l'appui :
1. **Fonctionnel** : chaque action (roue, `+`, `↻`, `?`, navigation) fait ce
   qu'elle annonce ; états vide / chargement / erreur couverts.
2. **Style homogène** : aucune page ne diverge (fond, hauteur d'en-tête,
   marges, typographie, couleurs d'icônes).
3. **Alignement** : roue crantée et actions à la même position sur toutes les
   pages ; titres et icônes alignés.
4. **Aucune superposition** : en-tête / contenu / barre inférieure / modales
   ne se chevauchent pas, quelle que soit la taille.
5. **Accessibilité** : `Accessible.role`, `Accessible.name` et
   `Accessible.description` sur chaque action ; cibles tactiles ≥ 9gu ;
   contraste lisible sur le fond Home (wallpaper clair compris) ; navigation
   complète au clavier.
6. **Navigation clavier** : Tab / Shift-Tab parcourent l'en-tête puis le
   contenu, Entrée active, Échap ferme, focus visible (anneau) ; aucun piège
   de focus.
7. **Qualité de code** : hiérarchie claire, composants réutilisables,
   commentaires utiles, pas de duplication ni de code mort.
8. **Sécurité** : pas de nouvelle surface d'exécution, d'URL ou de secret ;
   les actions de page restent dans le contexte de la page ; entrées
   validées comme aujourd'hui.

### Réalisation du lot (2026-12-02, non commité)

Fichiers touchés : `qml/Main.qml` (en-tête partagé `pageHeader`, roue
`pageGearButton`, contrat de page, `pageHasSettings()` / `openPageSettings()`),
`qml/components/NoSettingsDialog.qml` (nouveau), `qml/components/PagesModal.qml`
(roue par ligne + `refreshPageSettings()`), 14 pages migrées vers le contrat et
sans fond opaque, `qml/pages/kodi/InstanceEditor.qml` (boutons sur deux lignes),
`qml/components/Clock.qml` (fond transparent).

Contrat de page (documenté ci-dessus) : `property string headerTitle` et
`property var headerActions` (`{ icon | text, name, action, enabled?,
activeColor? }`).

Ce qui a été vérifié **sur desktop** (`clickable desktop`, framework
`ubuntu-touch-24.04-1.x`, captures hors dépôt) :

- titre + actions + roue sur Home, Tasks, Notes (`+ ↻ ? ⚙`), Calendar, Clock,
  Music, RSS, Files, TvGuide, TvHeadend, Kodi, Nextcloud calendar, Nextcloud
  files : mêmes marges, même ligne, aucun doublon, aucune superposition ;
- alignement mesuré en pixels (boîte englobante de la roue identique Home /
  autre page : `18x17+25+19` sur les deux captures) ;
- clics réels (XTEST) sur la roue d'en-tête, sur la roue d'une ligne de la
  lightbox (→ page de réglages poussée), sur `↻`, sur `?`, sur les boutons des
  dialogues ;
- page personnalisée temporaire **sans** `Settings.qml` : roue grisée dans la
  lightbox **et** dans l'en-tête, dialogue « No configuration » avec le chemin
  attendu, puis suppression de la page et du fichier de test ;
- fonds : plus aucun rectangle opaque de page, le fond de Home traverse toutes
  les pages ;
- `qmllint` sans erreur sur les fichiers touchés ; journal desktop sans nouvelle
  erreur QML (seul bruit connu : `Picture.qml:165` PNG non supporté).

Non vérifiable dans cet environnement (à valider sur clavier réel / appareil) :

- **navigation clavier** : les événements clavier synthétiques (XTEST et
  XSendEvent) ne sont livrés à aucune fenêtre ici (`xev` : 0 `KeyPress`) ; le
  focus visible est implémenté (`components/FocusFrame.qml`) mais Tab / Entrée /
  Échap restent à tester ;
- rendu Lomiri réel (thème d'icônes du device, `Platform.isTouch`), tactile,
  rotation, Kodi réel ;
- un **segfault (exit 139)** observé une fois en fin de session après des glissés
  sur la barre du bas (`desktop-hdr5.log`), **non reproduit** ensuite avec les
  mêmes gestes ni avec des clics synthétiques ; aucune trace QML avant le crash.

Cible tactile de l'en-tête : `gu(5)` de large sur toute la hauteur réservée
(`gu(7)`, la `MouseArea` remonte jusqu'au bord de la fenêtre). Le `gu(9)` du
guide n'est pas atteignable pour quatre actions sur un écran de ~21 `gu` de
large ; rester à `gu(5)` est cohérent avec le reste de l'app (le standard
interne est `gu(4,5)`, cf. `docs/SETTINGS_UI.md`).

## Anomalie RPM n°2 — SIGSEGV « dernière page » : diagnostic et correctif (déc. 2026)

**Correction d'une note précédente** : le segfault observé en fin de session
(`desktop-hdr5.log`, puis « non reproduit ») n'a rien à voir avec Kodi ni avec
la barre du bas. Le mainteneur précise qu'il survient **en atteignant la
dernière page**, par glissement gauche/droite ou au clavier.

**Cause (prouvée dans le code et par cores).** Les icônes personnalisées de
`Home.qml` créent des `AppInfo` **possédés par QML** (Repeater/Loader) et les
poussent dans l'inventaire C++ (`AppHandler.appsinfo.push(customButton)`).
`AppHandler` les traite comme siennes : `reload()`, `clear_appinfo()` et
`permaFilter()` font `qDeleteAll`/`delete` sur ces objets →

- suppression d'une icône perso, reprise en main de Home (`refreshHomePage()`,
  pull-to-refresh, `Terminalaccess.onFinished`), et surtout **incubation
  asynchrone du clone circulaire de Home** (page adjacente quand on atteint la
  dernière page) : la liste garde des pointeurs **fous** que `permaFilter()`,
  `reloadFav()` et `sort()` déréférencent → SIGSEGV ;
- chemin inverse : le C++ détruit des objets QML encore vivants.

Les 4 cores du RPM 2.5.0-25 ont la même signature
(`permaFilter` → `AppInfo::haveProp` → `QMap::contains`, variante
`QmlListWrapper::virtualGet`) ; le `qml/` du RPM est identique à l'arbre → le
bug est bien dans la branche courante, pas une régression de version.

**Reproduction desktop (avant correctif)** : clé `customIcon` injectée dans le
conf Qt.labs.Settings (`toolKit/profile/seed-customicon.py`, icône + action
`terminal:///echo bonjour`) + timer temporaire dans `Home.qml` qui rejoue la
suppression d'icône puis les appels du cycle de Home. Core obtenu :
`AppInfo::getProp` ← `AppHandler::reloadFav` ← signal `appinfoChanged` — même
famille que les cores du RPM.

**Correctif** (`plugins/AppHandler`, contenu dans le plugin, aucun changement
QML) : règle de propriété explicite.

- `adoptBorrowed()` : les entrées poussées depuis QML (`append_appinfo`) sont
  rangées dans `_qmlOwned` et un hook `QObject::destroyed` les retire des trois
  listes dès que QML les détruit (sans `delete`, sans `emit` : émettre pendant
  la destruction exécuterait des liaisons sur un objet en cours de mort) ;
- `releaseApp()` : oublie l'entrée si QML la possède, sinon la détruit ;
  `releaseAll()` copie la liste avant de la vider (le hook `destroyed` modifie
  les listes vivantes) ;
- `reload()`, `clear_appinfo()`, `permaFilter()` passent par ces deux
  fonctions ; `reload()` relâche aussi `_hideByFilter` (fuite : ces pointeurs
  n'étaient jamais libérés) et remet `_filtering` à false ;
- `at_appinfo`/`at_fav_appinfo` vérifient l'index (une liaison QML peut évaluer
  un indice devenu faux après un retrait).

Les trois listes sont des **partitions disjointes** des mêmes objets
(`reloadFav`, `tempFilter`, `resetTempFilter` les déplacent) : pas de double
libération dans `reload()`.

**Validation A/B (desktop, `clickable desktop`, framework 24.04-1.x)** :

- sans correctif, même seed, mêmes timers → **SIGSEGV** (core 537033, pile
  `AppInfo::getProp` ← `reloadFav`) ;
- avec correctif, même seed, mêmes timers → journal complet
  « remove custom icon » → « permaFilter + sort » → « survécu », application
  vivante, inventaire et favoris intacts, icône bien retirée du conf ;
- avec correctif, **scénario du mainteneur** : seed + 42 changements de page
  (1re → dernière, franchissement de la frontière circulaire, retours) →
  aucune chute, aucune erreur QML nouvelle ;
- `cmake --build` du plugin seul (image Docker `amd64-ut24.04-1.x`) : vert,
  sans avertissement, sur la base `HEAD` et sur le correctif.

Reste à valider **sur l'appareil** avec un RPM reconstruit : la suppression du
crash in situ (le banc desktop prouve le mécanisme, pas l'environnement).

**Suivi (non bloquant, non corrigé)** : pendant la vie du clone de Home, celui-ci
pousse ses propres copies des icônes perso dans l'inventaire partagé → doublons
visibles dans la recherche jusqu'à la destruction du clone (le hook `destroyed`
les retire alors proprement). À traiter avec la pagination si le doublon gêne.

## Icône par défaut d'une page sans icône (déc. 2026)

Demande du mainteneur : une page personnalisée est sensée fournir une icône,
mais quand elle n'en a aucune, il faut un repli (un « ? »).

**État du code avant** : `Main.qml::pageIcon()` renvoyait `page.icon` sans
vérifier le fichier, puis `pages/<nom>/assets/icon.svg` ; pour une page
personnalisée sans `assets/icon.svg`, les deux chemins sont inexistants →
**emplacement vide** dans la barre du bas et la modale, plus des
`Cannot open: file:///…/.launchermodular/pages/<nom>/assets/icon.svg` dans le
journal. `Pagemanagement.qml` cherchait même les pages personnelles sous
`pages/` (chemin embarqué) au lieu de `~/.launchermodular/pages/`.

**Choix : résolution à l'affichage, pas à l'ajout.** Rien n'est réécrit dans
`settings.page` ; si l'auteur de la page dépose plus tard une icône, elle est
utilisée sans toucher à la configuration.

- asset `assets/default-page-icon.svg` : 96×96, une seule couleur plate
  (`#808080`), cercle + point d'interrogation **en tracé** (QtSvg ne rend pas
  `<text>`), gabarit des icônes de page embarquées ;
- `Main.qml` : `defaultPageIcon`, `pageIconExists()` (via
  `Terminalaccess.fileExists`, un `QFile::exists` — `Qt.file` est `undefined`
  dans ce moteur) et `pageIcon()` qui enchaîne `icon` → icône du dossier de la
  page → « ? » ; les deux gardes `index` hors plage de la barre du bas pointent
  maintenant sur la même icône ;
- `components/PagesModal.qml` : `iconUrl()` vide → « ? », ligne « pages
  disponibles » passée par `pageIcon()` ;
- `Pagemanagement.qml` : les deux listes passent par `pageIcon()`, la liste des
  pages personnelles avec le bon dossier.

**Vérifications (desktop, captures `/tmp/icon-*.png`)** : `qmllint` sans
nouvelle erreur ; journal sans `TypeError` ni `Cannot open` ; modale « Gérer
les pages » → la page personnelle ajoutée `Noconfig` et la page personnelle non
ajoutée `Noicon2` affichent toutes deux le « ? » ; la barre du bas affiche le
« ? » pour l'onglet de `Noconfig` ; aucune régression des autres icônes (toutes
les pages embarquées ont leur `icon.svg`, vérifié par boucle).

**Reste** : `Noicon2.qml` (et `Noconfig.qml`, page de test antérieure) traînent
dans `~/.clickable/home/.launchermodular/pages/` — `rm` est refusé ici, à
supprimer à la main.

## Crash restant quand on maintient une fleche (dec. 2026)

Signale apres le RPM `2.5.0-26` : plus de crash au changement de page, mais un
crash quand on **maintient** une fleche de direction. Deux cores (651193,
661636) a la meme signature, dans un module Qt, plus dans AppHandler :

```
#0-#1  libqmlxmllistmodelplugin.so   qmlContext(this) -> QQmlContext::engine() -> lecture a engine+0x10 (engine = NULL)
#2-#4  libQt5Qml.so                  appel d'une methode JavaScript depuis le plugin
#11    libqmlxmllistmodelplugin.so   beginInsertRows/endInsertRows -> QQuickXmlListModel::replyFinished()
#12+   QObject::event / boucle d'evenements
```

Le desassemblage du plugin embarque (`/opt/launchermodular/usr/qml/QtQuick/XmlListModel/`)
montre la sequence `qmlContext` → `engine()` → `mov 0x10(%rax),%rcx` **sans test
du NULL** : une reponse reseau est traitee par un `XmlListModel` dont le contexte
QML est mort. Le plugin est Qt 5.15.13, identique dans l'AppImage, le RPM et le
desktop : rien ne peut etre corrige dans Qt ici.

**Ou est la fenetre de course** : `qml/Main.qml` charge les pages avec
`Loader { active: displayDistance <= 1 || keepAlive }`, donc maintenir une fleche
detruit et recree les pages voisines en boucle pendant que leurs requetes sont en
vol. Trois pages consomment `XmlListModel` : RSS (le plus expose : `RssChannel`
et `RssChannelItems` crees avec `createObject(null)`, puis `get()` et
`destroy()` dans `statusChanged`), le widget meteo et le guide TV.

**Ce qui est verifie** : la fenetre est reellement atteignable. Une page de test
(hors depot) avec un modele orphelin pointant vers un faux flux local montrait
`status 2 (Loading)` puis « page detruite », et le serveur voyait les connexions
abandonnees pendant l'attente. **Ce qui n'est pas verifie** : le plantage du
plugin lui-meme, non reproduit sur ce profil desktop — la condition exacte qui
laisse le modele survivre a son contexte n'est pas etablie.

**Piste de correctif cote appli** (a valider sur l'appareil ou avec un profil qui
plante) : couper les telechargements avant que l'objet ne meure (`source = ""`,
garder les modeles crees dans une liste videe dans `Component.onDestruction`) et
ne plus appeler `get()`/`destroy()` depuis `statusChanged`. Consigne dans
`docs/KNOWN_ISSUES.md` §2.8. Contournement pour l'utilisateur : taper la fleche
au lieu de la maintenir, ou retirer la page RSS et le widget meteo.

### Resolve (dec. 2026 au soir)

Le signal du mainteneur est decisive : sans la page RSS ni le widget meteo,
plus de crash. Le mecanisme est donc bien un `XmlListModel` dont la reponse
arrive apres la mort du contexte : les modeles de `qml/pages/Rss.qml` sont les
seuls crees **sans parent** (`createObject(null)`), donc ils ne meurent pas avec
la page, et leur gestionnaire `statusChanged` les reference — le duo ne survit
que jusqu'au prochain ramasse-miettes. Les modeles declares en dur (meteo,
guide TV) sont enfants de l'element et meurent avec lui : rien a changer de ce
cote-la.

Correctif applique dans `qml/pages/Rss.qml` : chaque modele cree est enregistre
dans `openModels` et libere par `releaseModel()`, qui **coupe la requete avant**
de detruire (`source` et `xml` a `""`) et refuse d'agir deux fois sur le meme
modele ; `Component.onDestruction` libere ce qui trainerait encore, pendant que
le contexte est vivant. Verifie en desktop : la page affiche toujours les
articles d'un flux (15 articles d'un flux local), `qmllint` propre. Non verifie
: le plantage du module Qt n'a jamais ete reproduit ici (faux flux repondant
apres 5 s, quatre pages RSS forcees, minuteur de changement de page toutes les
350 ms — aucune base de core). A valider sur l'appareil, RSS configure, fleche
maintenue.

Trouve au passage, consignee dans `docs/KNOWN_ISSUES.md` §2.4 : `feedCacheTimeout`
est lu dans `Rss.qml` sans etre declare dans le bloc `Settings` de `Main.qml`
(erreur verifiee en desktop : « Cannot assign to non-existent property »). La
duree de validite du cache vaut donc `NaN`, le cache n'est jamais juge frais, et
chaque visite de la page re-telecharge tous les flux — ce qui multipliait
l'exposition au crash.

### Reglage « Auto refresh » de la page News feeds (dec. 2026)

Demande du mainteneur : un switch « Auto refresh » sur on par defaut, donnant
acces a une frequence de rafraichissement reglee sur 15 mn ; frequence sans
effet quand le switch est off (rafraichissement alors uniquement manuel) ;
accessibilite soignee.

- `qml/Main.qml`, bloc `Settings` : `rssAutoRefresh` (true) et
  `rssRefreshMinutes` (15). `feedCacheTimeout` (jamais declare, lu `NaN`) est
  remplace : la fenetre de cache suit desormais ces deux reglages.
- `qml/pages/Rss.qml` : minuteur **one-shot** `autoRefreshTimer`, rearme par
  `scheduleAutoRefresh()` (un minuteur `repeat` avec `running` lie n'aurait pas
  supporte les `restart()` successifs). Il ne tourne que page visible et avec au
  moins un flux ; rearme a l'arrivee des articles, a l'affichage de la page, et
  apres chaque relecture demandee a la main.
- `qml/pages/rss/Settings.qml` : migree vers `SettingsPage`/`SettingsSection`/
  `SettingsCard`, section « Refresh » (Interrupteur + `ItemSelector` 5/15/30/60
  min). Accessibilite : `Accessible.name`/`description`, `activeFocusOnTab`,
  cible `gu(4.5)`, frequence grisee **et** `enabled: false` quand le switch est
  off, effet ecrit en toutes lettres.

Verifie en desktop (flux local `127.0.0.1:8043`, hors reseau exterieur) : page
et reglages affiches, switch ecrit `rssAutoRefresh` dans le profil et active/
desactive la frequence, selecteur ouvert avec la valeur courante cochee, minuteur
parti a l'intervalle regle (60 s avec 1 min) et declenchant le rechargement ;
`tools/debug/qml-compile-check.sh` propre sur `Main.qml`, `pages/Rss.qml`,
`pages/rss/Settings.qml`. Le fetch reseau n'est **observable en desktop** qu'en
neutralisant la garde « hors-ligne » de `updateFeed()` : `Lomiri.Connectivity`
annonce `Offline` dans le conteneur (`toolKit/docs/DEBUG_README.md` §7). Reste a valider sur
l'appareil : fetch reel et choix de la frequence au tactile dans le popup de
liste.

### Triage des rapports RPM du mainteneur (dec. 2026)

- **Segfault avec « `FavoriteApp.qml:87` … Cannot open:
  file:///home/<user>/.local/share/idea/bin/idea.svg »** : **non reproduit ici**.
  Deux favoris dont les fichiers d'icone n'existent pas (`idea.svg` et un chemin
  invente) ne donnent que des avertissements `QQuickImage`, sans core, sur
  plusieurs demarrages. L'icone introuvable n'est donc pas la cause : la
  signature du crash des RPM 2.5.0-25 est celle d'`AppInfo` dangling
  (`docs/KNOWN_ISSUES.md` §2.5), corrige dans `plugins/AppHandler` et inclus
  dans le RPM 2.5.0-25/26 — demander un test avec le paquet reconstruit.
  Change cote UI : `qml/widgets/FavoriteApp.qml` affiche desormais l'icone
  neutre `assets/placeholder-app-icon.svg` quand le fichier de l'icone a disparu
  (verifie en desktop : tuiles IDEA/Editor avec l'icône neutre, plus aucun
  « Cannot open » dans le journal) et nomme le fichier illisible dans le journal.
- **Fond d'ecran par defaut « non applique »** : le mode est bien applique
  (verifie avec une sonde : `Image` en `Ready` sur
  `build/.../install/assets/wallpaper.png`, `mode=default`). Ce qui le rend
  meconnaissable, c'est la couche sombre par dessus (`backgroundOpacity` 0,7 de
  noir par defaut) : deux captures, avec et sans fond, ne different en moyenne
  que de 0 sur la zone de fond. Diagnostic dans `docs/SETTINGS_UI.md`
  (« Known limitation »). **Corrige par un indice** (accord du mainteneur,
  dec. 2026) : sous les trois modes du selecteur de fond
  (`qml/pages/home/SelectBackgroundPage.qml`), une ligne explique qu'une couche
  de couleur est posee sur le fond et nomme le reglage « Overlay opacity » ;
  elle est masquee en modes `none` et `color`, et placee dans `fixedOptions`
  pour que la liste de fichiers continue de se dimensionner sur sa hauteur.
  Verifie en desktop (`cap-bg-picker-hint.png`). Le reglage `backgroundOpacity`
  n'est pas ecrit : il appartient a l'utilisateur.
- **Louve absente des barres de recherche** : **corrige** (dec. 2026, apres
  accord du mainteneur). Un nom inconnu du theme ne dessine rien et ne dit rien
  : le champ parait vide. Nouveau composant `qml/components/ThemedIcon.qml` :
  il interroge le theme comme un `Icon` (le nom est conserve tant que la reponse
  n'est pas une erreur) et bascule sur un fichier embarque en cas d'erreur.
  `assets/find.svg` et `assets/edit-clear.svg` (dessines en `#808080`, la
  couleur cle de la colorisation Lomiri, donc corrects aussi avec `Icon::color`) ;
  `Home.qml`, `Folders.qml`, `Music.qml`, `Videos.qml` utilisent `themeName` au
  lieu de `name`.
  Verifie en desktop : (1) theme disponible => nom conserve,
  `themeAvailable=true`, rendu inchange ; (2) nom absent =>
  `themeAvailable=false`, `name` vide, `source` sur l'asset, et capture de Home
  avec `themeName: "zz-bogus-test"` + `fallbackAsset: "find"` : la loupe reste
  dessinee (zone de 18x18 px differente de celle du theme) ; (3) `fallbackAsset`
  vide => rien d'affiche, pas d'erreur. Limite assumée : une cinquantaine
  d'autres noms dependent toujours du theme (un glyph a embarquer par nom) ;
  `toolkit_chevron-ltr_1gu`, signale sur la meme machine, est demande par Lomiri
  Components lui-meme, hors de portee de l'application.
- **Decalage entre le commit `47f8d74` et son message** : le commit nomme
  « Correction visibilite loupe » alors que son contenu est le repli d'icone
  des favoris (`qml/widgets/FavoriteApp.qml`, 15 lignes). Signale au
  mainteneur, qui a demande de corriger reellement la loupe avant le RPM :
  voir la ligne ci-dessus. L'historique n'est pas reecrit sans accord, donc le
  message reste inexact et le journal du RPM 2.5.0-27 enonce les deux points
  separement.
- **`qt.qpa.plugin: Could not find the Qt platform plugin "wayland"`** :
  a caracteriser (presence ou non du plugin wayland, et fait que l'app vise X11
  via le `.desktop`). Consigne, pas encore instruite.

## Retour du mainteneur sur 2.5.0-27 (dec. 2026 au soir)

Le RPM 2.5.0-27 a ete construit par le mainteneur avec la recette de `README.md`
(« Building the desktop packages ») et teste sur son bureau. Deux points restent
ouverts, cinq lignes de log ont ete signalees.

- **Fond d'ecran par defaut « non applique » : confirme, et l'indice ne suffit
  pas.** Mesure des 4-5 dec. (desktop, fenetre 960 x 1017, meme profil, captures
  de la frame entiere) : « fond par defaut avec la couche a 0,7 » contre « aucun
  fond » = **227 pixels differents sur 976 320** ; la meme capture avec la couche
  a 0 peind l'oeuvre violette/orange sur toute la page (`cap-wp-mode-default.png`,
  `cap-wp-mode-none.png`, `cap-wp-default-overlay0.png`). Le PNG moyenne
  140/45/80 ; a 30 % cela fait 42/13/24, un prune quasi noir. Le mode est donc
  applique, l'image chargee (aucune erreur dans les logs du mainteneur ni ici),
  et le rendu indiscernable. **Decision attendue** : baisser la couche au moment
  ou un fond est choisi, ne pas popper pour laisser le curseur sous le doigt, ou
  ne plus peindre la couche quand une image est choisie. Diagnostic complet dans
  `docs/SETTINGS_UI.md`.
- **Horloge et meteo pixellisees : corrige** (commit « Netter l'horloge et
  retablir la resolution reelle des icones »). Mesure des bords du cadran :
  76 pixels de gris intermediate avant, 426 apres (et 420 pixels blanc plein
  avant, 16 apres) — les contours n'etaient plus que du tout-ou-rien. Cause :
  `Image.smooth` par defaut a `false` sur des reduction fortes (cadran 600 px,
  aiguilles 10 x 300 px), et `sourceSize` pose sur la taille logique au lieu des
  pixels. La meteo n'est pas instantiee en desktop sans ville configuree : son
  correctif est compile, pas encore vu a l'ecran.
- **Bruit de log attendu, sans effet visible** :
  * `image://theme/toolkit_chevron-rtl_1gu` et `-ltr_1gu` : demande par Lomiri
    Components, pas par le launcher (aucune occurrence dans le depot) — hors de
    portee de l'application ;
  * `image://theme/find` en deux exemplaires (`Icon.qml:115` puis
    `ThemedIcon.qml:42`) : c'est la sonde de `ThemedIcon` qui repond erreur puis
    bascule sur l'asset embarque. Le glyph s'affiche (la loupe n'est plus
    signalee) ; faire taire la ligne reviendrait a ne plus interroger le theme ;
  * `could not retrieve client config: "The name com.lomiri.Thumbnailer was not
    provided by any .service files"` : emis a l'import de `Lomiri.Thumbnailer
    0.1`, absent d'une session desktop. L'app ne demande `image://thumbnailer/`
    que quand `Platform.isTouch` est vrai (`qml/pages/Picture.qml` l. 23-31) et
    lit le fichier sinon ;
  * `libpng warning: iCCP: known incorrect sRGB profile` : aucun PNG charge par
    l'application n'est en cause (les trois `assets/samples/*.png` qui portent un
    ICC ne sont references par aucun QML) ; la ligne vient d'une image
    exterieure, icones du systeme ou fond du bureau. Sans effet ;
  * `QQuickImage: Cannot open: file:///home/<user>/.local/share/idea/bin/idea.svg`
    : favori pointant un fichier supprime. La tuile affiche le repli depuis
    `47f8d74` et le log nomme le fichier manquant, ce qui est le comportement
    voulu. Ce favori fictif reste dans le profil du conteneur de test.
- **Crash « fleche maintenue »** : le rapport 2.5.0-27 ne signale plus de crash.
  Aucun core n'a ete produit ici sur 2.5.0-26 ni 2.5.0-27 ; a retester sur
  l'appareil.

### Reponses du 5 dec. et livraison « Appearance » (dans 2.5.0-28)

Les trois choix demandes au mainteneur sont arrives et sont livres sur la page
Home Settings (detail dans `docs/UX_ROADMAP.md` §7 et la section « The
Appearance card » de `docs/SETTINGS_UI.md`) :

- **Aperçu dynamique** en tete de l'encadre : fond + opacite de l'image +
  flou (mis a l'echelle) + couche + style d'icônes + couleur du texte, peints
  en direct ; les curseurs agissent aussi sur les pages reelles.
- **Reset appearance** : `backgroundMode=default`, `backgroundImageOpacity =
  0.75`, `backgroundBlur = 50`, `backgroundOpacity = 0.1`, sortie du mode
  clair ; valeurs rappelées sous le bouton.
- **Mode clair/sombre** : `backgroundOverlayLight` (déclarée dans le bloc
  `Settings`, règle 1) + propriété `launchermodular.backgroundOverlayColor`
  utilisée par le fond de `Main.qml`, l'aperçu et `Pagemanagement.qml` ; le
  switch fait suivre `settings.textColor`.
- Au passage, **vrai bug trouvé** : `backgroundImageSource` renvoyait une
  chaîne relative (`../assets/wallpaper.png`), résolue par chaque `Image`
  contre SON fichier — l'aperçu, trois répertoires plus bas, restait noir.
  La propriété renvoie maintenant `Qt.resolvedUrl(...)` (URL absolue).

Vérifié desktop par vrais clics XTEST (le pointeur est téléporté dans la
fenêtre, outil `xclick2.py` hors dépôt) : l'aperçu rend le fond par défaut
flouté (`cap-prev-3.png`) ; « Light overlay » écrit `backgroundOverlayLight =
true` et `textColor = #111111`, la Home passe en couche claire lisible
(`cap-light-home.png`) ; « Reset appearance » remis blur 32 → 50, mode clair →
faux, textColor → #FFFFFF (`cap-prev-10.png`). Limites : les pages au texte
blanc codé en dur (~160 occurrences) ne suivent pas encore le mode clair ;
tactile, rotation et densité réelle restent à valider sur l'appareil.

Outil de test : la molette (`toolKit/x11/xact.py wheel`) atteint la `Flickable` et les
curseurs mais pas les `Button`/`Switch` ; XTEST après téléportation du pointeur
les atteint (variante personnelle du script, hors dépôt). Un clic « à l'aveugle »
sans téléportation ne fait rien et ne doit plus être interprété comme une
régression.

### Deuxieme iteration « Appearance » (retour utilisateur, 5 dec. au soir)

Demande : l'aperçu ne doit pas etre un simple encadre — la section entiere,
et donc le fond des sliders eux-memes, doit porter les reglages (sur petit
ecran d'smartphone, l'apercu est hors ecran pendant qu'on agit sur un curseur).
Et question : comment la couleur de police suit-elle le fond ?

- Toute la carte Appearance porte desormais la pile de fond (fond d'ecran +
  opacite + flou a l'echelle de la carte + couche), via un Rectangle recalé
  sur la SettingsCard dans `Component.onCompleted` (declare avec
  `anchors.fill` en meme temps que `parent:`, l'ancrage echoue et la page ne
  se charge plus — erreur vue en journal). La rangee « Preview » ne garde que
  les tuiles et le nom (style d'icônes + couleur du texte).
- Nouvelle propriete `launchermodular.backgroundTextColor` : luminance de la
  couche ponderee par son opacite (> 0,28 → texte #111111, sinon #FFFFFF).
  Les 11 libellés de la carte passent sur `appearanceInk`/`appearanceInkDim`.
  Mesure desktop : couche claire a 0,55 → carte pastel a texte sombre ;
  retour au reset (couche 0,10) → carte sombre a texte blanc.
- Le clic utilisateur casse le binding `checked` du Switch : le reset remet
  donc `overlayLightSwitch.checked = false` imperativement (verifie : apres
  reset, switch gris et reglage false).
- Reponse ecrite a la question police : deux mecanismes coexistent —
  `settings.textColor` (persiste, bascule avec le mode clair, lu par les
  widgets) et `backgroundTextColor` (derivé, utilise par la carte vivante).
  Les pages au blanc codé en dur (~160 occurrences, 43 fichiers) ne suivent
  pas : c'est ce qui rend certaines pages peu lisibles en mode clair ; leur
  migration vers `backgroundTextColor` est le chantier restant, a lancer
  apres accord sur le perimetre.

### Fusion des reglages d'opacite (retour utilisateur, 5 dec.)

Question : « si je choisis une couleur, le wallpaper opacity n'est plus
modifiable ; quelle difference entre wallpaper opacity et background opacity ?
sinon conserver uniquement background opacity ».

- Reponse : les deux ont un sens avec une image (opacite de la photo puis
  voile au-dessus) ; en mode couleur unie la photo a disparu et un seul
  reglage suffit — c'est deja le cas dans le rendu de Main.qml (le rectangle
  de couche peint la couleur de la palette a `backgroundOpacity`).
- Applique dans la carte : plus aucun curseur `enabled: false`. En mode
  couleur, un seul curseur « Colour opacity » qui ecrit `backgroundOpacity`
  (l'ancien troisieme curseur, doublon sur la meme valeur, est masque) ; le
  flou est masque quand il n'y a rien a flouter (couleur unie, pas de fond) ;
  une legende grise sous les curseurs explique « Wallpaper opacity fades the
  picture itself, overlay opacity the colour layer above it ».
- Le reset ne touche plus `backgroundImageOpacity` : sa valeur declaree est
  1,0 (photo pleine, la couche seule gere la lisibilite) et le texte du
  bouton ne promet plus « 75 % ». Les profils existants gardent leur reglage.
- Main.qml : commentaire sur le role de chaque opacite dans le bloc Settings ;
  le rendu etait deja correct (image masquee en mode couleur).

### Barre du bas et barre de lecture (demandes utilisateur, 5 dec.)

1) « L'icone de la page courante devrait etre centree dans la barre du bas. »
- Le `PageIndicator` (QtQuick Controls 2, import Main.qml) disposait toute sa
  rangee centree : l'icone courante des dernieres pages tombait a droite, sous
  le bouton trois points.
- Corrige dans `Main.qml` : `padding: 0` + `transform: Translate` qui decale
  la rangee de `currentIndex * (delegateWidth + spacing) + delegateWidth/2`
  depuis le centre, donc l'icone courante est sur l'axe de la barre et les
  voisines glissent de part et d'autre (animation 150 ms). Le delegate
  reprend sa largeur via `indicator.delegateWidth` pour que le calcul reste
  juste. Les bouts peuvent toujours passer sous le bouton trois points
  opaque : seule l'icone courante compte et elle est centree.
2) « Sur la page musique, la barre de player n'est pas colleee a la bordure
   orange du bas. » (probleme n° 12 du registre)
- Cause : la zone de page s'arrete deja au haut de la barre
  (`background.bottom = bottomBarLayout.top`) ; `MusicPlayer.qml` ajoutait
  `bottomMargin: bottomBarHeight` par-dessus → bande vide de gu(5) au-dessus
  de la bordure orange. L'hypothese §1.C (plein écran seulement) etait
  fausse ; le commentaire du fichier (« barre peinte par-dessus les pages »)
  etait obsolete.
- Corrige : marge supprimee (collée a la bordure barre visible, en bas de
  fenetre en plein écran). Commentaire de `bottomBarHeight` mis a jour ;
  KNOWN_ISSUES n° 12 et UX_ROADMAP §1.C marqués corrigés (validation appareil
  a faire).
- Test desktop prepare : `test-tone.wav` (isine 440 Hz, 3 s) depose dans
  `~/.clickable/home/Music` pour rendre le joueur visible.
