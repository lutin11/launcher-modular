package io.github.lutin11.launchermodular

import android.net.Uri
import android.util.Xml
import okhttp3.Credentials
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.xmlpull.v1.XmlPullParser
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.OutputStream
import java.io.StringReader
import java.net.URLEncoder
import java.util.Locale
import java.util.concurrent.TimeUnit
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

enum class FoldersFailure {
    AUTHENTICATION,
    NETWORK,
    HTTP,
    CONFIGURATION,
    PARSE,
    NOT_FOUND
}

data class DavEntry(
    val name: String,
    val path: String,
    val isFolder: Boolean,
    val size: Long = 0
)

data class FoldersResult(
    val entries: List<DavEntry> = emptyList(),
    val failure: FoldersFailure? = null,
    val httpCode: Int = 0
)

data class FoldersTestResult(
    val success: Boolean,
    val failure: FoldersFailure? = null,
    val httpCode: Int = 0
)

data class FolderDownloadResult(
    val success: Boolean,
    val failure: FoldersFailure? = null,
    val httpCode: Int = 0
)

/** A rooted path such as "/", "/Documents" or "/Photos/2026". */
fun normalizeDavPath(rawValue: String): String {
    val parts = ArrayDeque<String>()
    rawValue.replace('\\', '/').split('/').forEach { segment ->
        when {
            segment.isBlank() || segment == "." -> Unit
            segment == ".." -> if (parts.isNotEmpty()) parts.removeLast()
            else -> parts.addLast(segment)
        }
    }
    return "/" + parts.joinToString("/")
}

class NextcloudFoldersClient(
    private val account: NextcloudAccount,
    basePath: String
) {

    private data class HttpResponse(val code: Int, val body: String)

    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .build()

    private val serverBase = account.url.trim()
        .trimEnd('/')
        .substringBefore("/remote.php/")
    private val davRoot =
        "$serverBase/remote.php/dav/files/${encode(account.user)}"
    private val currentBasePath = normalizeDavPath(basePath)

    fun list(path: String): FoldersResult {
        if (!account.configured)
            return FoldersResult(failure = FoldersFailure.CONFIGURATION)
        if (!serverBase.startsWith("http://") && !serverBase.startsWith("https://"))
            return FoldersResult(failure = FoldersFailure.CONFIGURATION)
        val response = try {
            request(
                method = "PROPFIND",
                url = folderUrl(path),
                body = PROPFIND_BODY,
                headers = mapOf(
                    "Depth" to "1",
                    "Content-Type" to "application/xml; charset=utf-8"
                )
            )
        } catch (error: Exception) {
            return FoldersResult(failure = FoldersFailure.NETWORK)
        }
        if (response.code != 207 && response.code != 200)
            return FoldersResult(failure = statusFailure(response.code), httpCode = response.code)
        return try {
            FoldersResult(entries = parseEntries(response.body, path))
        } catch (error: Exception) {
            FoldersResult(failure = FoldersFailure.PARSE)
        }
    }

    fun testConnection(path: String): FoldersTestResult {
        if (!account.configured)
            return FoldersTestResult(false, FoldersFailure.CONFIGURATION)
        if (!serverBase.startsWith("http://") && !serverBase.startsWith("https://"))
            return FoldersTestResult(false, FoldersFailure.CONFIGURATION)
        return try {
            val response = request(
                method = "PROPFIND",
                url = folderUrl(path),
                body = PROPFIND_BODY,
                headers = mapOf(
                    "Depth" to "0",
                    "Content-Type" to "application/xml; charset=utf-8"
                )
            )
            if (response.code == 207 || response.code == 200)
                FoldersTestResult(true)
            else
                FoldersTestResult(false, statusFailure(response.code), response.code)
        } catch (error: Exception) {
            FoldersTestResult(false, FoldersFailure.NETWORK)
        }
    }

    fun downloadTo(entry: DavEntry, output: OutputStream): FolderDownloadResult {
        if (!account.configured)
            return FolderDownloadResult(false, FoldersFailure.CONFIGURATION)
        val request = Request.Builder()
            .url(fileUrl(entry.path))
            .header("Authorization", Credentials.basic(account.user, account.password))
            .header("User-Agent", USER_AGENT)
            .get()
            .build()
        return try {
            client.newCall(request).execute().use { response ->
                if (response.code != 200)
                    return FolderDownloadResult(false, statusFailure(response.code), response.code)
                val body = response.body ?: return FolderDownloadResult(false, FoldersFailure.NETWORK)
                body.byteStream().use { input -> input.copyTo(output) }
                FolderDownloadResult(true)
            }
        } catch (error: Exception) {
            FolderDownloadResult(false, FoldersFailure.NETWORK)
        }
    }

    /**
     * Downloads a folder recursively and writes it as a ZIP archive. The
     * archive contains the folder itself as its root entry, so downloading
     * "Photos" produces "Photos/image.jpg" inside the ZIP.
     */
    fun downloadFolder(folder: DavEntry, target: File): FolderDownloadResult {
        if (!account.configured)
            return FolderDownloadResult(false, FoldersFailure.CONFIGURATION)
        if (!folder.isFolder)
            return FolderDownloadResult(false, FoldersFailure.CONFIGURATION)
        val rootName = safeZipSegment(folder.name).ifBlank { "folder" }
        val temporary = File(target.parentFile, target.name + ".part")
        var fileCount = 0
        var failed = false
        try {
            target.parentFile?.mkdirs()
            ZipOutputStream(BufferedOutputStream(FileOutputStream(temporary))).use { zip ->
                zip.putNextEntry(ZipEntry("$rootName/"))
                zip.closeEntry()
                val visited = mutableSetOf<String>()
                fun addFolder(path: String, prefix: String) {
                    if (failed || !visited.add(path))
                        return
                    if (visited.size > MAX_FOLDER_DIRECTORIES) {
                        failed = true
                        return
                    }
                    val listing = list(path)
                    if (listing.failure != null) {
                        failed = true
                        return
                    }
                    for (child in listing.entries) {
                        if (failed)
                            return
                        if (child.isFolder) {
                            val childPrefix = prefix + safeZipSegment(child.name) + "/"
                            zip.putNextEntry(ZipEntry(childPrefix))
                            zip.closeEntry()
                            addFolder(child.path, childPrefix)
                        } else {
                            if (fileCount >= MAX_FOLDER_FILES) {
                                failed = true
                                return
                            }
                            val entry = prefix + safeZipSegment(
                                child.name.ifBlank { child.path.substringAfterLast('/') }
                            )
                            zip.putNextEntry(ZipEntry(entry))
                            val result = downloadTo(child, zip)
                            zip.closeEntry()
                            if (!result.success) {
                                failed = true
                                return
                            }
                            fileCount++
                        }
                    }
                }
                addFolder(folder.path, "$rootName/")
                if (failed)
                    throw IllegalStateException("Folder download failed")
            }
            if (target.exists() && !target.delete())
                return FolderDownloadResult(false, FoldersFailure.NETWORK)
            if (!temporary.renameTo(target))
                return FolderDownloadResult(false, FoldersFailure.NETWORK)
            return FolderDownloadResult(true)
        } catch (error: Exception) {
            return FolderDownloadResult(false, FoldersFailure.NETWORK)
        } finally {
            if (temporary.exists())
                temporary.delete()
        }
    }

    fun download(entry: DavEntry, target: File): FolderDownloadResult {
        if (!account.configured)
            return FolderDownloadResult(false, FoldersFailure.CONFIGURATION)
        val request = Request.Builder()
            .url(fileUrl(entry.path))
            .header("Authorization", Credentials.basic(account.user, account.password))
            .header("User-Agent", USER_AGENT)
            .get()
            .build()
        return try {
            client.newCall(request).execute().use { response ->
                if (response.code != 200)
                    return FolderDownloadResult(
                        false,
                        statusFailure(response.code),
                        response.code
                    )
                val body = response.body ?: return FolderDownloadResult(
                    false,
                    FoldersFailure.NETWORK
                )
                target.parentFile?.mkdirs()
                val temporary = File(target.parentFile, target.name + ".part")
                body.byteStream().use { input ->
                    temporary.outputStream().use { output -> input.copyTo(output) }
                }
                if (target.exists())
                    target.delete()
                if (!temporary.renameTo(target))
                    return FolderDownloadResult(false, FoldersFailure.NETWORK)
                FolderDownloadResult(true)
            }
        } catch (error: Exception) {
            FolderDownloadResult(false, FoldersFailure.NETWORK)
        }
    }

    private fun parseEntries(xml: String, currentPath: String): List<DavEntry> {
        if (xml.isBlank())
            return emptyList()
        val current = normalizeDavPath(currentPath)
        val marker = "/remote.php/dav/files/${account.user}/"
        val result = mutableListOf<DavEntry>()
        val parser = Xml.newPullParser()
        parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
        parser.setInput(StringReader(xml))
        var event = parser.eventType
        var inResponse = false
        var href = ""
        var collection = false
        var size = 0L
        while (event != XmlPullParser.END_DOCUMENT) {
            val name = parser.name?.substringAfter(':').orEmpty()
            when (event) {
                XmlPullParser.START_TAG -> when (name) {
                    "response" -> {
                        inResponse = true
                        href = ""
                        collection = false
                        size = 0
                    }
                    "href" -> if (inResponse) href = parser.nextText()
                    "collection" -> if (inResponse) collection = true
                    "getcontentlength" -> if (inResponse)
                        size = parser.nextText().toLongOrNull() ?: 0L
                }
                XmlPullParser.END_TAG -> if (name == "response") {
                    if (inResponse && href.isNotBlank()) {
                        val decoded = Uri.decode(href)
                        val relative = if (decoded.contains(marker)) {
                            decoded.substringAfter(marker).trim('/')
                        } else {
                            decoded.trimEnd('/').substringAfterLast('/')
                        }
                        val path = normalizeDavPath("/$relative")
                        val entryName = path.substringAfterLast('/')
                        if (entryName.isNotBlank() && path != current) {
                            result.add(
                                DavEntry(
                                    name = entryName,
                                    path = path,
                                    isFolder = collection,
                                    size = size
                                )
                            )
                        }
                    }
                    inResponse = false
                }
            }
            event = parser.next()
        }
        return result.sortedWith(
            compareBy<DavEntry> { !it.isFolder }
                .thenBy(String.CASE_INSENSITIVE_ORDER) { it.name }
        )
    }

    private fun request(
        method: String,
        url: String,
        body: String? = null,
        headers: Map<String, String> = emptyMap()
    ): HttpResponse {
        val builder = Request.Builder()
            .url(url)
            .header("Authorization", Credentials.basic(account.user, account.password))
            .header("User-Agent", USER_AGENT)
        headers.forEach { (key, value) ->
            if (!key.equals("Content-Type", ignoreCase = true))
                builder.header(key, value)
        }
        val contentType = headers["Content-Type"]?.toMediaTypeOrNull()
        val requestBody = when (method) {
            "GET" -> null
            else -> (body ?: "").toRequestBody(contentType)
        }
        val request = builder.method(method, requestBody).build()
        client.newCall(request).execute().use { response ->
            return HttpResponse(response.code, response.body?.string().orEmpty())
        }
    }

    private fun folderUrl(path: String): String {
        val normalized = normalizeDavPath(path)
        val encoded = normalized.trim('/').split('/')
            .filter { it.isNotEmpty() }
            .joinToString("/") { encode(it) }
        return if (encoded.isEmpty()) "$davRoot/" else "$davRoot/$encoded/"
    }

    private fun fileUrl(path: String): String {
        val normalized = normalizeDavPath(path)
        val encoded = normalized.trim('/').split('/')
            .filter { it.isNotEmpty() }
            .joinToString("/") { encode(it) }
        return if (encoded.isEmpty()) davRoot else "$davRoot/$encoded"
    }

    private fun statusFailure(code: Int): FoldersFailure = when (code) {
        401, 403 -> FoldersFailure.AUTHENTICATION
        404 -> FoldersFailure.NOT_FOUND
        else -> FoldersFailure.HTTP
    }

    private fun encode(segment: String): String =
        URLEncoder.encode(segment, "UTF-8").replace("+", "%20")

    private fun safeZipSegment(value: String): String =
        value.substringAfterLast('/')
            .replace(Regex("[\\\\/:*?\"<>|\u0000-\u001f]"), "-")
            .trim()
            .take(120)

    private companion object {
        const val USER_AGENT = "LauncherModular-Android"
        const val MAX_FOLDER_FILES = 5_000
        const val MAX_FOLDER_DIRECTORIES = 500
        const val PROPFIND_BODY = """<?xml version="1.0" encoding="utf-8" ?>
<d:propfind xmlns:d="DAV:">
  <d:prop>
    <d:resourcetype/>
    <d:getcontentlength/>
  </d:prop>
</d:propfind>"""
    }
}
