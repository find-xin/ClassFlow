package org.classflow.ui.settings

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.classflow.data.local.CalendarCancellationCleanup
import org.classflow.data.local.CourseDataManager

@Composable
fun CalendarCancellationMaintenanceView(onSaved: () -> Unit) {
    val context = LocalContext.current
    val palette = settingsPalette()
    val scope = rememberCoroutineScope()
    var plan by remember { mutableStateOf<CalendarCancellationCleanup.Plan?>(null) }
    var removeRedundant by remember { mutableStateOf(true) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }

    SettingsSection("历史取消记录维护") {
        SettingsCard {
            SettingsSwitchRow(
                title = "迁移后清理冗余取消记录",
                checked = removeRedundant,
                onCheckedChange = {
                    removeRedundant = it
                    plan = null
                }
            )
            SettingsDivider()
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                SettingsSecondaryButton(
                    label = "预览批量清理",
                    enabled = !busy,
                    onClick = {
                        if (!busy) {
                            busy = true
                            scope.launch {
                                val preview = withContext(Dispatchers.IO) {
                                    runCatching {
                                        CalendarCancellationCleanup.preview(
                                            CourseDataManager.loadSchedules(context),
                                            CourseDataManager.loadExceptions(context),
                                            CourseDataManager.loadCourses(context).flatMap { it.schedules }.map { it.id }.toSet(),
                                            removeRedundant = removeRedundant
                                        )
                                    }.getOrNull()
                                }
                                plan = preview
                                message = if (preview == null) "预览失败，请重试。" else null
                                busy = false
                            }
                        }
                    }
                )
                val preview = plan
                if (preview != null) {
                    Text(
                        text = "涉及 ${preview.affectedSeries.size} 个系列，新增 ${preview.migratedDates} 个排除日期，清理 ${preview.removed.size} 条（重复 ${preview.duplicateRecords} 条），保留 ${preview.skippedRecords} 条。",
                        fontSize = 11.sp,
                        lineHeight = 15.sp,
                        color = palette.textSecondary
                    )
                    if (preview.affectedSeries.isNotEmpty()) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(max = 110.dp)
                                .verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(3.dp)
                        ) {
                            preview.affectedSeries.forEach { event ->
                                Text(
                                    text = "${event.title}：${event.excludedDates.joinToString("、")}",
                                    fontSize = 11.sp,
                                    lineHeight = 15.sp,
                                    color = palette.textSecondary
                                )
                            }
                        }
                    }
                    SettingsCompactButton(
                        label = "执行迁移与清理",
                        style = SettingsButtonStyle.Primary,
                        enabled = !busy && (preview.changedSeries > 0 || preview.removed.isNotEmpty()),
                        onClick = {
                            busy = true
                            scope.launch {
                                try {
                                    withContext(Dispatchers.IO) {
                                        CourseDataManager.applyCalendarCancellationCleanup(context, preview)
                                    }
                                    onSaved()
                                    message = "已完成清理。"
                                } catch (error: Exception) {
                                    onSaved()
                                    message = error.message ?: "清理失败，请重新预览。"
                                }
                                plan = null
                                busy = false
                            }
                        }
                    )
                }
                message?.let { currentMessage ->
                    Text(
                        text = currentMessage,
                        fontSize = 11.sp,
                        lineHeight = 15.sp,
                        fontWeight = FontWeight.Normal,
                        color = if (currentMessage.contains("失败")) palette.red else palette.textSecondary
                    )
                }
            }
        }
    }
}
