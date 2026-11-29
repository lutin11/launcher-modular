package io.github.lutin11.launchermodular

import android.net.Uri
import android.util.Xml
import org.xmlpull.v1.XmlPullParser
import java.io.StringReader
import java.net.URI
import java.net.URLEncoder
import java.util.concurrent.TimeUnit
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.UUID
import okhttp3.Credentials
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

enum class SyncFailure { AUTHENTICATION, NETWORK, HTTP, CONFIGURATION }

data class ConnectionResult(
    val success: Boolean,
    val failure: SyncFailure? = null,
    val httpCode: Int = 0
)

data class SyncResult(
    val notes: List<Note>,
    val uploaded: Int = 0,
    val downloaded: Int = 0,
    val failure: SyncFailure? = null,
    val httpCode: Int = 0
)

private class SyncException(
    val failure: SyncFailure,
    val httpCode: Int = 0
) : Exception()

/**
 * Minimal Nextcloud Notes synchronisation over WebDAV, mirroring the desktop
 * application: Markdown files in one folder, uploads by title, no remote
 * deletion. The account is used only when the user has configured it.
 */
class NextcloudNotesClient(private val settings: NotesSyncSettings) {

    private data class RemoteFile(
        val name: String,
        val href: String,
        val modifiedAt: Long
    )

    private data class HttpResponse(val code: Int, val body: String)

    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .build()

    private val base = settings.url.trim().trimEnd('/')
    private val folder = sanitizeFolder(settings.folder)
    private val davRoot =
        "$base/remote.php/dav/files/${encode(settings.user)}/"
    private val folderUrl = "$davRoot${encode(folder)}/"

    /**
     * Checks the URL, credentials and folder access without touching the
     * local notes. The folder is created when needed, like a first sync.
     */
    fun testConnection(): ConnectionResult {
        if (!settings.configured)
            return ConnectionResult(false, SyncFailure.CONFIGURATION)
        if (!base.startsWith("http://") && !base.startsWith("https://"))
            return ConnectionResult(false, SyncFailure.CONFIGURATION)
        return try {
            ensureFolder()
            listRemote()
            ConnectionResult(true)
        } catch (error: SyncException) {
            ConnectionResult(false, error.failure, error.httpCode)
        } catch (error: Exception) {
            ConnectionResult(false, SyncFailure.NETWORK)
        }
    }

    fun sync(local: List<Note>): SyncResult {
        if (!settings.configured)
            return SyncResult(local, failure = SyncFailure.CONFIGURATION)
        if (!base.startsWith("http://") && !base.startsWith("https://"))
            return SyncResult(local, failure = SyncFailure.CONFIGURATION)

        var uploaded = 0
        var downloaded = 0
        try {
            ensureFolder()
            val remoteFiles = listRemote()
            val working = local.toMutableList()
            val remoteByName = remoteFiles.associateBy { it.name }

            // Existing remote notes: download when the server is newer,
            // upload local changes otherwise.
            for (index in working.indices) {
                val note = working[index]
                if (note.remoteName.isEmpty())
                    continue
                val remote = remoteByName[note.remoteName]
                if (remote == null) {
                    upload(note, note.remoteName)
                    working[index] = note.copy(updatedAt = System.currentTimeMillis())
                    uploaded++
                    continue
                }
                when {
                    remote.modifiedAt > note.updatedAt + 1000L -> {
                        val body = download(remote)
                        working[index] = note.copy(
                            title = titleFromFile(remote.name),
                            body = body,
                            remoteName = remote.name,
                            updatedAt = remote.modifiedAt
                        )
                        downloaded++
                    }
                    note.updatedAt > remote.modifiedAt + 1000L -> {
                        upload(note, remote.name)
                        working[index] = note.copy(updatedAt = System.currentTimeMillis())
                        uploaded++
                    }
                }
            }

            // Notes that exist only locally: create their Markdown file.
            val usedNames = remoteByName.keys.toMutableSet()
            for (index in working.indices) {
                val note = working[index]
                if (note.remoteName.isNotEmpty())
                    continue
                val name = uniqueFileName(note.title, usedNames)
                upload(note, name)
                working[index] = note.copy(
                    remoteName = name,
                    updatedAt = System.currentTimeMillis()
                )
                usedNames.add(name)
                uploaded++
            }

            // Markdown files that exist only on the server.
            for (remote in remoteByName.values) {
                if (working.any { it.remoteName == remote.name })
                    continue
                val body = download(remote)
                working.add(
                    Note(
                        id = UUID.randomUUID().toString(),
                        title = titleFromFile(remote.name),
                        body = body,
                        updatedAt = remote.modifiedAt,
                        remoteName = remote.name
                    )
                )
                downloaded++
            }

            return SyncResult(working, uploaded, downloaded)
        } catch (error: SyncException) {
            return SyncResult(local, failure = error.failure, httpCode = error.httpCode)
        } catch (error: Exception) {
            return SyncResult(local, failure = SyncFailure.NETWORK)
        }
    }

    /**
     * Deletes the remote Markdown file of a note. A missing file is treated
     * as already deleted, so the local copy can be removed safely.
     */
    fun delete(note: Note): ConnectionResult {
        if (!settings.configured)
            return ConnectionResult(false, SyncFailure.CONFIGURATION)
        if (!base.startsWith("http://") && !base.startsWith("https://"))
            return ConnectionResult(false, SyncFailure.CONFIGURATION)
        if (note.remoteName.isBlank())
            return ConnectionResult(true)
        return try {
            val response = request("DELETE", folderUrl + encode(note.remoteName))
            if (response.code == 200 || response.code == 204 || response.code == 404) {
                ConnectionResult(true)
            } else {
                ConnectionResult(
                    false,
                    if (response.code == 401 || response.code == 403)
                        SyncFailure.AUTHENTICATION
                    else
                        SyncFailure.HTTP,
                    response.code
                )
            }
        } catch (error: SyncException) {
            ConnectionResult(false, error.failure, error.httpCode)
        } catch (error: Exception) {
            ConnectionResult(false, SyncFailure.NETWORK)
        }
    }

    private fun ensureFolder() {
        val url = "$davRoot${encode(folder)}"
        repeat(3) { attempt ->
            val response = request("MKCOL", url)
            if (response.code == 423 && attempt < 2) {
                Thread.sleep(1500)
                return@repeat
            }
            if (response.code == 201 || response.code == 200 || response.code == 405)
                return
            fail(response.code)
        }
        throw SyncException(SyncFailure.HTTP)
    }

    private fun listRemote(): List<RemoteFile> {
        val body = """
            <?xml version="1.0" encoding="utf-8" ?>
            <d:propfind xmlns:d="DAV:">
              <d:prop>
                <d:resourcetype/>
                <d:getlastmodified/>
                <d:getcontentlength/>
              </d:prop>
            </d:propfind>
        """.trimIndent()
        val response = request(
            "PROPFIND", folderUrl, body,
            mapOf("Depth" to "1", "Content-Type" to "application/xml; charset=utf-8")
        )
        if (response.code != 207 && response.code != 200)
            fail(response.code)
        return parseRemoteFiles(response.body)
    }

    private fun parseRemoteFiles(xml: String): List<RemoteFile> {
        if (xml.isBlank())
            return emptyList()
        val result = mutableListOf<RemoteFile>()
        try {
            val parser = Xml.newPullParser()
            parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
            parser.setInput(StringReader(xml))
            var event = parser.eventType
            var inResponse = false
            var href = ""
            var modifiedAt = 0L
            var collection = false
            while (event != XmlPullParser.END_DOCUMENT) {
                val name = parser.name?.substringAfter(':').orEmpty()
                when (event) {
                    XmlPullParser.START_TAG -> when (name) {
                        "response" -> {
                            inResponse = true
                            href = ""
                            modifiedAt = 0L
                            collection = false
                        }
                        "href" -> if (inResponse) href = parser.nextText()
                        "getlastmodified" -> if (inResponse)
                            modifiedAt = parseDavDate(parser.nextText())
                        "collection" -> if (inResponse) collection = true
                    }
                    XmlPullParser.END_TAG -> if (name == "response") {
                        if (inResponse && !collection && href.isNotBlank()) {
                            val decoded = Uri.decode(href)
                            val fileName = decoded.trimEnd('/').substringAfterLast('/')
                            if (fileName.endsWith(".md", ignoreCase = true)) {
                                result.add(
                                    RemoteFile(
                                        name = fileName,
                                        href = resolveHref(href),
                                        modifiedAt = modifiedAt
                                    )
                                )
                            }
                        }
                        inResponse = false
                    }
                }
                event = parser.next()
            }
        } catch (error: Exception) {
            throw SyncException(SyncFailure.HTTP)
        }
        return result
    }

    private fun download(file: RemoteFile): String {
        val response = request("GET", file.href)
        if (response.code != 200)
            fail(response.code)
        return response.body
    }

    private fun upload(note: Note, name: String) {
        val body = note.body
        val url = folderUrl + encode(name)
        repeat(3) { attempt ->
            val response = request(
                "PUT", url, body,
                mapOf("Content-Type" to "text/markdown; charset=utf-8")
            )
            if (response.code == 423 && attempt < 2) {
                Thread.sleep(1500)
                return@repeat
            }
            if (response.code == 201 || response.code == 204 || response.code == 200)
                return
            fail(response.code)
        }
        throw SyncException(SyncFailure.HTTP)
    }

    private fun request(
        method: String,
        url: String,
        body: String? = null,
        headers: Map<String, String> = emptyMap()
    ): HttpResponse {
        val builder = Request.Builder()
            .url(url)
            .header("Authorization", Credentials.basic(settings.user, settings.password))
            .header("User-Agent", "LauncherModular-Android")
        headers.forEach { (key, value) ->
            if (!key.equals("Content-Type", ignoreCase = true))
                builder.header(key, value)
        }
        val contentType = headers["Content-Type"]?.toMediaTypeOrNull()
        val requestBody = when (method) {
            "GET" -> null
            "MKCOL" -> ByteArray(0).toRequestBody(null)
            else -> (body ?: "").toRequestBody(contentType)
        }
        val request = builder.method(method, requestBody).build()
        client.newCall(request).execute().use { response ->
            return HttpResponse(response.code, response.body?.string().orEmpty())
        }
    }

    private fun fail(code: Int): Nothing {
        val failure = when (code) {
            401, 403 -> SyncFailure.AUTHENTICATION
            else -> SyncFailure.HTTP
        }
        throw SyncException(failure, code)
    }

    private fun resolveHref(href: String): String =
        if (href.startsWith("http://") || href.startsWith("https://")) href
        else runCatching { URI("$base/").resolve(href).toString() }.getOrDefault(href)

    private fun uniqueFileName(title: String, used: Set<String>): String {
        val stem = sanitizeName(title).ifBlank { "Note" }
        var candidate = "$stem.md"
        var index = 2
        while (used.any { it.equals(candidate, ignoreCase = true) }) {
            candidate = "$stem ($index).md"
            index++
        }
        return candidate
    }

    private fun sanitizeName(rawValue: String): String {
        var value = rawValue.replace(Regex("[\\\\/:*?\"<>|]"), "-")
            .replace(Regex("[\\u0000-\\u001f]"), "")
            .replace(Regex("\\s+"), " ")
            .trim()
            .trimStart('.')
        if (value.length > 80)
            value = value.substring(0, 80).trim()
        value = value.replace(Regex("\\.md$", RegexOption.IGNORE_CASE), "")
        return value
    }

    private fun sanitizeFolder(rawValue: String): String {
        var value = sanitizeName(rawValue)
        if (value.length > 60)
            value = value.substring(0, 60).trim()
        return value.ifBlank { "Notes" }
    }

    private fun titleFromFile(name: String): String =
        name.replace(Regex("\\.md$", RegexOption.IGNORE_CASE), "")
            .replace(Regex(" \\(\\d+\\)$"), "")

    private fun parseDavDate(value: String): Long = runCatching {
        SimpleDateFormat("EEE, dd MMM yyyy HH:mm:ss zzz", Locale.US)
            .parse(value)?.time ?: 0L
    }.getOrDefault(0L)

    private fun encode(segment: String): String =
        URLEncoder.encode(segment, "UTF-8").replace("+", "%20")
}
