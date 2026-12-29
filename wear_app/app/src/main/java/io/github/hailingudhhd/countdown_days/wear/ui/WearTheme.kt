package io.github.hailingudhhd.countdown_days.wear.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

/** Wrist-only visual language: flat OLED surfaces, high contrast, no glass. */
object WearColors {
    val Background = Color(0xFF050708)
    val Surface = Color(0xFF14181B)
    val SurfaceRaised = Color(0xFF1C2226)
    val Mint = Color(0xFF7EE8C5)
    val Coral = Color(0xFFFF8A7A)
    val Amber = Color(0xFFFFD166)
    val TextPrimary = Color(0xFFF2F7F6)
    val TextMuted = Color(0xFF9AA8A5)
    val Divider = Color(0xFF2A3236)
}

private val WearColorScheme = darkColorScheme(
    primary = WearColors.Mint,
    onPrimary = WearColors.Background,
    secondary = WearColors.Amber,
    background = WearColors.Background,
    onBackground = WearColors.TextPrimary,
    surface = WearColors.Surface,
    onSurface = WearColors.TextPrimary,
    error = WearColors.Coral,
)

@Composable
fun WearTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = WearColorScheme, content = content)
}
