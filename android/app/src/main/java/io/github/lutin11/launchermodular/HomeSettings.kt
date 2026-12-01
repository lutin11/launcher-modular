package io.github.lutin11.launchermodular

import android.content.Context

data class HomeSettings(
    val showClock: Boolean = true,
    val showWeather: Boolean = true,
    val showAlarms: Boolean = true,
    val showCalls: Boolean = true,
    val showMessages: Boolean = true,
    val showCalendar: Boolean = true,
    val showNotifications: Boolean = false,
    val showFavoriteContacts: Boolean = true,
    val showFavoriteApps: Boolean = true,
    val showAllApps: Boolean = true,
    val itemsPerWidget: Int = 3,
    val analogClock: Boolean = true,
    val weatherApiKey: String = "",
    val weatherCity: String = "",
    val imperialUnits: Boolean = false,
    val searchEngine: String = SEARCH_ENGINES.first().url,
    val favoriteApps: Set<String> = emptySet()
)

data class SearchEngine(val label: String, val url: String)

val SEARCH_ENGINES = listOf(
    SearchEngine("DuckDuckGo", "https://duckduckgo.com/?q="),
    SearchEngine("Google", "https://www.google.com/search?q="),
    SearchEngine("Bing", "https://www.bing.com/search?q="),
    SearchEngine("Qwant", "https://www.qwant.com/?q="),
    SearchEngine("Ecosia", "https://www.ecosia.org/search?q="),
    SearchEngine("Yahoo", "https://search.yahoo.com/search?p=")
)

class HomeSettingsStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_home", Context.MODE_PRIVATE)

    fun load(): HomeSettings = HomeSettings(
        showClock = preferences.getBoolean("show_clock", true),
        showWeather = preferences.getBoolean("show_weather", true),
        showAlarms = preferences.getBoolean("show_alarms", true),
        showCalls = preferences.getBoolean("show_calls", true),
        showMessages = preferences.getBoolean("show_messages", true),
        showCalendar = preferences.getBoolean("show_calendar", true),
        showNotifications = preferences.getBoolean("show_notifications", false),
        showFavoriteContacts = preferences.getBoolean("show_favorite_contacts", true),
        showFavoriteApps = preferences.getBoolean("show_favorite_apps", true),
        showAllApps = preferences.getBoolean("show_all_apps", true),
        itemsPerWidget = preferences.getInt("items_per_widget", 3).coerceIn(1, 5),
        analogClock = preferences.getBoolean("analog_clock", true),
        weatherApiKey = preferences.getString("weather_api_key", "").orEmpty(),
        weatherCity = preferences.getString("weather_city", "").orEmpty(),
        imperialUnits = preferences.getBoolean("weather_imperial", false),
        searchEngine = preferences.getString("search_engine", SEARCH_ENGINES.first().url)
            .orEmpty(),
        favoriteApps = preferences.getStringSet("favorite_apps", emptySet())
            .orEmpty()
            .toSet()
    )

    fun save(settings: HomeSettings) {
        preferences.edit()
            .putBoolean("show_clock", settings.showClock)
            .putBoolean("show_weather", settings.showWeather)
            .putBoolean("show_alarms", settings.showAlarms)
            .putBoolean("show_calls", settings.showCalls)
            .putBoolean("show_messages", settings.showMessages)
            .putBoolean("show_calendar", settings.showCalendar)
            .putBoolean("show_notifications", settings.showNotifications)
            .putBoolean("show_favorite_contacts", settings.showFavoriteContacts)
            .putBoolean("show_favorite_apps", settings.showFavoriteApps)
            .putBoolean("show_all_apps", settings.showAllApps)
            .putInt("items_per_widget", settings.itemsPerWidget)
            .putBoolean("analog_clock", settings.analogClock)
            .putString("weather_api_key", settings.weatherApiKey)
            .putString("weather_city", settings.weatherCity)
            .putBoolean("weather_imperial", settings.imperialUnits)
            .putString("search_engine", settings.searchEngine)
            .putStringSet("favorite_apps", settings.favoriteApps)
            .apply()
    }
}
