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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import java.io.StringReader
import java.net.URI
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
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
}

@Composable
fun RssPage() {
    val context = LocalContext.current
    val store = remember { RssStore(context) }
    val scope = rememberCoroutineScope()
    var feeds by remember { mutableStateOf(store.load()) }
    var articles by remember { mutableStateOf<List<RssArticle>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var showSettings by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }

    fun load() {
        if (feeds.isEmpty())
            return
        scope.launch {
            loading = true
            error = null
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    val client = OkHttpClient.Builder()
                        .connectTimeout(15, TimeUnit.SECONDS)
                        .readTimeout(20, TimeUnit.SECONDS)
                        .build()
                    val all = mutableListOf<RssArticle>()
                    feeds.forEach { feed ->
                        all.addAll(fetchArticles(client, feed))
                    }
                    all.sortedWith(
                        compareByDescending<RssArticle> { it.date }
                            .thenByDescending { it.title }
                    )
                }
            }
            loading = false
            result.onSuccess { articles = it }
                .onFailure { error = context.getString(R.string.rss_error) }
        }
    }

    LaunchedEffect(feeds) {
        if (feeds.isNotEmpty())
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
        when {
            feeds.isEmpty() -> Box(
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
                        text = stringResource(R.string.no_feeds),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                    Button(onClick = { showSettings = true }) {
                        Text(stringResource(R.string.add_feed))
                    }
                }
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
            articles.isEmpty() -> Box(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = stringResource(R.string.no_articles),
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            else -> LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .weight(1f),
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

    if (showSettings) {
        RssSettingsDialog(
            feeds = feeds,
            onSave = { updated ->
                feeds = updated
                store.save(updated)
                showSettings = false
                if (updated.isEmpty())
                    articles = emptyList()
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

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.feeds)) },
        text = {
            Column(
                modifier = Modifier
                    .heightIn(max = 420.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                current.forEach { feed ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = feed.title.ifBlank { feed.url },
                            color = MaterialTheme.colorScheme.onBackground,
                            fontSize = 13.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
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
                OutlinedTextField(
                    value = url,
                    onValueChange = { url = it },
                    label = { Text(stringResource(R.string.feed_url)) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                    modifier = Modifier.fillMaxWidth()
                )
            }
        },
        confirmButton = {
            TextButton(
                onClick = {
                    onSave(current)
                    url = ""
                }
            ) {
                Text(stringResource(R.string.save))
            }
        },
        dismissButton = {
            Row {
                TextButton(
                    onClick = {
                        val value = url.trim()
                        if (value.startsWith("http://") || value.startsWith("https://")) {
                            current = current + RssFeed(UUID.randomUUID().toString(), value)
                            url = ""
                        }
                    },
                    enabled = url.isNotBlank()
                ) {
                    Text(stringResource(R.string.add_feed))
                }
                TextButton(onClick = onDismiss) {
                    Text(stringResource(R.string.cancel))
                }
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
            return emptyList()
        val body = response.body?.string().orEmpty()
        if (body.length > 2_000_000)
            return emptyList()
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
    val result = mutableListOf<RssArticle>()

    while (event != XmlPullParser.END_DOCUMENT) {
        val name = parser.name?.substringAfter(':').orEmpty()
        when (event) {
            XmlPullParser.START_TAG -> when (name) {
                "item", "entry" -> {
                    inItem = true
                    currentTitle = null
                    currentLink = null
                    currentDate = 0L
                }
                "title" -> if (inItem) currentTitle = parser.nextText()
                "link" -> {
                    if (inItem) {
                        val href = parser.getAttributeValue(null, "href")
                        currentLink = if (!href.isNullOrBlank()) href else parser.nextText()
                    }
                }
                "pubDate", "updated", "published", "date" -> if (inItem)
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
                }
                "title" -> if (!inItem && channelTitle.isEmpty())
                    channelTitle = feed.title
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
        "yyyy-MM-dd'T'HH:mm:ss'Z'",
        "yyyy-MM-dd'T'HH:mm:ssXXX"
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
