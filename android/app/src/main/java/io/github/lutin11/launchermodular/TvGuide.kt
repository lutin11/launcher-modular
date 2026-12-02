package io.github.lutin11.launchermodular

import android.content.Context
import android.util.Xml
import java.io.BufferedInputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.FilterInputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStreamWriter
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.concurrent.TimeUnit
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream
import java.util.zip.ZipInputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlSerializer

data class TvChannel(
    val id: String,
    val name: String
)

data class TvProgramme(
    val channelId: String,
    val title: String,
    val subtitle: String,
    val description: String,
    val category: String,
    val start: Long,
    val stop: Long,
    val eventId: String = "",
    val dvrState: String = "",
    val dvrUuid: String = ""
)

data class TvGuideSettings(
    val sourceUrl: String,
    val selectedChannelIds: Set<String>
)

/**
 * Shared preferences and JSON caches for the TV guide. The downloaded source is
 * kept on disk so channels and programmes can be parsed again without another
 * network request.
 */
class TvGuideStore(context: Context) {

    private val appContext = context.applicationContext
    private val preferences =
        appContext.getSharedPreferences("launcher_tv", Context.MODE_PRIVATE)

    fun loadSettings(): TvGuideSettings = TvGuideSettings(
        sourceUrl = preferences.getString(KEY_SOURCE, "").orEmpty(),
        selectedChannelIds = loadSelected()
    )

    fun saveSettings(settings: TvGuideSettings) {
        preferences.edit()
            .putString(KEY_SOURCE, settings.sourceUrl)
            .putString(KEY_SELECTED, JSONArray(settings.selectedChannelIds.toList()).toString())
            .apply()
    }

    fun rawFile(): File = File(appContext.filesDir, "tvguide_source.dat")

    fun rawSourceUrl(): String = preferences.getString(KEY_RAW_URL, "").orEmpty()

    fun hasRawSource(url: String): Boolean =
        url.isNotBlank() && rawSourceUrl() == url && rawFile().isFile()

    fun markRawSource(url: String) {
        preferences.edit()
            .putString(KEY_RAW_URL, url)
            .remove(KEY_RAW_CHANNELS)
            .apply()
    }

    fun clearRawSource() {
        runCatching { rawFile().delete() }
        preferences.edit()
            .remove(KEY_RAW_URL)
            .remove(KEY_RAW_CHANNELS)
            .apply()
    }

    /**
     * Channels kept in the cached source once it has been pruned to the
     * selection (null while the cache still holds the complete download).
     */
    fun rawKeptChannels(): Set<String>? = try {
        val raw = preferences.getString(KEY_RAW_CHANNELS, null) ?: return null
        val array = JSONArray(raw)
        buildSet {
            for (index in 0 until array.length()) {
                val value = array.optString(index)
                if (value.isNotBlank())
                    add(value)
            }
        }
    } catch (error: Exception) {
        null
    }

    fun markRawKept(channels: Set<String>) {
        preferences.edit()
            .putString(KEY_RAW_CHANNELS, JSONArray(channels.toList()).toString())
            .apply()
    }

    fun lastFetchedAt(): Long = preferences.getLong(KEY_FETCHED_AT, 0L)

    fun saveChannels(sourceUrl: String, channels: List<TvChannel>) {
        val array = JSONArray()
        channels.forEach { channel ->
            array.put(
                JSONObject()
                    .put("id", channel.id)
                    .put("name", channel.name)
            )
        }
        writeJson(channelsFile(), JSONObject()
            .put("source", sourceUrl)
            .put("channels", array))
    }

    fun loadChannels(): List<TvChannel> = try {
        val root = JSONObject(channelsFile().readText())
        val array = root.optJSONArray("channels") ?: JSONArray()
        buildList {
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val id = item.optString("id")
                if (id.isBlank())
                    continue
                add(TvChannel(id, item.optString("name").ifBlank { id }))
            }
        }
    } catch (error: Exception) {
        emptyList()
    }

    fun channelsSourceUrl(): String = try {
        JSONObject(channelsFile().readText()).optString("source")
    } catch (error: Exception) {
        ""
    }

    fun saveProgrammes(programmes: List<TvProgramme>, fetchedAt: Long) {
        val array = JSONArray()
        programmes.forEach { programme ->
            array.put(
                JSONObject()
                    .put("c", programme.channelId)
                    .put("t", programme.title)
                    .put("s", programme.subtitle)
                    .put("d", programme.description)
                    .put("g", programme.category)
                    .put("a", programme.start)
                    .put("b", programme.stop)
            )
        }
        writeJson(programmesFile(), JSONObject()
            .put("fetchedAt", fetchedAt)
            .put("programmes", array))
        preferences.edit().putLong(KEY_FETCHED_AT, fetchedAt).apply()
    }

    fun loadProgrammes(): List<TvProgramme> = try {
        val root = JSONObject(programmesFile().readText())
        val array = root.optJSONArray("programmes") ?: JSONArray()
        buildList {
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val channelId = item.optString("c")
                val title = item.optString("t")
                val start = item.optLong("a")
                val stop = item.optLong("b")
                if (channelId.isBlank() || title.isBlank() || start <= 0L || stop <= start)
                    continue
                add(
                    TvProgramme(
                        channelId = channelId,
                        title = title,
                        subtitle = item.optString("s"),
                        description = item.optString("d"),
                        category = item.optString("g"),
                        start = start,
                        stop = stop
                    )
                )
            }
        }
    } catch (error: Exception) {
        emptyList()
    }

    fun clearProgrammes() {
        runCatching { programmesFile().delete() }
        preferences.edit().remove(KEY_FETCHED_AT).apply()
    }

    private fun channelsFile(): File = File(appContext.filesDir, "tvguide_channels.json")

    private fun programmesFile(): File = File(appContext.filesDir, "tvguide_programmes.json")

    private fun loadSelected(): Set<String> = try {
        val raw = preferences.getString(KEY_SELECTED, null) ?: return emptySet()
        val array = JSONArray(raw)
        buildSet {
            for (index in 0 until array.length()) {
                val value = array.optString(index)
                if (value.isNotBlank())
                    add(value)
            }
        }
    } catch (error: Exception) {
        emptySet()
    }

    private fun writeJson(file: File, json: JSONObject) {
        val temporary = File(file.parentFile, "${file.name}.tmp")
        temporary.writeText(json.toString())
        if (!temporary.renameTo(file)) {
            file.writeText(json.toString())
            temporary.delete()
        }
    }

    private companion object {
        const val KEY_SOURCE = "source_url"
        const val KEY_SELECTED = "selected_channels"
        const val KEY_RAW_URL = "raw_source_url"
        const val KEY_RAW_CHANNELS = "raw_channels"
        const val KEY_FETCHED_AT = "fetched_at"
    }
}

object TvSources {

    // XMLTV.fr covers French channels. The Freeview EPG is a plain XML file;
    // the US guide is a much larger XML document served by the same IPTV index
    // that lists the channels.
    private val defaults = mapOf(
        "FR" to "https://xmltvfr.fr/xmltv/xmltv_fr.zip",
        "GB" to "https://raw.githubusercontent.com/dp247/Freeview-EPG/master/epg.xml",
        "US" to "https://epg.kanya.io/us/guide.xml"
    )

    fun defaultFor(countryCode: String): String? =
        defaults[countryCode.uppercase(Locale.ROOT)]

    fun detectedCountry(context: Context): String {
        val locales = context.resources.configuration.locales
        val code = if (locales.isEmpty) "" else locales[0].country
        return if (code.isBlank()) Locale.getDefault().country.uppercase(Locale.ROOT)
        else code.uppercase(Locale.ROOT)
    }

    fun countryName(context: Context, code: String): String {
        if (code.isBlank())
            return context.getString(R.string.tv_unknown_country)
        val name = Locale("", code).displayCountry
        return name.ifBlank { code }
    }
}

/**
 * Downloads an XMLTV source and parses it as a stream. ZIP and GZIP archives are
 * detected from their magic bytes, so a URL does not have to end with .zip.
 */
class TvGuideRepository(context: Context) {

    private val store = TvGuideStore(context)
    private val client = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(120, TimeUnit.SECONDS)
        .callTimeout(180, TimeUnit.SECONDS)
        .build()

    suspend fun downloadChannels(url: String): List<TvChannel> = withContext(Dispatchers.IO) {
        download(url)
        val channels = parseChannels(store.rawFile())
        if (channels.isEmpty())
            throw IOException("No channel")
        store.saveChannels(url, channels)
        channels
    }

    suspend fun refresh(
        url: String,
        selectedChannelIds: Set<String>,
        forceDownload: Boolean
    ): List<TvProgramme> = withContext(Dispatchers.IO) {
        val selected = selectedChannelIds
        var needed = forceDownload || !store.hasRawSource(url)
        if (!needed) {
            // A cache pruned to an earlier selection cannot answer for a
            // channel it does not contain: fetch the complete source again.
            val kept = store.rawKeptChannels()
            if (kept != null && selected.isNotEmpty() &&
                !selected.all { it in kept }
            )
                needed = true
        }
        if (needed)
            download(url)
        if (selected.isEmpty())
            return@withContext emptyList()
        val now = System.currentTimeMillis()
        val from = now - TimeUnit.DAYS.toMillis(1)
        val to = now + TimeUnit.DAYS.toMillis(4)
        val programmes = parseProgrammes(store.rawFile(), selected, from, to)
        store.saveProgrammes(programmes, System.currentTimeMillis())
        // Keep only the selected channels in the cached file from now on.
        pruneCache(selected)
        programmes
    }

    /**
     * Rewrites the cached source so it only holds the selected channels (all
     * their programmes, whatever the time), then remembers that set. This is
     * the "reduce the received file" step: a complete download is dropped to
     * the size of the user's selection. Returns null when nothing was pruned
     * (no cache, already trimmed to exactly these channels, or the reduced
     * file could not be written and verified). Only elements the app actually
     * reads are kept (channel id and name, programme times, title, subtitle,
     * description, category); icons and other metadata are dropped.
     */
    suspend fun pruneCache(selectedChannelIds: Set<String>): Long? = withContext(Dispatchers.IO) {
        val file = store.rawFile()
        if (selectedChannelIds.isEmpty() || !file.isFile)
            return@withContext null
        if (store.rawKeptChannels() == selectedChannelIds)
            return@withContext null
        val before = file.length()
        val temporary = File(file.parentFile, "tvguide_prune.tmp")
        try {
            val written = pruneTo(file, selectedChannelIds, temporary)
            if (written == 0L)
                return@withContext null
            // Only replace the cache once the reduced file reads back.
            if (parseChannels(temporary).isEmpty())
                return@withContext null
            if (!temporary.renameTo(file))
                return@withContext null
            store.markRawKept(selectedChannelIds)
            (before - file.length()).coerceAtLeast(0L)
        } catch (error: Exception) {
            null
        } finally {
            temporary.delete()
        }
    }

    // Streams a reduced XMLTV (selected channels and their programmes, on the
    // full time range) to `target`. Returns how many programmes were written.
    private fun pruneTo(
        source: File,
        selected: Set<String>,
        target: File
    ): Long {
        var programmes = 0L
        var tvOpen = false
        val serializer = Xml.newSerializer()
        val output = OutputStreamWriter(
            GZIPOutputStream(FileOutputStream(target), 8192),
            Charsets.UTF_8
        )
        output.use { writer ->
            serializer.setOutput(writer)
            serializer.startDocument("UTF-8", true)
            val parser = newParser(openSource(source))
            var event = parser.eventType
            while (event != XmlPullParser.END_DOCUMENT) {
                if (event == XmlPullParser.START_TAG) {
                    when (localName(parser)) {
                        "channel" -> readChannel(parser)?.let { channel ->
                            if (channel.id in selected) {
                                if (!tvOpen) {
                                    serializer.startTag(null, "tv")
                                    tvOpen = true
                                }
                                serializer.startTag(null, "channel")
                                serializer.attribute(null, "id", channel.id)
                                serializer.startTag(null, "display-name")
                                serializer.text(channel.name)
                                serializer.endTag(null, "display-name")
                                serializer.endTag(null, "channel")
                            }
                        }
                        "programme" -> readPruneProgramme(parser, selected)?.let { programme ->
                            if (!tvOpen) {
                                serializer.startTag(null, "tv")
                                tvOpen = true
                            }
                            serializer.startTag(null, "programme")
                            serializer.attribute(null, "channel", programme.channelId)
                            serializer.attribute(null, "start", formatXmltvDate(programme.start))
                            serializer.attribute(null, "stop", formatXmltvDate(programme.stop))
                            writeTextElement(serializer, "title", programme.title)
                            writeTextElement(serializer, "sub-title", programme.subtitle)
                            writeTextElement(serializer, "desc", programme.description)
                            writeTextElement(serializer, "category", programme.category)
                            serializer.endTag(null, "programme")
                            programmes++
                        }
                    }
                }
                event = parser.next()
            }
            if (tvOpen)
                serializer.endTag(null, "tv")
            serializer.endDocument()
        }
        return programmes
    }

    // Reads one <programme> fully (the caller's parser must stay aligned),
    // keeping only what the app uses; null when unselected or unusable.
    private class PrunedProgramme(
        val channelId: String,
        val start: Long,
        val stop: Long,
        val title: String,
        val subtitle: String,
        val description: String,
        val category: String
    )

    private fun readPruneProgramme(
        parser: XmlPullParser,
        selected: Set<String>
    ): PrunedProgramme? {
        val channelId = parser.getAttributeValue(null, "channel").orEmpty()
        var start = parseXmltvDate(parser.getAttributeValue(null, "start"))
        var stop = parseXmltvDate(parser.getAttributeValue(null, "stop"))
        if (stop <= start)
            stop = start + TimeUnit.MINUTES.toMillis(30)
        val keep = channelId in selected && start > 0L
        var title = ""
        var subtitle = ""
        var description = ""
        var category = ""
        val depth = parser.depth
        var event = parser.next()
        while (event != XmlPullParser.END_DOCUMENT) {
            if (event == XmlPullParser.END_TAG &&
                parser.depth == depth &&
                localName(parser) == "programme"
            )
                break
            if (event == XmlPullParser.START_TAG && keep) {
                when (localName(parser)) {
                    "title" -> {
                        val value = parser.nextText().trim()
                        if (value.isNotBlank() && title.isBlank())
                            title = value
                    }
                    "sub-title" -> {
                        val value = parser.nextText().trim()
                        if (value.isNotBlank() && subtitle.isBlank())
                            subtitle = value
                    }
                    "desc" -> {
                        val value = parser.nextText().trim()
                        if (value.isNotBlank() && description.isBlank())
                            description = value.take(600)
                    }
                    "category" -> {
                        val value = parser.nextText().trim()
                        if (value.isNotBlank() && category.isBlank())
                            category = value
                    }
                }
            }
            event = parser.next()
        }
        if (!keep || title.isBlank() || stop <= start)
            return null
        return PrunedProgramme(
            channelId = channelId,
            start = start,
            stop = stop,
            title = title,
            subtitle = subtitle,
            description = description,
            category = category
        )
    }

    private fun writeTextElement(
        serializer: XmlSerializer,
        name: String,
        value: String
    ) {
        if (value.isBlank())
            return
        serializer.startTag(null, name)
        serializer.text(value)
        serializer.endTag(null, name)
    }

    private fun formatXmltvDate(epochMillis: Long): String =
        Instant.ofEpochMilli(epochMillis)
            .atZone(ZoneId.systemDefault())
            .format(DATE_OUTPUT_PATTERN)

    private fun download(url: String) {
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", "LauncherModular-Android")
            .build()
        val temporary = File(store.rawFile().parentFile, "tvguide_source.tmp")
        try {
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful)
                    throw IOException("HTTP ${response.code}")
                val body = response.body ?: throw IOException("Empty response")
                val contentLength = body.contentLength()
                if (contentLength > MAX_DOWNLOAD_BYTES)
                    throw IOException("Source too large")
                body.byteStream().use { input ->
                    FileOutputStream(temporary).use { output ->
                        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                        var total = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0)
                                break
                            total += read
                            if (total > MAX_DOWNLOAD_BYTES)
                                throw IOException("Source too large")
                            output.write(buffer, 0, read)
                        }
                    }
                }
            }
            if (temporary.length() == 0L)
                throw IOException("Empty source")
            if (looksLikeHtml(temporary))
                throw IOException("Not XMLTV")
            val target = store.rawFile()
            if (target.exists() && !target.delete())
                throw IOException("Cannot replace the cached source")
            if (!temporary.renameTo(target))
                throw IOException("Cannot store the source")
            store.markRawSource(url)
        } finally {
            temporary.delete()
        }
    }

    private fun looksLikeHtml(file: File): Boolean {
        FileInputStream(file).use { input ->
            val buffer = ByteArray(512)
            val read = input.read(buffer)
            if (read <= 0)
                return false
            val start = String(buffer, 0, read, Charsets.UTF_8)
                .trimStart()
                .lowercase(Locale.ROOT)
            return start.startsWith("<!doctype html") || start.startsWith("<html")
        }
    }

    private fun parseChannels(file: File): List<TvChannel> {
        val channels = mutableListOf<TvChannel>()
        openSource(file).use { input ->
            val parser = newParser(input)
            var event = parser.eventType
            while (event != XmlPullParser.END_DOCUMENT) {
                if (event == XmlPullParser.START_TAG) {
                    when (localName(parser)) {
                        "channel" -> readChannel(parser)?.let { channel ->
                            if (channels.none { it.id == channel.id })
                                channels.add(channel)
                        }
                        "programme" -> return channels
                    }
                }
                event = parser.next()
            }
        }
        return channels
    }

    private fun readChannel(parser: XmlPullParser): TvChannel? {
        val depth = parser.depth
        val id = parser.getAttributeValue(null, "id").orEmpty()
        var name = ""
        var event = parser.next()
        while (event != XmlPullParser.END_DOCUMENT) {
            if (event == XmlPullParser.END_TAG &&
                parser.depth == depth &&
                localName(parser) == "channel"
            )
                break
            if (event == XmlPullParser.START_TAG && localName(parser) == "display-name" && name.isBlank()) {
                name = parser.nextText().trim()
            }
            event = parser.next()
        }
        if (id.isBlank())
            return null
        return TvChannel(id, name.ifBlank { id })
    }

    private fun parseProgrammes(
        file: File,
        selected: Set<String>,
        from: Long,
        to: Long
    ): List<TvProgramme> {
        val programmes = mutableListOf<TvProgramme>()
        openSource(file).use { input ->
            val parser = newParser(input)
            var event = parser.eventType
            var collecting = false
            var channelId = ""
            var title = ""
            var subtitle = ""
            var description = ""
            var category = ""
            var start = 0L
            var stop = 0L

            while (event != XmlPullParser.END_DOCUMENT) {
                when (event) {
                    XmlPullParser.START_TAG -> when (localName(parser)) {
                        "programme" -> {
                            channelId = parser.getAttributeValue(null, "channel").orEmpty()
                            start = parseXmltvDate(parser.getAttributeValue(null, "start"))
                            stop = parseXmltvDate(parser.getAttributeValue(null, "stop"))
                            if (stop <= start)
                                stop = start + TimeUnit.MINUTES.toMillis(30)
                            collecting = channelId in selected &&
                                start > 0L &&
                                start < to &&
                                stop > from
                            title = ""
                            subtitle = ""
                            description = ""
                            category = ""
                        }
                        "title" -> if (collecting) {
                            val value = parser.nextText().trim()
                            if (value.isNotBlank() && title.isBlank())
                                title = value
                        }
                        "sub-title" -> if (collecting) {
                            val value = parser.nextText().trim()
                            if (value.isNotBlank() && subtitle.isBlank())
                                subtitle = value
                        }
                        "desc" -> if (collecting) {
                            val value = parser.nextText().trim()
                            if (value.isNotBlank() && description.isBlank())
                                description = value.take(600)
                        }
                        "category" -> if (collecting) {
                            val value = parser.nextText().trim()
                            if (value.isNotBlank() && category.isBlank())
                                category = value
                        }
                    }
                    XmlPullParser.END_TAG -> if (localName(parser) == "programme") {
                        if (collecting && title.isNotBlank() && stop > start) {
                            programmes.add(
                                TvProgramme(
                                    channelId = channelId,
                                    title = title,
                                    subtitle = subtitle,
                                    description = description,
                                    category = category,
                                    start = start,
                                    stop = stop
                                )
                            )
                        }
                        collecting = false
                    }
                }
                event = parser.next()
            }
        }
        return programmes
    }

    private fun openSource(file: File): InputStream {
        val header = ByteArray(4)
        FileInputStream(file).use { input ->
            if (input.read(header) != header.size)
                throw IOException("Short source")
        }
        val raw = FileInputStream(file)
        val stream: InputStream = when {
            header[0] == 0x50.toByte() && header[1] == 0x4B.toByte() ->
                openZip(raw)
            header[0] == 0x1F.toByte() && header[1] == 0x8B.toByte() ->
                GZIPInputStream(BufferedInputStream(raw))
            else -> BufferedInputStream(raw)
        }
        return LimitedInputStream(stream, MAX_XML_BYTES)
    }

    private fun openZip(raw: FileInputStream): InputStream {
        val zip = ZipInputStream(BufferedInputStream(raw))
        var entry = zip.nextEntry
        while (entry != null) {
            if (!entry.isDirectory && entry.name.endsWith(".xml", ignoreCase = true)) {
                if (entry.size > MAX_XML_BYTES)
                    throw IOException("XML too large")
                return zip
            }
            entry = zip.nextEntry
        }
        zip.close()
        throw IOException("No XML entry in the archive")
    }

    private fun newParser(input: InputStream): XmlPullParser {
        val parser = Xml.newPullParser()
        parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
        parser.setInput(input, null)
        return parser
    }

    private fun localName(parser: XmlPullParser): String =
        parser.name?.substringAfter(':').orEmpty()

    private fun parseXmltvDate(value: String?): Long {
        if (value.isNullOrBlank())
            return 0L
        val match = DATE_PATTERN.find(value.trim()) ?: return 0L
        val digits = match.groupValues[1]
        if (digits.length < 14)
            return 0L
        val local = runCatching {
            LocalDateTime.of(
                digits.substring(0, 4).toInt(),
                digits.substring(4, 6).toInt(),
                digits.substring(6, 8).toInt(),
                digits.substring(8, 10).toInt(),
                digits.substring(10, 12).toInt(),
                digits.substring(12, 14).toInt()
            )
        }.getOrNull() ?: return 0L
        val offsetText = match.groupValues[2]
        val zone = if (offsetText.isBlank()) {
            ZoneId.systemDefault()
        } else {
            val sign = if (offsetText.startsWith("-")) -1 else 1
            val hours = offsetText.substring(1, 3).toIntOrNull() ?: 0
            val minutes = offsetText.substring(3, 5).toIntOrNull() ?: 0
            ZoneOffset.ofTotalSeconds(sign * (hours * 3600 + minutes * 60))
        }
        return runCatching { local.atZone(zone).toInstant().toEpochMilli() }.getOrDefault(0L)
    }

    private class LimitedInputStream(
        input: InputStream,
        private val limit: Long
    ) : FilterInputStream(input) {

        private var read = 0L

        override fun read(): Int {
            val value = super.read()
            if (value >= 0)
                count(1)
            return value
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            val value = super.read(buffer, offset, length)
            if (value > 0)
                count(value.toLong())
            return value
        }

        private fun count(amount: Long) {
            read += amount
            if (read > limit)
                throw IOException("Source too large")
        }
    }

    private companion object {
        const val MAX_DOWNLOAD_BYTES = 150L * 1024 * 1024
        const val MAX_XML_BYTES = 350L * 1024 * 1024
        val DATE_PATTERN = Regex("""(\d{14})\s*([+-]\d{4})?""")
        val DATE_OUTPUT_PATTERN = DateTimeFormatter.ofPattern("yyyyMMddHHmmss Z")
    }
}
