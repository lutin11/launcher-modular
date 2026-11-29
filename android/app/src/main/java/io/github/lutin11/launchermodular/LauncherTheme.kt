package io.github.lutin11.launchermodular

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

private val LauncherColors = darkColorScheme(
    primary = Color(0xFFE95420),
    onPrimary = Color.White,
    background = Color(0xFF111111),
    onBackground = Color.White,
    surface = Color(0xFF1A1A1A),
    onSurface = Color.White,
    surfaceVariant = Color(0xFF242424),
    onSurfaceVariant = Color(0xFFD0D0D0),
    outline = Color(0xFF555555)
)

val CallIncomingColor = Color(0xFF4CAF50)
val CallOutgoingColor = Color(0xFFE53935)

@Composable
fun LauncherTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = LauncherColors,
        content = content
    )
}
