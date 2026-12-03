# Travail sombre / clair — état des lieux et plan page par page

Statut : **plan de travail** (aucune migration faite). Document créé à la
demande du mainteneur : corriger l'illisible sans basculer l'application en
clair, mais préparer le travail pour que les deux thèmes fonctionnent en
gardant chaque champ visible.

Dernière mise à jour : branche `ergonomie`, après le lot « barres d'entrée
harmonisées » (champs de recherche, barre de lecture Musique, boutons TV).

## 1. Pourquoi l'application est épinglée en sombre

- `qml/Main.qml` (déclaration `MainView`) force `backgroundColor: "#000000"`
  (lignes 33-34). Lomiri en déduit un thème sombre et `Theme.name` reste
  `SuruDark` ; aucun mécanisme (variable d'environnement, dconf) ne permet
  aujourd'hui de tester le clair autrement qu'en patchant localement cette
  couleur ou en posant un `theme: ThemeSettings { name:
  "Lomiri.Components.Themes.Ambiance" }` sur un composant.
- `launchermodular.settings.textColor` est déclaré `'#FFFFFF'` dans le bloc
  `Settings` de `Main.qml` et **jamais réaffecté** : c'est un blanc permanent,
  utilisé ~95 fois comme « couleur du texte ». Il jouera le rôle de jeton de
  texte de premier plan le jour où il suivra le thème.
- Les dialogue/fenêtres Lomiri (`Dialog`, `Page`) peignent leur fond avec la
  palette du thème. Épinglés en sombre, ils acceptent le texte blanc codé en
  dur ; en clair, tout `#FFFFFF` posé sur leur surface devient invisible.

## 2. Ce qui a déjà été corrigé (lot « barres » et suites)

Ces corrections visent la lisibilité **sans** dépendre du thème, ou posent un
jeton unique à rebaptiser plus tard :

| Correction | Fichier | Effet pour le futur thème clair |
|---|---|---|
| Champs « Créer une Icône » : `TextField` brut (style clair) → `LauncherTextField` (surface sombre assumée) + retrait des `<font color>` des chaînes | `qml/Main.qml` (dialogue `customIconDialogue`) | Le champ reste lisible dans les deux thèmes (sa surface est peinte par le composant) |
| Liste des types (`modelCustom`) : plus de HTML/couleur injectés, délégué peint par le thème | `qml/Main.qml` | Suit le thème automatiquement |
| Barres d'entrée (recherche Home/Todo/Folders/Music/Videos/Playlists) : lavis translucide `settings.backgroundColor` à 0.3, rayon et hauteur communs, placeholder via `entryBarPlaceholderColor` | `qml/Main.qml` (propriétés `entryBar*`) + pages | Un seul endroit à décliner par thème ; **attention** : lavis blanc à 0.3 sur fond clair enterre le placeholder gris |
| Barre de lecture Musique et boutons TV guide : fond `#111111`/`#1A1A1A` opaque → lavis `settings.backgroundColor` 0.3 | `qml/pages/music/MusicPlayer.qml`, `qml/pages/TvGuide.qml` | Même remarque que ci-dessus |
| Messages d'état vides / non configurés : composant unique `qml/components/EmptyStateMessage.qml` (centré, `settings.textColor`), utilisé par TvHeadend, Kodi, Folders, Music, Videos, Todo, Calendar, NextcloudFolders | voir les pages | Déjà prêt pour le clair si `settings.textColor` suit le thème |
| Champs mot de passe : composant `qml/components/PasswordReveal.qml` (« œil », SVG local `qml/assets/eye*.svg`) sur les 5 champs + clé API météo non concernée | Home (sudo), Kodi, Nextcloud dossiers/agenda, TVHeadend | Les SVG sont blancs : prévoir une variante ou une teinture (`layer.effect`/couleur) pour le clair |

## 3. Inventaire chiffré de la dette couleur

- **528 couleurs hex + 10 hex alpha codées en dur dans 68 fichiers QML.**
- Occurrences principales : `#FFFFFF` ×212, `#E95420` ×98 (orange UBports,
  ok dans les deux thèmes), `#AEA79F` ×74 (gris « warmGrey », déprécié),
  `#111111` ×43, `#0E8420` ×25 (vert « aubergine/vert »), `#1A1A1A` ×12.
- `Theme.palette` n'est utilisé qu'à **29 endroits dans 9 fichiers** seulement.

### Mapping rôle → jeton recommandé

| Couleur en dur | Rôle réel | Jeton cible |
|---|---|---|
| `#FFFFFF` (texte) | texte principal | `launchermodular.settings.textColor` (à rendre thème-dépendant) ou `Theme.palette.normal.backgroundText` |
| `#FFFFFF` (fond) | surface | à remplacer par `Theme.palette.normal.background` ou la surface du thème |
| `#AEA79F` | texte secondaire | `Theme.palette.normal.overlaySecondaryText` (warmGrey est déprécié) |
| `#111111`, `#1A1A1A` | surfaces sombres, barres | jeton de surface (ex. propriété `launchermodular.surfaceColor` dérivée du thème) |
| `#E95420` | accent | garder (lisible sur sombre et clair) ; en jeton `accentColor` si centralisation |
| `#0E8420` / `#ED3146` | positif / négatif | `Theme.palette.normal.positive` / `negative` (via `SemanticColor`) |
| `#33FFFFFF`, `#4DFFFFFF`, `#E61A1A1A`, `#26E95420` | traits/lavis alpha | déclinaisons du jeton de surface, à définir avec le thème |

Approche recommandée : introduire **une petite palette de jetons** au niveau
de `Main.qml` (`launchermodular.textColor`, `secondaryTextColor`,
`surfaceColor`, `accentColor`, …) initialisés depuis `Theme.palette`, et
réécrire les fichiers vers ces jetons page par page. Éviter de brancher
chaque Label directement sur `Theme.palette` : les jetons gardent un point
unique de réglage et permettent des contrastes corrigés à un seul endroit.

## 4. Plan page par page

Priorités : P1 = illisible ou quasi en clair ; P2 = incohérences visibles
(champ invisible, lavis qui disparaît) ; P3 = cosmétique.

### 4.1 Cadres partagés (à faire en premier — tout le reste les utilise)

| Fichier | Travail | Priorité |
|---|---|---|
| `qml/Main.qml` | Déclarer les jetons (texte, texte secondaire, surface, bordure, lavis barres) dérivés de `Theme.palette` ; rendre `settings.textColor` thème-dépendant **sans migration** (valeur par défaut calculée, l'utilisateur garde la main si elle est personnalisée) ; décliner `entryBar*` ; fond global `backgroundColor: "#000000"` à discuter (c'est lui qui épingle le sombre) | P1 |
| `qml/components/LauncherTextField.qml` / `LauncherTextArea.qml` | Surface `#E61A1A1A` et bordures en dur → jetons ; conserver une surface **autoportée** (lisible quel que soit le fond) | P1 |
| `qml/components/PasswordReveal.qml` + `qml/assets/eye*.svg` | Teindre le glyph selon le thème (deux paires de SVG ou colorisation) | P2 |
| `qml/components/EmptyStateMessage.qml` | Déjà jetonnisé (`settings.textColor`) — vérifier le contraste en clair | P3 |
| `qml/components/PagesModal.qml`, `NoSettingsDialog.qml`, `SettingsPage.qml`, `SettingsCard.qml`, `SettingsSection.qml`, `SettingsPathField.qml`, `Tutorial.qml` | Surfaces `#1A1A1A`, bordures et textes blancs en dur → jetons | P1 |
| `qml/components/Feed.qml`, `FeedItem.qml`, `RssChannel*.qml`, `FocusFrame.qml` | Textes/fonds en dur | P3 |

### 4.2 Pages

| Page | Problèmes identifiés en thème clair | Priorité |
|---|---|---|
| `Home.qml` | Barre de recherche : placeholder `entryBarPlaceholderColor` gris sur lavis blanc 0.3 → illisible en clair ; widgets (alarmes, appels, messages) textes blancs ; liste d'applications | P1 |
| `Todo.qml` | Lavis + placeholder idem ; libellés de la barre « nouvelle liste » | P1 |
| `Folders.qml` | Idem barre ; texte de la liste via `settings.folderFontColor` (réglage utilisateur, orange par défaut — ok) | P2 |
| `Music.qml`, `music/PlaylistsView.qml`, `music/MusicPlayer.qml` | Idem barre ; texte de la liste `settings.musicFontColor` ; **barre de lecture** : lavis + libellés `#FFFFFF` en dur ; contrôles de lecture blancs | P1 (barre de lecture), P2 |
| `Videos.qml` | Idem barre ; vignettes/légendes | P2 |
| `Picture.qml` | Tuile « Picture unavailable » `#1A1A1A`/`#AEA79F` en dur ; viewer (flèches, compteur) blancs | P2 |
| `Rss.qml` | `settings.textColor` majoritaire (déjà jeton) ; vérifier les fonds d'articles | P3 |
| `Notes.qml` | Textes de la zone d'édition ; bannière de sync `#E0111111` | P2 |
| `Calendar.qml` | Délégué : `#FFFFFF`, `#ffffff`, `#AEA79F` en dur | P2 |
| `Clock.qml` | Couleur pilotée par réglage utilisateur (`clockFontColor`) ; vérifier la lisibilité par défaut | P3 |
| `TvGuide.qml` | Barre horaire et boutons (déjà lavis) ; **cellules de programmes peintes en dur** (`#33FFFFFF` etc.) ; `programDialog` (`#E95420`, `#AEA79F`) | P2 |
| `TvHeadend.qml` | Onglets (`#E95420`/`#1A1A1A` en dur), lignes du guide, étiquettes | P2 |
| `Kodi.qml` + `kodi/*` | Lignes d'instances (`#26E95420`…), **`InstanceEditor.qml` : labels `#FFFFFF` en dur (l. 181, 193, 214, 237, 244) sur surface `Dialog` du thème** → le seul endroit de Kodi qui passera mal en clair | P2 |
| `NextcloudFolders.qml` | Lignes de fichiers, messages d'erreur `#E95420` (ok), lavis | P2 |
| `NextcloudCalendar.qml` | `statusLabel` rouge `#ED3146` quel que soit le cas → utiliser `statusIsError ? negative : jeton` ; grille, dialogues | P2 |
| `ImportPage.qml`, `Pagemanagement.qml`, `Help.qml`, pages de réglages (`*/Settings.qml`) | Labels `#FFFFFF`/`#AEA79F` en dur ; imports ambigus `QtQuick.Controls 2.2` + `Lomiri.Components 1.3` (risque de style clair) | P1 (imports), P2 |

### 4.3 Widgets (barre Home)

`qml/widgets/*.qml` et `qml/widgets/weather/*` : textes blancs/fonds sombres
en dur. Les widgets se posent sur le fond de Home (image utilisateur) :
prévoir un lavis adaptatif ou une ombre portée pour garantir le contraste
dans les deux thèmes. Priorité P2.

## 5. Régressions possibles

1. **Le blanc permanent de `settings.textColor`** : le rendre thème-dépendant
   change ~95 lieux de rendu d'un coup. Régresser d'abord les surfaces qui
   comptaient dessus (dialogues Lomiri, barres, vignettes).
2. **Lavis `settings.backgroundColor` à 0.3** : blanc sur clair ≈ invisible,
   noir sur sombre ≈ discret. Un lavis unique ne marche pas : prévoir une
   opacité/couleur par thème (jeton `entryBarWashColor`).
3. **Les surfaces autoportées** (`LauncherTextField`, `SettingsCard`) : si on
   les branchait sur la palette sans fond propre, les champs posés sur le
   wallpaper de Home redeviendraient illisibles — c'est la régression exacte
   que le lot « barres » a corrigée.
4. **Composants Lomiri (`Dialog`, `Page`, `ListItem`)** : leur fond suit le
   thème ; mélanger « fond du thème clair » et « textes blancs hérités » est
   le schéma de toutes les zones blanches-sur-blanches déjà vues (`Créer une
   Icône`, labels de `InstanceEditor`).
5. **Les SVG et icônes maison** (`eye*.svg`, assets pages) : blancs en dur ;
   non teintés, ils disparaissent en clair.
6. **Les réglages utilisateur de couleur police** (folders, music, videos,
   clock) : une valeur sombre choisie en thème sombre devient invisible en
   clair. Ne pas migrer silencieusement les valeurs enregistrées ; au
   minimum, contraste minimal garanti (ombre/contour) ou avertissement.
7. **Imports ambigus** (`QtQuick.Controls 2.2` non préfixé cohabitant avec
   `Lomiri.Components 1.3` dans `Main.qml`, `Pagemanagement.qml`, `Help.qml`,
   `pages/Home.qml`, `pages/home/Settings.qml`) : selon l'ordre, un `TextField`
   ou `Button` peut être résolu par le style Controls **clair** même en thème
   sombre. À préfixer partout avant toute bascule, sinon le comportement
   changera selon les fichiers.
8. **Tests desktop ≠ appareil** : le thème de la session Lomiri réelle peut
   suivre des réglages système (mode nuit planifié) que le desktop ne simule
   pas ; toute validation de thème doit être refaite sur appareil.

## 6. Comment tester le clair maintenant

- Patch local temporaire de `Main.qml:33-34` (`backgroundColor`), **ne pas
  committer** ; ou
- `theme: ThemeSettings { name: "Lomiri.Components.Themes.Ambiance" }` posé
  sur un composant isolé pour juger une zone sans changer toute l'app.

Toute migration réelle doit passer par `docs/UI_VALIDATION.md` (les deux
thèmes dans la checklist) et être validée sur appareil.
