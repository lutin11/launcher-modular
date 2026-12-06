%global debug_package %{nil}
%global _build_id_links none

Name:           launchermodular
Version:        2.5.0
Release:        31%{?dist}
Summary:        Alternative full-screen launcher for Ubuntu Touch / Lomiri

License:        GPL-3.0-or-later
URL:            https://github.com/lutin11/launcher-modular
Source0:        launchermodular-appdir-%{version}.tar.gz

# The AppImage already carries the Qt/Lomiri runtime; do not let rpmbuild add
# a Requires for every bundled soname (they are not provided by Mageia).
AutoReqProv:    no

Requires:       bash
Requires:       glibc
Requires:       libstdc++6
Requires:       libgcc1
Requires:       fontconfig
Requires:       lib64freetype6
Requires:       lib64x11_6
Requires:       lib64gl1
Requires:       lib64egl1
Requires:       lib64glx0
Requires:       lib64glib2.0_0
Requires:       glib2.0-common
Requires:       hicolor-icon-theme
Requires:       gstreamer1.0-plugins-base
Requires:       gstreamer1.0-plugins-good
# libav lives in the tainted repository on Mageia: keep it optional so the
# package installs on a default system, while audio codecs work when enabled.
Recommends:     gstreamer1.0-libav

%description
Launcher Modular is an alternative full-screen launcher for Ubuntu Touch /
Lomiri: configurable pages, widgets and application shortcuts.

This package installs the same self-contained runtime as the AppImage under
/opt/launchermodular, because Mageia does not provide the Lomiri QML modules
or the UBports services. A small wrapper in /usr/bin and a desktop entry make
it available from the application menu.

%prep
%setup -q -n launchermodular-%{version}

%build
# The AppImage bundle is already built.

%install
rm -rf %{buildroot}
mkdir -p %{buildroot}/opt/launchermodular
cp -a . %{buildroot}/opt/launchermodular/
mkdir -p %{buildroot}%{_bindir}
cat > %{buildroot}%{_bindir}/launchermodular <<'EOF'
#!/bin/sh
exec /opt/launchermodular/AppRun "$@"
EOF
chmod 0755 %{buildroot}%{_bindir}/launchermodular
install -Dpm0644 LauncherModular.desktop \
    %{buildroot}%{_datadir}/applications/LauncherModular.desktop
install -Dpm0644 launchermodular.svg \
    %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/launchermodular.svg

%files
%defattr(-,root,root,-)
%license LICENSE
/opt/launchermodular
%attr(0755,root,root) %{_bindir}/launchermodular
%{_datadir}/applications/LauncherModular.desktop
%{_datadir}/icons/hicolor/scalable/apps/launchermodular.svg

%changelog
* Sun Dec 06 2026 Launcher Modular <noreply@example.com> - 2.5.0-31
- Home: the settings gear is no longer part of the search bar; the pill of
  the search bar now ends at the gear, which sits at the right end of the
  row, outside the bar. It still scrolls with the row, and the field and
  the web-search icon adapt to the shortened bar.
* Sun Dec 06 2026 Launcher Modular <noreply@example.com> - 2.5.0-30
- Bottom bar: the row of page icons no longer recentres on the current page.
  Home sits on the left edge by default; when advancing, the selected icon
  travels to the right while the other icons stay put, and the row only
  slides once the selected icon reaches the right limit (the three-dots
  button), where it stays pinned so the icon of the current page is always
  visible. Mirrored behaviour when going back (pinned to the left edge, and
  back to Home with the row on the left edge again). The row is clipped to
  the window between the left edge and the three-dots button.
- Light theme: the Nextcloud files, TV guide and TVHeadend pages drew their
  texts, grid lines and outlines in hard white, invisible on a light
  background; they now follow the widget ink (pageInk/inkAlpha), like the
  Nextcloud calendar page, whose remaining grey labels (week-view hour
  gutter, location, empty messages) follow the same ink.
- Nextcloud files: the list showed only the icon and the name. The PROPFIND
  now requests getlastmodified and each row shows the last modification date
  on its right (omitted when the server does not provide the property).
* Sun Dec 06 2026 Launcher Modular <noreply@example.com> - 2.5.0-29
- Home: a new setting, "Group applications by type", presents the grid as
  one section per freedesktop category (Internet, Office, Graphics, Sound
  and Video, Development, Science, Education, Documentation, Utilities,
  Other), empty categories being hidden; the sections are built from the
  Categories key of the desktop entries, with no change on the C++ side.
- Home: the settings gear is docked at the right end of the search bar and
  scrolls with it; the header gear is hidden on Home, so there is never a
  second gear on the screen.
- Kodi: the "New kodi configuration" modal is gone; its fields now live on
  the page settings, in the look of the Nextcloud calendar settings (one
  inline card per connection). The page opens that card directly through
  its "+ Add a configuration" button or the edit action of an instance.
- Feed (RSS) settings: the delete button at the end of a feed URL is now a
  compact trash icon with an enlarged touch area, which no longer steals
  the room the URL needs.
- Light theme (white background or light overlay): the clock draws its
  dial according to the ink of the widgets instead of a raw black check,
  so the ring is visible again, and its hands are plain red rectangles
  instead of downscaled PNGs, so they no longer pixelate; the unselected
  Day/Week/Month/Year buttons and the grid of the Nextcloud calendar are
  drawn with the theme ink instead of white and are visible again.
* Sat Dec 05 2026 Launcher Modular <noreply@example.com> - 2.5.0-28
- Home settings, Appearance card: the whole card wears the background it
  configures — wallpaper, opacity, blur and colour layer —, so the effect of
  a slider is visible where the finger is even on a phone screen, and the
  labels of the card switch between dark and light to stay readable on it; a
  preview row shows the icon style and the colour of the text; a "Reset
  appearance" button restores the default wallpaper, the blur at 50 and the
  overlay at 10 %; a "Light overlay" switch draws a white layer instead of a
  dark one and switches the text of the widgets to dark. No control is greyed
  out any more: the flat-colour mode shows a single "Colour opacity" slider
  (there is no picture left to fade, so one setting is enough) and a caption
  explains the difference between wallpaper and overlay opacity. This answers
  "choosing the default wallpaper does nothing": the wallpaper was applied,
  but hidden under the dark layer.
- Clock, weather and application icons: ask each image for as many pixels as
  the screen shows and smooth the clock face and its hands; the clock and the
  weather were reported pixelated.
- Desktop packages: the collected fallback icon theme now lists the names
  asked through ThemedIcon or a multi-line binding (the magnifier), and the
  two chevrons drawn by Lomiri Components itself, reported missing in the
  logs of the maintainer.
- TVHeadend: the connection now works. The server only accepts HTTP Digest
  authentication (like its browser interface) while the launcher sent the
  credentials as a Basic header, which TVHeadend rejects with a 401 even when
  they are correct; NetworkHelper now answers the Digest challenge with those
  credentials and lets Qt carry out the exchange, so the guide, the
  recordings and the connection test work through the proxy or in direct
  access, as soon as a username and a password are set in the page settings.
  The credentials are no longer sent on every request either: the preemptive
  header made the server answer 401 each time and Qt sometimes gave up
  without trying the offered scheme, which produced the intermittent
  "Authentication failed".
- TVHeadend guide: it always said "No programme found for this period".
  TVHeadend reads the start of the query as a row offset, not as a time, so
  it was asked for a row a billion lines in; the time window goes into the
  filter of the request instead and the guide of the following hours is
  displayed.
- TVHeadend recordings: a user without the "Digital Video Recorder" right
  gets one clear sentence instead of a bare HTTP code.
- Text made invisible by a corrupted settings file: a colour saved without
  value is loaded as fully transparent and every text bound to it (the
  centred messages of the pages, the header) drew nothing; the default white
  is restored at start-up in that case.
- Bottom bar: it no longer turns a page when the pointer only crosses it,
  the movement is tracked only while the button is held.
- Nextcloud folders: the reload no longer writes to a property from a
  callback of a destroyed object ("Invalid write to global property
  loading" in the log).
- Bottom bar: the icon of the current page is now centred on the bar, the
  neighbours sliding on both sides, instead of the whole row being centred
  (the icon of the last pages sat near the three-dots button); the Music
  player bar is docked against the bottom bar's orange border instead of
  floating one bar-height above it (the page area already ends at the bar,
  the extra margin doubled the reservation — issue 12 of the register).

* Fri Dec 04 2026 Launcher Modular <noreply@example.com> - 2.5.0-27
- News feeds: an "Auto refresh" switch, on by default, with a refresh interval
  of 5, 15, 30 or 60 minutes. The interval is greyed out and has no effect when
  the switch is off: the page then reloads only when the reload button is
  pressed, and never while the page is hidden. The settings page moves to the
  shared settings layout, with names, descriptions and keyboard focus on every
  row.
- Favourite whose icon file is gone (application moved, updated to another
  path or uninstalled): show the placeholder of the applications without an
  icon instead of an empty tile, and name the unreadable file in the log.
- Search fields: keep the magnifier, and the cross which clears the text, when
  the icon theme of the session does not provide them; the two glyphs are now
  bundled in the package.
- Background picker: say that a colour layer is drawn over the wallpaper and
  name "Overlay opacity", which is what made the default wallpaper look
  "not applied". The setting itself is left untouched.

* Thu Dec 03 2026 Launcher Modular <noreply@example.com> - 2.5.0-26
- Fix the crash reached by going to the last page (swipe or keyboard): the
  custom icons of Home are AppInfo objects owned by QML, and AppHandler
  deleted them or kept pointers to them after QML destroyed them. It now
  tracks the borrowed entries, drops them from its lists on destroyed() and
  only deletes the objects it created.
- Page with no icon of its own (typically a personal page without
  assets/icon.svg): show a default question-mark icon in the bottom bar, the
  page modal and page management instead of an empty slot.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-25
- Normalise the page icons (calendar, clock, folders, Home, Kodi, Music,
  Nextcloud, Notes, Pictures, RSS, Tasks, TV guide, TVHeadend and Videos) so
  they keep the same optical size in Page management and page setup.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-24
- TV guide: show the end date in the time-window and programme labels when
  they cross midnight.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-23
- TV guide: show an explicit message when the selected time window has no
  programme, and avoid duplicate guide downloads while one is in flight.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-22
- TV guide: choose the XMLTV channels to follow, support gzip and zip
  guides, navigate the time window and show programme details in a lightbox.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-21
- TVHeadend: tolerate second or millisecond timestamps and report DVR
  authentication/network errors instead of an empty recordings list.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-20
- Give the TV guide, Kodi and TVHeadend pages an opaque background so the
  launcher no longer shows through.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-19
- Add a separate TVHeadend page: EPG grid, guide/recordings tabs and recording
  deletion, with its own server/account settings.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-18
- TV guide: use XMLTV programme data and an IPTV M3U playlist, with country
  based iptv-org playlist default; remove the TVHeadend dependency.
- Kodi: add the PVR guide to browse channels/programmes, switch channel and
  record a programme.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-17
- Add the TV guide page for TVHeadend 4.3 and its settings page.
- Add the Kodi remote-control page and its settings page.
- Add SecureStore (AES-256-GCM) and encrypt persisted Nextcloud, Kodi and
  TVHeadend passwords; migrate existing plain values at startup.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-16
- Notes: remove the large grey dialog dim layer behind the Markdown help;
  the black help card keeps its modal behavior.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-15
- Fix the apparent startup freeze on multi-page configurations: keeping Home
  alive also instantiated its circular clone, and both Home pages drew their
  widgets on top of each other. Only the real Home entry is kept alive.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-14
- Nextcloud calendar: keep a JSON snapshot of the last events in settings and
  restore it before the network refresh, so the page is not empty on arrival.
- Home: keep the page loaded when moving to another page; returning no longer
  recreates its application grid and widgets.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-13
- Notes: create a deletable "Le Markdown" sample note, with Lorem ipsum and
  every supported style, when a Notes page is first set up with no note. The
  launcher_notes_sample setting prevents it from being recreated after the
  user deletes it.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-12
- Notes: header refresh/new/settings/help actions, editor refresh from
  Nextcloud, eye/pencil view toggle and local+remote deletion. Markdown help
  groups headings with one preview, orders common elements first, keeps code
  last and renders tables, strikethrough and horizontal rules in each card.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-11
- Notes: Markdown syntax lightbox on the first visit, reopened from a "?"
  button in the new top bar. It lists the supported elements and renders a
  preview at the bottom; closing it stores settings.launcher_markdown_help so
  it does not open automatically again.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-10
- End of the guided tour: "Get started" opens a page chooser. Selected pages
  are added and saved immediately; pages needing an account (Nextcloud files
  and calendar) can then be configured from the same screen, with a status
  that refreshes when their settings page returns.
- Page components are created from a stable Page context, so adding or
  removing pages while the launcher runs does not invalidate the cached
  components.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-9
- Weather: arm the two XmlListModel sources once the event loop is running.
  With the widget enabled, an unreachable server could still freeze the first
  frame while the model performed its initial request.
- Supersedes 2.5.0-8, which contained the same performance work but the
  weather models were still armed during component creation.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-8
- Startup: do not instantiate disabled Home widgets, load the network,
  contacts, agenda and alarm widgets asynchronously, restore the Music page as
  the only owner of the media player, compile pages on first activation and
  share their components, decode wallpaper and grid icons asynchronously at
  display size, and skip the blur shader at radius 0.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-7
- Home settings grouped into Applications, Search, Appearance and Widgets,
  with the shared settings page/section/card components.
- Keep the option hiding application-grid entries without a real icon.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-6
- Home settings: optional filtering of the application grid to entries with a
  real icon file; entries with only the generic placeholder are hidden.

* Sun Nov 29 2026 Launcher Modular <noreply@example.com> - 2.5.0-5
- Settings UI: shared page/section/card/path components; migrate Picture,
  Music and Videos settings to the same layout; unify folder selection with
  the integrated picker and keyboard support.

* Sat Nov 28 2026 Launcher Modular <noreply@example.com> - 2.5.0-4
- Keep the background opacity adjustable when no wallpaper is selected, and
  draw the colour layer in that mode instead of leaving a white background.

* Sat Nov 28 2026 Launcher Modular <noreply@example.com> - 2.5.0-3
- Add default and no-wallpaper (transparent on desktop) background modes while
  keeping the wallpaper blur and opacity settings.
- Read the desktop wallpaper on KDE/Plasma, Xfce, LXQt and GSettings desktops.
- Keep the readable labels in the Home settings.

* Sat Nov 28 2026 Launcher Modular <noreply@example.com> - 2.5.0-2
- Rebuild with the current QML: readable labels in the Home settings and the
  wallpaper picker.

* Sat Nov 28 2026 Launcher Modular <noreply@example.com> - 2.5.0-1
- Initial self-contained desktop RPM for Mageia.
