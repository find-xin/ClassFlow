package org.classflow.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.TextUnit

/**
 * macOS-aligned semantic colors layered over Material 3. Interaction primitives
 * (ripple, navigation, sheets, focus rings) stay Android-native.
 */
@Immutable
data class ClassFlowPalette(
    val accent: Color,
    val accentPressed: Color,
    val onAccent: Color,
    val green: Color,
    val amber: Color,
    val windowBg: Color,
    val card: Color,
    val cardElevated: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val textTertiary: Color,
    val separator: Color,
    val fill: Color,
    val fillStrong: Color,
    val isDark: Boolean
)

val LightClassFlowPalette = ClassFlowPalette(
    accent = Color(0xFF007AFF),
    accentPressed = Color(0xFF0062CC),
    onAccent = Color.White,
    green = Color(0xFF1E8E3E),
    amber = Color(0xFFFF9500),
    windowBg = Color(0xFFECECEC),
    card = Color(0xFFFFFFFF),
    cardElevated = Color.White,
    textPrimary = Color(0xFF1D1D1F),
    textSecondary = Color(0xFF6E6E73),
    textTertiary = Color(0xFF8E8E93),
    separator = Color(0xFFE5E5EA),
    fill = Color(0xFF007AFF).copy(alpha = 0.08f),
    fillStrong = Color(0xFF007AFF).copy(alpha = 0.14f),
    isDark = false
)

val DarkClassFlowPalette = ClassFlowPalette(
    accent = Color(0xFF0A84FF),
    accentPressed = Color(0xFF409CFF),
    onAccent = Color.White,
    green = Color(0xFF30D158),
    amber = Color(0xFFFF9F0A),
    windowBg = Color(0xFF1C1C1E),
    card = Color(0xFF2C2C2E),
    cardElevated = Color(0xFF3A3A3C),
    textPrimary = Color(0xFFF5F5F7),
    textSecondary = Color(0xFFA1A1A6),
    textTertiary = Color(0xFF8E8E93),
    separator = Color.White.copy(alpha = 0.12f),
    fill = Color(0xFF0A84FF).copy(alpha = 0.14f),
    fillStrong = Color(0xFF0A84FF).copy(alpha = 0.22f),
    isDark = true
)

val LocalClassFlowPalette = staticCompositionLocalOf { LightClassFlowPalette }

object ClassFlowTheme {
    val colors: ClassFlowPalette
        @Composable get() = LocalClassFlowPalette.current
}

fun lightClassFlowColorScheme(p: ClassFlowPalette = LightClassFlowPalette) = lightColorScheme(
    primary = p.accent,
    onPrimary = p.onAccent,
    primaryContainer = p.fillStrong,
    onPrimaryContainer = p.accent,
    secondary = p.accent,
    onSecondary = p.onAccent,
    secondaryContainer = p.fillStrong,
    onSecondaryContainer = p.textPrimary,
    tertiary = p.green,
    onTertiary = Color.White,
    background = p.windowBg,
    onBackground = p.textPrimary,
    surface = p.card,
    onSurface = p.textPrimary,
    surfaceVariant = Color(0xFFF2F2F7),
    onSurfaceVariant = p.textSecondary,
    surfaceDim = p.windowBg,
    surfaceBright = Color.White,
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = p.card,
    surfaceContainer = p.card,
    surfaceContainerHigh = p.cardElevated,
    surfaceContainerHighest = p.cardElevated,
    outline = p.textTertiary,
    outlineVariant = p.separator,
    error = Color(0xFFFF3B30),
    onError = Color.White
)

fun darkClassFlowColorScheme(p: ClassFlowPalette = DarkClassFlowPalette) = darkColorScheme(
    primary = p.accent,
    onPrimary = p.onAccent,
    primaryContainer = p.fillStrong,
    onPrimaryContainer = p.textPrimary,
    secondary = p.accent,
    onSecondary = p.onAccent,
    secondaryContainer = p.fillStrong,
    onSecondaryContainer = p.textPrimary,
    tertiary = p.green,
    onTertiary = Color.White,
    background = p.windowBg,
    onBackground = p.textPrimary,
    surface = p.card,
    onSurface = p.textPrimary,
    surfaceVariant = Color(0xFF2C2C2E),
    onSurfaceVariant = p.textSecondary,
    surfaceDim = p.windowBg,
    surfaceBright = p.cardElevated,
    surfaceContainerLowest = p.windowBg,
    surfaceContainerLow = p.card,
    surfaceContainer = p.card,
    surfaceContainerHigh = p.cardElevated,
    surfaceContainerHighest = p.cardElevated,
    outline = p.textTertiary,
    outlineVariant = p.separator,
    error = Color(0xFFFF453A),
    onError = Color.White
)

@Composable
fun ClassFlowTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit
) {
    val palette = if (darkTheme) DarkClassFlowPalette else LightClassFlowPalette
    val scheme = if (darkTheme) darkClassFlowColorScheme(palette) else lightClassFlowColorScheme(palette)
    CompositionLocalProvider(LocalClassFlowPalette provides palette) {
        MaterialTheme(
            colorScheme = scheme
        ) {
            // macOS SwiftUI uses natural line height per font size; Material's default
            // bodyLarge 24sp line height made compact labels/rows much taller than the reference.
            CompositionLocalProvider(
                LocalTextStyle provides LocalTextStyle.current.copy(lineHeight = TextUnit.Unspecified)
            ) {
                content()
            }
        }
    }
}
