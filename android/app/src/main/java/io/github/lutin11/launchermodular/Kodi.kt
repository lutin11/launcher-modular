package io.github.lutin11.launchermodular

import android.content.Context
import android.net.Uri
import java.io.IOException
import java.util.Locale
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Credentials
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject

data class KodiSettings(
    val host: String = "",
    val port: Int = 8080,
    val user: String = "",
    val password: String = "",
    val secure: Boolean = false
) {
    val configured: Boolean
        get() = host.isNotBlank() && port in 1..65535
}

/** One named Kodi server. Several can be stored, one is selected at a time. */
data class KodiConfig(
    val id: String,
    val name: String,
    val settings: KodiSettings
)

class KodiStore(context: Context) {

    private val preferences =
        context.applicationContext.getSharedPreferences("launcher_kodi", Context.MODE_PRIVATE)

    fun loadConfigs(): List<KodiConfig> {
        val raw = preferences.getString("configs", null)
        if (raw != null) {
            val parsed = runCatching { parseConfigs(raw) }.getOrNull().orEmpty()
            if (parsed.isNotEmpty())
                return parsed
        }
        // Migrate the former single configuration, if any.
        val legacy = KodiSettings(
            host = preferences.getString("host", "").orEmpty(),
            port = preferences.getInt("port", 8080),
            user = preferences.getString("user", "").orEmpty(),
            password = preferences.getString("password", "").orEmpty(),
            secure = preferences.getBoolean("secure", false)
        )
        if (legacy.host.isBlank())
            return emptyList()
        val migrated = listOf(
            KodiConfig(
                id = "default",
                name = legacy.host,
                settings = legacy
            )
        )
        saveConfigs(migrated)
        saveSelectedId("default")
        return migrated
    }

    fun saveConfigs(configs: List<KodiConfig>) {
        val array = JSONArray()
        configs.forEach { config ->
            array.put(
                JSONObject()
                    .put("id", config.id)
                    .put("name", config.name)
                    .put("host", config.settings.host)
                    .put("port", config.settings.port)
                    .put("user", config.settings.user)
                    .put("password", config.settings.password)
                    .put("secure", config.settings.secure)
            )
        }
        preferences.edit().putString("configs", array.toString()).apply()
    }

    fun loadSelectedId(): String? = preferences.getString("selected_id", null)

    fun saveSelectedId(id: String?) {
        preferences.edit().apply {
            if (id == null) remove("selected_id") else putString("selected_id", id)
        }.apply()
    }

    private fun parseConfigs(raw: String): List<KodiConfig> {
        val array = JSONArray(raw)
        val result = mutableListOf<KodiConfig>()
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val id = item.optString("id")
            if (id.isBlank())
                continue
            result.add(
                KodiConfig(
                    id = id,
                    name = item.optString("name").ifBlank { id },
                    settings = KodiSettings(
                        host = item.optString("host"),
                        port = item.optInt("port", 8080),
                        user = item.optString("user"),
                        password = item.optString("password"),
                        secure = item.optBoolean("secure", false)
                    )
                )
            )
        }
        return result
    }
}

class KodiAuthException : IOException("Kodi authentication failed")

class KodiRemoteException(message: String) : IOException(message)

data class KodiPlayback(
    val percentage: Int,
    val position: String,
    val duration: String,
    val playing: Boolean
)

data class KodiNowPlaying(
    val title: String,
    val subtitle: String,
    val type: String
)

data class KodiVolume(
    val volume: Int,
    val muted: Boolean
)

/**
 * Small JSON-RPC client for Kodi's web server. All calls are made off the main
 * thread; callers handle the error cases and refresh the visible state after a
 * command.
 */
class KodiClient(private val settings: KodiSettings) {

    private val client = OkHttpClient.Builder()
        .connectTimeout(4, TimeUnit.SECONDS)
        .readTimeout(8, TimeUnit.SECONDS)
        .callTimeout(10, TimeUnit.SECONDS)
        .build()

    suspend fun ping() {
        call("JSONRPC.Ping")
    }

    suspend fun activePlayerId(): Int? {
        val result = call("Player.GetActivePlayers")
        val players = result.optJSONArray("result") ?: return null
        if (players.length() == 0)
            return null
        return players.optJSONObject(0)?.optInt("playerid")
    }

    suspend fun nowPlaying(playerId: Int): KodiNowPlaying? {
        val result = call(
            "Player.GetItem",
            JSONObject()
                .put("playerid", playerId)
                .put(
                    "properties",
                    JSONArray(listOf("title", "showtitle", "artist", "album"))
                )
        )
        val item = result.optJSONObject("result")?.optJSONObject("item") ?: return null
        val title = item.valueString("title").ifBlank { item.valueString("label") }
        val subtitle = when (item.valueString("type")) {
            "episode" -> listOfNotNull(
                item.valueString("showtitle").takeIf { it.isNotBlank() },
                item.valueString("season").takeIf { it.isNotBlank() }?.let { "S$it" },
                item.valueString("episode").takeIf { it.isNotBlank() }?.let { "E$it" }
            ).joinToString(" ")
            "song" -> {
                val artists = item.optJSONArray("artist")
                val artist = if (artists != null && artists.length() > 0)
                    artists.valueString(0)
                else
                    item.valueString("artist")
                listOf(artist, item.valueString("album"))
                    .filter { it.isNotBlank() }
                    .joinToString(" · ")
            }
            else -> item.valueString("showtitle")
        }
        return KodiNowPlaying(
            title = title.ifBlank { item.valueString("label") },
            subtitle = subtitle,
            type = item.valueString("type")
        )
    }

    suspend fun playback(playerId: Int): KodiPlayback {
        val result = call(
            "Player.GetProperties",
            JSONObject()
                .put("playerid", playerId)
                .put(
                    "properties",
                    JSONArray(listOf("percentage", "time", "totaltime", "speed"))
                )
        )
        val properties = result.optJSONObject("result") ?: JSONObject()
        return KodiPlayback(
            percentage = properties.optDouble("percentage", 0.0).toInt().coerceIn(0, 100),
            position = formatTime(properties.optJSONObject("time")),
            duration = formatTime(properties.optJSONObject("totaltime")),
            playing = properties.optInt("speed", 0) != 0
        )
    }

    suspend fun volume(): KodiVolume {
        val result = call(
            "Application.GetProperties",
            JSONObject().put("properties", JSONArray(listOf("volume", "muted")))
        )
        val properties = result.optJSONObject("result") ?: JSONObject()
        return KodiVolume(
            volume = properties.optInt("volume", 0).coerceIn(0, 100),
            muted = properties.optBoolean("muted", false)
        )
    }

    suspend fun playPause(playerId: Int) {
        call("Player.PlayPause", JSONObject().put("playerid", playerId))
    }

    suspend fun stop(playerId: Int) {
        call("Player.Stop", JSONObject().put("playerid", playerId))
    }

    suspend fun next(playerId: Int) {
        call("Player.GoTo", JSONObject().put("playerid", playerId).put("to", "next"))
    }

    suspend fun previous(playerId: Int) {
        call("Player.GoTo", JSONObject().put("playerid", playerId).put("to", "previous"))
    }

    suspend fun seek(playerId: Int, forward: Boolean) {
        call(
            "Player.Seek",
            JSONObject()
                .put("playerid", playerId)
                .put("value", if (forward) "smallforward" else "smallbackward")
        )
    }

    suspend fun setVolume(volume: Int) {
        call("Application.SetVolume", JSONObject().put("volume", volume.coerceIn(0, 100)))
    }

    suspend fun toggleMute() {
        call("Application.SetMute", JSONObject().put("mute", "toggle"))
    }

    suspend fun input(method: String) {
        call(method)
    }

    private suspend fun call(method: String, params: JSONObject? = null): JSONObject {
        if (!settings.configured)
            throw IOException("Kodi is not configured")
        val body = JSONObject()
            .put("jsonrpc", "2.0")
            .put("id", 1)
            .put("method", method)
        params?.let { body.put("params", it) }
        val request = Request.Builder()
            .url(endpoint())
            .post(body.toString().toRequestBody(JSON))
            .apply {
                if (settings.user.isNotBlank())
                    header("Authorization", Credentials.basic(settings.user, settings.password))
            }
            .build()
        return withContext(Dispatchers.IO) {
            client.newCall(request).execute().use { response ->
                if (response.code == 401)
                    throw KodiAuthException()
                if (!response.isSuccessful)
                    throw IOException("HTTP ${response.code}")
                val text = response.body?.string().orEmpty()
                val json = runCatching { JSONObject(text) }.getOrElse {
                    throw IOException("Invalid Kodi response")
                }
                val error = json.optJSONObject("error")
                if (error != null) {
                    throw KodiRemoteException(
                        error.optString("message").ifBlank { "Kodi error" }
                    )
                }
                return@use json
            }
        }
    }

    private fun endpoint(): String {
        val scheme = if (settings.secure) "https" else "http"
        return "$scheme://${settings.host}:${settings.port}/jsonrpc"
    }

    private fun formatTime(value: JSONObject?): String {
        if (value == null)
            return "00:00"
        val hours = value.optInt("hours", 0)
        val minutes = value.optInt("minutes", 0)
        val seconds = value.optInt("seconds", 0)
        return if (hours > 0)
            String.format(Locale.ROOT, "%d:%02d:%02d", hours, minutes, seconds)
        else
            String.format(Locale.ROOT, "%02d:%02d", minutes, seconds)
    }

    private fun JSONObject.valueString(key: String): String {
        val value = opt(key) ?: return ""
        return when (value) {
            is String -> value
            is Number -> value.toString()
            else -> ""
        }
    }

    private fun JSONArray.valueString(index: Int): String {
        val value = opt(index) ?: return ""
        return when (value) {
            is String -> value
            is Number -> value.toString()
            else -> ""
        }
    }

    private companion object {
        val JSON = "application/json; charset=utf-8".toMediaType()
    }
}

/**
 * Accepts a host, an IP address or a full URL, and turns it into Kodi settings.
 * A pasted URL also selects the HTTP or HTTPS scheme.
 */
fun parseKodiSettings(
    host: String,
    portText: String,
    user: String,
    password: String,
    secure: Boolean
): KodiSettings? {
    var value = host.trim()
    if (value.isBlank())
        return null
    var useSecure = secure
    var portFromHost: Int? = null
    if (value.startsWith("http://", ignoreCase = true) ||
        value.startsWith("https://", ignoreCase = true)
    ) {
        val uri = Uri.parse(value)
        useSecure = uri.scheme.equals("https", ignoreCase = true)
        value = uri.host.orEmpty()
        portFromHost = uri.port.takeIf { it in 1..65535 }
    } else if (value.count { it == ':' } == 1) {
        val candidate = value.substringAfter(':')
        val parsedPort = candidate.toIntOrNull()
        if (parsedPort != null) {
            portFromHost = parsedPort.takeIf { it in 1..65535 }
            value = value.substringBefore(':')
        }
    }
    value = value.substringBefore('/').trim()
    if (value.isBlank())
        return null
    val port = portFromHost
        ?: portText.trim().toIntOrNull()?.takeIf { it in 1..65535 }
        ?: if (portText.isBlank()) 8080 else return null
    return KodiSettings(
        host = value,
        port = port,
        user = user.trim(),
        password = password,
        secure = useSecure
    )
}
