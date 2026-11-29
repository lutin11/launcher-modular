package io.github.lutin11.launchermodular

import android.content.Context

enum class ClockFontStyle(val key: String) {
    NORMAL("normal"),
    BOLD("bold"),
    ITALIC("italic"),
    BOLD_ITALIC("bold_italic"),
    LIGHT("light"),
    LIGHT_ITALIC("light_italic");

    companion object {
        fun fromKey(value: String?): ClockFontStyle =
            values().firstOrNull { it.key == value } ?: NORMAL
    }
}

enum class ClockFont(
    val key: String,
    val fontRes: Int?,
    val defaultStyle: ClockFontStyle
) {
    SYSTEM("system", null, ClockFontStyle.NORMAL),
    DSEG_REGULAR(
        "dseg7_regular",
        R.font.dseg7_classic_regular,
        ClockFontStyle.NORMAL
    ),
    DSEG_BOLD(
        "dseg7_bold",
        R.font.dseg7_classic_bold,
        ClockFontStyle.BOLD
    ),
    DSEG_ITALIC(
        "dseg7_italic",
        R.font.dseg7_classic_italic,
        ClockFontStyle.ITALIC
    ),
    DSEG_BOLD_ITALIC(
        "dseg7_bold_italic",
        R.font.dseg7_classic_bold_italic,
        ClockFontStyle.BOLD_ITALIC
    ),
    DSEG_LIGHT(
        "dseg7_light",
        R.font.dseg7_classic_light,
        ClockFontStyle.LIGHT
    ),
    DSEG_LIGHT_ITALIC(
        "dseg7_light_italic",
        R.font.dseg7_classic_light_italic,
        ClockFontStyle.LIGHT_ITALIC
    );

    companion object {
        fun fromKey(value: String?): ClockFont =
            values().firstOrNull { it.key == value } ?: SYSTEM

        fun forStyle(style: ClockFontStyle): ClockFont =
            values().firstOrNull { it != SYSTEM && it.defaultStyle == style }
                ?: DSEG_REGULAR
    }
}

data class ClockSettings(
    val fontKey: String = ClockFont.SYSTEM.key,
    val fontStyle: ClockFontStyle = ClockFontStyle.NORMAL,
    val sizePercent: Int = 100,
    val fontColor: Int = DEFAULT_FONT_COLOR,
    val showDate: Boolean = true
) {
    val font: ClockFont
        get() = ClockFont.fromKey(fontKey)

    companion object {
        /** Lomiri orange, the default of the original clock page. */
        const val DEFAULT_FONT_COLOR = 0xFFE95420.toInt()
    }
}

class ClockSettingsStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_clock", Context.MODE_PRIVATE)

    fun load(): ClockSettings {
        val legacyFamily = preferences.getString("font_family", "system").orEmpty()
        val legacyFont = if (legacyFamily == "dseg7")
            ClockFont.DSEG_REGULAR.key
        else
            ClockFont.SYSTEM.key
        val font = ClockFont.fromKey(
            preferences.getString("font_key", legacyFont)
        )
        val fontStyle = if (font == ClockFont.SYSTEM)
            ClockFontStyle.fromKey(preferences.getString("font_style", null))
        else
            font.defaultStyle
        return ClockSettings(
            fontKey = font.key,
            fontStyle = fontStyle,
            sizePercent = preferences.getInt("size_percent", 100).coerceIn(20, 100),
            fontColor = preferences.getInt("font_color", ClockSettings.DEFAULT_FONT_COLOR),
            showDate = preferences.getBoolean("show_date", true)
        )
    }

    fun save(settings: ClockSettings) {
        val font = settings.font
        preferences.edit()
            .putString("font_key", font.key)
            .putString("font_style", settings.fontStyle.key)
            .putString("font_family", if (font == ClockFont.SYSTEM) "system" else "dseg7")
            .putInt("size_percent", settings.sizePercent)
            .putInt("font_color", settings.fontColor)
            .putBoolean("show_date", settings.showDate)
            .apply()
    }
}
