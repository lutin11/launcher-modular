# Known issues and backlog — Launcher Modular

Full list of identified defects and improvement candidates, with a prioritized
backlog. Stable architecture documentation lives in `ARCHITECTURE.md` (its
§13 summarizes this list).

> Snapshot produced by **static analysis** of the `develop` branch (version
> `2.5.0`). No build, desktop run or device test was used to produce it.
> **Re-verify each item against the current code before working on it**: some
> may already be fixed, and severity may have changed. Per `AGENTS.md`, do not
> "fix" these issues as a side effect of another task: report them first.

Maintenance: when an item is fixed, remove it here (or mark it `fixed in
<x.y.z>`) and update the summary in `ARCHITECTURE.md` §13 if it still lists it.

## 1. Security (high priority)

> Status (2026-11): items 1 to 4 were addressed on branch
> `feature/security-hardening` — see `SECU.md` for the full treatment, the
> remaining residual risks and the validation still to be done on a device.
> The `unconfined` template itself is unchanged (deliberate decision, below).

> The `unconfined` AppArmor template (`launchermodular.apparmor`) is a
> **deliberate decision, not an issue**: the app's purpose — running shell
> commands (`Terminalaccess`, `terminal:///` icons, Libertine launching) and
> inventorying files owned by other packages (`.desktop` files, Libertine
> containers) — is incompatible with click confinement (policy groups alone
> cover typed accesses like contacts, calendar, history or media dirs, but
> never arbitrary execution). The OpenStore explicitly supports this case:
> apps with extra privileges go through a manual review including a
> source-code review, which requires the app to be open source (this app is
> GPL-3.0) and a justification — see <https://open-store.io/submit/> and
> <https://docs.ubports.com/en/latest/appdev/platform/apparmor.html>. The
> decision is documented in `ARCHITECTURE.md` §10; do not re-flag it.
> Consequence to stay aware of: custom pages and custom icons inherit the
> same unrestricted access.

1. **sudo password through a QML dialog** (`qml/pages/Home.qml` +
   `Terminalaccess.inputLine`): the password (default `phablet`) is typed into
   an app text field (`echoMode: TextInput.Password`, so masked) and piped to
   `sudo -S` on stdin. The field's placeholder reveals the default password
   (`"Enter password (by defaut : phablet)"`, hard-coded and untranslated —
   only an obsolete entry survives in `po/ta.po`). Detection of the sudo
   prompt relies on matching the exact stderr line
   `"[sudo] password for phablet: "` (`terminalaccess.cpp`), so the whole
   mechanism breaks on any account other than `phablet`. Fragile by design;
   at minimum remove the default password from the placeholder, ideally
   restrict commands to an allow-list and drop the `sudo` path.
   *Fixed on `feature/security-hardening`*: placeholder and labels translated,
   prompt matched by regex with `LC_ALL=C` (any account/locale), allow-list of
   commands enforced in C++ unless developer mode is on, package name
   validated. `pkexec` remains a possible future step (see `SECU.md` S1).
2. **Stored credentials**: Nextcloud, Kodi and TVHeadend passwords are
   encrypted with `SecureStore` (AES-256-GCM); the 0600 key file lives next to
   the settings, so a local attacker able to read the whole profile can still
   decrypt them. Credentials are sent as `Authorization: Basic` over WebDAV /
   JSON-RPC; `https` is not enforced in the settings pages. Recommend an app
   password where the server supports one.
   *Fixed on `feature/security-hardening`*: SecureStore never falls back to
   plain text (storage refused with a visible message when the key is
   unavailable), `apiOpenWeatherMap` joins the encrypted keys and is migrated,
   weather forecasts use https, http-plus-credentials warnings in the server
   settings, response size capped (see `SECU.md` S2/S3).
3. **JavaScript evaluation of user input** (`plugins/CalculatorHelper/`):
   the expression is filtered by a restricted regex before
   `QJSEngine::evaluate`, which limits the risk, but "eval on user input"
   stays a fragile pattern (the regex allows `\s`, hence newlines, and the
   input is evaluated multi-line). A dedicated arithmetic parser would be
   safer.
   *Fixed on `feature/security-hardening`*: the regex no longer accepts
   newlines (spaces only), so the evaluated expression is strictly single-line
   (see `SECU.md` S5). A dedicated parser stays an improvement candidate.
4. **`Qt.openUrlExternally` on custom-icon actions** (`qml/pages/Home.qml`):
   a custom icon's action string is passed as-is (arbitrary schemes accepted;
   a `browser:///` prefix is stripped in one branch). The search bar is *not*
   affected: it checks `startsWith("http://"/"https://")` before opening the
   text directly and sends everything else, URL-encoded, to the configured
   search engine. Residual risk: imported icon collections carrying exotic
   schemes — validate the scheme at icon creation or at launch.
   *Fixed on `feature/security-hardening`*: shared validator
   `qml/helpers/UrlGuard.js` — schemes checked at icon creation and at launch;
   RSS item URLs limited to http/https; IPTV streams to http/https/rtsp/rtmp;
   `internal:///` limited to bundled pages and `~/.launchermodular/pages`
   (see `SECU.md` S4/S9).

## 2. Responsiveness and robustness

1. **Probable UI freeze when launching a Libertine app**
   (`plugins/LibertineLauncher/`): `launchLibertineApp` creates a
   `LibertineWorker` and calls `worker->run()` **synchronously on the GUI
   thread**; `run()` ends with `waitForFinished(-1)` — if `lomiri-app-launch`
   stays alive while the app runs, the launcher UI freezes. The class name
   and the `QThread` includes suggest threading was planned but never
   wired. The `new`'d worker is also never deleted (one object leaks per
   launch). → Reproduce, then move to `QThread`/`QtConcurrent` or stop
   waiting for the process.
2. **`Terminalaccess` blocks the GUI thread**: `start()` (`_proc.kill()`,
   `waitForFinished(5000)`, `waitForStarted(5000)`) and `outputUntilEnd()`
   (`waitForFinished()` — 30-second default timeout) are synchronous calls
   made from QML; slow commands freeze the interface for up to 30 seconds.
3. **`Terminalaccess` is a singleton with a single `QProcess`**: two
   concurrent commands (music cache + uninstall…) interfere; `_proc.kill()`
   at the start of `start()` can kill an unrelated running command.
4. **`rssFeedChanged` is never declared**: `qml/pages/Rss.qml` and
   `qml/pages/rss/Settings.qml` read/write
   `launchermodular.settings.rssFeedChanged`, but the property does not exist
   in the `Settings` block of `qml/Main.qml`. With `Qt.labs.settings`
   (C++ `QQmlSettings`), assigning an undeclared property fails at runtime:
   the "reload feeds after change" mechanism likely only works by accident
   (reload on page visibility).
   **Fixed on branch `ergonomie` (December 2026)**: the property is now declared
   in the `Settings` block of `qml/Main.qml`, and removing a feed sets it too, so
   the page no longer keeps showing the articles of a feed that is gone.
   `appSettings.feedCacheTimeout`, read at the same place to size the feed
   cache (`qml/pages/Rss.qml`, `cachingTimeMiliSec`), is undeclared for the
   same reason: verified on desktop, where assigning it fails with
   `Cannot assign to non-existent property "feedCacheTimeout"`. The binding
   therefore evaluates to `NaN`, `age < NaN` is always false, and the cached
   response is never considered fresh: every visit to the page downloads all
   the feeds again. That also multiplies the exposure to item 8. Fixed on the
   same branch: the window stopped being a setting nothing could write. It has
   moved twice since, and the current contract is the engine's (December 2026,
   `docs/work/rafraichissement-periodique/`): `cachingTimeMiliSec` is set once,
   in `qml/Main.qml`, to `dataRefresher.periodMs` — one global period
   (`settings.dataRefreshMinutes`) — and no page writes it any more. A reload
   the user asks for says so per request (`send(..., { bypassCache: true })`).
   With the period off (« Never ») nothing is fresh, so every request goes to
   the network, while an offline page still falls back on the stored answer
   (`onlyReturnFreshCache`, `qml/Main.qml`). The decisions themselves live in
   `qml/helpers/CachePolicy.js`, covered by Node tests.
   Verified on desktop (branch build, local RSS server, 2026-12-04): the timed
   reload fires at the configured interval (60 s with the period at 1 minute, under
   the setting name of that date) and
   fetches once per shot. Note for whoever tests this on a desktop:
   `updateFeed()` keeps the older guard « `Connectivity.status === Offline` →
   keep the cached articles », and `Lomiri.Connectivity` reports `Offline` inside
   the clickable container, where the articles come from the cache. The timed
   reload is thus observable end to end only on a device, or with that guard set
   aside for the test.
5. **Raw `AppInfo*` pointers exposed to QML** via `QQmlListProperty` —
   **diagnosed and fixed on branch `ergonomie` (December 2026)**. Mechanism,
   confirmed by the RPM cores of 2.5.0-25 (SIGSEGV in
   `AppInfo::haveProp/getProp` ← `AppHandler::permaFilter/reloadFav`, during
   the asynchronous incubation of a page) and reproduced on desktop (core
   with the same signature): the custom icons of `Home.qml` create `AppInfo`
   objects **owned by the Repeater/Loader** and push them into
   `AppHandler._appinfos`; when the instance holding them is destroyed — the
   circular clone of Home (adjacent when reaching the last page by swipe or
   arrow keys), the Repeater reset of `refreshHomePage()`, or the Remove
   dialog — the C++ lists keep dangling pointers (`reloadFav`/`permaFilter`/
   `sort` then dereference freed memory → crash), while the inverse path
   (`reload()`/`permaFilter()` doing `qDeleteAll`/`delete` on entries QML
   still owns) deleted live QML objects. Fix: `AppHandler` now tracks the
   borrowed (`_qmlOwned`) entries, connects `QObject::destroyed` to remove
   them from all three lists, and deletes only the objects it created
   itself; `at_appinfo`/`at_fav_appinfo` bound-check the index. The crash
   requires at least one custom icon — if a crash on the last page is ever
   observed **without** any custom icon, look elsewhere. Follow-up (not a
   crash): while the Home clone is active it pushes its own copies of the
   custom icons into the shared inventory (visible duplicates until the
   clone is destroyed).
6. **Root ListModels saved only in `Component.onDestruction` of
   `Main.qml`**: a crash or `SIGKILL` loses the latest
   pages/favorites/icons changes. Save on every mutation (as the custom-icon
   dialog already does).
   *Partially fixed December 2026*: leaving the home settings through Escape
   or the system back popped the page without running its `backHandler`, so
   favorite additions were only kept until the next crash; `home/Settings.qml`
   now also writes `settings.favoriteApps` in `Component.onDestruction`. Page
   and custom-icon changes still wait for the destruction of `Main.qml`.
7. **`LibertineWorker::run()` re-injects `DISPLAY` with a `":0"` default**
   (`TODO` in the code) — fragile under Wayland/XWayland.
8. **Crash while an arrow key is held on — `QtQuick.XmlListModel`
   (RSS page; fix applied December 2026, awaiting a device test)**. After the
   `AppInfo` fix (item 5), two new cores of `2.5.0-26` (pids 651193 and
   661636, same stack twice) crashed somewhere else: SIGSEGV inside
   `libqmlxmllistmodelplugin.so` (Qt 5.15.13, the plugin shipped in the
   AppImage/RPM). Frame #11 is the code that calls
   `QAbstractItemModel::beginInsertRows`/`endInsertRows`, i.e.
   `QQuickXmlListModel::replyFinished()`; frames #2-#4 are a call from that
   handler into a JavaScript method (`QQmlEngine` `QObjectMethod`), and frames
   #0-#1 are the plugin doing `qmlContext(this)` -> `QQmlContext::engine()` and
   reading `engine + 0x10` while the engine pointer is null (the disassembly at
   `+0x122cc`/`+0x122d9` shows the sequence, with no null check). In other
   words: a reply is processed by an `XmlListModel` whose QML context is
   already gone, and the JavaScript handler runs one step too late. Confirmed
   by the reporter: removing the RSS page and the weather widget makes the
   crash disappear.
   Why RSS is the exposed one: its `RssChannel`/`RssChannelItems` models are
   created with `createObject(null)`, so they have no parent and do not die
   with the page, and their `statusChanged` handler refers back to the model -
   the pair only dies when the garbage collector breaks that cycle, which can
   happen after the page's context is gone. Pages are loaded by
   `Loader { active: displayDistance <= 1 || keepAlive }` in `qml/Main.qml`, so
   holding a direction key destroys and recreates the neighbours in a loop, and
   item 4 makes every visit download all the feeds again. The weather widget
   and the TV guide were checked and need nothing: their models are declared
   inline in the document, so they are children of the item and die with it,
   reply included.
   Fix applied in `qml/pages/Rss.qml`: every model the page creates is tracked
   in `openModels` and released through `releaseModel()`, which cuts the
   request first (`source` and `xml` set to `""`) and refuses to act twice on
   the same model; `Component.onDestruction` releases whatever is still open
   while the context is still alive. Verified: on desktop the page still reads
   a feed and lists its articles (15 items from a local test feed), and
   `qmllint` is clean. Not verified: the plugin crash itself was never produced
   on this desktop profile - a fake feed with a 5-second reply, four forced RSS
   pages and a timer changing the page every 350 ms did not crash it. The fix
   closes the race window in a way consistent with the stack; it is not a
   demonstrated cure and needs a device test with feeds configured, holding a
   direction key.
9. **Configuration bar and first-run hint — fixed December 2026, awaiting a
   device test**: this entry described `bottomBarSettings` as a
   `QtQuick.Controls 2` `Drawer` opened with `visible: view.count > 1`, which
   hid the only entry point to `Settings.qml` and `Pagemanagement.qml` on a
   single-page (fresh) install and lost that binding on the first
   `bottomBarSettings.close()` of its six buttons. Neither applies any more:
   the bar is a plain `Item` driven by a `position` real (`open()`/`close()`,
   `y: parent.height - position * height`), the drag on the bottom edge opens
   it whatever the page count, and the comment above the item records why a
   `Drawer` cannot be used at all (its popups are rotated by `QQuickOverlay`
   when the window is wider than tall). The hint "Drag up on the bottom bar to
   configure the launcher" is no longer bound to `firstRun` alone either: it
   stays hidden while the launcher has more than the single default page, and
   the first added page writes `firstRun = false`, so it does not come back.
   Verified on desktop (container, 20.04 framework): a fresh profile keeps the
   hint, adding a page in "Manage pages" removes it at once, `firstRun=false`
   lands in the settings file, and the hint is still hidden after a restart.
   Not verified on a device. (The guided tour, `qml/components/Tutorial.qml`,
   still explains the swipe-up gesture.)
10. **Crash when deleting a favourite, a task or a playlist — fixed December
    2026, awaiting a device test**: the device cores (SIGSEGV inside
    `libLomiriToolkit.so.5`, mouse release path of `UCListItem`, e.g. core
    48270 at `+0xde74e`) and the `image://theme/view-grid-symbolic` warnings
    have one mechanism: the delete `Action` was declared **inside the list
    delegate**, while the Lomiri popover opened for the swipe or the context
    menu (`ListItemPopover`/`ActionSelectionPopover`) keeps a raw C++ pointer
    to the Action of each row. Clicking Delete removes the model row, the
    delegate and its Action die, and the popover — still clickable for a
    moment while it hides — dereferences the freed Action on the next click.
    Reproduced deterministically on desktop (Xvfb harness with the framework
    of the clickable image: right click on a row, click Delete, click the row
    again 30 ms later → same crash offset as the device core). Fix applied in
    `qml/pages/home/Settings.qml`, `qml/pages/Todo.qml` and
    `qml/pages/music/PlaylistsView.qml`: the delete Action now lives at page
    level and survives the delegate; `UCAction::triggered(value)` carries the
    index of the row it was triggered from, and a 600 ms re-trigger guard
    prevents the hiding popover from deleting the neighbour shifted into the
    same index. Verified: the three files compile in the clickable image, and
    the desktop harness shows no crash with the page-level pattern (single and
    double clicks, both rows). Not verified on a device: swipe deletion,
    context-menu deletion and the fast double-tap. The `view-grid-symbolic`
    warning itself is cosmetic: the drag delegate of `ListItemStyle.qml` asks
    the icon theme for that name, which non-Ubuntu-Touch themes lack.
    A second desktop mechanism, observed while reproducing the favourite
    bugs ("adding an app removes the previous one", "a long press on a row
    opens the weather settings"): a double click of « Add a favorite
    application » opened the picker twice, and the second dialog lingered
    invisibly under the first, so a later click meant for another control hit
    one of its rows; likewise a gear double click pushed the settings page
    twice. The visible trash button of the favourite rows also removes the
    reason to keep a popover open while the list mutates. Guards added in
    December 2026: `home/Settings.qml` ignores an Add re-trigger for 600 ms;
    the picker rows ignore clicks arriving less than 600 ms after the dialog
    popped up (the second click of a double click lands on the dialog that
    just covered the button), so a double click followed by one deliberate
    row click adds exactly one app; and `openCurrentPageSettings()` in
    `Main.qml` debounces the settings push the same way. Verified on desktop
    (XTEST sequences: double click Add then pick one row adds exactly one
    app; double click gear pushes one page; trash deletes exactly its row;
    long press on a row toggles the drag mode). Not verified on a device.

11. **A page swipe that drifts vertically is swallowed by a scrollable page**
    (measured December 2026 on desktop, Qt 5.15.13, reported from a OnePlus
    N10): `homeFlickable` (`qml/pages/Home.qml`) fills the page and its
    vertical bounds can be dragged (rubber band, which is what `PullToRefresh`
    uses). While it holds the press it keeps any drag with enough vertical
    movement, and the pager (`view` in `Main.qml`) only receives drags that are
    perfectly horizontal: Qt gives the innermost Flickable first refusal and
    offers no hint in Qt 5 — `Flickable.possibleFlickOrientations` exists from
    Qt 6 only, and the target image has no pointer handlers (`Qt.labs.handlers`
    is absent, verified in `clickable/amd64-ut24.04-1.x`, Qt 5.15.13).
    Synthetic drags of 340 px on desktop: a 60 px vertical drift still changes
    the page, 120 px and 200 px do not (Home rubber-bands ~50 px down instead).
    The Music page behaves the same (`searchMusicView`, a full-page ListView).
    Pages whose list sizes itself to its content (`Calendar.qml` uses
    `height: contentHeight`) are not affected. Measured candidate:
    `flickableDirection: Flickable.AutoFlickIfNeeded` on `homeFlickable` makes
    the 120 px and 200 px drifts change the page again (3/3) and keeps vertical
    scrolling when the content is taller than the view, but disables
    pull-to-refresh while the content fits the screen (no overshoot at all);
    removing `PullToRefresh` alone changes nothing for the swipe. The choice is
    a gesture-priority decision for the maintainer, and any variant still has
    to be verified on a device. Until then the reachable alternatives are the
    bottom bar (tap an icon) and a swipe on the bar itself.

12. **First wrap-around swipe after a launch returned to the first page, and the
    wrap could show an empty page — fixed December 2026, validated on the N10**
    (reported from a OnePlus N10: a left swipe on Home slid to the neighbour and
    came back to Home on release; a swipe from the last page towards Home
    sometimes showed an empty page). Two defects in the invisible jump that moves
    the pager off a clone entry (`settleViewIndex` / `clampViewIndex` in
    `qml/Main.qml`):
    - the jump always targeted `lastRealIndex`, but `ignoreCloneIndex` stays armed
      until a real page has been current once, so on a launch without any page
      change the clone reached by the first swipe was never remembered and the
      jump went back to page 0 — the swipe looked swallowed. Measured on desktop
      with the 12-page test profile: first left swipe `TRCLAMP … lastReal=0
      ignoreClone=true` → back to index 1; the second identical swipe reached
      index 12. The jump now follows the clone it landed on when a swipe got
      there, and keeps using the remembered page when the ListView parked its
      index on its own (rebuilding the page list).
    - the destination delegate is not a neighbour of the clone it duplicates, so
      its `Loader` was asleep and the jump landed on an empty delegate (measured
      `contenu=VIDE`) until the page finished building — the window background on
      screen for as long as that takes, which a phone makes visible. The entry is
      now woken up before the jump and the jump waits for it (bounded retries).
    Two more causes came out of an instrumented build on the same phone, where a
    half-screen swipe showed Home for a moment and then the window background:
    - the jump wrote the position while the pager was still decelerating. A short
      swipe leaves a flick running: `goToDisplay()` cancelled it, wrote its
      position, and the flick finished its course somewhere else. The jump is now
      done at rest (`settleViewIndex` returns while `moving` or `dragging`, and
      `onMovementEnded` runs it again).
    - the jump computed the position as `index * width`. That assumes the row
      starts at 0 with no gap, which the device broke: the log measured
      `contentWidth=16200` for 13 entries of 1080 and the target entry at
      `x=3240`, so the jump parked the view in 2160 px of empty content in front
      of the first page — the window background, i.e. the blank page (the phone
      gives the window its real size just after the launch, from 945×1468 to
      1080×2183). The position is now read on the delegate (`entryAt(index).x`).
    Verified on desktop: launch still opens on Home; 12 swipes left and 12 swipes
    right walk every page and both ends of the cycle land where they should; every
    settle reports a destination that has content; short flicks (200 px in 4 steps,
    the case that failed) cross both clones eight times running with `contentX`
    equal to the delegate position, at rest; five window sizes from 360×640 to
    768×1024 behave the same. Verified on the OnePlus N10: TvGuide to Home with a
    half-screen swipe keeps Home. Not verified on other devices or resolutions
    than the N10 and the desktop window sizes above.

13. **Removing a page moved the launcher one page ahead, so the page settings
    gear offered another page — fixed December 2026, awaiting a device test**
    The pager remembers the page the user is reading (`lastRealIndex`) to put it
    back after the page model changes, by its **number**. Removing a page anywhere
    before it shifts every later index by one, so the remembered number named the
    next page. Measured on desktop with a 5-page profile, on Clock: deleting
    Calendar left the launcher on Pictures (`engrenage … pages=3 page=Picture.qml`
    with `lastReal=2` unchanged), and everything derived from the index followed —
    the header gear opened the configuration of that other page, and the orange
    icon of the bottom bar pointed at a third one while the modal was still open.
    The page list also stores a stable `uid` per page (that is how the modal knows
    which row is which after a reorder): the anchor now keeps that `uid` and
    resolves the number from it (`rememberReal` / `rememberedRealIndex` in
    `qml/Main.qml`), so removing a page leaves the user on the page they were
    reading. Deleting the page being read still lands on the page that takes its
    place, which is the point: the page is gone.
    Verified on desktop: on Clock, deleting Calendar keeps Clock (gear still
    `pages/clock/Settings.qml`, orange icon on Clock); deleting Clock itself lands
    on Pictures with the gear on Pictures; deleting Calendar while on Pictures
    keeps Pictures and the header gear opens « Picture settings »; the wrap-around
    cycle is unaffected. Not verified on a device.

14. **The "Manage pages" reorder chevrons did nothing, and a reorder left every
    view on the old order — both fixed December 2026, awaiting a device test**
    `PagesModal.movePage()` called `launchermodular.pageModel.move(index, target, 1)`
    and nothing happened. Measured on desktop with a trace in the click handler:
    the click reached the function with the right indices (`de=4 vers=3`), the
    model order read back was unchanged. Three calls made in the same dialog, on
    the same model, with the same indices:

    | call form | result |
    |---|---|
    | `launchermodular.pageModel.move(4, 3, 1)` | no-op |
    | `var m = launchermodular.pageModel; m.move(4, 3, 1)` | moves |
    | `launchermodular.pageModel.get(4)` then `…move(4, 3, 1)` | moves |

    A `move()` invoked straight on a `ListModel` read through a property of
    another object therefore returns without touching the list, while the same
    call on a reference held in a variable works (a scratch `ListModel` of the
    same component, reached by its id, moved in every form). Both reorder paths
    now read the model into a local variable first (`PagesModal.movePage`,
    `Pagemanagement.moveSelectedPage`); the chevrons move pages and the dialog
    re-renders them (verified on desktop: `Home, Music, Picture, Clock` →
    `Home, Picture, Music, Clock`). Not verified on a device.
    - **Fixed with a revision counter**: `pageModelRevision`, incremented by
      `pageReordered()` — the one function both reorder paths call after
      `ListModel.move`. It is read by the bindings which turn a position into a
      page (the pager delegate `sourceComponent` and its `keepAlive`, the icon
      and the accessible name of the bottom bar): the reads change no value,
      they create the dependency that forces the re-read. `pageReordered()` then
      calls `clampViewIndex()`, so the anchor by uid applies to a reorder too.
      Verified on desktop with five pages, on Clock: moving Picture up made the
      bottom bar draw `Home, Calendar, Music, Picture, Clock` (it had drawn
      `Home, Calendar, Music, Clock, Picture`) while the page shown stayed Clock
      and the highlighted icon followed Clock to its new fifth slot. The plain
      swipe cycle, both wrap-around jumps included, was then re-checked with the
      counter in place: six swipes, all correct on the first attempt. Swiping
      *right after* a reorder could not be certified: the desktop session became
      too slow for the harness (a chevron click was swallowed, later gestures
      landed seconds after they were sent — see `UI_VALIDATION.md` §9), and the
      moves it did produce were consistent with the new order without proving it.
      Not verified on a device. The swapped entries are rebuilt, so reordering a
      playing music page is expected to interrupt playback — by construction, not
      measured.

15. **Pages read their own configuration by position — fixed December 2026,
    not reproduced**
    `Kodi`, `NextcloudCalendar`, `NextcloudFolders`, `Notes`, `TvGuide`,
    `TvHeadend`, their settings editors and `NoteEditor` read their data with
    `pageModel.get(pageIndex).data`. A position goes stale: removing a page
    before it, or moving one across it, points the number at another entry, and
    two pages of the same type (two Notes folders, two Nextcloud accounts)
    cannot be told apart at all. `NextcloudCalendar.qml` did not even declare
    `pageUid`, so the identity Main.qml injects never reached it. Not reproduced
    — it needs two pages of the same type with different accounts, which the
    test profile does not have; the defect is read off the code, and the fix is
    the same for all of them. They now call
    `launchermodular.pageDataFor(pageUid, pageIndex)`, which resolves the uid
    and falls back to the number only for an entry without one (a list saved
    before pages had a uid). The write paths of the same pages already preferred
    `setPageConfig(pageUid, ...)`, so only reads were affected; the remaining
    `setProperty(pageIndex, "data", …)` calls run either for an entry with no uid
    at all, or in the first-start migration, which walks the list on purpose.
    Not verified on a device.
16. **The refresh engine removes the number of fetches, not the cost of one**
    (December 2026, `qml/helpers/DataSync.qml`). Before it, turning to a calendar
    page or a news page started a fetch, so a slow response handling was paid on
    almost every gesture. It now happens on the period — but the handling itself
    is unchanged and still runs in JavaScript on the GUI thread
    (`qml/pages/nextcloudcalendar/CalDav.js:248-268` over a body accepted up to
    8 MB, `qml/pages/Rss.qml` `onResponseDataUpdated`,
    `qml/pages/notes/NotesModel.qml:31-51` — `buildModel()` and its row loop).
    If the stutter the maintainer reported is that parsing, it is now once an
    hour instead of twenty times a day, and it can still land in the middle of a
    swipe. **Not measured**: the test profile has no Nextcloud account and the
    project has no automated tests, so only a device with a real account tells.
    Related, and deliberately left as it is:
    - No durable cache for the feed articles and the TV guides: after a restart
      each is fetched once again, staggered by the engine gap (5 s apart), which
      is the price of showing something. The calendar keeps a stamped snapshot
      (`nextcloudCalendarCacheJson` + `cachedAt`) and so does the last listed
      Nextcloud folder (`nextcloudFoldersCacheJson`, with the path it shows), so
      a restart inside the refresh window stays silent for those two.
    - `qml/helpers/CachedHttpRequest.qml` cleans documents older than
      `cachingTimeMiliSec × 1.25`, which is the refresh period. The factor and
      every other freshness decision now live in `qml/helpers/CachePolicy.js`
      (`EVICT_GRACE_FACTOR`, `MAX_STORED_BODY_BYTES`): a body over 4 MiB is
      handed to the page and **not stored**, so a stored feed can never come
      back as a megabyte-scale `JSON.parse` on the GUI thread. With the period
      on “Never” there is nothing to keep fresh and nothing to clean: the sweep
      is now stopped (`running: cachingTimeMiliSec > 0`), which also keeps a
      repeating timer whose window is 0 from firing as fast as the event loop
      allows. A “Never” user who presses Reload still pays the network every
      time, which is what “Never” asks for.
    - The helper is instantiated **once**, in `Main.qml`
      (`launchermodular.feedCache`): every instance carried its own cleaning
      timer over one store, so two live news pages — an enrolling swipe is
      enough — deleted each other's documents.
    - **Root cause of the log line** `u1db: Failed to get document [object
      Object]: No document`, found by reading the module (UBports `u1db-qt`,
      `src/query.cpp`, `src/index.cpp` and `src/database.cpp`): `Query.documents`
      are the **docId's**, and `Query.results` is **neither the docId's nor the
      contents** — `Index::generateIndexResults()` builds one entry per document
      as `{ docId, result }` where `result` holds only the fields named by the
      index expression (here `request`). So the helper's `Database.getDoc(contents)`
      was doubly wrong: the module stringifies the argument, hence
      `[object Object]`, warns through `qWarning`, and answers nothing.
      Consequence, far worse than the noise: **the stored answers were never read
      back**, so every visit to the news page refetched from the network, and the
      sweep never deleted anything either. The only path to a content is
      `documents` + `getDoc(docId)`. A first fix (measure of 27 December: the log
      line disappeared, and the cache was **still** inert) read `results` directly
      and looked for `timestamp` there — a field that cannot appear in a
      projection, so every row was skipped in silence. Fixed by reading
      `documents` and calling `getDoc()` per docId, as the sweep already did. The
      device measurement that closed the question: `sqlite3
      ~/.local/share/launchermodular.lut11/cached-requests-db` shows both
      documents written correctly (`doc_id` = `md5(url)`, `content` with
      `request` and `timestamp`), so writes were never at fault; `document_fields`
      is empty because `Index` does not use that table (it recomputes in memory,
      re-reading every document on each lookup — a cost worth knowing, and a
      reason the sweep matters). Two more details of the module, verified in its
      source: `deleteDoc()` is `putDoc("")`, so a deleted row answers an **empty
      object** rather than `undefined` — hence testing `timestamp` and not
      truthiness; and `putDoc()` returns the document **revision**
      (`replicaUid:1`), not its docId, which an old log line presented as an ID
      and made two different URLs look like a collision. A relative `path` stores
      the database under the application's writable location, which is what
      confinement needs. An earlier attempt renamed the store, on the
      hypothesis of a stale index: refuted, and the rename was reverted (the
      documents had always been written correctly).
    - Opening the Kodi page for the first time, by a swipe from the TV guide
      page, took the maintainer **more than 10 s** on a OnePlus Nord N10. The
      page is created synchronously (an asynchronous `Loader` deadlocks the GUI
      thread on at least one phone platform, `docs/ARCHITECTURE.md` §6.5) and
      then runs its first discovery round trips against the Kodi server.
      **Not profiled**: which of the two dominates is unknown, and nothing was
      measured here — the number is the maintainer's.
    - Live previews of Kodi and TvHeadend keep their 3-second image stream: that
      is a preview of what is playing, not content to synchronise, and the
      engine has no place in it.
    - `qml/Jslibs/Processing/FeedsUpdateWorker.js` is read by nothing: the feeds
      are fetched by `CachedHttpRequest` and parsed by `FeedItemsParser.js`. A
      `grep` over the sources finds no reference. Candidate for removal, not
      touched here because it is unrelated to the feature.
17. **A cold start pays two costs that have nothing to do with each other**
    (measured on a OnePlus Nord N10, 27 December, through the journal of a running
    instance). Report of the maintainer: "the application takes a long time to
    start", and it varies from one start to another.
    - **The first start after an installation recompiles the QML.** Roughly one
      hundred seconds pass between the font loading and the end of
      `Component.onCompleted`; the following start is clearly faster, as the
      maintainer confirmed. The byte-code cache of the app
      (`~/.cache/launchermodular.lut11/qmlcache`, 172 `.qmlc` files) is
      invalidated whenever the QML files change, i.e. on every install. Any launch
      time measured just after `clickable` therefore measures compilation, not the
      application: compare starts that do not follow an installation.
    - **`qml/pages/Folders.qml` indexed the filesystem at page creation**
      (`startSearchIndex()` in `Component.onCompleted`), with no condition on
      visibility. Measured during a start: `### SEARCH INDEX COMPLETE files: 1928
      folders: 173`, about three and a half minutes after the process appeared and
      while the pager was already usable. The page is created by the pager (and
      recreated whenever the wrap rebuilds it), so the walk ran again on each
      creation. **Fixed on 28 December (task 3.4)**: `qml/components/FolderSearch.qml`
      in `lazy` mode (Files) creates the index `FolderListModel` in an inactive
      `Loader`, activated only by the first non-empty search. The earlier T36
      change (removing `startSearchIndex()` from `Component.onCompleted`) was
      incomplete: the old `searchIndexModel`, created without a `folder`, loaded
      the process working directory and reached `Ready`, which still called
      `parseForder()`; the walk's logs are gated by `DEBUG_MODE`, so a journal
      without debug showed nothing. `tools/debug/folder-search-check.sh` proves
      the new behaviour in both images (41 checks, and a mutant with the Loader
      active at load is refused on `lazy-idle-index-empty`). **Not yet validated
      on the device.**

18. **A `LocalStorage` transaction does not roll back when its handler throws**
    (measured 27 December in **both** maintained images with
    `tools/debug/localstorage-capabilities-check.sh`). The exception reaches the
    caller — the rest of the calling function does not run — but the statements
    already executed inside the same transaction stay written.
    `qml/pages/music/PlaylistManager.qml` relies on the opposite: `savePlaylist`
    (`:32`) deletes the tracks of a playlist and inserts the new list in one
    transaction, `renamePlaylist` (`:134`) touches two tables, and the file has
    no `try/catch` at all. A failure halfway leaves a playlist whose tracks are
    gone and whose new list was never written. → Wrap multi-statement
    transactions (check `rowsAffected`, or count the rows afterwards and
    rebuild). **Do not restructure on the strength of the probe alone**: the
    probe measured the engine in a container, not the music page on a phone.
19. **A wrong row id is silent** (measured, both images): an `UPDATE` or a
    `DELETE` given `0` or `NaN` reports `rowsAffected = 0` and raises nothing, so
    the interface shows a deletion that never happened. Two related reads were
    **fixed on 27 December** in `qml/pages/rss/RssModel.qml` and
    `qml/pages/todo/TodoModel.qml`: a count is now read from `rows.item(0)`
    (`result.nb` on a `SELECT` result is undefined, so `count()` returned `NaN`),
    and the rowid of an inserted row is requested as
    `SELECT last_insert_rowid() AS id` instead of reading `result.insertId` off a
    `SELECT` — that form does answer correctly under Qt, but the WebSQL rule gives
    `insertId` 0 for a statement that does not insert, and a 0 here is invisible.

20. **The main feed sort could not work: it sorted on a property that does not
     exist** (found 27 December while mapping every `settings` write) — **fixed
     27 December** by deleting the mechanism (task 5bis.10, decision D10).
     `qml/components/FeedsModel.qml` read `appSettings.mainFeedSortField` 15 times
     over 8 lines while no `Settings` block declared that property
     (`AGENTS.md` rule 1), and `mainFeedSortAsc` was declared but never written.
     Read line by line, the consequence was total: `getValue()` returned `false`
     for every row, so in `sort()` both `mins` and `maxs` stayed `false`,
     `maxs - mins == 0` held, and the function returned **before**
     `feedModel.clear()` — the list kept insertion order and `lessThen()` was
     never reached. The page called `sort()` after every fetch and nothing
     printed, so the mechanism looked alive.
     What is gone: the ~80-line model (the file is a plain `dynamicRoles`
     `ListModel` now), the `listSortingTimer` debounce in `qml/pages/Rss.qml`
     with its two guards, and the `mainFeedSortAsc` setting. No user preference
     is lost — a field that was never written cannot hold a choice — and the
     model now says in its own header that the order is arrival order.
     **Limit kept honest**: "it never sorted" is still a **static** reasoning, so
     one look at the order on the Flux page (desktop or device) is what closes
     the equivalence, not a build.

23. **The clock page's settings could not scroll to their bottom, and printed
     292 warnings in thirty-five seconds** (measured on the device 28 December,
     build identified by md5 as `1f4a6fb`; **code fixed 2026-12-28**, device
     recheck still due; line numbers below are those of the day's report):
     `qml/pages/clock/Settings.qml:61` puts its content in a `Column`, gives that
     Column `anchors.fill: parent` (`:63`) inside a `Flickable`, and anchors the
     children onto their siblings (`:72`, `:100`). Qt refuses both halves, in the
     same sentence it repeats for every polish: « Cannot specify top, bottom,
     verticalCenter, fill or centerIn anchors for items inside Column. Column
     will not function. » **What is verified**: the three lines in the file, and
     the journal of the phone counting 292 occurrences between 01:19:38 and
     01:20:13 - thirty-five seconds, and the whole session's total, the app having
     started at 01:12.
     **What is inferred, and not claimed**: that the bottom of the page is
     unreachable — `contentHeight: settingsColumn.height` (`:57`) is then the
     viewport height, which is how a `Flickable` stops scrolling, but no
     screenshot was taken and no finger was moved on the screen. **What is not
     known**: whether the page renders acceptably today despite the anchors — the
     warning says the Column will not function, it does not say what the user
     sees instead. **Fixed 2026-12-28**: the `Column` takes the flickable width
     and stacks its children (no vertical anchors), its preview timer is bound
     to page visibility, the `LightItalic` condition is repaired, and the
     settings page was captured in the `lm-demo` toolkit with no
     `Column will not function` / `Cannot specify ...` line in its log and all
     controls visible. Device check (small screen, rotation, bottom reachable)
     remains to be done.
24. **Six `startTimer` and five `killTimer` cross-thread warnings with no name
     attached** (observed on the device 28 December, reported, deliberately not
     attributed): the journal of the app prints `QObject::startTimer: Timers
     cannot be started from another thread` and the matching `killTimer`, with no
     file and no line, six and five times in twelve minutes of real use, near
     virtual-keyboard and `ofonod` events. The only `QTimer` uses in the plugins
     are `plugins/NetworkHelper/networkhelper.cpp:97` and
     `plugins/XmltvHelper/xmltvhelper.cpp:374`, both reached from
     `QNetworkReply` handlers on the object's own thread — reading the code does
     **not** establish that either one is the source, and this entry does not say
     it is. What is verified is only the count and the wording of the messages.
     → before any change: a targeted reproduction (open the pages a timer could
     belong to, watch the journal), not a guess. A timer started from the wrong
     thread does nothing at all, which is exactly the class of defect that stays
     invisible in the UI.
 25. **A page could be handed another page's refresh, through a key built without
      its uid** (found 27 December while reading the device journal, **fixed 28
      December** by making the rule mechanical): `foldersKey`/`tvGuideKey`/
      `tvHeadendKey` (`qml/helpers/DataSync.qml:53-63`) accepted an empty uid and
      returned `"tvheadend:"` — a flat name shared by every page of that kind —
      while the comment above the `subscribers` map claimed these keys carried the
      uid. Pages guard their own registration (`qml/pages/TvHeadend.qml:491`), so
      the flat key was never a subscription, but two reachable paths were left:
      the Reload action read `syncKey` unconditionally, so a press in the short
      window before `Main.qml` injects the uid reached `now()` with an empty key
      and was dropped with a `DEBUG_MODE`-only log (a request the user made and
      the engine silently lost); and `activity("")` answered `forced`, because
      between two runs `engine.running` is `""`. **What is verified**: the key
      builders and both call sites in the code, the periodic pass seen under
      `tvheadend:` in the device journal, and the `activity` answer, which
      `tools/debug/datasync-key-check.sh` measured (`activite-vide:forced`) before
      the guard was added. **What is not verified on a device**: what a user saw —
      the greyed Reload button and the absence of a flat-key pass both need a
      screen. Fix and proof: `docs/work/refacto-qualite/design-refacto-qualite.md`
      §13.4 (Q4).

26. **Three QML state/navigation defects found by the 28 December UI/UX audit
     and fixed the same day** (code read, not observed on a device):
     - `qml/pages/Rss.qml` showed its overlay only when `isFeeds === false`
       (no feed configured) while its indicator and loading text were bound to
       `isFeeds`, so configured feeds left the page blank during loading and
       failures had nowhere to appear. The page now separates configured
       feeds, article count, loading and `syncError` from the engine's
       `synced` signal (`qml/pages/Rss.qml:100-111`, `:174-180`, `:408-463`);
     - header actions declared `enabled: false` (Reload while loading or
       without uid) still took keyboard focus and reacted to Enter/Space
       (`qml/Main.qml:1506-1520`); focus and key handlers now honour
       `enabled`;
     - Files, Music and Videos never passed `rootAvailable` to
       `FolderSearch`, so a missing folder was reported as an empty one, and
       their empty states were shown while the listing or index loaded
       (`qml/pages/Folders.qml:41`, `:420-437`, `Music.qml:139`,
       `:454-472`, `Videos.qml:39`, `:242-259`). They now bind
       `MySettings.isDirectory()`, hide the empty state while loading and
       name the missing folder. `openCurrentPageSettings()` also verifies
       `pageHasSettings()` now (`qml/Main.qml:540-551`).
     Verified: `node tools/tests/run.mjs` 143/143, `qml-compile-check.sh`
     89 files / 0 error in both images, builds amd64 24.04 and 20.04 exit 0.
     **Not verified**: visual rendering and gestures on desktop/device.
27. **Remaining loading/state gaps reported by the same audit** (verified in
     code; some fixed 2026-12-28): the Pictures grid now shows an
     `ActivityIndicator` while `FolderListModel.Loading` (fixed); the clock
     page timer is bound to `visible` and the clock settings timer/layout are
     fixed (see §2.23); the Reload actions of Nextcloud files/calendar and
     `Rss` now follow loading/forced activity. Still open: `Music.qml` and
     `Videos.qml` use `FolderSearch` in eager mode, so a page only neighbouring
     the current one walks its whole tree on creation
     (`qml/components/FolderSearch.qml:10-14`, `:33`); the Nextcloud calendar
     shows only text while synchronising (`statusLabel`,
     `qml/pages/NextcloudCalendar.qml:704-725`) and reads its account config
     on every visibility; its header Reload is now disabled during syncing.
     These belong to tasks 3.5, 4.2, 4.5, 4.6, 6.10 and the UI/UX proposals
     recorded in `docs/work/refacto-qualite/avancement-refacto-qualite.md`.

28. **A page key built from `pageUid` was subscribed empty after the uid
     injection** (reported on the device 28 December as repeated
     `DataSync: enregistrement refuse, cle vide (uid de page manquant)` and
     TVHeadend not keeping its loaded guide; **fixed 2026-12-28**):
     `TvHeadend.qml`, `TvGuide.qml` and `NextcloudFolders.qml` guarded their
     `subscribe()` with `pageUid.length > 0` and then passed the readonly
     binding `syncKey` to `register()`. Measured with `qmlscene` in the Qt
     5.15 image: when `pageUid` is assigned, the `onPageUidChanged` handler
     runs before the derived binding `syncKey` is re-evaluated, so the
     handler still reads `""` (`handler-syncKey-vide:true` in the probe),
     while a function reading `pageUid` directly already returns the key.
     `register()` therefore refused every page whose uid arrives after
     creation, and `subscribedKey` stayed empty, so the page was never
     scheduled and lost its data on return. The three pages now expose
     `currentSyncKey()` and use it in `subscribe()` and
     `requestListing()`; the probe `tools/debug/datasync-key-check.sh`
     checks the ordering contract (`handler-key-fraiche:tvheadend:abc`,
     `binding-apres:tvheadend:abc`). Verified: `qml-compile-check.sh` on
     both images (89 files, 0 error), builds amd64 24.04/20.04, and the
     `lm-demo` toolkit showing TVHeadend's 6 channels, leaving two pages
     away and returning with no refusal in the log. The arm64 click was
     installed on the phone (`clickable install`, exit 0) and launched
     (pid 23881, 23:18): the journal no longer contains any
     `DataSync: enregistrement refuse, cle vide` line after startup. A
     manual return to TVHeadend on the screen remains to be observed (the
     application was suspended by the device shortly after launch).

29. **A page swipe that starts on the music search field, or on the progress
     slider while a track plays, is taken by the page and never reaches the
     pager** (measured 2026-12-29 with the shipped code, no
     instrumentation, on the desktop in both runtime images: a ~260 px
     right-to-left swipe at that height leaves the page unchanged, in both
     directions, while the same swipe one band higher or lower changes the
     page):
     - the search row spans the width of the page and `searchInput` is a plain
       `TextInput` (`qml/pages/Music.qml:164`, `:210-215`, `:219`); a text
       input takes the press whether it holds focus or not, so the row is not
       swipeable at all, playing or not. The same entry-bar pattern is used by
       `Home.qml`, `Todo.qml`, `Videos.qml` and `Folders.qml` (read in code,
       not measured there);
     - the progress slider takes it **while a track plays**, because it is
       `enabled: musicPlayer.currentDuration > 0`
       (`qml/pages/music/MusicPlayer.qml:685-687`): measured at scene y 542,
       548, 552 and 556 while a track plays, every one of them inert, while the
       same heights swipe normally once playback is stopped.
     A third height, scene y 560 and below, is inert **on every page tested and
     with music stopped too** (swept at 560/564/568/572/576 on `Home`, on the
     stopped Music page and on the playing one, in both images):
     `bottomBarHeight: units.gu(5)` (`qml/Main.qml:409`) puts the top of the
     bottom bar at scene 560, so a press there belongs to the bar and not to the
     pager — the bar's normal behaviour, deliberately **not** counted as a
     swallowed pager swipe here.
     Measured identically in the Qt 5.15 and the Qt 5.12 image, and every other
     band of the page changes the page from the same gesture in both: the
     « Select all » row, three list rows, the list/player gap, the top of the
     player, its title and its transport buttons.
     Not fixed, **decision of 29 December**: stay on Qt 5.12 for now, leave
     this point aside and revisit it when moving to Qt 6, where `DragHandler`
     exists (task 6.11).

30. **A full-screen page is a mode of its own: pager locked, no header, screen
     kept awake** (behaviour, checked 2026-12-29): a **double** click on the
     clock (`pages/Clock.qml:102`, the handler is `onDoubleClicked`) or a single
     tap on a photo (`pages/Picture.qml:67`, and `:276` when a thumbnail opens
     the viewer) sets the global `settings.fullScreen`, which makes the pager
     `interactive: false` (`qml/Main.qml:1686-1687`) and hides the bottom bar
     (`qml/Main.qml:1947`). Full screen also hides the shared header
     (`qml/Main.qml:1452`) and sets `pageHeaderHeight` to 0
     (`qml/Main.qml:385-386`), so its band belongs to the page: the clock is
     black edge to edge (0.999 of pure-black pixels measured on the toolkit,
     both runtimes, against 0.902 while the header was still drawn) and a
     photo fills the screen. Swipes and keys do nothing there — the page is
     not frozen, the controls are gone; the same double click (or tap on the
     photo) returns to windowed mode, and `qml/Main.qml:1197` resets the
     setting at launch, so a start after a kill cannot stay locked. Screen
     blanking is inhibited **only** in full screen by the single `ScreenSaver`
     of `qml/Main.qml:1099-1102` (`screenSaverEnabled: !fullScreen`);
     `qml/pages/Music.qml:33-35` keeps its own instance while a track plays.
     Until 29 December the clock disabled blanking whenever its page was
     visible (`onVisibleChanged`), and a double click does not change
     visibility, so leaving full screen never restored the sleep: fixed with
     the binding above. On the device, the maintainer validated the clock and
     picture full-screen views on 29 December; screen blanking in and out of
     full screen remains to be checked there. Remaining: the exit gesture has
     no visible hint; a user who double-taps the clock and then swipes still
     reports « impossible de changer de page ».

31. **Loading a track copied the whole file on the GUI thread — direct path
     refused by MediaHub; cache hard link validated on the device 2026-12-29**:
     `loadTrack()` used to call `copyToCache()` (`Terminalaccess.copyFile` → a
     `QFile::copy`), so the interface stopped for the duration of the copy of
     every track. With one 184 MB file in the folder on the desktop, the
     interface answered 3-4 s after the play press (container storage,
     ~50 MB/s) and the swipe sent 400 ms after the press was seen 2.2 s late —
     it then landed on its target and changed the page, so a copy stalled the
     pager, it did not break it. Removing the copy by giving the source path
     directly to `audioPlayer.source` worked on both desktop runtimes (192 MB
     file: the view moved at +0.4 s; chaining sawtooth restarted at samples 6
     and 12) but **failed on the device**: MediaHub answered
     `mpris.Player.Error.InsufficientAppArmorPermissions` — « Failed to
     authenticate necessary apparmor permissions to open uri: Client is not
     allowed to access: file:///home/phablet/Music/… » — followed by the QML
     `Audio error`, and nothing played. The cache path remains required for
     MediaHub's AppArmor check. The copy is now replaced by a **hard link**
     (`Terminalaccess.linkFile`, `::link()`): `copyToCache()` links the track
     under `~/.cache/launchermodular.lut11/` without copying a byte and falls
     back to `copyFile` only when the link fails (different filesystems).
     `cleanupCache()` at startup (`qml/pages/music/MusicPlayer.qml:461-463`)
     still removes stale cache entries. The `EndOfMedia` deferral (commit
     `73654bf`) stays. Verified on the toolkit in both runtimes: the cache
     file shares the source inode and has link count 2 while playing, stop
     removes the link and restores link count 1, chaining still advances in
     the player, and the new QtTest `tests/terminalaccess/` passes on Qt 5.15
     and Qt 5.12. **Device validation done 2026-12-29** on `72acb974` with
     the arm64 build: `0_Alone.mp3` shared the source inode (`5572569`) and
     `nlink=2`; next (`1_Lily.mp3`), previous (`2_Alone.mp3`) and the
     automatic end-of-track advance to `3_Lily.mp3` kept the same inode and
     `nlink=2`; stop removed the cache link and both sources returned to
     `nlink=1`, with no `InsufficientAppArmorPermissions`, `Audio error`,
     `Failed to open` or `Binding loop` in the journal. The synchronous copy
     fallback remains only when the music folder is on a different filesystem
     from the cache (not measured by this device pass). Task 4.8 is closed on
     the device case. Related: §1.2 (the blocking `QProcess` paths of the same
     plugin); neither the hard link nor the copy uses a `QProcess`.

32. **Reading `Audio.position`/`duration` inside QML bindings logged
     binding-loop errors during playback, and clearing `Audio.source` on stop
     logged a MediaHub error** (seen on the device 2026-12-29 on build
     `0529445`, fixed the same day): starting a track logged
     `MusicPlayer.qml:660:13: QML Slider: Binding loop detected for property
     "enabled"` and a seek logged `:703:9: QML Rectangle: Binding loop
     detected for property "width"`; stopping logged `Audio error: Warning:
     Failed to open uri  because it can't be found.` because `resetPlayback()`
     assigned `audioPlayer.source = ""`. The player now mirrors position and
     duration in plain `currentPosition`/`currentDuration` properties fed only
     by the `Audio` signals (`qml/pages/music/MusicPlayer.qml:49-50`, `:90-101`),
     so the UI bindings no longer read the backend getters; the progress fill
     uses those properties and is clamped to `progressBar.width`
     (`:724-725`); `resetPlayback()` keeps the loaded source instead of
     assigning an empty URL and stops the seek timer (`:360-381`). Verified on
     the device after rebuilding: no binding-loop or Audio-error line on start,
     next/previous, slider seek, automatic end-of-track advance or stop;
     progress shows 0:11 / 3:15 on `Lily.mp3`. A 21.9 s PulseAudio monitor
     capture of `Alone.mp3` matched the decoded source envelope with no missing
     10 ms window (an earlier 31.1 s capture before the fix was also clean).
     The audible micro-dropout reported by the maintainer still needs a
     listening check with the new build: only the logged QML errors above
     could be reproduced; no dropout was measured in the PulseAudio stream.
     Related: §2.31 (cache copy), task 4.8.

33. **The weather widget's icon is clipped on the left on a phone screen**
     (measured on the device 2026-12-29 from a raw screen capture, not fixed):
     on the home page the glyph is cut along a vertical line — the icon is
     `units.gu(16)` wide inside a widget whose width is half the widget column
     (`qml/widgets/Weather.qml`, `width: listColumn.width/2`), and on this
     screen the two do not agree. Reported, not fixed, while the widget was
     being turned into a view of the shared source: that change moved no
     geometry (`git diff` of the lot has no `width`/`height`/`anchors` line), so
     this is not a regression of that lot. A fix belongs to the layout of the
     home widgets (see « Proportions relatives » in `docs/UI_VALIDATION.md` §1).

34. **The forecast hours the weather service returns are UTC with no marker, and
     the widget's day separator reads them as local** (measured on the device
     2026-12-29 with a temporary `DEBUG_MODE` probe, not fixed): at 15:12 local
     (UTC+1) the first three `from` attributes were `12:00 | 15:00 | 18:00` while
     the device printed `now UTC 14:12`, so the first slot is the 3-hour block
     containing the **UTC** hour — the values are UTC and carry neither `Z` nor
     an offset. `qml/widgets/Weather.qml:312` compares `timefrom` with the local
     `new Date()` and tests the hour for `"12:00"`, which treats a UTC hour as
     local: near midnight the separator can land on the wrong day by the size of
     the offset. The line dates from 2024 (`2396e40`) and is absent from the
     shared-source lot's diff, so this is not a regression of that lot; it was
     invisible because the widget never prints an hour. Fixing it means converting
     before comparing, which belongs to the hour scale of the « Aujourd'hui » page
     (`docs/work/page-aujourdhui/design-page-aujourdhui.md` §7, tasks M3.0/M3.2).
     Note the same trap in the other direction: `new Date("2026-12-29T12:00:00")`
     in QML's JS reads an unmarked time as **local**, so formatting these values
     without converting shifts them a second time.

35. **The page that is last in the pager's model is handed the screen for one
     instantiation at startup** (measured 2026-12-29 in the demo container, not
     fixed): the pager opens with `currentIndex: 1` (`qml/Main.qml:1691`, repeated
     at `qml/Main.qml:1747`) and keeps wrap-around clones at display 0 and
     `pageCount + 1` (`qml/Main.qml:1766`), and while its content model settles the
     current entry passes through the clone of the **last** page. The page item
     takes over for one instantiation and gives the screen back, with no user
     gesture, because its visibility is bound to the current entry
     (`qml/Main.qml:1907`). Measured with the « Aujourd'hui » page last in a
     19-page model: before any navigation, and while the home page was on screen,
     the log printed `DataSync: subscription nextcloud-calendar` and
     `DataSync: subscription weather`, then `plus aucun abonne … cle rendue` for
     both. Consequences for any page placed last: its `onVisibleChanged` reload
     hooks run once at every launch, and a page holding a `DataSync` key claims it
     and hands it back — which can start a request, since `register()` pumps a key
     that has never been attempted (`qml/helpers/DataSync.qml:185-186`). Not fixed
     here: a fix belongs to that `visible` binding, and it changes when **every**
     page's reload hooks fire. The « Aujourd'hui » lot therefore only removed the
     larger half of the problem — a section no longer subscribes while its page is
     merely a neighbour of the current entry (`qml/Main.qml:1844`), which is what
     `viewActive` and `pageOnScreen` decide
     (`docs/ARCHITECTURE.md` §8.3). To reproduce: add any page that holds a
     `DataSync` key as the last page of a multi-page profile, start the launcher on
     the home page, read the log.

36. **An item anchored with `fill` inside a `Row` or a `Column` makes Qt refuse
     to lay the whole row out** (measured 2026-12-30 in the 24.04 image while the
     new weather section was probed; found in three places in
     `qml/pages/today/WeatherSection.qml`). The idiom is innocent in appearance:
     an `Image` and a `QtGraphicalEffects.ColorOverlay` that tints it, both
     children of the row, the overlay written `anchors.fill: rowIcon`. Qt prints
     one warning per delegate — « QML Row: Cannot specify left, right,
     horizontalCenter, fill or centerIn anchors for items inside Row. Row will
     not function » — and then lays nothing out. Nothing else says so: the file
     compiles, the page renders, and the icons pile at the row's origin.
     **Fixed 2026-12-30** by carrying each icon and its overlay inside a plain
     `Item` of the icon's size, which the row may lay out and inside which
     `anchors.fill` is legal. The trap is general, not weather-specific: any
     `ColorOverlay`/`OpacityMask` inside a `Row`/`Column` is one. It is caught by
     `tools/debug/weather-section-check.sh`, which treats *any* line matching
     `Cannot specify|will not function` as a failure (that wording contains
     neither « error » nor « warning », so a filter on those words misses it
     entirely — measured the same day, ten minutes lost on a probe that looked
     silent). To reproduce: put a `ColorOverlay { anchors.fill: someSibling }`
     inside a `Row` in any file and read the container's output.

37. **Opening the « Aujourd'hui » settings page rewrote the user's slice
     count** (measured 2026-12-30 in the demo container: a stored
     `todayWeatherSlices=24` came back as `1`, and the day view then drew one
     column). The selector's list is not static: `WeatherRules.allowedSliceCounts`
     follows the step the service really answered with, so `sliceCounts` changes
     when the weather answer arrives. The write-back was hung on
     `onSelectedIndexChanged`, which is a *binding*, and while the list was still
     the provisional one the stored 24 was not in it, `indexOf` returned `-1`, and
     the guard `Math.max(0, …)` produced index 0 — whose value was then written
     back as if the user had chosen it. **Fixed 2026-12-30**: only
     `onDelegateClicked` writes, i.e. a real tap. Two things the measurement
     settled, both written in the file: Lomiri's `OptionSelector` has **no**
     `activated` signal (its own file,
     `/usr/lib/x86_64-linux-gnu/qt5/qml/Lomiri/Components/1.3/OptionSelector.qml:184`,
     declares `delegateClicked(int index)`), and a settings page must never write
     a setting because its own model changed — a model that changes under a
     `selectedIndex` binding is enough to lose a user's choice on a page he only
     opened. To reproduce: store `todayWeatherSlices=24`, open the page's
     settings, close it, read the settings file.

38. **A day cut into fewer columns than its own window drew an empty card**
     (measured 2026-12-30 in the demo container: one column of 24 h with a
     06:00-21:00 window left the weather card showing its title and nothing
     else). `sliceDay` kept the slices *opening inside* `[startHour, endHour)`,
     which is what the settings' own wording promises, but a slice spanning the
     whole day opens at 00:00, before the window, so it was dropped and the
     section had nothing to draw — silently, in a card the user had not asked to
     hide. **Fixed 2026-12-30** in `qml/helpers/WeatherRules.js`: the slices that
     merely *cross* the window are kept apart and used only when the strict list
     came back empty, so the documented rule keeps its meaning wherever it can
     (`07:00-13:00` on three-hourly data is still 09:00 and 12:00) and a day is
     never drawn empty. Covered by `tools/tests/weatherrules.test.mjs`.
 
 39. **A check box that writes the setting it is bound to makes its page
      unresponsive** (measured 2026-12-30 on the maintainer's phone, 24.04: while the
      « Aujourd'hui » settings were on screen the application consumed 40 s of CPU per
      minute — the difference of two `/proc/<pid>/task/*/stat` readings, 100 jiffies
      being one core at 100% — and the log printed
      `qml/pages/today/PhoneCalendars.qml:76: QML CheckBox: Binding loop detected for
      property "checked"` thirteen times per second. The user's report was
      « l'application est figée » after switching the weather section to its week view,
      which was beside the point: the week view alone measured 0 jiffies in the demo
      container. A warning about the reading that misled here: `top -H -b -n1` reports a
      percentage averaged over the **whole life** of a thread, so its
      « `QSGRenderThread` at 45%, the QML thread at 0% » did not exonerate the QML code
      — it was the QML code; only two readings a few seconds apart say what is running
      now (`docs/UI_VALIDATION.md` §7). The shape is a delegate `CheckBox` whose
      `checked` is bound to a setting and whose `onCheckedChanged` writes that same
      setting. A change signal is not reserved to taps: it fires whenever the binding
      re-evaluates, and `OrganizerModel { autoUpdate: true }` hands the `Repeater` a
      fresh `collections` array on every refresh of the phone's calendars, so each
      recreated box goes false → true, writes `todayCalendarIds`, and invalidates the
      binding that reads it. Qt prints one line per loop and the page rebuilds its
      scene for nothing until it is left. §2.37 is the same class of fault on an
      `OptionSelector`, and nothing here depends on QtOrganizer: any list whose model
      refreshes behind the delegates is enough. **Fixed 2026-12-30** at the four places
      that had it — `qml/pages/today/PhoneCalendars.qml`, the Nextcloud list of
      `qml/pages/today/Settings.qml` (which carried 33 of the 135 loop lines),
      `qml/pages/calendar/Settings.qml`, `qml/widgets/event/Settings.qml` — with the
      guard already used in `qml/pages/tvguide/Settings.qml:380`: write only when
      `checked` disagrees with the setting, which a model refresh never does and a user
      tap always does. Measured after the fix on the same phone: **0 loop lines** for the
      launcher over 5 min 22 of navigation (against 135 over 2 min 30 before), and
      **0 jiffies over 20 s** at rest. The four files compile on both targets
      (`qml-compile-check.sh` 4/4 with the 24.04 and the 20.04 images). To reproduce:
      open the « Aujourd'hui » settings on a phone holding at least one calendar and
      read the log.

 40. **A `Loader` sizing itself from `item.height` reserves nothing for a
      `Column`** (seen on the maintainer's phone on 2026-12-30, in a screenshot: the
      phone's calendar check boxes were painted over the Nextcloud section below
      them, which is what « les calendriers se superposent » meant). The loaded file,
      `qml/pages/today/PhoneCalendars.qml`, has a `Column` for its root, and a
      positioner's own `height` stays 0 — its children are only counted into
      `implicitHeight`. The Loader therefore reserved 0 px while its content still
      painted, on top of whatever followed. **Fixed 2026-12-30**: that Loader takes
      `item.implicitHeight`. Nothing in `tools/` sees this class of defect — a wrong
      layout is neither a compile error nor a printed warning, it is pixels — so a
      `Loader` given a height from its item has to be looked at by a human, or shown
      in a capture, whenever the loaded file is a positioner.

 41. **A signal handler reads the previous value of a property derived from the
      one it listens to** (measured 2026-12-30 in both maintained images with
      `tools/debug/derived-property-lag-check.sh`, and seen on the screen the same
      day). Writing `dayOffset = 1` and reading, **inside `onDayOffsetChanged`**, a
      `readonly property var shownDay` calculated from `dayOffset`, printed the
      **old** day: the engine runs the handler first and re-evaluates the dependent
      binding afterwards. The scalar itself is fresh at that moment (the same probe
      prints `dayOffset = 1` in the handler), and the derived property is correct
      one statement later, outside the handler. A second write lags the same way, so
      it is a rule, not a first-change artefact. `qml/pages/today/AlarmsSection.qml`
      carried exactly this shape and its card for tomorrow listed today's alarms —
      the container screenshot of Thursday 31 December showed Wednesday's three
      rows; the reading of the code saw a correct program. **Fixed 2026-12-30**: the
      section builds the day at the moment it reads it (`dayToRead()`), which is what
      the agenda, the calls and the messages already do — those two widgets survive
      the trap only because they also own `onDayRangeChanged: refresh()`, a second
      pass after the derived value moves. Nothing in a handler should read a property
      derived from its own signal's source: recompute, or listen to the derived
      property itself. `connections-syntax-check.sh` and `qml-compile-check.sh` are
      blind to this — both files compiled, and the logs stayed clean.

 42. **The Kodi page keeps the player id it read, so a seek pressed after playback
      stopped costs one round trip** (`qml/pages/Kodi.qml`, `activePlayerId`, added
      2026-12-30). `Player.Seek` needs a `playerid`, and the only source of truth is
      `Player.GetActivePlayers`, which the page reads when it connects and when the
      reload button is pressed — Kodi's JSON-RPC sends no notification to this page
      (there is no WebSocket here), so nothing tells the page that playback ended in
      between. A tap on `<<` or `>>` after the film stopped therefore addresses an id
      Kodi no longer knows: Kodi refuses, `send()` prints Kodi's own message and marks
      the page disconnected, and the next reload restores the truth. Accepted for now
      rather than polling `Player.GetActivePlayers` on every tap (double traffic for a
      remote whose taps are frequent); the local guard covers the clear case, an id
      never read (`-1`), where nothing is sent at all. **Measured 2026-12-31 against
      a real Kodi 21.3 server**: the stale id is refused with HTTP 200 and
      `{"error":{"code":-32100,"message":"Failed to execute method."}}` — Kodi names
      neither the item nor the reason, which is why the page no longer prints Kodi's
      sentence but « Kodi refused this jump », with the server text in the log
      (`seekRefusal`). The follow-up read that used to replace that line with
      « Connected, nothing playing » 1.5 s later is now armed only after a command
      Kodi accepted: on screen in the demo container the refusal was still readable at
      1 s, 5 s and 10 s after the tap.

 45. **`Player.CanSeek` answers false while a jump works** (measured 2026-12-31 on a
      real Kodi 21.3 server, during playback of a library movie that `Player.Seek` had
      just skipped by ±30 s twice). `XBMC.GetInfoBooleans` answered
      `{"Player.CanSeek": false, "Player.Playing": true}` for that player. Do not gate
      the `<<`/`>>` keys, or a « this content cannot be skipped » message, on that
      boolean: it lies on a server that accepts `value.step` jumps on the same item.
      The app does not read it anywhere; this note exists so nobody wires it in later.
      Send the jump and report the refusal, which is what the page does.

 46. **`Input.Left` and `Input.Right` move nothing in a Kodi list and nothing during a
      film** (measured 2026-12-31 on the same server, with the page's own `<`/`>` keys).
      In the movies library window — `XBMC.GetInfoLabels` answering
      `Container.Content='movies'`, `Container.FolderPath='videodb://movies/titles/'` —
      the page's `>` four times and `<` once left `Container.Position` at 0 and
      `ListItem.Label` on `..`, while `^`/`v` moved the selection (position 0 → 11 → 10,
      with the labels changing). During playback the two keys moved the player clock by
      exactly the wall time between the two reads (1.02 s and 1.01 s), so no skip. Kodi
      navigates a vertical list with Up/Down; that is its model, not the page's choice.
      Where `<`/`>` do move something is a horizontal container: on the home window the
      page's `>` moved the launcher selection (« Films » → « Titres ») and `<` moved it
      back. The 215 actions this server publishes through `JSONRPC.Introspect` include
      `left`/`right` and nothing like "one row sideways", so no other request makes a
      vertical list move horizontally: the keys are wired to Kodi's own navigation and
      what they do is Kodi's view of the moment.

 47. **`Player.Open` answers "OK" for a film that never starts** (measured 2026-12-31:
      of six films sampled across a 282-movie library, id 280 « Kingdom of Heaven »
      answered `OK` and left the player clock at 0.0 after 15 s; the five others
      advanced). Twelve seconds later `Player.GetActivePlayers` already answered `[]`,
      yet `Player.GetItem` still returned that film's title, year, genres and plot for
      the stale player id, and `Player.Seek` was refused with -32100. The consequence
      for the Kodi page is the good one and needs no change: it reads
      `Player.GetActivePlayers`, sees no player, and says « Connected, nothing playing»
      with an empty box — it never claims a film is playing because an open was
      accepted. Recorded because a "convenient" refactor that trusts the `Player.Open`
      answer would put a false title on the screen.

 43. **A name read bare inside a delegate does not reach the item the delegate
      sits in — and the item ends up painted over its neighbour** (measured
      2026-12-30 in both maintained images with
      `tools/debug/delegate-scope-check.sh`, and seen by the maintainer's test:
      « les boutons Home et Retour sont supperposés »). The Home/Back line of the
      Kodi page computed each key with `width: (systemRow.width - spacing) / 2`.
      `spacing` belongs to the Row, and a delegate sees its own properties, the
      outer component's root and its ids — not the properties of the object the
      `Repeater` is declared in. The binding therefore prints
      « ReferenceError: spacing is not defined » **once** and evaluates to **0**:
      both keys got width 0, the Row parked them both at x = 0, and the two
      buttons drew on the same pixels. The file compiled green, the compile probe
      said nothing, and the ReferenceError is one line among the dozens of a
      container start. **Fixed 2026-12-30** by qualifying the read
      (`systemRow.spacing`). The trap does not announce itself and is not
      uniform: `width`, `height` and `x` read bare inside a delegate resolve
      happily — they are the delegate's own — so a line mixing them looks
      consistent (`row.width - spacing` is fine on the left, lost on the right).
      Qualify a container property with its id every time, inside a delegate.

 44. **A history row without a timestamp made the delegate throw** (seen on the
      maintainer's phone 2026-12-30, in the session that installed the Kodi round:
      `qml/widgets/Lastcall.qml:312: TypeError: Cannot call method 'toLocaleString'
      of undefined` — that number is the installed build's, the guard described below
      shifted it — once, that session otherwise free of any application error).
      Both history widgets copy `event.timestamp` into their `ListModel` and the
      delegate calls `timestamp.toLocaleString(...)` on it unguarded, so one row of
      the phone's own journal, carrying no timestamp, lost its time and printed a
      TypeError instead. Which of the two lists served it — the home widget's recent
      calls or the day list of the « Aujourd'hui » page — the journal does not say,
      they share the delegate. **Fixed 2026-12-30** in both
      (`qml/widgets/Lastcall.qml`, `qml/widgets/Lastmessage.qml`): the row stays, the
      caller is still worth showing, only the time is left empty. The demo containers
      cannot show this: their seeded journal gives every row a timestamp, so
      `tools/debug/history-day-check.sh` never met a missing one.

## 3. Portability and framework compliance

1. **Hard-coded import path in `main.cpp`**:
   `/usr/lib/aarch64-linux-gnu/lomiri/qml/` is arm64-specific, while
   `CMakeLists.txt` already defines `__ARCH_TRIPLET__` at compile time and
   never uses it. → Use the macro (or `QLibraryInfo`); otherwise the
   amd64/armhf builds (present in CI!) rely on incidental import resolution.
   Verify with an amd64 desktop run.
   *Fixed*: `main.cpp` now uses `__ARCH_TRIPLET__` and
   `LAUNCHERMODULAR_IMPORT_DIR` (`CMakeLists.txt`); this item is obsolete and
   kept only as history.
2. **Stale build dependencies**: `clickable.yaml` declares
   `libpam0g-dev` and `libgsettings-qt-dev` in `dependencies_target`, but
   neither PAM nor GSettings appears anywhere in the code. Conversely, the
   packages actually needed to compile the plugins (e.g. QtContacts) are not
   declared and come from the Docker images. → Clean up and/or complete
   `dependencies_host`/`dependencies_target`.
3. **Legacy QML modules with uncertain availability on
   `ubuntu-touch-24.04-1.x`**: `QtOrganizer 5.0` (calendar),
   `QtContacts 5.0`, `Lomiri.History 0.1`, `Lomiri.Thumbnailer 0.1`,
   `U1db 1.0`, `Qt.labs.settings` / `Qt.labs.folderlistmodel`,
   `QtGraphicalEffects` (deprecated; the Lomiri replacement is
   `Lomiri.Effects`). The repository has the QML compile probe
   (`tools/debug/qml-compile-check.sh`) and the `Platform` booleans, and the
   CI job `verify` is written to run the probe on both frameworks; it has run
   twice (29 December, both failing inside the probe tool for a reason since
   fixed, backlog item 31) and nothing checks the modules on a device. Calendar/Events/Contacts/History are the most exposed. → Make an
   inventory on a 24.04 device and migrate progressively.
4. **Contact backend `"galera"` hard-coded** in `ContactHelper`: breaks if
   the default contacts provider changes; provide a fallback.
5. **Inconsistent import versions** across QML files — **resolved
   2026-12-28** except the alias phase: `QtQuick` is `2.12` (89 files),
   `QtQuick.Window` `2.12` (9), `Lomiri.Components.Popups` `1.3` (14),
   `QtQuick.Controls` `2.2` (36 imports: 28 unaliased, 8 `as QControls`;
   task 7.2 still aliases the remaining 28 for Qt 6). `QtQml.Models 2.2`
   is isolated in `qml/pages/Rss.qml:4`.
 6. **Icons come from the icon theme of the session**: about fifty
    `Icon { name: "..." }` in `qml/` (navigation `go-previous`/`go-next`,
    `delete`, `tick`, `system-settings-symbolic`, `call-start`, media controls,
    weather glyphs). Ubuntu Touch installs the Lomiri theme; a desktop session
    (`.deb`, AppImage, RPM) may run another one, and an unknown name paints
    **nothing**: the control simply looks empty. That is how the RPM maintainer
    got "the magnifier is missing from the search fields".
    *Partially fixed*: `qml/components/ThemedIcon.qml` asks the theme first and
    shows a bundled file of `assets/` when the theme answers with an error;
    `find` and `edit-clear` (the four search fields) use it, with
    `assets/find.svg` and `assets/edit-clear.svg`.
    *Fixed for the desktop packages*: `packaging/desktop/collect-icons.py`
    scans the QML (including `ThemedIcon { themeName: … }` and multi-line
    `name: { … }` bindings) and copies the named icons of the build themes into
    a minimal `hicolor` theme installed with the `.deb`, the AppImage and the
    RPM — `hicolor` is the fallback theme of every freedesktop `QIcon`, and the
    launchers put it in `XDG_DATA_DIRS`. Icons asked for by Lomiri Components
    itself and invisible to the scan (`toolkit_chevron-ltr_1gu`,
    `toolkit_chevron-rtl_1gu`) are listed in `EXTRA_NAMES`. Measured in the
    build container (Suru present): 50 icons collected, 0 missing. Rendering
    on the maintainer's desktop is to be confirmed with 2.5.0-28.

6. **`Lomiri.History` answers in local wall-clock strings, through its daemon**
   (measured 2026-12-30 in both demo containers, 24.04 and 20.04, with
   `tools/debug/history-day-check.sh` and two role probes). Four facts decide
   what a day filter can look like, and none of them is visible in the QML:
   * the timestamps of `text_events`/`voice_events` are `datetime` columns holding
     `"YYYY-MM-DD HH:mm:ss"` in **local** time, compared as **strings**: a range
     `2026-12-19 00:00:00`–`2026-12-20 00:00:00` returns exactly the rows written
     that day, at `TZ=UTC` as at `TZ=Asia/Tokyo`. Writing the bounds in UTC (the
     first draft of `TodayRules.historyDayRange`) drops an hour of the day on a
     phone set to Paris;
   * the QML module does **not** open the SQLite file: it speaks to
     `/usr/libexec/lomiri-history-daemon` (`history-daemon` on 20.04). A fixture
     database left in another `HOME` answers nothing — which is why the check runs
     against the demo container's seeded log instead of a written fixture, and why
     a plain Clickable image cannot answer anything about this layer;
   * `HistoryFilter {}` — what the home widgets put on their thread models —
     returns **no row at all** on a `HistoryEventModel` (0 where a filter with a
     value returns 5), and a day filter put on `HistoryThreadModel` was **not
     applied** (the rows of another day came back). So a day is only ever
     filtered on the events, and the widgets keep their unfiltered thread model
     for the names; when the « Aujourd'hui » page does not ask for a day, the
     bounds are set to `""`, which asks the daemon for an empty set;
   * the two models do **not** carry the same things, which is what forced the
     merge in `Lastcall.qml`/`Lastmessage.qml` (rows read in both demo
     containers on 2026-12-30): an event row exposes `timestamp`, `senderId`
     (`self` or `tel:+…`), `threadId` and `textMessage` (an SMS), and for a call
     also `properties.participants[0].contactId` — but for an **SMS** its
     `participants` is `[]`, so the contact id of a text can only come from its
     thread. A thread row exposes `threadId` and `participants` as **bare
     numbers** (`["33612345678"]`) where the event writes them `tel:+336…`, and
     the delegates build `tel:///` and `message:///` from that string: a day row
     therefore takes its participants from the thread and normalises the `tel:`
     prefix out of the event fallback.
   Consequence for anything touching this layer: change `historyDayRange`, a
   filter property or a `matchFlags`, and re-run
   `sh tools/debug/history-day-check.sh` in both demo containers — no other tool
   of `tools/` reaches the daemon.

## 4. Architecture and maintainability

1. **Implicit coupling of pages to `Main.qml`**: direct access to the id
   `launchermodular` and to `DEBUG_MODE` only works because of the
   `Qt.createComponent` load in `Main.qml`'s context. Third-party custom
   pages rely on it, but the contract is invisible to tooling (no static
   analysis, no error until runtime). An explicit API (injected properties or
   a context singleton) would be more robust — this is also the API surface
   to freeze for third-party page compatibility.
2. **Monolithic QML files**: `Main.qml` mixes persistence, navigation and the
   custom-icon dialog; `Home.qml`, `Folders.qml` and `Rss.qml` are also very
   large candidates for splitting (the custom-icon dialog in `Main.qml` is
   the obvious first extraction).
3. **Business logic inside views**: HTTP orchestration and view state still
   live in QML files with no model/view separation. Automated checks exist
   (`tests/run.sh` QtTest, `tools/tests/run.mjs` Node, `tools/debug/*-check.sh`
   probes, listed in `AGENTS.md`), but there is no QML behaviour test and the
   CI job `verify` that would run them is green since 1 January 2027 (run
   `53204714063` — backlog item 31). The
   remaining risk is untested QML behaviour, not the total absence of tests.
4. **Hard-coded text, colors and HTML**: the UBports orange `#E95420`,
   `#111111`, `<font color=…>` and `<b>` tags inside `i18n.tr(...)` strings;
   `Lomiri.Components.Themes` is only partially used, so translated strings
   carry cosmetic choices.
5. **Version triple**: `manifest.json.in`, `appVersion` in `Main.qml` and
   `ChangeLogs.qml` must be updated together manually; a single injected
   source (CMake configure) would remove this risk.
6. **Generated/IDE files committed or unignored**: `launcher-modular.files`
   and `launcher-modular.includes` (auto-generated lists pointing at a local
   `build/` directory), `launcher-modular.iml`, `.DS_Store`;
   `.clickable/docker.io/` is not covered by `.gitignore` (only
   `.clickable/<arch>/…` files are). → Clean up and extend `.gitignore`.
7. **`DEBUG_MODE` is a compiled constant** (`main.cpp`): remote debugging
   requires a rebuild; an environment variable or build option would be more
   practical. → Resolved on 2026-12-19: `DebugFlags` carries the context
   property and the "Debug logging" switch of the Home settings changes it
   while the application runs (`docs/ARCHITECTURE.md` §3).
8. **`build.sh`** at the repository root is a personal script (macOS/Docker
   Desktop oriented, with a dubious `pkill` quoting); move it out of the
   repository or document it. Do not run it.
9. **CMake quirks**: `list(APPEND I18N_SRC_FILES ${DESKTOP_FILE_NAME}.in.h)`
   references a file that does not exist in the sources (it is an
   `intltool-extract` build artifact); `file(GLOB_RECURSE ...)` for QML/i18n
   sources is not re-evaluated when files are added (missing
   `CONFIGURE_DEPENDS`).
10. **`skip_review: true`** in `clickable.yaml`: packaging review is
    disabled — acceptable for development, re-enable before publication.

11. **Three functions of the local stores could not work** (found 27 December,
    **fixed 2026-12-28**): `RssModel.update()` and `TodoModel.update()` built
    their SQL parameters from a `rss` / `todo` name that did not exist in their
    scope, and `RssModel.populateModel()` had no caller. They now use `data.id`,
    refuse invalid input/out-of-range index and check `rowsAffected`;
    `populateModel()` is the body of `buildModel()`. The maintainer chose to
    repair rather than delete: the feed settings page has an edit icon and a
    card (with reachability check) that updates the URL, and the Tasks page has
    an Edit swipe action and a rename card. Tests: `rss-model-guard-check.sh`
    (extended) and `tools/debug/todo-model-check.sh` (new), green on both
    images; builds amd64 on both frameworks. The in-app gestures (RSS edit
    card and Tasks edit card, Save closing without error) were checked in the
    `lm-demo` desktop toolkit; the device remains to be checked.
12. **Four local stores, four dialects**: `rss/RssModel.qml`,
    `todo/TodoModel.qml`, `notes/NotesModel.qml` and `music/PlaylistManager.qml`
    differ in object type (three singletons, one instantiated item), database
    opening (immediate property initialiser vs deferred with null guards), schema
    cardinality (one table, vs two with a foreign key and a TEXT key), transaction
    granularity, error strategy and model resynchronisation (surgical
    insert/remove vs full rebuild). A shared helper is deliberately **not** built
    yet, with the seven divergences and the conditions that would lift it written
    in `docs/work/refacto-qualite/design-refacto-qualite.md` §10.1.
13. **Eleven persisted settings were never written** (mapped 27 December,
     property by property, in `docs/work/refacto-qualite/design-refacto-qualite.md`
     §8.5; twelve at the first mapping — the twelfth, `mainFeedSortAsc`, was
     deleted the same day with the sort it existed for, see §2.20). **Fixed
     2026-12-28** by task 5bis.11: the five dead properties (`playlistNames`,
     `clockFontWordSpacing`, `clockTimeFormat`, `newsBackgroundOpacity`,
     `nextcloudCalendarName`) are deleted; `iconSize`, `backgroundColor` and
     `clockFontFamily` became readonly constants on `Main.qml`
     (`iconScale`, `surfaceColor`, `clockFontFamily`) instead of profile
     values; `formatHours` is exposed in the clock widget settings
     (`Use 12-hour clock`); `itemsToLoadPerChannel` is exposed in the RSS
     settings (`Articles`, 3/5/7/10/20); `nextcloudCalendarHref` is no longer
     read (page config `href` only). Profile now has 75 declared settings and
     no never-written one.

14. **A public host name shaped like a private address silenced the
    unencrypted-http warning, and an IPv6 loopback server got it** (found
    27 December while writing `qml/helpers/UrlGuard.js` its first test suite,
    fixed the same day): `isLocalHostUrl()` decided the local ranges with
    `indexOf("10.") === 0` and its siblings, so `http://10.evil.example` — a name
    any DNS zone can answer for — counted as a LAN host and the three server
    pages (Nextcloud calendar, Nextcloud files, TvHeadend) hid their « reached
    over unencrypted http » warning for it. The same function also cut the host
    with `split(":")` before reading it, which left `[` as the whole host of
    `http://[::1]:8080`, so a loopback server was warned about instead. Fixed by
    judging the four private ranges on parsed octets — four numeric labels are
    required, so a name is never read as an address — and by reading a bracketed
    IPv6 literal between its brackets. **What the fix costs**: a wildcard-DNS name
    in front of a real LAN address (`192.168.1.50.nip.io`) is warned about now;
    telling that from an attacker-chosen name would mean resolving DNS inside a
    guard whose job is to judge what was typed, offline. Nothing here gates the
    credentials themselves: the fields save what the user typed either way, and
    only the warning moves. Covered by `tools/tests/urlguard.test.mjs`, which was
    **shown failing on the previous code** (2 of 12) before the fix.

21. **The feed handler read a name its signal does not declare, so every feed
     reported « unknown URL » and every article the domain « unknown »** (found
     and fixed 27 December, measured, not inferred): `qml/pages/Rss.qml` connects
     `onResponseDataUpdated` to `signal responseDataUpdated(var response, var id)`
     (`qml/helpers/CachedHttpRequest.qml:10`) and read `data`. Nothing in the
     project declares that name — no property, no object id, no context property.
     What the engine then does is a scoping rule, so it was measured in both
     maintained images with `tools/debug/signal-param-probe-check.sh`: no
     `ReferenceError` at all, `data` resolves to the inherited `Item.data` list,
     which has no `url` key. Consequence, for **every** feed, valid or not: the
     debug line printed « Feed URL: unknown URL », and `channelData.feedUrl`
     carried that string into `qml/Jslibs/Processing/FeedItemsParser.js:6-12`,
     where the domain of an article is taken from it — so each article showed the
     domain « unknown », and a channel without a title was named « unknown ».
     Reading the declared parameter fixes it (`qml/pages/Rss.qml:551`); the probe
     also measured that a parameter named `id` is delivered correctly and is not
     confused with a QML object id, in Qt 5.12.8 and 5.15.13.

22. **One `send()` could answer twice, spending another request's slot in a
     batch** (found 27 December reading `qml/helpers/CachedHttpRequest.qml`,
     fixed the same day by a symmetric guard): a stale copy served from the store
     emits `responseDataUpdated` and returns 1, « past the window, go to the
     network as well » (`:242`). The success path is then deliberately silenced
     when a cached copy already answered (`:102`), but the two error paths were
     not, so the failed network retry emitted `requestError` for the same
     request. `qml/pages/Rss.qml:358` counts one answer per request and refuses
     any answer that arrives after its counter reaches 0 (`:458`) — so in a batch
     of several feeds, the failed retry of a feed that had a stale copy could
     close the batch and silently drop the articles of another feed. Both
     emissions now carry the same guard as the success (`:116`, `:121`).
     **Honest about the state of that proof**: the sequence is established by
     reading, not observed; the observation that closes it is two feeds on a
     device, one with a stored copy, network cut, and the other feed's articles
     still arriving.

15. **`AppHandler` declares `hideFav()` and never defines it: the symbol is
     undefined in the shipped plugin** (measured 27 December, reported, not
     fixed): `plugins/AppHandler/apphandler.h:38` declares
     `Q_INVOKABLE void hideFav();` and the name occurs nowhere else in the
     repository — no definition in `apphandler.cpp`, no QML caller. The build is
     green because a QML plugin is a shared object and a shared object tolerates
     an undefined function symbol: `nm -D --undefined-only` on the built
     `libAppHandler.so` prints `U _ZN10AppHandler7hideFavEv`. So the defect is
     invisible until someone writes `AppHandler.hideFav()` in QML, which is what
     a `Q_INVOKABLE` invites. **What is verified**: the declaration, the absence
     of a definition and of any caller, and the undefined symbol in the built
     module. **What is not verified**: what the dynamic loader does at that call
     — a symbol lookup failure was not provoked on purpose, and an app crash is
     not something to measure here. → delete the declaration (or define it), with
     the maintainer: nothing reads a hidden-favourites feature, so a definition
     would be inventing behaviour.

## 5. Prioritized backlog

| # | Action | Severity | Cost |
|---|---|---|---|
| 1 | Test Libertine launching (UI freeze), then thread `LibertineWorker` | High | Low |
| 2 | Harden the `sudo` path: remove the default-password hint, match the prompt without hard-coding `phablet`, restrict `terminal:///` commands to an allow-list | Medium | Low |
| 3 | Fix the hard-coded import path (`__ARCH_TRIPLET__`) | High | Very low |
| 4 | Declare `rssFeedChanged` (or drop the mechanism) | Medium | Very low |
| 5 | Runtime QML module inventory on 24.04 / 20.04 (QtOrganizer, QtContacts, Lomiri.History…) | High | Medium |
| 6 | Clean `clickable.yaml` (PAM/GSettings) and stray files (`*.files`, `*.includes`, `*.iml`, `.DS_Store`) | Low | Very low |
| 7 | Enforce `https` for Nextcloud and steer users to an "app password" | Medium | Low |
| 8 | First test baseline (QTest / QML `TestCase` on pure functions: WebDAV parsing, feed sorting, version comparison) | Medium | Medium |
| 9 | Single source of truth for the version | Low | Low |
| 10 | Split `Main.qml` / `Home.qml` and freeze an explicit API for custom pages | Medium | High |
| 11 | Make the configuration drawer reachable on a fresh install and after a button press — **fixed 2026-12-19**: the bar is a plain `Item` opened by the drag whatever the page count, and the first-run hint is dismissed as soon as a page is added (see item 9 of §2); remains to be validated on a device | Medium | Low |
| 12 | Music player bar: stays detached from the bottom bar — **corrigé 2026-12-05** : `bottomMargin` de `bottomBarHeight` supprimée (la zone de page s'arrête déjà au haut de la barre, la marge doublait la réservation) ; reste à valider sur l'appareil (voir `UX_ROADMAP.md` §1.C) | Medium | Very low |
| 13 | Videos page shows nothing on device: instrument the folder root/status and log under `DEBUG_MODE`, name the scanned folder in the empty message; needs device reproduction (see `UX_ROADMAP.md` §1.B) | High | Low |
| 14 | TvGuide/TvHeadend: header hour cells keep a fixed `gu(9)` while `timeWidth` grows with the page → misalignment and empty right side on wide layouts; make `hourWidth` adaptive (see `UX_ROADMAP.md` §1.E) | Medium | Low |
| 15 | Home clock renders pixelated: 600×600 face downscaled without mipmaps, 10-px hands scaled and rotated — **fixed in code** (verified 2026-12-27): `qml/widgets/Clock.qml:49-50` sets `smooth: true` and `mipmap: true`, and the hands are rectangles rather than scaled art; remains to be confirmed on a device (see `UX_ROADMAP.md` §1.F) | Low | Very low |
| 16 | IDEA inspection triage: real fixes only (`===` with explicit `String()` on `FolderListModel.folder` guards, duplicated `var`, unused parameters, obsolete HTML tag in `nextcloudfolders/Settings.qml:209`); the reported `Main.qml` parse errors are false positives (see `UX_ROADMAP.md` §1.I) | Low | Low |
| 17 | Fix or drop the inert main-feed sort (`FeedsModel` read an undeclared `mainFeedSortField`, see §2.20) — **fixed 2026-12-27**: mechanism deleted (task 5bis.10) | Medium | Very low |
| 18 | Delete the five dead settings properties, and decide the six frozen ones (see §4.13) | Low | Very low |
| 19 | Judge the local-network rule on addresses and not on name prefixes (`UrlGuard.isLocalHostUrl`, see §4.14) — **fixed 2026-12-27**, tested by `tools/tests/urlguard.test.mjs` | Low | Very low |
| 20 | Feed handler read an undeclared name: every feed reported « unknown URL » and every article the domain « unknown » (see §2.21) — **fixed 2026-12-27**, probed in both images | Medium | Very low |
| 21 | A `send()` that served a stale copy and then failed on the network answered twice and could drop another feed's batch (see §2.22) — **fixed 2026-12-27**, one device run left on a phone | Medium | Low |
| 22 | `AppHandler` declares `hideFav()` with no definition; the symbol is undefined in the shipped plugin, so a first QML call is a runtime lookup failure (see §4.15) | Low | Very low |
| 23 | The clock page's settings print 292 layout warnings in thirty-five seconds and its `Flickable` cannot reach the bottom of its content (see §2.23) — **fixed in code 2026-12-28**, 12 warnings/35 s left (the Lomiri `Popover` ones); the device recheck is still due | Medium | Low |
| 24 | Six cross-thread `startTimer` and five `killTimer` warnings in twelve minutes of real use, source not identified (see §2.24) | Medium | Unknown |
| 25 | A page could be handed another page's refresh: the three per-page keys accepted an empty uid, and `activity("")` answered `forced` (see §2.25) — **fixed 2026-12-28**, tested by `tools/debug/datasync-key-check.sh` on both targets | Low | Low |
| 26 | A swipe that starts on a text field or on the progress slider is never handed to the pager — the search bars of five pages and the slider while a track plays take the press (see §2.29). **Deferred 2026-12-29**: stay on Qt 5.12, revisit with `DragHandler` at the Qt 6 port (task 6.11) | Medium | Medium |
| 27 | Full screen now has no shared header and restores screen blanking on exit (see §2.30) — **fixed 2026-12-29**, verified on the toolkit in both runtimes; clock and picture full screen validated on the device by the maintainer on 29 December, screen blanking there still due; the pager stays locked by design and the exit gesture has no visible hint (task 6.12) | Medium | Low |
| 28 | `loadTrack()` copied the whole audio file on the GUI thread (3-4 s frozen on a 184 MB file). The direct `file://` path failed on the device (`InsufficientAppArmorPermissions`), so the cache path stays; a **hard link** under the cache now avoids the copy on the same filesystem, with a synchronous copy fallback only for a music folder on another filesystem. **Fixed and validated on the device 2026-12-29** (`nlink=2` during playback, stop removes the link, no AppArmor/Binding/Audio error; see §2.31) | Medium | Medium |
| 29 | The music player read `Audio.position`/`duration` in QML bindings (binding-loop warnings) and cleared `Audio.source` on stop (MediaHub `Failed to open uri` Audio error) — **fixed 2026-12-29**, device log clean after rebuild; audible micro-dropouts still to listen-check (see §2.32) | Low | Low |
| 30 | The page placed last in the pager's model is handed the screen for one instantiation at startup, so its reload hooks fire and a `DataSync` key it holds is claimed and handed back, possibly starting a request (see §2.35) — reported 2026-12-29 by the « Aujourd'hui » lot, which removed only the neighbour-creation half | Medium | Medium |
| 31 | **The `verify` job of `.github/workflows/main.yml` was never green until 2027-01-01** — **resolved 2027-01-01**: run `53204714063` (`7991280`) is green on both frameworks, `Verify` included; the CI reds also came from the Podman UID mapping, fixed by `CLICKABLE_DOCKER_COMMAND: "docker"`. Its first run (2026-12-29, run `52544573242`) failed on both frameworks at one step only, `Compile every QML file with the app's imports resolved`: every lot ended in about 0.2 s with no output at all, while the nine other Docker probes reached their report in the same images. A mechanism was reproduced locally the same day (a real class of interruption, later shown **not** to be the cause of this red): with the GPU path cut, `qmlscene` aborts with « Failed to create OpenGL context for format QSurfaceFormat… » (docker rc **134**) *in the middle of a batch*, so the batch never writes its summary line — and this was the only probe of `tools/debug/` not passing `QT_QUICK_BACKEND=software`, which is what makes the same container answer normally (`toolKit/docs/DEBUG_README.md` §6.1bis has the measured table). The probe was hardened in the same lot: it passes the software backend, keeps the container's output in a file (so a lot killed by the timeout after printing its summary is still read), prints the return code with its first 40 lines when no summary line came, and counts an interrupted lot as `exit 2` instead of a compile failure (« 10 fichier(s) ne compilent pas » while no file was read). **The hardened probe then named the real cause, same day (run `52612960897`):** the
interrupted lots printed their container output, and it was `probe.qml:24 Unterminated
regular expression literal` — the probe **generator** was broken, not the QML. The file
list cannot be passed to `qmlscene` as arguments, so it is written into a generated QML
file, and that generation used `echo`: under bash `\n` stays two characters, under `dash`
(the runner's `/bin/sh`) it becomes a real line break, cutting the regex of the error
message in half. The maintainer's host has `/bin/sh` → `bash`, which is why the probe was
green here and red there; `dash tools/debug/qml-compile-check.sh pages/Home.qml`
reproduced it in one line. Fixed in the same lot: generation with `printf '%s\n'` only, a
**control lot** (a QML the probe writes itself, one file that must load and one that must
refuse) as the first lot of every run, and `tools/debug/probe-generation-check.sh`
(no Docker, ~1 s) comparing the generated bytes across `sh`/`bash`/`dash`/`ash`/`zsh` —
shown refusing a mutant of the old code (three of five shells cut the regex). The
first green run came on 2027-01-01 (`53204714063`, with the `CLICKABLE_DOCKER_COMMAND: "docker"` fix) | Medium | Very low |
| 32 | Three `ColorOverlay`s anchored with `fill` inside a `Row`/`Column` made Qt refuse to lay out the delegate of the new weather section; only a warning said so, and the wording contains neither « error » nor « warning » (see §2.36) — **fixed 2026-12-30** (icon and overlay travel in one `Item`), refused by `tools/debug/weather-section-check.sh` | Medium | Very low |
| 33 | Opening the « Aujourd'hui » settings wrote `todayWeatherSlices` back from the selector's index while its list was still provisional: a stored 24 came back as 1 (see §2.37) — **fixed 2026-12-30**, only `delegateClicked` writes; re-checked on screen | Low | Low |
| 34 | A day cut into fewer columns than its own 06:00-21:00 window drew a weather card with a title and no column (see §2.38) — **fixed 2026-12-30** in `sliceDay` (a slice crossing the window is kept when nothing else is), covered by `tools/tests/weatherrules.test.mjs` | Low | Very low |
| 35 | A settings check box bound to a setting and writing that setting from `onCheckedChanged` printed a binding loop thirteen times a second while the phone refreshed its calendars: the render thread ran at 45% of a core and the application looked frozen (see §2.39) — **fixed 2026-12-30** at the four lists that had it, guarded the way `qml/pages/tvguide/Settings.qml:380` already guards | High | Low |
| 36 | `qml/widgets/Alarm.qml:50` printed `TypeError: Cannot read property 'width' of null` **thirty times on 2026-12-30 and fifty-seven times on 2026-12-29** while the home page was open on the device (the widget is loaded by `qml/pages/Home.qml:588`): the delegate reads `parent.width` while its parent is gone. Old defect of that widget, unrelated to the « Aujourd'hui » page, **not investigated and not fixed**. It is the last line the application printed before dying once (see row 38), so it is the first thing to investigate — on the home page, not in this chantier | Medium | Low |
| 38 | The application died of `SIGSEGV` **once**, 2026-12-30 09:28:02, on the maintainer's phone: the only death by signal in the retained journal (28 December 15:47 → now; the 29 December exits were `status=9/KILL`, deliberate kills during installs). It died **while its session was stopping** — `qtmir.sessions: onSessionStopping` prints before the exit line and `ApplicationManager` then says the app is « not managing » — one second after the launcher resolved the calendar application (`qml: Agenda`, `calendar.ubports_calendar_1.3.1`, its icon: the maintainer had tapped an event), and its last own line is the `Alarm.qml:50` `TypeError` of row 36. **No core, no `/var/crash`, no `coredumpctl` on the image, so there is no stack and no root cause**; nothing in the journal ties it to the « Aujourd'hui » page. To go further: `adb shell "journalctl --user -f"` while repeating « open Today → tap an event → let the calendar app take the foreground → come back », and only then read the teardown order of `qml/widgets/Alarm.qml` | High | Unknown (1 occurrence) |
| 37 | The phone's calendar list painted itself over the Nextcloud section below it (« les calendriers se superposent ») because the `Loader` reserving its height read `item.height` from a `Column` root, which stays 0 (see §2.40) — **fixed 2026-12-30** with `item.implicitHeight` | Medium | Very low |
| 39 | The new alarms-of-the-day card read the day through a property derived from `dayOffset` inside `onDayOffsetChanged`, so it always showed the day one arrow press back (Thursday's card held Wednesday's alarms). Both images lag the same way, and both files compiled with clean logs (see §2.41) — **fixed 2026-12-30** by building the day at the moment of the read, measured by `tools/debug/derived-property-lag-check.sh` | High | Very low |
| 40 | The alarms of the day were listed in the order the alarm service stores them, not the order they ring (one card read 18:30, 06:15, 09:25) — **fixed 2026-12-30** by `TodayRules.sortAlarmRows`, covered by `tools/tests/todayrules.test.mjs` | Low | Very low |
| 41 | The Event widget on the home page **cuts event titles at the screen edge with no elision** (visible on the maintainer's OnePlusN10 on 2026-12-30: « Journée dans les locaux pour tous les… » and « FACTURATION - mettre vos temps… » lose their end, and the all-day row of 1 January is cut the same way) — reported while validating the Kodi round, **not fixed there**: out of that chantier's scope, no test reaches it. Needs its own chantier (capture `/tmp/opencode/dev-shots/dev-0-evenements-zoom.png`) | Medium | Low |
| 42 | A history row without a timestamp made the shared delegate of the two history widgets throw (`Cannot call method 'toLocaleString' of undefined`), measured in the phone's journal on 2026-12-30 — **fixed 2026-12-30** in `qml/widgets/Lastcall.qml` and `qml/widgets/Lastmessage.qml`: the row stays, its time is left empty; the phone recheck is still due (see §2.44 and `docs/work/page-aujourdhui/tasks-page-aujourdhui.md` M6.3) | Low | Very low |
| 43 | **Live TV through Kodi is prepared, not watched.** The maintainer asked for the support to be planned (« il n'y a pas de serveur tvheadend ou iptv sur cette instance mais les autres en ont donc prévoir le support », 2026-12-31). The page now asks `channel` beside the other fields (the name is in the `List.Fields.All` enum the server itself published, read with `JSONRPC.Introspect` on a real Kodi 21.3) and `kodi/KodiItem.js` puts it first in the detail line, where a movie shows its year and genres. What no server here could show: the shape of a live answer (which fields a broadcast really fills, whether `channel` comes back for a playing programme), and a jump refused on a broadcast without timeshift — the page's refusal line covers it, unverified for that case. Closing it needs a Kodi with a TV back end (see the chantier's design §11.4) | Low | Very low |
| 44 | One film in six of the maintainer's Kodi library answers `Player.Open` with `OK` and never starts (id 280 « Kingdom of Heaven », measured 2026-12-31, see §2.47). The launcher is on the right side of that: it reads the player list, so its screen says nothing is playing instead of announcing a film that is not there. **Nothing to fix app-side**; reported to the maintainer with the film named, since the cause is on his Kodi or its storage | Low | None |
