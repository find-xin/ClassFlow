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
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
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

/** In-memory draft so switching settings categories does not discard unsaved Tunnel/key input. */
private object ChatGptSettingsDraft {
    val tunnel = mutableStateOf("")
    val key = mutableStateOf("")
    val hasSavedKey = mutableStateOf(false)
    val autoStartEnabled = mutableStateOf(false)
    @Volatile var loaded = false
}

@Composable
internal fun MacChatGPTSettingsView() {
    val context = LocalContext.current
    val palette = settingsPalette()
    var tunnel by remember { ChatGptSettingsDraft.tunnel }
    var key by remember { ChatGptSettingsDraft.key }
    var hasSavedKey by remember { ChatGptSettingsDraft.hasSavedKey }
    var autoStartEnabled by remember { ChatGptSettingsDraft.autoStartEnabled }
    var message by remember { mutableStateOf("") }
    var advancedExpanded by remember { mutableStateOf(false) }
    var showRemoveKeyConfirm by remember { mutableStateOf(false) }
    val status by ChatGPTConnection.status.collectAsState()

    LaunchedEffect(Unit) {
        val loadedOnce = ChatGptSettingsDraft.loaded
        val loaded = withContext(Dispatchers.IO) {
            val pair = runCatching { ChatGPTConnection.load(context) }.getOrNull()
            val draft = runCatching { ChatGPTConnection.loadDraft(context) }.getOrNull()
            val auto = runCatching { ChatGPTConnection.isAutoStartEnabled(context) }.getOrNull()
            Triple(pair, draft, auto)
        }
        if (!loadedOnce) {
            val draft = loaded.second
            val saved = loaded.first
            if (draft != null) {
                if (ChatGptSettingsDraft.tunnel.value.isEmpty()) ChatGptSettingsDraft.tunnel.value = draft.first
                if (ChatGptSettingsDraft.key.value.isEmpty()) ChatGptSettingsDraft.key.value = draft.second
                saved?.let { ChatGptSettingsDraft.hasSavedKey.value = it.second.isNotBlank() }
                ChatGptSettingsDraft.loaded = true
            } else if (saved != null) {
                if (ChatGptSettingsDraft.tunnel.value.isEmpty()) ChatGptSettingsDraft.tunnel.value = saved.first
                ChatGptSettingsDraft.hasSavedKey.value = saved.second.isNotBlank()
                ChatGptSettingsDraft.loaded = true
            }
            loaded.third?.let {
                ChatGptSettingsDraft.autoStartEnabled.value = it
                ChatGptSettingsDraft.loaded = true
            }
        }
    }
    LaunchedEffect(tunnel, key, ChatGptSettingsDraft.loaded) {
        if (!ChatGptSettingsDraft.loaded) return@LaunchedEffect
        ChatGPTConnection.cacheDraft(tunnel, key)
        kotlinx.coroutines.delay(350L)
        withContext(Dispatchers.IO) { ChatGPTConnection.persistCachedDraft(context) }
    }

    fun saveConfiguration(): Boolean {
        return runCatching {
            val existingKey = runCatching { ChatGPTConnection.load(context).second }.getOrDefault("")
            val savedKey = if (key.isBlank()) existingKey else key.trim()
            ChatGPTConnection.save(context, tunnel.trim(), savedKey)
            ChatGPTConnection.clearDraft(context)
            ChatGptSettingsDraft.tunnel.value = tunnel.trim()
            ChatGptSettingsDraft.key.value = ""
            ChatGptSettingsDraft.hasSavedKey.value = true
            true
        }.getOrDefault(false)
    }

    val statusConnecting = status.contains("正在准备连接") ||
        status.contains("正在连接隧道") ||
        status.contains("正在停止连接") ||
        status.contains("连接中")
    val serviceRunning by ChatGPTConnection.running.collectAsState()
    val serviceActive = serviceRunning || statusConnecting ||
        status.contains("已连接") ||
        status.contains("运行") ||
        status.contains("在线") ||
        status.contains("隧道已就绪") ||
        status.contains("云端轮询正常") ||
        status.contains("已响应")
    val statusActive = serviceActive
    val statusFailed = status.contains("失败") ||
        status.contains("错误") ||
        status.contains("未成功") ||
        status.contains("无法启动")
    val statusColor = when {
        statusConnecting -> palette.orange
        statusActive -> palette.green
        statusFailed -> palette.red
        else -> palette.textPrimary
    }
    val dotColor = when {
        statusConnecting -> palette.orange
        statusActive -> palette.green
        statusFailed -> palette.red
        else -> palette.textTertiary
    }

    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SettingsSection("ChatGPT 聊天接管") {
            SettingsCard {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 4.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    SettingsInputRow(
                        label = "Tunnel ID",
                        value = tunnel,
                        onValueChange = {
                            tunnel = it
                            ChatGPTConnection.cacheDraft(it, key)
                        },
                        placeholder = "tunnel_…",
                        textAlign = TextAlign.End,
                        enabled = !statusActive
                    )
                    SettingsInputRow(
                        label = "运行密钥",
                        value = key,
                        onValueChange = {
                            key = it
                            ChatGPTConnection.cacheDraft(tunnel, it)
                        },
                        placeholder = if (hasSavedKey) "已保存；留空保留原密钥" else "粘贴 OpenAI 隧道运行密钥",
                        visualTransformation = PasswordVisualTransformation(),
                        textAlign = TextAlign.End,
                        enabled = !statusActive
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        SettingsSecondaryButton(
                            label = "保存连接配置",
                            enabled = !statusActive,
                            onClick = {
                                message = if (saveConfiguration()) {
                                    "连接配置已保存"
                                } else {
                                    "保存失败，请检查 Tunnel ID 与运行密钥"
                                }
                            }
                        )
                        if (hasSavedKey) {
                            Icon(
                                imageVector = Icons.Outlined.Lock,
                                contentDescription = null,
                                tint = palette.textSecondary,
                                modifier = Modifier.size(12.dp)
                            )
                            Text(
                                text = "密钥已保存到安全存储",
                                fontSize = 11.sp,
                                color = palette.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f)
                            )
                            SettingsCompactButton(
                                label = "移除密钥",
                                style = SettingsButtonStyle.Destructive,
                                enabled = !statusActive,
                                onClick = { showRemoveKeyConfirm = true }
                            )
                        }
                    }
                    SettingsSwitchRow(
                        title = "打开 ClassFlow 时自动启用",
                        checked = autoStartEnabled,
                        onCheckedChange = { enabled ->
                            autoStartEnabled = enabled
                            runCatching { ChatGPTConnection.setAutoStartEnabled(context, enabled) }
                                .onFailure { message = "保存自动连接设置失败" }
                        }
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(8.dp)
                                .clip(CircleShape)
                                .background(dotColor)
                        )
                        Text(
                            text = status,
                            fontSize = 13.sp,
                            color = statusColor,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
                        if (statusActive) {
                            SettingsSecondaryButton(
                                label = "停止连接",
                                onClick = {
                                    context.stopService(Intent(context, ChatGPTService::class.java))
                                }
                            )
                        } else {
                            SettingsSecondaryButton(
                                label = "连接 ChatGPT",
                                enabled = tunnel.trim().isNotEmpty() && (key.isNotBlank() || hasSavedKey),
                                onClick = {
                                    if (saveConfiguration()) {
                                        runCatching {
                                            ContextCompat.startForegroundService(
                                                context,
                                                Intent(context, ChatGPTService::class.java)
                                            )
                                        }.onFailure {
                                            message = "保存或启动失败，请检查连接配置及系统后台权限"
                                        }.onSuccess {
                                            message = "已请求连接；以实际连接状态为准"
                                        }
                                    } else {
                                        message = "保存或启动失败，请检查连接配置及系统后台权限"
                                    }
                                }
                            )
                        }
                    }
                    if (message.isNotBlank()) {
                        Text(
                            text = message,
                            fontSize = 11.sp,
                            lineHeight = 15.sp,
                            color = if (message.contains("失败")) palette.red else palette.textSecondary,
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp)
                        )
                    }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { advancedExpanded = !advancedExpanded }
                            .padding(horizontal = 16.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Icon(
                            imageVector = if (advancedExpanded) Icons.Outlined.ExpandMore else Icons.Outlined.ChevronRight,
                            contentDescription = null,
                            tint = palette.textSecondary,
                            modifier = Modifier.size(14.dp)
                        )
                        Text(
                            text = "高级选项",
                            fontSize = 13.sp,
                            color = palette.textSecondary
                        )
                    }
                    if (advancedExpanded) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(start = 16.dp, end = 16.dp, bottom = 6.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Text(
                                text = "Mac 关机也可使用。为本设备单独创建隧道，避免与 Mac 共用 Tunnel ID。工具参数和结果会进入所连接的聊天。",
                                fontSize = 12.sp,
                                lineHeight = 17.sp,
                                color = palette.textSecondary
                            )
                            Text(
                                text = "在 ChatGPT 中添加自定义 MCP，选择 Tunnel 并选中此设备的隧道，然后新建聊天调用 get_status 确认 platform=android。需要对应账户与工作区权限。",
                                fontSize = 12.sp,
                                lineHeight = 17.sp,
                                color = palette.textSecondary
                            )
                            Text(
                                text = "支持课程与日程完整系列的批量编辑、预检和安全重试；暂不支持单次/未来实例修改、待办写入或专注控制。连接由常驻通知提示，系统休眠、断网或强制停止可能中断连接。",
                                fontSize = 12.sp,
                                lineHeight = 17.sp,
                                color = palette.textSecondary
                            )
                        }
                    }
                }
            }
        }
    }

    if (showRemoveKeyConfirm) {
        AlertDialog(
            onDismissRequest = { showRemoveKeyConfirm = false },
            containerColor = palette.card,
            shape = RoundedCornerShape(14.dp),
            title = {
                Text(
                    text = "移除已保存的运行密钥？",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = palette.textPrimary
                )
            },
            text = {
                Text(
                    text = "将从本机安全存储中删除 ChatGPT 隧道运行密钥，下次连接需重新填写。",
                    fontSize = 13.sp,
                    lineHeight = 18.sp,
                    color = palette.textSecondary
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showRemoveKeyConfirm = false
                    runCatching { ChatGPTConnection.clearKey(context) }
                        .onSuccess {
                            hasSavedKey = false
                            ChatGPTConnection.clearDraft(context)
                            message = "已移除保存的运行密钥"
                        }
                        .onFailure {
                            message = "移除失败：${it.message ?: "未知错误"}"
                        }
                }) {
                    Text("移除密钥", color = palette.red, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { showRemoveKeyConfirm = false }) {
                    Text("取消", color = palette.textSecondary)
                }
            }
        )
    }
}
