# OpenCode Guidelines — UBports / Lomiri Application

## General priorities

- Follow the instructions in this file, those of the repository, and the actual
  configuration of the project. In case of contradiction, point it out before
  acting and do not implicitly change versions or architecture.
- Favor targeted, readable changes that are compatible with the project and
  limited to the necessary files.
- Do not claim that a build, test, or check succeeded if it was not run.
- At the end, summarize the changes, the checks actually performed, their
  results, and the points that remain to be validated.

## Shell safety and scope

- Stay inside the repository. Do not use `..`, `../`, `../../`, `cd ..`, or any
  other path to reach a parent folder or files outside the project.
  If a task requires such access, stop and ask for permission.
- Do not run destructive or hard-to-reverse commands without explicit
  authorization. This notably includes `rm`, `sudo`, `dd`, `mkfs`, `fdisk`,
  `parted`, `chmod -R`, and `chown -R`.
- Do not bypass permissions through compound commands, scripts, redirections,
  or any other form of indirection.
- Before any command that modifies files, installs packages, accesses the
  network, changes Git state, or acts on a device, briefly explain its effect
  and ask for confirmation if the tool allows it.
- Do not run commands with elevated privileges to work around an error, an
  AppArmor denial, or a restriction of the environment.

## Git and contributions

- Check the state of the repository and any existing changes before modifying
  files. Preserve work that is already present.
- Do not commit, push, rewrite history, or perform any operation on a remote
  repository unless explicitly asked.
- Never push to `develop`, `master`, or `main`, directly or indirectly. Never
  push to the `weblate` remote.
- To prepare a contribution, use a dedicated branch if necessary and
  authorized. Prepare the changes for a Merge Request (MR). Do not create,
  push, or merge an MR without authorization.
- Before any Git operation that modifies a branch, the history, or a remote
  repository, present the operation and ask for confirmation.
- `develop` is the current development branch, `master` the stable version.
  The `*-xenial` branches are in maintenance (framework 16.04): do not port
  changes to them without an explicit request.

## Honesty and uncertainty

- Do not invent APIs, QML modules, properties, paths, command options, or
  behaviors. If you are not certain, check the code or the official
  documentation, or state explicitly that you do not know.
- Distinguish what is verified (code read, command run), what is inferred, and
  what is an assumption.
- If the request is ambiguous, incomplete, or rests on a doubtful assumption,
  ask a precise question before acting rather than choosing for me. Group your
  questions, and ask only if the answer really changes the outcome; for a minor
  detail, pick the safest option and state the assumption.
- If you disagree with my request or see a risk, say so clearly before
  executing, instead of approving by default.
- If a result is partial, a test fails, or a task is not feasible as requested,
  say so plainly, without dressing it up.

## Project context

Launcher Modular (`launchermodular.lut11`) is an alternative full-screen
launcher for Ubuntu Touch / Lomiri: configurable pages (home, calendar, photos,
RSS, music, videos, Nextcloud, tasks), widgets, and application shortcuts.
Main repository: `github.com/lutin11/launcher-modular` (fork of
`ruditimmermans/launcher-modular`). License: GPL-3.0.

- **Read `docs/ARCHITECTURE.md` before any change**: structure, modules,
  dependencies, persistence, and procedures for adding a page, a widget, or a
  plugin. Keep it up to date if your change alters the structure.
- Stack: QML (QtQuick 2.12, Lomiri.Components 1.3) for the UI and most of the
  logic; JavaScript for workers; C++/Qt 5 for the binary and the QML extension
  plugins (`plugins/`); CMake; gettext; Clickable with Docker.
- C++ is only a service provider for QML. Do not move logic between C++ and QML
  without a request.
- Reference framework: `ubuntu-touch-24.04-1.x` (other targets: 20.04 and the
  `*-xenial` branches). The sources of truth are `clickable.yaml` and
  `manifest.json.in`; if they differ from this file, report it.
- The repository documentation was produced by static analysis (version 2.5.0,
  `develop` branch). If the code diverges from the documentation, trust the code
  and report the discrepancy.

## Project-specific rules

1. **Settings**: any property read or written through `launchermodular.settings.*`
   must be declared in the `Settings` block of `Main.qml`. An undeclared
   property fails at runtime.
2. **Page contract**: pages are loaded with `Qt.createComponent` in the context
   of `Main.qml` and access the `launchermodular` id and `DEBUG_MODE`, including
   custom pages from `~/.launchermodular/pages/`. Do not rename or remove these
   ids without agreement: they form the API for third-party pages. A page may
   also expose `property var tutorialTargets` (name to item) to take part in the
   guided tour (`qml/components/Tutorial.qml`): optional, a page without it
   simply keeps the steps which need no target.
3. **Page convention**: `pages/NamePage.qml` + `pages/namepage/Settings.qml`
   (+ `assets/`). Widgets follow the same logic in `widgets/`.
4. **QML arrays**: `.push()` and `.splice()` on a property do not notify
   bindings. Copy the array (`.slice()`), modify the copy, then reassign it.
5. **C++ plugins**: they are independent of each other (no cross C++
   dependencies) and exposed as singletons. `Terminalaccess` has a single shared
   `QProcess` and blocking calls: do not add blocking calls from QML and do not
   run concurrent commands.
6. **Persistence**: the root `ListModel`s are only saved in
   `Component.onDestruction` of `Main.qml`. Do not assume a change survives an
   abrupt shutdown.
7. **QML imports**: they are resolved at runtime and CI does not check them.
   Do not add an import (`QtOrganizer`, `QtContacts`, `Lomiri.History`,
   `QtGraphicalEffects`…) without verifying its availability on the target
   framework, and report any legacy import you encounter. A `pragma Singleton`
   file is a special case: its own imports are resolved at its **first use**, so
   neither its dependent components nor the compile probe report a missing file
   (measured 2026-12-27); probing one needs a directory module with a `qmldir`,
   since `QQmlComponent` refuses a singleton file.
8. **Versions**: `manifest.json.in`, `appVersion` in `Main.qml`, and
   `ChangeLogs.qml` must be modified together, only for a requested release.
9. **Translations**: use `i18n.tr(...)`. Do not edit `.po` files by hand
   (managed through Weblate). Do not add HTML or hard-coded colors to a
   translatable string.
10. **Files not to modify** without a need tied to the task: `po/*.po`,
    `launchermodular.apparmor`, `manifest.json.in`, `launchermodular.contenthub`,
    `launchermodular.desktop.in`, `.github/workflows/`. Do not modify or run
    `build.sh` (personal, non-portable script). Ignore stray files (`*.files`,
    `*.includes`, `*.iml`, `.DS_Store`, `.clickable/`, `build/`).
11. **Local storage (`QtQuick.LocalStorage`)**: read a column from the **row**
    (`rows.item(0).col`) — on the result object it is `undefined`, which becomes
    `NaN` after `parseInt`; request an inserted rowid as
    `SELECT last_insert_rowid() AS id` instead of reading `result.insertId` off a
    `SELECT`; and remember that an exception thrown inside a `transaction()` body
    reaches the caller **without undoing** what that transaction already wrote. A
    wrong row id raises nothing either (`rowsAffected = 0`), so a failed update or
    delete is invisible. All measured in both images on 2026-12-27 with
    `tools/debug/localstorage-capabilities-check.sh`; re-run it before changing
    that layer (consequences: `docs/KNOWN_ISSUES.md` §2.18-19).

## Known sensitive points

Do not fix them in passing: report them, and do not make them worse. The full
list is in `docs/KNOWN_ISSUES.md`.

- The application is `unconfined` (AppArmor): a deliberate, documented
  decision, required by its shell-execution and app-inventory features and
  accepted by the OpenStore manual review for apps with extra privileges
  (see `docs/ARCHITECTURE.md` §10). Do not extend this choice and do not add
  `policy_groups` without justification.
- `Terminalaccess`, `terminal:///` icons, and `sudo -S` run shell commands: do
  not widen this surface and never handle a password in clear text.
- Service credentials (Nextcloud, Kodi, TvHeadend, OpenWeatherMap) are
  encrypted by the `SecureStore` singleton (AES-256-GCM, key in a separate
  `0600` file next to the configuration) before they reach `Settings`, and
  storing is refused when that key is unavailable: nothing falls back to plain
  text. The limit stays documented in the plugin: it is not an OS keyring, so a
  local attacker who reads both files can decrypt. Keep it that way and do not
  add any other persistent secret.
- `Qt.openUrlExternally` is called on custom-icon action strings in
  `Home.qml` (the search field itself checks `http(s)` before opening);
  schemes are now validated through `qml/helpers/UrlGuard.js` (see `SECU.md`).
- `CalculatorHelper` evaluates a user expression with `QJSEngine`
  (single-line, letters and quotes rejected).
- Libertine launching is synchronous on the GUI thread.

## Understanding the project

Before coding:

1. Read the repository's guidelines and documentation, including
   `docs/ARCHITECTURE.md`.
2. Identify its structure, Git state, build files, manifests, tests,
   resources, and CI workflows.
3. Identify the languages, versions, and tools actually in use, notably
   Ubuntu Touch, Lomiri, Clickable, Qt, C++, and QML.
4. Briefly summarize the modules involved in the task, their role, and their
   interactions.

In particular, consult, if they exist: `README`, `CONTRIBUTING`,
`clickable.yaml`, manifests, CMake/qmake files, tests, and CI workflows.
Do not assume a project is empty or that it follows a standard architecture.
Do not replace its architecture or dependencies without established reason and
the user's agreement.

## Documentation and versions

- The documentation index is `docs/README.md`: it lists every `.md` file, its
  status and the single source of truth for each topic. When a duplicate or a
  contradiction shows up, report it and fix it at the source instead of
  copying the text into another file.
- Before delivering any UI change (QML, assets, styles), read and tick
  `docs/UI_VALIDATION.md`; the final report recopies that checklist with
  ✓/✗/N/A and states what could only be checked on a device.
- For information that may have changed, consult the current official
  documentation of UBports/Lomiri, Qt, or the tool concerned.
- Favor sources matching the versions identified in the project (Qt 5,
  Lomiri.Components 1.3, framework 24.04-1.x). Clearly state the assumptions
  made and the versions verified.
- Do not choose an API, dependency, or version solely because it is more
  recent. Check its compatibility with the project and the target.
- If the configuration and the documentation seem incompatible, report the
  problem before modifying the configuration.

## Clickable

The project uses `clickable-ut` and Docker (compilation happens inside Docker
images; nothing else is required on the host).

- Installation, only after authorization:
  `pipx install clickable-ut`
- Update, only after authorization:
  `pipx upgrade clickable-ut`
- Commands documented in the repository (`README.md`, "How to build"), to be
  run from the project root, after confirmation (they use Docker and may
  access the network):
  - build: `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable build --arch arm64`
  - desktop run (tests):
    `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable desktop`
  - device logs: `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable logs`
  - build + install + launch on the device:
    `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable`
    (action on a device: requires explicit confirmation)
  - CI command: `clickable build --libs --app`
- Do not invent other Clickable commands. For a build, installation, test, or
  deployment not documented in the repository, consult the Clickable
  documentation for the version in use and propose the command before running
  it.
- Ask for confirmation before an installation, an update, a network operation,
  or an action on a device.
- Do not treat a desktop test as a validation on a device: confinement,
  permissions, services, and hardware may differ. Specify what was tested and
  what remains to be verified.

## Application security

- Apply the principle of least privilege. Request only the AppArmor
  permissions required by an identified feature.
- Before adding a permission, explain which function needs it and why. Do not
  disable AppArmor and do not bypass confinement to solve a problem.
- Do not assume that access that works on desktop will be allowed or available
  on Ubuntu Touch. Check the behavior in the target context.
- Treat user input, imported files, network data, settings, RSS feeds, WebDAV
  responses, and content received from other applications, as well as custom
  pages, as untrusted.
- Validate inputs and paths. Avoid command injection, code evaluation,
  execution of downloaded content, and arbitrary file access.
- Do not add any secret, token, password, or private data to the code, tests,
  logs, or screenshots.
- Before adding a dependency, check its necessity, provenance, license,
  version, and compatibility with the target. Pin its version if the project
  allows it.
- Do not modify permissions, hooks, credentials, manifests, or publication
  metadata unless required by the task.

## C++, Qt, and QML

- Respect the Qt versions and the project's conventions. Check the
  availability and compatibility of the APIs used.
- In C++, avoid undefined behavior, dangling pointers, lifetime issues,
  uncontrolled concurrent access, and dangerous conversions.
- In Qt, check the lifetime of objects and of signal/slot connections. Do not
  needlessly block the UI thread, and handle asynchronous operations and their
  errors.
- In QML, respect the Lomiri components and conventions already in use. Avoid
  side effects in bindings, duplicated state, and business logic that is hard
  to maintain inside views.
- Inside a delegate (`Repeater`, `delegate:`), read a property of the item that
  declares the repeater **through its id** (`row.spacing`, never `spacing`): a bare
  name does not reach that item, prints one « ReferenceError: … is not defined »,
  and yields **0**, so a width computed from it collapses and a positionneur stacks
  the delegates on the same pixel (measured 2026-12-30 in both images,
  `tools/debug/delegate-scope-check.sh`, `docs/KNOWN_ISSUES.md` §2.43). `width`,
  `height` and `x` bare inside a delegate are the delegate's own and resolve
  normally, which is why such a line reads fine.
- In a signal handler, read only the parameter names the signal declares. A name
  the signal does not declare is not an error: the engine resolves it further up
  the scope chain, onto an inherited property such as `Item.data`, and the page
  keeps running with a wrong value (measured 2026-12-27,
  `tools/debug/signal-param-probe-check.sh`, `docs/KNOWN_ISSUES.md` §2.21).
- In a signal handler, do not read a property **derived** from the one the signal
  announces: the handler runs before the engine re-evaluates that binding, so it
  sees the previous value while the logs stay clean and the file compiles. Build
  the value at the moment of the read, or listen to the derived property itself
  (measured 2026-12-30 in both images, `tools/debug/derived-property-lag-check.sh`,
  `docs/KNOWN_ISSUES.md` §2.41).
- Provide for loading, empty-content, error, and success states when the
  feature requires it.
- Take into account screen sizes, orientation, touch targets, and the
  application lifecycle.
- Respect the existing internationalization: do not add hard-coded visible
  text if the project uses a translation system.
- Preserve existing interfaces and search for their usages before any API
  change. Do not add a dependency for a simple need already safely covered by
  the project.

## Build, tests, and review

- Use `clickable.yaml` and the repository's build files as the reference.
  Identify the commands and procedures actually intended before running them.
- Do not assume that a desktop build validates the package for the device or
  for all target architectures.
- **Tests: a QtTest harness exists, but CI does not run it.** The repository
  has `tests/run.sh` with four QtTest suites (`tests/xmltvhelper/` over real
  XMLTV fixtures, `tests/contacthelper/` for the log guard,
  `tests/terminalaccess/` for the cache hard link and `tests/platform/` for
  QML module detection), executed inside the Clickable container:
  `CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable run tests/run.sh`
  (and `ubuntu-sdk-20.04` for the second target). They cover the C++ helpers
  only: no QML test, and nothing checks the QML imports before runtime. A green
  CI proves neither correct behavior nor the presence of QML modules at runtime.
  Always distinguish "compiles", "tested by `tests/run.sh`", "tested on
  desktop", and "tested on device".
- **Seventeen more verification devices exist and must be used too:**
  - `tools/tests/run.mjs` runs the pure-JavaScript tests of the QML the app
    loads at runtime (`node tools/tests/run.mjs`, e.g. `CalDav.js`,
    `Duration.js`); it needs Node, not Docker, and CI does not run it either.
  - `tools/debug/qml-compile-check.sh` compiles the QML files of the build
    tree inside the Clickable image, **with the app imports resolved** — the
    device that catches a missing QML module before a device, **for the files it
    loads itself**. Its limit was measured on 2026-12-27: a `pragma Singleton`
    file whose own import points at a missing file leaves every component that
    uses that singleton compiling green, because the engine resolves a singleton
    at its first use, not when a dependent component compiles. For that class,
    `tools/debug/rss-model-guard-check.sh`. It needs a build tree (`clickable
    build` once) and runs per batch. Run it once per maintained target
    (`QML_PROBE_IMAGE`), with a build tree of the same framework — measured
    2026-12-30, a 20.04 probe reading a tree built for 24.04 refused `pages/Kodi.qml`
    on « plugin cannot be loaded for module "NetworkHelper" … uses incompatible Qt
    library (5.15.0) », which says nothing about the QML (a file importing no plugin
    was not tested in that configuration). It loads QML only: a `.js`
    argument is announced as out of scope, because `QQmlComponent` reading a `.js`
    answers « Expected token `numeric literal' », which reads like a defect in that
    file (measured twice on 2026-12-30). Since
    2026-12-29 a lot without a summary line prints the container's return code
    and its first 40 lines instead of swallowing them (it is the only way to
    tell a refused image from a killed batch and a core dump), it is not counted
    as a compile failure, and the container is started with
    `QT_QUICK_BACKEND=software` like every other probe of `tools/debug/`. Its own first
lot is a **control lot** it writes itself (one file that must load, one that must
refuse): a broken probe generator can no longer hide behind "0 fichier regardé", and
a gap there prints the generated probe as written. `sh`
`tools/debug/probe-generation-check.sh` (no Docker, no build tree, ~1 s) compares the
bytes of a generated probe across every shell of the machine — the CI red of run
`52612960897` was exactly that: the runner's `/bin/sh` is `dash`, where `echo` turns a
`\n` into a real line break, so the generated probe itself was not valid QML any more
(`toolKit/docs/DEBUG_README.md` §6.1bis has the measurement).
  - `tools/debug/connections-syntax-check.sh` (`sh tools/debug/...`) refuses a
    `Connections` handler written `function onX()`: that form is Qt 5.15+ and
    **connects to nothing under Qt 5.12 without printing anything** (measured
    in both images on 2026-12-27). It reads the working tree — no Docker, no
    build tree — so run it before a review, not after a build.
  - `tools/debug/worker-capabilities-check.sh` answers what a `WorkerScript`
    thread can reach: `Qt.createComponent` does not exist there, so **no QML
    module** (U1db, and therefore the HTTP cache store, included) can be used
    from a worker, while `XMLHttpRequest` is available and runs to completion.
    Measured in both images on 2026-12-27; needs Docker, no build tree.
  - `tools/debug/localstorage-capabilities-check.sh` measures the
    `QtQuick.LocalStorage` boundary: how a column, a rowid and a count come
    back, what a wrong id costs (silent `rowsAffected = 0`), and the absence of
    rollback when a transaction body throws. Needs Docker, no build tree, no
    network; it opens its own database in the container.
  - `tools/debug/doc-line-check.sh` (`sh tools/debug/doc-line-check.sh`) checks
    that every `file:line` reference in `docs/`, `AGENTS.md`, `SECU.md` and
    `README.md` points at a line that exists — partial names are resolved by
    path suffix, then by basename, and an ambiguous reference is reported but
    never guessed — and exits 1 otherwise. `--print` dumps
    `document -> file:line | line content` for the human review that is the only
    thing able to judge **meaning**. Waivers live in
    `tools/debug/doc-line-check.ignore` and each one carries its written
    **reason** (closed-chantier journals, which describe the code of the day they
    were written). It reads the working tree — no Docker, no build tree — and
    cannot see a reference written without a file name. Shown able to fail on a
    control file on 2026-12-27.
  - `tools/debug/doc-line-drift.py` (`python3 tools/debug/doc-line-drift.py`,
    then `--apply`) re-maps the citations that adding or removing lines has
    shifted — the one drift class `doc-line-check.sh` cannot see, because a
    shifted line still exists. Run it in the same lot as the code change, on the
    files that changed, and commit code and documents together. A second run is no
    longer the trap it was: since 2026-12-28 the tool refuses a citation the base
    version of the document did not contain (it was written by hand and already
    points at the tree) and a citation listed in
    `tools/debug/doc-line-check.ignore`, and it prints every refusal rather than
    staying silent. Measured the same day: relaunched after a manual pass, the
    guards in place asked to move 0 citations and listed the refusals; with the
    guards removed it asked to move 79, including numbers already correct —
    `docs/UX_ROADMAP.md` cited line 108 of `qml/pages/TvGuide.qml` and it asked for
    113. The guards were shown not to blind it: a control document absent from the
    base still had line 64 of that file repositioned to 69, and the same control
    carrying an exempted citation printed the refusal instead. Citations whose code
    no longer exists are reported for a human to rewrite, never guessed. A range
    (two numbers separated by a hyphen, e.g. 706 to 719 in
    `qml/pages/TvGuide.qml`) moves as a block, both endpoints together: remapping
    only the first produced an inverted range (722 to 719) that the checker
    accepts because both numbers exist (measured 2026-12-27). A citation already
    wrong in the base is still out of scope — no base-to-tree comparison sees a
    mistake both sides share, only the human review does, and it is not a
    hypothetical: on 2026-12-28 it found eight sentences in three documents whose
    numbers existed but said something else (a comment where `timeWidth` is
    declared, anchors where a delegate calls `isFileSelected()`, a closing brace
    where the Basic header is built, an `EmptyStateMessage` where the EPG grid
    starts, the "now" timer where the window arrows are). A citation written
    without a file name (`:891-898`, following another citation in the same
    sentence) is invisible to that tool and to `doc-line-check.sh`: on
    2026-12-29 a five-line addition shifted 26 file-named citations, which the
    tool moved, and left four bare numbers in place, which the human review
    caught and rewrote with the file name at each number — the same review found
    two numbers already wrong in the base. Write the file name with every number.
  - `tools/debug/signal-param-probe-check.sh` answers what a signal handler
    actually sees, which no reading of QML can settle: an identifier that neither
    the signal nor the file declares raises nothing — measured on 2026-12-27 in
    both images, it silently resolves to the inherited `Item.data` list, so the
    page keeps running with a wrong value and the logs stay clean. The probe also
    shows a declared parameter is delivered intact, including one named `id`.
    Needs Docker, no build tree, no network; a silent image proves nothing, so the
    script exits 1 when an image sends no report or a declared name returns
    nothing.
  - `tools/debug/derived-property-lag-check.sh` answers what a handler sees when it
    reads a property **derived** from the one its signal announces — the trap that
    made the alarms card of tomorrow list today's alarms on 2026-12-30. Both
    maintained images run the handler first and re-evaluate the dependent binding
    afterwards, so the handler reads the previous value; the scalar itself is fresh,
    and the derived property is correct one statement later. Needs Docker, no build
    tree, no network; it prints the four reports it expects, refuses a copy where
    the value comes back fresh (shown the same day with a patched copy: exit 1), and
    exits 1 on an image that prints nothing.
  - `tools/debug/rss-model-guard-check.sh` runs the `RssModel` singleton and
    what its address guard decides (empty row, spaces, `file:`, `https://`), plus
    the insertion of a valid address, `update()` (refused/valid/invalid index)
    and `populateModel()`/`buildModel()` after an update. It exists because a
    `pragma Singleton` is invisible to the compile probe above, and because
    `save()`/`update()` cannot be tested in the Node harness (LocalStorage). It
    loads the singleton through a directory module with a `qmldir`:
    `QQmlComponent` refuses a singleton file ("pragma Singleton files cannot be
    used by QQmlComponent", measured). One target is the built file as shipped,
    the other the same file with `DEBUG_MODE` replaced by `false` — a context
    property recorded by C++ (`debugflags.cpp:33`) that `qmlscene` does not
    provide, so without the mutant the insertion path cannot be reached. Needs
    Docker and a build tree, no network; it exits 1 on no report, on a refused
    address turning true, on a row written despite the guard, and on any call
    raising. Shown able to fail on 2026-12-27 with two copies: a missing
    `UrlGuard.js` (no report at all) and a neutralised guard (four addresses
    accepted, four rows written).
  - `tools/debug/todo-model-check.sh` runs the `TodoModel` singleton (same
    directory-module technique as `RssModel`, `DEBUG_MODE` replaced by `false`)
    and proves that `update()` changes both the database and the mirror model
    for a valid name, refuses an empty name or an out-of-range index, and
    survives `buildModel()`. Needs Docker and a build tree, no network.
  - `tools/debug/snapshot-store-check.sh` runs the snapshot store
    (`qml/helpers/SnapshotStore.qml`, the LocalStorage row per server answer that
    replaced the two settings blobs on 29 December) and what it decides: a copy
    older than seven days must read empty and be dropped by that same read, a body
    over `CachePolicy.MAX_STORED_BODY_BYTES` must be refused **without** losing the
    row already there (it is the page's only offline view), an empty body must
    remove the row, and a copy an older release left in the settings file must be
    adopted with the stamp it carries — never re-stamped to now, or the refresh
    engine would believe it holds a fresh copy. Same directory-module technique and
    the same `DEBUG_MODE` mutation as `TodoModel`; the probe opens its own database
    in the container under keys starting `sonde`, so no application data is read.
    Needs Docker and a build tree, no network; exits 1 on no report and on any call
    raising. Shown able to fail on 29 December with two mutants of a copied build
    tree: a neutralised ceiling (`plafond-refuse` missing) and a neutralised expiry
    (two expectations fail).
  - `tools/debug/datasync-key-check.sh` runs the refresh engine
    (`qml/helpers/DataSync.qml`) and what it decides about an **empty key**: the
    three per-page key builders must return `""` without a uid, and
    `register`/`unregister`/`now` must refuse an empty key without creating any
    state — and the refusal must be printed, because a silent refusal loses a user
    request, which is a desynchronisation. It loads the `DataSync.qml` the build
    ships, in two targets: the file as shipped, and the same file with `DEBUG_MODE`
    replaced by `false` — without that mutation `register()` raises on the context
    property and the path of a **valid** subscription (key recorded, `forced` flag
    delivered, answer timestamped) can never be reached, so a probe checking only
    refusals would let through an engine that refuses everything. Needs Docker and
    a build tree, no network; exits 1 on no report, on a flat key coming back, on
    state written for an empty key, and on a missing refusal log. Shown able to
    fail on 2026-12-28 with two copies: a flat key builder restored
    (`cle-guide-vide:'tvguide:'`) and the empty-key guard of `activity()` removed
    (`activite-vide:forced`). That last guard exists because the probe found the
    defect before any device: between two runs `running` is `""`, so `activity("")`
    answered `forced`, which would spin a page that has no key (measured). A probe
    must also prove its own harness first: passing a *declared* function as the
    refresh handler made `register()` treat it as absent, and the report then said
    the engine refused a valid key — so the probe prints `typeof` its handler
    before any expectation.
  - `tools/debug/folder-search-check.sh` exercises `qml/components/FolderSearch.qml`
    on fixtures it creates itself: the `eager` mode (Musique, Vidéos) walks once
    at load and filters the index, the `lazy` mode (Fichiers) must create no
    index until the first non-empty search, keep the index for the next searches
    and replay a term typed during the walk. It exists because a `FolderListModel`
    with no `folder` loads the process working directory and reports `Ready`:
    the old `Folders.qml` index model therefore still started walking at page
    creation despite the T36 change. Needs Docker and a build tree of the same
    framework, no network; it exits 1 on no report, on the real target not
    scoring 41 passes, and on a mutant where the index `Loader` is active at
    load not being refused (`lazy-idle-index-empty` FAIL). Shown able to fail on
    28 December in both images (mutant: 17 failures, 7 files already indexed).
  - `tools/debug/agenda-feed-check.sh` runs `qml/components/AgendaFeed.qml`, the
    agenda view of the Event widget and of the « Aujourd'hui » page, with a fake
    `NextcloudCalendarModel` (call journal) and the real `DataSync.qml`. It
    checks what the code alone cannot say: that the accounts are collected,
    expanded and handed to the model before the event snapshot
    (`AgendaSnapshot.qml`), that the snapshot read is not rewritten, that an
    unconfigured model gives an empty list without raising, and that each feed
    registers once to `calendarKey` and releases it at the last destruction
    (24 checks). Needs Docker and a build tree of the same framework, no
    network; it exits 1 on no report, on the real target not scoring 24 passes,
    on any QML error, and on a mutant without the `loadAccounts()` call not
    being refused. The QtOrganizer half is out of reach in the image and is
    said in its report. Shown able to fail on 29 December in both images
    (mutant: `configure-appels` at 0, 20 failures).
  - `tools/debug/weather-section-check.sh` runs `qml/pages/today/WeatherSection.qml`
    — the one place where a day becomes columns — on fixtures written in the
    shape the service answers (stamps `2030-01-01T13:00:00`, UTC with no `Z`),
    with two real `XmlListModel`s, a fake settings object and a fake
    `WeatherSource` that journals `attach`/`detach`. It measures what a binding
    only a device would have taught: that a slice-count or hour change moves the
    drawing on its own, that `dayOffset` re-reads the same answer for another day
    without a request, that a column never gets squeezed below the legible floor
    (the day overflows and slides horizontally instead, and a day that fits is not
    slid), that the wind arrow turns with the service's code and is not drawn
    without a reading, that a column carries the mean temperature, the **strongest**
    wind with its own direction and the mean humidity, and that the section
    attaches to the shared source only while its page is on screen (41 checks,
    six mutants: constant slice count, no `onDayOffsetChanged`, no `attach`, no
    column floor, and a highlight that ignores the chosen day — once for the day
    view's column, once for the week view's row).
    Needs Docker and a build tree of the same framework
    (`WEATHER_SECTION_BUILD`, `WEATHER_SECTION_IMAGE`), no network; `KEEP=1`
    leaves the work directory with each target's raw container output. It exits 1
    on no summary, on a real target below 41 passes, on any line matching
    `Cannot specify|will not function` (a `Row`/`Column` that refuses to lay out
    prints neither « error » nor « warning » — see `docs/KNOWN_ISSUES.md` §2.36),
    and on a mutant not refused. Shown able to fail on 30 December with the six
    mutants (10, 4, 1, 3, 1 and 1 failures). **Three limits of this harness are measured,
    not assumed**: a Lomiri `Button` segfaults `UCLomiriShape::updatePaintNode`
    without a GL context (under `-platform offscreen`, even with
    `visible: false`, and the image has no software GL driver, so Xvfb does not
    help) — the script therefore replaces the section's button with an `Item` in
    every copy and refuses a copy that still carries one; a `Component` held only
    in a local variable is garbage-collected and takes the object it created with
    it (dangling reference, rc 139), so the probe's section is created from a
    root property; and a probe that does not call `Qt.quit()` is only stopped by
    the timeout (rc 124) and counts as having no summary. The probe needs
    `import Lomiri.Components` for `units`, like any file of the application.
  - `tools/debug/history-day-check.sh` runs the day filter of
    `qml/widgets/Lastcall.qml` and `qml/widgets/Lastmessage.qml` — what the
    « Aujourd'hui » page shows when the arrows have chosen a day. Nothing else in
    `tools/` reaches this layer: `Lomiri.History` answers through
    `lomiri-history-daemon` over D-Bus, so a fixture database in another `HOME`
    answers nothing (measured 2026-12-30) and a plain Clickable image has no
    seeded journal. The script therefore `docker exec`s into the demo containers
    (`HISTORY_DAY_CONTAINER`, default `lm-demo`, and `lm-demo-2004`) and compares,
    per day, what a `HistoryEventModel` filtered exactly like the widgets returns
    with what SQL counts in the same container — expectations come from the
    journal that was really seeded, never invented; « today » and « tomorrow » are
    checked even when empty, and every event of the journal is checked back to its
    thread (`rattachement-conversations`, with a timed wait so an unanswered model
    cannot pass it by accident). 15 checks green in both containers on 30 December,
    midnight boundary included (a 00:03:24 row belongs to its own day). Shown able
    to fail on three mutants: high bound removed (the whole next day came back:
    `jour-2026-12-18-messages` n=5 attendu=0), the filter put on the
    **conversations** instead of the events — which measured something on its own:
    that model returned another day's rows as if an intersection filter were never
    applied, one more reason a day is only ever filtered on events — and the join
    taken from the **call** threads while the compared events are SMS
    (`orphelins=5`). `docs/KNOWN_ISSUES.md` §3.6 has the four measured facts,
    including `HistoryFilter {}` answering 0 rows on an event model and the two
    models not naming a participant the same way (a thread gives `["33612345678"]`,
    an event `tel:+336…`, and an SMS event carries no participants at all).
  - The `verify` job of `.github/workflows/main.yml` runs the guard, the
    JavaScript tests, the QML probe and the QtTest suites on both frameworks;
    **it has been green on GitHub Actions since 2027-01-01** (run `53204714063`,
    `7991280`), though a green CI still does not prove runtime behaviour.
- A change to a C++ plugin, and any change to a pure function that has no test
  yet (WebDAV parsing, feed sorting, URL building — version comparison is covered
  since 27 December by `tools/tests/versions.test.mjs`), is
  accompanied by tests **in the matching existing harness** (QtTest for C++,
  `tools/tests/` for the runtime JavaScript) — extend it rather than create a
  second one. Ask before introducing any other test infrastructure.
- **Every proposed change must build and pass on all maintained targets**,
  which are `ubuntu-touch-24.04-1.x` (reference) and the 20.04 target. The
  `*-xenial` branches stay in maintenance and receive nothing by default.
- For C++/Qt, check the results and transitions concerned. For QML, check the
  views and interactions affected. Distinguish automated tests from manual
  checks.
- Ask for confirmation before a command that installs dependencies, modifies
  the environment, accesses the network, or acts on a device.
- Do not delete a failing test or reduce its scope to make the suite pass
  without justification.
- After the changes, review the diff to spot accidental changes, generated or
  vendored files modified without reason, regressions, and sensitive data.
- Do not publish, install, or deploy any package without an explicit request.
- In the report, list the commands actually run and clearly distinguish
  checks that succeeded, failed, were not run, and are manual.

## Definition of "done"

A task is done when: the change is limited to what was needed, the diff has
been reviewed, visible strings go through `i18n.tr`, no permission or sensitive
file was modified without justification, versions and documentation
(`docs/ARCHITECTURE.md`) remain consistent with the code, and the report states
what remains to be validated on desktop or on a device.
