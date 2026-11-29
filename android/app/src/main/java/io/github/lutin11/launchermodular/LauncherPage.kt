package io.github.lutin11.launchermodular

import android.content.Context
import java.util.UUID

enum class PageType(val key: String) {
    HOME("home"),
    CLOCK("clock"),
    NOTES("notes"),
    NEXTCLOUD_FOLDERS("nextcloud_folders"),
    TODO("todo"),
    CALENDAR("calendar"),
    VIDEOS("videos"),
    PICTURE("picture"),
    MUSIC("music"),
    RSS("rss"),
    FOLDERS("folders"),
    NEXTCLOUD_CALENDAR("nextcloud_calendar"),
    TV_GUIDE("tv_guide"),
    KODI("kodi"),
    TVHEADEND("tvheadend");

    companion object {
        fun fromKey(key: String): PageType? = values().firstOrNull { it.key == key }
    }
}

data class LauncherPage(
    val id: String,
    val type: PageType
)

/**
 * Persists the ordered list of pages and the last visible page in
 * SharedPreferences. The identifier of a page is stable so the pager and the
 * future widgets keep their state when pages are added or removed.
 */
class PageRepository(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_pages", Context.MODE_PRIVATE)

    fun loadPages(): List<LauncherPage> {
        val raw = preferences.getString(KEY_PAGES, null)
        val parsed = raw?.split(",")?.mapNotNull { entry ->
            val parts = entry.split("|", limit = 2)
            if (parts.size != 2 || parts[0].isBlank())
                return@mapNotNull null
            PageType.fromKey(parts[1])?.let { LauncherPage(parts[0], it) }
        }.orEmpty()
        return parsed.ifEmpty {
            listOf(LauncherPage(UUID.randomUUID().toString(), PageType.HOME))
        }
    }

    fun savePages(pages: List<LauncherPage>) {
        val encoded = pages.joinToString(",") { "${it.id}|${it.type.key}" }
        preferences.edit().putString(KEY_PAGES, encoded).apply()
    }

    fun loadCurrentPage(): Int = preferences.getInt(KEY_CURRENT_PAGE, 0)

    fun saveCurrentPage(index: Int) {
        preferences.edit().putInt(KEY_CURRENT_PAGE, index).apply()
    }

    private companion object {
        const val KEY_PAGES = "pages"
        const val KEY_CURRENT_PAGE = "current_page"
    }
}
