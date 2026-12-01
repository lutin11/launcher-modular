package io.github.lutin11.launchermodular

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.List
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private enum class KodiStatus {
    IDLE,
    CONNECTED,
    DISCONNECTED,
    AUTH_FAILED
}

@Composable
fun KodiPage() {
    val context = LocalContext.current
    val store = remember { KodiStore(context) }
    val scope = rememberCoroutineScope()
    var configs by remember { mutableStateOf(store.loadConfigs()) }
    var selectedId by remember { mutableStateOf(store.loadSelectedId()) }
    val activeConfig = configs.firstOrNull { it.id == selectedId }
        ?: configs.firstOrNull()
    val settings = activeConfig?.settings ?: KodiSettings()
    var status by remember { mutableStateOf(KodiStatus.IDLE) }
    var nowPlaying by remember { mutableStateOf<KodiNowPlaying?>(null) }
    var playback by remember { mutableStateOf<KodiPlayback?>(null) }
    var playerId by remember { mutableStateOf<Int?>(null) }
    var volume by remember { mutableStateOf(0) }
    var muted by remember { mutableStateOf(false) }
    var draggingVolume by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var showEditor by remember { mutableStateOf(false) }
    var editorTarget by remember { mutableStateOf<KodiConfig?>(null) }
    var refreshTick by remember { mutableIntStateOf(0) }
    // The page always opens on the instance list (even with a single
    // instance): no connection is attempted until the user taps one, so an
    // absent server costs nothing. The editor and a rotation keep the current
    // screen (pickerChoice saved: true = back to the list, false = remote).
    var pickerChoice by rememberSaveable { mutableStateOf<Boolean?>(null) }
    val showPicker = pickerChoice ?: true

    fun selectConfig(config: KodiConfig) {
        selectedId = config.id
        store.saveSelectedId(config.id)
        pickerChoice = false
        refreshTick++
    }

    fun saveConfig(target: KodiConfig?, name: String, updated: KodiSettings) {
        val id = target?.id ?: java.util.UUID.randomUUID().toString()
        val resolvedName = name.trim().ifBlank {
            updated.host.ifBlank { "Kodi" }
        }
        val config = KodiConfig(id, resolvedName, updated)
        configs = if (target == null)
            configs + config
        else
            configs.map { if (it.id == id) config else it }
        if (selectedId == null || target == null)
            selectedId = id
        store.saveConfigs(configs)
        store.saveSelectedId(selectedId)
        showEditor = false
        refreshTick++
    }

    fun deleteConfig(config: KodiConfig) {
        configs = configs.filterNot { it.id == config.id }
        if (selectedId == config.id)
            selectedId = configs.firstOrNull()?.id
        store.saveConfigs(configs)
        store.saveSelectedId(selectedId)
        refreshTick++
    }

    val client = remember(settings) {
        if (settings.configured) KodiClient(settings) else null
    }

    fun fail(error: Throwable) {
        status = when (error) {
            is KodiAuthException -> KodiStatus.AUTH_FAILED
            else -> KodiStatus.DISCONNECTED
        }
        message = when (status) {
            KodiStatus.AUTH_FAILED -> context.getString(R.string.kodi_auth_failed)
            else -> context.getString(R.string.kodi_connection_failed)
        }
    }

    LaunchedEffect(settings, refreshTick, showPicker) {
        val current = if (showPicker) null else client
        if (current == null) {
            status = KodiStatus.IDLE
            return@LaunchedEffect
        }
        if (status != KodiStatus.CONNECTED)
            status = KodiStatus.IDLE
        message = null
        while (true) {
            try {
                val id = current.activePlayerId()
                playerId = id
                if (id == null) {
                    nowPlaying = null
                    playback = null
                } else {
                    nowPlaying = current.nowPlaying(id)
                    playback = current.playback(id)
                }
                val currentVolume = current.volume()
                if (!draggingVolume) {
                    volume = currentVolume.volume
                    muted = currentVolume.muted
                }
                status = KodiStatus.CONNECTED
                message = null
            } catch (error: Exception) {
                fail(error)
                return@LaunchedEffect
            }
            delay(3000)
        }
    }

    fun playerCommand(block: suspend (KodiClient, Int) -> Unit) {
        val id = playerId ?: return
        val current = client ?: return
        scope.launch {
            try {
                block(current, id)
                message = null
                refreshTick++
            } catch (error: Exception) {
                fail(error)
            }
        }
    }

    fun kodiCommand(block: suspend (KodiClient) -> Unit) {
        val current = client ?: return
        scope.launch {
            try {
                block(current)
                message = null
                refreshTick++
            } catch (error: Exception) {
                fail(error)
            }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.page_kodi),
                style = MaterialTheme.typography.headlineMedium,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier.weight(1f)
            )
            if (!showPicker && configs.size > 1) {
                TextButton(onClick = { pickerChoice = true }) {
                    Text(
                        text = activeConfig?.name.orEmpty(),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
            if (configs.isNotEmpty()) {
                IconButton(onClick = { pickerChoice = true }) {
                    Icon(
                        imageVector = Icons.Default.List,
                        contentDescription = stringResource(R.string.kodi_configurations),
                        tint = MaterialTheme.colorScheme.onBackground
                    )
                }
            }
            if (!showPicker) {
                IconButton(onClick = { refreshTick++ }) {
                    Icon(
                        imageVector = Icons.Default.Refresh,
                        contentDescription = stringResource(R.string.sync_now),
                        tint = MaterialTheme.colorScheme.onBackground
                    )
                }
                IconButton(onClick = {
                    editorTarget = activeConfig
                    showEditor = true
                }) {
                    Icon(
                        imageVector = Icons.Default.Settings,
                        contentDescription = stringResource(R.string.kodi_settings),
                        tint = MaterialTheme.colorScheme.onBackground
                    )
                }
            }
        }

        if (settings.configured && !showPicker) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                val colour = when (status) {
                    KodiStatus.CONNECTED -> Color(0xFF4CAF50)
                    KodiStatus.AUTH_FAILED -> Color(0xFFE53935)
                    KodiStatus.DISCONNECTED -> Color(0xFFE53935)
                    KodiStatus.IDLE -> MaterialTheme.colorScheme.onSurfaceVariant
                }
                Box(
                    Modifier
                        .size(8.dp)
                        .clip(CircleShape)
                        .background(colour)
                )
                Text(
                    text = when (status) {
                        KodiStatus.CONNECTED -> stringResource(R.string.kodi_connected)
                        KodiStatus.AUTH_FAILED -> stringResource(R.string.kodi_auth_failed)
                        KodiStatus.DISCONNECTED -> stringResource(R.string.kodi_disconnected)
                        KodiStatus.IDLE -> stringResource(R.string.kodi_connecting)
                    },
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(start = 6.dp)
                )
            }
        }
        message?.let {
            Text(
                text = it,
                color = MaterialTheme.colorScheme.error,
                fontSize = 12.sp,
                modifier = Modifier.padding(top = 4.dp)
            )
        }

        when {
            showPicker && configs.isNotEmpty() -> KodiInstancePicker(
                configs = configs,
                selectedId = activeConfig?.id,
                onSelect = { selectConfig(it) },
                onEdit = { config ->
                    editorTarget = config
                    showEditor = true
                },
                onAdd = {
                    editorTarget = null
                    showEditor = true
                },
                onDelete = { deleteConfig(it) },
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
            )
            !settings.configured -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                    modifier = Modifier.padding(24.dp)
                ) {
                    Text(
                        text = stringResource(R.string.kodi_not_configured),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 13.sp
                    )
                    Text(
                        text = stringResource(R.string.kodi_hint),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp
                    )
                    Button(onClick = {
                        editorTarget = null
                        showEditor = true
                    }) {
                        Text(stringResource(R.string.kodi_configure))
                    }
                }
            }
            status == KodiStatus.IDLE -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) { CircularProgressIndicator() }
            else -> Column(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                val playing = nowPlaying
                Surface(
                    color = MaterialTheme.colorScheme.surfaceVariant,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(Modifier.padding(14.dp)) {
                        if (playing == null) {
                            Text(
                                text = stringResource(R.string.kodi_nothing_playing),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                fontSize = 13.sp
                            )
                        } else {
                            Text(
                                text = playing.title.ifBlank {
                                    stringResource(R.string.kodi_unknown_media)
                                },
                                color = MaterialTheme.colorScheme.onBackground,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                            if (playing.subtitle.isNotBlank()) {
                                Text(
                                    text = playing.subtitle,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    fontSize = 12.sp,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            playback?.let { state ->
                                LinearProgressIndicator(
                                    progress = { state.percentage / 100f },
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(top = 10.dp)
                                )
                                Row(Modifier.fillMaxWidth()) {
                                    Text(
                                        text = state.position,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        fontSize = 10.sp
                                    )
                                    Spacer(Modifier.weight(1f))
                                    Text(
                                        text = state.duration,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        fontSize = 10.sp
                                    )
                                }
                            }
                        }
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceEvenly,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    KodiTransportButton(
                        iconRes = R.drawable.ic_kodi_previous,
                        description = stringResource(R.string.previous),
                        enabled = playerId != null,
                        onClick = { playerCommand { c, id -> c.previous(id) } }
                    )
                    KodiTransportButton(
                        iconRes = R.drawable.ic_kodi_rewind,
                        description = stringResource(R.string.kodi_rewind),
                        enabled = playerId != null,
                        onClick = { playerCommand { c, id -> c.seek(id, forward = false) } }
                    )
                    IconButton(
                        onClick = { playerCommand { c, id -> c.playPause(id) } },
                        enabled = playerId != null,
                        modifier = Modifier
                            .size(56.dp)
                            .clip(CircleShape)
                            .background(MaterialTheme.colorScheme.primary)
                    ) {
                        if (playback?.playing == true) {
                            Icon(
                                painter = painterResource(R.drawable.ic_kodi_pause),
                                contentDescription = stringResource(R.string.pause),
                                tint = MaterialTheme.colorScheme.onPrimary,
                                modifier = Modifier.size(30.dp)
                            )
                        } else {
                            Icon(
                                imageVector = Icons.Default.PlayArrow,
                                contentDescription = stringResource(R.string.play),
                                tint = MaterialTheme.colorScheme.onPrimary,
                                modifier = Modifier.size(34.dp)
                            )
                        }
                    }
                    KodiTransportButton(
                        iconRes = R.drawable.ic_kodi_forward,
                        description = stringResource(R.string.kodi_forward),
                        enabled = playerId != null,
                        onClick = { playerCommand { c, id -> c.seek(id, forward = true) } }
                    )
                    KodiTransportButton(
                        iconRes = R.drawable.ic_kodi_next,
                        description = stringResource(R.string.next),
                        enabled = playerId != null,
                        onClick = { playerCommand { c, id -> c.next(id) } }
                    )
                    KodiTransportButton(
                        iconRes = R.drawable.ic_kodi_stop,
                        description = stringResource(R.string.stop),
                        enabled = playerId != null,
                        onClick = { playerCommand { c, id -> c.stop(id) } }
                    )
                }

                Row(verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClick = { kodiCommand { it.toggleMute() } }) {
                        Text(stringResource(if (muted) R.string.kodi_unmute else R.string.kodi_mute))
                    }
                    Slider(
                        value = volume.toFloat(),
                        onValueChange = {
                            draggingVolume = true
                            volume = it.roundToInt().coerceIn(0, 100)
                        },
                        onValueChangeFinished = {
                            draggingVolume = false
                            val target = volume
                            kodiCommand { it.setVolume(target) }
                        },
                        valueRange = 0f..100f,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        text = "$volume%",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp,
                        modifier = Modifier.width(38.dp)
                    )
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center
                ) {
                    KodiDpad(
                        enabled = status == KodiStatus.CONNECTED,
                        onUp = { kodiCommand { it.input("Input.Up") } },
                        onDown = { kodiCommand { it.input("Input.Down") } },
                        onLeft = { kodiCommand { it.input("Input.Left") } },
                        onRight = { kodiCommand { it.input("Input.Right") } },
                        onSelect = { kodiCommand { it.input("Input.Select") } }
                    )
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceEvenly
                ) {
                    TextButton(onClick = { kodiCommand { it.input("Input.Back") } }) {
                        Text(stringResource(R.string.back))
                    }
                    TextButton(onClick = { kodiCommand { it.input("Input.Home") } }) {
                        Text(stringResource(R.string.kodi_home))
                    }
                    TextButton(onClick = { kodiCommand { it.input("Input.Info") } }) {
                        Text(stringResource(R.string.kodi_info))
                    }
                    TextButton(onClick = { kodiCommand { it.input("Input.ContextMenu") } }) {
                        Text(stringResource(R.string.kodi_context))
                    }
                }
            }
        }
    }

    if (showEditor) {
        KodiSettingsDialog(
            initialName = editorTarget?.name.orEmpty(),
            initial = editorTarget?.settings ?: KodiSettings(),
            allowDelete = editorTarget != null,
            onDismiss = { showEditor = false },
            onDelete = {
                editorTarget?.let { deleteConfig(it) }
                showEditor = false
            },
            onSave = { name, updated ->
                saveConfig(editorTarget, name, updated)
            }
        )
    }
}

@Composable
private fun KodiTransportButton(
    iconRes: Int,
    description: String,
    enabled: Boolean,
    onClick: () -> Unit
) {
    IconButton(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.size(44.dp)
    ) {
        Icon(
            painter = painterResource(iconRes),
            contentDescription = description,
            tint = if (enabled)
                MaterialTheme.colorScheme.onBackground
            else
                MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.35f),
            modifier = Modifier.size(26.dp)
        )
    }
}

@Composable
private fun KodiDpad(
    enabled: Boolean,
    onUp: () -> Unit,
    onDown: () -> Unit,
    onLeft: () -> Unit,
    onRight: () -> Unit,
    onSelect: () -> Unit
) {
    val buttonSize = 58.dp
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Row(horizontalArrangement = Arrangement.Center) {
            Spacer(Modifier.size(buttonSize))
            KodiDpadButton(
                icon = Icons.Default.KeyboardArrowUp,
                description = stringResource(R.string.kodi_up),
                enabled = enabled,
                size = buttonSize,
                onClick = onUp
            )
            Spacer(Modifier.size(buttonSize))
        }
        Row(horizontalArrangement = Arrangement.Center) {
            KodiDpadButton(
                icon = Icons.AutoMirrored.Filled.ArrowBack,
                description = stringResource(R.string.kodi_left),
                enabled = enabled,
                size = buttonSize,
                onClick = onLeft
            )
            Box(
                modifier = Modifier
                    .size(buttonSize)
                    .padding(4.dp)
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.surfaceVariant)
                    .clickable(enabled = enabled, onClick = onSelect),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(R.string.kodi_ok),
                    color = MaterialTheme.colorScheme.onBackground,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium
                )
            }
            KodiDpadButton(
                icon = Icons.AutoMirrored.Filled.ArrowForward,
                description = stringResource(R.string.kodi_right),
                enabled = enabled,
                size = buttonSize,
                onClick = onRight
            )
        }
        Row(horizontalArrangement = Arrangement.Center) {
            Spacer(Modifier.size(buttonSize))
            KodiDpadButton(
                icon = Icons.Default.KeyboardArrowDown,
                description = stringResource(R.string.kodi_down),
                enabled = enabled,
                size = buttonSize,
                onClick = onDown
            )
            Spacer(Modifier.size(buttonSize))
        }
    }
}

@Composable
private fun KodiDpadButton(
    icon: ImageVector,
    description: String,
    enabled: Boolean,
    size: androidx.compose.ui.unit.Dp,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .size(size)
            .padding(4.dp)
            .clip(CircleShape)
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            imageVector = icon,
            contentDescription = description,
            tint = if (enabled)
                MaterialTheme.colorScheme.onBackground
            else
                MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.35f),
            modifier = Modifier.size(26.dp)
        )
    }
}

@Composable
private fun KodiSettingsDialog(
    initialName: String,
    initial: KodiSettings,
    allowDelete: Boolean,
    onDismiss: () -> Unit,
    onDelete: () -> Unit,
    onSave: (String, KodiSettings) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf(initialName) }
    var host by remember { mutableStateOf(initial.host) }
    var port by remember { mutableStateOf(initial.port.toString()) }
    var user by remember { mutableStateOf(initial.user) }
    var password by remember { mutableStateOf(initial.password) }
    var secure by remember { mutableStateOf(initial.secure) }
    var showPassword by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var testing by remember { mutableStateOf(false) }
    var testResult by remember { mutableStateOf<String?>(null) }
    var testOk by remember { mutableStateOf(false) }

    fun parsed(): KodiSettings? = parseKodiSettings(
        host = host,
        portText = port,
        user = user,
        password = password,
        secure = secure
    )

    fun test() {
        val target = parsed()
        if (target == null) {
            error = context.getString(R.string.kodi_invalid_address)
            return
        }
        error = null
        testResult = null
        scope.launch {
            testing = true
            val result = runCatching { KodiClient(target).ping() }
            testing = false
            testOk = result.isSuccess
            testResult = when {
                result.isSuccess -> context.getString(R.string.connection_ok)
                result.exceptionOrNull() is KodiAuthException ->
                    context.getString(R.string.kodi_auth_failed)
                else -> context.getString(R.string.kodi_connection_failed)
            }
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Surface(
            color = MaterialTheme.colorScheme.surface,
            shape = RoundedCornerShape(16.dp),
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp)
                .imePadding()
        ) {
            Column(
                modifier = Modifier
                    .padding(16.dp)
                    .verticalScroll(rememberScrollState())
            ) {
                Text(
                    text = stringResource(R.string.kodi_settings),
                    style = MaterialTheme.typography.titleLarge,
                    color = MaterialTheme.colorScheme.onBackground
                )
                Text(
                    text = stringResource(R.string.kodi_hint),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 11.sp,
                    modifier = Modifier.padding(top = 2.dp, bottom = 8.dp)
                )
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text(stringResource(R.string.kodi_config_name)) },
                    placeholder = { Text(stringResource(R.string.kodi_config_name_hint)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = host,
                    onValueChange = { host = it },
                    label = { Text(stringResource(R.string.kodi_host)) },
                    placeholder = { Text("192.168.1.20") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = port,
                        onValueChange = { port = it.filter(Char::isDigit) },
                        label = { Text(stringResource(R.string.kodi_port)) },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier
                            .weight(1f)
                            .padding(end = 8.dp)
                    )
                    Switch(
                        checked = secure,
                        onCheckedChange = { secure = it }
                    )
                    Text(
                        text = stringResource(R.string.kodi_https),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp,
                        modifier = Modifier.padding(start = 6.dp)
                    )
                }
                OutlinedTextField(
                    value = user,
                    onValueChange = { user = it },
                    label = { Text(stringResource(R.string.kodi_user)) },
                    singleLine = true,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 8.dp)
                )
                OutlinedTextField(
                    value = password,
                    onValueChange = { password = it },
                    label = { Text(stringResource(R.string.kodi_password)) },
                    singleLine = true,
                    visualTransformation = if (showPassword)
                        VisualTransformation.None
                    else
                        PasswordVisualTransformation(),
                    trailingIcon = {
                        TextButton(onClick = { showPassword = !showPassword }) {
                            Text(
                                stringResource(
                                    if (showPassword) R.string.hide_password
                                    else R.string.show_password
                                )
                            )
                        }
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 8.dp)
                )
                Text(
                    text = stringResource(R.string.kodi_http_warning),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 11.sp,
                    modifier = Modifier.padding(top = 8.dp)
                )
                error?.let {
                    Text(
                        text = it,
                        color = MaterialTheme.colorScheme.error,
                        fontSize = 11.sp
                    )
                }
                testResult?.let {
                    Text(
                        text = it,
                        color = if (testOk)
                            MaterialTheme.colorScheme.primary
                        else
                            MaterialTheme.colorScheme.error,
                        fontSize = 11.sp
                    )
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Button(
                        onClick = { test() },
                        enabled = !testing
                    ) {
                        Text(
                            text = stringResource(R.string.test_connection),
                            maxLines = 1
                        )
                    }
                    if (testing) {
                        CircularProgressIndicator(
                            modifier = Modifier
                                .padding(start = 10.dp)
                                .size(18.dp),
                            strokeWidth = 2.dp
                        )
                    }
                }
                // Two rows rather than one: with four actions, the last text
                // button used to collapse to a sliver (the label then wrapped
                // one letter per line). Each row now always fits.
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 4.dp),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    if (allowDelete) {
                        TextButton(onClick = onDelete) {
                            Text(
                                text = stringResource(R.string.delete),
                                color = MaterialTheme.colorScheme.error,
                                maxLines = 1
                            )
                        }
                    }
                    TextButton(onClick = onDismiss) {
                        Text(
                            text = stringResource(R.string.cancel),
                            maxLines = 1
                        )
                    }
                    TextButton(onClick = {
                        val target = parsed()
                        if (target == null) {
                            error = context.getString(R.string.kodi_invalid_address)
                        } else {
                            error = null
                            onSave(name, target)
                        }
                    }) {
                        Text(
                            text = stringResource(R.string.save),
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

/**
 * Landing screen of the Kodi page when several instances are configured:
 * the user picks the server to connect to, or manages the list, before any
 * connection is attempted.
 */
@Composable
private fun KodiInstancePicker(
    configs: List<KodiConfig>,
    selectedId: String?,
    onSelect: (KodiConfig) -> Unit,
    onEdit: (KodiConfig) -> Unit,
    onAdd: () -> Unit,
    onDelete: (KodiConfig) -> Unit,
    modifier: Modifier = Modifier
) {
    Column(modifier = modifier) {
        Text(
            text = stringResource(R.string.kodi_choose_instance),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            fontSize = 13.sp,
            modifier = Modifier.padding(vertical = 10.dp)
        )
        LazyColumn(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            items(configs, key = { it.id }) { config ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(MaterialTheme.colorScheme.surfaceVariant)
                        .clickable { onSelect(config) }
                        .padding(start = 14.dp, end = 4.dp, top = 8.dp, bottom = 8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = config.name,
                            color = if (config.id == selectedId)
                                MaterialTheme.colorScheme.primary
                            else
                                MaterialTheme.colorScheme.onBackground,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Text(
                            text = config.settings.host +
                                if (config.settings.host.isNotBlank())
                                    ":" + config.settings.port
                                else "",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            fontSize = 11.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    if (config.id == selectedId) {
                        Icon(
                            imageVector = Icons.Default.Check,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.primary,
                            modifier = Modifier
                                .padding(end = 4.dp)
                                .size(20.dp)
                        )
                    }
                    IconButton(onClick = { onEdit(config) }) {
                        Icon(
                            imageVector = Icons.Default.Settings,
                            contentDescription = stringResource(R.string.edit),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                    IconButton(onClick = { onDelete(config) }) {
                        Icon(
                            imageVector = Icons.Default.Delete,
                            contentDescription = stringResource(R.string.delete),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
            }
        }
        Button(
            onClick = onAdd,
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 12.dp)
        ) {
            Icon(
                imageVector = Icons.Default.Add,
                contentDescription = null,
                modifier = Modifier.size(18.dp)
            )
            Text(
                text = stringResource(R.string.kodi_add_config),
                modifier = Modifier.padding(start = 8.dp)
            )
        }
    }
}
