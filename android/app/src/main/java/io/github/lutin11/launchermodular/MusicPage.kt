package io.github.lutin11.launchermodular

import android.Manifest
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.List
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewmodel.compose.viewModel
import kotlinx.coroutines.delay

private fun musicPermission(): String =
    if (Build.VERSION.SDK_INT >= 33)
        Manifest.permission.READ_MEDIA_AUDIO
    else
        Manifest.permission.READ_EXTERNAL_STORAGE

/**
 * Music page: a file browser over the shared Music directory, like the QML
 * version. Every audio format the device can decode is listed (no MediaStore
 * indexing needed); the player, the queue and the saved playlists work on
 * top of it.
 */
@Composable
fun MusicPage(onRequestPermissions: (Array<String>) -> Unit) {
    val context = LocalContext.current
    val viewModel: MusicViewModel = viewModel()
    var granted by remember { mutableStateOf(context.hasPermission(musicPermission())) }
    var query by remember { mutableStateOf("") }
    var showPlaylists by remember { mutableStateOf(false) }
    var newPlaylistName by remember { mutableStateOf("") }
    var playlistToDelete by remember { mutableStateOf<SavedPlaylist?>(null) }

    LaunchedEffect(granted) {
        if (granted)
            viewModel.loadDirectory()
    }

    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                val nowGranted = context.hasPermission(musicPermission())
                if (nowGranted && !granted)
                    viewModel.loadDirectory(force = true)
                granted = nowGranted
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    LaunchedEffect(viewModel.isPlaying, viewModel.currentIndex) {
        while (viewModel.isPlaying) {
            viewModel.refreshPosition()
            delay(500)
        }
    }

    // A short pause avoids walking the tree on every keystroke.
    LaunchedEffect(query) {
        delay(300)
        viewModel.search(query)
    }

    BackHandler(enabled = showPlaylists) { showPlaylists = false }
    BackHandler(enabled = !showPlaylists && query.isNotEmpty()) { query = "" }
    BackHandler(enabled = !showPlaylists && query.isEmpty() && viewModel.currentFolder.isNotEmpty()) {
        viewModel.goUp()
    }

    val searching = query.isNotBlank()
    val visibleTracks = if (searching) viewModel.searchResults else viewModel.tracks
    val allSelected = visibleTracks.isNotEmpty() && visibleTracks.all { viewModel.isSelected(it) }
    val subFolderPaths = remember(viewModel.folders, viewModel.currentFolder) {
        viewModel.folders.map { childFolder(viewModel.currentFolder, it.name) }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (showPlaylists) {
                IconButton(onClick = { showPlaylists = false }) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                        contentDescription = stringResource(R.string.back),
                        tint = MaterialTheme.colorScheme.onBackground
                    )
                }
            }
            Text(
                text = stringResource(
                    if (showPlaylists) R.string.playlists else R.string.page_music
                ),
                style = MaterialTheme.typography.headlineMedium,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier.weight(1f)
            )
            if (!showPlaylists) {
                IconButton(onClick = {
                    if (searching)
                        viewModel.search(query)
                    else
                        viewModel.loadDirectory(force = true)
                }) {
                    Icon(
                        imageVector = Icons.Default.Refresh,
                        contentDescription = stringResource(R.string.sync_now),
                        tint = MaterialTheme.colorScheme.onBackground
                    )
                }
                IconButton(onClick = { showPlaylists = true }) {
                    Icon(
                        imageVector = Icons.Default.List,
                        contentDescription = stringResource(R.string.playlists),
                        tint = MaterialTheme.colorScheme.onBackground
                    )
                }
            }
        }

        if (!showPlaylists) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 8.dp),
                singleLine = true,
                leadingIcon = {
                    Icon(
                        imageVector = Icons.Default.Search,
                        contentDescription = null
                    )
                },
                trailingIcon = if (query.isNotEmpty()) {
                    {
                        IconButton(onClick = { query = "" }) {
                            Icon(
                                imageVector = Icons.Default.Close,
                                contentDescription = stringResource(R.string.close)
                            )
                        }
                    }
                } else {
                    null
                },
                placeholder = { Text(stringResource(R.string.search_music)) }
            )
            if (!searching && viewModel.currentFolder.isNotEmpty()) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 4.dp)
                ) {
                    IconButton(
                        onClick = viewModel::goUp,
                        modifier = Modifier.size(48.dp)
                    ) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = stringResource(R.string.back),
                            tint = MaterialTheme.colorScheme.onBackground
                        )
                    }
                    Text(
                        text = viewModel.currentFolder,
                        color = MaterialTheme.colorScheme.onBackground,
                        fontSize = 14.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }

        RefreshableBox(
            refreshing = !showPlaylists &&
                viewModel.loading &&
                viewModel.tracks.isNotEmpty(),
            onRefresh = {
                if (!showPlaylists)
                    viewModel.loadDirectory(force = true)
            },
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
        ) {
            when {
                !granted -> PermissionBox(onGrant = {
                    onRequestPermissions(arrayOf(musicPermission()))
                })
                showPlaylists -> PlaylistsPanel(
                    viewModel = viewModel,
                    newName = newPlaylistName,
                    onNameChange = { newPlaylistName = it },
                    onLoad = { showPlaylists = false },
                    onDelete = { playlistToDelete = it }
                )
                searching && viewModel.searching -> LoadingBox()
                searching -> MusicList(
                    viewModel = viewModel,
                    query = query,
                    subFolders = emptyList(),
                    visibleTracks = viewModel.searchResults,
                    allSelected = allSelected,
                    showFolderInSubtitle = true,
                    onFolderOpen = viewModel::enterFolder,
                    onPlayTrack = { item -> viewModel.playFrom(viewModel.searchResults, item) }
                )
                viewModel.loading -> LoadingBox()
                viewModel.loadFailed -> ErrorBox(onRetry = {
                    viewModel.loadDirectory(force = true)
                })
                viewModel.folders.isEmpty() && viewModel.tracks.isEmpty() -> EmptyBox(
                    text = stringResource(
                        if (viewModel.currentFolder.isEmpty())
                            R.string.no_music
                        else
                            R.string.music_folder_empty
                    )
                )
                else -> MusicList(
                    viewModel = viewModel,
                    query = query,
                    subFolders = subFolderPaths,
                    visibleTracks = viewModel.tracks,
                    allSelected = allSelected,
                    showFolderInSubtitle = false,
                    onFolderOpen = viewModel::enterFolder,
                    onPlayTrack = { item -> viewModel.playFrom(viewModel.tracks, item) }
                )
            }
        }

        if (viewModel.playlist.isNotEmpty()) {
            PlayerBar(
                viewModel = viewModel,
                onShowPlaylists = { showPlaylists = true }
            )
        }
    }

    playlistToDelete?.let { saved ->
        AlertDialog(
            onDismissRequest = { playlistToDelete = null },
            title = { Text(stringResource(R.string.delete_playlist_title)) },
            text = { Text(stringResource(R.string.delete_playlist_text, saved.name)) },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.deletePlaylist(saved.name)
                    playlistToDelete = null
                }) {
                    Text(stringResource(R.string.delete))
                }
            },
            dismissButton = {
                TextButton(onClick = { playlistToDelete = null }) {
                    Text(stringResource(R.string.cancel))
                }
            }
        )
    }
}

@Composable
private fun MusicList(
    viewModel: MusicViewModel,
    query: String,
    subFolders: List<String>,
    visibleTracks: List<AudioItem>,
    allSelected: Boolean,
    showFolderInSubtitle: Boolean,
    onFolderOpen: (String) -> Unit,
    onPlayTrack: (AudioItem) -> Unit
) {
    Column(modifier = Modifier.fillMaxSize()) {
        if (visibleTracks.isNotEmpty()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable {
                        if (allSelected)
                            viewModel.deselectAll(visibleTracks)
                        else
                            viewModel.selectAll(visibleTracks)
                    }
                    .padding(vertical = 2.dp)
            ) {
                Checkbox(
                    checked = allSelected,
                    onCheckedChange = {
                        if (allSelected)
                            viewModel.deselectAll(visibleTracks)
                        else
                            viewModel.selectAll(visibleTracks)
                    }
                )
                Text(
                    text = stringResource(
                        if (allSelected) R.string.deselect_all else R.string.select_all
                    ),
                    color = MaterialTheme.colorScheme.onBackground,
                    fontSize = 14.sp
                )
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = pluralStringResource(
                        R.plurals.playlist_track_count,
                        viewModel.playlist.size,
                        viewModel.playlist.size
                    ),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
            }
        }

        if (visibleTracks.isEmpty() && (subFolders.isEmpty() || query.isNotBlank())) {
            EmptyBox(
                text = stringResource(
                    if (query.isNotBlank()) R.string.no_music else R.string.music_folder_empty
                )
            )
        } else {
            LazyColumn(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth(),
                contentPadding = PaddingValues(vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                items(subFolders, key = { "folder:$it" }) { folder ->
                    FolderRow(
                        path = folder,
                        onClick = { onFolderOpen(folder) }
                    )
                }
                items(visibleTracks, key = { "track:${it.uri}" }) { item ->
                    TrackRow(
                        item = item,
                        selected = viewModel.isSelected(item),
                        isCurrent = viewModel.currentIndex >= 0 &&
                            viewModel.playlist.getOrNull(viewModel.currentIndex)?.uri == item.uri,
                        isPlaying = viewModel.isPlaying,
                        subtitleFolder = item.folder.takeIf { showFolderInSubtitle },
                        onToggle = { viewModel.toggleSelection(item) },
                        onPlay = { onPlayTrack(item) }
                    )
                }
            }
        }
    }
}

/**
 * A folder row, laid out on the same grid as the track rows: the space of the
 * checkbox is kept empty so the folder icon and name line up with the music
 * note and the title.
 */
@Composable
private fun FolderRow(path: String, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Spacer(modifier = Modifier.width(48.dp))
        Icon(
            painter = painterResource(R.drawable.ic_folder),
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
            modifier = Modifier.size(20.dp)
        )
        Text(
            text = folderName(path),
            color = MaterialTheme.colorScheme.onBackground,
            fontSize = 15.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun TrackRow(
    item: AudioItem,
    selected: Boolean,
    isCurrent: Boolean,
    isPlaying: Boolean,
    subtitleFolder: String?,
    onToggle: () -> Unit,
    onPlay: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onToggle)
            .padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Checkbox(checked = selected, onCheckedChange = { onToggle() })
        Icon(
            painter = painterResource(R.drawable.ic_music_note),
            contentDescription = null,
            tint = if (isCurrent)
                MaterialTheme.colorScheme.primary
            else
                MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(20.dp)
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = item.title,
                color = if (isCurrent)
                    MaterialTheme.colorScheme.primary
                else
                    MaterialTheme.colorScheme.onBackground,
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = listOfNotNull(
                    item.artist.ifBlank { item.displayName },
                    subtitleFolder
                ).joinToString(" · "),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 11.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Text(
            text = formatDuration(item.duration),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 11.sp
        )
        IconButton(onClick = onPlay, modifier = Modifier.size(40.dp)) {
            if (isCurrent && isPlaying) {
                Icon(
                    painter = painterResource(R.drawable.ic_kodi_pause),
                    contentDescription = stringResource(R.string.pause),
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(22.dp)
                )
            } else {
                Icon(
                    imageVector = Icons.Default.PlayArrow,
                    contentDescription = stringResource(R.string.play),
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(24.dp)
                )
            }
        }
    }
}

@Composable
private fun PlayerBar(
    viewModel: MusicViewModel,
    onShowPlaylists: () -> Unit
) {
    val current = viewModel.playlist.getOrNull(viewModel.currentIndex)
    val sliderMax = viewModel.duration.coerceAtLeast(1L)
    var dragPosition by remember { mutableStateOf<Float?>(null) }
    val primary = MaterialTheme.colorScheme.primary
    val muted = MaterialTheme.colorScheme.onSurfaceVariant

    Surface(
        color = MaterialTheme.colorScheme.surface,
        shape = RoundedCornerShape(12.dp),
        tonalElevation = 3.dp,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
    ) {
        Column(modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = current?.title.orEmpty(),
                        color = MaterialTheme.colorScheme.onSurface,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = current?.artist.orEmpty(),
                        color = muted,
                        fontSize = 11.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                Text(
                    text = if (viewModel.currentIndex >= 0)
                        "${viewModel.currentIndex + 1}/${viewModel.playlist.size}"
                    else
                        viewModel.playlist.size.toString(),
                    color = muted,
                    fontSize = 11.sp
                )
            }

            Slider(
                value = (dragPosition ?: viewModel.position.toFloat())
                    .coerceIn(0f, sliderMax.toFloat()),
                onValueChange = { dragPosition = it },
                onValueChangeFinished = {
                    dragPosition?.let { viewModel.seekTo(it.toLong()) }
                    dragPosition = null
                },
                valueRange = 0f..sliderMax.toFloat(),
                enabled = viewModel.duration > 0,
                modifier = Modifier.fillMaxWidth()
            )

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceEvenly,
                verticalAlignment = Alignment.CenterVertically
            ) {
                IconButton(onClick = viewModel::toggleShuffle, modifier = Modifier.size(40.dp)) {
                    Icon(
                        painter = painterResource(R.drawable.ic_shuffle),
                        contentDescription = stringResource(R.string.shuffle),
                        tint = if (viewModel.shuffle) primary else muted,
                        modifier = Modifier.size(22.dp)
                    )
                }
                IconButton(onClick = viewModel::previous, modifier = Modifier.size(40.dp)) {
                    Icon(
                        painter = painterResource(R.drawable.ic_kodi_previous),
                        contentDescription = stringResource(R.string.previous),
                        tint = MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.size(24.dp)
                    )
                }
                IconButton(onClick = viewModel::togglePlayPause, modifier = Modifier.size(44.dp)) {
                    if (viewModel.isPlaying) {
                        Icon(
                            painter = painterResource(R.drawable.ic_kodi_pause),
                            contentDescription = stringResource(R.string.pause),
                            tint = primary,
                            modifier = Modifier.size(28.dp)
                        )
                    } else {
                        Icon(
                            imageVector = Icons.Default.PlayArrow,
                            contentDescription = stringResource(R.string.play),
                            tint = primary,
                            modifier = Modifier.size(30.dp)
                        )
                    }
                }
                IconButton(
                    onClick = {
                        if (viewModel.isPlaying)
                            viewModel.stopPlayback()
                        else
                            viewModel.clearPlaylist()
                    },
                    modifier = Modifier.size(40.dp)
                ) {
                    if (viewModel.isPlaying) {
                        Icon(
                            painter = painterResource(R.drawable.ic_kodi_stop),
                            contentDescription = stringResource(R.string.stop),
                            tint = MaterialTheme.colorScheme.onSurface,
                            modifier = Modifier.size(22.dp)
                        )
                    } else {
                        Icon(
                            imageVector = Icons.Default.Delete,
                            contentDescription = stringResource(R.string.clear_playlist),
                            tint = muted,
                            modifier = Modifier.size(22.dp)
                        )
                    }
                }
                IconButton(onClick = viewModel::next, modifier = Modifier.size(40.dp)) {
                    Icon(
                        painter = painterResource(R.drawable.ic_kodi_next),
                        contentDescription = stringResource(R.string.next),
                        tint = MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.size(24.dp)
                    )
                }
                IconButton(onClick = viewModel::toggleRepeat, modifier = Modifier.size(40.dp)) {
                    Icon(
                        painter = painterResource(
                            if (viewModel.repeatMode == RepeatMode.ONE)
                                R.drawable.ic_repeat_one
                            else
                                R.drawable.ic_repeat
                        ),
                        contentDescription = stringResource(
                            if (viewModel.repeatMode == RepeatMode.ONE)
                                R.string.repeat_one
                            else
                                R.string.repeat
                        ),
                        tint = if (viewModel.repeatMode != RepeatMode.NONE) primary else muted,
                        modifier = Modifier.size(22.dp)
                    )
                }
                IconButton(onClick = onShowPlaylists, modifier = Modifier.size(40.dp)) {
                    Icon(
                        imageVector = Icons.Default.List,
                        contentDescription = stringResource(R.string.playlists),
                        tint = MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.size(22.dp)
                    )
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = formatDuration(viewModel.position),
                    color = muted,
                    fontSize = 10.sp
                )
                Spacer(modifier = Modifier.width(8.dp))
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = formatDuration(viewModel.duration),
                    color = muted,
                    fontSize = 10.sp
                )
            }
        }
    }
}

@Composable
private fun PlaylistsPanel(
    viewModel: MusicViewModel,
    newName: String,
    onNameChange: (String) -> Unit,
    onLoad: () -> Unit,
    onDelete: (SavedPlaylist) -> Unit
) {
    Column(modifier = Modifier.fillMaxSize()) {
        OutlinedTextField(
            value = newName,
            onValueChange = { onNameChange(it.take(PlaylistStore.MAX_NAME_LENGTH)) },
            modifier = Modifier.fillMaxWidth(),
            singleLine = true,
            label = { Text(stringResource(R.string.new_playlist)) },
            trailingIcon = {
                IconButton(
                    onClick = {
                        if (viewModel.saveCurrentPlaylist(newName))
                            onNameChange("")
                    },
                    enabled = newName.isNotBlank() && viewModel.playlist.isNotEmpty()
                ) {
                    Icon(
                        imageVector = Icons.Default.Add,
                        contentDescription = stringResource(R.string.save_playlist)
                    )
                }
            }
        )
        Text(
            text = if (viewModel.playlist.isEmpty())
                stringResource(R.string.playlist_empty)
            else
                pluralStringResource(
                    R.plurals.playlist_track_count,
                    viewModel.playlist.size,
                    viewModel.playlist.size
                ),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 12.sp,
            modifier = Modifier.padding(top = 6.dp)
        )

        if (viewModel.savedPlaylists.isEmpty()) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth(),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(R.string.no_playlists),
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth(),
                contentPadding = PaddingValues(vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                items(viewModel.savedPlaylists, key = { it.name }) { saved ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                viewModel.loadSavedPlaylist(saved)
                                onLoad()
                            }
                            .padding(vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Default.List,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.primary
                        )
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = saved.name,
                                color = MaterialTheme.colorScheme.onBackground,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = pluralStringResource(
                                    R.plurals.playlist_track_count,
                                    saved.tracks.size,
                                    saved.tracks.size
                                ),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                fontSize = 11.sp
                            )
                        }
                        IconButton(onClick = { onDelete(saved) }) {
                            Icon(
                                imageVector = Icons.Default.Delete,
                                contentDescription = stringResource(R.string.delete),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PermissionBox(onGrant: () -> Unit) {
    Box(
        modifier = Modifier.fillMaxSize(),
        contentAlignment = Alignment.Center
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                text = stringResource(R.string.music_permission),
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Button(onClick = onGrant) {
                Text(stringResource(R.string.grant))
            }
        }
    }
}

@Composable
private fun LoadingBox() {
    Box(
        modifier = Modifier.fillMaxSize(),
        contentAlignment = Alignment.Center
    ) {
        CircularProgressIndicator()
    }
}

@Composable
private fun ErrorBox(onRetry: () -> Unit) {
    Box(
        modifier = Modifier.fillMaxSize(),
        contentAlignment = Alignment.Center
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                text = stringResource(R.string.music_dir_error),
                color = MaterialTheme.colorScheme.error
            )
            Button(onClick = onRetry) {
                Text(stringResource(R.string.folders_retry))
            }
        }
    }
}

@Composable
private fun EmptyBox(text: String) {
    Box(
        modifier = Modifier.fillMaxSize(),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

private fun formatDuration(milliseconds: Long): String {
    val totalSeconds = (milliseconds / 1000).coerceAtLeast(0)
    val minutes = totalSeconds / 60
    val seconds = totalSeconds % 60
    return "%d:%02d".format(minutes, seconds)
}
