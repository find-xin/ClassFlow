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
internal fun BackupPage(
    onBack: () -> Unit,
    onImportRequest: (ImportType) -> Unit,
    onExportRequest: (Boolean) -> Unit
) {
    val palette = settingsPalette()
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(7.dp))
                .clickable(onClick = onBack)
                .padding(vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Icon(
                imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                contentDescription = "返回通用",
                tint = palette.accent,
                modifier = Modifier.size(16.dp)
            )
            Text(
                text = "返回通用",
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                color = palette.accent
            )
        }
        BackupSettingsView(
            onImportRequest = onImportRequest,
            onExportRequest = onExportRequest
        )
    }
}

@Composable
internal fun BackupSettingsView(
    onImportRequest: (ImportType) -> Unit,
    onExportRequest: (Boolean) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        SettingsSection("快速导入课表") {
            SettingsCard {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    SettingsSecondaryButton(
                        label = "粘贴教务脚本 / WakeUp JSON 导入",
                        icon = Icons.Outlined.ContentPaste,
                        modifier = Modifier.fillMaxWidth(),
                        onClick = { onImportRequest(ImportType.PASTE_JSON) }
                    )
                    SettingsSecondaryButton(
                        label = "从 .classflow 完整备份包导入",
                        icon = Icons.Outlined.FolderOpen,
                        modifier = Modifier.fillMaxWidth(),
                        onClick = { onImportRequest(ImportType.CLASSFLOW) }
                    )
                    SettingsSecondaryButton(
                        label = "从 .ics 日历文件导入",
                        icon = Icons.Outlined.CalendarToday,
                        modifier = Modifier.fillMaxWidth(),
                        onClick = { onImportRequest(ImportType.ICS) }
                    )
                    SettingsSecondaryButton(
                        label = "从 AISchedule / WakeUp JSON 导入",
                        icon = Icons.Outlined.Description,
                        modifier = Modifier.fillMaxWidth(),
                        onClick = { onImportRequest(ImportType.JSON) }
                    )
                }
            }
        }
        SettingsSection("数据导出与分享") {
            SettingsCard {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    SettingsPrimaryButton(
                        label = "导出 .classflow",
                        icon = Icons.Outlined.Share,
                        onClick = { onExportRequest(true) }
                    )
                    SettingsSecondaryButton(
                        label = "导出 .ics",
                        icon = Icons.Outlined.CalendarMonth,
                        onClick = { onExportRequest(false) }
                    )
                }
            }
        }
    }
}
