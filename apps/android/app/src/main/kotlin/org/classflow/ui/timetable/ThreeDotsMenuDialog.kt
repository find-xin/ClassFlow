package org.classflow.ui.timetable

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AccessTime
import androidx.compose.material.icons.outlined.Brush
import androidx.compose.material.icons.outlined.DarkMode
import androidx.compose.material.icons.outlined.Inventory2
import androidx.compose.material.icons.outlined.LightMode
import androidx.compose.material.icons.outlined.Tune
import androidx.compose.material.icons.outlined.Widgets
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import org.classflow.data.model.AppSettings
import org.classflow.ui.components.MacPopoverPlacement
import org.classflow.ui.components.frostPopoverBorder
import org.classflow.ui.components.LocalMacPopoverAnchor
import org.classflow.ui.components.frostPopoverColor
import org.classflow.ui.components.glassSheenBrush
import org.classflow.ui.components.rememberMacPopoverPosition
import org.classflow.ui.theme.ClassFlowTheme

enum class QuickActionSheetType {
    NONE,
    SECTION_TIMES,
    TIMETABLE_SETTINGS,
    COURSE_LIST,
    APPEARANCE,
    WIDGETS,
    THEME_MODE
}

@Composable
fun ThreeDotsMenuDialog(
    currentSettings: AppSettings,
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onOpenAction: (QuickActionSheetType) -> Unit,
    onToggleTheme: () -> Unit
) {
    val palette = ClassFlowTheme.colors
    val dark = isDark || palette.isDark
    val cardColor = frostPopoverColor(dark)
    val screenWidthDp = LocalConfiguration.current.screenWidthDp
    val menuWidth = minOf(300, (screenWidthDp - 24).coerceAtLeast(220)).dp
    val quickAnchor = LocalMacPopoverAnchor.current?.boundsById?.get("header_quick_menu")
    val menuPosition = if (quickAnchor != null) {
        rememberMacPopoverPosition(
            placement = MacPopoverPlacement.BELOW_RECT_CENTER,
            marginDp = 18.dp,
            gapDp = 6.dp,
            anchorRect = quickAnchor
        )
    } else {
        rememberMacPopoverPosition(
            placement = MacPopoverPlacement.TOP_RIGHT_UNDER_HEADER,
            headerHeightDp = 58.dp,
            marginDp = 18.dp
        )
    }

    Popup(
        popupPositionProvider = menuPosition,
        onDismissRequest = onDismiss,
        properties = PopupProperties(
            focusable = true,
            dismissOnBackPress = true,
            dismissOnClickOutside = true
        )
    ) {
        Box(modifier = Modifier.padding(12.dp)) {
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = cardColor,
                tonalElevation = 0.dp,
                shadowElevation = 16.dp,
                border = BorderStroke(0.5.dp, frostPopoverBorder(dark)),
                modifier = Modifier.width(menuWidth)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(glassSheenBrush(dark))
                        .padding(horizontal = 22.dp, vertical = 18.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    // 3 x 2 quick grid matching the macOS / CachyOS popover
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(24.dp)
                    ) {
                        QuickGridItem(
                            modifier = Modifier.weight(1f),
                            icon = Icons.Outlined.AccessTime,
                            title = "上课时间",
                            onClick = { onOpenAction(QuickActionSheetType.SECTION_TIMES) }
                        )
                        QuickGridItem(
                            modifier = Modifier.weight(1f),
                            icon = Icons.Outlined.Tune,
                            title = "偏好设置",
                            onClick = { onOpenAction(QuickActionSheetType.TIMETABLE_SETTINGS) }
                        )
                        QuickGridItem(
                            modifier = Modifier.weight(1f),
                            icon = Icons.Outlined.Inventory2,
                            title = "事项管理",
                            onClick = { onOpenAction(QuickActionSheetType.COURSE_LIST) }
                        )
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(24.dp)
                    ) {
                        QuickGridItem(
                            modifier = Modifier.weight(1f),
                            icon = Icons.Outlined.Brush,
                            title = "课表外观",
                            onClick = { onOpenAction(QuickActionSheetType.APPEARANCE) }
                        )
                        QuickGridItem(
                            modifier = Modifier.weight(1f),
                            icon = Icons.Outlined.Widgets,
                            title = "桌面小组件",
                            onClick = { onOpenAction(QuickActionSheetType.WIDGETS) }
                        )
                        QuickGridItem(
                            modifier = Modifier.weight(1f),
                            icon = if (dark) Icons.Outlined.LightMode else Icons.Outlined.DarkMode,
                            title = if (dark) "浅色模式" else "夜间模式",
                            onClick = onToggleTheme
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun QuickGridItem(
    modifier: Modifier = Modifier,
    icon: ImageVector,
    title: String,
    onClick: () -> Unit
) {
    val palette = ClassFlowTheme.colors
    val dark = palette.isDark
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    val iconColor = if (pressed) palette.accent else if (dark) Color(0xFFF5F5F7) else Color(0xFF1C1C1E)
    val circleColor = when {
        pressed && dark -> Color.White.copy(alpha = 0.18f)
        pressed -> Color(0xFF1C1C1E).copy(alpha = 0.12f)
        dark -> Color.White.copy(alpha = 0.08f)
        else -> Color(0xFF1C1C1E).copy(alpha = 0.06f)
    }
    val itemBackground = when {
        pressed && dark -> Color.White.copy(alpha = 0.06f)
        pressed -> Color.Black.copy(alpha = 0.04f)
        else -> Color.Transparent
    }

    Column(
        modifier = modifier
            .heightIn(min = 76.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(itemBackground)
            .clickable(
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick
            )
            .padding(horizontal = 2.dp, vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(CircleShape)
                .background(circleColor),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = title,
                tint = iconColor,
                modifier = Modifier.size(18.dp)
            )
        }
        Spacer(modifier = Modifier.height(7.dp))
        Text(
            text = title,
            fontSize = 11.sp,
            fontWeight = FontWeight.Normal,
            color = if (dark) Color(0xFFF5F5F7).copy(alpha = 0.9f) else Color(0xFF1C1C1E).copy(alpha = 0.88f),
            maxLines = 1,
            softWrap = false,
            textAlign = TextAlign.Center
        )
    }
}
