package io.github.lutin11.launchermodular

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class FolderEntry(
    val uri: Uri,
    val name: String,
    val isDirectory: Boolean,
    val mimeType: String?
)

class FoldersStore(context: Context) {
    private val preferences =
        context.getSharedPreferences("launcher_folders", Context.MODE_PRIVATE)

    fun treeUri(): String? = preferences.getString("tree_uri", null)

    fun saveTree(uri: String) {
        preferences.edit().putString("tree_uri", uri).apply()
    }

    fun clearTree() {
        preferences.edit().remove("tree_uri").apply()
    }
}

@Composable
fun FoldersPage() {
    val context = LocalContext.current
    val store = remember { FoldersStore(context) }
    val scope = rememberCoroutineScope()
    var treeUri by remember { mutableStateOf(store.treeUri()?.let(Uri::parse)) }
    var currentUri by remember { mutableStateOf<Uri?>(null) }
    var currentName by remember { mutableStateOf("") }
    var history by remember { mutableStateOf<List<Pair<Uri?, String>>>(emptyList()) }
    var entries by remember(treeUri) {
        mutableStateOf(
            treeUri?.let {
                cached<List<FolderEntry>>(foldersCacheKey(it.toString(), null))
            } ?: emptyList()
        )
    }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var message by remember { mutableStateOf<String?>(null) }

    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocumentTree()
    ) { uri ->
        if (uri != null) {
            runCatching {
                context.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            }
            store.saveTree(uri.toString())
            treeUri = uri
            currentUri = null
            currentName = ""
            history = emptyList()
        }
    }

    fun hasGrant(uri: Uri): Boolean =
        context.contentResolver.persistedUriPermissions.any {
            it.uri == uri && it.isReadPermission
        }

    fun load(uri: Uri?, name: String, force: Boolean = false) {
        val tree = treeUri ?: return
        if (!hasGrant(tree)) {
            error = context.getString(R.string.folder_access_lost)
            return
        }
        currentUri = uri
        currentName = name
        val key = foldersCacheKey(tree.toString(), uri)
        if (!force) {
            val stored = cached<List<FolderEntry>>(key)
            if (stored != null) {
                entries = stored
                error = null
                return
            }
        }
        scope.launch {
            loading = true
            error = null
            val result = withContext(Dispatchers.IO) {
                runCatching { listChildren(context, tree, uri) }
            }
            loading = false
            result.onSuccess {
                entries = it
                PageCache.put(key, it)
            }.onFailure { error = context.getString(R.string.folders_error) }
        }
    }

    LaunchedEffect(treeUri) {
        val tree = treeUri
        if (tree != null && hasGrant(tree) &&
            cached<List<FolderEntry>>(foldersCacheKey(tree.toString(), null)) == null
        )
            load(null, "")
    }

    BackHandler(enabled = history.isNotEmpty()) {
        val previous = history.last()
        history = history.dropLast(1)
        entries = emptyList()
        error = null
        load(previous.first, previous.second)
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.page_folders),
                style = MaterialTheme.typography.headlineMedium,
                color = MaterialTheme.colorScheme.onBackground,
                modifier = Modifier.weight(1f)
            )
            if (treeUri != null) {
                IconButton(onClick = { load(currentUri, currentName, force = true) }) {
                    Icon(
                        imageVector = Icons.Default.Refresh,
                        contentDescription = stringResource(R.string.sync_now),
                        tint = MaterialTheme.colorScheme.onBackground
                    )
                }
            }
            IconButton(onClick = { picker.launch(null) }) {
                Icon(
                    painter = painterResource(R.drawable.ic_folder),
                    contentDescription = stringResource(R.string.choose_folder),
                    tint = MaterialTheme.colorScheme.onBackground
                )
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (history.isNotEmpty()) {
                IconButton(
                    onClick = {
                        val previous = history.last()
                        history = history.dropLast(1)
                        entries = emptyList()
                        error = null
                        load(previous.first, previous.second)
                    },
                    modifier = Modifier.size(48.dp)
                ) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                        contentDescription = stringResource(R.string.back),
                        tint = MaterialTheme.colorScheme.onBackground
                    )
                }
            }
            Text(
                text = currentName.ifBlank {
                    if (treeUri == null) stringResource(R.string.no_folder)
                    else stringResource(R.string.folder_root)
                },
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f)
            )
        }

        message?.let {
            Text(
                text = it,
                color = MaterialTheme.colorScheme.error,
                fontSize = 12.sp,
                modifier = Modifier.padding(vertical = 4.dp)
            )
        }

        if (error != null && entries.isNotEmpty()) {
            Text(
                text = error!!,
                color = MaterialTheme.colorScheme.error,
                fontSize = 12.sp,
                modifier = Modifier.padding(vertical = 4.dp)
            )
        }

        RefreshableBox(
            refreshing = loading && entries.isNotEmpty(),
            onRefresh = { load(currentUri, currentName, force = true) },
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
        ) {
            when {
                treeUri == null -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Text(
                            text = stringResource(R.string.no_folder),
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        Button(onClick = { picker.launch(null) }) {
                            Text(stringResource(R.string.choose_folder))
                        }
                    }
                }
                loading && entries.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) { CircularProgressIndicator() }
                error != null && entries.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            text = error!!,
                            color = MaterialTheme.colorScheme.error,
                            fontSize = 13.sp
                        )
                        Button(onClick = { load(currentUri, currentName, force = true) }) {
                            Text(stringResource(R.string.retry))
                        }
                    }
                }
                entries.isEmpty() -> Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = stringResource(R.string.folder_empty),
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
                else -> LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    items(entries, key = { it.uri.toString() }) { entry ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .clickable {
                                    if (entry.isDirectory) {
                                        history = history + (currentUri to currentName)
                                        entries = emptyList()
                                        error = null
                                        load(entry.uri, entry.name)
                                    } else {
                                        val shared = shareFile(context, entry)
                                        if (!shared)
                                            message = context.getString(R.string.folders_share_failed)
                                    }
                                }
                                .padding(horizontal = 8.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Icon(
                                painter = painterResource(
                                    if (entry.isDirectory) R.drawable.ic_folder
                                    else R.drawable.ic_file
                                ),
                                contentDescription = null,
                                tint = if (entry.isDirectory)
                                    MaterialTheme.colorScheme.primary
                                else
                                    MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(24.dp)
                            )
                            Text(
                                text = entry.name,
                                color = MaterialTheme.colorScheme.onBackground,
                                fontSize = 15.sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f)
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun foldersCacheKey(tree: String, folder: Uri?): String =
    "saf_folders:$tree:${folder?.toString().orEmpty()}"

private fun listChildren(
    context: Context,
    tree: Uri,
    folder: Uri?
): List<FolderEntry> {
    val parentDocument = if (folder == null)
        DocumentsContract.getTreeDocumentId(tree)
    else
        DocumentsContract.getDocumentId(folder)
    val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentDocument)
    val entries = mutableListOf<FolderEntry>()
    context.contentResolver.query(
        childrenUri,
        arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE
        ),
        null,
        null,
        null
    )?.use { cursor ->
        while (cursor.moveToNext()) {
            val documentId = cursor.getString(0) ?: continue
            val name = cursor.getString(1) ?: continue
            if (name.startsWith("."))
                continue
            val mime = cursor.getString(2)
            entries.add(
                FolderEntry(
                    uri = DocumentsContract.buildDocumentUriUsingTree(tree, documentId),
                    name = name,
                    isDirectory = mime == DocumentsContract.Document.MIME_TYPE_DIR,
                    mimeType = mime
                )
            )
        }
    }
    return entries.sortedWith(
        compareBy<FolderEntry> { !it.isDirectory }
            .thenBy(String.CASE_INSENSITIVE_ORDER) { it.name }
    )
}

private fun shareFile(context: Context, entry: FolderEntry): Boolean {
    return try {
        val mime = entry.mimeType ?: context.contentResolver.getType(entry.uri)
            ?: "application/octet-stream"
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, entry.uri)
            clipData = ClipData.newRawUri(entry.name, entry.uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(intent, null))
        true
    } catch (error: Exception) {
        false
    }
}
