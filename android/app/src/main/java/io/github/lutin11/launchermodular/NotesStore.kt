package io.github.lutin11.launchermodular

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

data class Note(
    val id: String,
    val title: String,
    val body: String,
    val updatedAt: Long = 0L,
    val remoteName: String = ""
)

/**
 * Local notes, stored as JSON in SharedPreferences. The Nextcloud
 * synchronisation (manual or from the Notes page) works on this list and
 * stores the remote file name and the last local modification time.
 */
class NotesStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_notes", Context.MODE_PRIVATE)

    fun load(): List<Note> {
        val raw = preferences.getString(KEY_NOTES, null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            buildList {
                for (index in 0 until array.length()) {
                    val objectValue = array.getJSONObject(index)
                    add(
                        Note(
                            id = objectValue.getString("id"),
                            title = objectValue.optString("title"),
                            body = objectValue.optString("body"),
                            updatedAt = objectValue.optLong("updatedAt", 0L),
                            remoteName = objectValue.optString("remoteName")
                        )
                    )
                }
            }
        } catch (error: Exception) {
            emptyList()
        }
    }

    fun save(notes: List<Note>) {
        val array = JSONArray()
        notes.forEach { note ->
            array.put(
                JSONObject()
                    .put("id", note.id)
                    .put("title", note.title)
                    .put("body", note.body)
                    .put("updatedAt", note.updatedAt)
                    .put("remoteName", note.remoteName)
            )
        }
        preferences.edit().putString(KEY_NOTES, array.toString()).apply()
    }

    /**
     * The Markdown demo is seeded once. The flag survives its deletion so it
     * never comes back unless the application data is cleared.
     */
    fun isDemoSeeded(): Boolean = preferences.getBoolean(KEY_DEMO_SEEDED, false)

    fun markDemoSeeded() {
        preferences.edit().putBoolean(KEY_DEMO_SEEDED, true).apply()
    }

    private companion object {
        const val KEY_NOTES = "notes"
        const val KEY_DEMO_SEEDED = "markdown_demo_seeded"
    }
}

fun createMarkdownDemoNote(title: String): Note = Note(
    id = UUID.randomUUID().toString(),
    title = title,
    body = MARKDOWN_DEMO_BODY,
    updatedAt = System.currentTimeMillis()
)

/**
 * Lorem ipsum showcase of every Markdown element supported by the notes
 * preview. The placeholder text is intentionally not translated.
 */
private val MARKDOWN_DEMO_BODY = """
    # Lorem ipsum dolor sit amet

    Lorem ipsum dolor sit amet, **consectetur adipiscing elit**, *sed do eiusmod tempor* et ~~incididunt ut labore~~. `lorem ipsum` dolor sit amet.

    ## Consectetur adipiscing elit

    - Lorem ipsum dolor sit amet
    - Consectetur adipiscing elit
    - Sed do eiusmod tempor

    1. Lorem ipsum dolor sit amet
    2. Consectetur adipiscing elit
    3. Sed do eiusmod tempor

    - [ ] Lorem ipsum faciendum
    - [x] Lorem ipsum perfectum

    > Lorem ipsum dolor sit amet, consectetur adipiscing elit.

    ### Lorem ipsum table

    | Lorem | Ipsum |
    | --- | --- |
    | **Dolor** | Sit |
    | Amet | Consectetur |

    [Lorem ipsum](https://www.lipsum.com/)

    ---

    ### Lorem ipsum code

    ```kotlin
    fun loremIpsum() {
        println("Lorem ipsum dolor sit amet")
    }
    ```
""".trimIndent()

data class NotesSyncSettings(
    val url: String = "",
    val user: String = "",
    val password: String = "",
    val folder: String = "Notes"
) {
    val configured: Boolean
        get() = url.isNotBlank() && user.isNotBlank() && password.isNotBlank()
}

class NotesSyncSettingsStore(context: Context) {

    private val applicationContext = context.applicationContext
    private val preferences =
        applicationContext.getSharedPreferences("launcher_notes_sync", Context.MODE_PRIVATE)
    private val accountStore = NextcloudAccountStore(applicationContext)

    fun load(): NotesSyncSettings {
        val account = accountStore.load()
        return NotesSyncSettings(
            url = account.url,
            user = account.user,
            password = account.password,
            folder = preferences.getString("folder", "Notes").orEmpty().ifBlank { "Notes" }
        )
    }

    fun save(settings: NotesSyncSettings) {
        accountStore.save(
            NextcloudAccount(settings.url, settings.user, settings.password)
        )
        preferences.edit()
            .putString("folder", settings.folder)
            .apply()
    }

    fun loadLastSync(): Long = preferences.getLong("last_sync", 0L)

    fun saveLastSync(timestamp: Long) {
        preferences.edit().putLong("last_sync", timestamp).apply()
    }

    fun clear() {
        accountStore.clear()
        preferences.edit().clear().apply()
    }
}
