package org.classflow.ui.timetable

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.MenuBook
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Event
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import org.classflow.ui.components.frostPopoverBorder
import org.classflow.ui.components.frostPopoverColor
import org.classflow.ui.components.glassSheenBrush

/**
 * Anchored DropdownMenu matching macOS popover:
 * - 📘 添加课程 (Blue book icon, #1877F2)
 * - Subtle divider
 * - 📅 添加日程 (Red calendar plus icon, #FF5A5F)
 * Automatically adapts position based on anchor coordinates (prevents screen clipping at borders).
 */
@Composable
fun SlotActionMenu(
    expanded: Boolean,
    dayOfWeek: Int = 1,
    section: Int = 1,
    isDark: Boolean = false,
    forHeader: Boolean = false,
    onDismiss: () -> Unit,
    onAddCourse: (dayOfWeek: Int, section: Int) -> Unit,
    onAddSchedule: (dayOfWeek: Int, section: Int) -> Unit
) {
    val bg = frostPopoverColor(isDark)
    val textPrimary = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1C1C1E)
    val dividerColor = if (isDark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.08f)
    val accent = MaterialTheme.colorScheme.primary
    val menuWidth = if (forHeader) 188.dp else 132.dp
    val courseLabel = if (forHeader) "添加课程..." else "添加课程"
    val scheduleLabel = if (forHeader) "添加日程 / 待办..." else "添加日程"

    MaterialTheme(
        shapes = MaterialTheme.shapes.copy(
            extraSmall = RoundedCornerShape(14.dp),
            small = RoundedCornerShape(14.dp),
            medium = RoundedCornerShape(14.dp)
        )
    ) {
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = onDismiss,
            modifier = Modifier
                .width(menuWidth)
                .background(bg, RoundedCornerShape(14.dp))
                .background(glassSheenBrush(isDark), RoundedCornerShape(14.dp))
                .border(0.5.dp, frostPopoverBorder(isDark), RoundedCornerShape(14.dp))
        ) {
            // 1. 添加课程 (Blue icon matching macOS)
            DropdownMenuItem(
                text = {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(
                            imageVector = if (forHeader) Icons.AutoMirrored.Outlined.MenuBook else Icons.AutoMirrored.Outlined.MenuBook,
                            contentDescription = courseLabel,
                            tint = accent,
                            modifier = Modifier.size(16.dp)
                        )
                        Text(
                            text = courseLabel,
                            fontSize = 12.5.sp,
                            fontWeight = FontWeight.Medium,
                            color = textPrimary
                        )
                    }
                },
                onClick = {
                    onDismiss()
                    onAddCourse(dayOfWeek, section)
                },
                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 7.dp)
            )

            HorizontalDivider(
                color = dividerColor,
                thickness = 0.8.dp,
                modifier = Modifier.padding(horizontal = 10.dp)
            )

            // 2. 添加日程 (Red icon matching macOS)
            DropdownMenuItem(
                text = {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(
                            imageVector = if (forHeader) Icons.Outlined.Event else Icons.Outlined.CalendarMonth,
                            contentDescription = scheduleLabel,
                            tint = accent,
                            modifier = Modifier.size(16.dp)
                        )
                        Text(
                            text = scheduleLabel,
                            fontSize = 12.5.sp,
                            fontWeight = FontWeight.Medium,
                            color = textPrimary
                        )
                    }
                },
                onClick = {
                    onDismiss()
                    onAddSchedule(dayOfWeek, section)
                },
                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 7.dp)
            )
        }
    }
}

/**
 * Centered fallback Dialog if caller does not have an anchor Box.
 */
@Composable
fun SlotActionDialog(
    dayOfWeek: Int = 1,
    section: Int = 1,
    isDark: Boolean = false,
    onDismiss: () -> Unit,
    onAddCourse: (dayOfWeek: Int, section: Int) -> Unit,
    onAddSchedule: (dayOfWeek: Int, section: Int) -> Unit
) {
    Dialog(onDismissRequest = onDismiss) {
        Box(
            modifier = Modifier
                .width(165.dp)
                .background(if (isDark) Color(0xFF242426) else Color(0xFFFCFCFC), RoundedCornerShape(14.dp))
                .border(0.5.dp, if (isDark) Color.White.copy(alpha = 0.12f) else Color(0xFFE5E5EA), RoundedCornerShape(14.dp))
                .padding(vertical = 4.dp)
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                DropdownMenuItem(
                    text = {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(
                                imageVector = Icons.AutoMirrored.Filled.MenuBook,
                                contentDescription = "添加课程",
                                tint = Color(0xFF1877F2),
                                modifier = Modifier.size(18.dp)
                            )
                            Text(
                                text = "添加课程",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1D1D1F)
                            )
                        }
                    },
                    onClick = {
                        onDismiss()
                        onAddCourse(dayOfWeek, section)
                    },
                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 7.dp)
                )

                HorizontalDivider(
                    color = if (isDark) Color.White.copy(alpha = 0.08f) else Color(0xFFE5E5EA),
                    thickness = 0.8.dp,
                    modifier = Modifier.padding(horizontal = 10.dp)
                )

                DropdownMenuItem(
                    text = {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.CalendarMonth,
                                contentDescription = "添加日程",
                                tint = Color(0xFFFF5A5F),
                                modifier = Modifier.size(18.dp)
                            )
                            Text(
                                text = "添加日程",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = if (isDark) Color(0xFFF5F5F7) else Color(0xFF1D1D1F)
                            )
                        }
                    },
                    onClick = {
                        onDismiss()
                        onAddSchedule(dayOfWeek, section)
                    },
                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 7.dp)
                )
            }
        }
    }
}
