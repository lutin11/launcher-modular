package io.github.lutin11.launchermodular

import android.Manifest
import android.app.AlarmManager
import android.app.Application
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.CalendarContract
import android.provider.CallLog
import android.provider.ContactsContract
import android.provider.Telephony
import android.text.format.DateFormat
import android.text.format.DateUtils
import androidx.core.content.ContextCompat
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.Date
import java.util.Locale
import kotlin.math.roundToInt

fun Context.hasPermission(permission: String): Boolean =
    ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

data class WeatherInfo(
    val city: String,
    val temperature: String,
    val description: String,
    val iconCode: String,
    val feelsLike: String = "",
    val humidity: String = "",
    val wind: String = "",
    val pressure: String = ""
)

enum class CallDirection { INCOMING, OUTGOING }

enum class SummaryAction { CALL, MESSAGE }

data class SummaryEntry(
    val title: String,
    val subtitle: String,
    val meta: String = "",
    val direction: CallDirection? = null,
    val action: SummaryAction? = null,
    val address: String = "",
    val eventId: Long = 0L,
    val eventBegin: Long = 0L
)

data class HomeSummaries(
    val alarms: List<SummaryEntry> = emptyList(),
    val calls: List<SummaryEntry> = emptyList(),
    val messages: List<SummaryEntry> = emptyList(),
    val events: List<SummaryEntry> = emptyList()
)

data class ContactEntry(
    val name: String,
    val number: String,
    val photoUri: String? = null
)

class HomeViewModel(application: Application) : AndroidViewModel(application) {

    private val store = HomeSettingsStore(application)

    private val _settings = MutableStateFlow(store.load())
    val settings: StateFlow<HomeSettings> = _settings.asStateFlow()

    private val _weather = MutableStateFlow<WeatherInfo?>(null)
    val weather: StateFlow<WeatherInfo?> = _weather.asStateFlow()

    private val _weatherUnavailable = MutableStateFlow(false)
    val weatherUnavailable: StateFlow<Boolean> = _weatherUnavailable.asStateFlow()

    private val _summaries = MutableStateFlow(HomeSummaries())
    val summaries: StateFlow<HomeSummaries> = _summaries.asStateFlow()

    private val _favoriteContacts = MutableStateFlow<List<ContactEntry>>(emptyList())
    val favoriteContacts: StateFlow<List<ContactEntry>> = _favoriteContacts.asStateFlow()

    init {
        refresh()
    }

    fun updateSettings(settings: HomeSettings, refresh: Boolean = true) {
        store.save(settings)
        _settings.value = settings
        if (refresh)
            refresh()
    }

    fun refresh() {
        val current = _settings.value
        viewModelScope.launch {
            _weather.value = withContext(Dispatchers.IO) { loadWeather(current) }
            _weatherUnavailable.value = current.weatherApiKey.isNotBlank()
                    && current.weatherCity.isNotBlank()
                    && _weather.value == null
        }
        viewModelScope.launch {
            _summaries.value = withContext(Dispatchers.IO) {
                loadSummaries(current.itemsPerWidget)
            }
        }
        viewModelScope.launch {
            _favoriteContacts.value = withContext(Dispatchers.IO) { loadFavoriteContacts() }
        }
    }

    suspend fun searchContacts(query: String): List<ContactEntry> =
        withContext(Dispatchers.IO) {
            if (query.length < 2 || !getApplication<Application>().hasPermission(Manifest.permission.READ_CONTACTS))
                return@withContext emptyList()
            val resolver = getApplication<Application>().contentResolver
            val projection = arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER,
                ContactsContract.CommonDataKinds.Phone.CONTACT_ID
            )
            val selection =
                "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ? OR " +
                "${ContactsContract.CommonDataKinds.Phone.NUMBER} LIKE ?"
            val arguments = arrayOf("%$query%", "%$query%")
            val results = mutableListOf<ContactEntry>()
            resolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                projection,
                selection,
                arguments,
                "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} ASC"
            )?.use { cursor ->
                while (cursor.moveToNext() && results.size < 8) {
                    val name = cursor.getString(0) ?: continue
                    val number = cursor.getString(1) ?: continue
                    val contactId = cursor.getLong(2)
                    if (results.none { it.number == number })
                        results.add(ContactEntry(name, number, contactPhoto(getApplication(), contactId)))
                }
            }
            results
        }

    private fun loadWeather(settings: HomeSettings): WeatherInfo? {
        if (settings.weatherApiKey.isBlank() || settings.weatherCity.isBlank())
            return null
        val units = if (settings.imperialUnits) "imperial" else "metric"
        val language = Locale.getDefault().language
        val url = URL(
            "https://api.openweathermap.org/data/2.5/weather?q=" +
                URLEncoder.encode(settings.weatherCity, "UTF-8") +
                "&appid=" + URLEncoder.encode(settings.weatherApiKey, "UTF-8") +
                "&units=$units&lang=$language"
        )
        var connection: HttpURLConnection? = null
        return try {
            connection = (url.openConnection() as HttpURLConnection).apply {
                connectTimeout = 8000
                readTimeout = 8000
            }
            if (connection.responseCode !in 200..299)
                return null
            val payload = connection.inputStream.bufferedReader().use { it.readText() }
            val json = JSONObject(payload)
            val main = json.getJSONObject("main")
            val weatherArray = json.getJSONArray("weather")
            val condition = weatherArray.getJSONObject(0)
            val unit = if (settings.imperialUnits) "F" else "C"
            val temperature = main.getDouble("temp").roundToInt()
            val feelsLike = main.optDouble("feels_like", main.getDouble("temp")).roundToInt()
            val windObject = json.optJSONObject("wind")
            val windSpeed = windObject?.optDouble("speed", Double.NaN) ?: Double.NaN
            WeatherInfo(
                city = json.optString("name", settings.weatherCity),
                temperature = "$temperature°$unit",
                description = condition.optString("description")
                    .replaceFirstChar { it.uppercase() },
                iconCode = condition.optString("icon"),
                feelsLike = "$feelsLike°$unit",
                humidity = main.optInt("humidity").toString() + " %",
                wind = if (windSpeed.isNaN()) ""
                    else windSpeed.roundToInt().toString() +
                        if (settings.imperialUnits) " mph" else " m/s",
                pressure = main.optInt("pressure").toString() + " hPa"
            )
        } catch (error: Exception) {
            null
        } finally {
            connection?.disconnect()
        }
    }

    private fun loadSummaries(limit: Int): HomeSummaries {
        val context = getApplication<Application>()
        val alarm = nextAlarm(context)
        return HomeSummaries(
            alarms = alarm?.let { listOf(SummaryEntry(it, "")) } ?: emptyList(),
            calls = if (context.hasPermission(Manifest.permission.READ_CALL_LOG))
                recentCalls(context, limit) else emptyList(),
            messages = if (context.hasPermission(Manifest.permission.READ_SMS))
                recentMessages(context, limit) else emptyList(),
            events = if (context.hasPermission(Manifest.permission.READ_CALENDAR))
                upcomingEvents(context, limit) else emptyList()
        )
    }

    private fun nextAlarm(context: Context): String? {
        val manager = context.getSystemService(AlarmManager::class.java) ?: return null
        val info = manager.nextAlarmClock ?: return null
        return DateFormat.getTimeFormat(context).format(Date(info.triggerTime))
    }

    private fun recentCalls(context: Context, limit: Int): List<SummaryEntry> {
        val results = mutableListOf<SummaryEntry>()
        val projection = arrayOf(
            CallLog.Calls.CACHED_NAME,
            CallLog.Calls.NUMBER,
            CallLog.Calls.DATE,
            CallLog.Calls.TYPE
        )
        context.contentResolver.query(
            CallLog.Calls.CONTENT_URI,
            projection,
            null,
            null,
            "${CallLog.Calls.DATE} DESC"
        )?.use { cursor ->
            while (cursor.moveToNext() && results.size < limit) {
                val number = cursor.getString(1).orEmpty()
                val name = cursor.getString(0) ?: if (number.isNotEmpty()) number else continue
                val date = cursor.getLong(2)
                val type = cursor.getInt(3)
                val direction = when (type) {
                    CallLog.Calls.INCOMING_TYPE -> CallDirection.INCOMING
                    CallLog.Calls.OUTGOING_TYPE -> CallDirection.OUTGOING
                    else -> null
                }
                val detail = when (type) {
                    CallLog.Calls.INCOMING_TYPE,
                    CallLog.Calls.OUTGOING_TYPE -> ""
                    CallLog.Calls.MISSED_TYPE -> context.getString(R.string.missed_call)
                    else -> context.getString(R.string.call)
                }
                results.add(
                    SummaryEntry(
                        name, detail, relativeTime(date), direction,
                        SummaryAction.CALL, number
                    )
                )
            }
        }
        return results
    }

    private fun recentMessages(context: Context, limit: Int): List<SummaryEntry> {
        val results = mutableListOf<SummaryEntry>()
        val projection = arrayOf(
            Telephony.Sms.Inbox.ADDRESS,
            Telephony.Sms.Inbox.BODY,
            Telephony.Sms.Inbox.DATE
        )
        context.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            projection,
            null,
            null,
            "${Telephony.Sms.Inbox.DATE} DESC"
        )?.use { cursor ->
            while (cursor.moveToNext() && results.size < limit) {
                val address = cursor.getString(0) ?: continue
                val body = cursor.getString(1).orEmpty()
                val date = cursor.getLong(2)
                val snippet = if (body.length > 60) body.take(60) + "…" else body
                val sender = phoneLookupName(context, address) ?: address
                results.add(
                    SummaryEntry(
                        sender, snippet, relativeTime(date),
                        action = SummaryAction.MESSAGE, address = address
                    )
                )
            }
        }
        return results
    }

    private fun upcomingEvents(context: Context, limit: Int): List<SummaryEntry> {
        val results = mutableListOf<SummaryEntry>()
        val start = System.currentTimeMillis()
        val end = start + 30L * 24 * 60 * 60 * 1000
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon()
            .appendPath(start.toString())
            .appendPath(end.toString())
            .build()
        val projection = arrayOf(
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.EVENT_ID
        )
        context.contentResolver.query(
            uri,
            projection,
            null,
            null,
            "${CalendarContract.Instances.BEGIN} ASC"
        )?.use { cursor ->
            while (cursor.moveToNext() && results.size < limit) {
                val title = cursor.getString(0).orEmpty().ifBlank {
                    context.getString(R.string.untitled)
                }
                val begin = cursor.getLong(1)
                val allDay = cursor.getInt(2) != 0
                val eventId = cursor.getLong(3)
                val date = Date(begin)
                val day = DateFormat.getDateFormat(context).format(date)
                val time = if (allDay)
                    context.getString(R.string.all_day)
                else
                    DateFormat.getTimeFormat(context).format(date)
                results.add(
                    SummaryEntry(
                        title = title,
                        subtitle = time,
                        meta = day,
                        eventId = eventId,
                        eventBegin = begin
                    )
                )
            }
        }
        return results
    }

    private fun phoneLookupName(context: Context, number: String): String? {
        if (!context.hasPermission(Manifest.permission.READ_CONTACTS))
            return null
        val uri = Uri.withAppendedPath(
            ContactsContract.PhoneLookup.CONTENT_FILTER_URI,
            Uri.encode(number)
        )
        context.contentResolver.query(
            uri,
            arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME),
            null,
            null,
            null
        )?.use { cursor ->
            if (cursor.moveToFirst())
                return cursor.getString(0)
        }
        return null
    }

    private fun loadFavoriteContacts(): List<ContactEntry> {
        val context = getApplication<Application>()
        if (!context.hasPermission(Manifest.permission.READ_CONTACTS))
            return emptyList()
        val resolver = context.contentResolver
        val results = mutableListOf<ContactEntry>()
        resolver.query(
            ContactsContract.Contacts.CONTENT_URI,
            arrayOf(
                ContactsContract.Contacts._ID,
                ContactsContract.Contacts.DISPLAY_NAME,
                ContactsContract.Contacts.PHOTO_THUMBNAIL_URI
            ),
            "${ContactsContract.Contacts.STARRED} = 1",
            null,
            "${ContactsContract.Contacts.DISPLAY_NAME} ASC"
        )?.use { cursor ->
            while (cursor.moveToNext() && results.size < 8) {
                val contactId = cursor.getLong(0)
                val name = cursor.getString(1) ?: continue
                val photoUri = cursor.getString(2)
                resolver.query(
                    ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                    arrayOf(ContactsContract.CommonDataKinds.Phone.NUMBER),
                    "${ContactsContract.CommonDataKinds.Phone.CONTACT_ID} = ?",
                    arrayOf(contactId.toString()),
                    null
                )?.use { phone ->
                    if (phone.moveToFirst()) {
                        val number = phone.getString(0) ?: return@use
                        results.add(ContactEntry(name, number, photoUri))
                    }
                }
            }
        }
        return results
    }

    private fun contactPhoto(context: Context, contactId: Long): String? {
        context.contentResolver.query(
            ContactsContract.Contacts.CONTENT_URI,
            arrayOf(ContactsContract.Contacts.PHOTO_THUMBNAIL_URI),
            "${ContactsContract.Contacts._ID} = ?",
            arrayOf(contactId.toString()),
            null
        )?.use { cursor ->
            if (cursor.moveToFirst())
                return cursor.getString(0)
        }
        return null
    }

    private fun relativeTime(time: Long): String = DateUtils.getRelativeTimeSpanString(
        time,
        System.currentTimeMillis(),
        DateUtils.MINUTE_IN_MILLIS
    ).toString()
}
