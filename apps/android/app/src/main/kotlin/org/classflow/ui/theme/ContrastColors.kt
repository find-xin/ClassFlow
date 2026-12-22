package org.classflow.ui.theme

import androidx.compose.ui.graphics.Color
import kotlin.math.pow

/**
 * WCAG relative-luminance foreground (88% black ink or white), mirroring macOS
 * `Color.preferredForeground`: linearize sRGB with gamma 2.4 and switch at 0.179.
 */
fun Color.preferredForeground(): Color {
    fun linear(channel: Float): Float =
        if (channel <= 0.03928f) channel / 12.92f else ((channel + 0.055f) / 1.055f).pow(2.4f)
    val luminance = 0.2126f * linear(red) + 0.7152f * linear(green) + 0.0722f * linear(blue)
    return if (luminance > 0.179f) Color.Black.copy(alpha = 0.88f) else Color.White
}
