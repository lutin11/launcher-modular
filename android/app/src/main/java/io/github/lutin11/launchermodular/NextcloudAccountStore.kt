package io.github.lutin11.launchermodular

import android.content.Context
import org.json.JSONObject

data class NextcloudAccount(
    val url: String = "",
    val user: String = "",
    val password: String = ""
) {
    val configured: Boolean
        get() = url.isNotBlank() && user.isNotBlank() && password.isNotBlank()
}

/**
 * One shared Nextcloud account for Notes, Folders and Calendar. The password
 * remains in SharedPreferences like the desktop application; do not log it.
 * The first load imports the credentials of the older Notes-only store.
 */
class NextcloudAccountStore(context: Context) {

    private val applicationContext = context.applicationContext
    private val preferences =
        applicationContext.getSharedPreferences("launcher_nextcloud", Context.MODE_PRIVATE)

    fun load(): NextcloudAccount {
        val url = preferences.getString("url", "").orEmpty()
        val user = preferences.getString("user", "").orEmpty()
        val password = preferences.getString("password", "").orEmpty()
        if (url.isNotBlank() || user.isNotBlank() || password.isNotBlank())
            return NextcloudAccount(url, user, password)

        val legacy = applicationContext
            .getSharedPreferences("launcher_notes_sync", Context.MODE_PRIVATE)
        val legacyUrl = legacy.getString("url", "").orEmpty()
        val legacyUser = legacy.getString("user", "").orEmpty()
        val legacyPassword = legacy.getString("password", "").orEmpty()
        if (legacyUrl.isNotBlank() && legacyUser.isNotBlank() && legacyPassword.isNotBlank()) {
            val account = NextcloudAccount(legacyUrl, legacyUser, legacyPassword)
            save(account)
            return account
        }
        return NextcloudAccount()
    }

    fun save(account: NextcloudAccount) {
        preferences.edit()
            .putString("url", account.url)
            .putString("user", account.user)
            .putString("password", account.password)
            .apply()
    }

    fun clear() {
        preferences.edit().clear().apply()
    }
}

class PageConfigStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_page_configs", Context.MODE_PRIVATE)

    fun load(pageId: String): JSONObject = try {
        JSONObject(preferences.getString(pageId, "{}") ?: "{}")
    } catch (error: Exception) {
        JSONObject()
    }

    fun save(pageId: String, config: JSONObject) {
        preferences.edit().putString(pageId, config.toString()).apply()
    }

    fun remove(pageId: String) {
        preferences.edit().remove(pageId).apply()
    }
}
