# Settings UI — conventions

Reference for the page and widget settings. The visual reference is
`qml/pages/nextcloudcalendar/Settings.qml`: dark background, section titles,
explanations, dark cards and explicit action buttons.

Targets: Ubuntu Touch / Lomiri, Qt 5.12 (`ubuntu-sdk-20.04`) and Qt 5.15
(`ubuntu-touch-24.04-1.x`), Lomiri.Components 1.3, and Linux desktop packages
(`.deb`, `.rpm`, `.AppImage`). Do not introduce a QML module without checking
its availability on both frameworks.

## Shared components

All components are in `qml/components/`; settings pages import
`../../components`.

| Component | Role |
|---|---|
| `SettingsPage.qml` | `Page` frame: header, back action, launcher backdrop (wallpaper, blur and colour veil over black), scrollable content, `units.gu(2)` spacing, `overlay` slot for modal cards. Set `headerTitle`; a page that must save before leaving sets `backHandler`. |
| `SettingsSection.qml` | Title (`units.gu(2.2)`, bold, `launchermodular.backgroundTextColor`), optional description (same ink at 65 %, `units.gu(1.4)`) and content column. |
| `SettingsCard.qml` | `#1A1A1A` card, radius `units.gu(0.6)`, border `#33FFFFFF`, `units.gu(1.5)` inner margins. |
| `SettingsPathField.qml` | Editable path + **Browse** + **Use default** + validation (`Folder not found`). |
| `LauncherTextField.qml` | Dark text field used by all forms. |

Buttons use Lomiri `Button`; primary actions use `#0E8420`, destructive
actions `#C7162B`. Do not use HTML font colors in new labels: set `color` and
`font.pixelSize` directly.

## Path fields

Use `SettingsPathField` for every local folder setting:

- the field is editable and supports paste; `selectByMouse` and
  `ImhNoPredictiveText` are required;
- **Browse** opens the integrated `qml/pages/picture/SelectFolderPage.qml`;
  no `Qt.labs.platform` or native dialog dependency;
- **Use default** is shown only when a default exists;
- the current path is validated with `MySettings.isDirectory()` after editing;
- touch target height is `units.gu(4.5)`;
- the picker falls back to the nearest existing folder when the stored path
  does not exist, and has a bottom **Select this folder** button.

The picker contract is either `settingName` (global settings) or
`target` + `propertyName` (page configuration). `SettingsPathField` emits
`edited(value)` after a user edit or selection; the page writes the setting.

## Keyboard and touch

- Every interactive control must be reachable with `Tab`/`Shift+Tab`
  (`activeFocusOnTab`) and have a visible focus state.
- `Enter` validates a path field; `Escape` cancels/closes where it does not
  conflict with the page stack.
- Lists used as pickers keep `focus: true`, move with the arrow keys and open
  the current entry with `Enter`.
- Desktop shortcuts must not reuse system-reserved combinations (`Alt+F4`,
  `Ctrl+Alt+...` window manager shortcuts, etc.). Fixed shortcuts are
  documented in a dedicated settings page; configurable shortcuts are not
  part of the first phase.
- A shortcut must remain harmless on Ubuntu Touch (external keyboard included).

## Small controls (measured 2026-12-29)

Two rules learned by screenshot, both from `qml/pages/today/Settings.qml`:

- **an inline help mark is an icon, not a `Button`.** A Lomiri `Button` around
  a help icon paints a grey slab twice the height of its own row; five of them
  in one card doubled the card (demo capture of 29 December). Use `Item` +
  `Icon` + `MouseArea`, and keep what a `Button` gives for free:
  `Accessible.name` and a keyboard path (`activeFocusOnTab`,
  `Keys.onReturnPressed`, `FocusFrame`), which is what the reorder chevrons of
  the same file do (`qml/pages/today/Settings.qml:391-450`),
  both chevrons included.
- **a `Switch` has already flipped by the time `clicked` fires.**
  `onClicked: settings.someFlag = !checked` therefore writes back the value the
  user just left: measured on 2026-12-29, switching the weather section off left
  `todayShowWeather: true` in the profile file and the section stayed on the
  page. Flip the **setting** instead (`qml/pages/home/Settings.qml:393-396`,
  and `qml/pages/today/Settings.qml:181` for the multi-section form). Binding
  `checked` to the setting is safe; writing the control's own state back is not
  — see also the imperative `checked` write explained in the Appearance card
  above (a user click replaces the binding).

## Migration status

- Migrated (shared `SettingsPage`/`SettingsSection`/`SettingsCard`):
  **Picture**, **Music**, **Videos** (shared folder picker and back action),
  **Folders**, **Todo**, **Kodi**, **TV guide**, **TvHeadend**, **News
  feeds** (Feeds and Refresh cards, the feed list being a card of its own),
  **Home settings** (Applications, Search, Appearance and Widgets cards),
  the **Clock widget** and the **« Aujourd'hui » page** (written with the
  shared frame from the start on 2026-12-29: its four cards, the help card in
  `overlay`, and two **named** calendar groups — phone and Nextcloud — because
  the two lists answer to different settings and the page must stay usable
  while either origin is unavailable), and the **Hi-Fi page** (written with the
  shared frame from the start on 2026-12-30, on the Kodi pattern: a list of
  devices, a connection card opened by the pencil of a row or the « Add »
  button and closed by its back arrow, and a « Test » that says which of the
  four cases it hit — nothing answers, something answers that is not this API,
  the code is refused, or the firmware it read).
- Not migrated yet: **Calendar**, **Clock**, **Notes**, **Nextcloud
  calendar**, **Nextcloud folders**, and the remaining widget settings.
  Nextcloud folders has no local folder picker: its “Starting folder” is a
  WebDAV path, not a filesystem folder. Notes also uses a remote Nextcloud
  folder. They should still adopt the shared page/card layout later.

## Migration order

1. Remaining page settings: Calendar, Clock, Notes, Nextcloud calendar,
   Nextcloud folders (task 6.5 of `docs/work/refacto-qualite/`).
2. Remaining widget settings.

(The former global `qml/Settings.qml` page no longer exists: developer mode
moved to the Home settings "Advanced" section and the "Dark background" switch
was removed. Only per-page and per-widget settings remain.)

(2026-12-07: the Kodi connection editor is no longer a modal dialog — it
lives inline in `qml/pages/kodi/Settings.qml`, following the Nextcloud
Calendar settings pattern. The shared frame `qml/components/SettingsPage.qml`
no longer paints a flat `#111111`: it stacks the same backdrop as the launcher
pages (wallpaper, blur, colour veil over black), and `SettingsSection` titles
follow `launchermodular.backgroundTextColor`. Rows inside cards stay
self-supporting (`#1A1A1A`, white text).)

Apply the same section/card structure; do not rewrite behavior or settings
keys while migrating.

## Validation

- Build the AppImage and launch each modified page on X11.
- Check the QML journal for errors and the visible layout with
  `toolKit/x11/xgrab.py` or a KDE/Spectacle capture.
- Exercise the path field (typing, Browse, default, validation) and the form
  actions; test on desktop only, then report what remains for Ubuntu Touch.
- The CI only compiles; a green build is not a runtime validation.

## The Appearance card (Home settings)

`qml/pages/home/Settings.qml` owns the icon style, the wallpaper and the colour
layer. Because changing those used to look like nothing happened (the dark
layer, see below), the card answers the user on the spot:

- **Live card**: the Appearance card wears the background it configures — the
  whole card, not a box: the wallpaper at its own opacity, its blur scaled to
  the card, the colour layer at its current opacity. On a phone-sized screen
  the effect of a slider is therefore visible where the finger is, without
  scrolling to a separate preview. A preview row at the top keeps what the
  background alone cannot show: two app tiles in the selected icon style
  (`LomiriShape`, the pattern of `Pagemanagement.qml`) and the application
  name in `settings.textColor`. The layer is `Accessible.ignored: true`, and
  it re-parents itself onto the card in `Component.onCompleted` — a child
  declared in a `SettingsCard` lands in its content column, and anchoring it
  to the card in the same breath fails with « Cannot anchor to an item that
  isn't a parent or sibling », which stops the page from loading.
- **Text above the live card**: the card's labels use `appearanceInk` and
  `appearanceInkDim`, backed by `launchermodular.backgroundTextColor` — the
  readable colour above the layer (the layer's luminance weighted by its own
  opacity: dark over a light layer or a light flat colour, white over a dark
  one, which keeps white text on a 10 % light layer over a dark wallpaper).
  Never hard-code `"#FFFFFF"` inside this card.
- **Light overlay**: `settings.backgroundOverlayLight` (declared in the
  `Settings` block of `qml/Main.qml`, rule 1) draws a white layer instead of a
  dark one. `launchermodular.backgroundOverlayColor` is the single place which
  resolves the layer colour (flat palette colour in "color" mode, white in
  light mode, `backgroundColor` otherwise): use it for any new surface above
  the wallpaper, never `backgroundColor` directly. The switch also sets
  `settings.textColor` (`#111111`/`#FFFFFF`) so that the widget text follows
  the layer. **Limitation**: pages which hard-code white labels (207
  occurrences of `#ffffff`/`#FFFFFF` in `qml/`, counted on 2026-12-28) do not
  follow the light mode yet, which is what makes those pages hard to read on
  a light layer; migrating them to
  `launchermodular.backgroundTextColor` is the remaining work of this feature.
- **Two opacity notions, one visible slider at a time**: « Wallpaper opacity »
  is the transparency of the picture itself (`settings.backgroundImageOpacity`);
  « Overlay opacity » is the dark/light layer drawn above it
  (`settings.backgroundOpacity`). They are distinct because a photo can be
  fully visible and still dimmed by a readable layer. In "color" mode, though,
  there is no picture: the layer rectangle paints the palette colour, so
  `backgroundOpacity` alone carries the transparency and the card shows a
  single « Colour opacity » slider driving it (the old design showed a second,
  greyed-out « Wallpaper opacity » there, which read as a broken control and
  prompted the question above). In "none" mode the same value is named
  « Background opacity » (how much of the desktop shows through). The card
  keeps a dim caption explaining the difference below the sliders. The
  blur slider is only shown when there is something to soften (not on a flat
  colour, not on the desktop). `backgroundImageOpacity` stays in `Settings` —
  existing profiles keep their photo transparency — but the reset no longer
  touches it: `1.0` (picture fully visible, the layer alone manages
  readability) is its declared default.
- **Reset appearance**: restores exactly `backgroundMode="default"`,
  `backgroundBlur=50`, `backgroundOpacity=0.1` and leaves the light mode (a
  light layer must not survive a reset with a white text). The values are
  stated under the button. The handler also sets the switch's `checked`
  imperatively: a user click on a Lomiri `Switch` replaces its binding by the
  hand-set value, so writing the setting alone would leave the switch green
  over a `false` setting.
- **Background URLs are absolute**: `launchermodular.backgroundImageSource`
  only returns results of `Qt.resolvedUrl` or `file://` URLs. A relative
  string is resolved by each `Image` against **its own** file, which breaks
  silently for any consumer not sitting next to `Main.qml` — the preview drew
  a black rectangle from `qml/pages/home/`. Keep it that way when touching the
  background stack.

## Known limitation

The "No wallpaper" background mode does not make the application window
transparent: the Lomiri `Page`/`MainView` paints an opaque background. The
opacity slider changes the colour overlay, not the desktop visibility.

The opposite report — “the default wallpaper is not applied after choosing it” —
is **not** a failure of the mode. Verified on desktop (2026-12-04, profile
`backgroundMode=default`): the `Image` reaches `Ready` on
`install/assets/wallpaper.png`, and lowering « Overlay opacity » makes the
bundled purple/orange wallpaper appear at once. What hides it is the colour
overlay above the image (`settings.backgroundOpacity`, black at `0.7` by
default). Measured on 2026-12-04/05 on the same profile, same window (960 x
1017), captures of the whole frame: « default » wallpaper with the layer at 0.7
against no wallpaper at all differ by **227 pixels out of 976 320** (and those
are the rows which refreshed); with the layer at 0 the same choice paints the
purple/orange art over the whole page (`cap-wp-mode-default.png`,
`cap-wp-mode-none.png`, `cap-wp-default-overlay0.png`). The maths agrees: the
wallpaper averages RGB 140/45/80, so 30 % of it over black averages 42/13/24 — a
near-black plum. Choosing an image therefore looks like nothing happened, and
the picker pops straight back to the Home settings, which reads as a refusal.

A hint was added first, rather than writing a setting the user owns: the picker
(`qml/pages/home/SelectBackgroundPage.qml`) states, under the three modes, that a
colour layer is drawn over the wallpaper and names « Overlay opacity » when it is
hard to see. Verified on desktop: the line is visible under Default / System / No
wallpaper, hidden in the modes which have no image (`none`, `color`), and the file
list below still sizes itself correctly (the hint sits inside `fixedOptions`,
whose height the list subtracts). **The maintainer reported 2.5.0-27 with that
hint installed that the choice still does nothing**, which is consistent with the
measurement: explaining the layer does not uncover the wallpaper. The answer was
given on 2026-12-05 and shipped (roadmap §7, and the section above): the card
shows a live preview of everything it changes, **Reset appearance** restores
readable defaults, and **Light overlay** offers a white layer with dark text.

