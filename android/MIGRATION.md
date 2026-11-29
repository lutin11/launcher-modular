# Migration from the Lomiri application

This document records how the Android application is built, what was done for
the Home page, and the rules to follow for the remaining pages. The reference
sources are `qml/pages/*.qml`, their `Settings.qml`, `qml/widgets/` and
`docs/ARCHITECTURE.md` in the repository root.

## Architecture

- Kotlin + Jetpack Compose, `minSdk 26`, `compileSdk/targetSdk 35`.
- `LauncherApp.kt` hosts the horizontal pager, the page types and the shared
  UI (page bar, dialogs, application drawer).
- `PageType` and `LauncherPage` describe the persisted pages; `PageContent`
  maps a type to its composable.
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

- **Home** — done and tested.
- **Clock** — done.
- **Notes** — done: full-screen Markdown editor, local autosave, explicit
  save-and-sync, Nextcloud WebDAV sync.
- **Nextcloud folders** — done: shared account, WebDAV browse, nested folders,
  selection, download, FileProvider share. Tested on API 30 with a mock.
- **Nextcloud calendar** — first version: read-only agenda from CalDAV,
  calendar selection, shared account. No event creation/editing, recurrence
  expansion or full time-zone handling. Tested against a mock REPORT.
- **Calendar** — first version: read-only system agenda from
  `CalendarContract.Instances`, day limit and calendar selection.
- **Todo** — done: add, complete, delete, local persistence. Tested on the
  emulator, including persistence after restart.
- **RSS** — first version: feed list, refresh, RSS/Atom parsing, article
  opening. No offline cache. Tested with a local mock feed.
- **Music** — first version: MediaStore list, search, basic MediaPlayer
  playback. Stops when leaving the page; no playlists/queue/shuffle yet.
- **Videos** — first version: MediaStore list, search, external player.
- **Pictures** — first version: MediaStore grid and full-screen viewer.
- **Folders** — first version: SAF tree picker, browse, file sharing. No
  search or font/colour settings yet.

Known validation gap: on the API 30 emulator, the app's target SDK causes
`READ_EXTERNAL_STORAGE` to expose only URI-granted media; the MediaStore pages
therefore show permission/empty states there. Test media access on a physical
device (API 26–32) and on API 33+ with the granular media permissions.

## Testing and store quality

- Build with `./gradlew --no-daemon assembleDebug`.
- Test on `lm30` (API 30) and `lm26` (API 26); an API 26 Google APIs image is
  installed.
- WebDAV/CalDAV tests use a local mock on the emulator host (`10.0.2.2`).
  Debug builds only allow cleartext to that host through
  `app/src/debug/res/xml/network_security_config.xml`; release builds keep the
  default HTTPS policy.
- No test data, credentials or debug endpoints may remain in the release
  source or the final APK.
- Verify the empty/loading/error paths, permission denial, rotation, insets,
  font scale and back navigation.
- For F-Droid, keep the full launcher features and `READ_CALL_LOG`/`READ_SMS`.
  A Google Play variant would need those widgets removed or reworked.
