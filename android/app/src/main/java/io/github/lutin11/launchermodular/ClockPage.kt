package io.github.lutin11.launchermodular

import android.app.Activity
import android.app.AlarmManager
import android.content.Context
import android.content.ContextWrapper
import android.graphics.Color as AndroidColor
import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ClockPage(onEnterFullScreen: (ClockSettings) -> Unit) {
    val context = LocalContext.current
    val store = remember { ClockSettingsStore(context) }
    val lifecycleOwner = LocalLifecycleOwner.current
    var settings by remember { mutableStateOf(store.load()) }
    var showSettings by remember { mutableStateOf(false) }
    val alarmManager = remember {
        context.getSystemService(AlarmManager::class.java)
    }
    var nextAlarm by remember { mutableStateOf<Long?>(null) }

    fun updateSettings(updated: ClockSettings) {
        settings = updated
        store.save(updated)
    }

    fun refreshAlarm() {
        nextAlarm = alarmManager?.nextAlarmClock?.triggerTime
    }

    LaunchedEffect(Unit) { refreshAlarm() }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME)
                refreshAlarm()
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
            .combinedClickable(
                onClick = {},
                onDoubleClick = { onEnterFullScreen(settings) },
                indication = null,
                interactionSource = remember { MutableInteractionSource() }
            )
    ) {
        ClockFace(settings = settings)

        Row(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = { onEnterFullScreen(settings) }) {
                Icon(
                    painter = painterResource(R.drawable.ic_fullscreen),
                    contentDescription = stringResource(R.string.full_screen),
                    tint = Color.White
                )
            }
            IconButton(onClick = { openAlarmSettings(context) }) {
                Icon(
                    imageVector = Icons.Default.Notifications,
                    contentDescription = stringResource(R.string.alarms),
                    tint = if (nextAlarm != null)
                        Color(settings.fontColor)
                    else
                        Color(0xFF666666)
                )
            }
            IconButton(onClick = { createAlarm(context) }) {
                Icon(
                    painter = painterResource(R.drawable.ic_alarm_add),
                    contentDescription = stringResource(R.string.add_alarm),
                    tint = Color(settings.fontColor)
                )
            }
            IconButton(onClick = { showSettings = true }) {
                Icon(
                    imageVector = Icons.Default.Settings,
                    contentDescription = stringResource(R.string.clock_settings),
                    tint = Color.White
                )
            }
        }
    }

    if (showSettings) {
        ClockSettingsDialog(
            settings = settings,
            onChange = { updateSettings(it) },
            onDismiss = { showSettings = false }
        )
    }
}

/**
 * Immersive clock displayed above the launcher when the clock page is
 * double-tapped. Keeping the screen on only applies while this overlay is
 * composed; leaving it restores the system bars and the normal screen timeout.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun ClockFullScreenOverlay(settings: ClockSettings, onClose: () -> Unit) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val activity = remember(context) { context.findActivity() }
    val window = activity?.window
    val controller = remember(window) {
        window?.let { WindowCompat.getInsetsController(it, it.decorView) }
    }

    DisposableEffect(lifecycleOwner, window, controller) {
        fun applyFullScreen() {
            window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            controller?.hide(WindowInsetsCompat.Type.systemBars())
            controller?.systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }

        applyFullScreen()
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME)
                applyFullScreen()
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            controller?.show(WindowInsetsCompat.Type.systemBars())
        }
    }

    BackHandler(onBack = onClose)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
            .combinedClickable(
                onClick = {},
                onDoubleClick = onClose,
                indication = null,
                interactionSource = remember { MutableInteractionSource() }
            )
    ) {
        ClockFace(settings = settings)
        IconButton(
            onClick = onClose,
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(12.dp)
        ) {
            Icon(
                imageVector = Icons.Default.Close,
                contentDescription = stringResource(R.string.close),
                tint = Color(settings.fontColor).copy(alpha = 0.8f)
            )
        }
    }
}

@Composable
private fun ClockFace(
    settings: ClockSettings,
    modifier: Modifier = Modifier
) {
    val now = rememberNow()
    val time = DateTimeFormatter.ofPattern("HH:mm").format(now)
    val date = DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).format(now)
    val font = settings.font
    val fontFamily = remember(font) {
        font.fontRes?.let { FontFamily(Font(it)) } ?: FontFamily.Default
    }
    val weight = if (font == ClockFont.SYSTEM)
        settings.fontStyle.weight
    else
        FontWeight.Normal
    val italic = font == ClockFont.SYSTEM && settings.fontStyle.italic
    val colour = Color(settings.fontColor)
    val measurer = rememberTextMeasurer()
    val sample = remember { AnnotatedString("00:00") }

    BoxWithConstraints(
        modifier = modifier.fillMaxSize(),
        contentAlignment = Alignment.Center
    ) {
        val sizeFactor = settings.sizePercent / 100f
        val targetWidth = constraints.maxWidth * 0.92f * sizeFactor
        val targetHeight = constraints.maxHeight * 0.92f * sizeFactor
        val sampleSize = remember(fontFamily, weight, italic) {
            measurer.measure(
                text = sample,
                style = TextStyle(
                    fontFamily = fontFamily,
                    fontWeight = weight,
                    fontStyle = if (italic) FontStyle.Italic else FontStyle.Normal,
                    fontSize = 100.sp
                ),
                maxLines = 1,
                softWrap = false
            ).size
        }
        // Height of the date line at 100 sp, used to keep the whole block
        // inside the screen.
        val dateLineHeight = remember(settings.showDate, date) {
            if (!settings.showDate)
                0
            else
                measurer.measure(
                    text = AnnotatedString(date),
                    style = TextStyle(fontSize = 100.sp),
                    maxLines = 1,
                    softWrap = false
                ).size.height
        }
        val spacerPx = with(LocalDensity.current) { 10.dp.toPx() }
        var timeSize = if (sampleSize.width > 0)
            (100f * targetWidth / sampleSize.width).coerceAtLeast(12f)
        else
            48f
        if (sampleSize.height > 0) {
            // Width alone overflows on a wide, short window (landscape): the
            // time would be taller than the screen. Shrink it until the time
            // line and the date line fit the available height.
            repeat(if (settings.showDate) 2 else 1) {
                val dateSize = (timeSize * 0.2f).coerceIn(10f, 28f)
                val needed = sampleSize.height * timeSize / 100f +
                    if (settings.showDate)
                        spacerPx + dateLineHeight * dateSize / 100f
                    else
                        0f
                if (needed > targetHeight)
                    timeSize *= targetHeight / needed
            }
            timeSize = timeSize.coerceAtLeast(12f)
        }
        val dateSize = (timeSize * 0.2f).coerceIn(10f, 28f)

        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                text = time,
                fontFamily = fontFamily,
                fontSize = timeSize.sp,
                fontWeight = weight,
                fontStyle = if (italic) FontStyle.Italic else FontStyle.Normal,
                color = colour,
                maxLines = 1,
                softWrap = false,
                textAlign = TextAlign.Center
            )
            if (settings.showDate) {
                Spacer(Modifier.height(10.dp))
                Text(
                    text = date,
                    fontSize = dateSize.sp,
                    color = colour.copy(alpha = 0.65f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth()
                )
            }
        }
    }
}

private val ClockFontStyle.weight: FontWeight
    get() = when (this) {
        ClockFontStyle.NORMAL,
        ClockFontStyle.ITALIC -> FontWeight.Normal

        ClockFontStyle.BOLD,
        ClockFontStyle.BOLD_ITALIC -> FontWeight.Bold

        ClockFontStyle.LIGHT,
        ClockFontStyle.LIGHT_ITALIC -> FontWeight.Light
    }

private val ClockFontStyle.italic: Boolean
    get() = this == ClockFontStyle.ITALIC ||
        this == ClockFontStyle.BOLD_ITALIC ||
        this == ClockFontStyle.LIGHT_ITALIC

@Composable
private fun ClockSettingsDialog(
    settings: ClockSettings,
    onChange: (ClockSettings) -> Unit,
    onDismiss: () -> Unit
) {
    val palette = listOf(
        0xFFFFFFFF.toInt(),
        0xFF111111.toInt(),
        0xFF5D5D5D.toInt(),
        0xFF888888.toInt(),
        0xFF19B6EE.toInt(),
        0xFF0E8420.toInt(),
        0xFFE95420.toInt()
    )
    val currentHue = remember(settings.fontColor) {
        val hsv = FloatArray(3)
        AndroidColor.colorToHSV(settings.fontColor, hsv)
        hsv[0]
    }
    val scrollState = rememberScrollState()
    val focusManager = LocalFocusManager.current
    LaunchedEffect(Unit) {
        withFrameNanos { }
        focusManager.clearFocus()
        scrollState.scrollTo(0)
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.clock_settings)) },
        text = {
            Column(
                modifier = Modifier
                    .heightIn(max = 440.dp)
                    .verticalScroll(scrollState),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text(
                    text = stringResource(R.string.clock_font),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                ClockFont.values().forEach { font ->
                    ClockFontChoice(
                        font = font,
                        selected = settings.font == font,
                        style = settings.fontStyle
                    ) {
                        val newStyle = if (font == ClockFont.SYSTEM)
                            settings.fontStyle
                        else
                            font.defaultStyle
                        onChange(settings.copy(fontKey = font.key, fontStyle = newStyle))
                    }
                }

                Text(
                    text = stringResource(R.string.clock_font_style),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                ClockFontStyle.values().forEach { style ->
                    ClockStyleChoice(
                        label = stringResource(clockStyleLabelRes(style)),
                        selected = settings.fontStyle == style
                    ) {
                        val newFont = if (settings.font == ClockFont.SYSTEM)
                            settings.font
                        else
                            ClockFont.forStyle(style)
                        onChange(settings.copy(fontKey = newFont.key, fontStyle = style))
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = stringResource(R.string.clock_show_date),
                        color = MaterialTheme.colorScheme.onBackground,
                        modifier = Modifier.weight(1f)
                    )
                    Switch(
                        checked = settings.showDate,
                        onCheckedChange = { onChange(settings.copy(showDate = it)) }
                    )
                }

                Text(
                    text = stringResource(R.string.clock_size) + " " + settings.sizePercent + " %",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    fontSize = 12.sp
                )
                Slider(
                    value = settings.sizePercent.toFloat(),
                    onValueChange = {
                        onChange(settings.copy(sizePercent = it.roundToInt().coerceIn(20, 100)))
                    },
                    valueRange = 20f..100f,
                    steps = 7
                )

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = stringResource(R.string.clock_color),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 12.sp,
                        modifier = Modifier.weight(1f)
                    )
                    TextButton(
                        onClick = {
                            onChange(
                                settings.copy(fontColor = ClockSettings.DEFAULT_FONT_COLOR)
                            )
                        }
                    ) {
                        Text(
                            text = stringResource(R.string.clock_color_default),
                            fontSize = 11.sp
                        )
                    }
                }
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    palette.forEach { value ->
                        val selected = value == settings.fontColor
                        Box(
                            modifier = Modifier
                                .size(30.dp)
                                .clip(CircleShape)
                                .background(Color(value))
                                .border(
                                    width = if (selected) 3.dp else 1.dp,
                                    color = if (selected)
                                        MaterialTheme.colorScheme.primary
                                    else
                                        MaterialTheme.colorScheme.outline,
                                    shape = CircleShape
                                )
                                .clickable { onChange(settings.copy(fontColor = value)) }
                        )
                    }
                }

                val customColor = Color.hsv(currentHue, 0.8f, 1f)
                Slider(
                    value = currentHue,
                    onValueChange = {
                        onChange(settings.copy(fontColor = Color.hsv(it, 0.8f, 1f).toArgb()))
                    },
                    valueRange = 0f..360f,
                    colors = SliderDefaults.colors(
                        thumbColor = customColor,
                        activeTrackColor = customColor,
                        inactiveTrackColor = customColor.copy(alpha = 0.3f)
                    )
                )
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.close))
            }
        }
    )
}

@Composable
private fun ClockFontChoice(
    font: ClockFont,
    selected: Boolean,
    style: ClockFontStyle,
    onClick: () -> Unit
) {
    val label = stringResource(clockFontLabelRes(font))
    val family = remember(font) {
        font.fontRes?.let { FontFamily(Font(it)) } ?: FontFamily.Default
    }
    val weight = if (font == ClockFont.SYSTEM) style.weight else FontWeight.Normal
    val italic = font == ClockFont.SYSTEM && style.italic
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .clickable { onClick() }
            .semantics { contentDescription = label }
            .padding(vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        RadioButton(selected = selected, onClick = onClick)
        Text(
            text = "88:88",
            fontFamily = family,
            fontWeight = weight,
            fontStyle = if (italic) FontStyle.Italic else FontStyle.Normal,
            fontSize = 22.sp,
            color = MaterialTheme.colorScheme.onBackground,
            maxLines = 1
        )
    }
}

@Composable
private fun ClockStyleChoice(label: String, selected: Boolean, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() },
        verticalAlignment = Alignment.CenterVertically
    ) {
        RadioButton(selected = selected, onClick = onClick)
        Text(text = label, color = MaterialTheme.colorScheme.onBackground)
    }
}

private fun clockFontLabelRes(font: ClockFont): Int = when (font) {
    ClockFont.SYSTEM -> R.string.clock_font_system
    ClockFont.DSEG_REGULAR -> R.string.clock_font_dseg_regular
    ClockFont.DSEG_BOLD -> R.string.clock_font_dseg_bold
    ClockFont.DSEG_ITALIC -> R.string.clock_font_dseg_italic
    ClockFont.DSEG_BOLD_ITALIC -> R.string.clock_font_dseg_bold_italic
    ClockFont.DSEG_LIGHT -> R.string.clock_font_dseg_light
    ClockFont.DSEG_LIGHT_ITALIC -> R.string.clock_font_dseg_light_italic
}

private fun clockStyleLabelRes(style: ClockFontStyle): Int = when (style) {
    ClockFontStyle.NORMAL -> R.string.clock_style_normal
    ClockFontStyle.BOLD -> R.string.clock_style_bold
    ClockFontStyle.ITALIC -> R.string.clock_style_italic
    ClockFontStyle.BOLD_ITALIC -> R.string.clock_style_bold_italic
    ClockFontStyle.LIGHT -> R.string.clock_style_light
    ClockFontStyle.LIGHT_ITALIC -> R.string.clock_style_light_italic
}

@Composable
private fun rememberNow(): LocalDateTime {
    var now by remember { mutableStateOf(LocalDateTime.now()) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(1000)
            now = LocalDateTime.now()
        }
    }
    return now
}

private fun Context.findActivity(): Activity? {
    var current: Context = this
    while (current is ContextWrapper) {
        if (current is Activity)
            return current
        current = current.baseContext
    }
    return current as? Activity
}
