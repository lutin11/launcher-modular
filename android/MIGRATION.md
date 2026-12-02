# Migration from the Lomiri application

This document records how the Android application is built, what was done for
the Home page, and the rules to follow for the remaining pages. The reference
sources are `qml/pages/*.qml`, their `Settings.qml`, `qml/widgets/` and
`docs/ARCHITECTURE.md` in the repository root.

## Architecture

- Kotlin + Jetpack Compose, `minSdk 26`, `compileSdk/targetSdk 35`.
- `LauncherApp.kt` hosts the horizontal pager, the page types and the shared
  UI (page bar, dialogs, application drawer).
- `Onboarding.kt` contains the first-launch welcome, the page selection and
  the optional Nextcloud account form. `OnboardingStore` keeps the completed
  flag so the welcome is shown only once.
- `InfoPages.kt` contains the release notes, the About page and the historical
  contributors page. `ReleaseNotesStore` records the last version whose
  release notes were shown.
- `Alarms.kt` centralises the system alarm intents used by the Clock page and
  by the Home alarm widget. `CalendarIntents.kt` opens an event in the system
  calendar application.
- `PageType` and `LauncherPage` describe the persisted pages; `PageContent`
  maps a type to its composable.
- `Wallpaper.kt` holds the background settings (photo, colour, dimming overlay,
  blur) and the bitmap decoding/blur helpers, including the EXIF orientation
  applied when decoding so camera photos render upright; `LauncherApp.kt`
  renders the background behind every page.
- `NotificationListener.kt` contains the `NotificationListenerService` and the
  in-memory/persisted `NotificationFeed` used by the Home notifications widget.
  The user must grant notification access in the system settings; the app never
  requests it as a runtime permission. Only the latest 20 notifications are
  kept, without ongoing or group-summary entries, in the app-private
  `SharedPreferences`; the notification text is as sensitive as the other
  clear-text secrets already stored there.
- A page owns its data unless it is shared (Home settings, Nextcloud account).
- Long-running or network work runs in `Dispatchers.IO`; the UI observes
  Compose state or a ViewModel.
- Persistence uses `SharedPreferences` for small data and JSON lists. The
  Nextcloud pages use WebDAV/CalDAV over HTTPS.
- `OkHttp` is used for WebDAV because Android's `HttpURLConnection` rejects
  the `MKCOL` and `PROPFIND` methods. Keep it for CalDAV too.

## Adding a page

1. Copy the behaviour and settings of the Lomiri page, not its QML structure.
2. Add the type to `PageType`, its label to `pageTypeLabel`, its icon (rendered
   from `qml/pages/<page>/assets/icon.svg`) to `pageIconRes` and its content to
   `PageContent`.
3. Add the page to the management dialog automatically through `PageType`.
4. Declare a runtime permission only if an Android API requires it, and
   request it through `onRequestPermissions`.
5. Add all visible strings to `values/strings.xml` and
   `values-fr/strings.xml`; no hard-coded English or French text.
6. Follow the Material theme (`LauncherTheme.kt`); do not hard-code colours
   outside that file except for data-driven values already documented.
7. Provide loading, empty, error and success states for network pages.
8. Keep the page usable with a wallpaper: use transparent containers and the
   existing scrim; cards use `surface`.
9. Test on API 30 and API 26, with a real font scale, empty data, denied
   permissions and at least one error path.

## What was done for Home

- Native launcher (`HOME`/`DEFAULT`) with a horizontal page pager.
- First-launch welcome screen with three steps: application concepts, Home
  features and page selection. The last step offers the shared Nextcloud
  account fields when Notes, Nextcloud folders or Nextcloud calendar is
  selected. Existing pages are preselected and keep their identifiers; the
  Skip action keeps the current pages unchanged.
- Home alarm widget: tapping the next alarm opens the system alarm list, the
  same destination as the Clock page bell, even when the Clock page is not
  selected. Creating an alarm needs the normal
  `com.android.alarm.permission.SET_ALARM` permission.
- Home event widget: tapping an event opens the system calendar application
  on the event (with a fallback to the calendar view at the event start).
- Notes list: a single tap opens the note; a long press offers deletion. When
  Nextcloud is configured and the note has a remote file, the Markdown file is
  deleted through WebDAV before the local note is removed. A local-only note
  is removed locally without a network call.
- The weather block is vertically centred with the clock when its details are
  collapsed. Its emoji follows the weather-column width: larger with the
  analog clock, a little smaller with the digital clock.
- Settings now include a Help action (replays the welcome), What's new, About
  (version, GPL link, GitHub/issues/original project), Contributors
  (historical maintainer and translator credits) and a default launcher
  action. On API 29+ it requests the HOME role; on older versions it opens
  the system Home settings. Android always asks the user to confirm.
- The What's new page is shown once when `versionName` changes. It lists new
  features and fixes for the current version; `RELEASE_NOTES` must be updated
  for each release. A fresh installation sees the welcome instead and marks
  the release as seen.
- Home search for applications, contacts and the web, with arithmetic
  evaluation.
- Minimal analog clock (simple circle) or digital clock, selectable.
- Borderless OpenWeatherMap widget, tap to expand details.
- Two-column Lomiri-style widgets: next alarm, last calls, last messages,
  events; call direction with coloured oblique font arrows; tapping a call or
  message opens the dialer/SMS conversation.
- Favorite contacts from starred contacts, with photos and a 3D flip to a
  larger call/SMS panel.
- Favorite applications and an all-applications grid with long-press info.
- Wallpaper picker for all screens, persisted.
- Home background settings: photo, colour or default theme, with a dimming
  overlay and a blur slider and a reset to defaults. The blur is a
  downscale/upscale pass so it works below API 31 (`Modifier.blur` is not used).
- Home notifications widget, under Events and hidden by default: the latest
  notifications from a `NotificationListenerService`, with a grant action that
  opens the system listener settings and a setting toggle.
- Page bar using the original page icons, page reordering and the page
  management dialog, including available pages and swipe/chevron addition.
- Nextcloud Notes: Markdown preview, account settings, connection test before
  saving, manual WebDAV sync of `.md` files, sync status and last-sync time.

Home patterns to reuse:

- `remember { Store(context) }` for preferences, `mutableStateOf` for screen
  state, `LaunchedEffect` for lifecycle work.
- `LocalContext`, `rememberLauncherForActivityResult` and explicit intents for
  dialer, SMS and document picking.
- `produceState` for decoding images off the main thread.
- `clickable` areas with 48 dp touch targets; `clip` before clickable.
- Page icons are tinted with `Icon(painterResource(...), tint=...)`.

## Page status

- **Home** — done and tested: search, clock/weather, widgets, favourites,
  application grid, wallpaper, welcome screen, alarm and event shortcuts.
- **Clock** — done: double-tap or the full-screen icon enters an immersive
  clock, screen timeout disabled while it is open. The current font and all
  six original DSEG7 variants (regular, bold, italic, bold italic, light,
  light italic) are listed with live `88:88` previews rather than names.
  Normal/bold/italic/bold italic/light/light italic styles are selectable;
  with a DSEG variant the style selector switches to the matching font file.
  Size, colour (Lomiri orange by default, with a reset action), date
  visibility, alarm list and creation through the system clock application
  are available.
- **Notes** — done: full-screen Markdown editor, local autosave, explicit
  save-and-sync, Nextcloud WebDAV sync, long-press deletion local and remote.
  A syntax help lightbox opens on the first visit; the **?** action in the
  Notes top bar reopens it. Each syntax group shows its rendered result in
  place, and the renderer supports headings, lists, task lists, bold, italic,
  strikethrough, inline code, fenced code, tables, quotes, horizontal rules and
  links. `MarkdownTutorialStore` keeps the seen flag. Images and nested lists
  are still not rendered.
- **Nextcloud folders** — done: shared account, WebDAV browse, nested folders,
  selection, download, FileProvider share. The last listing of each visited
  folder is cached on disk and shown when the page is reopened; the refresh
  action (icon or pull-to-refresh) is the only trigger for a new request.
  Tested on API 30 with a mock.
- **Nextcloud calendar** — read-only day, week and month views:
  day list, week time grid with an all-day strip, and month grid with event
  titles. Month is the default; previous/next period and Today navigation are
  available. The load window is 60 days back and 180 days forward, like the
  Lomiri page. Per-page CalDAV address/user/password settings (prefilled from
  the shared account) and calendar selection remain. The page opens its
  settings and skips event loading until at least one calendar is saved.
  Synchronisation skips the calendar-home PROPFIND on refresh, fetches the
  selected calendars in parallel and keeps the last result in memory and on
  disk. The last successful result is also written as JSON to
  `filesDir/nextcloud_calendar_cache` (internal storage) and read when the
  page is next created; the page shows that cache instead of refreshing
  systematically, and only the explicit refresh action queries the server
  again. The cache is keyed by page, endpoint, user and selected calendars; it
  is removed when the page is removed. A tap on an empty half-hour slot in the
  Week view creates a one-off event through a CalDAV PUT (title, location,
  description, duration and selected calendar). Editing/deleting existing
  events, recurrence expansion and full time-zone handling remain missing.
  Tested against a mock REPORT, including duplicate events.
- **Calendar** — first version: read-only system agenda from
  `CalendarContract.Instances`, day limit and calendar selection.
- **Todo** — done: add, complete, delete, local persistence. Names are limited
  to 120 characters and shown on up to four lines. Tested on the emulator,
  including persistence after restart.
- **RSS** — first version: feed list, refresh, RSS/Atom parsing, article
  opening. Articles are cached on disk (`filesDir/rss_articles.json`) and
  shown when the page is reopened; a fetch runs only when no cache exists,
  after the settings dialog is saved, or on the refresh action (icon or
  pull-to-refresh). Tested with a local mock feed. A fetch in flight cannot
  repopulate articles once the feeds have been emptied.
- **TV guide** — XMLTV sources by detected country with custom URL fallback,
  ZIP/GZIP/plain parsing, channel selection and a two-day grid. The cached
  download is trimmed to the selected channels after each refresh; widening
  the selection later re-downloads the full source. The grid renders
  only the blocks near the visible time window (quantised) to stay smooth on
  dense sources. Tested against
  a local ZIP source; no M3U stream playback.
- **Kodi** — JSON-RPC remote with a connection test and several named
  instances. The page opens on the on-page instance list (select, add, edit,
  delete) whenever at least one instance exists — even a single one — and
  connects only after a tap; a header button returns to the list (a former
  single configuration is migrated). Tested against a local JSON-RPC mock;
  no real Kodi server validation yet.
- **Tvheadend** — two-day EPG via the server-side filters, channel cap,
  one-off recording, a red dot on a programme being recorded, and recordings
  split into in-progress, upcoming and recent sections with cancellation and
  deletion. HTTP Digest authentication is implemented because Tvheadend
  advertises Digest rather than Basic; Basic remains as a fallback. Tested
  against a local Digest API mock and the `tv.cgdk.ovh` challenge; the real
  server still needs credentials.
- **Music** — file browser over the `Music` directory, like the QML page:
  sub-directories are entered level by level and audio files are recognised by
  extension (mp3, ogg, oga, opus, flac, m4a, m4b, aac, wav, weba) with tags
  and duration read by `MediaMetadataRetriever`; no MediaStore index is
  involved, so files the system never indexed are still listed and playable.
  Recursive search over the whole tree (matches show their folder), multi
  selection, a queue with previous/next, shuffle and repeat (off/one/all),
  seeking, and named playlists saved in `SharedPreferences`, mirroring the QML
  `MusicPlayer` and `PlaylistManager` behaviour. Playback runs in an
  activity-scoped player so it survives page swipes; it is not a background
  media service (no media session, no notification controls). Tested on the
  API 26 emulator with generated MP3, OGG and WAV files, including nested
  un-indexed folders.
- **Videos** — first version: MediaStore list, search, external player.
- **Pictures** — first version: MediaStore grid; a double tap opens a
  full-screen viewer with swipe and arrow navigation; the viewer and its
  position survive an orientation change. Grid previews use a shared LRU
  thumbnail cache; system thumbnail on Android 10+, sampled decode below.
- **Folders** — first version: SAF tree picker, browse, file sharing. Listings
  are kept in memory while the app runs. No search or font/colour settings
  yet.

Known validation gap: on the API 30 emulator, the app's target SDK causes
`READ_EXTERNAL_STORAGE` to expose only URI-granted media; the MediaStore pages
therefore show permission/empty states there. Test media access on a physical
device (API 26–32) and on API 33+ with the granular media permissions.

## Testing and store quality

- Build with `./gradlew --no-daemon assembleDebug`.
- Test on `lm30` (API 30) and `lm26` (API 26); an API 26 Google APIs image is
  installed.
- WebDAV/CalDAV/TV/Kodi tests use a local mock on the emulator host
  (`10.0.2.2`). The application permits cleartext HTTP because Kodi and
  Tvheadend are commonly served over HTTP on a LAN and XMLTV sources may use
  it; prefer HTTPS wherever possible. Debug builds additionally trust the
  `10.0.2.2` host through `app/src/debug/res/xml/network_security_config.xml`.
- No test data, credentials or debug endpoints may remain in the release
  source or the final APK.
- Verify the empty/loading/error paths, permission denial, rotation, insets,
  font scale and back navigation.
- For F-Droid, keep the full launcher features and `READ_CALL_LOG`/`READ_SMS`.
  A Google Play variant would need those widgets removed or reworked.

Recent validation (API 26 and API 30 emulators):

- Welcome screen: three steps, page selection with existing pages
  preselected, Nextcloud account fields, keyboard+IME insets, Finish and
  Skip. Finishing saved the expected pages and account; Skip kept the current
  page list.
- Home alarm widget: with an alarm set, tapping it opened the system alarm
  list; the bell state on the Clock page followed the same alarm.
- Home event widget: a local calendar event was inserted through the
  CalendarProvider; tapping it launched the installed calendar application.
- Notes: WebDAV sync downloaded a mock note; a long press proposed deletion,
  sent `DELETE` to the mock server and removed the local note. A local-only
  note showed the local deletion message and was removed without a request.
  The Markdown tutorial appeared on the first Notes visit, scrolling worked,
  each syntax group showed its rendered result, tables, task lists and
  strikethrough rendered, closing it saved the seen flag, it did not reappear
  after leaving and returning, and the **?** action reopened it.
- Nextcloud calendar on API 26: settings opened automatically with no saved
  calendar, calendars loaded from the mock, and duplicate `Mock meeting`
  entries displayed without a crash.
- Clock on API 30: double-tap and the full-screen icon open the immersive
  overlay; `FLAG_KEEP_SCREEN_ON` is set while it is visible, system bars are
  hidden, and the close action restores them.
- Settings: Help replayed the welcome; What's new, About and Contributors
  opened from the settings and Back returned to the settings at the same
  scroll position; the GPL/GitHub/Weblate rows are tappable.
- What's new: displayed automatically on an existing installation (no release
  flag), saved `last_seen_version`, and did not appear again after relaunch.
- Nextcloud calendar on API 26: after removing the calendar-home discovery
  from the page load, the mock log showed a direct REPORT (no calendar
  PROPFIND). The month grid, day list and week time grid displayed the mocked
  events; previous/next week and Today navigation worked; tapping a block
  opened the event details.
- Weather: with no API key, the collapsed weather block is vertically centred
  with the analog clock. The configured-weather icon size was not visually
  checked (no API key on the emulator).
- Nextcloud calendar cache: after a successful mock load, the mock server was
  stopped and the application process restarted. The page still displayed the
  cached events (with the network error above them) instead of an empty
  page.
- Home: the page-bar action uses `scrollToPage` instead of the pager
  animation, and contact photos use an in-memory cache. The instant page jump
  was checked on the emulator; the photo cache could not be exercised because
  the emulator contact list was empty.
- Clock: all seven font choices were displayed as previews, the DSEG bold
  variant and the italic style switched the stored font correctly, the date
  toggle removed the date, and a cleared clock preference produced the orange
  default. The default-launcher row opened the Android 8 Home settings; the
  API 29+ role prompt was not run on this emulator session.
- Todo: a 142-character input was truncated to 120 characters, the task was
  saved with the full text, shown on four lines and persisted.
- Tvheadend on API 26 against the mock: the guide showed a bright red dot on
  the programme with `dvrState=recording`; the Recordings tab showed
  "Recording in progress" (with a red dot), "Upcoming recordings" and
  "Recent recordings" sections from `grid_upcoming`/`grid_finished`.
- Kodi on API 26: a former single configuration was migrated to a named
  configuration; with one or two instances the page opened on the list (no
  connection attempted), a tap connected and updated the header and
  `selected_id`, the name/list button returned to the list, an orientation
  change kept the current view, and the list reappeared after a restart. In
  French, with an existing instance edited, a failed connection test left
  Tester/Supprimer/Annuler/Enregistrer horizontal (two button rows).
- Background: a colour was applied to every screen and persisted; the overlay
  and blur sliders updated their values and the prefs; Reset cleared the
  preferences and restored 55% / 0. The photo background was later exercised
  with real images (a wide PNG, then a landscape JPEG with an EXIF
  `Rotate 90 CW` tag): it fills the screen edge to edge and, after the EXIF
  fix, displays upright; before the fix that second image rendered sideways,
  which is what the user reported as “not resized to the screen”. The blur
  rendering was not exercised with a real image.
- Notifications widget: notification access was granted through
  `enabled_notification_listeners`, an SMS notification was captured with its
  application label, title and text and displayed under Events; turning the
  setting off removed the widget. Notification removal was not exercised.
- Still not validated: a physical device, a real Nextcloud/CalDAV server, and
  media pages with real MediaStore content. The welcome is shown once to
  existing installations too (the completed flag did not exist before this
  version); it can be skipped. The release notes list and the Android
  `versionName` must be updated together for each published release.
