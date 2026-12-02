package io.github.lutin11.launchermodular

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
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
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import java.io.File
import java.io.StringReader
import java.net.URI
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class RssFeed(
    val id: String,
    val url: String,
    val title: String = ""
)

data class RssArticle(
    val title: String,
    val link: String,
    val feedTitle: String,
    val date: Long
)

class RssStore(context: Context) {
    private val appContext = context.applicationContext
    private val preferences =
        context.getSharedPreferences("launcher_rss", Context.MODE_PRIVATE)

    fun load(): List<RssFeed> {
        val raw = preferences.getString("feeds", null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            buildList {
                for (index in 0 until array.length()) {
                    val item = array.getJSONObject(index)
                    add(
                        RssFeed(
                            id = item.getString("id"),
                            url = item.getString("url"),
                            title = item.optString("title")
                        )
                    )
                }
            }
        } catch (error: Exception) {
            emptyList()
        }
    }

    fun save(feeds: List<RssFeed>) {
        val array = JSONArray()
        feeds.forEach {
            array.put(
                JSONObject()
                    .put("id", it.id)
                    .put("url", it.url)
                    .put("title", it.title)
            )
        }
        preferences.edit().putString("feeds", array.toString()).apply()
    }

    /**
     * Last fetched articles, or null when the cache does not exist yet or
     * belongs to another list of feeds.
     */
    fun loadArticles(feedUrls: Set<String>): List<RssArticle>? = runCatching<List<RssArticle>?> {
        val file = articlesFile()
        if (!file.exists())
            return@runCatching null
        val root = JSONObject(file.readText(Charsets.UTF_8))
        if (root.optInt("version", 0) != 1)
            return@runCatching null
        val storedFeeds = root.optJSONArray("feeds") ?: return@runCatching null
        val urls = buildSet {
            for (index in 0 until storedFeeds.length())
                add(storedFeeds.optString(index))
        }
        if (urls != feedUrls)
            return@runCatching null
        val array = root.optJSONArray("articles") ?: return@runCatching null
        buildList<RssArticle> {
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                add(
                    RssArticle(
                        title = item.optString("title"),
                        link = item.optString("link"),
                        feedTitle = item.optString("feedTitle"),
                        date = item.optLong("date")
                    )
                )
            }
        }
    }.getOrNull()

    fun saveArticles(feedUrls: Set<String>, articles: List<RssArticle>) {
        runCatching {
            val array = JSONArray()
            articles.forEach {
                array.put(
                    JSONObject()
                        .put("title", it.title)
                        .put("link", it.link)
                        .put("feedTitle", it.feedTitle)
                        .put("date", it.date)
                )
            }
            val root = JSONObject()
                .put("version", 1)
                .put("feeds", JSONArray(feedUrls.toList()))
                .put("articles", array)
            val file = articlesFile()
            val temp = File(file.parentFile ?: appContext.filesDir, "${file.name}.tmp")
            temp.writeText(root.toString(), Charsets.UTF_8)
            if (!temp.renameTo(file)) {
                file.writeText(root.toString(), Charsets.UTF_8)
                temp.delete()
            }
        }
    }

    fun clearArticles() {
        runCatching { articlesFile().delete() }
    }

    private fun articlesFile(): File = File(appContext.filesDir, "rss_articles.json")
}

@Composable
fun RssPage() {
    val context = LocalContext.current
    val store = remember { RssStore(context) }
    val scope = rememberCoroutineScope()
    var feeds by remember { mutableStateOf(store.load()) }
    val cachedArticles = remember(feeds) {
        store.loadArticles(feeds.map { it.url }.toSet())
    }
    var articles by remember { mutableStateOf(cachedArticles ?: emptyList()) }
    // Only wait for a fetch when there is no cached result to show.
    var loading by remember {
        mutableStateOf(feeds.isNotEmpty() && cachedArticles == null)
    }
    var error by remember { mutableStateOf<String?>(null) }
    var showSettings by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var loadRequest by remember { mutableStateOf(0) }

    fun load() {
        if (feeds.isEmpty())
            return
        val requestedFeeds = feeds
        val request = ++loadRequest
        loading = true
        error = null
        message = null
        scope.launch {
            val results = withContext(Dispatchers.IO) {
                val client = OkHttpClient.Builder()
                    .connectTimeout(15, TimeUnit.SECONDS)
                    .readTimeout(20, TimeUnit.SECONDS)
                    .build()
                coroutineScope {
                    requestedFeeds.map { feed ->
                        async { runCatching { fetchArticles(client, feed) } }
                    }.awaitAll()
                }
            }
            if (request != loadRequest)
                return@launch
            loading = false
            val failures = results.count { it.isFailure }
            if (failures < results.size) {
                val loaded = results
                    .flatMap { it.getOrDefault(emptyList()) }
                    .sortedWith(
                        compareByDescending<RssArticle> { it.date }
                            .thenByDescending { it.title }
                    )
                articles = loaded
                withContext(Dispatchers.IO) {
                    store.saveArticles(
                        requestedFeeds.map { it.url }.toSet(),
                        loaded
                    )
                }
            }
            when {
                results.isNotEmpty() && failures == results.size ->
                    error = context.getString(R.string.rss_error)
                failures > 0 ->
                    message = context.getString(R.string.rss_partial_error)
            }
        }
    }

    LaunchedEffect(Unit) {
        if (feeds.isNotEmpty() && cachedArticles == null)
            load()
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.page_rss),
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
                    imageVector = Icons.Default.Add,
                    contentDescription = stringResource(R.string.add_feed),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
            IconButton(onClick = { showSettings = true }) {
                Icon(
                    imageVector = Icons.Default.Settings,
                    contentDescription = stringResource(R.string.feeds),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
        }
        message?.let {
            Text(
                text = it,
                color = MaterialTheme.colorScheme.error,
                fontSize = 12.sp,
                modifier = Modifier.padding(top = 4.dp)
            )
        }
        if (error != null && articles.isNotEmpty()) {
            Text(
                text = error!!,
                color = MaterialTheme.colorScheme.error,
                fontSize = 12.sp,
                modifier = Modifier.padding(top = 4.dp)
            )
        }
        RefreshableBox(
            refreshing = loading && articles.isNotEmpty(),
            onRefresh = { load() },
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
        ) {
            when {
                feeds.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Text(
                            text = stringResource(R.string.no_feeds),
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        Button(onClick = { showSettings = true }) {
                            Text(stringResource(R.string.add_feed))
                        }
                    }
                }
                loading && articles.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) { CircularProgressIndicator() }
                error != null && articles.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(error!!, color = MaterialTheme.colorScheme.error)
                        TextButton(onClick = { load() }) {
                            Text(stringResource(R.string.retry))
                        }
                    }
                }
                articles.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = stringResource(R.string.no_articles),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
                else -> LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(articles.size) { index ->
                        val article = articles[index]
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    val link = article.link
                                    if (link.startsWith("http://") || link.startsWith("https://")) {
                                        try {
                                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link)))
                                        } catch (error: ActivityNotFoundException) {
                                            message = context.getString(R.string.open_link_failed)
                                        }
                                    }
                                }
                                .padding(vertical = 4.dp)
                        ) {
                            Text(
                                text = article.title.ifBlank { article.link },
                                color = MaterialTheme.colorScheme.onBackground,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = article.feedTitle,
                                color = MaterialTheme.colorScheme.primary,
                                fontSize = 11.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }
    }

    if (showSettings) {
        RssSettingsDialog(
            feeds = feeds,
            onSave = { updated ->
                feeds = updated
                store.save(updated)
                showSettings = false
                message = null
                error = null
                if (updated.isEmpty()) {
                    // Discard any fetch still in flight so its articles
                    // cannot repopulate the page of an emptied list.
                    loadRequest++
                    articles = emptyList()
                    loading = false
                    store.clearArticles()
                } else {
                    // Reload even when the content did not change: pressing
                    // Save would otherwise leave the list cleared and the
                    // "no articles" message up (LaunchedEffect not re-fired).
                    load()
                }
            },
            onDismiss = { showSettings = false }
        )
    }
}

@Composable
private fun RssSettingsDialog(
    feeds: List<RssFeed>,
    onSave: (List<RssFeed>) -> Unit,
    onDismiss: () -> Unit
) {
    var current by remember(feeds) { mutableStateOf(feeds) }
    var url by remember { mutableStateOf("") }
    var addError by remember { mutableStateOf<String?>(null) }
    val invalidUrl = stringResource(R.string.feed_url_invalid)
    val duplicateUrl = stringResource(R.string.feed_already_added)
    val focusManager = LocalFocusManager.current

    fun addFeed(): Boolean {
        var value = url.trim()
        if (value.isBlank())
            return false
        if (!value.contains("://"))
            value = "https://$value"
        if (!value.startsWith("http://") && !value.startsWith("https://")) {
            addError = invalidUrl
            return false
        }
        if (current.any { it.url.equals(value, ignoreCase = true) }) {
            addError = duplicateUrl
            return false
        }
        current = current + RssFeed(UUID.randomUUID().toString(), value)
        url = ""
        addError = null
        focusManager.clearFocus()
        return true
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.feeds)) },
        text = {
            Column(
                modifier = Modifier
                    .heightIn(max = 460.dp)
                    .imePadding()
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (current.isEmpty()) {
                    Text(
                        text = stringResource(R.string.no_feeds),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp
                    )
                } else {
                    Text(
                        text = stringResource(R.string.feed_list),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium
                    )
                    current.forEach { feed ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .padding(vertical = 2.dp)
                            ) {
                                Text(
                                    text = feed.title.ifBlank { domainOf(feed.url) },
                                    color = MaterialTheme.colorScheme.onBackground,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Text(
                                    text = feed.url,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    fontSize = 11.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            IconButton(onClick = {
                                current = current.filterNot { it.id == feed.id }
                            }) {
                                Icon(
                                    imageVector = Icons.Default.Delete,
                                    contentDescription = stringResource(R.string.delete),
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }
                    }
                }

                Text(
                    text = stringResource(R.string.add_feed),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier.padding(top = 4.dp)
                )
                Text(
                    text = stringResource(R.string.feed_add_hint),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 11.sp
                )
                OutlinedTextField(
                    value = url,
                    onValueChange = {
                        url = it
                        addError = null
                    },
                    label = { Text(stringResource(R.string.feed_url)) },
                    placeholder = {
                        Text(stringResource(R.string.feed_url_placeholder))
                    },
                    singleLine = true,
                    isError = addError != null,
                    keyboardOptions = KeyboardOptions(
                        keyboardType = KeyboardType.Uri,
                        imeAction = ImeAction.Done
                    ),
                    keyboardActions = KeyboardActions(
                        onDone = { addFeed() }
                    ),
                    modifier = Modifier.fillMaxWidth()
                )
                addError?.let {
                    Text(
                        text = it,
                        color = MaterialTheme.colorScheme.error,
                        fontSize = 11.sp
                    )
                }
                Button(
                    onClick = { addFeed() },
                    enabled = url.isNotBlank(),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text(stringResource(R.string.add))
                }
            }
        },
        confirmButton = {
            TextButton(
                onClick = {
                    if (url.isNotBlank() && !addFeed())
                        return@TextButton
                    onSave(current)
                }
            ) {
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

private fun fetchArticles(client: OkHttpClient, feed: RssFeed): List<RssArticle> {
    val request = Request.Builder()
        .url(feed.url)
        .header("User-Agent", "LauncherModular-Android")
        .build()
    client.newCall(request).execute().use { response ->
        if (!response.isSuccessful)
            throw IllegalStateException("HTTP ${response.code}")
        val body = response.body?.string().orEmpty()
        if (body.length > 2_000_000)
            throw IllegalStateException("Feed too large")
        return parseFeed(body, feed)
    }
}

private fun parseFeed(xml: String, feed: RssFeed): List<RssArticle> {
    val parser = Xml.newPullParser()
    parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
    parser.setInput(StringReader(xml))
    var event = parser.eventType
    var channelTitle = feed.title.ifBlank { domainOf(feed.url) }
    var currentTitle: String? = null
    var currentLink: String? = null
    var currentDate: Long = 0L
    var inItem = false
    var channelDepth = -1
    var itemDepth = -1
    val result = mutableListOf<RssArticle>()

    while (event != XmlPullParser.END_DOCUMENT) {
        val name = parser.name?.substringAfter(':').orEmpty()
        val depth = parser.depth
        when (event) {
            XmlPullParser.START_TAG -> when (name) {
                "channel", "feed" -> if (!inItem && channelDepth < 0)
                    channelDepth = depth
                "item", "entry" -> {
                    inItem = true
                    itemDepth = depth
                    currentTitle = null
                    currentLink = null
                    currentDate = 0L
                }
                "title" -> {
                    if (inItem && depth == itemDepth + 1) {
                        val value = parser.nextText()
                        if (value.isNotBlank())
                            currentTitle = value
                    } else if (!inItem && depth == channelDepth + 1) {
                        val value = parser.nextText()
                        if (value.isNotBlank())
                            channelTitle = value
                    }
                }
                "link" -> if (inItem) {
                    val href = parser.getAttributeValue(null, "href")
                    currentLink = if (!href.isNullOrBlank()) href else parser.nextText()
                }
                "pubDate", "updated", "published", "date" -> if (inItem && depth == itemDepth + 1)
                    currentDate = parseFeedDate(parser.nextText())
            }
            XmlPullParser.END_TAG -> when (name) {
                "item", "entry" -> {
                    if (inItem) {
                        val title = currentTitle.orEmpty()
                        val link = resolveLink(currentLink, feed.url)
                        if (title.isNotBlank() || link.isNotBlank()) {
                            result.add(
                                RssArticle(
                                    title = title,
                                    link = link,
                                    feedTitle = channelTitle,
                                    date = currentDate
                                )
                            )
                        }
                    }
                    inItem = false
                    itemDepth = -1
                }
            }
        }
        event = parser.next()
    }
    return result
}

private fun resolveLink(link: String?, base: String): String {
    if (link.isNullOrBlank())
        return ""
    return if (link.startsWith("http://") || link.startsWith("https://"))
        link
    else
        runCatching { URI(base).resolve(link).toString() }.getOrDefault(link)
}

private fun domainOf(url: String): String =
    runCatching { URI(url).host.orEmpty() }.getOrDefault(url)

private fun parseFeedDate(value: String): Long {
    val formats = listOf(
        "EEE, dd MMM yyyy HH:mm:ss zzz",
        "EEE, dd MMM yyyy HH:mm:ss Z",
        "yyyy-MM-dd'T'HH:mm:ssXXX",
        "yyyy-MM-dd'T'HH:mm:ss.SSSXXX"
    )
    formats.forEach { pattern ->
        val parsed = runCatching {
            java.text.SimpleDateFormat(pattern, java.util.Locale.US)
                .apply { isLenient = true }
                .parse(value)?.time
        }.getOrNull()
        if (parsed != null)
            return parsed
    }
    return 0L
}
