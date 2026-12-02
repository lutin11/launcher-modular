package io.github.lutin11.launchermodular

import androidx.compose.foundation.background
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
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
import androidx.compose.material3.Surface
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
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
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private data class TvheadendCancelTarget(val uuid: String, val title: String)

private data class TvheadendRemoveTarget(val uuid: String, val title: String)

private data class TvheadendCacheKey(
    val baseUrl: String,
    val user: String,
    val maxChannels: Int
)

/**
 * Keeps the last guide and recordings for the configured server so that
 * swiping away from the page and back does not fetch them again. A change of
 * server settings or the explicit refresh action forces a new request.
 */
private object TvheadendCache {

    private var key: TvheadendCacheKey? = null
    var guide: TvheadendGuide? = null
    var recordings: TvheadendRecordings? = null

    fun matches(settings: TvheadendSettings): Boolean =
        key == keyOf(settings)

    fun storeGuide(settings: TvheadendSettings, value: TvheadendGuide) {
        switchTo(settings)
        guide = value
    }

    fun storeRecordings(settings: TvheadendSettings, value: TvheadendRecordings) {
        switchTo(settings)
        recordings = value
    }

    private fun switchTo(settings: TvheadendSettings) {
        val current = keyOf(settings)
        if (key != current) {
            key = current
            guide = null
            recordings = null
        }
    }

    private fun keyOf(settings: TvheadendSettings) =
        TvheadendCacheKey(settings.baseUrl, settings.user, settings.maxChannels)
}

@Composable
fun TvheadendPage() {
    val context = LocalContext.current
    val store = remember { TvheadendStore(context) }
    val scope = rememberCoroutineScope()
    val zone = remember { ZoneId.systemDefault() }
    val today = remember { LocalDate.now(zone) }
    var settings by remember { mutableStateOf(store.load()) }
    val cacheMatches = TvheadendCache.matches(settings)
    var guide by remember(settings) {
        mutableStateOf(TvheadendCache.guide.takeIf { cacheMatches })
    }
    var recordings by remember(settings) {
        mutableStateOf(TvheadendCache.recordings.takeIf { cacheMatches })
    }
    var tab by remember { mutableIntStateOf(0) }
    var selectedDate by remember { mutableStateOf(today) }
    var loading by remember { mutableStateOf(false) }
    var actionBusy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var messageIsError by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var selectedProgramme by remember { mutableStateOf<TvProgramme?>(null) }
    var cancelTarget by remember { mutableStateOf<TvheadendCancelTarget?>(null) }
    var removeTarget by remember { mutableStateOf<TvheadendRemoveTarget?>(null) }

    val client = remember(settings) {
        if (settings.configured) TvheadendClient(settings) else null
    }

    fun errorMessage(error: Throwable): String = when (error) {
        is TvheadendAuthException -> context.getString(R.string.tvh_auth_failed)
        is TvheadendException -> {
            val text = error.message.orEmpty()
            when {
                text == "No DVR profile" ->
                    context.getString(R.string.tvh_no_dvr_profile)
                text.startsWith("HTTP ") ->
                    context.getString(
                        R.string.tvh_server_error,
                        text.removePrefix("HTTP ").toIntOrNull() ?: 0
                    )
                else -> context.getString(R.string.tvh_network_error)
            }
        }
        else -> context.getString(R.string.tvh_network_error)
    }

    fun loadGuide(clearMessage: Boolean = true) {
        val current = client ?: return
        val currentSettings = settings
        val from = today.atStartOfDay(zone).toInstant().toEpochMilli()
        val to = today.plusDays(2).atStartOfDay(zone).toInstant().toEpochMilli()
        scope.launch {
            loading = true
            if (clearMessage) {
                message = null
                messageIsError = false
            }
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    current.guide(from, to, currentSettings.maxChannels)
                }
            }
            loading = false
            result.onSuccess {
                guide = it
                TvheadendCache.storeGuide(currentSettings, it)
            }.onFailure {
                message = errorMessage(it)
                messageIsError = true
            }
        }
    }

    fun loadRecordings(clearMessage: Boolean = true) {
        val current = client ?: return
        val currentSettings = settings
        scope.launch {
            loading = true
            if (clearMessage) {
                message = null
                messageIsError = false
            }
            val result = withContext(Dispatchers.IO) {
                runCatching { current.recordings() }
            }
            loading = false
            result.onSuccess {
                recordings = it
                TvheadendCache.storeRecordings(currentSettings, it)
            }.onFailure {
                message = errorMessage(it)
                messageIsError = true
            }
        }
    }

    fun refresh() {
        if (tab == 0) loadGuide() else loadRecordings()
    }

    fun record(programme: TvProgramme) {
        val current = client ?: return
        if (programme.eventId.isBlank() || programme.eventId == "0") {
            message = context.getString(R.string.tvh_missing_event)
            messageIsError = true
            return
        }
        scope.launch {
            actionBusy = true
            val result = withContext(Dispatchers.IO) {
                runCatching { current.record(programme.eventId) }
            }
            actionBusy = false
            result.onSuccess {
                selectedProgramme = null
                message = context.getString(R.string.tvh_recording_scheduled, programme.title)
                messageIsError = false
                delay(800)
                loadGuide(clearMessage = false)
                recordings = null
            }.onFailure {
                message = errorMessage(it)
                messageIsError = true
            }
        }
    }

    fun removeRecording(target: TvheadendRemoveTarget) {
        val current = client ?: return
        scope.launch {
            actionBusy = true
            val result = withContext(Dispatchers.IO) {
                runCatching { current.remove(target.uuid) }
            }
            actionBusy = false
            result.onSuccess {
                removeTarget = null
                message = context.getString(R.string.tvh_recording_deleted)
                messageIsError = false
                loadRecordings(clearMessage = false)
            }.onFailure {
                message = errorMessage(it)
                messageIsError = true
            }
        }
    }

    fun cancelRecording(target: TvheadendCancelTarget) {
        val current = client ?: return
        scope.launch {
            actionBusy = true
            val result = withContext(Dispatchers.IO) {
                runCatching { current.cancel(target.uuid) }
            }
            actionBusy = false
            result.onSuccess {
                cancelTarget = null
                selectedProgramme = null
                message = context.getString(R.string.tvh_recording_cancelled)
                messageIsError = false
                if (tab == 0) loadGuide(clearMessage = false)
                else loadRecordings(clearMessage = false)
                recordings = null
            }.onFailure {
                message = errorMessage(it)
                messageIsError = true
            }
        }
    }

    LaunchedEffect(settings, tab) {
        if (!settings.configured)
            return@LaunchedEffect
        if (tab == 0) {
            if (guide == null)
                loadGuide()
        } else if (recordings == null) {
            loadRecordings()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(start = 12.dp, end = 12.dp, top = 12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.page_tvheadend),
                style = MaterialTheme.typography.headlineMedium,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier.weight(1f)
            )
            IconButton(onClick = { refresh() }, enabled = !loading) {
                Icon(
                    imageVector = Icons.Default.Refresh,
                    contentDescription = stringResource(R.string.sync_now),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            IconButton(onClick = { showSettings = true }) {
                Icon(
                    imageVector = Icons.Default.Settings,
                    contentDescription = stringResource(R.string.tvh_settings),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
        }

        TabRow(
            selectedTabIndex = tab,
            containerColor = MaterialTheme.colorScheme.background,
            contentColor = MaterialTheme.colorScheme.primary
        ) {
            Tab(
                selected = tab == 0,
                onClick = { tab = 0 },
                text = { Text(stringResource(R.string.tvh_guide)) }
            )
            Tab(
                selected = tab == 1,
                onClick = { tab = 1 },
                text = {
                    Text(
                        text = stringResource(R.string.tvh_recordings),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            )
        }

        message?.let {
            Text(
                text = it,
                color = if (messageIsError)
                    MaterialTheme.colorScheme.error
                else
                    MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp,
                modifier = Modifier.padding(top = 4.dp)
            )
        }
        if (loading || actionBusy)
            LinearProgressIndicator(modifier = Modifier.fillMaxWidth())

        when {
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
                        text = stringResource(R.string.tvh_not_configured),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Text(
                        text = stringResource(R.string.tvh_hint),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp
                    )
                    Button(onClick = { showSettings = true }) {
                        Text(stringResource(R.string.tvh_configure))
                    }
                }
            }
            tab == 0 -> {
                val data = guide
                if (data == null) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .weight(1f),
                        contentAlignment = Alignment.Center
                    ) { CircularProgressIndicator() }
                } else {
                    val dayStart = selectedDate.atStartOfDay(zone).toInstant().toEpochMilli()
                    val dayEnd = dayStart + TimeUnit.DAYS.toMillis(1)
                    val dayProgrammes = data.programmes.filter {
                        it.start < dayEnd && it.stop > dayStart
                    }
                    TvDaySelector(
                        date = selectedDate,
                        firstDate = today,
                        lastDate = today.plusDays(1),
                        today = today,
                        onPrevious = { selectedDate = selectedDate.minusDays(1) },
                        onNext = { selectedDate = selectedDate.plusDays(1) },
                        onToday = { selectedDate = today }
                    )
                    if (dayProgrammes.isEmpty()) {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .weight(1f),
                            contentAlignment = Alignment.Center
                        ) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(
                                    text = stringResource(R.string.tvh_no_programmes),
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                                TextButton(onClick = { refresh() }) {
                                    Text(stringResource(R.string.retry))
                                }
                            }
                        }
                    } else {
                        TvGrid(
                            channels = data.channels,
                            programmes = dayProgrammes,
                            dayStart = dayStart,
                            zone = zone,
                            onProgrammeClick = { selectedProgramme = it },
                            modifier = Modifier.weight(1f)
                        )
                    }
                }
            }
            else -> TvheadendRecordingsList(
                recordings = recordings,
                guide = guide,
                loading = loading,
                onCancel = { recording ->
                    cancelTarget = TvheadendCancelTarget(recording.uuid, recording.title)
                },
                onRemove = { recording ->
                    removeTarget = TvheadendRemoveTarget(recording.uuid, recording.title)
                },
                modifier = Modifier.weight(1f)
            )
        }
    }

    selectedProgramme?.let { programme ->
        val channelName = guide?.channels?.firstOrNull { it.id == programme.channelId }?.name
            ?: programme.channelId
        TvheadendProgrammeDialog(
            programme = programme,
            channelName = channelName,
            zone = zone,
            busy = actionBusy,
            onRecord = { record(programme) },
            onCancel = {
                if (programme.dvrUuid.isNotBlank())
                    cancelTarget = TvheadendCancelTarget(programme.dvrUuid, programme.title)
            },
            onDismiss = { selectedProgramme = null }
        )
    }

    cancelTarget?.let { target ->
        AlertDialog(
            onDismissRequest = { cancelTarget = null },
            title = { Text(stringResource(R.string.tvh_cancel_title)) },
            text = { Text(stringResource(R.string.tvh_cancel_text, target.title)) },
            confirmButton = {
                TextButton(
                    onClick = { cancelRecording(target) },
                    enabled = !actionBusy
                ) {
                    Text(stringResource(R.string.tvh_cancel_recording))
                }
            },
            dismissButton = {
                TextButton(onClick = { cancelTarget = null }) {
                    Text(stringResource(R.string.cancel))
                }
            }
        )
    }

    removeTarget?.let { target ->
        AlertDialog(
            onDismissRequest = { removeTarget = null },
            title = { Text(stringResource(R.string.tvh_delete_title)) },
            text = { Text(stringResource(R.string.tvh_delete_text, target.title)) },
            confirmButton = {
                TextButton(
                    onClick = { removeRecording(target) },
                    enabled = !actionBusy
                ) {
                    Text(stringResource(R.string.delete))
                }
            },
            dismissButton = {
                TextButton(onClick = { removeTarget = null }) {
                    Text(stringResource(R.string.cancel))
                }
            }
        )
    }

    if (showSettings) {
        TvheadendSettingsDialog(
            initial = settings,
            onDismiss = { showSettings = false },
            onSave = { updated ->
                store.save(updated)
                settings = updated
                guide = null
                recordings = null
                selectedProgramme = null
                showSettings = false
                message = null
                messageIsError = false
            }
        )
    }
}

@Composable
private fun TvheadendProgrammeDialog(
    programme: TvProgramme,
    channelName: String,
    zone: ZoneId,
    busy: Boolean,
    onRecord: () -> Unit,
    onCancel: () -> Unit,
    onDismiss: () -> Unit
) {
    val scheduled = programme.dvrState.startsWith("scheduled") ||
        programme.dvrState.startsWith("recording")
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(programme.title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = buildString {
                        append(channelName)
                        append(" · ")
                        append(formatTvheadendTime(programme.start, zone))
                        append(" – ")
                        append(formatTvheadendTime(programme.stop, zone))
                    },
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                if (programme.subtitle.isNotBlank()) {
                    Text(
                        text = programme.subtitle,
                        color = MaterialTheme.colorScheme.onBackground,
                        fontWeight = FontWeight.Medium
                    )
                }
                if (programme.description.isNotBlank()) {
                    Text(
                        text = programme.description,
                        color = MaterialTheme.colorScheme.onBackground,
                        fontSize = 13.sp
                    )
                }
                if (programme.eventId.isBlank()) {
                    Text(
                        text = stringResource(R.string.tvh_missing_event),
                        color = MaterialTheme.colorScheme.error,
                        fontSize = 10.sp
                    )
                }
            }
        },
        confirmButton = {
            Row {
                if (scheduled || programme.dvrUuid.isNotBlank()) {
                    TextButton(
                        onClick = onCancel,
                        enabled = !busy
                    ) {
                        Text(stringResource(R.string.tvh_cancel_recording))
                    }
                } else if (programme.eventId.isNotBlank()) {
                    Button(
                        onClick = onRecord,
                        enabled = !busy
                    ) {
                        Text(stringResource(R.string.tvh_record))
                    }
                }
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.close))
            }
        }
    )
}

@Composable
private fun TvheadendRecordingsList(
    recordings: TvheadendRecordings?,
    guide: TvheadendGuide?,
    loading: Boolean,
    onCancel: (TvheadendRecording) -> Unit,
    onRemove: (TvheadendRecording) -> Unit,
    modifier: Modifier = Modifier
) {
    val data = recordings
    if (data == null) {
        Box(
            modifier = modifier.fillMaxSize(),
            contentAlignment = Alignment.Center
        ) {
            if (loading)
                CircularProgressIndicator()
            else
                Text(
                    text = stringResource(R.string.tvh_no_recordings),
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
        }
        return
    }
    val active = data.upcoming.filter { it.status.startsWith("recording") }
    val scheduled = data.upcoming.filterNot { it.status.startsWith("recording") }
    if (active.isEmpty() && scheduled.isEmpty() && data.finished.isEmpty()) {
        Box(
            modifier = modifier.fillMaxSize(),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = stringResource(R.string.tvh_no_recordings),
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        return
    }
    LazyColumn(
        modifier = modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        if (active.isNotEmpty()) {
            item {
                TvheadendSectionTitle(stringResource(R.string.tvh_recording_in_progress))
            }
            items(active, key = { "a-${it.uuid}" }) { recording ->
                TvheadendRecordingRow(
                    recording = recording,
                    channel = recordingChannelName(recording, guide),
                    onCancel = { onCancel(recording) }
                )
            }
        }
        if (scheduled.isNotEmpty()) {
            item {
                TvheadendSectionTitle(stringResource(R.string.tvh_upcoming))
            }
            items(scheduled, key = { "u-${it.uuid}" }) { recording ->
                TvheadendRecordingRow(
                    recording = recording,
                    channel = recordingChannelName(recording, guide),
                    onCancel = { onCancel(recording) }
                )
            }
        }
        if (data.finished.isNotEmpty()) {
            item {
                TvheadendSectionTitle(stringResource(R.string.tvh_finished))
            }
            items(data.finished, key = { "f-${it.uuid}" }) { recording ->
                TvheadendRecordingRow(
                    recording = recording,
                    channel = recordingChannelName(recording, guide),
                    onCancel = null,
                    onRemove = { onRemove(recording) }
                )
            }
        }
    }
}

@Composable
private fun TvheadendSectionTitle(text: String) {
    Text(
        text = text,
        color = MaterialTheme.colorScheme.primary,
        fontSize = 12.sp,
        fontWeight = FontWeight.Medium,
        modifier = Modifier.padding(top = 8.dp, bottom = 2.dp)
    )
}

@Composable
private fun TvheadendRecordingRow(
    recording: TvheadendRecording,
    channel: String,
    onCancel: (() -> Unit)?,
    onRemove: (() -> Unit)? = null
) {
    Surface(
        color = MaterialTheme.colorScheme.surfaceVariant,
        shape = RoundedCornerShape(10.dp),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (recording.status.startsWith("recording")) {
                        Box(
                            modifier = Modifier
                                .padding(end = 5.dp)
                                .size(7.dp)
                                .clip(CircleShape)
                                .background(Color(0xFFE53935))
                        )
                    }
                    Text(
                        text = recording.title,
                        color = MaterialTheme.colorScheme.onBackground,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                }
                Text(
                    text = buildString {
                        if (channel.isNotBlank()) {
                            append(channel)
                            append(" · ")
                        }
                        append(formatTvheadendDate(recording.start))
                        if (recording.status.isNotBlank()) {
                            append(" · ")
                            append(tvheadendStatusLabel(recording.status))
                        }
                    },
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 11.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }
            if (onCancel != null) {
                TextButton(onClick = onCancel) {
                    Text(stringResource(R.string.tvh_cancel_recording))
                }
            } else if (onRemove != null) {
                TextButton(onClick = onRemove) {
                    Text(stringResource(R.string.delete))
                }
            }
        }
    }
}

@Composable
private fun TvheadendSettingsDialog(
    initial: TvheadendSettings,
    onDismiss: () -> Unit,
    onSave: (TvheadendSettings) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var url by remember { mutableStateOf(initial.baseUrl) }
    var user by remember { mutableStateOf(initial.user) }
    var password by remember { mutableStateOf(initial.password) }
    var maxChannels by remember { mutableStateOf(initial.maxChannels.toString()) }
    var showPassword by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var testing by remember { mutableStateOf(false) }
    var testResult by remember { mutableStateOf<String?>(null) }
    var testOk by remember { mutableStateOf(false) }

    fun parsed(): TvheadendSettings? = parseTvheadendSettings(
        url = url,
        user = user,
        password = password,
        maxChannels = maxChannels
    )

    fun test() {
        val target = parsed()
        if (target == null) {
            error = context.getString(R.string.tvh_invalid_url)
            return
        }
        error = null
        testResult = null
        scope.launch {
            testing = true
            val result = runCatching { TvheadendClient(target).test() }
            testing = false
            testOk = result.isSuccess
            val failure = result.exceptionOrNull()
            testResult = when {
                result.isSuccess -> context.getString(R.string.connection_ok)
                failure is TvheadendAuthException ->
                    context.getString(R.string.tvh_auth_failed)
                failure is TvheadendException && failure.message?.startsWith("HTTP ") == true ->
                    context.getString(
                        R.string.tvh_server_error,
                        failure.message.orEmpty().removePrefix("HTTP ").toIntOrNull() ?: 0
                    )
                else -> context.getString(R.string.tvh_network_error)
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
                    text = stringResource(R.string.tvh_settings),
                    style = MaterialTheme.typography.titleLarge,
                    color = MaterialTheme.colorScheme.onBackground
                )
                Text(
                    text = stringResource(R.string.tvh_hint),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 11.sp,
                    modifier = Modifier.padding(top = 2.dp, bottom = 8.dp)
                )
                OutlinedTextField(
                    value = url,
                    onValueChange = { url = it },
                    label = { Text(stringResource(R.string.tvh_url)) },
                    placeholder = { Text("https://tv.example.com") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                    modifier = Modifier.fillMaxWidth()
                )
                Text(
                    text = stringResource(R.string.tvh_url_hint),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 10.sp
                )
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
                OutlinedTextField(
                    value = maxChannels,
                    onValueChange = { maxChannels = it.filter(Char::isDigit) },
                    label = { Text(stringResource(R.string.tvh_max_channels)) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 8.dp)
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
                    Button(onClick = { test() }, enabled = !testing) {
                        Text(stringResource(R.string.test_connection))
                    }
                    if (testing) {
                        CircularProgressIndicator(
                            modifier = Modifier
                                .padding(start = 10.dp)
                                .size(18.dp),
                            strokeWidth = 2.dp
                        )
                    }
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = onDismiss) {
                        Text(stringResource(R.string.cancel))
                    }
                    TextButton(onClick = {
                        val target = parsed()
                        if (target == null) {
                            error = context.getString(R.string.tvh_invalid_url)
                        } else {
                            error = null
                            onSave(target)
                        }
                    }) {
                        Text(stringResource(R.string.save))
                    }
                }
            }
        }
    }
}

private fun recordingChannelName(
    recording: TvheadendRecording,
    guide: TvheadendGuide?
): String {
    val value = recording.channel
    if (value.isBlank())
        return ""
    return guide?.channels?.firstOrNull { it.id == value }?.name ?: value
}

@Composable
private fun tvheadendStatusLabel(status: String): String = when {
    status.startsWith("recording") -> stringResource(R.string.tvh_status_recording)
    status.startsWith("scheduled") -> stringResource(R.string.tvh_status_scheduled)
    status.startsWith("completed") -> stringResource(R.string.tvh_status_completed)
    else -> status
}

private fun formatTvheadendTime(epochMillis: Long, zone: ZoneId): String =
    Instant.ofEpochMilli(epochMillis)
        .atZone(zone)
        .format(DateTimeFormatter.ofPattern("HH:mm"))

private fun formatTvheadendDate(epochMillis: Long): String =
    Instant.ofEpochMilli(epochMillis)
        .atZone(ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("dd/MM HH:mm", Locale.getDefault()))
