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
