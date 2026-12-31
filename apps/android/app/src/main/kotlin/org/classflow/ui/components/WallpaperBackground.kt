package org.classflow.ui.components

import android.graphics.BitmapFactory
import android.net.Uri
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext

/**
 * Aesthetic wallpaper background directly cloned from macOS WallpaperBackgroundView.swift.
 * Supported presets:
 * - "default": 默认设置
 * - "aurora": 极光
 * - "lavender": 薰衣草
 * - "midnight": 星空
 * - "warm_cream": 暖阳
 * - "mint": 薄荷
 * - "sky": 天空
 * Supports custom wallpaper image loaded from gallery/storage via customWallpaperUri.
 */
private fun decodeSampledWallpaper(file: java.io.File, maxDimension: Int): android.graphics.Bitmap? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(file.absolutePath, bounds)
    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
    var sample = 1
    var width = bounds.outWidth
    var height = bounds.outHeight
    while (maxOf(width, height) / sample > maxDimension) {
        sample *= 2
    }
    val opts = BitmapFactory.Options().apply { inSampleSize = sample }
    return BitmapFactory.decodeFile(file.absolutePath, opts)
}

private val wallpaperLuminanceCache = java.util.concurrent.ConcurrentHashMap<String, Boolean>()

fun isWallpaperDark(
    preset: String,
    isSystemDark: Boolean,
    usePureColor: Boolean = false,
    customWallpaperUri: String? = null
): Boolean {
    if (usePureColor) return isSystemDark
    if (!customWallpaperUri.isNullOrBlank()) {
        try {
            val file = java.io.File(customWallpaperUri)
            if (file.exists() && file.canRead()) {
                val cacheKey = "${file.absolutePath}:${file.lastModified()}:${file.length()}:${if (isSystemDark) "dark" else "light"}"
                wallpaperLuminanceCache[cacheKey]?.let { return it }
                val bmp = decodeSampledWallpaper(file, 256)
                if (bmp != null) {
                    var totalLum = 0.0
                    var count = 0
                    val w = bmp.width
                    val h = bmp.height
                    // Sample across the whole photo (headers and cards live over both top and bottom).
                    val stepY = maxOf(1, h / 12)
                    val stepX = maxOf(1, w / 12)
                    for (y in 0 until h step stepY) {
                        for (x in 0 until w step stepX) {
                            val pixel = bmp.getPixel(x, y)
                            val r = (pixel shr 16 and 0xFF) / 255.0
                            val g = (pixel shr 8 and 0xFF) / 255.0
                            val b = (pixel and 0xFF) / 255.0
                            totalLum += 0.299 * r + 0.587 * g + 0.114 * b
                            count++
                        }
                    }
                    bmp.recycle()
                    if (count > 0) {
                        // WallpaperBackground applies a black scrim (35% dark theme / 12% light);
                        // judge readability against the actually rendered background.
                        val scrim = if (isSystemDark) 0.35 else 0.12
                        val renderedLum = (totalLum / count) * (1.0 - scrim)
                        val dark = renderedLum < 0.55
                        if (wallpaperLuminanceCache.size > 8) wallpaperLuminanceCache.clear()
                        wallpaperLuminanceCache[cacheKey] = dark
                        return dark
                    }
                }
            }
        } catch (_: Throwable) {}
        return isSystemDark
    }
    // Gradient presets follow the active light/dark palette; only custom photos
    // need luminance sampling to decide whether wallpaper chrome is dark.
    return isSystemDark
}

/** Computes wallpaper luminance off the main thread so startup/recomposition never decodes bitmaps. */
@Composable
fun rememberWallpaperDark(
    preset: String,
    isSystemDark: Boolean,
    usePureColor: Boolean = false,
    customWallpaperUri: String? = null
): Boolean {
    val key = listOf(preset, isSystemDark, usePureColor, customWallpaperUri)
    var dark by remember(key) { mutableStateOf(isSystemDark) }
    LaunchedEffect(key) {
        dark = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            isWallpaperDark(preset, isSystemDark, usePureColor, customWallpaperUri)
        }
    }
    return dark
}

@Composable
fun WallpaperBackground(
    isDark: Boolean = isSystemInDarkTheme(),
    wallpaperPreset: String = "default",
    customWallpaperUri: String? = null,
    usePureColorBackground: Boolean = false,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    val context = LocalContext.current

    // Load a downsampled custom image off the main thread (bounds memory to ~1440px).
    val customBitmap by produceState<android.graphics.Bitmap?>(
        initialValue = null,
        key1 = customWallpaperUri,
        key2 = usePureColorBackground
    ) {
        if (usePureColorBackground || customWallpaperUri.isNullOrBlank()) {
            value = null
        } else {
            value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                try {
                    val file = java.io.File(customWallpaperUri)
                    if (file.exists() && file.canRead()) {
                        decodeSampledWallpaper(file, 1440)
                    } else {
                        val uri = Uri.parse(customWallpaperUri)
                        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                        context.contentResolver.openInputStream(uri)?.use { stream ->
                            BitmapFactory.decodeStream(stream, null, bounds)
                        }
                        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return@withContext null
                        var sample = 1
                        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 1440) sample *= 2
                        context.contentResolver.openInputStream(uri)?.use { stream ->
                            BitmapFactory.decodeStream(
                                stream, null,
                                BitmapFactory.Options().apply { inSampleSize = sample }
                            )
                        }
                    }
                } catch (e: Throwable) {
                    null
                }
            }
        }
    }

    val gradientColors = if (usePureColorBackground) {
        listOf(
            if (isDark) Color(0xFF0E1117) else Color(0xFFECECEC),
            if (isDark) Color(0xFF0E1117) else Color(0xFFECECEC)
        )
    } else if (isDark) {
        when (wallpaperPreset) {
            "aurora" -> listOf(Color(0xFF0A111C), Color(0xFF14223A), Color(0xFF0D332F))
            "mint" -> listOf(Color(0xFF0A1412), Color(0xFF112620), Color(0xFF0E1D19))
            "lavender" -> listOf(Color(0xFF120E1C), Color(0xFF1C152B), Color(0xFF151120))
            "warm_cream" -> listOf(Color(0xFF161311), Color(0xFF221D18), Color(0xFF181512))
            "midnight" -> listOf(Color(0xFF08090C), Color(0xFF0F1117), Color(0xFF060709))
            "sky" -> listOf(Color(0xFF09131E), Color(0xFF0F1D2E), Color(0xFF0B1622))
            else -> listOf(Color(0xFF0D1117), Color(0xFF161B22), Color(0xFF0A0D12))
        }
    } else {
        when (wallpaperPreset) {
            "aurora" -> listOf(Color(0xFFC5D7F2), Color(0xFFD5E6F5), Color(0xFFBFEAE2))
            "mint" -> listOf(Color(0xFFC6E8DB), Color(0xFFDDF4EC), Color(0xFFC3E3D6))
            "lavender" -> listOf(Color(0xFFD6CAEC), Color(0xFFECE4F7), Color(0xFFCFBFE8))
            "warm_cream" -> listOf(Color(0xFFEFE0CE), Color(0xFFF9F2E7), Color(0xFFE8D5BF))
            "midnight" -> listOf(Color(0xFFD0D7E5), Color(0xFFE1E6F0), Color(0xFFC7D0E0))
            "sky" -> listOf(Color(0xFFE0F2FE), Color(0xFFBAE6FD), Color(0xFF7DD3FC))
            else -> listOf(Color(0xFFB7D2EC), Color(0xFFCFE1F6), Color(0xFFB9CCE6))
        }
    }

    val backgroundBrush = Brush.linearGradient(
        colors = gradientColors,
        start = Offset(0f, 0f),
        end = Offset(Float.POSITIVE_INFINITY, Float.POSITIVE_INFINITY)
    )

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(brush = backgroundBrush)
    ) {
        val bitmap = customBitmap
        if (!usePureColorBackground && bitmap != null) {
            Image(
                bitmap = bitmap.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
            // Translucent scrim to protect readability
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = if (isDark) 0.35f else 0.12f))
            )
        } else {
            // Gradient presets use the exact macOS palette without an extra scrim.
        }

        content()
    }
}
