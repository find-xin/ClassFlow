package org.classflow.ui.import

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.data.local.ClassFlowImportMode
import org.classflow.data.local.ClassFlowImportResult
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.theme.ClassFlowTheme

enum class ImportArchiveKind(val label: String) {
    CLASSFLOW("ClassFlow 格式备份包"),
    ICS("ICS 日历文件")
}

data class PendingImportPreview(
    val kind: ImportArchiveKind,
    val result: ClassFlowImportResult
)

data class ImportPreviewSummary(
    val kindLabel: String,
    val semesterNames: List<String>,
    val courseCount: Int,
    val scheduleCount: Int,
    val exceptionCount: Int,
    val conflictingCourseNames: List<String>,
    val schedulesWithExclusions: Int
)

fun buildImportPreviewSummary(
    kind: ImportArchiveKind,
    result: ClassFlowImportResult,
    existingCourseNames: Collection<String>
): ImportPreviewSummary {
    val existing = existingCourseNames.map { it.trim() }.filter { it.isNotEmpty() }.toSet()
    val conflicts = result.courses
        .map { it.name.trim() }
        .filter { it.isNotEmpty() && it in existing }
        .distinct()
    return ImportPreviewSummary(
        kindLabel = kind.label,
        semesterNames = result.semesters.map { it.name },
        courseCount = result.courses.size,
        scheduleCount = result.schedules.size,
        exceptionCount = result.exceptions.size,
        conflictingCourseNames = conflicts,
        schedulesWithExclusions = result.schedules.count { it.excludedDates.isNotEmpty() }
    )
}

@Composable
fun ImportPreviewDialog(
    preview: PendingImportPreview,
    existingCourseNames: List<String>,
    isDark: Boolean,
    onDismiss: () -> Unit,
    onConfirm: (ClassFlowImportMode) -> Unit
) {
    val layout = LocalAdaptiveLayout.current
    val palette = ClassFlowTheme.colors
    val summary = buildImportPreviewSummary(preview.kind, preview.result, existingCourseNames)
    val isIcs = preview.kind == ImportArchiveKind.ICS
    val maxWidth = 522.dp
    val screenHeightDp = LocalConfiguration.current.screenHeightDp.dp
    val dialogHeight = minOf(480.dp, (screenHeightDp - 32.dp).coerceAtLeast(320.dp))
    var selectedMode by remember(preview) { mutableStateOf(ClassFlowImportMode.MERGE) }
    var showReplaceConfirm by remember(preview) { mutableStateOf(false) }
    val isReplaceSelected = !isIcs && selectedMode == ClassFlowImportMode.REPLACE
    val titleColor = if (isDark) palette.textPrimary else Color(0xFF1D1D1F)
    val secondaryColor = if (isDark) palette.textSecondary else Color(0xFF6E6E73)
    val pageBg = if (isDark) Color(0xFF1C1C1E) else Color(0xFFECECEC)
    val panelBg = if (isDark) Color(0xFF242426) else Color(0xFFFCFCFC)
    val headerBg = if (isDark) Color(0xFF2C2C2E) else Color.White
    val cardBg = if (isDark) Color(0xFF2C2C2E) else Color(0xFFFCFCFC)
    val borderColor = if (isDark) Color.White.copy(alpha = 0.12f) else Color(0xFFE5E5EA)
    val dividerColor = borderColor.copy(alpha = 0.7f)
    val accent = palette.accent
    val newCourseCount = (summary.courseCount - summary.conflictingCourseNames.size).coerceAtLeast(0)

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
            color = pageBg,
            border = BorderStroke(0.5.dp, borderColor),
            shadowElevation = 18.dp,
            modifier = Modifier
                .widthIn(max = maxWidth)
                .fillMaxWidth(0.92f)
                .height(dialogHeight)
                .imePadding()
                .navigationBarsPadding()
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                // Header: title + subtitle + blue pill cancel
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(headerBg)
                        .padding(horizontal = 20.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = "导入课表文件预览",
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = titleColor,
                            lineHeight = 21.sp
                        )
                        Spacer(modifier = Modifier.height(2.dp))
                        Text(
                            text = "检测到合法的 ${summary.kindLabel}",
                            fontSize = 11.sp,
                            color = secondaryColor,
                            lineHeight = 15.sp
                        )
                    }
                    Spacer(modifier = Modifier.width(12.dp))
                    Box(
                        modifier = Modifier
                            .height(40.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .clickable(onClick = onDismiss)
                            .padding(horizontal = 3.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Box(
                            modifier = Modifier
                                .height(26.dp)
                                .clip(CircleShape)
                                .background(accent)
                                .padding(horizontal = 14.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = "取消",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = palette.onAccent
                            )
                        }
                    }
                }
                HorizontalDivider(color = dividerColor)

                // Body: summary card + strategy card
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = true)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 20.dp, vertical = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text(
                            text = "数据概览",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = secondaryColor
                        )
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = cardBg,
                            border = BorderStroke(0.75.dp, borderColor),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(14.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                ImportSummaryRow(
                                    label = "包含学期",
                                    value = when {
                                        summary.semesterNames.isEmpty() -> "未包含（仅课程/日程）"
                                        else -> summary.semesterNames.joinToString(", ")
                                    },
                                    titleColor = titleColor,
                                    secondaryColor = secondaryColor
                                )
                                HorizontalDivider(color = dividerColor, thickness = 0.5.dp)
                                ImportSummaryRow(
                                    label = "课程总数",
                                    value = "${summary.courseCount} 门",
                                    titleColor = titleColor,
                                    secondaryColor = secondaryColor
                                )
                                HorizontalDivider(color = dividerColor, thickness = 0.5.dp)
                                ImportSummaryRow(
                                    label = "新增课程",
                                    value = "$newCourseCount 门",
                                    titleColor = titleColor,
                                    secondaryColor = secondaryColor
                                )
                                if (summary.conflictingCourseNames.isNotEmpty()) {
                                    HorizontalDivider(color = dividerColor, thickness = 0.5.dp)
                                    ImportSummaryRow(
                                        label = "同名冲突课程",
                                        value = "${summary.conflictingCourseNames.size} 门 (已存在同名)",
                                        titleColor = titleColor,
                                        secondaryColor = secondaryColor
                                    )
                                }
                                HorizontalDivider(color = dividerColor, thickness = 0.5.dp)
                                ImportSummaryRow(
                                    label = "通用日程系列",
                                    value = "${summary.scheduleCount} 个（含永久排除日期）",
                                    titleColor = titleColor,
                                    secondaryColor = secondaryColor
                                )
                                HorizontalDivider(color = dividerColor, thickness = 0.5.dp)
                                ImportSummaryRow(
                                    label = "例外规则",
                                    value = "${summary.exceptionCount} 条调课/停课记录",
                                    titleColor = titleColor,
                                    secondaryColor = secondaryColor
                                )
                            }
                        }
                    }

                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text(
                            text = "导入策略",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = secondaryColor
                        )
                        ImportStrategyCard(
                            title = "合并导入 (推荐)",
                            subtitle = if (isIcs) {
                                "保留当前课表，追加 ICS 中的课程与日程，并按 UUID 合并永久排除日期。"
                            } else {
                                "保留当前课表，补充新学期、课程和日程，并合并永久排除日期"
                            },
                            selected = selectedMode == ClassFlowImportMode.MERGE,
                            accent = accent,
                            cardBg = cardBg,
                            borderColor = borderColor,
                            titleColor = titleColor,
                            secondaryColor = secondaryColor,
                            onClick = { selectedMode = ClassFlowImportMode.MERGE }
                        )
                        if (!isIcs) {
                            ImportStrategyCard(
                                title = "覆盖导入（高风险）",
                                subtitle = "清空并替换全部现有学期与课程；v2 备份同时替换通用日程",
                                selected = selectedMode == ClassFlowImportMode.REPLACE,
                                accent = accent,
                                cardBg = cardBg,
                                borderColor = borderColor,
                                titleColor = titleColor,
                                secondaryColor = secondaryColor,
                                onClick = { selectedMode = ClassFlowImportMode.REPLACE }
                            )
                            if (selectedMode == ClassFlowImportMode.REPLACE) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(8.dp))
                                        .background(MaterialTheme.colorScheme.error.copy(alpha = 0.08f))
                                        .padding(10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Text(
                                        text = "⚠",
                                        fontSize = 13.sp,
                                        color = MaterialTheme.colorScheme.error
                                    )
                                    Text(
                                        text = "注意：覆盖导入会清空本地现有学期与课程，请确认已提前备份。",
                                        fontSize = 11.5.sp,
                                        lineHeight = 15.sp,
                                        color = MaterialTheme.colorScheme.error
                                    )
                                }
                            }
                        }
                    }
                }

                HorizontalDivider(color = dividerColor)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(panelBg)
                        .padding(horizontal = 20.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(if (isReplaceSelected) MaterialTheme.colorScheme.error else accent)
                            .clickable {
                                if (isReplaceSelected) {
                                    showReplaceConfirm = true
                                } else {
                                    onConfirm(ClassFlowImportMode.MERGE)
                                }
                            }
                            .padding(horizontal = 22.dp, vertical = 8.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = if (isReplaceSelected) "覆盖并导入" else "确认开始导入",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            color = palette.onAccent
                        )
                    }
                }
            }
        }
    }

    if (showReplaceConfirm) {
        AlertDialog(
            onDismissRequest = { showReplaceConfirm = false },
            title = {
                Text(
                    text = "确认清空并覆盖现有课表数据？",
                    fontWeight = FontWeight.Bold,
                    fontSize = 16.sp
                )
            },
            text = {
                Text(
                    text = "当前本地的全部学期、课程和调课记录将被此备份包替换，无法撤销。",
                    fontSize = 13.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        showReplaceConfirm = false
                        onConfirm(ClassFlowImportMode.REPLACE)
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error),
                    shape = RoundedCornerShape(8.dp)
                ) {
                    Text("确认覆盖导入", color = Color.White)
                }
            },
            dismissButton = {
                TextButton(onClick = { showReplaceConfirm = false }) {
                    Text("取消")
                }
            }
        )
    }
}

@Composable
private fun ImportStrategyCard(
    title: String,
    subtitle: String,
    selected: Boolean,
    accent: Color,
    cardBg: Color,
    borderColor: Color,
    titleColor: Color,
    secondaryColor: Color,
    onClick: () -> Unit
) {
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(12.dp),
        color = if (selected) accent.copy(alpha = 0.06f) else cardBg,
        border = BorderStroke(if (selected) 1.5.dp else 0.75.dp, if (selected) accent else borderColor),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier.padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(20.dp)
                    .border(1.5.dp, if (selected) accent else secondaryColor.copy(alpha = 0.35f), CircleShape),
                contentAlignment = Alignment.Center
            ) {
                if (selected) {
                    Box(
                        modifier = Modifier
                            .size(10.dp)
                            .clip(CircleShape)
                            .background(accent)
                    )
                }
            }
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                Text(
                    text = title,
                    fontSize = 13.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = titleColor
                )
                Text(
                    text = subtitle,
                    fontSize = 11.sp,
                    lineHeight = 15.sp,
                    color = secondaryColor
                )
            }
        }
    }
}

@Composable
private fun ImportSummaryRow(
    label: String,
    value: String,
    titleColor: Color,
    secondaryColor: Color
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 17.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            fontSize = 13.sp,
            lineHeight = 16.sp,
            color = secondaryColor,
            maxLines = 2,
            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        Spacer(modifier = Modifier.width(12.dp))
        Text(
            text = value,
            fontSize = 13.sp,
            lineHeight = 16.sp,
            fontWeight = FontWeight.SemiBold,
            color = titleColor,
            textAlign = TextAlign.End,
            maxLines = 2,
            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
    }
}
