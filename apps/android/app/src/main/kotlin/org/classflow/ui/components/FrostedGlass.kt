package org.classflow.ui.components

import android.os.Build
import android.view.View
import android.view.WindowManager
import androidx.annotation.RequiresApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogWindowProvider

/**
 * Applies Android 12+ cross-window blur behind the current Dialog/Popup when the device has
 * cross-window blur enabled. Falls back silently to the translucent glass fills elsewhere.
 */
@Composable
fun GlassBackdropBlur(radiusDp: Dp = 18.dp) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
    val view = LocalView.current
    val density = LocalDensity.current
    val radiusPx = with(density) { radiusDp.roundToPx().coerceAtLeast(1) }
    SideEffect {
        runCatching { applyCrossWindowBlur(view, radiusPx) }
    }
}

@RequiresApi(Build.VERSION_CODES.S)
private fun applyCrossWindowBlur(view: View, radiusPx: Int) {
    val window = (view.parent as? DialogWindowProvider)?.window ?: return
    val wm = view.context.getSystemService(WindowManager::class.java) ?: return
    if (!wm.isCrossWindowBlurEnabled) return
    window.addFlags(WindowManager.LayoutParams.FLAG_BLUR_BEHIND)
    val lp = window.attributes
    lp.flags = lp.flags or WindowManager.LayoutParams.FLAG_BLUR_BEHIND
    lp.setBlurBehindRadius(radiusPx)
    window.attributes = lp
    window.setBackgroundBlurRadius(radiusPx)
}

/** Translucent macOS `.ultraThinMaterial`-style surface colors for anchored popovers. */
fun frostPopoverColor(isDark: Boolean): Color =
    // Compose Popup cannot request cross-window blur, so keep the glass nearly opaque to stop
    // underlying timetable rows/cards bleeding through (macOS popovers are blurred).
    if (isDark) Color(0xFF202022).copy(alpha = 0.97f) else Color(0xFFF7F7F7).copy(alpha = 0.985f)

fun frostPopoverBorder(isDark: Boolean): Color =
    if (isDark) Color.White.copy(alpha = 0.14f) else Color.White.copy(alpha = 0.72f)

fun glassPillBrush(isDark: Boolean): Brush =
    if (isDark) {
        Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.13f), Color.White.copy(alpha = 0.06f)))
    } else {
        Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.88f), Color.White.copy(alpha = 0.60f)))
    }

fun glassPillBorder(isDark: Boolean): Color =
    if (isDark) Color.White.copy(alpha = 0.14f) else Color.White.copy(alpha = 0.72f)

/** macOS `.classFlowPill(.material)` / `.ultraThinMaterial` capsule fill. */
fun Modifier.glassPill(shape: Shape, isDark: Boolean): Modifier = this
    .background(glassPillBrush(isDark), shape)
    .border(0.6.dp, glassPillBorder(isDark), shape)

fun glassSheenBrush(isDark: Boolean): Brush = Brush.verticalGradient(
    listOf(
        if (isDark) Color.White.copy(alpha = 0.09f) else Color.White.copy(alpha = 0.30f),
        Color.Transparent
    )
)

fun Modifier.glassSheen(shape: Shape, isDark: Boolean): Modifier = this
    .background(glassSheenBrush(isDark), shape)
