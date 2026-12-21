package org.classflow.widgets

import kotlin.math.pow

/** Consistent foreground for the actual stored RGB, independent of the device resource theme. */
object WidgetCardStyle {
    fun rgb(hex: String): Int {
        val value = hex.removePrefix("#")
        return value.takeLast(6).toLongOrNull(16)?.toInt()?.takeIf { value.length == 6 || value.length == 8 } ?: 0x4F46E5
    }

    fun relativeLuminance(rgb: Int): Double {
        fun linear(channel: Int): Double {
            val value = channel / 255.0
            return if (value <= 0.04045) value / 12.92 else ((value + 0.055) / 1.055).pow(2.4)
        }
        return 0.2126 * linear((rgb shr 16) and 255) + 0.7152 * linear((rgb shr 8) and 255) + 0.0722 * linear(rgb and 255)
    }

    /** WCAG relative luminance picks the higher-contrast foreground between dark ink and white. */
    fun useDarkText(rgb: Int): Boolean = relativeLuminance(rgb) > 0.179

    /** ARGB foreground for a solid badge/background color, using the same WCAG threshold. */
    fun preferredForegroundArgb(backgroundArgb: Int): Int =
        if (useDarkText(backgroundArgb and 0xFFFFFF)) 0xFF1F1F1F.toInt() else 0xFFFFFFFF.toInt()

    /** Mirrors macOS Color.isLight (weighted sRGB luminance > 0.62). */
    fun isLightColor(rgb: Int): Boolean {
        val r = ((rgb shr 16) and 255) / 255f
        val g = ((rgb shr 8) and 255) / 255f
        val b = (rgb and 255) / 255f
        return 0.299f * r + 0.587f * g + 0.114f * b > 0.62f
    }

    /** Mirrors macOS Color.deepShade: each sRGB channel multiplied by 0.45. */
    fun deepShadeArgb(rgb: Int): Int {
        val r = (((rgb shr 16) and 255) * 0.45f).toInt().coerceIn(0, 255)
        val g = (((rgb shr 8) and 255) * 0.45f).toInt().coerceIn(0, 255)
        val b = ((rgb and 255) * 0.45f).toInt().coerceIn(0, 255)
        return (0xFF shl 24) or (r shl 16) or (g shl 8) or b
    }
}
