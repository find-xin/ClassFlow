package org.classflow.widgets

import androidx.compose.ui.graphics.Color

/**
 * Neutral Apple-system palette shared by Glance widgets and in-app previews.
 * Mirrors macOS WidgetFrostedBackground (light #FEFEFE / dark #1C1C1E) and the
 * SwiftUI primary/secondary label colors sampled from the macOS widget showcase.
 */
object WidgetPalette {
    val LightContainerArgb: Int = 0xF8FEFEFE.toInt()
    val DarkContainerArgb: Int = 0xF01C1C1E.toInt()
    val LightPrimaryArgb: Int = 0xFF1F1F1F.toInt()
    val DarkPrimaryArgb: Int = 0xFFFFFFFF.toInt()
    val LightSecondaryArgb: Int = 0xFF8A8A8E.toInt()
    val DarkSecondaryArgb: Int = 0xFF98989D.toInt()
    val LightSeparatorArgb: Int = 0xFFE5E5EA.toInt()
    val DarkSeparatorArgb: Int = 0xFF38383A.toInt()
    val LightBadgeArgb: Int = 0xFF1F1F1F.toInt()
    val DarkBadgeArgb: Int = 0xFFE86C62.toInt()
    val SuccessGreenArgb: Int = 0xFF34C759.toInt()
    val OngoingInkLightArgb: Int = 0xFF248A3D.toInt()
    val OngoingInkDarkArgb: Int = 0xFF30D158.toInt()
    val UpcomingInkLightArgb: Int = 0xFFD97706.toInt()
    val UpcomingInkDarkArgb: Int = 0xFFFFB340.toInt()
    val UpcomingOrangeArgb: Int = 0xFFFF9500.toInt()
    val NowLineArgb: Int = 0xFFFF3B30.toInt()

    val LightContainer: Color = Color(LightContainerArgb)
    val DarkContainer: Color = Color(DarkContainerArgb)
    val LightPrimary: Color = Color(LightPrimaryArgb)
    val LightBadge: Color = Color(LightBadgeArgb)
    val DarkBadge: Color = Color(DarkBadgeArgb)
    val SuccessGreen: Color = Color(SuccessGreenArgb)
    val UpcomingOrange: Color = Color(UpcomingOrangeArgb)
    val NowLine: Color = Color(NowLineArgb)

    fun container(isDark: Boolean): Color = if (isDark) DarkContainer else LightContainer

    /** SwiftUI Color.primary: near-black label ink in light, white in dark. */
    fun primary(isDark: Boolean): Color = Color(if (isDark) DarkPrimaryArgb else LightPrimaryArgb)

    /** SwiftUI Color.secondary: Apple secondary label tone. */
    fun secondary(isDark: Boolean): Color = Color(if (isDark) DarkSecondaryArgb else LightSecondaryArgb)

    fun badge(isDark: Boolean): Color = if (isDark) DarkBadge else LightBadge

    fun badgeInk(isDark: Boolean): Color = if (isDark) Color(LightPrimaryArgb) else Color.White

    fun chipBackground(isDark: Boolean): Color = primary(isDark).copy(alpha = 0.06f)

    fun divider(isDark: Boolean): Color = primary(isDark).copy(alpha = 0.08f)

    fun hairline(isDark: Boolean): Color = primary(isDark).copy(alpha = 0.05f)

    fun stripBackground(isDark: Boolean): Color = primary(isDark).copy(alpha = 0.03f)

    fun columnTint(isDark: Boolean): Color = primary(isDark).copy(alpha = 0.014f)

    fun todayColumnTint(isDark: Boolean): Color = primary(isDark).copy(alpha = 0.035f)

    fun todayHeaderCellTint(isDark: Boolean): Color = primary(isDark).copy(alpha = 0.05f)

    fun gridLine(isDark: Boolean, edge: Boolean): Color =
        primary(isDark).copy(alpha = if (edge) 0.10f else 0.06f)

    fun ongoingInk(isDark: Boolean): Color = Color(if (isDark) OngoingInkDarkArgb else OngoingInkLightArgb)

    fun upcomingInk(isDark: Boolean): Color = Color(if (isDark) UpcomingInkDarkArgb else UpcomingInkLightArgb)
}
