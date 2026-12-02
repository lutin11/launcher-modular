# Launcher Modular — Android

Native Android launcher (Kotlin + Jetpack Compose) for the Launcher Modular
design. This is a separate project: the Ubuntu Touch / desktop QML application
is not modified.

## Status

**Help and information** — settings pages:

- Help replays the welcome presentation;
- What's new is shown automatically when the application version changes and
  lists the new features and fixes for that version;
- About shows the version, the GPL-3.0 license link, the GitHub repository,
  the issue tracker and the original project;
- Contributors lists the original author, the maintainer and the historical
  translators of the Ubuntu Touch project.

**Welcome** — first-launch onboarding:

- a three-step welcome screen presenting the page/widget concepts and the
  Home features (search and calculator, widgets, favourites, wallpaper);
- the last step lets the user choose which pages to add; Home is always
  included. Existing pages are preselected, and Skip keeps the current pages;
- when a Nextcloud page is selected, the same step offers the shared
  Nextcloud URL/user/app-password fields; the Nextcloud calendar page still
  asks for its calendars on first open.

**M1C** — Home widgets:

- search bar for applications, contacts (with permission) and the web, with
  live arithmetic results (for example `12*3+4 = 40`); it does not grab
  focus (or open the keyboard) when Home is displayed;
- clock and date side by side with the weather: minimal analog clock (a
  simple circle with hour, minute and second hands) by default, tap to switch
  to digital, also selectable in the Home settings;
  the weather block has no card background, blends into the Home background
  and is centred with the clock when collapsed; its icon scales with the
  clock width, and it expands to feels like, humidity, wind and pressure on
  tap (OpenWeatherMap city, API key and units in the Home settings);
- two-column widget area modelled on the Lomiri Home: alarms, last calls and
  last messages on the left, events on the right; each section has an icon,
  a title and up to **3 items** by default (1–5 in the Home settings); call
  direction uses the font arrows `↙` (green, incoming) and `↗` (red,
  outgoing); tapping a call opens the dialer with its number, tapping a
  message opens the SMS conversation with its sender; tapping the next alarm
  opens the system alarm list (even without the Clock page), and tapping an
  event opens it in the system calendar application;
- favorite contacts (starred contacts, with their photo when available):
  tapping a contact flips its avatar (450 ms) to a larger 64 dp action panel
  with call and SMS buttons, and closes again after 2.5 s; contact photos are
  kept in an in-memory cache so returning to Home does not decode them again;
  favorite
  applications (selected in the Home settings);
- a grid of **all installed applications** below the favorites, sorted by
  name: tap to launch, long-press for the system application info; it can be
  hidden in the Home settings;
- a **background** that is a photo chosen from the device (system document
  picker), a plain colour, or the default theme, applied to every screen and
  persisted across restarts; the photo is drawn full-bleed (it covers the
  whole screen, edges cropped, and is first rotated according to its EXIF
  orientation so camera photos display upright); a photo gets a dimming
  overlay and an optional blur (downscale/upscale, so it works on every
  supported API without RenderScript), both adjustable with sliders, plus a
  reset to defaults;
- a **notifications** widget under Events, hidden by default: it shows the
  latest system notifications received through a `NotificationListenerService`
  (application label, title and text, up to the widget item count) and opens
  the originating application on tap; without notification access it shows a
  grant action that opens the system listener settings;
- Home settings screen: background, search engine, widget visibility,
  analog or digital clock, number of items per widget, weather, favorites,
  all-applications grid, notification access and permission status.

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
  (WebDAV browser), **Nextcloud calendar** (read-only day/week/month CalDAV
  calendar),
  **Calendar** (read-only system agenda), **Todo**, **RSS**, **Music**,
  **Videos**, **Pictures**, **Folders** (SAF browser), **TV guide**,
  **Kodi** and **Tvheadend**;
- French and English resources.
- Settings include a **default launcher** action: Android shows its own
  confirmation/settings screen; the application cannot replace the current
  home app silently.

**Clock.** The settings list the current font and all six original DSEG7
variants (regular, bold, italic, bold italic, light, light italic) as live
`88:88` previews instead of names, with normal/bold/italic/bold italic/light/
light italic styles, size, colour, and a date visibility switch. The default
colour is the original Lomiri orange. The full-screen clock remains available.

**Nextcloud folders.** The page browses one folder of the shared Nextcloud
account over WebDAV, with back navigation, refresh, multi-selection of files,
download into the app cache and the Android share sheet (FileProvider). The
account and starting folder are configured from the page; the connection is
tested before saving. The account is shared with Notes. Each folder row has a
download action that recursively fetches its contents, builds a ZIP archive
and opens the Android share sheet, like the selected-file download. The last
listing of each visited folder is kept on disk: returning to the page shows it
immediately, and only the refresh action (icon or pull-to-refresh) queries the
server again. Tested against the local WebDAV mock, including nested folders.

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
result or error. The sync is manual, uploads local notes and downloads files
created elsewhere. Long-pressing a note in the list offers to delete it: with
a configured Nextcloud account and a synced note, the Markdown file is
deleted over WebDAV before the local note is removed; an unsynced note is
removed locally. The app password is stored in `SharedPreferences` in clear
text, like the desktop version.

All the original page types now have an Android screen. The newer pages are
first functional versions:

- **Nextcloud calendar** is a read-only calendar with **Day**, **Week** and
  **Month** views (month by default), previous/next period and Today
  navigation. The day view lists the events, the week view is a time grid with
  an all-day strip, and the month view shows event titles in a 6-week grid.
  It keeps its own per-page CalDAV address, user and password settings (the
  shared Nextcloud account fills them by default), plus calendar selection.
  With no selected calendar it does not load events and opens its settings;
  at least one calendar must be checked. It loads 60 days back and 180 days
  forward. Synchronisation skips the calendar-home discovery on refresh,
  queries the selected calendars in parallel and keeps the last result in
  memory and on disk; reopening the page shows that cache and only the
  explicit refresh action queries the server again. Recurring events are not
  expanded and time zones are partially handled. A tap on an empty half-hour slot in the Week view
  opens a creation dialog (title, location, description, duration and target
  calendar) and writes a one-off VEVENT to the selected CalDAV calendar.
  Editing and deleting existing events, recurrence expansion and full
  time-zone handling are still missing.
- **Calendar** is a read-only agenda using `CalendarContract.Instances`, with
  a day limit and calendar selection.
- **Todo** supports add, complete and delete, stored locally; a task name can
  be up to 120 characters and is displayed on up to four lines.
- **RSS** supports feeds, refresh and article opening; articles are cached on
  disk and shown when the page is reopened, so a fetch only runs when there is
  no cache, after the settings dialog is saved, or on the refresh action (icon
  or pull-to-refresh). Emptied feeds cannot be repopulated by a fetch still in
  flight.
- **TV guide** reads an XMLTV source (plain XML, GZIP or ZIP) and shows a
  channel-by-channel programme grid for today and the next day, with
  previous/next day navigation and programme details. The source defaults to
  a built-in preset for the detected country (France uses XMLTV.fr, the
  United Kingdom uses the Freeview EPG and the United States uses the Kanya
  guide); any other country can use a custom URL. The source is downloaded
  once, cached on disk and parsed as a stream, and the channel list can be
  searched and selected. After each refresh the cached file is trimmed to the
  selected channels only (gzip, a fraction of the full download); widening the
  selection to a channel missing from that trimmed cache starts a new complete
  download. The grid only composes the programme blocks around
  the visible time window (plus a margin), so a dense source scrolls smoothly
  whatever the number of channels. Programme descriptions remain in their source
  language. There is no M3U stream playback and no automatic refresh.
- **Kodi** controls a Kodi web server over JSON-RPC: host, port, optional
  credentials and HTTPS, connection status, current media with progress,
  play/pause, stop, previous/next, 10-second seeks, volume/mute and a
  directional pad with Back/Home/Info/Menu. Several named instances can be
  stored; whenever at least one exists, the page opens on the instance list
  (no connection is attempted until a tap, so an absent server costs
  nothing), even with a single instance; the header name or the list icon
  returns to that list. Each row can be edited or deleted, and the list adds
  instances (a former single configuration is migrated automatically).
  Settings include a connection test, with a two-row button block so the
  labels never collapse. Kodi's web server must be enabled in Kodi
  (Settings → Services → Control → Allow remote control via HTTP). The Kodi
  and Tvheadend passwords are stored in `SharedPreferences` in clear text,
  like the Nextcloud app password.
- **Tvheadend** connects to the Tvheadend web API with any URL, port or base
  path (HTTPS included, for example `https://tv.example.com`), optional
  authentication (Tvheadend's HTTP Digest challenge, with Basic as a fallback)
  and a maximum channel count. The guide loads a two-day EPG
  window using the server-side EPG filters, shows the programme grid and lets
  the user record a programme; a programme being recorded has a red dot in the
  grid. The Recordings tab splits recordings into **in progress**, **upcoming**
  and **recent** (finished) sections, with a red dot on an active one; it can
  cancel a scheduled or active recording and delete a finished one. The first
  DVR profile returned by the server is used for one-off recordings.
- **Music** is a file browser over the shared `Music` directory, like the QML
  version: sub-directories are opened one level at a time (Back walks up the
  tree) and audio files are recognised by extension (mp3, ogg, oga, opus,
  flac, m4a, m4b, aac, wav, weba), with no dependency on the MediaStore index,
  so files the system never indexed remain visible and playable. Their title,
  tags and duration come from `MediaMetadataRetriever`. The search field walks
  the whole tree and shows each match with its folder. Play on a track queues
  the current folder through the platform `MediaPlayer` in an activity-scoped
  player: playback continues when another page is swiped to. Selection, a
  queue with previous/next, shuffle and repeat (off/one/all), seeking and
  named playlists saved in `SharedPreferences` (save, load, delete) work on
  top. There is no media-session/notification controls yet.
- **Videos** lists MediaStore videos and opens them externally.
- **Pictures** shows a MediaStore grid; a double tap opens a full-screen
  viewer where left/right swipes (or the edge arrows) move to the previous or
  next picture; turning the phone keeps the viewer open on the same picture.
  Grid previews come from a shared in-memory thumbnail cache (LRU, 1/8 of the
  heap): on Android 10+ the system thumbnail is fetched directly instead of
  re-decoding the picture, older versions decode it once with a sample size,
  and at most four decodes run concurrently.
- **Folders** uses the Storage Access Framework; the user chooses the root
  folder. Listings are kept in memory while the app runs, so returning to the
  page does not re-read the tree unless the refresh action is used. Search and
  font settings are not ported yet.

Still not implemented: Android widgets (`AppWidgetHost`), background media
service, RSS/TV background updates, Nextcloud calendar edit/delete/recurrence,
backup and dock. The pages that load remote data keep it in memory or in a
local cache and do not run background refreshes: reopening a page reuses the
cache until the refresh icon or pull-to-refresh is used. The Home
widgets read the **system** call log, SMS, calendar and notifications (through
a `NotificationListenerService` the user must enable in the system settings);
other
Nextcloud data will be added later. The notes are stored locally in
`SharedPreferences`; the Nextcloud for Notes is the WebDAV exchange described
above.

Tested on Android 11 (API 30) and Android 8.0 (API 26, Google APIs x86_64)
emulators: first-launch welcome (page selection, Nextcloud account, keyboard
insets, Finish and Skip), set as home application,
page creation from the management dialog, page reordering and removal, note
creation and Markdown preview, Nextcloud sync configuration (password
visibility, connection test blocking a failed save, greyed-out refresh,
forget), sync status and last-sync display, and the network error path, Home
search, arithmetic evaluation, Home settings, favorite application selection
(checkbox and row, add and remove), permission grants, application launch and
back navigation, clock full-screen mode, alarm and event shortcuts from Home,
note deletion from the list, the Help replay, and the What's new/About/
Contributors settings pages. The What's new page appeared once, saved the
version and did not reappear after relaunch. The Nextcloud calendar month,
day and week views were checked with mock events, including previous/next
week and Today navigation; the calendar page issues a direct REPORT on
refresh instead of a calendar-home PROPFIND. The collapsed weather block was
checked without an API key (centred with the clock). An event was inserted in
the emulator CalendarProvider to test the calendar shortcut.
The Nextcloud WebDAV exchange and Notes sync were validated against a local
mock (MKCOL, PROPFIND, PUT, GET, connection test before saving), and the
Nextcloud calendar against a mock CalDAV REPORT. They have not yet been run
against a real Nextcloud. RSS, the TV guide, Kodi and Tvheadend were validated
against local mocks: a ZIP XMLTV source with channel selection, two-day grids
and day navigation; Kodi JSON-RPC status, play/pause and volume; Tvheadend
Digest authentication, EPG filtering, DVR profile selection, scheduling,
cancellation and the upcoming/finished lists. The Nextcloud folder ZIP
download was checked with nested folders, and the calendar Week slot dialog
was checked with a CalDAV PUT returning 201. `https://tv.cgdk.ovh` was
reachable and returned its authentication challenge, but no real Tvheadend
credentials were available, so
recording against that server remains to be validated. Todo and page
navigation were exercised on the emulator. The MediaStore pages show
their permission/empty states, but the API 30 emulator currently exposes only
URI-granted media to this target SDK; real-device media access remains to be
validated. The weather card requires a real OpenWeatherMap API key; the
call/message/calendar widgets were tested with permissions granted but an
empty emulator database. Not yet tested on a physical device.

The Todo 120-character limit and four-line display, the Tvheadend red dot and
the three recording sections, and the Kodi configuration migration/add/select/
delete flow were checked on the API 26 emulator against local mocks. The
background colour, overlay, blur sliders and reset were checked on the
emulator; the photo background was later exercised with generated test
images: a wide PNG drawn full-screen, and a landscape JPEG carrying an EXIF
`Rotate 90 CW` tag, which the fixed decoder displays upright (band colours
sampled at the screen edges) where the previous code showed it sideways and
badly cropped. The blur rendering itself was not exercised with a real
image. The notifications widget was checked by granting listener access
and posting an SMS notification: it appeared under Events when enabled,
displayed the application, title and text, and disappeared when the setting
was turned off. Removing a notification (its removal callback) was not
exercised on the emulator. The Music page was checked on the API 26 emulator
with generated WAV, MP3 and OGG files under `Music` and nested subfolders
(`Music/Album/CD`, deliberately left un-indexed): browsing two directory
levels and Back up the tree, the un-indexed OGG files listed with duration,
folder rows aligned on the same grid as the track rows, play of an OGG with
the whole folder as queue (start at the tapped track, automatic advance),
recursive search from any folder with the folder shown under each match
(`Profond.wav` found from the root two levels down), select and deselect all,
play/pause/stop and clear, and the queue count updated by selection. The
search field filters with a short debounce and the keyboard stays hidden until
a field is tapped. Lock-screen or notification playback controls
do not exist yet.

## Requirements

- Android 8.0 (API 26) minimum, compiled against API 35;
- JDK 17 or newer;
- Android SDK with `platform-tools`, `platforms;android-35` and
  `build-tools;35.0.0`.

The project is built with the Gradle wrapper. From this directory:

```
./gradlew assembleDebug
```

The APK is written to `app/build/outputs/apk/debug/app-debug.apk` (0.15.2 at the time of writing).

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
