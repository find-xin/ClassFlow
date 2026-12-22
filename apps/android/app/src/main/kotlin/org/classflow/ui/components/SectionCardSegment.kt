package org.classflow.ui.components

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * Draws one vertical slice of a single rounded card so a LazyColumn can virtualize its
 * rows without visually splitting the card. The first slice owns the top corners, the
 * last slice owns the bottom corners, and middle slices keep only side hairlines.
 */
fun Modifier.sectionCardSegment(
    isFirst: Boolean,
    isLast: Boolean,
    fill: Color,
    border: Color,
    radius: Dp = 16.dp,
    borderWidth: Dp = 0.6.dp
): Modifier = drawBehind {
    val r = radius.toPx()
    val bw = borderWidth.toPx()
    val w = size.width
    val h = size.height
    val topR = if (isFirst) r else 0f
    val bottomR = if (isLast) r else 0f
    fun corner(value: Float) = CornerRadius(value, value)
    val background = Path().apply {
        addRoundRect(
            RoundRect(
                left = 0f,
                top = 0f,
                right = w,
                bottom = h,
                topLeftCornerRadius = corner(topR),
                topRightCornerRadius = corner(topR),
                bottomRightCornerRadius = corner(bottomR),
                bottomLeftCornerRadius = corner(bottomR)
            )
        )
    }
    drawPath(background, fill)
    if (bw <= 0f) return@drawBehind
    val half = bw / 2f
    // Side hairlines run continuously across adjacent slices.
    drawLine(border, Offset(half, topR), Offset(half, h - bottomR), bw)
    drawLine(border, Offset(w - half, topR), Offset(w - half, h - bottomR), bw)
    if (isFirst) {
        val topPath = Path().apply {
            moveTo(half, topR + half)
            arcTo(
                rect = Rect(half, half, half + topR * 2f, half + topR * 2f),
                startAngleDegrees = 180f,
                sweepAngleDegrees = 90f,
                forceMoveTo = false
            )
            lineTo(w - topR - half, half)
            arcTo(
                rect = Rect(w - half - topR * 2f, half, w - half, half + topR * 2f),
                startAngleDegrees = 270f,
                sweepAngleDegrees = 90f,
                forceMoveTo = false
            )
        }
        drawPath(topPath, border, style = Stroke(bw, cap = StrokeCap.Butt))
    }
    if (isLast) {
        val bottomPath = Path().apply {
            moveTo(half, h - bottomR - half)
            arcTo(
                rect = Rect(half, h - half - bottomR * 2f, half + bottomR * 2f, h - half),
                startAngleDegrees = 180f,
                sweepAngleDegrees = -90f,
                forceMoveTo = false
            )
            lineTo(w - bottomR - half, h - half)
            arcTo(
                rect = Rect(w - half - bottomR * 2f, h - half - bottomR * 2f, w - half, h - half),
                startAngleDegrees = 90f,
                sweepAngleDegrees = -90f,
                forceMoveTo = false
            )
        }
        drawPath(bottomPath, border, style = Stroke(bw, cap = StrokeCap.Butt))
    }
}
