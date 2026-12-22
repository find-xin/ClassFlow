package org.classflow

import androidx.compose.ui.graphics.Color
import org.classflow.ui.settings.skinPresets
import org.classflow.ui.theme.DarkClassFlowPalette
import org.classflow.ui.theme.LightClassFlowPalette
import org.classflow.ui.theme.darkClassFlowColorScheme
import org.classflow.ui.theme.lightClassFlowColorScheme
import org.classflow.ui.theme.preferredForeground
import org.classflow.widgets.WidgetPalette
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class Build85ColorParityTest {

    @Test
    fun preferredForegroundUsesWcagGamma24LikeMac() {
        val pastelInk = Color(0xFF56A3A6).preferredForeground()
        assertEquals(0f, pastelInk.red, 0.0001f)
        assertEquals(0f, pastelInk.green, 0.0001f)
        assertEquals(0f, pastelInk.blue, 0.0001f)
        assertEquals(0.88f, pastelInk.alpha, 0.01f)

        val darkInk = Color(0xFF1F1F1F).preferredForeground()
        assertEquals(Color.White, darkInk)
        val defaultEvent = Color(0xFFFF5A5F).preferredForeground()
        assertEquals(0f, defaultEvent.red, 0.0001f)
        assertEquals(0f, defaultEvent.green, 0.0001f)
        assertEquals(0f, defaultEvent.blue, 0.0001f)
        assertEquals(0.88f, defaultEvent.alpha, 0.01f)
    }

    @Test
    fun widgetPaletteMatchesMacNeutralTones() {
        assertEquals(0xF8FEFEFE.toInt(), WidgetPalette.LightContainerArgb)
        assertEquals(0xF01C1C1E.toInt(), WidgetPalette.DarkContainerArgb)
        assertEquals(0xFF1F1F1F.toInt(), WidgetPalette.LightPrimaryArgb)
        assertEquals(0xFFFFFFFF.toInt(), WidgetPalette.DarkPrimaryArgb)
        assertEquals(0xFF8A8A8E.toInt(), WidgetPalette.LightSecondaryArgb)
        assertEquals(0xFF98989D.toInt(), WidgetPalette.DarkSecondaryArgb)
        assertEquals(0xFF1F1F1F.toInt(), WidgetPalette.LightBadgeArgb)
        assertEquals(0xFFE86C62.toInt(), WidgetPalette.DarkBadgeArgb)
        assertEquals(0xFFFF3B30.toInt(), WidgetPalette.NowLineArgb)
    }

    @Test
    fun widgetPaletteHelpersStayNeutral() {
        assertEquals(Color(0xF8FEFEFE), WidgetPalette.container(false))
        assertEquals(Color(0xF01C1C1E), WidgetPalette.container(true))
        assertEquals(Color(0xFF1F1F1F), WidgetPalette.primary(false))
        assertEquals(Color(0xFFFFFFFF), WidgetPalette.primary(true))
        assertEquals(Color(0xFF8A8A8E), WidgetPalette.secondary(false))
        assertEquals(Color(0xFF98989D), WidgetPalette.secondary(true))
        assertEquals(Color(0xFF1F1F1F), WidgetPalette.badgeInk(true))
        assertEquals(Color.White, WidgetPalette.badgeInk(false))

        val lightDivider = WidgetPalette.divider(false)
        assertTrue(lightDivider.red == lightDivider.green && lightDivider.green == lightDivider.blue)
        assertEquals(0.08f, lightDivider.alpha, 0.003f)
        assertEquals(0.05f, WidgetPalette.hairline(true).alpha, 0.003f)
        assertEquals(0.035f, WidgetPalette.todayColumnTint(false).alpha, 0.003f)
        assertEquals(0.014f, WidgetPalette.columnTint(false).alpha, 0.003f)
        assertEquals(0.10f, WidgetPalette.gridLine(true, edge = true).alpha, 0.003f)
        assertEquals(0.06f, WidgetPalette.gridLine(true, edge = false).alpha, 0.003f)
    }

    @Test
    fun appColorSchemeUsesAppleSystemTokens() {
        val light = lightClassFlowColorScheme(LightClassFlowPalette)
        assertEquals(Color(0xFF007AFF), light.primary)
        assertEquals(Color(0xFFF2F2F7), light.surfaceVariant)
        assertEquals(Color(0xFFFF3B30), light.error)
        assertEquals(Color(0xFF1E8E3E), LightClassFlowPalette.green)

        val dark = darkClassFlowColorScheme(DarkClassFlowPalette)
        assertEquals(Color(0xFF0A84FF), dark.primary)
        assertEquals(Color(0xFF2C2C2E), dark.surfaceVariant)
        assertEquals(Color(0xFFFF453A), dark.error)
        assertEquals(Color(0xFF30D158), DarkClassFlowPalette.green)
    }

    @Test
    fun skinPresetsMatchMacWallpaperGradients() {
        data class Expected(
            val id: String,
            val light: List<Long>,
            val dark: List<Long>
        )
        val expected = listOf(
            Expected(
                "default",
                listOf(0xFFB7D2EC, 0xFFCFE1F6, 0xFFB9CCE6),
                listOf(0xFF0D1117, 0xFF161B22, 0xFF0A0D12)
            ),
            Expected(
                "aurora",
                listOf(0xFFC5D7F2, 0xFFD5E6F5, 0xFFBFEAE2),
                listOf(0xFF0A111C, 0xFF14223A, 0xFF0D332F)
            ),
            Expected(
                "midnight",
                listOf(0xFFD0D7E5, 0xFFE1E6F0, 0xFFC7D0E0),
                listOf(0xFF08090C, 0xFF0F1117, 0xFF060709)
            ),
            Expected(
                "warm_cream",
                listOf(0xFFEFE0CE, 0xFFF9F2E7, 0xFFE8D5BF),
                listOf(0xFF161311, 0xFF221D18, 0xFF181512)
            ),
            Expected(
                "mint",
                listOf(0xFFC6E8DB, 0xFFDDF4EC, 0xFFC3E3D6),
                listOf(0xFF0A1412, 0xFF112620, 0xFF0E1D19)
            ),
            Expected(
                "lavender",
                listOf(0xFFD6CAEC, 0xFFECE4F7, 0xFFCFBFE8),
                listOf(0xFF120E1C, 0xFF1C152B, 0xFF151120)
            ),
            Expected(
                "sky",
                listOf(0xFFE0F2FE, 0xFFBAE6FD, 0xFF7DD3FC),
                listOf(0xFF09131E, 0xFF0F1D2E, 0xFF0B1622)
            )
        )
        assertEquals(expected.map { it.id }, skinPresets.map { it.id })
        expected.forEach { exp ->
            val preset = skinPresets.first { it.id == exp.id }
            assertEquals("$exp.id light colors", exp.light.map { Color(it) }, preset.lightColors)
            assertEquals("$exp.id dark colors", exp.dark.map { Color(it) }, preset.darkColors)
        }
    }
}
