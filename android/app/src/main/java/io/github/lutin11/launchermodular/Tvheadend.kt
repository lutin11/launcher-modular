package io.github.lutin11.launchermodular

import android.content.Context
import java.io.IOException
import java.security.MessageDigest
import java.util.Locale
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Authenticator
import okhttp3.Credentials
import okhttp3.FormBody
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.Route
import org.json.JSONArray
import org.json.JSONObject

data class TvheadendSettings(
    val baseUrl: String = "",
    val user: String = "",
    val password: String = "",
    val maxChannels: Int = 40
) {
    val configured: Boolean
        get() = baseUrl.isNotBlank()
}

data class TvheadendGuide(
    val channels: List<TvChannel>,
    val programmes: List<TvProgramme>
)

data class TvheadendRecording(
    val uuid: String,
    val title: String,
    val channel: String,
    val start: Long,
    val stop: Long,
    val status: String,
    val finished: Boolean
)

data class TvheadendRecordings(
    val upcoming: List<TvheadendRecording>,
    val finished: List<TvheadendRecording>
)

class TvheadendStore(context: Context) {

    private val preferences =
        context.applicationContext.getSharedPreferences("launcher_tvheadend", Context.MODE_PRIVATE)

    fun load(): TvheadendSettings = TvheadendSettings(
        baseUrl = preferences.getString("base_url", "").orEmpty(),
        user = preferences.getString("user", "").orEmpty(),
        password = preferences.getString("password", "").orEmpty(),
        maxChannels = preferences.getInt("max_channels", 40)
    )

    fun save(settings: TvheadendSettings) {
        preferences.edit()
            .putString("base_url", settings.baseUrl)
            .putString("user", settings.user)
            .putString("password", settings.password)
            .putInt("max_channels", settings.maxChannels)
            .apply()
    }
}

class TvheadendAuthException : IOException("Tvheadend authentication failed")

class TvheadendException(message: String) : IOException(message)

fun parseTvheadendSettings(
    url: String,
    user: String,
    password: String,
    maxChannels: String
): TvheadendSettings? {
    var value = url.trim()
    if (value.isBlank())
        return null
    if (!value.contains("://")) {
        val slash = value.indexOf('/')
        val authority = if (slash >= 0) value.substring(0, slash) else value
        val rest = if (slash >= 0) value.substring(slash) else ""
        val withPort = if (authority.contains(':')) authority else "$authority:9981"
        value = "http://$withPort$rest"
    }
    val httpUrl = value.toHttpUrlOrNull() ?: return null
    val base = httpUrl.newBuilder()
        .query(null)
        .fragment(null)
        .build()
        .toString()
        .trimEnd('/')
    val limit = maxChannels.trim().toIntOrNull()?.coerceIn(1, 200) ?: 40
    return TvheadendSettings(
        baseUrl = base,
        user = user.trim(),
        password = password,
        maxChannels = limit
    )
}

/**
 * Client for the Tvheadend web API. The guide is filtered to the requested
 * window with the native grid filters, so a server with a long EPG history
 * does not have to be downloaded page by page.
 */
class TvheadendClient(private val settings: TvheadendSettings) {

    private val client = OkHttpClient.Builder()
        .connectTimeout(8, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .callTimeout(60, TimeUnit.SECONDS)
        .authenticator(DigestAuthenticator(settings.user, settings.password))
        .build()

    private var configUuid: String? = null

    suspend fun test(): Boolean = withContext(Dispatchers.IO) {
        get("api/serverinfo")
        true
    }

    suspend fun guide(from: Long, to: Long, maxChannels: Int): TvheadendGuide =
        withContext(Dispatchers.IO) {
            val filter = JSONArray()
                .put(
                    JSONObject()
                        .put("field", "stop")
                        .put("type", "numeric")
                        .put("value", from / 1000)
                        .put("comparison", "gt")
                )
                .put(
                    JSONObject()
                        .put("field", "start")
                        .put("type", "numeric")
                        .put("value", to / 1000)
                        .put("comparison", "lt")
                )
                .toString()
            val channels = linkedMapOf<String, TvChannel>()
            val channelNumbers = mutableMapOf<String, Int>()
            val programmes = mutableListOf<TvProgramme>()
            var offset = 0
            val pageSize = 1000
            var total = Int.MAX_VALUE
            while (offset < MAX_EVENTS) {
                val json = get(
                    "api/epg/events/grid",
                    listOf(
                        "start" to offset.toString(),
                        "limit" to pageSize.toString(),
                        "sort" to "start",
                        "dir" to "ASC",
                        "filter" to filter
                    )
                )
                val entries = json.optJSONArray("entries") ?: break
                if (entries.length() == 0)
                    break
                for (index in 0 until entries.length()) {
                    val entry = entries.optJSONObject(index) ?: continue
                    val channelUuid = entry.valueString("channelUuid")
                        .ifBlank { entry.valueString("channel") }
                    val channelName = entry.valueString("channelName")
                        .ifBlank { entry.valueString("channelname") }
                    val number = entry.valueInt("channelNumber", 0)
                    if (channelUuid.isBlank() && channelName.isBlank())
                        continue
                    val id = channelUuid.ifBlank { "channel:$channelName:$number" }
                    val start = normalizeTime(entry.valueLong("start"))
                    val stop = normalizeTime(entry.valueLong("stop"))
                    if (start <= 0L || stop <= start)
                        continue
                    val title = entry.valueString("title")
                        .ifBlank { entry.valueString("summary") }
                    if (title.isBlank())
                        continue
                    if (id !in channels) {
                        channels[id] = TvChannel(
                            id = id,
                            name = if (channelName.isBlank()) id
                            else if (number > 0) "$number · $channelName"
                            else channelName
                        )
                        channelNumbers[id] = number
                    }
                    programmes.add(
                        TvProgramme(
                            channelId = id,
                            title = title,
                            subtitle = entry.valueString("subtitle"),
                            description = entry.valueString("description")
                                .ifBlank { entry.valueString("summary") },
                            category = entry.valueString("genre"),
                            start = start,
                            stop = stop,
                            eventId = entry.valueString("eventId"),
                            dvrState = entry.valueString("dvrState"),
                            dvrUuid = entry.valueString("dvrUuid")
                        )
                    )
                }
                total = json.optInt("totalCount", offset + entries.length())
                offset += entries.length()
                if (entries.length() < pageSize || offset >= total)
                    break
            }
            val ordered = channels.values
                .sortedWith(
                    compareBy<TvChannel> {
                        channelNumbers[it.id]?.takeIf { number -> number > 0 } ?: Int.MAX_VALUE
                    }.thenBy { it.name.lowercase() }
                )
                .take(maxChannels)
            val visibleIds = ordered.map { it.id }.toSet()
            TvheadendGuide(
                channels = ordered,
                programmes = programmes.filter { it.channelId in visibleIds }
            )
        }

    suspend fun recordings(): TvheadendRecordings = withContext(Dispatchers.IO) {
        val upcoming = parseRecordings(
            get(
                "api/dvr/entry/grid_upcoming",
                listOf(
                    "start" to "0",
                    "limit" to "300",
                    "sort" to "start_real",
                    "dir" to "ASC"
                )
            ),
            finished = false
        )
        val finished = parseRecordings(
            get(
                "api/dvr/entry/grid_finished",
                listOf(
                    "start" to "0",
                    "limit" to "100",
                    "sort" to "start_real",
                    "dir" to "DESC"
                )
            ),
            finished = true
        )
        TvheadendRecordings(upcoming, finished)
    }

    suspend fun record(eventId: String): Boolean = withContext(Dispatchers.IO) {
        if (eventId.isBlank() || eventId == "0")
            throw TvheadendException("Missing event id")
        val config = configUuid ?: loadConfigUuid()
        post(
            "api/dvr/entry/create_by_event",
            listOf(
                "event_id" to eventId,
                "config_uuid" to config
            )
        )
        true
    }

    suspend fun cancel(uuid: String): Boolean = withContext(Dispatchers.IO) {
        if (uuid.isBlank())
            throw TvheadendException("Missing recording id")
        post(
            "api/dvr/entry/cancel",
            listOf("uuid" to JSONArray().put(uuid).toString())
        )
        true
    }

    suspend fun remove(uuid: String): Boolean = withContext(Dispatchers.IO) {
        if (uuid.isBlank())
            throw TvheadendException("Missing recording id")
        post(
            "api/dvr/entry/remove",
            listOf("uuid" to JSONArray().put(uuid).toString())
        )
        true
    }

    private fun loadConfigUuid(): String {
        val json = get(
            "api/dvr/config/grid",
            listOf("start" to "0", "limit" to "50", "sort" to "name", "dir" to "ASC")
        )
        val entries = json.optJSONArray("entries") ?: JSONArray()
        for (index in 0 until entries.length()) {
            val entry = entries.optJSONObject(index) ?: continue
            val uuid = entry.valueString("uuid")
            if (uuid.isNotBlank() && entry.valueBoolean("enabled", true)) {
                configUuid = uuid
                return uuid
            }
        }
        throw TvheadendException("No DVR profile")
    }

    private fun parseRecordings(json: JSONObject, finished: Boolean): List<TvheadendRecording> {
        val entries = json.optJSONArray("entries") ?: return emptyList()
        val result = mutableListOf<TvheadendRecording>()
        for (index in 0 until entries.length()) {
            val entry = entries.optJSONObject(index) ?: continue
            val uuid = entry.valueString("uuid")
            if (uuid.isBlank())
                continue
            val title = entry.valueString("disp_title")
                .ifBlank { entry.valueString("title") }
            if (title.isBlank())
                continue
            val start = normalizeTime(entry.valueLong("start_real"))
                .let { if (it <= 0L) normalizeTime(entry.valueLong("start")) else it }
            val stop = normalizeTime(entry.valueLong("stop_real"))
                .let { if (it <= 0L) normalizeTime(entry.valueLong("stop")) else it }
            result.add(
                TvheadendRecording(
                    uuid = uuid,
                    title = title,
                    channel = entry.valueString("channelname")
                        .ifBlank { entry.valueString("channel") },
                    start = start,
                    stop = stop,
                    status = entry.valueString("sched_status")
                        .ifBlank { entry.valueString("status") },
                    finished = finished
                )
            )
        }
        return result
    }

    private fun get(path: String, params: List<Pair<String, String>> = emptyList()): JSONObject {
        val base = (settings.baseUrl + "/" + path.trimStart('/')).toHttpUrlOrNull()
            ?: throw TvheadendException("Invalid URL")
        val url = base.newBuilder().apply {
            params.forEach { (key, value) -> addQueryParameter(key, value) }
        }.build()
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", "LauncherModular-Android")
            .build()
        client.newCall(request).execute().use { response ->
            if (response.code == 401)
                throw TvheadendAuthException()
            if (!response.isSuccessful)
                throw TvheadendException("HTTP ${response.code}")
            val text = response.body?.string().orEmpty()
            if (text.isBlank())
                return JSONObject()
            return runCatching { JSONObject(text) }
                .getOrElse { throw TvheadendException("Invalid response") }
        }
    }

    private fun post(path: String, params: List<Pair<String, String>>): JSONObject {
        val url = (settings.baseUrl + "/" + path.trimStart('/')).toHttpUrlOrNull()
            ?: throw TvheadendException("Invalid URL")
        val body = FormBody.Builder().apply {
            params.forEach { (key, value) -> add(key, value) }
        }.build()
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", "LauncherModular-Android")
            .post(body)
            .build()
        client.newCall(request).execute().use { response ->
            if (response.code == 401)
                throw TvheadendAuthException()
            if (!response.isSuccessful)
                throw TvheadendException("HTTP ${response.code}")
            val text = response.body?.string().orEmpty()
            if (text.isBlank())
                return JSONObject()
            return runCatching { JSONObject(text) }.getOrDefault(JSONObject())
        }
    }

    private fun normalizeTime(value: Long): Long =
        if (value <= 0L) 0L
        else if (value < 100_000_000_000L) value * 1000L
        else value

    private fun JSONObject.valueString(key: String): String {
        val value = opt(key) ?: return ""
        return when (value) {
            is String -> value
            is Number -> value.toString()
            else -> ""
        }
    }

    private fun JSONObject.valueLong(key: String): Long {
        val value = opt(key) ?: return 0L
        return when (value) {
            is Number -> value.toLong()
            is String -> value.toLongOrNull() ?: 0L
            else -> 0L
        }
    }

    private fun JSONObject.valueBoolean(key: String, fallback: Boolean): Boolean {
        val value = opt(key) ?: return fallback
        return when (value) {
            is Boolean -> value
            is Number -> value.toInt() != 0
            is String -> value.equals("true", ignoreCase = true) || value == "1"
            else -> fallback
        }
    }

    private fun JSONObject.valueInt(key: String, fallback: Int): Int {
        val value = opt(key) ?: return fallback
        return when (value) {
            is Number -> value.toInt()
            is String -> value.toIntOrNull() ?: fallback
            else -> fallback
        }
    }

    private companion object {
        const val MAX_EVENTS = 20_000
    }
}

/**
 * OkHttp does not implement HTTP Digest authentication. Tvheadend advertises
 * Digest (not Basic), so the client answers the challenge itself. Basic is
 * kept as a fallback for reverse proxies that use it.
 */
private class DigestAuthenticator(
    private val user: String,
    private val password: String
) : Authenticator {

    private val nonceCounts = mutableMapOf<String, Int>()

    override fun authenticate(route: Route?, response: Response): Request? {
        if (user.isBlank() && password.isBlank())
            return null
        var prior = response.priorResponse
        var attempts = 0
        while (prior != null && attempts < 4) {
            attempts++
            prior = prior.priorResponse
        }
        if (attempts >= 3)
            return null
        val challenges = response.headers.values("WWW-Authenticate")
        val digest = challenges.firstOrNull {
            it.trimStart().startsWith("Digest", ignoreCase = true)
        }
        if (digest != null) {
            val params = parseChallenge(digest)
            val realm = params["realm"] ?: return null
            val nonce = params["nonce"] ?: return null
            val qopRaw = params["qop"]
            val qop = qopRaw?.split(',')
                ?.map { it.trim() }
                ?.firstOrNull { it == "auth" }
            if (qopRaw != null && qop == null)
                return null
            val algorithm = params["algorithm"] ?: "MD5"
            if (!algorithm.equals("MD5", ignoreCase = true) &&
                !algorithm.equals("MD5-sess", ignoreCase = true)
            )
                return null
            val opaque = params["opaque"]
            val uri = response.request.url.encodedPath +
                (response.request.url.encodedQuery?.let { "?$it" } ?: "")
            val method = response.request.method
            val count = (nonceCounts[nonce] ?: 0) + 1
            nonceCounts[nonce] = count
            val nc = String.format(Locale.ROOT, "%08x", count)
            val cnonce = UUID.randomUUID().toString().replace("-", "").take(16)
            var ha1 = md5("$user:$realm:$password")
            if (algorithm.equals("MD5-sess", ignoreCase = true))
                ha1 = md5("$ha1:$nonce:$cnonce")
            val ha2 = md5("$method:$uri")
            val digestResponse = if (qop != null)
                md5("$ha1:$nonce:$nc:$cnonce:$qop:$ha2")
            else
                md5("$ha1:$nonce:$ha2")
            val header = buildString {
                append("Digest username=\"").append(escape(user)).append("\", ")
                append("realm=\"").append(escape(realm)).append("\", ")
                append("nonce=\"").append(escape(nonce)).append("\", ")
                append("uri=\"").append(escape(uri)).append("\", ")
                append("response=\"").append(digestResponse).append("\", ")
                append("algorithm=").append(algorithm)
                if (opaque != null)
                    append(", opaque=\"").append(escape(opaque)).append("\"")
                if (qop != null) {
                    append(", qop=").append(qop)
                    append(", nc=").append(nc)
                    append(", cnonce=\"").append(cnonce).append("\"")
                }
            }
            return response.request.newBuilder()
                .header("Authorization", header)
                .build()
        }
        val basic = challenges.firstOrNull {
            it.trimStart().startsWith("Basic", ignoreCase = true)
        }
        if (basic != null) {
            return response.request.newBuilder()
                .header("Authorization", Credentials.basic(user, password))
                .build()
        }
        return null
    }

    private fun parseChallenge(header: String): Map<String, String> {
        val value = header.substringAfter(' ', "")
        val result = mutableMapOf<String, String>()
        val regex = Regex("""([A-Za-z0-9_-]+)\s*=\s*(?:"([^"]*)"|([^,\s]+))""")
        regex.findAll(value).forEach { match ->
            result[match.groupValues[1].lowercase(Locale.ROOT)] =
                match.groupValues[2].ifEmpty { match.groupValues[3] }
        }
        return result
    }

    private fun md5(value: String): String =
        MessageDigest.getInstance("MD5")
            .digest(value.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }

    private fun escape(value: String): String =
        value.replace("\\", "\\\\").replace("\"", "\\\"")
}
