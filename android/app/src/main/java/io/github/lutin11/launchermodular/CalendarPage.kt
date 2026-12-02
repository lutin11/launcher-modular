package io.github.lutin11.launchermodular

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.provider.CalendarContract
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import java.text.SimpleDateFormat
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class CalendarSettings(
    val limitDays: Int = 31,
    val allCalendars: Boolean = true,
    val selectedIds: Set<Long> = emptySet()
)

class CalendarSettingsStore(context: Context) {
    private val preferences =
        context.getSharedPreferences("launcher_calendar", Context.MODE_PRIVATE)

    fun load(): CalendarSettings = CalendarSettings(
        limitDays = preferences.getInt("limit_days", 31).coerceIn(1, 366),
        allCalendars = preferences.getBoolean("all_calendars", true),
        selectedIds = preferences.getStringSet("selected_ids", emptySet())
            .orEmpty()
            .mapNotNull { it.toLongOrNull() }
            .toSet()
    )

    fun save(settings: CalendarSettings) {
        preferences.edit()
            .putInt("limit_days", settings.limitDays)
            .putBoolean("all_calendars", settings.allCalendars)
            .putStringSet("selected_ids", settings.selectedIds.map { it.toString() }.toSet())
            .apply()
    }
}

private data class DeviceCalendar(
    val id: Long,
    val name: String,
    val account: String
)

private data class DeviceEvent(
    val eventId: Long,
    val calendarId: Long,
    val title: String,
    val description: String,
    val location: String,
    val begin: Long,
    val end: Long,
    val allDay: Boolean
)

private data class DeviceCalendarData(
    val calendars: List<DeviceCalendar>,
    val events: List<DeviceEvent>
)

@Composable
fun CalendarPage(onRequestPermissions: (Array<String>) -> Unit) {
    val context = LocalContext.current
    val store = remember { CalendarSettingsStore(context) }
    val scope = rememberCoroutineScope()
    var settings by remember { mutableStateOf(store.load()) }
    var granted by remember { mutableStateOf(context.hasPermission(Manifest.permission.READ_CALENDAR)) }
    val cacheKey = "device_calendar:" + settings
    val cachedData = remember(cacheKey) { cached<DeviceCalendarData>(cacheKey) }
    var calendars by remember(cacheKey) {
        mutableStateOf(cachedData?.calendars ?: emptyList())
    }
    var events by remember(cacheKey) {
        mutableStateOf(cachedData?.events ?: emptyList())
    }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var showSettings by remember { mutableStateOf(false) }

    fun load() {
        if (!granted)
            return
        scope.launch {
            loading = true
            error = null
            val result = withContext(Dispatchers.IO) {
                runCatching { queryCalendar(context, settings) }
            }
            loading = false
            result.onSuccess { data ->
                calendars = data.first
                events = data.second
                PageCache.put(cacheKey, DeviceCalendarData(data.first, data.second))
            }.onFailure {
                error = context.getString(R.string.calendar_query_error)
            }
        }
    }

    LaunchedEffect(granted, settings) {
        if (granted && PageCache.get(cacheKey) == null)
            load()
    }

    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, cacheKey) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                val nowGranted = context.hasPermission(Manifest.permission.READ_CALENDAR)
                if (nowGranted != granted) {
                    if (!nowGranted)
                        PageCache.remove(cacheKey)
                    granted = nowGranted
                }
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    fun openEvent(event: DeviceEvent) {
        val uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, event.eventId)
        val intent = Intent(Intent.ACTION_VIEW, uri)
        try {
            context.startActivity(intent)
        } catch (error: ActivityNotFoundException) {
            try {
                context.startActivity(
                    Intent(Intent.ACTION_MAIN)
                        .addCategory(Intent.CATEGORY_APP_CALENDAR)
                )
            } catch (fallback: ActivityNotFoundException) {
                // No calendar application.
            }
        }
    }

    if (showSettings) {
        CalendarSettingsDialog(
            settings = settings,
            calendars = calendars,
            onSave = { updated ->
                store.save(updated)
                settings = updated
                showSettings = false
            },
            onDismiss = { showSettings = false }
        )
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.agenda),
                style = MaterialTheme.typography.headlineMedium,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier.weight(1f)
            )
            IconButton(onClick = { load() }) {
                Icon(
                    imageVector = Icons.Default.Refresh,
                    contentDescription = stringResource(R.string.sync_now),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            IconButton(onClick = { showSettings = true }) {
                Icon(
                    imageVector = Icons.Default.Settings,
                    contentDescription = stringResource(R.string.calendar_settings),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
        }

        if (error != null && events.isNotEmpty()) {
            Text(
                text = error!!,
                color = MaterialTheme.colorScheme.error,
                fontSize = 12.sp,
                modifier = Modifier.padding(top = 4.dp)
            )
        }

        RefreshableBox(
            refreshing = loading && events.isNotEmpty(),
            onRefresh = { load() },
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
        ) {
            when {
                !granted -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Text(
                            text = stringResource(R.string.calendar_page_permission),
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        Button(onClick = {
                            onRequestPermissions(arrayOf(Manifest.permission.READ_CALENDAR))
                        }) {
                            Text(stringResource(R.string.grant))
                        }
                    }
                }
                loading && events.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    CircularProgressIndicator()
                }
                error != null && events.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            text = error!!,
                            color = MaterialTheme.colorScheme.error,
                            fontSize = 13.sp
                        )
                        TextButton(onClick = { load() }) {
                            Text(stringResource(R.string.retry))
                        }
                    }
                }
                events.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = if (calendars.isEmpty())
                            stringResource(R.string.no_calendars_found)
                        else
                            stringResource(R.string.no_upcoming_events),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
                else -> LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    items(events) { event ->
                        EventRow(
                            event = event,
                            onClick = { openEvent(event) }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun EventRow(event: DeviceEvent, onClick: () -> Unit) {
    val context = LocalContext.current
    val date = formatEventDate(context, event)
    val time = if (event.allDay)
        stringResource(R.string.all_day)
    else
        formatEventTime(context, event)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(horizontal = 4.dp, vertical = 8.dp),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text(
            text = date,
            color = MaterialTheme.colorScheme.primary,
            fontSize = 12.sp,
            maxLines = 2,
            modifier = Modifier.size(width = 72.dp, height = 48.dp)
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = event.title.ifBlank { stringResource(R.string.untitled) },
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 15.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = time,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 12.sp
            )
            if (event.location.isNotBlank()) {
                Text(
                    text = event.location,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
private fun CalendarSettingsDialog(
    settings: CalendarSettings,
    calendars: List<DeviceCalendar>,
    onSave: (CalendarSettings) -> Unit,
    onDismiss: () -> Unit
) {
    var days by remember(settings.limitDays) { mutableStateOf(settings.limitDays.toString()) }
    var allCalendars by remember(settings.allCalendars) { mutableStateOf(settings.allCalendars) }
    var selected by remember(settings.selectedIds) { mutableStateOf(settings.selectedIds) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.calendar_settings)) },
        text = {
            Column(
                modifier = Modifier
                    .heightIn(max = 420.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedTextField(
                    value = days,
                    onValueChange = { value -> if (value.all { it.isDigit() }) days = value },
                    label = { Text(stringResource(R.string.calendar_limit_days)) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth()
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = stringResource(R.string.all_calendars),
                        color = MaterialTheme.colorScheme.onBackground,
                        modifier = Modifier.weight(1f)
                    )
                    Switch(
                        checked = allCalendars,
                        onCheckedChange = { checked ->
                            allCalendars = checked
                            if (!checked)
                                selected = calendars.map { it.id }.toSet()
                        }
                    )
                }
                if (!allCalendars) {
                    Text(
                        text = stringResource(R.string.calendars),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp
                    )
                    if (calendars.isEmpty()) {
                        Text(
                            text = stringResource(R.string.no_calendars_found),
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    } else {
                        calendars.forEach { calendar ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        selected = if (calendar.id in selected)
                                            selected - calendar.id
                                        else
                                            selected + calendar.id
                                    },
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Checkbox(
                                    checked = calendar.id in selected,
                                    onCheckedChange = null
                                )
                                Column {
                                    Text(
                                        text = calendar.name,
                                        color = MaterialTheme.colorScheme.onBackground,
                                        fontSize = 14.sp
                                    )
                                    Text(
                                        text = calendar.account,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        fontSize = 11.sp
                                    )
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val limit = days.toIntOrNull()?.coerceIn(1, 366) ?: settings.limitDays
                onSave(
                    CalendarSettings(
                        limitDays = limit,
                        allCalendars = allCalendars,
                        selectedIds = selected
                    )
                )
            }) {
                Text(stringResource(R.string.save))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        }
    )
}

private fun queryCalendar(
    context: Context,
    settings: CalendarSettings
): Pair<List<DeviceCalendar>, List<DeviceEvent>> {
    val calendars = mutableListOf<DeviceCalendar>()
    context.contentResolver.query(
        CalendarContract.Calendars.CONTENT_URI,
        arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME
        ),
        "${CalendarContract.Calendars.VISIBLE} = 1",
        null,
        "${CalendarContract.Calendars.CALENDAR_DISPLAY_NAME} ASC"
    )?.use { cursor ->
        while (cursor.moveToNext()) {
            calendars.add(
                DeviceCalendar(
                    id = cursor.getLong(0),
                    name = cursor.getString(1).orEmpty(),
                    account = cursor.getString(2).orEmpty()
                )
            )
        }
    }

    val zone = ZoneId.systemDefault()
    val start = LocalDate.now(zone).atStartOfDay(zone).toInstant().toEpochMilli()
    val end = LocalDate.now(zone).plusDays(settings.limitDays.toLong())
        .atStartOfDay(zone).toInstant().toEpochMilli()
    val uri = CalendarContract.Instances.CONTENT_URI.buildUpon()
        .appendPath(start.toString())
        .appendPath(end.toString())
        .build()
    val selection: String?
    val arguments: Array<String>?
    when {
        settings.allCalendars -> {
            selection = null
            arguments = null
        }
        settings.selectedIds.isEmpty() -> {
            selection = "${CalendarContract.Instances.CALENDAR_ID} = -1"
            arguments = null
        }
        else -> {
            selection = CalendarContract.Instances.CALENDAR_ID +
                " IN (" + settings.selectedIds.joinToString(",") { "?" } + ")"
            arguments = settings.selectedIds.map { it.toString() }.toTypedArray()
        }
    }

    val events = mutableListOf<DeviceEvent>()
    context.contentResolver.query(
        uri,
        arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.CALENDAR_ID,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.DESCRIPTION,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY
        ),
        selection,
        arguments,
        "${CalendarContract.Instances.BEGIN} ASC"
    )?.use { cursor ->
        while (cursor.moveToNext()) {
            events.add(
                DeviceEvent(
                    eventId = cursor.getLong(0),
                    calendarId = cursor.getLong(1),
                    title = cursor.getString(2).orEmpty(),
                    description = cursor.getString(3).orEmpty(),
                    location = cursor.getString(4).orEmpty(),
                    begin = cursor.getLong(5),
                    end = cursor.getLong(6),
                    allDay = cursor.getInt(7) != 0
                )
            )
        }
    }
    return calendars to events
}

private fun formatEventDate(context: Context, event: DeviceEvent): String {
    val zone = if (event.allDay) ZoneOffset.UTC else ZoneId.systemDefault()
    val date = Date(event.begin)
    val format = SimpleDateFormat("EEE d MMM", Locale.getDefault())
    format.timeZone = java.util.TimeZone.getTimeZone(zone.id)
    return format.format(date)
}

private fun formatEventTime(context: Context, event: DeviceEvent): String {
    val format = android.text.format.DateFormat.getTimeFormat(context)
    val start = format.format(Date(event.begin))
    val end = format.format(Date(event.end))
    return "$start – $end"
}
