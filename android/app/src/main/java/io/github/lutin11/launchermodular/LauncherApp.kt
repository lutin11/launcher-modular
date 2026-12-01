package io.github.lutin11.launchermodular

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.viewmodel.compose.viewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.UUID

@Composable
fun LauncherApp() {
    val context = LocalContext.current
    val repository = remember { PageRepository(context) }
    val pages = remember {
        mutableStateListOf<LauncherPage>().apply { addAll(repository.loadPages()) }
    }

    val versionName = remember { appVersionName(context) }
    val releaseNotesStore = remember { ReleaseNotesStore(context) }
    val onboardingStore = remember { OnboardingStore(context) }
    var onboardingCompleted by remember { mutableStateOf(onboardingStore.isCompleted()) }
    if (!onboardingCompleted) {
        val initialAccount = remember { NextcloudAccountStore(context).load() }
        OnboardingScreen(
            initialSelected = pages
                .map { it.type }
                .filter { it != PageType.HOME }
                .toSet(),
            initialAccount = initialAccount,
            onFinish = { selected, account ->
                val pageConfigs = PageConfigStore(context)
                pages
                    .filter { it.type != PageType.HOME && it.type !in selected }
                    .forEach {
                        pageConfigs.remove(it.id)
                        clearNextcloudCalendarCache(context, it.id)
                    }

                val home = pages.firstOrNull { it.type == PageType.HOME }
                    ?: LauncherPage(UUID.randomUUID().toString(), PageType.HOME)
                val existing = pages
                    .filter { it.type != PageType.HOME }
                    .associateBy { it.type }
                val orderedExisting = pages
                    .map { it.type }
                    .filter { it != PageType.HOME && it in selected }
                    .distinct()
                val newTypes = PageType.values().filter {
                    it != PageType.HOME && it in selected && it !in orderedExisting
                }
                val updated = buildList {
                    add(home)
                    orderedExisting.forEach { type -> existing[type]?.let { add(it) } }
                    newTypes.forEach { add(LauncherPage(UUID.randomUUID().toString(), it)) }
                }
                pages.clear()
                pages.addAll(updated)
                repository.savePages(updated)
                repository.saveCurrentPage(0)
                account?.let { NextcloudAccountStore(context).save(it) }
                onboardingStore.complete()
                releaseNotesStore.markSeen(versionName)
                onboardingCompleted = true
            },
            onSkip = {
                repository.savePages(pages)
                onboardingStore.complete()
                releaseNotesStore.markSeen(versionName)
                onboardingCompleted = true
            }
        )
        return
    }

    var showNewFeatures by remember {
        mutableStateOf(releaseNotesStore.lastSeen() != versionName)
    }
    if (showNewFeatures) {
        NewFeaturesScreen(
            version = versionName,
            onClose = {
                releaseNotesStore.markSeen(versionName)
                showNewFeatures = false
            }
        )
        return
    }

    val initialPage = remember {
        repository.loadCurrentPage().coerceIn(0, (pages.size - 1).coerceAtLeast(0))
    }
    val pagerState = rememberPagerState(
        initialPage = initialPage,
        pageCount = { pages.size }
    )
    val scope = rememberCoroutineScope()

    val viewModel: LauncherViewModel = viewModel()
    val homeViewModel: HomeViewModel = viewModel()
    val apps by viewModel.apps.collectAsState()
    val loading by viewModel.loading.collectAsState()
    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) {
        homeViewModel.refresh()
    }
    val requestPermissions: (Array<String>) -> Unit = { permissions ->
        permissionLauncher.launch(permissions)
    }

    val backgroundStore = remember { WallpaperStore(context) }
    var background by remember { mutableStateOf(backgroundStore.load()) }
    val wallpaperPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            runCatching {
                context.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            }
            background = background.copy(
                mode = BackgroundMode.IMAGE,
                imageUri = uri.toString()
            )
            backgroundStore.save(background)
        }
    }
    val wallpaper by produceState<ImageBitmap?>(
        initialValue = null,
        background.mode,
        background.imageUri,
        background.blur
    ) {
        value = if (background.mode != BackgroundMode.IMAGE) {
            null
        } else {
            background.imageUri?.let { stored ->
                withContext(Dispatchers.IO) {
                    decodeWallpaper(context, Uri.parse(stored))?.let { decoded ->
                        val blurred = blurWallpaper(decoded, background.blur)
                        if (blurred !== decoded)
                            decoded.recycle()
                        blurred.asImageBitmap()
                    }
                }
            }
        }
    }

    var showDrawer by rememberSaveable { mutableStateOf(false) }
    var showHomeSettings by rememberSaveable { mutableStateOf(false) }
    var clockFullScreenSettings by remember { mutableStateOf<ClockSettings?>(null) }
    var query by rememberSaveable { mutableStateOf("") }
    var showManagePages by remember { mutableStateOf(false) }
    var pageToRemove by remember { mutableStateOf<LauncherPage?>(null) }

    // Applications installed or removed while the launcher is in the
    // background appear when the user comes back.
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                viewModel.refresh()
                homeViewModel.refresh()
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    LaunchedEffect(pagerState.currentPage) {
        repository.saveCurrentPage(pagerState.currentPage)
    }
    LaunchedEffect(pages.size) {
        if (pages.isNotEmpty() && pagerState.currentPage > pages.lastIndex)
            pagerState.scrollToPage(pages.lastIndex)
    }

    fun addPage(type: PageType) {
        if (type == PageType.HOME && pages.any { it.type == PageType.HOME })
            return
        pages.add(LauncherPage(UUID.randomUUID().toString(), type))
        repository.savePages(pages)
        scope.launch { pagerState.animateScrollToPage(pages.lastIndex) }
    }

    fun movePage(from: Int, to: Int) {
        if (from == to || from !in pages.indices || to !in pages.indices)
            return
        val currentId = pages.getOrNull(pagerState.currentPage)?.id
        val moved = pages.removeAt(from)
        pages.add(to, moved)
        repository.savePages(pages)
        val target = pages.indexOfFirst { it.id == currentId }
        if (target >= 0)
            scope.launch { pagerState.scrollToPage(target) }
    }

    fun removePage(page: LauncherPage) {
        if (pages.size <= 1) {
            pageToRemove = null
            return
        }
        val index = pages.indexOf(page)
        pages.remove(page)
        PageConfigStore(context).remove(page.id)
        clearNextcloudCalendarCache(context, page.id)
        if (pages.isEmpty())
            pages.add(LauncherPage(UUID.randomUUID().toString(), PageType.HOME))
        repository.savePages(pages)
        pageToRemove = null
        scope.launch { pagerState.scrollToPage(index.coerceIn(0, pages.lastIndex)) }
    }

    BackHandler(enabled = showDrawer && !showHomeSettings) { showDrawer = false }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
    ) {
        when (background.mode) {
            BackgroundMode.IMAGE -> {
                wallpaper?.let { bitmap ->
                    Image(
                        bitmap = bitmap,
                        contentDescription = null,
                        modifier = Modifier.fillMaxSize(),
                        contentScale = ContentScale.Crop
                    )
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(Color.Black.copy(alpha = background.overlay))
                    )
                }
            }
            BackgroundMode.COLOR -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Color(background.color))
                )
            }
            BackgroundMode.NONE -> Unit
        }

        if (showHomeSettings) {
            HomeSettingsScreen(
                homeViewModel = homeViewModel,
                apps = apps,
                wallpaper = wallpaper,
                background = background,
                onChooseWallpaper = { wallpaperPicker.launch(arrayOf("image/*")) },
                onRemoveWallpaper = {
                    background.imageUri?.let { stored ->
                        runCatching {
                            context.contentResolver.releasePersistableUriPermission(
                                Uri.parse(stored),
                                Intent.FLAG_GRANT_READ_URI_PERMISSION
                            )
                        }
                    }
                    background = background.copy(
                        mode = BackgroundMode.NONE,
                        imageUri = null
                    )
                    backgroundStore.save(background)
                },
                onColorSelected = { color ->
                    background = background.copy(
                        mode = BackgroundMode.COLOR,
                        color = color
                    )
                    backgroundStore.save(background)
                },
                onOverlayChange = { value ->
                    background = background.copy(overlay = value)
                    backgroundStore.save(background)
                },
                onBlurChange = { value ->
                    background = background.copy(blur = value)
                    backgroundStore.save(background)
                },
                onResetBackground = {
                    background.imageUri?.let { stored ->
                        runCatching {
                            context.contentResolver.releasePersistableUriPermission(
                                Uri.parse(stored),
                                Intent.FLAG_GRANT_READ_URI_PERMISSION
                            )
                        }
                    }
                    backgroundStore.reset()
                    background = BackgroundSettings.DEFAULT
                },
                onBack = { showHomeSettings = false },
                onReplayOnboarding = {
                    showHomeSettings = false
                    onboardingCompleted = false
                },
                onRequestPermissions = requestPermissions
            )
        } else if (showDrawer) {
            AppDrawer(
                apps = apps,
                loading = loading,
                query = query,
                onQueryChange = { query = it },
                onBack = { showDrawer = false }
            )
        } else {
            Column(
                modifier = Modifier.fillMaxSize()
            ) {
                HorizontalPager(
                    state = pagerState,
                    modifier = Modifier
                        .weight(1f)
                        .windowInsetsPadding(
                            WindowInsets.safeDrawing.only(
                                WindowInsetsSides.Top + WindowInsetsSides.Horizontal
                            )
                        )
                ) { pageIndex ->
                    val page = pages.getOrNull(pageIndex)
                    if (page != null) {
                        key(page.id) {
                            PageContent(
                                page = page,
                                homeViewModel = homeViewModel,
                                apps = apps,
                                onOpenSettings = { showHomeSettings = true },
                                onRequestPermissions = requestPermissions,
                                onEnterClockFullScreen = { clockFullScreenSettings = it }
                            )
                        }
                    }
                }
                LauncherBar(
                    pages = pages,
                    pagerState = pagerState,
                    onManagePages = { showManagePages = true }
                )
            }
        }

        clockFullScreenSettings?.let { settings ->
            ClockFullScreenOverlay(
                settings = settings,
                onClose = { clockFullScreenSettings = null }
            )
        }
    }

    if (showManagePages) {
        ManagePagesDialog(
            pages = pages,
            onMove = { from, to -> movePage(from, to) },
            onAdd = { type -> addPage(type) },
            onRemove = { page ->
                showManagePages = false
                pageToRemove = page
            },
            onDismiss = { showManagePages = false }
        )
    }
    pageToRemove?.let { page ->
        AlertDialog(
            onDismissRequest = { pageToRemove = null },
            title = { Text(stringResource(R.string.remove_page_title)) },
            text = { Text(stringResource(R.string.remove_page_text)) },
            confirmButton = {
                TextButton(onClick = { removePage(page) }) {
                    Text(stringResource(R.string.remove))
                }
            },
            dismissButton = {
                TextButton(onClick = { pageToRemove = null }) {
                    Text(stringResource(R.string.cancel))
                }
            }
        )
    }
}

@Composable
private fun PageContent(
    page: LauncherPage,
    homeViewModel: HomeViewModel,
    apps: List<AppEntry>,
    onOpenSettings: () -> Unit,
    onRequestPermissions: (Array<String>) -> Unit,
    onEnterClockFullScreen: (ClockSettings) -> Unit
) {
    when (page.type) {
        PageType.HOME -> HomePage(
            homeViewModel = homeViewModel,
            apps = apps,
            onOpenSettings = onOpenSettings,
            onRequestPermissions = onRequestPermissions
        )
        PageType.CLOCK -> ClockPage(onEnterFullScreen = onEnterClockFullScreen)
        PageType.NOTES -> NotesPage()
        PageType.NEXTCLOUD_FOLDERS -> NextcloudFoldersPage(page.id)
        PageType.TODO -> TodoPage()
        PageType.CALENDAR -> CalendarPage(onRequestPermissions)
        PageType.VIDEOS -> VideosPage(onRequestPermissions)
        PageType.PICTURE -> PicturePage(onRequestPermissions)
        PageType.MUSIC -> MusicPage(onRequestPermissions)
        PageType.RSS -> RssPage()
        PageType.FOLDERS -> FoldersPage()
        PageType.NEXTCLOUD_CALENDAR -> NextcloudCalendarPage(page.id)
        PageType.TV_GUIDE -> TvGuidePage()
        PageType.KODI -> KodiPage()
        PageType.TVHEADEND -> TvheadendPage()
    }
}

@Composable
private fun NotesPage() {
    val context = LocalContext.current
    val store = remember { NotesStore(context) }
    val syncStore = remember { NotesSyncSettingsStore(context) }
    val scope = rememberCoroutineScope()
    var notes by remember { mutableStateOf(store.load()) }
    var syncSettings by remember { mutableStateOf(syncStore.load()) }
    var editingNote by remember { mutableStateOf<Note?>(null) }
    var showSyncSettings by remember { mutableStateOf(false) }
    var syncing by remember { mutableStateOf(false) }
    var syncMessage by remember { mutableStateOf<String?>(null) }
    var syncFailed by remember { mutableStateOf(false) }
    var lastSyncAt by remember { mutableStateOf(syncStore.loadLastSync()) }
    var noteToDelete by remember { mutableStateOf<Note?>(null) }
    val tutorialStore = remember { MarkdownTutorialStore(context) }
    var showMarkdownHelp by remember { mutableStateOf(!tutorialStore.hasSeen()) }

    fun closeMarkdownHelp() {
        tutorialStore.markSeen()
        showMarkdownHelp = false
    }

    LaunchedEffect(Unit) {
        if (store.isDemoSeeded())
            return@LaunchedEffect
        val demoTitle = context.getString(R.string.markdown_demo_title)
        val seeded = if (notes.any { it.title == demoTitle })
            notes
        else
            notes + createMarkdownDemoNote(demoTitle)
        notes = seeded
        store.save(seeded)
        store.markDemoSeeded()
    }

    fun upsertNote(updated: Note): List<Note> {
        val stamped = updated.copy(updatedAt = System.currentTimeMillis())
        notes = if (notes.any { it.id == stamped.id })
            notes.map { if (it.id == stamped.id) stamped else it }
        else
            notes + stamped
        store.save(notes)
        return notes
    }

    fun startSync(sourceNotes: List<Note> = notes) {
        if (!syncSettings.configured) {
            showSyncSettings = true
            return
        }
        if (syncing)
            return
        scope.launch {
            syncing = true
            syncMessage = null
            val result = withContext(Dispatchers.IO) {
                NextcloudNotesClient(syncSettings).sync(sourceNotes)
            }
            if (result.failure == null) {
                notes = result.notes
                store.save(notes)
                syncFailed = false
                lastSyncAt = System.currentTimeMillis()
                syncStore.saveLastSync(lastSyncAt)
                syncMessage = context.getString(
                    R.string.sync_done,
                    result.downloaded,
                    result.uploaded
                )
            } else {
                syncFailed = true
                syncMessage = syncErrorMessage(context, result)
            }
            syncing = false
        }
    }

    fun deleteNote(note: Note) {
        if (syncing)
            return
        if (syncSettings.configured && note.remoteName.isNotBlank()) {
            scope.launch {
                syncing = true
                syncMessage = null
                val result = withContext(Dispatchers.IO) {
                    NextcloudNotesClient(syncSettings).delete(note)
                }
                if (result.success) {
                    notes = notes.filterNot { it.id == note.id }
                    store.save(notes)
                    syncFailed = false
                    syncMessage = context.getString(R.string.note_deleted)
                } else {
                    syncFailed = true
                    syncMessage = syncErrorMessage(context, result.failure, result.httpCode)
                }
                syncing = false
            }
        } else {
            notes = notes.filterNot { it.id == note.id }
            store.save(notes)
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.notes),
                style = MaterialTheme.typography.headlineMedium,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier.weight(1f)
            )
            if (syncing) {
                Box(
                    modifier = Modifier.size(48.dp),
                    contentAlignment = Alignment.Center
                ) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(20.dp),
                        strokeWidth = 2.dp
                    )
                }
            } else {
                IconButton(onClick = { startSync() }) {
                    Icon(
                        imageVector = Icons.Default.Refresh,
                        contentDescription = stringResource(R.string.sync_now),
                        tint = if (syncSettings.configured)
                            MaterialTheme.colorScheme.primary
                        else
                            MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.38f)
                    )
                }
            }
            IconButton(
                onClick = {
                    editingNote = Note(
                        UUID.randomUUID().toString(),
                        "",
                        "",
                        updatedAt = System.currentTimeMillis()
                    )
                }
            ) {
                Icon(
                    imageVector = Icons.Default.Add,
                    contentDescription = stringResource(R.string.new_note),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            IconButton(onClick = { showSyncSettings = true }) {
                Icon(
                    imageVector = Icons.Default.MoreVert,
                    contentDescription = stringResource(R.string.nextcloud_sync),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            IconButton(onClick = { showMarkdownHelp = true }) {
                Icon(
                    painter = painterResource(R.drawable.ic_help),
                    contentDescription = stringResource(R.string.markdown_help),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
        }

        when {
            syncing -> {
                LinearProgressIndicator(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(2.dp),
                    color = MaterialTheme.colorScheme.primary,
                    trackColor = MaterialTheme.colorScheme.surfaceVariant
                )
                Text(
                    text = stringResource(R.string.syncing),
                    color = MaterialTheme.colorScheme.primary,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(top = 4.dp, bottom = 4.dp)
                )
            }
            syncMessage != null -> {
                Text(
                    text = syncMessage!!,
                    color = if (syncFailed)
                        MaterialTheme.colorScheme.error
                    else
                        MaterialTheme.colorScheme.primary,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(bottom = 4.dp)
                )
            }
            !syncSettings.configured -> Text(
                text = stringResource(R.string.sync_status_not_configured),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp,
                modifier = Modifier.padding(bottom = 4.dp)
            )
            lastSyncAt > 0L -> Text(
                text = context.getString(
                    R.string.sync_last,
                    java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT)
                        .format(java.util.Date(lastSyncAt))
                ),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp,
                modifier = Modifier.padding(bottom = 4.dp)
            )
            else -> Text(
                text = stringResource(R.string.sync_never),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp,
                modifier = Modifier.padding(bottom = 4.dp)
            )
        }

        if (notes.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(R.string.no_notes),
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentPadding = PaddingValues(vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(count = notes.size, key = { notes[it].id }) { index ->
                    val note = notes[index]
                    NoteCard(
                        note = note,
                        onClick = { editingNote = note },
                        onLongClick = { noteToDelete = note }
                    )
                }
            }
        }
    }

    editingNote?.let { note ->
        NoteEditorScreen(
            note = note,
            isNew = notes.none { it.id == note.id },
            syncConfigured = syncSettings.configured,
            onSaveDraft = { updated -> upsertNote(updated) },
            onSaveAndSync = { updated -> startSync(upsertNote(updated)) },
            onDelete = {
                notes = notes.filterNot { it.id == note.id }
                store.save(notes)
                editingNote = null
            },
            onDismiss = { editingNote = null }
        )
    }

    if (showSyncSettings) {
        NotesSyncSettingsDialog(
            settings = syncSettings,
            onSave = { updated ->
                syncStore.save(updated)
                syncStore.saveLastSync(0L)
                syncSettings = updated
                lastSyncAt = 0L
                syncMessage = null
                showSyncSettings = false
            },
            onClear = {
                syncStore.clear()
                syncSettings = NotesSyncSettings()
                lastSyncAt = 0L
                syncMessage = null
                showSyncSettings = false
            },
            onDismiss = { showSyncSettings = false }
        )
    }

    noteToDelete?.let { note ->
        val remoteDeletion =
            syncSettings.configured && note.remoteName.isNotBlank()
        AlertDialog(
            onDismissRequest = { noteToDelete = null },
            title = { Text(stringResource(R.string.delete_note_title)) },
            text = {
                Text(
                    stringResource(
                        if (remoteDeletion)
                            R.string.delete_note_text_remote
                        else
                            R.string.delete_note_text
                    )
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        noteToDelete = null
                        deleteNote(note)
                    }
                ) {
                    Text(stringResource(R.string.delete))
                }
            },
            dismissButton = {
                TextButton(onClick = { noteToDelete = null }) {
                    Text(stringResource(R.string.cancel))
                }
            }
        )
    }

    if (showMarkdownHelp) {
        MarkdownTutorialDialog(onDismiss = { closeMarkdownHelp() })
    }
}

private fun syncErrorMessage(context: Context, result: SyncResult): String =
    syncErrorMessage(context, result.failure, result.httpCode)

private fun syncErrorMessage(
    context: Context,
    failure: SyncFailure?,
    httpCode: Int = 0
): String = when (failure) {
    SyncFailure.AUTHENTICATION -> context.getString(R.string.sync_error_auth)
    SyncFailure.NETWORK -> context.getString(R.string.sync_error_network)
    SyncFailure.CONFIGURATION -> context.getString(R.string.sync_error_config)
    SyncFailure.HTTP -> context.getString(R.string.sync_error_http, httpCode)
    null -> ""
}

@Composable
private fun NotesSyncSettingsDialog(
    settings: NotesSyncSettings,
    onSave: (NotesSyncSettings) -> Unit,
    onClear: () -> Unit,
    onDismiss: () -> Unit
) {
    var url by remember(settings.url) { mutableStateOf(settings.url) }
    var user by remember(settings.user) { mutableStateOf(settings.user) }
    var password by remember(settings.password) { mutableStateOf(settings.password) }
    var folder by remember(settings.folder) { mutableStateOf(settings.folder) }
    var passwordVisible by remember { mutableStateOf(false) }
    var testing by remember { mutableStateOf(false) }
    var testStatus by remember { mutableStateOf<Boolean?>(null) }
    var testError by remember { mutableStateOf<String?>(null) }
    var testedFingerprint by remember { mutableStateOf<String?>(null) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    fun currentSettings() = NotesSyncSettings(
        url = url.trim().trimEnd('/'),
        user = user.trim(),
        password = password,
        folder = folder.trim().ifBlank { "Notes" }
    )

    fun invalidateTest() {
        testStatus = null
        testError = null
        testedFingerprint = null
    }

    fun validateConnection(saveAfter: Boolean) {
        if (testing)
            return
        val candidate = currentSettings()
        val fingerprint = candidate.toString()
        if (saveAfter && testStatus == true && testedFingerprint == fingerprint) {
            onSave(candidate)
            return
        }
        testing = true
        testStatus = null
        testError = null
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                NextcloudNotesClient(candidate).testConnection()
            }
            testing = false
            testStatus = result.success
            if (result.success) {
                testedFingerprint = fingerprint
                testError = null
                if (saveAfter)
                    onSave(candidate)
            } else {
                testedFingerprint = null
                testError = syncErrorMessage(context, result.failure, result.httpCode)
            }
        }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.nextcloud_sync)) },
        text = {
            Column(
                modifier = Modifier
                    .heightIn(max = 420.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = stringResource(R.string.nextcloud_sync_hint),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                OutlinedTextField(
                    value = url,
                    onValueChange = {
                        url = it
                        invalidateTest()
                    },
                    label = { Text(stringResource(R.string.nextcloud_url)) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = user,
                    onValueChange = {
                        user = it
                        invalidateTest()
                    },
                    label = { Text(stringResource(R.string.nextcloud_user)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = password,
                    onValueChange = {
                        password = it
                        invalidateTest()
                    },
                    label = { Text(stringResource(R.string.nextcloud_password)) },
                    singleLine = true,
                    visualTransformation = if (passwordVisible)
                        VisualTransformation.None
                    else
                        PasswordVisualTransformation(),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                    trailingIcon = {
                        TextButton(onClick = { passwordVisible = !passwordVisible }) {
                            Text(
                                text = stringResource(
                                    if (passwordVisible)
                                        R.string.hide_password
                                    else
                                        R.string.show_password
                                ),
                                fontSize = 11.sp
                            )
                        }
                    },
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = folder,
                    onValueChange = {
                        folder = it
                        invalidateTest()
                    },
                    label = { Text(stringResource(R.string.nextcloud_folder)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TextButton(
                        onClick = { validateConnection(saveAfter = false) },
                        enabled = !testing &&
                            url.isNotBlank() &&
                            user.isNotBlank() &&
                            password.isNotBlank()
                    ) {
                        Text(
                            text = stringResource(
                                if (testing)
                                    R.string.testing_connection
                                else
                                    R.string.test_connection
                            )
                        )
                    }
                    if (!testing && testStatus != null) {
                        Icon(
                            imageVector = if (testStatus == true)
                                Icons.Default.Check
                            else
                                Icons.Default.Close,
                            contentDescription = stringResource(
                                if (testStatus == true)
                                    R.string.connection_ok
                                else
                                    R.string.connection_failed
                            ),
                            tint = if (testStatus == true)
                                CallIncomingColor
                            else
                                MaterialTheme.colorScheme.error,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
                if (testStatus == false && testError != null) {
                    Text(
                        text = testError!!,
                        color = MaterialTheme.colorScheme.error,
                        fontSize = 12.sp
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                onClick = { validateConnection(saveAfter = true) },
                enabled = !testing &&
                    url.isNotBlank() &&
                    user.isNotBlank() &&
                    password.isNotBlank()
            ) {
                Text(
                    text = stringResource(
                        if (testing) R.string.testing_connection else R.string.save
                    )
                )
            }
        },
        dismissButton = {
            Row {
                if (settings.configured) {
                    TextButton(onClick = onClear) {
                        Text(stringResource(R.string.forget))
                    }
                }
                TextButton(onClick = onDismiss) {
                    Text(stringResource(R.string.cancel))
                }
            }
        }
    )
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun NoteCard(
    note: Note,
    onClick: () -> Unit,
    onLongClick: () -> Unit
) {
    Surface(
        color = MaterialTheme.colorScheme.surface,
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .combinedClickable(
                onClick = onClick,
                onLongClick = onLongClick
            )
    ) {
        Column(
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Text(
                text = note.title.ifBlank { stringResource(R.string.untitled) },
                color = MaterialTheme.colorScheme.onSurface,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (note.body.isNotBlank()) {
                Text(
                    text = markdownToPlainText(note.body),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 13.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
private fun NoteEditorScreen(
    note: Note,
    isNew: Boolean,
    syncConfigured: Boolean,
    onSaveDraft: (Note) -> Unit,
    onSaveAndSync: (Note) -> Unit,
    onDelete: () -> Unit,
    onDismiss: () -> Unit
) {
    var title by remember(note.id) { mutableStateOf(note.title) }
    var body by remember(note.id) { mutableStateOf(note.body) }
    var preview by remember(note.id) { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }
    val bodyFocusRequester = remember { FocusRequester() }

    LaunchedEffect(note.id) {
        runCatching { bodyFocusRequester.requestFocus() }
    }

    fun updatedNote() = note.copy(title = title, body = body)

    fun close() {
        if (title != note.title || body != note.body)
            onSaveDraft(updatedNote())
        onDismiss()
    }

    LaunchedEffect(title, body) {
        if (title == note.title && body == note.body)
            return@LaunchedEffect
        delay(350)
        onSaveDraft(updatedNote())
    }

    Dialog(
        onDismissRequest = { close() },
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false
        )
    ) {
        Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .windowInsetsPadding(WindowInsets.safeDrawing)
                    .imePadding()
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 4.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = { close() }) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = stringResource(R.string.back),
                            tint = MaterialTheme.colorScheme.onBackground
                        )
                    }
                    BasicTextField(
                        value = title,
                        onValueChange = { title = it },
                        modifier = Modifier
                            .weight(1f)
                            .padding(horizontal = 8.dp),
                        singleLine = true,
                        textStyle = MaterialTheme.typography.titleLarge.copy(
                            color = MaterialTheme.colorScheme.onBackground
                        ),
                        cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                        decorationBox = { innerTextField ->
                            Box(Modifier.fillMaxWidth()) {
                                if (title.isBlank()) {
                                    Text(
                                        text = stringResource(R.string.note_title),
                                        style = MaterialTheme.typography.titleLarge,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                                innerTextField()
                            }
                        }
                    )
                    IconButton(onClick = { preview = !preview }) {
                        if (preview) {
                            Icon(
                                imageVector = Icons.Default.Edit,
                                contentDescription = stringResource(R.string.markdown_edit),
                                tint = MaterialTheme.colorScheme.primary
                            )
                        } else {
                            Icon(
                                painter = painterResource(R.drawable.ic_visibility),
                                contentDescription = stringResource(R.string.markdown_preview),
                                tint = MaterialTheme.colorScheme.primary
                            )
                        }
                    }
                    if (syncConfigured) {
                        IconButton(onClick = {
                            onSaveAndSync(updatedNote())
                            onDismiss()
                        }) {
                            Icon(
                                imageVector = Icons.Default.Check,
                                contentDescription = stringResource(R.string.save_and_sync),
                                tint = MaterialTheme.colorScheme.primary
                            )
                        }
                    }
                    IconButton(onClick = { confirmDelete = true }) {
                        Icon(
                            imageVector = Icons.Default.Delete,
                            contentDescription = stringResource(R.string.delete),
                            tint = MaterialTheme.colorScheme.onBackground
                        )
                    }
                }

                when {
                    preview && body.isBlank() -> Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .weight(1f)
                            .padding(16.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = stringResource(R.string.markdown_empty),
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    preview -> Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f)
                            .verticalScroll(rememberScrollState())
                            .padding(horizontal = 16.dp, vertical = 8.dp)
                    ) {
                        MarkdownPreview(body)
                    }
                    else -> BasicTextField(
                        value = body,
                        onValueChange = { body = it },
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f)
                            .focusRequester(bodyFocusRequester)
                            .padding(horizontal = 16.dp, vertical = 8.dp),
                        textStyle = MaterialTheme.typography.bodyLarge.copy(
                            color = MaterialTheme.colorScheme.onBackground
                        ),
                        cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                        decorationBox = { innerTextField ->
                            Box(Modifier.fillMaxSize()) {
                                if (body.isEmpty()) {
                                    Text(
                                        text = stringResource(R.string.note_body_markdown),
                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                                innerTextField()
                            }
                        }
                    )
                }
            }
        }
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text(stringResource(R.string.delete_note_title)) },
            text = { Text(stringResource(R.string.delete_note_text)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    onDelete()
                    onDismiss()
                }) {
                    Text(stringResource(R.string.delete))
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) {
                    Text(stringResource(R.string.cancel))
                }
            }
        )
    }
}

@Composable
private fun LauncherBar(
    pages: List<LauncherPage>,
    pagerState: PagerState,
    onManagePages: () -> Unit
) {
    val scope = rememberCoroutineScope()
    Surface(color = MaterialTheme.colorScheme.surface) {
        Column {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(MaterialTheme.colorScheme.primary)
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .height(48.dp)
                    .padding(horizontal = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = 4.dp),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically
            ) {
                pages.forEachIndexed { index, page ->
                    val selected = pagerState.currentPage == index
                    Box(
                        modifier = Modifier
                            .size(48.dp)
                            .clip(CircleShape)
                            .clickable {
                                scope.launch { pagerState.scrollToPage(index) }
                            },
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            painter = painterResource(pageIconRes(page.type)),
                            contentDescription = pageTypeLabel(page.type),
                            tint = if (selected)
                                MaterialTheme.colorScheme.primary
                            else
                                MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
            }
            IconButton(onClick = onManagePages) {
                Icon(
                    imageVector = Icons.Default.MoreVert,
                    contentDescription = stringResource(R.string.manage_pages)
                )
            }
            }
        }
    }
}

@Composable
private fun ManagePagesDialog(
    pages: List<LauncherPage>,
    onMove: (Int, Int) -> Unit,
    onAdd: (PageType) -> Unit,
    onRemove: (LauncherPage) -> Unit,
    onDismiss: () -> Unit
) {
    val availablePages = PageType.values().filter { type ->
        pages.none { it.type == type }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.manage_pages)) },
        text = {
            Column(
                modifier = Modifier
                    .heightIn(max = 420.dp)
                    .verticalScroll(rememberScrollState())
            ) {
                pages.forEachIndexed { index, page ->
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(
                            painter = painterResource(pageIconRes(page.type)),
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(22.dp)
                        )
                        Text(
                            text = pageTypeLabel(page.type),
                            color = MaterialTheme.colorScheme.onSurface,
                            fontSize = 14.sp,
                            modifier = Modifier
                                .weight(1f)
                                .padding(start = 8.dp)
                        )
                        IconButton(
                            onClick = { onMove(index, index - 1) },
                            enabled = index > 0,
                            modifier = Modifier.size(40.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.KeyboardArrowUp,
                                contentDescription = stringResource(R.string.move_up),
                                modifier = Modifier.size(20.dp)
                            )
                        }
                        IconButton(
                            onClick = { onMove(index, index + 1) },
                            enabled = index < pages.lastIndex,
                            modifier = Modifier.size(40.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.KeyboardArrowDown,
                                contentDescription = stringResource(R.string.move_down),
                                modifier = Modifier.size(20.dp)
                            )
                        }
                        IconButton(
                            onClick = { onRemove(page) },
                            enabled = pages.size > 1,
                            modifier = Modifier.size(40.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.Delete,
                                contentDescription = stringResource(R.string.remove),
                                modifier = Modifier.size(20.dp)
                            )
                        }
                    }
                }
                Text(
                    text = stringResource(R.string.available_pages),
                    color = MaterialTheme.colorScheme.primary,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier.padding(top = 12.dp, bottom = 4.dp)
                )
                if (availablePages.isEmpty()) {
                    Text(
                        text = stringResource(R.string.no_available_pages),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp,
                        modifier = Modifier.padding(bottom = 4.dp)
                    )
                } else {
                    availablePages.forEach { type ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .pointerInput(type) {
                                    var total = 0f
                                    detectVerticalDragGestures(
                                        onDragStart = { total = 0f },
                                        onVerticalDrag = { change, dragAmount ->
                                            total += dragAmount
                                            change.consume()
                                        },
                                        onDragEnd = {
                                            if (total < -36.dp.toPx())
                                                onAdd(type)
                                        }
                                    )
                                }
                                .padding(vertical = 2.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                painter = painterResource(pageIconRes(type)),
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(22.dp)
                            )
                            Text(
                                text = pageTypeLabel(type),
                                color = MaterialTheme.colorScheme.onSurface,
                                fontSize = 14.sp,
                                modifier = Modifier
                                    .weight(1f)
                                    .padding(start = 8.dp)
                            )
                            IconButton(
                                onClick = { onAdd(type) },
                                modifier = Modifier.size(40.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Default.KeyboardArrowUp,
                                    contentDescription = stringResource(R.string.add_page),
                                    tint = MaterialTheme.colorScheme.primary,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.close))
            }
        }
    )
}

@Composable
internal fun pageTypeLabel(type: PageType): String = stringResource(
    when (type) {
        PageType.HOME -> R.string.page_home
        PageType.CLOCK -> R.string.page_clock
        PageType.NOTES -> R.string.page_notes
        PageType.NEXTCLOUD_FOLDERS -> R.string.page_nextcloud_folders
        PageType.TODO -> R.string.page_todo
        PageType.CALENDAR -> R.string.page_calendar
        PageType.VIDEOS -> R.string.page_videos
        PageType.PICTURE -> R.string.page_picture
        PageType.MUSIC -> R.string.page_music
        PageType.RSS -> R.string.page_rss
        PageType.FOLDERS -> R.string.page_folders
        PageType.NEXTCLOUD_CALENDAR -> R.string.page_nextcloud_calendar
        PageType.TV_GUIDE -> R.string.page_tv_guide
        PageType.KODI -> R.string.page_kodi
        PageType.TVHEADEND -> R.string.page_tvheadend
    }
)

internal fun pageIconRes(type: PageType): Int = when (type) {
    PageType.HOME -> R.drawable.ic_page_home
    PageType.CLOCK -> R.drawable.ic_page_clock
    PageType.NOTES -> R.drawable.ic_page_notes
    PageType.NEXTCLOUD_FOLDERS -> R.drawable.ic_page_nextcloud_folders
    PageType.TODO -> R.drawable.ic_page_todo
    PageType.CALENDAR -> R.drawable.ic_page_calendar
    PageType.VIDEOS -> R.drawable.ic_page_videos
    PageType.PICTURE -> R.drawable.ic_page_picture
    PageType.MUSIC -> R.drawable.ic_page_music
    PageType.RSS -> R.drawable.ic_page_rss
    PageType.FOLDERS -> R.drawable.ic_page_folders
    PageType.NEXTCLOUD_CALENDAR -> R.drawable.ic_page_nextcloudcalendar
    PageType.TV_GUIDE -> R.drawable.ic_page_tv
    PageType.KODI -> R.drawable.ic_page_kodi
    PageType.TVHEADEND -> R.drawable.ic_page_tvheadend
}

@Composable
private fun AppDrawer(
    apps: List<AppEntry>,
    loading: Boolean,
    query: String,
    onQueryChange: (String) -> Unit,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val filtered = remember(apps, query) {
        if (query.isBlank()) apps
        else apps.filter { it.label.contains(query, ignoreCase = true) }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .windowInsetsPadding(WindowInsets.safeDrawing)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                    contentDescription = stringResource(R.string.back),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            OutlinedTextField(
                value = query,
                onValueChange = onQueryChange,
                modifier = Modifier.weight(1f),
                singleLine = true,
                placeholder = { Text(stringResource(R.string.search_apps)) },
                leadingIcon = {
                    Icon(
                        Icons.Default.Search,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            )
        }

        when {
            loading -> Box(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.Center
            ) {
                CircularProgressIndicator()
            }
            filtered.isEmpty() -> Box(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(R.string.no_apps),
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            else -> LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = 84.dp),
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(12.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                items(count = filtered.size, key = { filtered[it].packageName }) { index ->
                    val app = filtered[index]
                    AppTile(
                        app = app,
                        onClick = { launchApp(context, app.packageName) },
                        onLongClick = { openAppInfo(context, app.packageName) }
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AppTile(app: AppEntry, onClick: () -> Unit, onLongClick: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .combinedClickable(onClick = onClick, onLongClick = onLongClick)
            .padding(vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Image(
            bitmap = app.icon,
            contentDescription = app.label,
            modifier = Modifier
                .size(56.dp)
                .clip(RoundedCornerShape(14.dp)),
            contentScale = ContentScale.Fit
        )
        Text(
            text = app.label,
            fontSize = 12.sp,
            color = MaterialTheme.colorScheme.onBackground,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 2.dp)
        )
    }
}

fun launchApp(context: Context, packageName: String) {
    val intent = context.packageManager.getLaunchIntentForPackage(packageName)
        ?: Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .setPackage(packageName)
    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    try {
        context.startActivity(intent)
    } catch (error: ActivityNotFoundException) {
        // The application disappeared between the refresh and the click.
    }
}

internal fun openAppInfo(context: Context, packageName: String) {
    val intent = Intent(
        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
        Uri.fromParts("package", packageName, null)
    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    try {
        context.startActivity(intent)
    } catch (error: ActivityNotFoundException) {
        // No system settings activity: nothing else to offer.
    }
}
