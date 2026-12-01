package io.github.lutin11.launchermodular

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONObject

data class NotificationEntry(
    val key: String,
    val packageName: String,
    val appLabel: String,
    val title: String,
    val text: String,
    val postedAt: Long
)

/**
 * Receives the notifications posted on the device through the listener
 * service, keeps the most recent ones and persists them so the Home widget is
 * not empty after a restart. The user must grant notification access in the
 * system settings first.
 */
object NotificationFeed {

    private const val PREFS = "launcher_notifications"
    private const val ITEMS_KEY = "items"
    private const val MAX_ITEMS = 20

    private val _items = MutableStateFlow<List<NotificationEntry>>(emptyList())
    val items: StateFlow<List<NotificationEntry>> = _items.asStateFlow()

    private var loaded = false

    fun ensureLoaded(context: Context) {
        if (loaded)
            return
        loaded = true
        val preferences = preferences(context)
        val raw = preferences.getString(ITEMS_KEY, null) ?: return
        _items.value = runCatching { parse(raw) }.getOrDefault(emptyList())
    }

    fun record(context: Context, notification: StatusBarNotification) {
        val posted = notification.notification ?: return
        val extras = posted.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)
            )?.toString().orEmpty()
        if (title.isBlank() && text.isBlank())
            return
        val key = notification.key ?: "${notification.packageName}:${notification.id}"
        val entry = NotificationEntry(
            key = key,
            packageName = notification.packageName,
            appLabel = appLabel(context, notification.packageName),
            title = title.ifBlank { appLabel(context, notification.packageName) },
            text = text,
            postedAt = notification.postTime
        )
        val updated = (listOf(entry) + _items.value.filterNot { it.key == key })
            .take(MAX_ITEMS)
        _items.value = updated
        persist(context, updated)
    }

    fun remove(context: Context, key: String?) {
        if (key == null)
            return
        val updated = _items.value.filterNot { it.key == key }
        if (updated.size == _items.value.size)
            return
        _items.value = updated
        persist(context, updated)
    }

    fun clear(context: Context) {
        _items.value = emptyList()
        persist(context, emptyList())
    }

    fun isAccessGranted(context: Context): Boolean {
        val expected = ComponentName(context, LauncherNotificationListener::class.java)
        val enabled = Settings.Secure.getString(
            context.contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        return enabled.split(':').any {
            ComponentName.unflattenFromString(it) == expected
        }
    }

    fun openSettings(context: Context) {
        runCatching {
            context.startActivity(
                Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        }
    }

    private fun appLabel(context: Context, packageName: String): String =
        runCatching {
            val info = context.packageManager.getApplicationInfo(packageName, 0)
            context.packageManager.getApplicationLabel(info).toString()
        }.getOrDefault(packageName)

    private fun preferences(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun persist(context: Context, entries: List<NotificationEntry>) {
        val array = JSONArray()
        entries.forEach { entry ->
            array.put(
                JSONObject()
                    .put("key", entry.key)
                    .put("package", entry.packageName)
                    .put("label", entry.appLabel)
                    .put("title", entry.title)
                    .put("text", entry.text)
                    .put("posted", entry.postedAt)
            )
        }
        preferences(context).edit().putString(ITEMS_KEY, array.toString()).apply()
    }

    private fun parse(raw: String): List<NotificationEntry> {
        val array = JSONArray(raw)
        val result = mutableListOf<NotificationEntry>()
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val key = item.optString("key")
            if (key.isBlank())
                continue
            result.add(
                NotificationEntry(
                    key = key,
                    packageName = item.optString("package"),
                    appLabel = item.optString("label"),
                    title = item.optString("title"),
                    text = item.optString("text"),
                    postedAt = item.optLong("posted", 0L)
                )
            )
        }
        return result
    }
}

class LauncherNotificationListener : NotificationListenerService() {

    override fun onListenerConnected() {
        NotificationFeed.ensureLoaded(this)
        activeNotifications?.forEach { notification ->
            if (!notification.isOngoing)
                NotificationFeed.record(this, notification)
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.isOngoing)
            return
        val flags = sbn.notification?.flags ?: 0
        if (flags and Notification.FLAG_GROUP_SUMMARY != 0)
            return
        NotificationFeed.record(this, sbn)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        NotificationFeed.remove(this, sbn.key)
    }
}
