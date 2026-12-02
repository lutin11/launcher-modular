package io.github.lutin11.launchermodular

import android.content.Context
import android.net.Uri
import android.util.Xml
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.KeyboardArrowLeft
import androidx.compose.material.icons.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.RadioButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File
import java.net.URI
import java.net.URLEncoder
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.TemporalAdjusters
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlin.math.max
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Credentials
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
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

private data class CalendarSlot(val day: LocalDate, val startMinutes: Int)

private enum class CalendarViewMode(val labelRes: Int) {
    DAY(R.string.calendar_view_day),
    WEEK(R.string.calendar_view_week),
    MONTH(R.string.calendar_view_month)
}

internal fun startOfWeek(date: LocalDate): LocalDate =
    date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

internal fun dayStart(day: LocalDate, zone: ZoneId): Long =
    day.atStartOfDay(zone).toInstant().toEpochMilli()

private fun eventOverlapsDay(event: NcEvent, day: LocalDate, zone: ZoneId): Boolean {
    val eventZone = if (event.allDay) ZoneOffset.UTC else zone
    val from = dayStart(day, eventZone)
    val to = dayStart(day.plusDays(1), eventZone)
    return event.end > from && event.start < to
}

internal fun eventsForDay(
    events: List<NcEvent>,
    day: LocalDate,
    zone: ZoneId
): List<NcEvent> = events
    .filter { eventOverlapsDay(it, day, zone) }
    .sortedWith(compareBy({ !it.allDay }, { it.start }))

private fun formatPeriodLabel(
    mode: CalendarViewMode,
    date: LocalDate,
    locale: Locale
): String = when (mode) {
    CalendarViewMode.DAY -> date.format(
        DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(locale)
    )
    CalendarViewMode.WEEK -> {
        val start = startOfWeek(date)
        val end = start.plusDays(6)
        val startText = start.format(DateTimeFormatter.ofPattern("d MMM", locale))
        val endText = end.format(DateTimeFormatter.ofPattern("d MMM yyyy", locale))
        "$startText – $endText"
    }
    CalendarViewMode.MONTH -> date.format(
        DateTimeFormatter.ofPattern("MMMM yyyy", locale)
    )
}

private class NextcloudCalendarClient(
    calendarHomeUrl: String,
    private val user: String,
    private val password: String
) {
    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .build()

    private val calendarHome = calendarHomeUrl.trim().trimEnd('/') + "/"

    fun listCalendars(): List<NcCalendar> {
        val (code, body) = request(
            "PROPFIND",
            calendarHome,
            PROPFIND_BODY,
            mapOf("Depth" to "1", "Content-Type" to "application/xml; charset=utf-8")
        )
        if (code != 207 && code != 200)
            throw IllegalStateException("HTTP $code")
        val calendars = parseCalendars(body)
        if (calendars.isNotEmpty())
            return calendars
        // A direct calendar address rather than a calendar home.
        val (directCode, directBody) = request(
            "PROPFIND",
            calendarHome,
            PROPFIND_BODY,
            mapOf("Depth" to "0", "Content-Type" to "application/xml; charset=utf-8")
        )
        if (directCode != 207 && directCode != 200)
            throw IllegalStateException("HTTP $directCode")
        return parseCalendars(directBody)
    }

    fun createEvent(
        calendar: NcCalendar,
        summary: String,
        description: String,
        location: String,
        start: Long,
        end: Long
    ): Boolean {
        if (summary.isBlank())
            return false
        val uid = UUID.randomUUID().toString()
        val base = resolveHref(calendar.href).trimEnd('/') + "/"
        val url = base + uid + ".ics"
        val body = buildString {
            append("BEGIN:VCALENDAR\r\n")
            append("VERSION:2.0\r\n")
            append("PRODID:-//Launcher Modular//Android//EN\r\n")
            append("BEGIN:VEVENT\r\n")
            append("UID:").append(uid).append("\r\n")
            append("DTSTAMP:").append(utcStamp(System.currentTimeMillis())).append("\r\n")
            append("DTSTART:").append(utcStamp(start)).append("\r\n")
            append("DTEND:").append(utcStamp(end)).append("\r\n")
            append("SUMMARY:").append(escapeIcs(summary)).append("\r\n")
            if (location.isNotBlank())
                append("LOCATION:").append(escapeIcs(location)).append("\r\n")
            if (description.isNotBlank())
                append("DESCRIPTION:").append(escapeIcs(description)).append("\r\n")
            append("END:VEVENT\r\n")
            append("END:VCALENDAR\r\n")
        }
        val (code, _) = request(
            "PUT",
            url,
            body,
            mapOf(
                "Content-Type" to "text/calendar; charset=utf-8",
                "If-None-Match" to "*"
            )
        )
        return code in 200..299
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
            .header("Authorization", Credentials.basic(user, password))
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
        return runCatching { URI(calendarHome).resolve(href).toString() }.getOrDefault(href)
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

    private fun escapeIcs(value: String): String = value
        .replace("\\", "\\\\")
        .replace(";", "\\;")
        .replace(",", "\\,")
        .replace("\r\n", "\\n")
        .replace("\n", "\\n")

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

private data class CalendarEndpoint(
    val url: String,
    val user: String,
    val password: String
) {
    val configured: Boolean
        get() = url.isNotBlank() && user.isNotBlank() && password.isNotBlank()
}

private data class CalendarCacheKey(
    val pageId: String,
    val endpoint: CalendarEndpoint,
    val selected: Set<String>
)

/**
 * Keeps the last events in memory and on disk so returning to the page shows
 * them immediately instead of querying the server again. The explicit refresh
 * action bypasses the cache.
 */
private object NextcloudCalendarCache {

    private const val VERSION = 1
    private val entries = mutableMapOf<String, Pair<CalendarCacheKey, List<NcEvent>>>()

    fun get(context: Context, key: CalendarCacheKey): List<NcEvent>? {
        entries[key.pageId]?.takeIf { it.first == key }?.let { return it.second }
        val cached = read(context, key) ?: return null
        entries[key.pageId] = key to cached
        return cached
    }

    fun put(context: Context, key: CalendarCacheKey, events: List<NcEvent>) {
        entries[key.pageId] = key to events
        write(context, key, events)
    }

    fun clear(context: Context, pageId: String) {
        entries.remove(pageId)
        runCatching { cacheFile(context, pageId).delete() }
    }

    private fun cacheFile(context: Context, pageId: String): File {
        val safeName = pageId
            .map { if (it.isLetterOrDigit() || it == '-' || it == '_') it else '_' }
            .joinToString("")
        val directory = File(context.filesDir, "nextcloud_calendar_cache")
        if (!directory.exists())
            directory.mkdirs()
        return File(directory, "$safeName.json")
    }

    private fun write(context: Context, key: CalendarCacheKey, events: List<NcEvent>) {
        runCatching {
            val eventArray = JSONArray()
            events.forEach { event ->
                eventArray.put(
                    JSONObject()
                        .put("summary", event.summary)
                        .put("description", event.description)
                        .put("location", event.location)
                        .put("start", event.start)
                        .put("end", event.end)
                        .put("allDay", event.allDay)
                        .put("calendarName", event.calendarName)
                )
            }
            val root = JSONObject()
                .put("version", VERSION)
                .put("url", key.endpoint.url)
                .put("user", key.endpoint.user)
                .put("selected", JSONArray(key.selected.toList()))
                .put("events", eventArray)
            val file = cacheFile(context, key.pageId)
            val temp = File(file.parentFile ?: context.filesDir, "${file.name}.tmp")
            temp.writeText(root.toString(), Charsets.UTF_8)
            if (!temp.renameTo(file)) {
                file.writeText(root.toString(), Charsets.UTF_8)
                temp.delete()
            }
        }
    }

    private fun read(context: Context, key: CalendarCacheKey): List<NcEvent>? = runCatching {
        val file = cacheFile(context, key.pageId)
        if (!file.exists())
            return@runCatching null
        val root = JSONObject(file.readText(Charsets.UTF_8))
        if (root.optInt("version", 0) != VERSION)
            return@runCatching null
        if (root.optString("url") != key.endpoint.url)
            return@runCatching null
        if (root.optString("user") != key.endpoint.user)
            return@runCatching null
        val selectedArray = root.optJSONArray("selected") ?: JSONArray()
        val storedSelected = buildSet<String> {
            for (index in 0 until selectedArray.length())
                add(selectedArray.optString(index))
        }
        if (storedSelected != key.selected)
            return@runCatching null
        val eventArray = root.optJSONArray("events") ?: return@runCatching null
        buildList<NcEvent> {
            for (index in 0 until eventArray.length()) {
                val value = eventArray.optJSONObject(index) ?: continue
                add(
                    NcEvent(
                        summary = value.optString("summary"),
                        description = value.optString("description"),
                        location = value.optString("location"),
                        start = value.optLong("start"),
                        end = value.optLong("end"),
                        allDay = value.optBoolean("allDay"),
                        calendarName = value.optString("calendarName")
                    )
                )
            }
        }
    }.getOrNull()
}

internal fun clearNextcloudCalendarCache(context: Context, pageId: String) {
    NextcloudCalendarCache.clear(context.applicationContext, pageId)
}

private fun calendarNameFromHref(href: String): String =
    href.trimEnd('/').substringAfterLast('/').ifBlank { href }

private fun calendarNamesFromConfig(config: org.json.JSONObject): Map<String, String> {
    val names = config.optJSONObject("calendar_names") ?: return emptyMap()
    val result = mutableMapOf<String, String>()
    names.keys().forEach { href ->
        val name = names.optString(href)
        if (name.isNotBlank())
            result[href] = name
    }
    return result
}

private fun defaultCalendarEndpoint(context: Context): CalendarEndpoint {
    val shared = NextcloudAccountStore(context).load()
    if (!shared.configured)
        return CalendarEndpoint("", "", "")
    val base = shared.url.trim().trimEnd('/').substringBefore("/remote.php/")
    val encodedUser = URLEncoder.encode(shared.user, "UTF-8").replace("+", "%20")
    val url = if (shared.url.contains("/remote.php/dav/calendars/"))
        shared.url.trim().trimEnd('/') + "/"
    else
        "$base/remote.php/dav/calendars/$encodedUser/"
    return CalendarEndpoint(url, shared.user, shared.password)
}

@Composable
fun NextcloudCalendarPage(pageId: String) {
    val context = LocalContext.current
    val configStore = remember { PageConfigStore(context) }
    val scope = rememberCoroutineScope()
    val storedConfig = remember(pageId) { configStore.load(pageId) }
    val fallback = remember { defaultCalendarEndpoint(context) }
    var endpoint by remember(pageId) {
        mutableStateOf(
            CalendarEndpoint(
                url = storedConfig.optString("caldav_url", fallback.url),
                user = storedConfig.optString("caldav_user", fallback.user),
                password = storedConfig.optString("caldav_password", fallback.password)
            )
        )
    }
    var selected by remember(pageId) {
        mutableStateOf(
            buildSet {
                val array = storedConfig.optJSONArray("calendars")
                if (array != null) {
                    for (index in 0 until array.length())
                        add(array.optString(index))
                }
            }
        )
    }
    var viewMode by rememberSaveable(pageId) { mutableStateOf(CalendarViewMode.MONTH) }
    var currentDayEpoch by rememberSaveable(pageId) { mutableStateOf(LocalDate.now().toEpochDay()) }
    val currentDate = LocalDate.ofEpochDay(currentDayEpoch)

    val initialCalendarNames = remember(pageId) { calendarNamesFromConfig(storedConfig) }
    var calendarNames by remember(pageId) { mutableStateOf(initialCalendarNames) }
    var calendars by remember(pageId) {
        mutableStateOf(
            selected.map { href ->
                NcCalendar(href, initialCalendarNames[href] ?: calendarNameFromHref(href))
            }
        )
    }
    val initialCache = remember(pageId) {
        NextcloudCalendarCache.get(
            context.applicationContext,
            CalendarCacheKey(pageId, endpoint, selected)
        )
    }
    var events by remember(pageId) { mutableStateOf(initialCache ?: emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var loadRequest by remember { mutableStateOf(0) }
    var error by remember { mutableStateOf<String?>(null) }
    var showSettings by remember { mutableStateOf(false) }
    var selectedEvent by remember { mutableStateOf<NcEvent?>(null) }
    var newEventSlot by remember { mutableStateOf<CalendarSlot?>(null) }
    var creatingEvent by remember { mutableStateOf(false) }
    var createEventError by remember { mutableStateOf<String?>(null) }

    fun load() {
        if (!endpoint.configured || selected.isEmpty()) {
            showSettings = true
            return
        }
        val currentEndpoint = endpoint
        val currentSelected = selected
        val request = ++loadRequest
        val chosen = currentSelected.map { href ->
            NcCalendar(href, calendarNames[href] ?: calendarNameFromHref(href))
        }
        val zone = ZoneId.systemDefault()
        val start = LocalDate.now(zone).minusDays(60).atStartOfDay(zone)
            .toInstant().toEpochMilli()
        val end = LocalDate.now(zone).plusDays(180).atStartOfDay(zone)
            .toInstant().toEpochMilli()

        loading = true
        error = null
        scope.launch {
            // The REPORT requests are independent: fetch the selected
            // calendars concurrently instead of one after the other.
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    val client = NextcloudCalendarClient(
                        currentEndpoint.url,
                        currentEndpoint.user,
                        currentEndpoint.password
                    )
                    coroutineScope {
                        chosen.map { calendar ->
                            async {
                                client.queryEvents(listOf(calendar), start, end)
                            }
                        }.awaitAll()
                            .flatten()
                            .sortedBy { it.start }
                    }
                }
            }
            if (request != loadRequest)
                return@launch
            loading = false
            result.onSuccess { remoteEvents ->
                events = remoteEvents
                val cacheKey = CalendarCacheKey(
                    pageId,
                    currentEndpoint,
                    currentSelected
                )
                scope.launch(Dispatchers.IO) {
                    NextcloudCalendarCache.put(
                        context.applicationContext,
                        cacheKey,
                        remoteEvents
                    )
                }
            }.onFailure {
                error = context.getString(R.string.nextcloud_calendar_error)
            }
        }
    }

    LaunchedEffect(endpoint, selected) {
        if (endpoint.configured && selected.isNotEmpty()) {
            val cached = NextcloudCalendarCache.get(
                context.applicationContext,
                CalendarCacheKey(pageId, endpoint, selected)
            )
            if (cached != null) {
                events = cached
                error = null
            } else {
                load()
            }
        }
    }

    LaunchedEffect(Unit) {
        if (selected.isEmpty())
            showSettings = true
    }

    fun movePeriod(direction: Int) {
        val target = when (viewMode) {
            CalendarViewMode.DAY -> currentDate.plusDays(direction.toLong())
            CalendarViewMode.WEEK -> currentDate.plusWeeks(direction.toLong())
            CalendarViewMode.MONTH -> currentDate
                .plusMonths(direction.toLong())
                .withDayOfMonth(1)
        }
        currentDayEpoch = target.toEpochDay()
    }

    fun selectDate(day: LocalDate) {
        currentDayEpoch = day.toEpochDay()
        viewMode = CalendarViewMode.DAY
    }

    fun createEvent(
        calendar: NcCalendar,
        title: String,
        location: String,
        description: String,
        slot: CalendarSlot,
        durationMinutes: Int
    ) {
        val zone = ZoneId.systemDefault()
        val start = slot.day.atStartOfDay(zone)
            .plusMinutes(slot.startMinutes.toLong())
            .toInstant()
            .toEpochMilli()
        val end = start + durationMinutes * 60_000L
        val currentEndpoint = endpoint
        scope.launch {
            creatingEvent = true
            createEventError = null
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    NextcloudCalendarClient(
                        currentEndpoint.url,
                        currentEndpoint.user,
                        currentEndpoint.password
                    ).createEvent(
                        calendar = calendar,
                        summary = title,
                        description = description,
                        location = location,
                        start = start,
                        end = end
                    )
                }
            }
            creatingEvent = false
            result.onSuccess { success ->
                if (success) {
                    events = (events + NcEvent(
                        summary = title,
                        description = description,
                        location = location,
                        start = start,
                        end = end,
                        allDay = false,
                        calendarName = calendar.name
                    )).sortedBy { it.start }
                    newEventSlot = null
                    load()
                } else {
                    createEventError = context.getString(R.string.calendar_event_error)
                }
            }.onFailure {
                createEventError = context.getString(R.string.calendar_event_error)
            }
        }
    }

    if (showSettings) {
        NextcloudCalendarSettingsDialog(
            initialEndpoint = endpoint,
            calendars = calendars,
            selected = selected,
            onSave = { newEndpoint, chosen, available ->
                val changed = newEndpoint != endpoint || chosen != selected
                endpoint = newEndpoint
                selected = chosen
                calendarNames = available
                    .filter { it.href in chosen }
                    .associate { it.href to it.name }
                calendars = available
                if (changed)
                    events = emptyList()
                val names = org.json.JSONObject()
                available
                    .filter { it.href in chosen }
                    .forEach { names.put(it.href, it.name) }
                configStore.save(
                    pageId,
                    org.json.JSONObject()
                        .put("caldav_url", newEndpoint.url)
                        .put("caldav_user", newEndpoint.user)
                        .put("caldav_password", newEndpoint.password)
                        .put("calendars", JSONArray(chosen.toList()))
                        .put("calendar_names", names)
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
                    Text(
                        formatNcTime(context, event),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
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

    newEventSlot?.let { slot ->
        val writable = selected.map { href ->
            calendars.firstOrNull { it.href == href }
                ?: NcCalendar(href, calendarNameFromHref(href))
        }
        NewCalendarEventDialog(
            slot = slot,
            zone = ZoneId.systemDefault(),
            calendars = writable,
            saving = creatingEvent,
            error = createEventError,
            onDismiss = {
                newEventSlot = null
                createEventError = null
            },
            onCreate = { calendar, title, location, description, duration ->
                createEvent(calendar, title, location, description, slot, duration)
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
            IconButton(onClick = {
                if (selected.isEmpty() || !endpoint.configured)
                    showSettings = true
                else if (!loading)
                    load()
            }) {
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

        if (loading && events.isNotEmpty()) {
            LinearProgressIndicator(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(2.dp),
                color = MaterialTheme.colorScheme.primary,
                trackColor = MaterialTheme.colorScheme.surfaceVariant
            )
        }
        if (error != null && events.isNotEmpty()) {
            Text(
                text = error!!,
                color = MaterialTheme.colorScheme.error,
                fontSize = 12.sp,
                modifier = Modifier.padding(vertical = 4.dp)
            )
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = { movePeriod(-1) }) {
                Icon(
                    imageVector = Icons.Default.KeyboardArrowLeft,
                    contentDescription = stringResource(R.string.previous),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            Text(
                text = formatPeriodLabel(viewMode, currentDate, Locale.getDefault()),
                color = MaterialTheme.colorScheme.onBackground,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                textAlign = TextAlign.Center,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f)
            )
            IconButton(onClick = { movePeriod(1) }) {
                Icon(
                    imageVector = Icons.Default.KeyboardArrowRight,
                    contentDescription = stringResource(R.string.next),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            TextButton(onClick = { currentDayEpoch = LocalDate.now().toEpochDay() }) {
                Text(
                    text = stringResource(R.string.calendar_today),
                    fontSize = 11.sp
                )
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            CalendarViewMode.values().forEach { mode ->
                val selectedMode = mode == viewMode
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(32.dp)
                        .clip(RoundedCornerShape(6.dp))
                        .background(
                            if (selectedMode)
                                MaterialTheme.colorScheme.primary
                            else
                                MaterialTheme.colorScheme.surfaceVariant
                        )
                        .clickable { viewMode = mode },
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = stringResource(mode.labelRes),
                        color = if (selectedMode)
                            MaterialTheme.colorScheme.onPrimary
                        else
                            MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium
                    )
                }
            }
        }

        when {
            !endpoint.configured -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Text(
                        text = stringResource(R.string.nextcloud_calendar_configure),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Button(onClick = { showSettings = true }) {
                        Text(stringResource(R.string.caldav_configure))
                    }
                }
            }
            loading && events.isEmpty() -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) { CircularProgressIndicator() }
            selected.isEmpty() -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Text(
                        text = stringResource(R.string.caldav_select_calendars),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Button(onClick = { showSettings = true }) {
                        Text(stringResource(R.string.caldav_configure))
                    }
                }
            }
            error != null && events.isEmpty() -> Box(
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
            else -> when (viewMode) {
                CalendarViewMode.DAY -> DayCalendarView(
                    events = events,
                    date = currentDate,
                    onEventClick = { selectedEvent = it },
                    modifier = Modifier
                        .fillMaxSize()
                        .weight(1f)
                )
                CalendarViewMode.WEEK -> WeekCalendarView(
                    events = events,
                    date = currentDate,
                    onEventClick = { selectedEvent = it },
                    onDayClick = { selectDate(it) },
                    onSlotClick = { day, minutes ->
                        newEventSlot = CalendarSlot(day, minutes)
                        createEventError = null
                    },
                    modifier = Modifier
                        .fillMaxSize()
                        .weight(1f)
                )
                CalendarViewMode.MONTH -> MonthCalendarView(
                    events = events,
                    date = currentDate,
                    onDayClick = { selectDate(it) },
                    modifier = Modifier
                        .fillMaxSize()
                        .weight(1f)
                )
            }
        }
    }

}

@Composable
private fun NewCalendarEventDialog(
    slot: CalendarSlot,
    zone: ZoneId,
    calendars: List<NcCalendar>,
    saving: Boolean,
    error: String?,
    onDismiss: () -> Unit,
    onCreate: (NcCalendar, String, String, String, Int) -> Unit
) {
    var title by remember { mutableStateOf("") }
    var location by remember { mutableStateOf("") }
    var description by remember { mutableStateOf("") }
    var duration by remember { mutableStateOf(60) }
    var selectedHref by remember(calendars) {
        mutableStateOf(calendars.firstOrNull()?.href.orEmpty())
    }
    val calendar = calendars.firstOrNull { it.href == selectedHref }
    val start = slot.day.atStartOfDay(zone)
        .plusMinutes(slot.startMinutes.toLong())
    val end = start.plusMinutes(duration.toLong())
    val formatter = DateTimeFormatter.ofPattern("dd/MM HH:mm", Locale.getDefault())

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.calendar_new_event)) },
        text = {
            Column(
                modifier = Modifier
                    .heightIn(max = 460.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = "${start.format(formatter)} – ${end.format(formatter)}",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                if (calendars.size > 1) {
                    Text(
                        text = stringResource(R.string.calendar_event_calendar),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp
                    )
                    calendars.forEach { item ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { selectedHref = item.href },
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            RadioButton(
                                selected = selectedHref == item.href,
                                onClick = { selectedHref = item.href }
                            )
                            Text(
                                text = item.name,
                                color = MaterialTheme.colorScheme.onBackground,
                                fontSize = 13.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                } else if (calendar != null) {
                    Text(
                        text = calendar.name,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp
                    )
                }
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it },
                    label = { Text(stringResource(R.string.calendar_event_title)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = location,
                    onValueChange = { location = it },
                    label = { Text(stringResource(R.string.calendar_event_location)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = description,
                    onValueChange = { description = it },
                    label = { Text(stringResource(R.string.calendar_event_description)) },
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 72.dp)
                )
                Text(
                    text = stringResource(R.string.calendar_event_duration),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(30, 60, 90, 120).forEach { minutes ->
                        FilterChip(
                            selected = duration == minutes,
                            onClick = { duration = minutes },
                            label = {
                                Text(stringResource(R.string.calendar_minutes, minutes))
                            }
                        )
                    }
                }
                error?.let {
                    Text(
                        text = it,
                        color = MaterialTheme.colorScheme.error,
                        fontSize = 12.sp
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                onClick = {
                    if (calendar != null && title.isNotBlank()) {
                        onCreate(
                            calendar,
                            title.trim(),
                            location.trim(),
                            description.trim(),
                            duration
                        )
                    }
                },
                enabled = !saving && title.isNotBlank() && calendar != null
            ) {
                Text(stringResource(R.string.calendar_event_create))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        }
    )
}

@Composable
private fun NextcloudCalendarSettingsDialog(
    initialEndpoint: CalendarEndpoint,
    calendars: List<NcCalendar>,
    selected: Set<String>,
    onSave: (CalendarEndpoint, Set<String>, List<NcCalendar>) -> Unit,
    onDismiss: () -> Unit
) {
    var url by remember(initialEndpoint.url) { mutableStateOf(initialEndpoint.url) }
    var user by remember(initialEndpoint.user) { mutableStateOf(initialEndpoint.user) }
    var password by remember(initialEndpoint.password) { mutableStateOf(initialEndpoint.password) }
    var passwordVisible by remember { mutableStateOf(false) }
    var loaded by remember { mutableStateOf(calendars) }
    var chosen by remember(selected) { mutableStateOf(selected) }
    var loading by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Boolean?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var loadedFingerprint by remember { mutableStateOf<String?>(null) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    fun candidate() = CalendarEndpoint(
        url = url.trim().let { if (it.endsWith("/")) it else "$it/" },
        user = user.trim(),
        password = password
    )

    fun loadCalendars(saveAfter: Boolean) {
        if (loading)
            return
        val endpoint = candidate()
        if (!endpoint.configured)
            return
        val fingerprint = endpoint.toString()
        if (saveAfter && status == true && loadedFingerprint == fingerprint) {
            onSave(endpoint, chosen, loaded)
            return
        }
        loading = true
        status = null
        error = null
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    NextcloudCalendarClient(
                        endpoint.url,
                        endpoint.user,
                        endpoint.password
                    ).listCalendars()
                }
            }
            loading = false
            result.onSuccess { available ->
                loaded = available
                chosen = chosen.intersect(available.map { it.href }.toSet())
                if (available.isEmpty()) {
                    status = false
                    error = context.getString(R.string.no_calendars_found)
                } else {
                    status = true
                    loadedFingerprint = fingerprint
                    if (saveAfter && chosen.isNotEmpty())
                        onSave(endpoint, chosen, available)
                }
            }.onFailure {
                status = false
                error = context.getString(R.string.caldav_error)
            }
        }
    }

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
                Text(
                    text = stringResource(R.string.caldav_hint),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                OutlinedTextField(
                    value = url,
                    onValueChange = { url = it; status = null; error = null },
                    label = { Text(stringResource(R.string.caldav_address)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = user,
                    onValueChange = { user = it; status = null; error = null },
                    label = { Text(stringResource(R.string.nextcloud_user)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = password,
                    onValueChange = { password = it; status = null; error = null },
                    label = { Text(stringResource(R.string.nextcloud_password)) },
                    singleLine = true,
                    visualTransformation = if (passwordVisible)
                        androidx.compose.ui.text.input.VisualTransformation.None
                    else
                        androidx.compose.ui.text.input.PasswordVisualTransformation(),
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
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TextButton(
                        onClick = { loadCalendars(saveAfter = false) },
                        enabled = !loading && url.isNotBlank() && user.isNotBlank() && password.isNotBlank()
                    ) {
                        Text(
                            text = stringResource(
                                if (loading) R.string.testing_connection else R.string.caldav_load
                            )
                        )
                    }
                    if (!loading && status != null) {
                        Icon(
                            imageVector = if (status == true)
                                androidx.compose.material.icons.Icons.Default.Check
                            else
                                androidx.compose.material.icons.Icons.Default.Close,
                            contentDescription = stringResource(
                                if (status == true) R.string.connection_ok
                                else R.string.connection_failed
                            ),
                            tint = if (status == true)
                                CallIncomingColor
                            else
                                MaterialTheme.colorScheme.error,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
                error?.let {
                    Text(
                        text = it,
                        color = MaterialTheme.colorScheme.error,
                        fontSize = 12.sp
                    )
                }
                if (loaded.isNotEmpty() && chosen.isEmpty()) {
                    Text(
                        text = stringResource(R.string.caldav_select_one),
                        color = MaterialTheme.colorScheme.error,
                        fontSize = 12.sp
                    )
                }
                if (loaded.isNotEmpty()) {
                    Text(
                        text = stringResource(R.string.calendars),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp
                    )
                    loaded.forEach { calendar ->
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
        },
        confirmButton = {
            TextButton(
                onClick = {
                    val current = candidate()
                    // Saving an unchanged endpoint does not need another
                    // PROPFIND: the loaded list already contains the names.
                    if (current == initialEndpoint && loaded.isNotEmpty())
                        onSave(current, chosen, loaded)
                    else
                        loadCalendars(saveAfter = true)
                },
                enabled = !loading &&
                    url.isNotBlank() &&
                    user.isNotBlank() &&
                    password.isNotBlank() &&
                    (loaded.isEmpty() || chosen.isNotEmpty())
            ) {
                Text(
                    text = stringResource(
                        if (loading) R.string.testing_connection else R.string.save
                    )
                )
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.cancel))
            }
        }
    )
}


internal fun formatNcTime(context: Context, event: NcEvent): String {
    if (event.allDay)
        return context.getString(R.string.all_day)
    val format = android.text.format.DateFormat.getTimeFormat(context)
    return format.format(Date(event.start)) + " – " + format.format(Date(event.end))
}
