# Launcher Modular — Android

Native Android launcher (Kotlin + Jetpack Compose) for the Launcher Modular
design. This is a separate project: the Ubuntu Touch / desktop QML application
is not modified.

## Status

**M1C** — Home widgets:

- search bar for applications, contacts (with permission) and the web, with
  live arithmetic results (for example `12*3+4 = 40`); it does not grab
  focus (or open the keyboard) when Home is displayed;
- clock and date side by side with the weather: minimal analog clock (a
  simple circle with hour, minute and second hands) by default, tap to switch
  to digital, also selectable in the Home settings;
  the weather block has no card background and blends into the Home
  background; it shows the current conditions instantly and expands to feels
  like, humidity, wind and pressure on tap (OpenWeatherMap city, API key and
  units in the Home settings);
- two-column widget area modelled on the Lomiri Home: alarms, last calls and
  last messages on the left, events on the right; each section has an icon,
  a title and up to **3 items** by default (1–5 in the Home settings); call
  direction uses the font arrows `↙` (green, incoming) and `↗` (red,
  outgoing); tapping a call opens the dialer with its number, tapping a
  message opens the SMS conversation with its sender;
- favorite contacts (starred contacts, with their photo when available):
  tapping a contact flips its avatar (450 ms) to a larger 64 dp action panel
  with call and SMS buttons, and closes again after 2.5 s; favorite
  applications (selected in the Home settings);
- a grid of **all installed applications** below the favorites, sorted by
  name: tap to launch, long-press for the system application info; it can be
  hidden in the Home settings;
- a **wallpaper** chosen from the device (system document picker), applied to
  every screen behind a dark scrim, persisted across restarts and removable
  from the Home settings;
- Home settings screen: wallpaper, search engine, widget visibility, analog
  or digital clock, number of items per widget, weather, favorites,
  all-applications grid and permission status.

**M1** — configurable pages:

- declares the `HOME` / `DEFAULT` intent so Android can use it as a launcher;
- application icon based on the project `assets/logo.svg` (adaptive icon for
  API 26+ and legacy PNG mipmaps);
- bottom bar (48 dp row) with one icon per page (the original page artwork,
  20 dp, current page in orange), a 1 dp orange line along its top edge and
  the page-management action; no search or add button;
- pages are persisted and can be added, reordered, removed and navigated with
  a horizontal pager; the management dialog also adds pages (a second Home is
  refused);
- page types: **Home** (clock and date), **Clock** (large clock),
  **Notes** (Markdown editor with Nextcloud sync), **Nextcloud folders**
  (WebDAV browser), **Nextcloud calendar** (read-only CalDAV agenda),
  **Calendar** (read-only system agenda), **Todo**, **RSS**, **Music**,
  **Videos**, **Pictures** and **Folders** (SAF browser);
- French and English resources.

**Nextcloud folders.** The page browses one folder of the shared Nextcloud
account over WebDAV, with back navigation, refresh, multi-selection of files,
download into the app cache and the Android share sheet (FileProvider). The
account and starting folder are configured from the page; the connection is
tested before saving. The account is shared with Notes. Tested against the
local WebDAV mock, including nested folders.

**Notes — full-screen editor.** The note editor is a full-screen screen with a
back arrow, an editable title in the top bar, a preview/edit icon, a delete
action and a save-and-sync action when a Nextcloud account is configured. The
content field uses all the remaining space. Local changes are saved
automatically as you type (350 ms debounce) and when leaving the editor; the
Nextcloud synchronisation is only started by the explicit save-and-sync action.

**Notes — Markdown and Nextcloud.** Notes are edited as Markdown and can be
previewed in the editor (headings, lists, bold, italic, inline code and
links). The Notes page has a Nextcloud sync dialog (three-dot action) for the
server URL, user, app password and folder; the refresh action next to the add
button synchronises `.md` files over WebDAV (OkHttp, because Android's
`HttpURLConnection` rejects `MKCOL`/`PROPFIND`). The connection test shows a
green check or red cross next to the test button; Save reuses a successful test
when the fields are unchanged and tests again otherwise (it never saves after a
failed test). Without an account the refresh
button is greyed out but still opens the configuration dialog. The dialog can
show or hide the app password and tests the connection (URL, credentials and
folder access) before saving the configuration; a failed test keeps the dialog
open. The Notes page shows a persistent sync status (not configured, never
synchronised, last sync time), a progress bar while synchronising and the last
result or error. The sync is manual, uploads local notes, downloads files
created elsewhere and never deletes remote files. The app password is stored
in `SharedPreferences` in clear text, like the desktop version.

All the original page types now have an Android screen. The newer pages are
first functional versions:

- **Nextcloud calendar** is a read-only agenda; recurring events are not
  expanded and time zones are partially handled. No event creation/editing.
- **Calendar** is a read-only agenda using `CalendarContract.Instances`, with
  a day limit and calendar selection.
- **Todo** supports add, complete and delete, stored locally.
- **RSS** supports feeds, refresh and article opening; there is no offline
  cache yet.
- **Music** lists audio from MediaStore and plays with the platform
  `MediaPlayer`; playback stops when the Music page is left. There is no
  playlist/queue/shuffle management yet.
- **Videos** lists MediaStore videos and opens them externally.
- **Pictures** shows a MediaStore grid and a full-screen viewer.
- **Folders** uses the Storage Access Framework; the user chooses the root
  folder. Search and font settings are not ported yet.

Still not implemented: Android widgets (`AppWidgetHost`), background media
service, RSS offline cache, Nextcloud calendar writes/recurrence, backup and
dock. The Home widgets read the **system** call log, SMS and calendar; other
Nextcloud data will be added later. The notes are stored locally in
`SharedPreferences`; the Nextcloud for Notes is the WebDAV exchange described
above.

Tested on an Android 11 (API 30) and a first smoke test on Android 8.0
(API 26, Google APIs x86_64) emulators: set as home application,
page creation from the management dialog, page reordering and removal, note
creation and Markdown preview, Nextcloud sync configuration (password
visibility, connection test blocking a failed save, greyed-out refresh,
forget), sync status and last-sync display, and the network error path, Home
search, arithmetic
evaluation, Home settings, favorite application selection (checkbox and row,
add and remove), permission grants, application launch and back navigation.
The Nextcloud WebDAV exchange and Notes sync were validated against a local
mock (MKCOL, PROPFIND, PUT, GET, connection test before saving), and the
Nextcloud calendar against a mock CalDAV REPORT. They have not yet been run
against a real Nextcloud. RSS was validated against a local feed, Todo and
page navigation were exercised on the emulator. The MediaStore pages show
their permission/empty states, but the API 30 emulator currently exposes only
URI-granted media to this target SDK; real-device media access remains to be
validated. The weather card requires a real OpenWeatherMap API key; the
call/message/calendar widgets were tested with permissions granted but an
empty emulator database. Not yet tested on a physical device.

## Requirements

- Android 8.0 (API 26) minimum, compiled against API 35;
- JDK 17 or newer;
- Android SDK with `platform-tools`, `platforms;android-35` and
  `build-tools;35.0.0`.

The project is built with the Gradle wrapper. From this directory:

```
./gradlew assembleDebug
```

The APK is written to `app/build/outputs/apk/debug/app-debug.apk` (0.15.0 at the time of writing).

On a device, install it with:

```
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Then choose **Launcher Modular** as the home application when Android asks,
or in Settings → Applications → Default applications → Home.

## Notes

- The launcher only reads applications through `PackageManager`; it does not
  need the `QUERY_ALL_PACKAGES` permission.
- The M0 UI intentionally uses a dark placeholder background; the system
  wallpaper and the configurable pages come with the next milestones.
