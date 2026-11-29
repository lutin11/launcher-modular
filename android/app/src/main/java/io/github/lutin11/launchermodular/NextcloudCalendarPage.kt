package io.github.lutin11.launchermodular

import android.content.Context
import android.net.Uri
import android.util.Xml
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
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.net.URI
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Credentials
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.xmlpull.v1.XmlPullParser

data class NcCalendar(val href: String, val name: String)

data class NcEvent(
    val summary: String,
    val description: String,
    val location: String,
    val start: Long,
    val end: Long,
    val allDay: Boolean,
    val calendarName: String
)

private class NextcloudCalendarClient(private val account: NextcloudAccount) {
    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .build()

    private val base = account.url.trim().trimEnd('/').substringBefore("/remote.php/")
    private val calendarHome =
        "$base/remote.php/dav/calendars/${encode(account.user)}/"

    fun listCalendars(): List<NcCalendar> {
        val (code, body) = request(
            "PROPFIND",
            calendarHome,
            PROPFIND_BODY,
            mapOf("Depth" to "1", "Content-Type" to "application/xml; charset=utf-8")
        )
        if (code != 207 && code != 200)
            throw IllegalStateException("HTTP $code")
        return parseCalendars(body)
    }

    fun queryEvents(calendars: List<NcCalendar>, start: Long, end: Long): List<NcEvent> {
        val result = mutableListOf<NcEvent>()
        calendars.forEach { calendar ->
            val url = resolveHref(calendar.href)
            val (code, body) = request(
                "REPORT",
                url,
                REPORT_BODY.format(utcStamp(start), utcStamp(end)),
                mapOf("Depth" to "1", "Content-Type" to "application/xml; charset=utf-8")
            )
            if (code != 207 && code != 200)
                throw IllegalStateException("HTTP $code")
            parseCalendarData(body, calendar.name, result)
        }
        return result.sortedBy { it.start }
    }

    private fun parseCalendars(xml: String): List<NcCalendar> {
        val result = mutableListOf<NcCalendar>()
        val parser = Xml.newPullParser()
        parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
        parser.setInput(java.io.StringReader(xml))
        var event = parser.eventType
        var inResponse = false
        var href = ""
        var displayName = ""
        var isCalendar = false
        while (event != XmlPullParser.END_DOCUMENT) {
            val name = parser.name?.substringAfter(':').orEmpty()
            when (event) {
                XmlPullParser.START_TAG -> when (name) {
                    "response" -> {
                        inResponse = true
                        href = ""
                        displayName = ""
                        isCalendar = false
                    }
                    "href" -> if (inResponse) href = parser.nextText()
                    "displayname" -> if (inResponse) displayName = parser.nextText()
                    "calendar" -> if (inResponse) isCalendar = true
                }
                XmlPullParser.END_TAG -> if (name == "response") {
                    if (inResponse && isCalendar && href.isNotBlank()) {
                        val decoded = Uri.decode(href)
                        result.add(
                            NcCalendar(
                                href = decoded,
                                name = displayName.ifBlank {
                                    decoded.trimEnd('/').substringAfterLast('/')
                                }
                            )
                        )
                    }
                    inResponse = false
                }
            }
            event = parser.next()
        }
        return result
    }

    private fun parseCalendarData(xml: String, calendarName: String, output: MutableList<NcEvent>) {
        val parser = Xml.newPullParser()
        parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
        parser.setInput(java.io.StringReader(xml))
        var event = parser.eventType
        var inData = false
        while (event != XmlPullParser.END_DOCUMENT) {
            val name = parser.name?.substringAfter(':').orEmpty()
            when (event) {
                XmlPullParser.START_TAG -> if (name == "calendar-data") {
                    inData = true
                    val data = parser.nextText()
                    output.addAll(parseIcs(data, calendarName))
                }
                XmlPullParser.END_TAG -> if (name == "calendar-data") inData = false
            }
            event = parser.next()
        }
    }

    private fun parseIcs(data: String, calendarName: String): List<NcEvent> {
        val result = mutableListOf<NcEvent>()
        var inEvent = false
        var summary = ""
        var description = ""
        var location = ""
        var startValue = ""
        var endValue = ""
        data.replace("\r\n ", "").replace("\r\n\t", "")
            .replace("\n ", "").replace("\n\t", "")
            .lines()
            .forEach { line ->
                when {
                    line == "BEGIN:VEVENT" -> {
                        inEvent = true
                        summary = ""
                        description = ""
                        location = ""
                        startValue = ""
                        endValue = ""
                    }
                    line == "END:VEVENT" -> {
                        if (inEvent && startValue.isNotBlank()) {
                            val start = parseIcsDate(startValue)
                            val allDay = !startValue.contains('T')
                            val end = if (endValue.isNotBlank())
                                parseIcsDate(endValue)
                            else if (allDay)
                                start + 24L * 60 * 60 * 1000
                            else
                                start + 60L * 60 * 1000
                            if (start > 0)
                                result.add(
                                    NcEvent(
                                        summary = unescape(summary),
                                        description = unescape(description),
                                        location = unescape(location),
                                        start = start,
                                        end = end,
                                        allDay = allDay,
                                        calendarName = calendarName
                                    )
                                )
                        }
                        inEvent = false
                    }
                    inEvent -> {
                        val key = line.substringBefore(':').substringBefore(';')
                        val value = line.substringAfter(':', "")
                        when (key) {
                            "SUMMARY" -> summary = value
                            "DESCRIPTION" -> description = value
                            "LOCATION" -> location = value
                            "DTSTART" -> startValue = value
                            "DTEND" -> endValue = value
                        }
                    }
                }
            }
        return result
    }

    private fun request(
        method: String,
        url: String,
        body: String,
        headers: Map<String, String>
    ): Pair<Int, String> {
        val builder = Request.Builder()
            .url(url)
            .header("Authorization", Credentials.basic(account.user, account.password))
            .header("User-Agent", "LauncherModular-Android")
        headers.forEach { (key, value) ->
            if (!key.equals("Content-Type", true)) builder.header(key, value)
        }
        val contentType = headers["Content-Type"]?.toMediaTypeOrNull()
        val request = builder.method(method, body.toRequestBody(contentType)).build()
        client.newCall(request).execute().use { response ->
            return response.code to response.body?.string().orEmpty()
        }
    }

    private fun resolveHref(href: String): String {
        if (href.startsWith("http://") || href.startsWith("https://"))
            return href
        return runCatching { URI("$base/").resolve(href).toString() }.getOrDefault(href)
    }

    private fun encode(value: String): String =
        URLEncoder.encode(value, "UTF-8").replace("+", "%20")

    private fun utcStamp(millis: Long): String =
        DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'")
            .withZone(ZoneOffset.UTC)
            .format(java.time.Instant.ofEpochMilli(millis))

    private fun parseIcsDate(value: String): Long {
        val formats = listOf(
            "yyyyMMdd'T'HHmmss'Z'" to ZoneOffset.UTC,
            "yyyyMMdd'T'HHmmss" to ZoneId.systemDefault(),
            "yyyyMMdd" to ZoneOffset.UTC
        )
        formats.forEach { (pattern, zone) ->
            val parsed = runCatching {
                LocalDateTime.parse(value, DateTimeFormatter.ofPattern(pattern))
                    .atZone(zone).toInstant().toEpochMilli()
            }.getOrNull()
            if (parsed != null) return parsed
            if (pattern == "yyyyMMdd") {
                val date = runCatching {
                    LocalDate.parse(value, DateTimeFormatter.ofPattern(pattern))
                        .atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
                }.getOrNull()
                if (date != null) return date
            }
        }
        return 0L
    }

    private fun unescape(value: String): String = value
        .replace("\\n", "\n")
        .replace("\\N", "\n")
        .replace("\\,", ",")
        .replace("\\;", ";")
        .replace("\\\\", "\\")

    private companion object {
        const val PROPFIND_BODY = """<?xml version="1.0" encoding="utf-8" ?>
<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop><d:displayname/><d:resourcetype/></d:prop>
</d:propfind>"""

        const val REPORT_BODY = """<?xml version="1.0" encoding="utf-8" ?>
<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop><d:getetag/><c:calendar-data/></d:prop>
  <c:filter>
    <c:comp-filter name="VCALENDAR">
      <c:comp-filter name="VEVENT">
        <c:time-range start="%s" end="%s"/>
      </c:comp-filter>
    </c:comp-filter>
  </c:filter>
</c:calendar-query>"""
    }
}

@Composable
fun NextcloudCalendarPage(pageId: String) {
    val context = LocalContext.current
    val accountStore = remember { NextcloudAccountStore(context) }
    val configStore = remember { PageConfigStore(context) }
    val scope = rememberCoroutineScope()
    var account by remember { mutableStateOf(accountStore.load()) }
    val config = remember(pageId) { configStore.load(pageId) }
    var selected by remember(pageId) {
        mutableStateOf(
            buildSet {
                val array = config.optJSONArray("calendars")
                if (array != null) {
                    for (index in 0 until array.length())
                        add(array.optString(index))
                }
            }
        )
    }
    var calendars by remember { mutableStateOf<List<NcCalendar>>(emptyList()) }
    var events by remember { mutableStateOf<List<NcEvent>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var showSettings by remember { mutableStateOf(false) }
    var selectedEvent by remember { mutableStateOf<NcEvent?>(null) }

    fun load() {
        if (!account.configured)
            return
        scope.launch {
            loading = true
            error = null
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    val client = NextcloudCalendarClient(account)
                    val available = client.listCalendars()
                    val chosen = if (selected.isEmpty())
                        available
                    else
                        available.filter { it.href in selected }
                    val zone = ZoneId.systemDefault()
                    val start = LocalDate.now(zone).atStartOfDay(zone)
                        .toInstant().toEpochMilli()
                    val end = LocalDate.now(zone).plusDays(90)
                        .atStartOfDay(zone).toInstant().toEpochMilli()
                    Triple(available, chosen, client.queryEvents(chosen, start, end))
                }
            }
            loading = false
            result.onSuccess { (available, _, remoteEvents) ->
                calendars = available
                events = remoteEvents
            }.onFailure {
                error = context.getString(R.string.nextcloud_calendar_error)
            }
        }
    }

    LaunchedEffect(account, selected) { load() }

    if (showSettings) {
        NextcloudCalendarSettingsDialog(
            account = account,
            calendars = calendars,
            selected = selected,
            onSave = { chosen ->
                selected = chosen
                configStore.save(
                    pageId,
                    org.json.JSONObject().put("calendars", JSONArray(chosen.toList()))
                )
                showSettings = false
            },
            onDismiss = { showSettings = false }
        )
    }

    selectedEvent?.let { event ->
        AlertDialog(
            onDismissRequest = { selectedEvent = null },
            title = { Text(event.summary.ifBlank { stringResource(R.string.untitled) }) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(formatNcTime(context, event), color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (event.location.isNotBlank())
                        Text(event.location)
                    if (event.description.isNotBlank())
                        Text(event.description)
                }
            },
            confirmButton = {
                TextButton(onClick = { selectedEvent = null }) {
                    Text(stringResource(R.string.close))
                }
            }
        )
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.page_nextcloud_calendar),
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

        when {
            !account.configured -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(R.string.nextcloud_calendar_configure),
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            loading -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) { CircularProgressIndicator() }
            error != null -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(error!!, color = MaterialTheme.colorScheme.error)
                    TextButton(onClick = { load() }) {
                        Text(stringResource(R.string.retry))
                    }
                }
            }
            events.isEmpty() -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(R.string.no_upcoming_events),
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            else -> LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentPadding = PaddingValues(vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                items(events, key = { "${it.start}:${it.summary}:${it.calendarName}" }) { event ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { selectedEvent = event }
                            .padding(vertical = 8.dp),
                        verticalAlignment = Alignment.Top,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Text(
                            text = formatNcDate(context, event),
                            color = MaterialTheme.colorScheme.primary,
                            fontSize = 12.sp,
                            modifier = Modifier.padding(top = 2.dp)
                        )
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = event.summary.ifBlank { stringResource(R.string.untitled) },
                                color = MaterialTheme.colorScheme.onBackground,
                                fontSize = 15.sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = if (event.allDay)
                                    stringResource(R.string.all_day)
                                else
                                    formatNcTime(context, event),
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                fontSize = 12.sp
                            )
                            Text(
                                text = event.calendarName,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                fontSize = 11.sp
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun NextcloudCalendarSettingsDialog(
    account: NextcloudAccount,
    calendars: List<NcCalendar>,
    selected: Set<String>,
    onSave: (Set<String>) -> Unit,
    onDismiss: () -> Unit
) {
    var chosen by remember(selected) { mutableStateOf(selected) }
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
                if (!account.configured) {
                    Text(
                        text = stringResource(R.string.nextcloud_calendar_configure),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                } else {
                    Text(
                        text = "${account.user} — ${account.url}",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp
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
                                        chosen = if (calendar.href in chosen)
                                            chosen - calendar.href
                                        else
                                            chosen + calendar.href
                                    },
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Checkbox(
                                    checked = calendar.href in chosen,
                                    onCheckedChange = null
                                )
                                Text(
                                    text = calendar.name,
                                    color = MaterialTheme.colorScheme.onBackground,
                                    fontSize = 14.sp
                                )
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onSave(chosen) }) {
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

private fun formatNcDate(context: Context, event: NcEvent): String {
    val zone = if (event.allDay) ZoneOffset.UTC else ZoneId.systemDefault()
    val format = SimpleDateFormat("EEE d MMM", Locale.getDefault())
    format.timeZone = TimeZone.getTimeZone(zone)
    return format.format(Date(event.start))
}

private fun formatNcTime(context: Context, event: NcEvent): String {
    if (event.allDay)
        return context.getString(R.string.all_day)
    val format = android.text.format.DateFormat.getTimeFormat(context)
    return format.format(Date(event.start)) + " – " + format.format(Date(event.end))
}
