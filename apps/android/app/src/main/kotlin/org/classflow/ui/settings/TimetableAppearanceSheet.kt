package org.classflow.ui.settings

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.data.model.AppSettings
import org.classflow.ui.components.AnchoredCustomColorPopup
import org.classflow.ui.components.GoogleCalendarColorPicker
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.parseHexColor
import org.classflow.ui.theme.ClassFlowPalette
import org.classflow.ui.theme.ClassFlowTheme

data class SkinPreset(
    val id: String,
    val name: String,
    val lightColors: List<Color>,
    val darkColors: List<Color>
)

val skinPresets = listOf(
    SkinPreset(
        id = "default",
        name = "默认蓝灰",
        lightColors = listOf(Color(0xFFB7D2EC), Color(0xFFCFE1F6), Color(0xFFB9CCE6)),
        darkColors = listOf(Color(0xFF0D1117), Color(0xFF161B22), Color(0xFF0A0D12))
    ),
    SkinPreset(
        id = "aurora",
        name = "极光",
        lightColors = listOf(Color(0xFFC5D7F2), Color(0xFFD5E6F5), Color(0xFFBFEAE2)),
        darkColors = listOf(Color(0xFF0A111C), Color(0xFF14223A), Color(0xFF0D332F))
    ),
    SkinPreset(
        id = "midnight",
        name = "星空",
        lightColors = listOf(Color(0xFFD0D7E5), Color(0xFFE1E6F0), Color(0xFFC7D0E0)),
        darkColors = listOf(Color(0xFF08090C), Color(0xFF0F1117), Color(0xFF060709))
    ),
    SkinPreset(
        id = "warm_cream",
        name = "暖阳",
        lightColors = listOf(Color(0xFFEFE0CE), Color(0xFFF9F2E7), Color(0xFFE8D5BF)),
        darkColors = listOf(Color(0xFF161311), Color(0xFF221D18), Color(0xFF181512))
    ),
    SkinPreset(
        id = "mint",
        name = "薄荷",
        lightColors = listOf(Color(0xFFC6E8DB), Color(0xFFDDF4EC), Color(0xFFC3E3D6)),
        darkColors = listOf(Color(0xFF0A1412), Color(0xFF112620), Color(0xFF0E1D19))
    ),
    SkinPreset(
        id = "lavender",
        name = "薰衣草",
        lightColors = listOf(Color(0xFFD6CAEC), Color(0xFFECE4F7), Color(0xFFCFBFE8)),
        darkColors = listOf(Color(0xFF120E1C), Color(0xFF1C152B), Color(0xFF151120))
    ),
    SkinPreset(
        id = "sky",
        name = "天空",
        lightColors = listOf(Color(0xFFE0F2FE), Color(0xFFBAE6FD), Color(0xFF7DD3FC)),
        darkColors = listOf(Color(0xFF09131E), Color(0xFF0F1D2E), Color(0xFF0B1622))
    )
)

@Composable
internal fun ClassFlowSheetHeader(
    title: String,
    isDark: Boolean,
    subtitle: String? = null,
    trailing: @Composable RowScope.() -> Unit = {}
) {
    val textPrimary = MaterialTheme.colorScheme.onSurface
    val textSecondary = MaterialTheme.colorScheme.onSurfaceVariant
    Column(modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(if (isDark) Color(0xFF2C2C2E) else Color.White)
                .heightIn(min = 48.dp)
                .padding(horizontal = 20.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = textPrimary,
                    maxLines = 1
                )
                if (!subtitle.isNullOrEmpty()) {
                    Text(
                        text = subtitle,
                        fontSize = 11.sp,
                        color = textSecondary,
                        maxLines = 1
                    )
                }
            }
            trailing()
        }
        HorizontalDivider(
            color = if (isDark) Color.White.copy(alpha = 0.10f) else Color(0xFFE5E5EA),
            thickness = 0.5.dp
        )
    }
}

@Composable
internal fun ClassFlowTintedPill(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val accent = MaterialTheme.colorScheme.primary
    Box(
        modifier = modifier
            .clip(CircleShape)
            .background(accent.copy(alpha = 0.13f))
            .border(0.5.dp, accent.copy(alpha = 0.22f), CircleShape)
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 5.5.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            fontSize = 13.sp,
            fontWeight = FontWeight.Bold,
            color = accent
        )
    }
}

@Composable
internal fun ClassFlowPrimaryPill(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val accent = MaterialTheme.colorScheme.primary
    val onAccent = MaterialTheme.colorScheme.onPrimary
    Box(
        modifier = modifier
            .clip(CircleShape)
            .background(accent)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 5.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            fontSize = 13.sp,
            fontWeight = FontWeight.Bold,
            color = onAccent
        )
    }
}

/**
 * Android presentation of the macOS/CachyOS timetable appearance sheet.
 * Grouped cards: skin presets, overall interface, course card styling & grid.
 */
@Composable
fun TimetableAppearanceDialog(
    settings: AppSettings,
    isDark: Boolean,
    onUpdateSettings: (AppSettings) -> Unit,
    onDismiss: () -> Unit
) {
    val palette = ClassFlowTheme.colors
    val textPrimary = palette.textPrimary
    val textSecondary = palette.textSecondary
    val compact = LocalAdaptiveLayout.current.isCompact
    val bodyPadding = if (compact) 14.dp else 20.dp
    val cardBg = if (palette.isDark) palette.card else Color(0xFFFAFAFA)
    val hairline = if (palette.isDark) Color.White.copy(alpha = 0.09f) else Color.Black.copy(alpha = 0.09f)
    val dangerRed = Color(0xFFFF3B30)

    var showResetConfirm by remember { mutableStateOf(false) }
    var showHeaderColorDialog by remember { mutableStateOf(false) }
    var headerSwatchRect by remember { mutableStateOf<Rect?>(null) }

    val context = androidx.compose.ui.platform.LocalContext.current
    val wallpaperScope = androidx.compose.runtime.rememberCoroutineScope()
    val photoPickerLauncher = androidx.activity.compose.rememberLauncherForActivityResult(
        contract = androidx.activity.result.contract.ActivityResultContracts.GetContent()
    ) { uri: android.net.Uri? ->
        if (uri != null) {
            wallpaperScope.launch {
                val savedPath = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                    org.classflow.data.local.SettingsManager.saveCustomWallpaperFromUri(context, uri)
                }
                onUpdateSettings(
                    settings.copy(
                        customWallpaperUri = savedPath ?: uri.toString(),
                        wallpaperPreset = "custom",
                        usePureColorBackground = false
                    )
                )
            }
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            dismissOnClickOutside = false
        )
    ) {
        GlassBackdropBlur(20.dp)
        Surface(
            shape = RoundedCornerShape(14.dp),
            color = palette.windowBg,
            border = BorderStroke(0.6.dp, hairline),
            shadowElevation = 16.dp,
            modifier = Modifier
                .widthIn(max = 553.dp)
                .fillMaxWidth(0.94f)
                .heightIn(max = 680.dp)
                .imePadding()
                .navigationBarsPadding()
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                ClassFlowSheetHeader(
                    title = "课表外观",
                    isDark = palette.isDark,
                    trailing = {
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .clickable { showResetConfirm = true }
                                .padding(horizontal = 4.dp, vertical = 6.dp)
                        ) {
                            Text(
                                text = "恢复默认",
                                fontSize = 13.sp,
                                color = dangerRed
                            )
                        }
                        Spacer(modifier = Modifier.width(4.dp))
                        ClassFlowPrimaryPill(text = "完成", onClick = onDismiss)
                    }
                )

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = bodyPadding, vertical = if (compact) 14.dp else 20.dp),
                    verticalArrangement = Arrangement.spacedBy(if (compact) 14.dp else 20.dp)
                ) {
                    // 1. Skin presets
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        AppearanceSectionLabel("皮肤设置", textSecondary)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState())
                                .padding(vertical = 4.dp),
                            horizontalArrangement = Arrangement.spacedBy(14.dp)
                        ) {
                            skinPresets.forEach { preset ->
                                val isSelected = settings.wallpaperPreset == preset.id &&
                                    settings.customWallpaperUri.isNullOrBlank() &&
                                    !settings.usePureColorBackground
                                val colors = if (isDark) preset.darkColors else preset.lightColors
                                val cardWidth = if (compact) 120.dp else 140.dp
                                val cardHeight = if (compact) 180.dp else 210.dp

                                Column(
                                    modifier = Modifier
                                        .width(cardWidth)
                                        .clip(RoundedCornerShape(14.dp))
                                        .clickable {
                                            onUpdateSettings(
                                                settings.copy(
                                                    wallpaperPreset = preset.id,
                                                    customWallpaperUri = null,
                                                    usePureColorBackground = false
                                                )
                                            )
                                        },
                                    horizontalAlignment = Alignment.Start
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(width = cardWidth, height = cardHeight)
                                            .clip(RoundedCornerShape(14.dp))
                                            .background(
                                                Brush.linearGradient(
                                                    colors = colors,
                                                    start = Offset(0f, 0f),
                                                    end = Offset(Float.POSITIVE_INFINITY, Float.POSITIVE_INFINITY)
                                                )
                                            ),
                                        contentAlignment = Alignment.BottomStart
                                    ) {
                                        if (isSelected) {
                                            Box(
                                                modifier = Modifier
                                                    .matchParentSize()
                                                    .border(2.5.dp, palette.accent, RoundedCornerShape(14.dp))
                                            )
                                            Box(
                                                modifier = Modifier
                                                    .padding(8.dp)
                                                    .size(20.dp)
                                                    .clip(CircleShape)
                                                    .background(palette.accent),
                                                contentAlignment = Alignment.Center
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Default.Check,
                                                    contentDescription = null,
                                                    tint = palette.onAccent,
                                                    modifier = Modifier.size(11.dp)
                                                )
                                            }
                                        }
                                    }

                                    Spacer(modifier = Modifier.height(6.dp))

                                    Text(
                                        text = preset.name,
                                        fontSize = 12.5.sp,
                                        fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Normal,
                                        color = textPrimary,
                                        modifier = Modifier.padding(start = 2.dp)
                                    )
                                }
                            }
                        }
                    }

                    // 2. Overall interface
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        AppearanceSectionLabel("整体界面", textSecondary)
                        AppearanceGroupCard(palette, cardBg, hairline, corner = 12.dp) {
                            AppearanceSwitchRow(
                                title = "使用纯色背景",
                                checked = settings.usePureColorBackground,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(usePureColorBackground = it)) }
                            )

                            AppearanceDivider(palette)

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 16.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text("背景图片", fontSize = 14.sp, color = textPrimary)
                                    if (!settings.customWallpaperUri.isNullOrBlank()) {
                                        Text(
                                            text = "已选择自定义背景壁纸",
                                            fontSize = 11.sp,
                                            color = textSecondary
                                        )
                                    }
                                }
                                if (!settings.customWallpaperUri.isNullOrBlank()) {
                                    Text(
                                        text = "恢复默认",
                                        fontSize = 12.sp,
                                        color = dangerRed,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(6.dp))
                                            .clickable {
                                                onUpdateSettings(
                                                    settings.copy(customWallpaperUri = null, wallpaperPreset = "default")
                                                )
                                            }
                                            .padding(horizontal = 4.dp, vertical = 4.dp)
                                    )
                                }
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(cardBg)
                                        .border(0.6.dp, if (palette.isDark) Color.White.copy(alpha = 0.18f) else Color.Black.copy(alpha = 0.12f), RoundedCornerShape(6.dp))
                                        .clickable { photoPickerLauncher.launch("image/*") }
                                        .padding(horizontal = 8.dp, vertical = 4.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = if (!settings.customWallpaperUri.isNullOrBlank()) "更换壁纸..." else "选择壁纸...",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = textPrimary
                                    )
                                }
                            }

                            AppearanceDivider(palette)

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 16.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text("表头颜色", fontSize = 14.sp, color = textPrimary, modifier = Modifier.weight(1f))
                                // macOS ColorPicker color-well frame: dark outer rim + white inner ring + swatch.
                                Box(
                                    modifier = Modifier
                                        .size(width = 40.dp, height = 26.dp)
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(
                                            if (palette.isDark) Color.White.copy(alpha = 0.28f)
                                            else Color.Black.copy(alpha = 0.82f)
                                        )
                                        .padding(1.5.dp)
                                        .onGloballyPositioned { headerSwatchRect = it.boundsInRoot() }
                                        .clickable { showHeaderColorDialog = true },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .fillMaxSize()
                                            .clip(RoundedCornerShape(4.5.dp))
                                            .background(Color.White)
                                            .padding(2.dp)
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .fillMaxSize()
                                                .clip(RoundedCornerShape(3.dp))
                                                .background(parseHexColor(settings.headerColorHex))
                                        )
                                    }
                                }
                            }

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "显示网格辅助线",
                                checked = settings.showGridGuideLines,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(showGridGuideLines = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "节数栏显示时间",
                                checked = settings.showSectionTimeInAxis,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(showSectionTimeInAxis = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "显示周六",
                                checked = settings.showSaturday,
                                palette = palette,
                                onCheckedChange = { checked ->
                                    onUpdateSettings(
                                        settings.copy(
                                            showSaturday = checked,
                                            showWeekends = checked || settings.showSunday
                                        )
                                    )
                                }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "显示周日",
                                checked = settings.showSunday,
                                palette = palette,
                                onCheckedChange = { checked ->
                                    onUpdateSettings(
                                        settings.copy(
                                            showSunday = checked,
                                            showWeekends = settings.showSaturday || checked
                                        )
                                    )
                                }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "显示非本周课程",
                                checked = settings.showNonCurrentWeekCourses,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(showNonCurrentWeekCourses = it)) }
                            )
                        }
                    }

                    // 3. Course cards & grid
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        AppearanceSectionLabel("课程格子", textSecondary)
                        AppearanceGroupCard(palette, cardBg, hairline, corner = 12.dp) {
                            AppearanceChoiceRow(
                                title = "文字颜色",
                                options = listOf("auto" to "自动", "light" to "浅色", "dark" to "深色"),
                                selected = settings.cardTextColorMode,
                                palette = palette,
                                segmentWidth = if (compact) 132.dp else 160.dp,
                                onSelect = { onUpdateSettings(settings.copy(cardTextColorMode = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceChoiceRow(
                                title = "边框颜色",
                                options = listOf("none" to "无边框", "cardColor" to "与格子同色", "subtle" to "浅灰细线"),
                                selected = settings.cardBorderColorMode,
                                palette = palette,
                                segmentWidth = if (compact) 196.dp else 236.dp,
                                onSelect = { onUpdateSettings(settings.copy(cardBorderColorMode = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSliderRow(
                                title = "格子高度",
                                value = settings.gridHeight,
                                valueDisplay = "${settings.gridHeight.toInt()}",
                                valueRange = 48f..96f,
                                steps = 23,
                                palette = palette,
                                onValueChange = { onUpdateSettings(settings.copy(gridHeight = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSliderRow(
                                title = "圆角半径",
                                value = settings.cardCornerRadius,
                                valueDisplay = "${settings.cardCornerRadius.toInt()}",
                                valueRange = 0f..16f,
                                steps = 15,
                                palette = palette,
                                onValueChange = { onUpdateSettings(settings.copy(cardCornerRadius = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSliderRow(
                                title = "不透明度",
                                value = settings.cardOpacity,
                                valueDisplay = "${(settings.cardOpacity * 100).toInt()}%",
                                valueRange = 0.20f..1.0f,
                                steps = 15,
                                palette = palette,
                                onValueChange = { onUpdateSettings(settings.copy(cardOpacity = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSliderRow(
                                title = "非本周课程不透明比",
                                value = settings.nonCurrentWeekOpacityRatio,
                                valueDisplay = "${(settings.nonCurrentWeekOpacityRatio * 100).toInt()}%",
                                valueRange = 0.10f..1.0f,
                                steps = 17,
                                palette = palette,
                                onValueChange = { onUpdateSettings(settings.copy(nonCurrentWeekOpacityRatio = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSliderRow(
                                title = "字体大小",
                                value = settings.cardFontSize,
                                valueDisplay = "${settings.cardFontSize.toInt()}",
                                valueRange = 10f..18f,
                                steps = 7,
                                palette = palette,
                                onValueChange = { onUpdateSettings(settings.copy(cardFontSize = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "格子内显示上课时间",
                                checked = settings.showTimeInCard,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(showTimeInCard = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "格子内显示上课地点",
                                checked = settings.showLocationInCard,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(showLocationInCard = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "教室前显示 @",
                                checked = settings.showAtPrefixForRoom,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(showAtPrefixForRoom = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "格子内显示授课老师",
                                checked = settings.showTeacherInCard,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(showTeacherInCard = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "格子内显示备注",
                                checked = settings.showNotesInCard,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(showNotesInCard = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "格子文字水平居中",
                                checked = settings.cardTextHorizontalCenter,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(cardTextHorizontalCenter = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "格子文字垂直居中",
                                checked = settings.cardTextVerticalCenter,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(cardTextVerticalCenter = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "格子使用虚线边框",
                                checked = settings.cardUseDottedBorder,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(cardUseDottedBorder = it)) }
                            )

                            AppearanceDivider(palette)

                            AppearanceSwitchRow(
                                title = "课程文字颜色叠加格子颜色",
                                checked = settings.cardTextBlendCardColor,
                                palette = palette,
                                onCheckedChange = { onUpdateSettings(settings.copy(cardTextBlendCardColor = it)) }
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(2.dp))
                }
                if (showHeaderColorDialog) {
                    AnchoredCustomColorPopup(
                        anchorRect = headerSwatchRect,
                        initialHex = settings.headerColorHex,
                        onDismiss = { showHeaderColorDialog = false },
                        onConfirm = { hex ->
                            onUpdateSettings(settings.copy(headerColorHex = hex))
                            showHeaderColorDialog = false
                        }
                    )
                }
            }
        }
    }

    if (showResetConfirm) {
        AlertDialog(
            onDismissRequest = { showResetConfirm = false },
            shape = RoundedCornerShape(16.dp),
            containerColor = cardBg,
            title = {
                Text(
                    text = "恢复默认外观",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = textPrimary
                )
            },
            text = {
                Text(
                    text = "将重置皮肤预设、背景与课程格子样式为默认值，确定继续吗？",
                    fontSize = 13.sp,
                    color = textSecondary
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        val defaults = AppSettings()
                        onUpdateSettings(
                            settings.copy(
                                wallpaperPreset = defaults.wallpaperPreset,
                                customWallpaperUri = null,
                                usePureColorBackground = defaults.usePureColorBackground,
                                headerColorHex = defaults.headerColorHex,
                                showGridGuideLines = defaults.showGridGuideLines,
                                showSectionTimeInAxis = defaults.showSectionTimeInAxis,
                                showSaturday = defaults.showSaturday,
                                showSunday = defaults.showSunday,
                                showWeekends = defaults.showWeekends,
                                showNonCurrentWeekCourses = defaults.showNonCurrentWeekCourses,
                                cardTextColorMode = defaults.cardTextColorMode,
                                cardBorderColorMode = defaults.cardBorderColorMode,
                                gridHeight = defaults.gridHeight,
                                cardCornerRadius = defaults.cardCornerRadius,
                                cardOpacity = defaults.cardOpacity,
                                nonCurrentWeekOpacityRatio = defaults.nonCurrentWeekOpacityRatio,
                                cardFontSize = defaults.cardFontSize,
                                showTimeInCard = defaults.showTimeInCard,
                                showLocationInCard = defaults.showLocationInCard,
                                showAtPrefixForRoom = defaults.showAtPrefixForRoom,
                                showTeacherInCard = defaults.showTeacherInCard,
                                showNotesInCard = defaults.showNotesInCard,
                                cardTextHorizontalCenter = defaults.cardTextHorizontalCenter,
                                cardTextVerticalCenter = defaults.cardTextVerticalCenter,
                                cardUseDottedBorder = defaults.cardUseDottedBorder,
                                cardBorderUseCardColor = defaults.cardBorderUseCardColor,
                                cardTextBlendCardColor = defaults.cardTextBlendCardColor
                            )
                        )
                        showResetConfirm = false
                    }
                ) {
                    Text("确认恢复", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = dangerRed)
                }
            },
            dismissButton = {
                TextButton(onClick = { showResetConfirm = false }) {
                    Text("取消", fontSize = 14.sp, color = textSecondary)
                }
            }
        )
    }
}

@Composable
private fun AppearanceSectionLabel(
    title: String,
    color: Color
) {
    Text(
        text = title,
        fontSize = 13.sp,
        fontWeight = FontWeight.Medium,
        color = color,
        modifier = Modifier.padding(horizontal = 4.dp, vertical = 2.dp)
    )
}

@Composable
private fun AppearanceGroupCard(
    palette: ClassFlowPalette,
    cardBg: Color,
    hairline: Color,
    corner: Dp,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        shape = RoundedCornerShape(corner),
        color = cardBg,
        border = BorderStroke(0.6.dp, hairline),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(modifier = Modifier.fillMaxWidth(), content = content)
    }
}

@Composable
private fun AppearanceDivider(palette: ClassFlowPalette) {
    HorizontalDivider(
        color = palette.separator.copy(alpha = 0.75f),
        thickness = 0.5.dp,
        modifier = Modifier.padding(start = 16.dp)
    )
}

@Composable
private fun AppearanceSwitchRow(
    title: String,
    checked: Boolean,
    palette: ClassFlowPalette,
    onCheckedChange: (Boolean) -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = title,
            fontSize = 14.sp,
            color = palette.textPrimary,
            modifier = Modifier
                .weight(1f)
                .padding(end = 12.dp)
        )
        SettingsSwitch(
            checked = checked,
            onCheckedChange = onCheckedChange
        )
    }
}

@Composable
private fun AppearanceChoiceRow(
    title: String,
    options: List<Pair<String, String>>,
    selected: String,
    palette: ClassFlowPalette,
    segmentWidth: Dp,
    onSelect: (String) -> Unit
) {
    val compact = LocalAdaptiveLayout.current.isCompact
    val selectedBg = if (palette.isDark) Color(0xFF636366) else Color.White
    val trackBg = if (palette.isDark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f)

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text(
            text = title,
            fontSize = 14.sp,
            color = palette.textPrimary,
            maxLines = 1,
            modifier = Modifier.weight(1f)
        )
        Row(
            modifier = Modifier
                .width(segmentWidth)
                .height(if (compact) 28.dp else 30.dp)
                .clip(RoundedCornerShape(7.dp))
                .background(trackBg)
                .padding(2.dp),
            horizontalArrangement = Arrangement.spacedBy(1.dp)
        ) {
            options.forEach { (value, label) ->
                val isSelected = selected == value
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .clip(RoundedCornerShape(5.dp))
                        .background(if (isSelected) selectedBg else Color.Transparent)
                        .clickable { onSelect(value) }
                        .padding(horizontal = 2.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = label,
                        fontSize = 12.sp,
                        fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Normal,
                        color = if (isSelected) palette.textPrimary else palette.textSecondary,
                        maxLines = 1,
                        softWrap = false
                    )
                }
            }
        }
    }
}

@Composable
private fun AppearanceSliderRow(
    title: String,
    value: Float,
    valueDisplay: String,
    valueRange: ClosedFloatingPointRange<Float>,
    steps: Int,
    palette: ClassFlowPalette,
    onValueChange: (Float) -> Unit
) {
    val compact = LocalAdaptiveLayout.current.isCompact
    val sliderWidth = if (compact) 88.dp else 140.dp
    val valueWidth = if (compact) 36.dp else 44.dp
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp)
            .padding(horizontal = 16.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text(
            text = title,
            fontSize = 14.sp,
            color = palette.textPrimary,
            maxLines = 1,
            modifier = Modifier.weight(1f)
        )
        Slider(
            value = value,
            onValueChange = onValueChange,
            valueRange = valueRange,
            steps = steps,
            colors = SliderDefaults.colors(
                thumbColor = palette.accent,
                activeTrackColor = palette.accent,
                inactiveTrackColor = if (palette.isDark) Color.White.copy(alpha = 0.18f) else Color(0xFFD9D9DE),
                activeTickColor = Color.Transparent,
                inactiveTickColor = Color.Transparent
            ),
            modifier = Modifier.width(sliderWidth)
        )
        Text(
            text = valueDisplay,
            fontSize = 13.sp,
            fontFamily = FontFamily.Monospace,
            color = palette.textPrimary,
            textAlign = TextAlign.End,
            maxLines = 1,
            modifier = Modifier.width(valueWidth)
        )
    }
}
