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
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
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
internal fun SyncActionButtons(
    enabled: Boolean,
    onForcePull: () -> Unit,
    onSync: () -> Unit
) {
    SettingsSecondaryButton(
        label = "覆盖本地",
        enabled = enabled,
        onClick = onForcePull
    )
    SettingsPrimaryButton(
        label = "立即双向同步",
        enabled = enabled,
        onClick = onSync
    )
}

@Composable
internal fun SyncSettingsView(
    appSettings: AppSettings,
    onUpdateSettings: (AppSettings) -> Unit,
    onSyncSuccess: () -> Unit = {}
) {
    val context = LocalContext.current
    val palette = settingsPalette()
    val scope = rememberCoroutineScope()
    var creds by remember { mutableStateOf(SettingsManager.SyncCredentials()) }
    LaunchedEffect(Unit) {
        creds = withContext(Dispatchers.IO) {
            runCatching { SettingsManager.loadSyncCredentials(context) }
                .getOrDefault(SettingsManager.SyncCredentials())
        }
    }
    var isTesting by remember { mutableStateOf(false) }
    var savedNotice by remember { mutableStateOf<String?>(null) }
    var testResult by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var isSyncing by remember { mutableStateOf(false) }
    var isForcePulling by remember { mutableStateOf(false) }
    var showForcePullDialog by remember { mutableStateOf(false) }
    var syncStatusText by remember {
        mutableStateOf(
            FullSyncManager.lastSyncStatus.takeIf { it.isNotBlank() && it != "尚未同步" } ?: "就绪"
        )
    }

    var pendingCredentialSave by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    val latestCreds by rememberUpdatedState(creds)
    fun persistCredsNow() {
        pendingCredentialSave?.cancel()
        pendingCredentialSave = null
        val snapshot = creds
        scope.launch { withContext(Dispatchers.IO) { SettingsManager.saveSyncCredentials(context, snapshot) } }
    }
    suspend fun persistCredsAndWait() {
        pendingCredentialSave?.cancel()
        pendingCredentialSave = null
        val snapshot = creds
        withContext(Dispatchers.IO) { SettingsManager.saveSyncCredentials(context, snapshot) }
    }
    fun updateCreds(transform: (SettingsManager.SyncCredentials) -> SettingsManager.SyncCredentials) {
        val updated = transform(creds)
        creds = updated
        // Publish the draft immediately so re-entering the category cannot race the pending
        // encrypted write and load stale values.
        SettingsManager.cacheSyncCredentialsDraft(updated)
        pendingCredentialSave?.cancel()
        pendingCredentialSave = scope.launch {
            delay(350)
            withContext(Dispatchers.IO) { SettingsManager.saveSyncCredentials(context, updated) }
            pendingCredentialSave = null
        }
    }
    DisposableEffect(Unit) {
        onDispose {
            pendingCredentialSave?.cancel()
            val snapshot = latestCreds
            kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
                SettingsManager.saveSyncCredentials(context, snapshot)
            }
        }
    }

    val isWebDAV = creds.providerType != "s3"
    val isConfigReady = if (isWebDAV) {
        creds.webdavUrl.trim().isNotEmpty() &&
            creds.webdavUsername.trim().isNotEmpty() &&
            creds.webdavPassword.trim().isNotEmpty()
    } else {
        creds.s3Endpoint.trim().isNotEmpty() &&
            creds.s3Region.trim().isNotEmpty() &&
            creds.s3Bucket.trim().isNotEmpty() &&
            creds.s3AccessKey.trim().isNotEmpty() &&
            creds.s3SecretKey.trim().isNotEmpty()
    }

    fun triggerFullSync() {
        if (isSyncing || isForcePulling) return
        scope.launch {
            persistCredsAndWait()
            isSyncing = true
            syncStatusText = "正在连接并双向同步..."
            val res = FullSyncManager.executeFullSync(context)
            isSyncing = false
            if (res.isSuccess) {
                val summary = res.getOrThrow()
                onSyncSuccess()
                val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
                syncStatusText = "同步完成 ($timeStr · 共 ${summary.activeCoursesCount} 门课 · 拉取 ${summary.downloadedCount} 项)"
                val msg = if (summary.downloadedCount > 0) {
                    "同步成功！本地已推送云端，已合并远程 ${summary.downloadedCount} 项变动"
                } else {
                    "同步成功！本地已发布到云端 (云端暂无其它设备新变动)"
                }
                Toast.makeText(context, msg, Toast.LENGTH_SHORT).show()
            } else {
                val err = res.exceptionOrNull()?.message ?: "未知同步错误"
                syncStatusText = "同步失败: $err"
                Toast.makeText(context, "同步失败: $err", Toast.LENGTH_LONG).show()
            }
        }
    }

    fun triggerForcePull() {
        if (isSyncing || isForcePulling) return
        scope.launch {
            persistCredsAndWait()
            isForcePulling = true
            syncStatusText = "正在从云端拉取全量快照并覆盖本地..."
            val res = FullSyncManager.executeForcePullFromCloud(context)
            isForcePulling = false
            if (res.isSuccess) {
                val summary = res.getOrThrow()
                onSyncSuccess()
                val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date())
                syncStatusText = "全量覆盖完成 ($timeStr · 已恢复 ${summary.activeCoursesCount} 门课程)"
                Toast.makeText(
                    context,
                    "全量覆盖成功！已恢复 ${summary.activeCoursesCount} 门课程",
                    Toast.LENGTH_SHORT
                ).show()
            } else {
                val err = res.exceptionOrNull()?.message ?: "强制覆盖失败"
                syncStatusText = "覆盖拉取失败: $err"
                Toast.makeText(context, "全量覆盖失败: $err", Toast.LENGTH_LONG).show()
            }
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        SettingsSection("云同步服务 (BYOC)") {
            SettingsCard {
                SettingsMenuRow(
                    label = "同步驱动",
                    selected = if (isWebDAV) "webdav" else "s3",
                    options = listOf(
                        "webdav" to "WebDAV (标准协议)",
                        "s3" to "S3 兼容对象存储"
                    ),
                    onSelect = { type ->
                        updateCreds { it.copy(providerType = type) }
                    }
                )
            }
        }

        if (isWebDAV) {
            SettingsSection("WebDAV 服务器配置") {
                SettingsCard {
                    SettingsInputRow(
                        label = "服务器地址 (Server URL)",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.webdavUrl,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "webdav", webdavUrl = value) }
                            testResult = null
                        },
                        placeholder = "例如：https://dav.jianguoyun.com/dav/"
                    )
                    SettingsDivider()
                    SettingsInputRow(
                        label = "同步目录 (Path)",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.webdavRootDir,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "webdav", webdavRootDir = value) }
                            testResult = null
                        },
                        placeholder = "ClassFlow/"
                    )
                    SettingsDivider()
                    SettingsInputRow(
                        label = "账号 / 邮箱 (Username)",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.webdavUsername,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "webdav", webdavUsername = value) }
                            testResult = null
                        }
                    )
                    SettingsDivider()
                    SettingsInputRow(
                        label = "应用授权密码 (App Password)",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.webdavPassword,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "webdav", webdavPassword = value) }
                            testResult = null
                        },
                        visualTransformation = PasswordVisualTransformation()
                    )
                }
            }
        } else {
            SettingsSection("S3 对象存储配置") {
                SettingsCard {
                    SettingsInputRow(
                        label = "Endpoint 服务地址",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.s3Endpoint,
                        onValueChange = { value ->
                            updateCreds { current ->
                                val inferredRegion = Regex("([a-z]{2}-[a-z]+-\\d+)").find(value)?.groupValues?.getOrNull(1)
                                val nextRegion = if (
                                    inferredRegion != null &&
                                    (current.s3Region.isBlank() || current.s3Region.trim() == "cn-east-1")
                                ) {
                                    inferredRegion
                                } else {
                                    current.s3Region
                                }
                                current.copy(providerType = "s3", s3Endpoint = value, s3Region = nextRegion)
                            }
                            testResult = null
                        },
                        placeholder = "例如：https://s3.cn-south-1.qiniucs.com"
                    )
                    SettingsDivider()
                    SettingsInputRow(
                        label = "Region 区域代号",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.s3Region,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "s3", s3Region = value) }
                            testResult = null
                        },
                        placeholder = "例如：cn-south-1"
                    )
                    SettingsDivider()
                    SettingsInputRow(
                        label = "存储桶 Bucket",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.s3Bucket,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "s3", s3Bucket = value) }
                            testResult = null
                        }
                    )
                    SettingsDivider()
                    SettingsInputRow(
                        label = "存储路径前缀",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.s3PathPrefix,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "s3", s3PathPrefix = value) }
                            testResult = null
                        },
                        placeholder = "classflow-sync/"
                    )
                }
            }
            SettingsSection("访问密钥") {
                SettingsCard {
                    SettingsInputRow(
                        label = "Access Key (AK)",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.s3AccessKey,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "s3", s3AccessKey = value) }
                            testResult = null
                        }
                    )
                    SettingsDivider()
                    SettingsInputRow(
                        label = "Secret Key (SK)",
                        textAlign = TextAlign.End,
                        framed = false,
                        value = creds.s3SecretKey,
                        onValueChange = { value ->
                            updateCreds { it.copy(providerType = "s3", s3SecretKey = value) }
                            testResult = null
                        },
                        visualTransformation = PasswordVisualTransformation()
                    )
                }
            }
        }

        SettingsSection("连接测试") {
            SettingsCard {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    SettingsSecondaryButton(
                        label = if (isTesting) "正在测试..." else "测试云端连接",
                        enabled = !isTesting && isConfigReady,
                        onClick = {
                            val current = creds
                            val providerType = current.providerType
                            scope.launch {
                                isTesting = true
                                testResult = null
                                val result = if (providerType == "s3") {
                                    S3StorageProvider(
                                        current.s3Endpoint,
                                        current.s3Region,
                                        current.s3Bucket,
                                        current.s3AccessKey,
                                        current.s3SecretKey,
                                        current.s3PathPrefix
                                    ).testConnection()
                                } else {
                                    WebDAVStorageProvider(
                                        current.webdavUrl,
                                        current.webdavUsername,
                                        current.webdavPassword,
                                        current.webdavRootDir
                                    ).testConnection()
                                }
                                isTesting = false
                                testResult = if (result.isSuccess) {
                                    true to if (providerType == "s3") {
                                        "连接成功，存储桶可正常访问"
                                    } else {
                                        "连接成功，认证有效"
                                    }
                                } else {
                                    false to (result.exceptionOrNull()?.message ?: "连接失败")
                                }
                            }
                        }
                    )
                    val result = testResult
                    if (result != null) {
                        Spacer(Modifier.width(8.dp))
                        Row(
                            modifier = Modifier.weight(1f),
                            horizontalArrangement = Arrangement.End,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                imageVector = if (result.first) Icons.Filled.CheckCircle else Icons.Filled.Cancel,
                                contentDescription = null,
                                tint = if (result.first) palette.green else palette.red,
                                modifier = Modifier.size(14.dp)
                            )
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = result.second,
                                fontSize = 11.sp,
                                lineHeight = 15.sp,
                                color = if (result.first) palette.textPrimary else palette.red,
                                textAlign = TextAlign.End,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }

        SettingsSection("云同步凭据") {
            SettingsCard {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        SettingsSecondaryButton(
                            label = "保存配置",
                            enabled = isConfigReady,
                            onClick = {
                                persistCredsNow()
                                savedNotice = "配置已保存"
                            }
                        )
                        Spacer(Modifier.width(10.dp))
                        Text(
                            text = savedNotice ?: "凭据已保存在本机安全存储",
                            fontSize = 11.sp,
                            lineHeight = 15.sp,
                            color = if (savedNotice != null) palette.green else palette.textSecondary,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }

        SettingsSection("自动同步") {
            SettingsCard {
                SettingsSwitchRow(
                    title = "启动时自动同步",
                    checked = appSettings.syncOnStartup,
                    onCheckedChange = { enabled ->
                        onUpdateSettings(appSettings.copy(syncOnStartup = enabled))
                    }
                )
                SettingsDivider()
                val effectiveInterval = if (
                    !appSettings.autoSyncEnabled ||
                    appSettings.syncInterval == "manual" ||
                    appSettings.syncInterval == "off"
                ) {
                    "off"
                } else {
                    appSettings.syncInterval
                }
                SettingsMenuRow(
                    label = "定时同步周期",
                    selected = effectiveInterval,
                    options = listOf(
                        "off" to "关闭",
                        "15m" to "每 15 分钟",
                        "30m" to "每 30 分钟",
                        "1h" to "每 1 小时",
                        "2h" to "每 2 小时",
                        "6h" to "每 6 小时"
                    ),
                    onSelect = { code ->
                        if (code == "off" || code == "manual") {
                            onUpdateSettings(
                                appSettings.copy(
                                    autoSyncEnabled = false,
                                    syncInterval = "manual"
                                )
                            )
                        } else {
                            onUpdateSettings(
                                appSettings.copy(
                                    autoSyncEnabled = true,
                                    syncInterval = code
                                )
                            )
                        }
                    }
                )
            }
        }

        SettingsSection("多端同步") {
            SettingsCard {
                val actionsEnabled = !isSyncing && !isForcePulling && isConfigReady
                if (LocalConfiguration.current.screenWidthDp < 480) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = syncStatusText.ifBlank { "就绪" },
                            fontSize = 11.5.sp,
                            lineHeight = 15.sp,
                            color = palette.textSecondary,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            SyncActionButtons(
                                enabled = actionsEnabled,
                                onForcePull = { showForcePullDialog = true },
                                onSync = { triggerFullSync() }
                            )
                        }
                    }
                } else {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = syncStatusText.ifBlank { "就绪" },
                            fontSize = 11.5.sp,
                            lineHeight = 15.sp,
                            color = palette.textSecondary,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
                        SyncActionButtons(
                            enabled = actionsEnabled,
                            onForcePull = { showForcePullDialog = true },
                            onSync = { triggerFullSync() }
                        )
                    }
                }
            }
        }
    }

    if (showForcePullDialog) {
        AlertDialog(
            onDismissRequest = { showForcePullDialog = false },
            containerColor = palette.card,
            shape = RoundedCornerShape(14.dp),
            title = {
                Text(
                    text = "确定从云端全量覆盖本地？",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = palette.textPrimary
                )
            },
            text = {
                Text(
                    text = "本地所有数据将被云端最新快照替代，此操作不可逆。",
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    color = palette.textSecondary
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showForcePullDialog = false
                    triggerForcePull()
                }) {
                    Text("全量覆盖并恢复", color = palette.red, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showForcePullDialog = false }) {
                    Text("取消", color = palette.textSecondary)
                }
            }
        )
    }
}
