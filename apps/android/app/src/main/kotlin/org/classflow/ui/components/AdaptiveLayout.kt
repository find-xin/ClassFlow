package org.classflow.ui.components

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.windowsizeclass.WindowWidthSizeClass
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity

/** Material 3 window classes, with large system text and short windows demoted safely. */
enum class WindowClass { Compact, Medium, Expanded }

data class AdaptiveLayout(
    val windowClass: WindowClass = WindowClass.Compact,
    val isPortrait: Boolean = false,
    /** True on portrait tablets wide enough for macOS-style two-column Agenda content. */
    val supportsWideTwoPane: Boolean = false
) {
    val isCompact: Boolean get() = windowClass == WindowClass.Compact
    val isMedium: Boolean get() = windowClass == WindowClass.Medium
    val isExpanded: Boolean get() = windowClass == WindowClass.Expanded
    val isTabletLayout: Boolean get() = windowClass != WindowClass.Compact

    /**
     * Tablets (Medium/Expanded, landscape or portrait) reuse the floating bottom capsule;
     * only compact windows keep the Material bottom bar. The old portrait navigation rail
     * was removed so orientation no longer changes the primary navigation placement.
     */
    val usesFloatingCapsule: Boolean get() = windowClass != WindowClass.Compact
    val usesNavigationRail: Boolean get() = false
    val supportsTwoPane: Boolean get() = windowClass == WindowClass.Expanded
    val maxContentWidthDp: Int get() = if (windowClass == WindowClass.Expanded) 1280 else 760

    // Legacy names retained for existing grid screens while they migrate to WindowClass.
    val desktopToolbar: Boolean get() = isExpanded
    val axisWidth: Int get() = 44
    val gridPadding: Int get() = when (windowClass) {
        WindowClass.Expanded -> 10
        WindowClass.Medium -> 12
        WindowClass.Compact -> 12
    }

    companion object {
        fun forWindow(widthDp: Float, fontScale: Float = 1f, heightDp: Float = 800f): AdaptiveLayout {
            val scale = fontScale.coerceAtLeast(1f)
            val effectiveWidth = widthDp / scale
            val isPortrait = heightDp > widthDp
            val isSmallPortraitTablet = isPortrait && effectiveWidth < 1000f
            val windowClass = when {
                effectiveWidth >= 840f && heightDp >= 480f && !isSmallPortraitTablet -> WindowClass.Expanded
                effectiveWidth >= 600f && heightDp >= 400f -> WindowClass.Medium
                else -> WindowClass.Compact
            }
            return AdaptiveLayout(
                windowClass,
                isPortrait,
                supportsWideTwoPane = effectiveWidth >= 760f && heightDp >= 480f
            )
        }

        fun fromWindowSizeClass(
            widthClass: WindowWidthSizeClass,
            widthDp: Float,
            heightDp: Float,
            fontScale: Float = 1f
        ): AdaptiveLayout {
            val base = when (widthClass) {
                WindowWidthSizeClass.Expanded -> WindowClass.Expanded
                WindowWidthSizeClass.Medium -> WindowClass.Medium
                else -> WindowClass.Compact
            }
            // Font scaling and very short landscape windows must not force cramped multi-pane layouts.
            val effectiveWidth = widthDp / fontScale.coerceAtLeast(1f)
            val isPortrait = heightDp > widthDp
            val isSmallPortraitTablet = isPortrait && effectiveWidth < 1000f
            val guarded = when (base) {
                WindowClass.Expanded -> when {
                    heightDp < 480f || effectiveWidth < 720f || isSmallPortraitTablet -> WindowClass.Medium
                    else -> WindowClass.Expanded
                }
                WindowClass.Medium -> when {
                    heightDp < 400f || effectiveWidth < 520f -> WindowClass.Compact
                    else -> WindowClass.Medium
                }
                WindowClass.Compact -> WindowClass.Compact
            }
            return AdaptiveLayout(
                guarded,
                isPortrait,
                supportsWideTwoPane = effectiveWidth >= 760f && heightDp >= 480f
            )
        }
    }
}

val LocalAdaptiveLayout = staticCompositionLocalOf { AdaptiveLayout() }

@Composable
fun AdaptiveLayoutProvider(
    widthSizeClass: WindowWidthSizeClass? = null,
    content: @Composable () -> Unit
) {
    val fontScale = LocalDensity.current.fontScale
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val widthDp = maxWidth.value
        val heightDp = maxHeight.value
        val layout = if (widthSizeClass != null) {
            AdaptiveLayout.fromWindowSizeClass(widthSizeClass, widthDp, heightDp, fontScale)
        } else {
            AdaptiveLayout.forWindow(widthDp, fontScale, heightDp)
        }
        CompositionLocalProvider(LocalAdaptiveLayout provides layout) { content() }
    }
}
