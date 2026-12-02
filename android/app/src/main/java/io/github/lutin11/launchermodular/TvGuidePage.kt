package io.github.lutin11.launchermodular

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowLeft
import androidx.compose.material.icons.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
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
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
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
import kotlin.math.ceil
import kotlin.math.floor
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val TvMinuteWidth: Dp = 2.2.dp
private val TvRowHeight: Dp = 62.dp
private val TvChannelWidth: Dp = 104.dp
private val TvHeaderHeight: Dp = 30.dp
private const val TvMinutesPerDay = 24 * 60

@Composable
fun TvGuidePage() {
    val context = LocalContext.current
    val store = remember { TvGuideStore(context) }
    val repository = remember { TvGuideRepository(context) }
    val scope = rememberCoroutineScope()
    val zone = remember { ZoneId.systemDefault() }
    val today = remember { LocalDate.now(zone) }
    val firstDate = remember(today) { today.minusDays(1) }
    val lastDate = remember(today) { today.plusDays(3) }

    var settings by remember { mutableStateOf(store.loadSettings()) }
    var channels by remember {
        val stored = store.loadChannels()
        mutableStateOf(
            if (store.channelsSourceUrl() == settings.sourceUrl) stored else emptyList()
        )
    }
    var programmes by remember { mutableStateOf(store.loadProgrammes()) }
    var lastFetched by remember { mutableStateOf(store.lastFetchedAt()) }
    var loading by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var messageIsError by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var selectedDate by remember { mutableStateOf(today) }
    var detail by remember { mutableStateOf<TvProgramme?>(null) }

    val countryCode = remember { TvSources.detectedCountry(context) }
    val defaultUrl = remember(countryCode) { TvSources.defaultFor(countryCode) }
    val countryName = remember(countryCode) {
        TvSources.countryName(context, countryCode)
    }

    val selectedChannels = remember(channels, settings.selectedChannelIds) {
        val found = channels.filter { it.id in settings.selectedChannelIds }
        if (found.isNotEmpty())
            found
        else
            settings.selectedChannelIds.map { TvChannel(it, it) }
    }

    fun reloadProgrammes(forceDownload: Boolean) {
        val current = settings
        if (current.sourceUrl.isBlank() || current.selectedChannelIds.isEmpty()) {
            loading = false
            return
        }
        scope.launch {
            loading = true
            message = null
            messageIsError = false
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    repository.refresh(
                        url = current.sourceUrl,
                        selectedChannelIds = current.selectedChannelIds,
                        forceDownload = forceDownload
                    )
                }
            }
            loading = false
            result.onSuccess { loaded ->
                programmes = loaded
                channels = store.loadChannels()
                lastFetched = store.lastFetchedAt()
                message = context.getString(
                    R.string.tv_programmes_loaded,
                    loaded.size
                )
                messageIsError = false
            }.onFailure {
                message = context.getString(R.string.tv_load_error)
                messageIsError = true
            }
        }
    }

    fun refreshSource() {
        val current = settings
        if (current.sourceUrl.isBlank()) {
            showSettings = true
            return
        }
        scope.launch {
            loading = true
            message = null
            messageIsError = false
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    repository.downloadChannels(current.sourceUrl)
                    repository.refresh(
                        url = current.sourceUrl,
                        selectedChannelIds = current.selectedChannelIds,
                        forceDownload = false
                    )
                }
            }
            loading = false
            result.onSuccess { loaded ->
                channels = store.loadChannels()
                programmes = loaded
                lastFetched = store.lastFetchedAt()
                message = context.getString(R.string.tv_programmes_loaded, loaded.size)
                messageIsError = false
            }.onFailure {
                message = context.getString(R.string.tv_load_error)
                messageIsError = true
            }
        }
    }

    LaunchedEffect(Unit) {
        val current = settings
        if (current.sourceUrl.isBlank() || current.selectedChannelIds.isEmpty())
            return@LaunchedEffect
        val stale = programmes.isNotEmpty() &&
            programmes.none { it.channelId in current.selectedChannelIds }
        if (stale) {
            programmes = emptyList()
            lastFetched = 0L
            store.clearProgrammes()
        }
        if (programmes.isEmpty() && store.hasRawSource(current.sourceUrl)) {
            reloadProgrammes(forceDownload = false)
        }
    }

    val dayStart = remember(selectedDate, zone) {
        selectedDate.atStartOfDay(zone).toInstant().toEpochMilli()
    }
    val dayEnd = remember(dayStart) { dayStart + TimeUnit.DAYS.toMillis(1) }
    val dayProgrammes = remember(programmes, settings.selectedChannelIds, dayStart) {
        programmes.filter {
            it.channelId in settings.selectedChannelIds &&
                it.start < dayEnd &&
                it.stop > dayStart
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(start = 12.dp, end = 12.dp, top = 12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.page_tv_guide),
                style = MaterialTheme.typography.headlineMedium,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier.weight(1f)
            )
            IconButton(onClick = { refreshSource() }, enabled = !loading) {
                Icon(
                    imageVector = Icons.Default.Refresh,
                    contentDescription = stringResource(R.string.sync_now),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            IconButton(onClick = {
                val stored = store.loadChannels()
                channels = if (store.channelsSourceUrl() == settings.sourceUrl)
                    stored
                else
                    emptyList()
                showSettings = true
            }) {
                Icon(
                    imageVector = Icons.Default.Settings,
                    contentDescription = stringResource(R.string.tv_settings_title),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
        }

        if (lastFetched > 0L) {
            Text(
                text = stringResource(
                    R.string.tv_updated,
                    formatDateTime(lastFetched, zone)
                ),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 11.sp,
                modifier = Modifier.padding(bottom = 2.dp)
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
                modifier = Modifier.padding(bottom = 4.dp)
            )
        }
        if (loading)
            LinearProgressIndicator(modifier = Modifier.fillMaxWidth())

        when {
            settings.sourceUrl.isBlank() -> TvEmptyState(
                text = stringResource(R.string.tv_not_configured),
                action = stringResource(R.string.tv_configure),
                onAction = {
                    val stored = store.loadChannels()
                    channels = if (store.channelsSourceUrl() == settings.sourceUrl)
                        stored
                    else
                        emptyList()
                    showSettings = true
                },
                modifier = Modifier.weight(1f)
            )
            settings.selectedChannelIds.isEmpty() -> TvEmptyState(
                text = stringResource(R.string.tv_no_selection),
                action = stringResource(R.string.tv_select_channels),
                onAction = { showSettings = true },
                modifier = Modifier.weight(1f)
            )
            else -> {
                TvDaySelector(
                    date = selectedDate,
                    firstDate = firstDate,
                    lastDate = lastDate,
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
                                text = stringResource(R.string.tv_no_programmes),
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                            TextButton(onClick = { refreshSource() }) {
                                Text(stringResource(R.string.retry))
                            }
                        }
                    }
                } else {
                    TvGrid(
                        channels = selectedChannels,
                        programmes = dayProgrammes,
                        dayStart = dayStart,
                        zone = zone,
                        onProgrammeClick = { detail = it },
                        modifier = Modifier.weight(1f)
                    )
                }
            }
        }
    }

    if (showSettings) {
        TvGuideSettingsDialog(
            initialUrl = settings.sourceUrl.ifBlank { defaultUrl.orEmpty() },
            initialSelected = settings.selectedChannelIds,
            initialChannels = channels,
            countryCode = countryCode,
            countryName = countryName,
            defaultUrl = defaultUrl,
            repository = repository,
            onDismiss = {
                showSettings = false
                channels = store.loadChannels()
            },
            onSave = { url, selected, loadedChannels ->
                val updated = TvGuideSettings(url, selected)
                store.saveSettings(updated)
                settings = updated
                if (loadedChannels.isNotEmpty()) {
                    store.saveChannels(url, loadedChannels)
                    channels = loadedChannels
                }
                showSettings = false
                programmes = emptyList()
                store.clearProgrammes()
                if (selected.isEmpty()) {
                    message = context.getString(R.string.tv_no_selection)
                    messageIsError = true
                } else {
                    reloadProgrammes(forceDownload = false)
                }
            }
        )
    }

    detail?.let { programme ->
        val channelName = channels.firstOrNull { it.id == programme.channelId }?.name
            ?: programme.channelId
        TvProgrammeDialog(
            programme = programme,
            channelName = channelName,
            zone = zone,
            onDismiss = { detail = null }
        )
    }
}

@Composable
private fun TvEmptyState(
    text: String,
    action: String,
    onAction: () -> Unit,
    modifier: Modifier = Modifier
) {
    Box(
        modifier = modifier.fillMaxSize(),
        contentAlignment = Alignment.Center
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.padding(24.dp)
        ) {
            Text(
                text = text,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center
            )
            Button(onClick = onAction) {
                Text(action)
            }
        }
    }
}

@Composable
internal fun TvDaySelector(
    date: LocalDate,
    firstDate: LocalDate,
    lastDate: LocalDate,
    today: LocalDate,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onToday: () -> Unit
) {
    val locale = Locale.getDefault()
    val label = remember(date, locale) {
        date.format(DateTimeFormatter.ofPattern("EEEE d MMMM", locale))
            .replaceFirstChar { if (it.isLowerCase()) it.titlecase(locale) else it.toString() }
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        IconButton(
            onClick = onPrevious,
            enabled = date.isAfter(firstDate)
        ) {
            Icon(
                imageVector = Icons.Default.KeyboardArrowLeft,
                contentDescription = stringResource(R.string.previous),
                tint = MaterialTheme.colorScheme.onBackground
            )
        }
        Text(
            text = label,
            color = MaterialTheme.colorScheme.onBackground,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            textAlign = TextAlign.Center,
            modifier = Modifier.weight(1f)
        )
        if (date != today) {
            TextButton(onClick = onToday) {
                Text(stringResource(R.string.tv_today))
            }
        }
        IconButton(
            onClick = onNext,
            enabled = date.isBefore(lastDate)
        ) {
            Icon(
                imageVector = Icons.Default.KeyboardArrowRight,
                contentDescription = stringResource(R.string.next),
                tint = MaterialTheme.colorScheme.onBackground
            )
        }
    }
}

@Composable
internal fun TvGrid(
    channels: List<TvChannel>,
    programmes: List<TvProgramme>,
    dayStart: Long,
    zone: ZoneId,
    onProgrammeClick: (TvProgramme) -> Unit,
    modifier: Modifier = Modifier
) {
    val horizontal = rememberScrollState()
    val density = LocalDensity.current
    val minuteWidthPx = with(density) { TvMinuteWidth.toPx() }
    val totalWidth = TvMinuteWidth * TvMinutesPerDay.toFloat()
    val byChannel = remember(programmes) {
        programmes.groupBy { it.channelId }
    }
    // Width of one row's scrollable viewport (measured on the header, which
    // has the same width as every row: both sit after a TvChannelWidth
    // column). Needed to know which minutes are on screen.
    var viewportPx by remember { mutableIntStateOf(0) }
    // Minutes whose blocks are composed at all. Without this every row built
    // its whole day (dozens of blocks per channel with XMLTV sources), which
    // made the grid scroll in jumps; the rows now render only the visible
    // window plus a two-hour margin on each side. The window is quantised to
    // whole hours and held in a derivedStateOf, so horizontal scrolling does
    // not recompose the rows every frame — only when the window shifts.
    val visibleMinutes = remember(minuteWidthPx) {
        derivedStateOf {
            val scrollMinutes = if (minuteWidthPx > 0f)
                horizontal.value / minuteWidthPx
            else
                0f
            val across = if (minuteWidthPx > 0f)
                viewportPx / minuteWidthPx
            else
                0f
            val from = floor((scrollMinutes - 120f).coerceAtLeast(0f) / 60f) * 60f
            val to = ceil((scrollMinutes + across + 120f) / 60f) * 60f
            from to to
        }
    }
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(60_000)
            now = System.currentTimeMillis()
        }
    }
    val nowOffset = ((now - dayStart).coerceIn(0L, TimeUnit.DAYS.toMillis(1)) / 60000f)
    val currentDate = remember(dayStart, zone) {
        Instant.ofEpochMilli(dayStart).atZone(zone).toLocalDate()
    }
    val today = remember(zone) { LocalDate.now(zone) }

    LaunchedEffect(dayStart, programmes.size) {
        val target = if (currentDate == today) {
            ((nowOffset - 60f) * minuteWidthPx).toInt().coerceAtLeast(0)
        } else {
            0
        }
        horizontal.scrollTo(target)
    }

    Column(modifier = modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth()) {
            Spacer(Modifier.width(TvChannelWidth))
            Box(
                Modifier
                    .weight(1f)
                    .height(TvHeaderHeight)
                    .clip(RoundedCornerShape(4.dp))
                    .onSizeChanged { viewportPx = it.width }
                    .horizontalScroll(horizontal)
            ) {
                Box(Modifier.width(totalWidth).fillMaxHeight()) {
                    for (hour in 0 until 24) {
                        Text(
                            text = String.format(Locale.getDefault(), "%02d:00", hour),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            fontSize = 10.sp,
                            modifier = Modifier
                                .offset(x = TvMinuteWidth * (hour * 60))
                                .padding(start = 3.dp)
                        )
                    }
                    if (currentDate == today && nowOffset in 0f..1440f) {
                        Box(
                            modifier = Modifier
                                .offset(x = TvMinuteWidth * nowOffset)
                                .width(2.dp)
                                .fillMaxHeight()
                                .background(MaterialTheme.colorScheme.primary)
                        )
                    }
                }
            }
        }
        HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.5f))
        LazyColumn(Modifier.weight(1f).fillMaxWidth()) {
            items(channels, key = { it.id }) { channel ->
                val channelProgrammes = byChannel[channel.id].orEmpty()
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(TvRowHeight)
                ) {
                    Box(
                        modifier = Modifier
                            .width(TvChannelWidth)
                            .fillMaxHeight()
                            .padding(horizontal = 4.dp),
                        contentAlignment = Alignment.CenterStart
                    ) {
                        Text(
                            text = channel.name,
                            color = MaterialTheme.colorScheme.onBackground,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clip(RoundedCornerShape(2.dp))
                            .horizontalScroll(horizontal)
                    ) {
                        Box(Modifier.width(totalWidth).fillMaxHeight()) {
                            val (fromMinute, toMinute) = visibleMinutes.value
                            for (programme in channelProgrammes) {
                                val start = programme.start.coerceAtLeast(dayStart)
                                val stop = programme.stop.coerceAtMost(dayStart + TimeUnit.DAYS.toMillis(1))
                                if (stop <= start)
                                    continue
                                val startMinute = (start - dayStart) / 60000f
                                val duration = (stop - start) / 60000f
                                // Keep only the blocks overlapping the window
                                // (offsets stay absolute, the window just
                                // skips composing what cannot be seen).
                                if (startMinute >= toMinute ||
                                    startMinute + duration <= fromMinute
                                )
                                    continue
                                val isNow = now in programme.start until programme.stop
                                TvProgrammeBlock(
                                    programme = programme,
                                    width = TvMinuteWidth * duration,
                                    startMinute = startMinute,
                                    isNow = isNow,
                                    zone = zone,
                                    onClick = { onProgrammeClick(programme) }
                                )
                            }
                        }
                    }
                }
                HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.25f))
            }
        }
    }
}

@Composable
private fun TvProgrammeBlock(
    programme: TvProgramme,
    width: Dp,
    startMinute: Float,
    isNow: Boolean,
    zone: ZoneId,
    onClick: () -> Unit
) {
    val recording = programme.dvrState.startsWith("recording")
    val scheduled = programme.dvrState.startsWith("scheduled")
    val background = when {
        recording -> Color(0xFF7A3030)
        scheduled -> Color(0xFF604A20)
        isNow -> MaterialTheme.colorScheme.primary.copy(alpha = 0.22f)
        else -> MaterialTheme.colorScheme.surfaceVariant
    }
    Box(
        modifier = Modifier
            .offset(x = TvMinuteWidth * startMinute)
            .width(width)
            .fillMaxHeight()
            .padding(vertical = 3.dp, horizontal = 1.dp)
            .clip(RoundedCornerShape(4.dp))
            .background(background)
            .border(
                width = if (isNow) 1.dp else 0.dp,
                color = if (isNow) MaterialTheme.colorScheme.primary else Color.Transparent,
                shape = RoundedCornerShape(4.dp)
            )
            .clickable(onClick = onClick)
            .padding(horizontal = 4.dp, vertical = 3.dp)
    ) {
        Column {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (recording) {
                    Box(
                        modifier = Modifier
                            .padding(end = 4.dp)
                            .size(6.dp)
                            .clip(CircleShape)
                            .background(Color(0xFFE53935))
                    )
                }
                Text(
                    text = programme.title,
                    color = MaterialTheme.colorScheme.onBackground,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
            }
            Text(
                text = "${formatTime(programme.start, zone)} – ${formatTime(programme.stop, zone)}",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 9.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun TvProgrammeDialog(
    programme: TvProgramme,
    channelName: String,
    zone: ZoneId,
    onDismiss: () -> Unit
) {
    val details = buildString {
        append(channelName)
        append(" · ")
        append(formatTime(programme.start, zone))
        append(" – ")
        append(formatTime(programme.stop, zone))
        if (programme.category.isNotBlank()) {
            append(" · ")
            append(programme.category)
        }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(programme.title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = details,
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
private fun TvGuideSettingsDialog(
    initialUrl: String,
    initialSelected: Set<String>,
    initialChannels: List<TvChannel>,
    countryCode: String,
    countryName: String,
    defaultUrl: String?,
    repository: TvGuideRepository,
    onDismiss: () -> Unit,
    onSave: (String, Set<String>, List<TvChannel>) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val focusManager = LocalFocusManager.current
    var url by remember { mutableStateOf(initialUrl) }
    var channels by remember { mutableStateOf(initialChannels) }
    var channelsUrl by remember {
        mutableStateOf(if (initialChannels.isNotEmpty()) initialUrl else "")
    }
    var selected by remember { mutableStateOf(initialSelected) }
    var query by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var invalidUrl by remember { mutableStateOf(false) }

    val filtered = remember(channels, query) {
        if (query.isBlank()) channels
        else channels.filter { it.name.contains(query, ignoreCase = true) }
    }
    val selectedCount = selected.size

    fun loadChannels() {
        val value = url.trim()
        if (!value.startsWith("http://") && !value.startsWith("https://")) {
            invalidUrl = true
            message = null
            return
        }
        invalidUrl = false
        message = null
        focusManager.clearFocus()
        scope.launch {
            loading = true
            val result = withContext(Dispatchers.IO) {
                runCatching { repository.downloadChannels(value) }
            }
            loading = false
            result.onSuccess { loaded ->
                channels = loaded
                channelsUrl = value
                selected = selected.intersect(loaded.map { it.id }.toSet())
                message = context.getString(R.string.tv_channels_found, loaded.size)
            }.onFailure {
                channels = emptyList()
                channelsUrl = ""
                selected = emptySet()
                message = context.getString(R.string.tv_source_error)
            }
        }
    }

    fun save() {
        val value = url.trim()
        if (!value.startsWith("http://") && !value.startsWith("https://")) {
            invalidUrl = true
            return
        }
        if (channels.isNotEmpty() && channelsUrl != value) {
            message = context.getString(R.string.tv_load_before_save)
            return
        }
        onSave(value, selected, channels)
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
                    // The channel list alone can take 300 dp: without this
                    // the Save row falls off short screens once channels
                    // are loaded.
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp)
            ) {
                Text(
                    text = stringResource(R.string.tv_settings_title),
                    style = MaterialTheme.typography.titleLarge,
                    color = MaterialTheme.colorScheme.onBackground
                )
                Text(
                    text = stringResource(
                        R.string.tv_detected_country,
                        countryName
                    ),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(top = 2.dp)
                )
                if (defaultUrl == null) {
                    Text(
                        text = stringResource(R.string.tv_no_default_source),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp,
                        modifier = Modifier.padding(top = 2.dp)
                    )
                }
                OutlinedTextField(
                    value = url,
                    onValueChange = {
                        if (it != url && it != channelsUrl) {
                            channels = emptyList()
                            selected = emptySet()
                            channelsUrl = ""
                        }
                        url = it
                        invalidUrl = false
                        message = null
                    },
                    label = { Text(stringResource(R.string.tv_source)) },
                    placeholder = { Text("https://xmltvfr.fr/xmltv/xmltv_fr.zip") },
                    singleLine = true,
                    isError = invalidUrl,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 8.dp)
                )
                Text(
                    text = stringResource(R.string.tv_source_hint),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 11.sp,
                    modifier = Modifier.padding(top = 2.dp)
                )
                if (invalidUrl) {
                    Text(
                        text = stringResource(R.string.tv_source_invalid),
                        color = MaterialTheme.colorScheme.error,
                        fontSize = 11.sp
                    )
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.padding(top = 6.dp)
                ) {
                    Button(
                        onClick = { loadChannels() },
                        enabled = !loading && url.isNotBlank()
                    ) {
                        Text(stringResource(R.string.tv_load_channels))
                    }
                    if (defaultUrl != null && url != defaultUrl) {
                        TextButton(onClick = {
                            url = defaultUrl
                            channels = emptyList()
                            selected = emptySet()
                            channelsUrl = ""
                            invalidUrl = false
                            message = null
                        }) {
                            Text(stringResource(R.string.tv_use_default))
                        }
                    }
                    if (loading)
                        CircularProgressIndicator(
                            modifier = Modifier.size(20.dp),
                            strokeWidth = 2.dp
                        )
                }
                message?.let {
                    Text(
                        text = it,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp,
                        modifier = Modifier.padding(top = 2.dp)
                    )
                }
                if (channels.isNotEmpty()) {
                    HorizontalDivider(
                        color = MaterialTheme.colorScheme.outline.copy(alpha = 0.4f),
                        modifier = Modifier.padding(vertical = 8.dp)
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = stringResource(R.string.tv_channels_selected, selectedCount),
                            color = MaterialTheme.colorScheme.onBackground,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.weight(1f)
                        )
                        TextButton(onClick = {
                            selected = if (query.isBlank()) {
                                channels.map { it.id }.toSet()
                            } else {
                                selected + filtered.map { it.id }
                            }
                        }) {
                            Text(stringResource(R.string.tv_select_all))
                        }
                        TextButton(onClick = { selected = emptySet() }) {
                            Text(stringResource(R.string.tv_clear_selection))
                        }
                    }
                    OutlinedTextField(
                        value = query,
                        onValueChange = { query = it },
                        placeholder = { Text(stringResource(R.string.tv_channel_search)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(max = 300.dp)
                            .padding(top = 4.dp)
                    ) {
                        items(filtered, key = { it.id }) { channel ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        selected = if (channel.id in selected)
                                            selected - channel.id
                                        else
                                            selected + channel.id
                                    },
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Checkbox(
                                    checked = channel.id in selected,
                                    onCheckedChange = { checked ->
                                        selected = if (checked)
                                            selected + channel.id
                                        else
                                            selected - channel.id
                                    }
                                )
                                Column(Modifier.weight(1f)) {
                                    Text(
                                        text = channel.name,
                                        color = MaterialTheme.colorScheme.onBackground,
                                        fontSize = 13.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        text = channel.id,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        fontSize = 10.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }
                        }
                    }
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 12.dp),
                    horizontalArrangement = Arrangement.End
                ) {
                    TextButton(onClick = onDismiss) {
                        Text(stringResource(R.string.cancel))
                    }
                    TextButton(onClick = { save() }) {
                        Text(stringResource(R.string.save))
                    }
                }
            }
        }
    }
}

// DateTimeFormatter is immutable and thread-safe: the time formatter is
// created once, not per programme block and per recomposition. The date-time
// one stays per call: used once per page, and binding it to a constant locale
// would go stale if the user changes locale at runtime.
private val TvTimeFormatter: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")

private fun formatTime(epochMillis: Long, zone: ZoneId): String =
    Instant.ofEpochMilli(epochMillis)
        .atZone(zone)
        .format(TvTimeFormatter)

private fun formatDateTime(epochMillis: Long, zone: ZoneId): String =
    Instant.ofEpochMilli(epochMillis)
        .atZone(zone)
        .format(DateTimeFormatter.ofPattern("d MMM HH:mm", Locale.getDefault()))
