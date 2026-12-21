package org.classflow.ui.settings

import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Help
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.classflow.R
import org.classflow.automation.ChatGPTConnection
import org.classflow.automation.ChatGPTService
import org.classflow.data.local.SettingsManager
import org.classflow.data.model.AppSettings
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.SectionTime
import org.classflow.data.model.Semester
import org.classflow.data.model.TimetableProfile
import org.classflow.notifications.ReminderScheduler
import org.classflow.sync.FullSyncManager
import org.classflow.sync.S3StorageProvider
import org.classflow.sync.WebDAVStorageProvider
import org.classflow.ui.theme.ClassFlowTheme
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.ui.timetable.ImportType
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
internal fun GeneralSettingsView(
    appSettings: AppSettings,
    onUpdateSettings: (AppSettings) -> Unit,
    onOpenAppearance: () -> Unit,
    onOpenProfiles: () -> Unit,
    onOpenBackup: () -> Unit,
    focusRecordCount: Int = 0,
    onClearFocusHistory: () -> Unit = {}
) {
    val palette = settingsPalette()
    var showClearFocusConfirm by remember { mutableStateOf(false) }

    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        SettingsSection("外观与显示") {
            SettingsCard {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text(
                        text = "主题外观",
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Normal,
                        color = palette.textPrimary
                    )
                    SettingsSegmentedControl(
                        options = listOf(
                            "system" to "跟随系统",
                            "light" to "浅色",
                            "dark" to "深色"
                        ),
                        selected = appSettings.themeMode,
                        onSelect = { mode ->
                            onUpdateSettings(appSettings.copy(themeMode = mode))
                        }
                    )
                }
                SettingsDivider()
                SettingsSwitchRow(
                    title = "显示学习 / 专注模块",
                    subtitle = "在底部标签中显示「学习」，并启用课程卡片一键专注",
                    checked = appSettings.enableStudyModule,
                    onCheckedChange = { onUpdateSettings(appSettings.copy(enableStudyModule = it)) }
                )
            }
        }

        SettingsSection("快速定制") {
            SettingsCard {
                SettingsQuickLinkRow(
                    icon = Icons.Outlined.Brush,
                    title = "课表外观与壁纸",
                    onClick = onOpenAppearance
                )
                SettingsDivider()
                SettingsQuickLinkRow(
                    icon = Icons.Outlined.Schedule,
                    title = "作息时间表",
                    onClick = onOpenProfiles
                )
            }
        }

        SettingsSection("数据管理") {
            SettingsCard {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .padding(end = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(2.dp)
                    ) {
                        Text(
                            text = "专注记录",
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Normal,
                            color = palette.textPrimary
                        )
                        Text(
                            text = "已记录 $focusRecordCount 条",
                            fontSize = 11.sp,
                            color = palette.textSecondary
                        )
                    }
                    SettingsCompactButton(
                        label = "清空历史",
                        onClick = { showClearFocusConfirm = true },
                        enabled = focusRecordCount > 0,
                        style = SettingsButtonStyle.Secondary,
                        contentColorOverride = palette.red
                    )
                }
            }
        }
    }

    if (showClearFocusConfirm) {
        AlertDialog(
            onDismissRequest = { showClearFocusConfirm = false },
            containerColor = palette.card,
            shape = RoundedCornerShape(14.dp),
            title = {
                Text(
                    text = "清空专注历史",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = palette.textPrimary
                )
            },
            text = {
                Text(
                    text = "将清空全部 $focusRecordCount 条专注记录并同步至云端，此操作无法撤销。",
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    color = palette.textSecondary
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    onClearFocusHistory()
                    showClearFocusConfirm = false
                }) {
                    Text("确认清空", color = palette.red, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showClearFocusConfirm = false }) {
                    Text("取消", color = palette.textSecondary)
                }
            }
        )
    }
}
