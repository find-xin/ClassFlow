package org.classflow

import org.classflow.ui.components.AdaptiveLayout
import org.classflow.ui.components.WindowClass
import org.junit.Assert.*
import org.junit.Test

class AdaptiveLayoutTest {
    @Test fun tabletUsesAvailableWindowRatherThanDeviceIdentity() {
        assertTrue(AdaptiveLayout.forWindow(1280f).desktopToolbar)
        assertTrue(AdaptiveLayout.forWindow(840f).desktopToolbar)
        assertFalse(AdaptiveLayout.forWindow(839f).desktopToolbar)
        assertFalse(AdaptiveLayout.forWindow(600f).desktopToolbar)
        assertFalse(AdaptiveLayout.forWindow(393f).desktopToolbar)
    }

    @Test fun largeTextFallsBackBeforeToolbarOverflows() {
        assertFalse(AdaptiveLayout.forWindow(1000f, 1.5f).desktopToolbar)
        assertTrue(AdaptiveLayout.forWindow(1280f, 1.5f).desktopToolbar)
        assertFalse(AdaptiveLayout.forWindow(800f, 0.85f).desktopToolbar)
    }

    @Test fun widthClassesSelectBottomRailAndTwoPane() {
        val compact = AdaptiveLayout.forWindow(393f, 1f, 800f)
        assertEquals(WindowClass.Compact, compact.windowClass)
        assertFalse(compact.usesNavigationRail)
        assertFalse(compact.supportsTwoPane)

        val portraitTablet = AdaptiveLayout.forWindow(800f, 1f, 1200f)
        assertEquals(WindowClass.Medium, portraitTablet.windowClass)
        assertTrue(portraitTablet.usesNavigationRail)
        assertFalse(portraitTablet.supportsTwoPane)

        val landscapeTablet = AdaptiveLayout.forWindow(1216f, 1f, 760f)
        assertEquals(WindowClass.Expanded, landscapeTablet.windowClass)
        assertTrue(landscapeTablet.supportsTwoPane)
    }

    @Test fun shortWindowsAndLargeFontKeepReadableLayouts() {
        // Phone landscape: width is large but height is short -> stay compact.
        assertEquals(WindowClass.Compact, AdaptiveLayout.forWindow(800f, 1f, 360f).windowClass)
        // Tablet landscape with large font demotes Expanded to Medium.
        assertEquals(WindowClass.Medium, AdaptiveLayout.forWindow(1000f, 1.4f, 760f).windowClass)
        // Split-screen narrow tablet stays compact.
        assertEquals(WindowClass.Compact, AdaptiveLayout.forWindow(540f, 1f, 900f).windowClass)
    }
}
