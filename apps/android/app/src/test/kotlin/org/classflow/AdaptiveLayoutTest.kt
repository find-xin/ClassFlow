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
        assertFalse(compact.usesFloatingCapsule)
        assertFalse(compact.supportsTwoPane)

        val portraitTablet = AdaptiveLayout.forWindow(800f, 1f, 1200f)
        assertEquals(WindowClass.Medium, portraitTablet.windowClass)
        assertFalse(portraitTablet.usesNavigationRail)
        assertTrue(portraitTablet.usesFloatingCapsule)
        assertFalse(portraitTablet.supportsTwoPane)
        assertTrue(portraitTablet.supportsWideTwoPane)

        val landscapeTablet = AdaptiveLayout.forWindow(1216f, 1f, 760f)
        assertEquals(WindowClass.Expanded, landscapeTablet.windowClass)
        assertTrue(landscapeTablet.supportsTwoPane)
        assertTrue(landscapeTablet.usesFloatingCapsule)
        assertFalse(landscapeTablet.usesNavigationRail)
        assertTrue(landscapeTablet.isTabletLayout)
    }

    @Test fun shortWindowsAndLargeFontKeepReadableLayouts() {
        // Phone landscape: width is large but height is short -> stay compact.
        assertEquals(WindowClass.Compact, AdaptiveLayout.forWindow(800f, 1f, 360f).windowClass)
        // Tablet landscape with large font demotes Expanded to Medium.
        assertEquals(WindowClass.Medium, AdaptiveLayout.forWindow(1000f, 1.4f, 760f).windowClass)
        // Split-screen narrow tablet stays compact.
        assertEquals(WindowClass.Compact, AdaptiveLayout.forWindow(540f, 1f, 900f).windowClass)
        // Y900-class 11-inch portrait (853 x 1280 dp) keeps medium single column and reuses the floating capsule.
        val portraitTablet = AdaptiveLayout.forWindow(853f, 1f, 1280f)
        assertEquals(WindowClass.Medium, portraitTablet.windowClass)
        assertFalse(portraitTablet.usesNavigationRail)
        assertTrue(portraitTablet.usesFloatingCapsule)
        assertTrue(portraitTablet.supportsWideTwoPane)
        // Narrow freeform portrait (667dp) stays single column.
        assertFalse(AdaptiveLayout.forWindow(667f, 1f, 890f).supportsWideTwoPane)
        // Same device landscape uses expanded two-pane + macOS-style floating capsule.
        val landscapeTablet = AdaptiveLayout.forWindow(1280f, 1f, 853f)
        assertEquals(WindowClass.Expanded, landscapeTablet.windowClass)
        assertTrue(landscapeTablet.supportsTwoPane)
        assertTrue(landscapeTablet.supportsWideTwoPane)
        assertTrue(landscapeTablet.usesFloatingCapsule)
        assertFalse(landscapeTablet.usesNavigationRail)
    }

    @Test fun largePortraitWindowUsesFloatingCapsuleInsteadOfRail() {
        val largePortrait = AdaptiveLayout.forWindow(1100f, 1f, 1400f)
        assertEquals(WindowClass.Expanded, largePortrait.windowClass)
        assertTrue(largePortrait.supportsTwoPane)
        assertFalse(largePortrait.usesNavigationRail)
        assertTrue(largePortrait.usesFloatingCapsule)
    }
}
