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
- Aucun build ni test exécuté à ce jour — tout le contenu ci-dessus est de
  l'analyse statique.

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
`ubuntu-touch-24.04-1.x`, captures dans `/home/david/tmp/opencode/`) :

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
