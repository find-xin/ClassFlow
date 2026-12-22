package org.classflow.ui.components

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.statusBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import java.util.concurrent.ConcurrentHashMap
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.PopupPositionProvider
import kotlin.math.roundToInt

/**
 * Placement mirroring macOS `.popover` anchoring:
 * - Under the top-left week title (week picker)
 * - Under the top-right overflow button (quick actions)
 * - Below an arbitrary anchor rect (agenda week picker, target picker)
 * - Near the tapped timetable card / agenda row, using the card bounds when available
 */
enum class MacPopoverPlacement {
    TOP_LEFT_UNDER_HEADER,
    TOP_RIGHT_UNDER_HEADER,
    NEAR_POINT,
    BELOW_RECT_LEFT,
    BELOW_RECT_CENTER,
    ABOVE_RECT_CENTER,
    NEAR_RECT_SIDE
}

/**
 * Tracks the last tap and the last tapped view bounds so wide-screen detail popovers can
 * anchor outside the source card/row like macOS `.popover(arrowEdge:)`.
 */
class MacPopoverAnchorState {
    var point by mutableStateOf<Offset?>(null)
    var bounds by mutableStateOf<Rect?>(null)
    // Detail popovers follow the macOS trigger source: all-day pills / Agenda Hero use
    // `.popover(arrowEdge: .bottom)`, day-view cards pick above/below by vertical position,
    // week-view cards and Agenda list rows open beside the anchor (`trailing`/`leading`).
    var preferBelow by mutableStateOf(false)
    var preferAbove by mutableStateOf(false)
    var forceSide by mutableStateOf(false)
    // Layout coordinates change every scroll frame; keep them out of Snapshot state to avoid
    // per-frame recomposition/invalidation, and bound the cache for long sessions.
    val boundsById: MutableMap<String, Rect> = ConcurrentHashMap()

    fun updateBounds(id: String, rect: Rect) {
        if (boundsById[id] == rect) return
        boundsById[id] = rect
        if (boundsById.size > 512) {
            val quickMenu = if (id == "header_quick_menu") rect else boundsById["header_quick_menu"]
            boundsById.clear()
            if (quickMenu != null) boundsById["header_quick_menu"] = quickMenu
            if (id != "header_quick_menu") boundsById[id] = rect
        }
    }
}

val LocalMacPopoverAnchor = staticCompositionLocalOf<MacPopoverAnchorState?> { null }

class MacPopoverPositionProvider(
    private val placement: MacPopoverPlacement,
    private val marginPx: Int,
    private val topInsetPx: Int,
    private val headerHeightPx: Int = 0,
    private val anchor: Offset? = null,
    private val anchorRect: Rect? = null,
    private val gapPx: Int = 0,
    private val bottomInsetPx: Int = 0
) : PopupPositionProvider {
    override fun calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize
    ): IntOffset {
        val minX = marginPx
        val maxX = (windowSize.width - popupContentSize.width - marginPx).coerceAtLeast(minX)
        val minY = topInsetPx + marginPx
        val maxY = (windowSize.height - bottomInsetPx - popupContentSize.height - marginPx).coerceAtLeast(minY)
        val desired = when (placement) {
            MacPopoverPlacement.TOP_LEFT_UNDER_HEADER ->
                IntOffset(minX, topInsetPx + headerHeightPx)
            MacPopoverPlacement.TOP_RIGHT_UNDER_HEADER ->
                IntOffset(maxX, topInsetPx + headerHeightPx)
            MacPopoverPlacement.BELOW_RECT_LEFT -> {
                val rect = anchorRect
                val x = rect?.left?.roundToInt() ?: minX
                val y = (rect?.bottom?.roundToInt() ?: (topInsetPx + headerHeightPx)) + gapPx
                IntOffset(x, y)
            }
            MacPopoverPlacement.BELOW_RECT_CENTER -> {
                val rect = anchorRect
                val x = ((rect?.center?.x ?: (windowSize.width / 2f)) - popupContentSize.width / 2f).roundToInt()
                val y = (rect?.bottom?.roundToInt() ?: (topInsetPx + headerHeightPx)) + gapPx
                IntOffset(x, y)
            }
            MacPopoverPlacement.NEAR_RECT_SIDE -> {
                val rect = anchorRect
                if (rect != null) {
                    val placeRight = rect.center.x <= windowSize.width / 2f
                    val x = if (placeRight) rect.right + gapPx else rect.left - popupContentSize.width - gapPx
                    val y = rect.center.y - popupContentSize.height * 0.35f
                    IntOffset(x.roundToInt(), y.roundToInt())
                } else {
                    val ax = anchor?.x ?: (windowSize.width / 2f)
                    val ay = anchor?.y ?: (windowSize.height / 2f)
                    val placeRight = ax <= windowSize.width / 2f
                    val x = if (placeRight) ax + gapPx else ax - popupContentSize.width - gapPx
                    val y = ay - popupContentSize.height * 0.30f
                    IntOffset(x.roundToInt(), y.roundToInt())
                }
            }
            MacPopoverPlacement.ABOVE_RECT_CENTER -> {
                // Mirrors SwiftUI `.popover(arrowEdge: .top)`: prefer above the trigger, flip below
                // when there is not enough vertical room.
                val rect = anchorRect
                val x = ((rect?.center?.x ?: (windowSize.width / 2f)) - popupContentSize.width / 2f).roundToInt()
                val above = (rect?.top?.roundToInt() ?: (topInsetPx + headerHeightPx)) - popupContentSize.height - gapPx
                val y = if (above >= minY) {
                    above
                } else {
                    (rect?.bottom?.roundToInt() ?: (topInsetPx + headerHeightPx)) + gapPx
                }
                IntOffset(x, y)
            }
            MacPopoverPlacement.NEAR_POINT -> {
                val rect = anchorRect
                if (rect != null) {
                    if (rect.width > windowSize.width * 0.6f) {
                        // Full-width anchors (agenda hero) open below/above, like `.popover(arrowEdge: .bottom/.top)`.
                        val x = rect.center.x - popupContentSize.width / 2f
                        val below = rect.bottom + gapPx
                        val above = rect.top - popupContentSize.height - gapPx
                        val y = if (below + popupContentSize.height <= windowSize.height - bottomInsetPx - marginPx) below else above
                        IntOffset(x.roundToInt(), y.roundToInt())
                    } else {
                        // macOS picks trailing edge for left-side anchors, leading for right-side.
                        val placeRight = rect.center.x <= windowSize.width / 2f
                        val x = if (placeRight) rect.right + gapPx else rect.left - popupContentSize.width - gapPx
                        val y = rect.center.y - popupContentSize.height * 0.35f
                        IntOffset(x.roundToInt(), y.roundToInt())
                    }
                } else {
                    val ax = anchor?.x ?: (windowSize.width / 2f)
                    val ay = anchor?.y ?: (windowSize.height / 2f)
                    val placeRight = ax <= windowSize.width / 2f
                    val x = if (placeRight) ax + gapPx else ax - popupContentSize.width - gapPx
                    val y = ay - popupContentSize.height * 0.30f
                    IntOffset(x.roundToInt(), y.roundToInt())
                }
            }
        }
        return IntOffset(desired.x.coerceIn(minX, maxX), desired.y.coerceIn(minY, maxY))
    }
}

@Composable
fun rememberMacPopoverPosition(
    placement: MacPopoverPlacement,
    headerHeightDp: Dp = 0.dp,
    marginDp: Dp = 20.dp,
    gapDp: Dp = 18.dp,
    anchor: Offset? = null,
    anchorRect: Rect? = null
): MacPopoverPositionProvider {
    val density = LocalDensity.current
    val statusTop = WindowInsets.statusBars.getTop(density)
    val navBottom = WindowInsets.navigationBars.getBottom(density)
    val marginPx = with(density) { marginDp.roundToPx() }
    val headerPx = with(density) { headerHeightDp.roundToPx() }
    val gapPx = with(density) { gapDp.roundToPx() }
    return remember(placement, marginPx, headerPx, gapPx, statusTop, navBottom, anchor, anchorRect) {
        MacPopoverPositionProvider(
            placement = placement,
            marginPx = marginPx,
            topInsetPx = statusTop,
            headerHeightPx = headerPx,
            anchor = anchor,
            anchorRect = anchorRect,
            gapPx = gapPx,
            bottomInsetPx = navBottom
        )
    }
}
