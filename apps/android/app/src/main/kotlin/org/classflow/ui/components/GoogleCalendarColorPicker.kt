package org.classflow.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.classflow.ui.theme.ClassFlowTheme
import java.util.Locale

val DefaultGoogleCalendarPresets: List<String> = listOf(
    "#FF5A5F",
    "#F4511E",
    "#E4C441",
    "#0B8043",
    "#039BE5",
    "#3F51B5",
    "#7986CB",
    "#8E24AA"
)

private fun hsvColor(h: Float, s: Float, v: Float): Color {
    val argb = android.graphics.Color.HSVToColor(
        floatArrayOf(
            h.coerceIn(0f, 1f) * 360f,
            s.coerceIn(0f, 1f),
            v.coerceIn(0f, 1f)
        )
    )
    return Color(argb)
}

private fun hexFromHsv(h: Float, s: Float, v: Float): String {
    val argb = android.graphics.Color.HSVToColor(
        floatArrayOf(
            h.coerceIn(0f, 1f) * 360f,
            s.coerceIn(0f, 1f),
            v.coerceIn(0f, 1f)
        )
    )
    return String.format(Locale.US, "%06X", 0xFFFFFF and argb)
}

private fun hsvFromHex(hex: String): FloatArray? {
    val clean = hex.trim().replace("#", "")
    if (clean.length != 6) return null
    return runCatching {
        val argb = android.graphics.Color.parseColor("#$clean")
        val hsv = FloatArray(3)
        android.graphics.Color.colorToHSV(argb, hsv)
        floatArrayOf(hsv[0] / 360f, hsv[1], hsv[2])
    }.getOrNull()
}

/**
 * Google Calendar style circular color picker row matching macOS CompactColorPickerRow:
 * - Preset swatches (configurable, default 8 Google Calendar colors).
 * - Selected swatch shows an accent outer ring (no white checkmark).
 * - Current custom color circle when selected is not a preset.
 * - Circular (+) button opening an anchored 220dp custom-color popover below the button,
 *   matching macOS `.popover(arrowEdge: .top)` (non-modal, outside tap/back dismisses).
 */
@Composable
fun GoogleCalendarColorPicker(
    selectedHex: String,
    onColorSelected: (String) -> Unit,
    modifier: Modifier = Modifier,
    presets: List<String> = DefaultGoogleCalendarPresets,
    swatchSize: Dp = 32.dp,
    alignEnd: Boolean = false
) {
    var showCustomDialog by remember { mutableStateOf(false) }
    var anchorRect by remember { mutableStateOf<Rect?>(null) }
    val accent = MaterialTheme.colorScheme.primary
    val containerSize = swatchSize + 6.dp

    val cleanSelected = selectedHex.replace("#", "").uppercase()
    val isCustom = presets.none { it.replace("#", "").uppercase() == cleanSelected }

    Row(
        modifier = modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = if (alignEnd) Arrangement.spacedBy(2.dp, Alignment.End) else Arrangement.spacedBy(2.dp, Alignment.Start),
        verticalAlignment = Alignment.CenterVertically
    ) {
        // 1. Preset Swatches
        presets.forEach { presetHex ->
            val color = parseHexColor(presetHex)
            val isSelected = (cleanSelected == presetHex.replace("#", "").uppercase())

            Box(
                modifier = Modifier
                    .size(containerSize)
                    .clip(CircleShape)
                    .clickable { onColorSelected(presetHex) },
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier
                        .size(swatchSize)
                        .clip(CircleShape)
                        .background(color)
                        .border(
                            width = 0.6.dp,
                            color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.14f),
                            shape = CircleShape
                        )
                )
                if (isSelected) {
                    Box(
                        modifier = Modifier
                            .size(swatchSize + 5.dp)
                            .border(2.dp, accent, CircleShape)
                    )
                }
            }
        }

        // 2. Active Custom Color Swatch
        if (isCustom) {
            val customColor = parseHexColor(selectedHex)
            Box(
                modifier = Modifier
                    .size(containerSize)
                    .clip(CircleShape)
                    .clickable { showCustomDialog = true },
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier
                        .size(swatchSize)
                        .clip(CircleShape)
                        .background(customColor)
                        .border(2.5.dp, Color.White, CircleShape)
                )
            }
        }

        // 3. (+) Add Custom Color Button
        Box(
            modifier = Modifier
                .size(containerSize)
                .clip(CircleShape)
                .onGloballyPositioned { anchorRect = it.boundsInRoot() }
                .clickable { showCustomDialog = true },
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier
                    .size(swatchSize)
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f))
                    .border(
                        width = 1.dp,
                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.20f),
                        shape = CircleShape
                    ),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Default.Add,
                    contentDescription = "自定义颜色",
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(swatchSize * 0.45f)
                )
            }
        }
    }

    if (showCustomDialog) {
        AnchoredCustomColorPopup(
            anchorRect = anchorRect,
            initialHex = selectedHex,
            onDismiss = { showCustomDialog = false },
            onConfirm = { hex ->
                onColorSelected(hex)
                showCustomDialog = false
            }
        )
    }
}

@Composable
fun AnchoredCustomColorPopup(
    anchorRect: Rect?,
    initialHex: String,
    onDismiss: () -> Unit,
    onConfirm: (String) -> Unit
) {
    val palette = ClassFlowTheme.colors
    val popupPosition = rememberMacPopoverPosition(
        placement = MacPopoverPlacement.ABOVE_RECT_CENTER,
        marginDp = 12.dp,
        gapDp = 8.dp,
        anchorRect = anchorRect
    )
    Popup(
        popupPositionProvider = popupPosition,
        onDismissRequest = onDismiss,
        properties = PopupProperties(
            focusable = true,
            dismissOnBackPress = true,
            dismissOnClickOutside = true
        )
    ) {
        Box(modifier = Modifier.padding(10.dp)) {
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = frostPopoverColor(palette.isDark),
                border = BorderStroke(0.6.dp, frostPopoverBorder(palette.isDark)),
                shadowElevation = 16.dp,
                tonalElevation = 0.dp,
                modifier = Modifier.width(220.dp)
            ) {
                CustomColorPopoverContent(
                    initialHex = initialHex,
                    onDismiss = onDismiss,
                    onConfirm = onConfirm
                )
            }
        }
    }
}

@Composable
fun CustomColorPopoverContent(
    initialHex: String,
    onDismiss: () -> Unit,
    onConfirm: (String) -> Unit
) {
    val palette = ClassFlowTheme.colors
    val accent = MaterialTheme.colorScheme.primary
    val onSurface = MaterialTheme.colorScheme.onSurface
    val textSecondary = palette.textSecondary
    val initialClean = initialHex.replace("#", "").trim().uppercase().take(6)
    val initialHsv = remember(initialHex) { hsvFromHex(initialClean) }
    var hue by remember { mutableFloatStateOf(initialHsv?.getOrNull(0) ?: 0.58f) }
    var saturation by remember { mutableFloatStateOf(initialHsv?.getOrNull(1) ?: 0.65f) }
    var brightness by remember { mutableFloatStateOf(initialHsv?.getOrNull(2) ?: 0.85f) }
    var hexInput by remember { mutableStateOf(if (initialClean.length == 6) initialClean else hexFromHsv(hue, saturation, brightness)) }
    val previewColor = hsvColor(hue, saturation, brightness)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(glassSheenBrush(palette.isDark))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text(
            text = "选择自定义颜色",
            fontSize = 13.sp,
            fontWeight = FontWeight.Bold,
            color = palette.textPrimary
        )

        // 1. 2D Saturation-Brightness Spectrum Box
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(120.dp)
                .clip(RoundedCornerShape(8.dp))
                .background(hsvColor(hue, 1f, 1f))
                .pointerInput(hue) {
                    val boxW = size.width.toFloat().coerceAtLeast(1f)
                    val boxH = size.height.toFloat().coerceAtLeast(1f)
                    fun updateAt(x: Float, y: Float) {
                        val ns = (x / boxW).coerceIn(0f, 1f)
                        val nv = (1f - y / boxH).coerceIn(0f, 1f)
                        saturation = ns
                        brightness = nv
                        hexInput = hexFromHsv(hue, ns, nv)
                    }
                    detectDragGestures(
                        onDragStart = { updateAt(it.x, it.y) },
                        onDrag = { change, _ -> updateAt(change.position.x, change.position.y) }
                    )
                }
                .pointerInput(hue) {
                    val boxW = size.width.toFloat().coerceAtLeast(1f)
                    val boxH = size.height.toFloat().coerceAtLeast(1f)
                    detectTapGestures { offset ->
                        val ns = (offset.x / boxW).coerceIn(0f, 1f)
                        val nv = (1f - offset.y / boxH).coerceIn(0f, 1f)
                        saturation = ns
                        brightness = nv
                        hexInput = hexFromHsv(hue, ns, nv)
                    }
                }
        ) {
            Canvas(modifier = Modifier.fillMaxSize()) {
                drawRect(brush = Brush.horizontalGradient(listOf(Color.White, Color.Transparent)))
                drawRect(brush = Brush.verticalGradient(listOf(Color.Transparent, Color.Black)))
                val cx = size.width * saturation
                val cy = size.height * (1f - brightness)
                drawCircle(
                    color = Color.White,
                    radius = 7.dp.toPx(),
                    center = Offset(cx, cy),
                    style = androidx.compose.ui.graphics.drawscope.Stroke(width = 2.dp.toPx())
                )
                drawCircle(
                    color = previewColor,
                    radius = 5.5.dp.toPx(),
                    center = Offset(cx, cy)
                )
            }
        }

        // 2. Rainbow Hue Slider
        val hueColors = listOf(
            Color(0xFFFF0000), Color(0xFFFFFF00), Color(0xFF00FF00),
            Color(0xFF00FFFF), Color(0xFF0000FF), Color(0xFFFF00FF), Color(0xFFFF0000)
        )
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(14.dp)
                .clip(CircleShape)
                .pointerInput(Unit) {
                    val boxW = size.width.toFloat().coerceAtLeast(1f)
                    detectDragGestures(
                        onDragStart = {
                            val nh = (it.x / boxW).coerceIn(0f, 1f)
                            hue = nh
                            hexInput = hexFromHsv(nh, saturation, brightness)
                        },
                        onDrag = { change, _ ->
                            val nh = (change.position.x / boxW).coerceIn(0f, 1f)
                            hue = nh
                            hexInput = hexFromHsv(nh, saturation, brightness)
                        }
                    )
                }
                .pointerInput(Unit) {
                    val boxW = size.width.toFloat().coerceAtLeast(1f)
                    detectTapGestures { offset ->
                        val nh = (offset.x / boxW).coerceIn(0f, 1f)
                        hue = nh
                        hexInput = hexFromHsv(nh, saturation, brightness)
                    }
                }
        ) {
            drawRoundRect(
                brush = Brush.horizontalGradient(hueColors),
                cornerRadius = CornerRadius(size.height / 2f, size.height / 2f)
            )
            val cx = (size.width * hue).coerceIn(7.dp.toPx(), size.width - 7.dp.toPx())
            drawCircle(
                color = Color.White,
                radius = 7.dp.toPx(),
                center = Offset(cx, size.height / 2f)
            )
            drawCircle(
                color = Color.Black.copy(alpha = 0.18f),
                radius = 7.dp.toPx(),
                center = Offset(cx, size.height / 2f),
                style = androidx.compose.ui.graphics.drawscope.Stroke(width = 0.6.dp.toPx())
            )
        }

        // 3. Preview & HEX input
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(26.dp)
                    .clip(CircleShape)
                    .background(previewColor)
                    .border(1.5.dp, Color.White.copy(alpha = 0.8f), CircleShape)
            )
            Text(
                text = "HEX",
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                color = textSecondary
            )
            Row(
                modifier = Modifier
                    .weight(1f)
                    .height(28.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .background(onSurface.copy(alpha = 0.06f))
                    .border(0.5.dp, onSurface.copy(alpha = 0.12f), RoundedCornerShape(6.dp))
                    .padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "#",
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.Bold,
                    fontFamily = FontFamily.Monospace,
                    color = textSecondary
                )
                BasicTextField(
                    value = hexInput,
                    onValueChange = { input ->
                        val filtered = input.replace("#", "").filter {
                            it.isDigit() || it in 'A'..'F' || it in 'a'..'f'
                        }.take(6).uppercase()
                        hexInput = filtered
                        if (filtered.length == 6) {
                            hsvFromHex(filtered)?.let { values ->
                                hue = values[0]
                                saturation = values[1]
                                brightness = values[2]
                            }
                        }
                    },
                    singleLine = true,
                    textStyle = TextStyle(
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                        fontFamily = FontFamily.Monospace,
                        color = palette.textPrimary
                    ),
                    cursorBrush = SolidColor(accent),
                    modifier = Modifier
                        .weight(1f)
                        .padding(start = 2.dp)
                )
            }
        }

        HorizontalDivider(color = palette.separator.copy(alpha = 0.8f))

        // 4. Cancel & Save Action Buttons
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = "取消",
                fontSize = 12.sp,
                color = textSecondary,
                modifier = Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .clickable(onClick = onDismiss)
                    .padding(horizontal = 4.dp, vertical = 4.dp)
            )
            Surface(
                onClick = {
                    val finalHex = if (hexInput.length == 6) hexInput else hexFromHsv(hue, saturation, brightness)
                    onConfirm("#$finalHex")
                },
                shape = RoundedCornerShape(6.dp),
                color = accent,
                contentColor = Color.White,
                tonalElevation = 0.dp
            ) {
                Box(
                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "保存",
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Color.White
                    )
                }
            }
        }
    }
}

private val colorHexCache = java.util.concurrent.ConcurrentHashMap<String, Color>(64)

fun parseHexColor(hex: String, fallback: Color = Color(0xFF007AFF)): Color {
    val cached = colorHexCache[hex]
    if (cached != null) return cached
    val parsed = try {
        val clean = if (hex.startsWith("#")) hex else "#$hex"
        Color(android.graphics.Color.parseColor(clean))
    } catch (_: Throwable) {
        fallback
    }
    if (colorHexCache.size >= 512) {
        colorHexCache.clear()
    }
    colorHexCache[hex] = parsed
    return parsed
}
