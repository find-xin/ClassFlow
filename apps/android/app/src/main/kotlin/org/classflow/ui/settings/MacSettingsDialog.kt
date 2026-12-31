package org.classflow.ui.settings

import org.classflow.ui.components.ClassFlowDropdownMenu
import org.classflow.ui.components.classFlowDialogHairline
import org.classflow.ui.components.ClassFlowPillStyle
import org.classflow.ui.components.ClassFlowPillButton
import org.classflow.ui.components.ClassFlowDialogHeader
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
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.components.frostPopoverBorder
import org.classflow.ui.components.frostPopoverColor
import org.classflow.ui.timetable.ImportType
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Immutable
internal data class SettingsPalette(
    val isDark: Boolean,
    val window: Color,
    val card: Color,
    val textPrimary: Color,
    val textSecondary: Color,
    val textTertiary: Color,
    val hairline: Color,
    val divider: Color,
    val accent: Color,
    val onAccent: Color,
    val green: Color,
    val orange: Color,
    val red: Color,
    val fieldBg: Color,
    val fieldBorder: Color,
    val secondaryButtonBg: Color,
    val secondaryButtonBorder: Color,
    val segmentedBg: Color,
    val segmentedSelectedBg: Color,
    val segmentedSelectedBorder: Color,
    val selectedTabBg: Color,
    val selectedTabFg: Color,
    val unselectedTabFg: Color,
    val switchUncheckedTrack: Color
)

internal fun settingsPaletteFor(isDark: Boolean): SettingsPalette {
    return if (isDark) {
        val textPrimary = Color(0xFFF5F5F7)
        SettingsPalette(
            isDark = true,
            window = Color(0xFF323232),
            card = Color(0xFF212121),
            textPrimary = textPrimary,
            textSecondary = Color(0xFFA8A8AD),
            textTertiary = Color(0xFF8E8E93),
            hairline = textPrimary.copy(alpha = 0.09f),
            divider = textPrimary.copy(alpha = 0.09f),
            accent = Color(0xFF0A84FF),
            onAccent = Color.White,
            green = Color(0xFF30D158),
            orange = Color(0xFFFF9F0A),
            red = Color(0xFFFF453A),
            fieldBg = Color(0xFF2C2C2E),
            fieldBorder = Color.White.copy(alpha = 0.12f),
            secondaryButtonBg = Color.White.copy(alpha = 0.08f),
            secondaryButtonBorder = Color.White.copy(alpha = 0.12f),
            segmentedBg = Color.White.copy(alpha = 0.08f),
            segmentedSelectedBg = Color(0xFF636366),
            segmentedSelectedBorder = Color.Transparent,
            selectedTabBg = Color.White.copy(alpha = 0.92f),
            selectedTabFg = Color(0xFF1C1C1E),
            unselectedTabFg = Color.White.copy(alpha = 0.78f),
            switchUncheckedTrack = Color.White.copy(alpha = 0.22f)
        )
    } else {
        val textPrimary = Color(0xFF1D1D1F)
        SettingsPalette(
            isDark = false,
            window = Color(0xFFECECEC),
            card = Color(0xFFFCFCFC),
            textPrimary = textPrimary,
            textSecondary = Color(0xFF6E6E73),
            textTertiary = Color(0xFF8E8E93),
            hairline = textPrimary.copy(alpha = 0.09f),
            divider = textPrimary.copy(alpha = 0.09f),
            accent = Color(0xFF007AFF),
            onAccent = Color.White,
            green = Color(0xFF28CD41),
            orange = Color(0xFFFF9500),
            red = Color(0xFFFF3B30),
            fieldBg = Color.Transparent,
            fieldBorder = textPrimary.copy(alpha = 0.14f),
            secondaryButtonBg = Color.White,
            secondaryButtonBorder = textPrimary.copy(alpha = 0.12f),
            segmentedBg = Color(0xFFE5E5EA),
            segmentedSelectedBg = Color.White,
            segmentedSelectedBorder = Color.Black.copy(alpha = 0.08f),
            selectedTabBg = Color(0xFF212123),
            selectedTabFg = Color.White,
            unselectedTabFg = textPrimary.copy(alpha = 0.78f),
            switchUncheckedTrack = Color(0xFFD1D1D6)
        )
    }
}

internal val LocalSettingsPalette = compositionLocalOf<SettingsPalette?> { null }

internal val LocalSettingsFormMode = compositionLocalOf { false }

@Composable
internal fun settingsPalette(): SettingsPalette {
    val provided = LocalSettingsPalette.current
    if (provided != null) return provided
    val fallbackDark = ClassFlowTheme.colors.isDark
    return remember(fallbackDark) { settingsPaletteFor(fallbackDark) }
}

private data class SettingsCategory(
    val id: String,
    val label: String,
    val icon: ImageVector
)

private fun normalizeSettingsCategory(id: String): String = when (id) {
    "backup" -> "general"
    "maintenance" -> "calendar"
    "ai" -> "chatgpt"
    "general", "chatgpt", "calendar", "notifications", "sync", "about" -> id
    else -> "general"
}

@Composable
internal fun SettingsSectionHeader(
    title: String,
    modifier: Modifier = Modifier
) {
    val palette = settingsPalette()
    // macOS SwiftUI Form section headers render as bold primary labels, while the
    // custom General tab keeps its secondary 13sp section captions.
    val formStyle = LocalSettingsFormMode.current
    Text(
        text = title,
        fontSize = if (formStyle) 14.sp else 13.sp,
        fontWeight = if (formStyle) FontWeight.Bold else FontWeight.SemiBold,
        color = if (formStyle) palette.textPrimary else palette.textSecondary,
        modifier = modifier.padding(start = 4.dp)
    )
}

@Composable
internal fun SettingsSection(
    title: String,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        SettingsSectionHeader(title)
        content()
    }
}

@Composable
internal fun SettingsCard(
    modifier: Modifier = Modifier,
    contentPadding: PaddingValues = PaddingValues(0.dp),
    content: @Composable ColumnScope.() -> Unit
) {
    val palette = settingsPalette()
    val isForm = LocalSettingsFormMode.current
    val cardColor = if (isForm) {
        if (palette.isDark) Color(0xFF262626) else Color(0xFFF2F2F2)
    } else palette.card
    val cardBorder = if (isForm) {
        if (palette.isDark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.09f)
    } else palette.hairline
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(if (isForm) 10.dp else 12.dp),
        color = cardColor,
        border = BorderStroke(0.6.dp, cardBorder),
        tonalElevation = 0.dp,
        shadowElevation = 0.dp
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(contentPadding),
            content = content
        )
    }
}

@Composable
internal fun SettingsDivider(modifier: Modifier = Modifier) {
    val palette = settingsPalette()
    HorizontalDivider(
        modifier = modifier.padding(start = 16.dp),
        thickness = 0.6.dp,
        color = palette.divider
    )
}

@Composable
internal fun SettingsSwitch(
    checked: Boolean,
    onCheckedChange: ((Boolean) -> Unit)?,
    modifier: Modifier = Modifier,
    compact: Boolean = false
) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    val interactionSource = remember { MutableInteractionSource() }
    Box(
        modifier = modifier
            .size(
                width = 48.dp,
                height = if (phoneCompact) 48.dp else if (compact) 24.dp else 34.dp
            )
            .clickable(
                enabled = onCheckedChange != null,
                interactionSource = interactionSource,
                indication = null
            ) {
                onCheckedChange?.invoke(!checked)
            },
        contentAlignment = Alignment.Center
    ) {
        Switch(
            checked = checked,
            onCheckedChange = null,
            modifier = Modifier
                .wrapContentSize(Alignment.Center, unbounded = true)
                .scale(if (compact && !phoneCompact) 0.56f else 0.74f),
            colors = SwitchDefaults.colors(
                checkedThumbColor = Color.White,
                checkedTrackColor = palette.accent,
                checkedBorderColor = Color.Transparent,
                uncheckedThumbColor = Color.White,
                uncheckedTrackColor = palette.switchUncheckedTrack,
                uncheckedBorderColor = Color.Transparent
            )
        )
    }
}

@Composable
internal fun SettingsSwitchRow(
    title: String,
    subtitle: String? = null,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    val compact = LocalSettingsFormMode.current
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = if (phoneCompact) 48.dp else if (compact) 28.dp else 38.dp)
            .clickable { onCheckedChange(!checked) }
            .padding(horizontal = 16.dp, vertical = if (phoneCompact) 6.dp else 2.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(end = 12.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(
                text = title,
                fontSize = if (phoneCompact) 14.5.sp else 14.sp,
                fontWeight = FontWeight.Normal,
                color = palette.textPrimary
            )
            if (subtitle != null) {
                Text(
                    text = subtitle,
                    fontSize = if (phoneCompact) 12.sp else 11.sp,
                    lineHeight = if (phoneCompact) 15.sp else 14.sp,
                    color = palette.textSecondary
                )
            }
        }
        SettingsSwitch(checked = checked, onCheckedChange = onCheckedChange, compact = compact)
    }
}

internal enum class SettingsStatusTone {
    Positive,
    Warning,
    Negative,
    Neutral
}

@Composable
internal fun SettingsStatusRow(
    label: String,
    value: String,
    tone: SettingsStatusTone,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    showIcon: Boolean = true
) {
    val palette = settingsPalette()
    val color = when (tone) {
        SettingsStatusTone.Positive -> palette.green
        SettingsStatusTone.Warning -> palette.orange
        SettingsStatusTone.Negative -> palette.red
        SettingsStatusTone.Neutral -> palette.textSecondary
    }
    val defaultIcon = when (tone) {
        SettingsStatusTone.Positive -> Icons.Filled.CheckCircle
        SettingsStatusTone.Warning -> Icons.Filled.Warning
        SettingsStatusTone.Negative -> Icons.Filled.Cancel
        SettingsStatusTone.Neutral -> Icons.Filled.Help
    }
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 40.dp)
            .padding(horizontal = 16.dp, vertical = 9.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            fontSize = 14.sp,
            fontWeight = FontWeight.Normal,
            color = palette.textPrimary
        )
        Row(
            modifier = Modifier.padding(start = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(5.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (showIcon || icon != null) {
                Icon(
                    imageVector = icon ?: defaultIcon,
                    contentDescription = null,
                    tint = color,
                    modifier = Modifier.size(15.dp)
                )
            }
            Text(
                text = value,
                fontSize = 13.sp,
                fontWeight = FontWeight.Normal,
                color = color,
                maxLines = 1
            )
        }
    }
}

@Composable
internal fun SettingsValueRow(
    label: String,
    value: String,
    modifier: Modifier = Modifier
) {
    val palette = settingsPalette()
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 40.dp)
            .padding(horizontal = 16.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            fontSize = 14.sp,
            fontWeight = FontWeight.Normal,
            color = palette.textPrimary,
            modifier = Modifier.weight(1f)
        )
        Text(
            text = value,
            fontSize = 13.sp,
            color = palette.textSecondary,
            textAlign = TextAlign.End,
            modifier = Modifier.padding(start = 12.dp)
        )
    }
}

@Composable
internal fun SettingsQuickLinkRow(
    icon: ImageVector,
    title: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = if (phoneCompact) 48.dp else 44.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = if (phoneCompact) 10.dp else 9.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = palette.textPrimary,
            modifier = Modifier.size(15.dp)
        )
        Spacer(Modifier.width(10.dp))
        Text(
            text = title,
            fontSize = 14.sp,
            fontWeight = FontWeight.Normal,
            color = palette.textPrimary,
            modifier = Modifier.weight(1f)
        )
        Icon(
            imageVector = Icons.Outlined.ChevronRight,
            contentDescription = null,
            tint = palette.textSecondary.copy(alpha = 0.7f),
            modifier = Modifier.size(12.dp)
        )
    }
}

internal enum class SettingsButtonStyle {
    Primary,
    Secondary,
    Destructive
}

@Composable
internal fun SettingsCompactButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: ImageVector? = null,
    style: SettingsButtonStyle = SettingsButtonStyle.Secondary,
    contentColorOverride: Color? = null
) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    val shape = RoundedCornerShape(if (phoneCompact) 8.dp else 6.dp)
    val containerColor = when (style) {
        SettingsButtonStyle.Primary -> if (enabled) palette.accent else palette.secondaryButtonBg.copy(alpha = if (palette.isDark) 0.04f else 0.55f)
        SettingsButtonStyle.Secondary -> if (enabled) palette.secondaryButtonBg else palette.secondaryButtonBg.copy(alpha = if (palette.isDark) 0.04f else 0.55f)
        SettingsButtonStyle.Destructive -> if (enabled) palette.secondaryButtonBg else palette.secondaryButtonBg.copy(alpha = if (palette.isDark) 0.04f else 0.55f)
    }
    val baseContentColor = when (style) {
        SettingsButtonStyle.Primary -> if (enabled) palette.onAccent else palette.textSecondary.copy(alpha = 0.5f)
        SettingsButtonStyle.Secondary -> if (enabled) palette.textPrimary else palette.textSecondary.copy(alpha = 0.5f)
        SettingsButtonStyle.Destructive -> if (enabled) palette.red else palette.textSecondary.copy(alpha = 0.5f)
    }
    val contentColor = if (enabled && contentColorOverride != null) contentColorOverride else baseContentColor
    val borderColor = when (style) {
        SettingsButtonStyle.Primary -> if (enabled) Color.Transparent else palette.secondaryButtonBorder.copy(alpha = 0.5f)
        SettingsButtonStyle.Secondary -> if (enabled) palette.secondaryButtonBorder else palette.secondaryButtonBorder.copy(alpha = 0.5f)
        SettingsButtonStyle.Destructive -> if (enabled) palette.secondaryButtonBorder else palette.secondaryButtonBorder.copy(alpha = 0.5f)
    }
    val buttonContent: @Composable () -> Unit = {
        if (icon != null) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = contentColor,
                modifier = Modifier.size(if (phoneCompact) 15.dp else 13.dp)
            )
            Spacer(Modifier.width(4.dp))
        }
        Text(
            text = label,
            fontSize = if (phoneCompact) 12.5.sp else 12.5.sp,
            fontWeight = FontWeight.Medium,
            color = contentColor,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
    if (phoneCompact) {
        Box(
            modifier = modifier
                .heightIn(min = 48.dp)
                .clip(shape)
                .clickable(enabled = enabled, onClick = onClick),
            contentAlignment = Alignment.Center
        ) {
            Row(
                modifier = Modifier
                    .height(32.dp)
                    .clip(shape)
                    .background(containerColor)
                    .border(0.6.dp, borderColor, shape)
                    .padding(horizontal = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center
            ) {
                buttonContent()
            }
        }
    } else {
        Row(
            modifier = modifier
                .height(24.dp)
                .clip(shape)
                .background(containerColor)
                .border(0.6.dp, borderColor, shape)
                .clickable(enabled = enabled, onClick = onClick)
                .padding(horizontal = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center
        ) {
            buttonContent()
        }
    }
}

@Composable
internal fun SettingsPrimaryButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: ImageVector? = null
) {
    SettingsCompactButton(
        label = label,
        onClick = onClick,
        modifier = modifier,
        enabled = enabled,
        icon = icon,
        style = SettingsButtonStyle.Primary
    )
}

@Composable
internal fun SettingsSecondaryButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: ImageVector? = null
) {
    SettingsCompactButton(
        label = label,
        onClick = onClick,
        modifier = modifier,
        enabled = enabled,
        icon = icon,
        style = SettingsButtonStyle.Secondary
    )
}

@Composable
internal fun SettingsDestructiveButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: ImageVector? = null
) {
    SettingsCompactButton(
        label = label,
        onClick = onClick,
        modifier = modifier,
        enabled = enabled,
        icon = icon,
        style = SettingsButtonStyle.Destructive
    )
}

@Composable
internal fun SettingsSegmentedControl(
    options: List<Pair<String, String>>,
    selected: String,
    onSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
    width: Dp = 200.dp
) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    if (phoneCompact) {
        Box(modifier = modifier.width(width).height(48.dp)) {
            Row(
                modifier = Modifier
                    .align(Alignment.Center)
                    .fillMaxWidth()
                    .height(38.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(palette.segmentedBg)
                    .padding(2.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                options.forEach { (value, label) ->
                    val isSelected = value == selected
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clip(RoundedCornerShape(6.dp))
                            .background(if (isSelected) palette.segmentedSelectedBg else Color.Transparent)
                            .then(
                                if (isSelected && !palette.isDark) {
                                    Modifier.border(0.5.dp, palette.segmentedSelectedBorder, RoundedCornerShape(6.dp))
                                } else {
                                    Modifier
                                }
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = label,
                            fontSize = 12.5.sp,
                            fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                            color = if (isSelected) palette.textPrimary else palette.textSecondary,
                            maxLines = 1,
                            softWrap = false
                        )
                    }
                }
            }
            Row(modifier = Modifier.matchParentSize()) {
                options.forEach { (value, _) ->
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clip(RoundedCornerShape(8.dp))
                            .clickable { onSelect(value) }
                    )
                }
            }
        }
        return
    }
    Row(
        modifier = modifier
            .width(width)
            .height(28.dp)
            .clip(RoundedCornerShape(7.dp))
            .background(palette.segmentedBg)
            .padding(2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        options.forEach { (value, label) ->
            val isSelected = value == selected
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(5.dp))
                    .background(if (isSelected) palette.segmentedSelectedBg else Color.Transparent)
                    .then(
                        if (isSelected && !palette.isDark) {
                            Modifier.border(0.5.dp, palette.segmentedSelectedBorder, RoundedCornerShape(5.dp))
                        } else {
                            Modifier
                        }
                    )
                    .clickable { onSelect(value) },
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = label,
                    fontSize = 11.5.sp,
                    fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                    color = if (isSelected) palette.textPrimary else palette.textSecondary,
                    maxLines = 1,
                    softWrap = false
                )
            }
        }
    }
}

@Composable
internal fun SettingsCompactTextField(
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    visualTransformation: VisualTransformation = VisualTransformation.None,
    textAlign: TextAlign = TextAlign.Start,
    framed: Boolean = true,
    enabled: Boolean = true
) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier.height(
            if (phoneCompact) 36.dp else if (framed) 22.dp else 26.dp
        ),
        enabled = enabled,
        singleLine = true,
        textStyle = TextStyle(
            fontSize = if (phoneCompact) 13.5.sp else 13.sp,
            color = palette.textPrimary,
            textAlign = textAlign
        ),
        cursorBrush = SolidColor(palette.accent),
        visualTransformation = visualTransformation,
        decorationBox = { innerTextField ->
            Box(
                modifier = if (framed) {
                    Modifier
                        .fillMaxSize()
                        .clip(RoundedCornerShape(6.dp))
                        .background(palette.fieldBg)
                        .border(0.6.dp, palette.fieldBorder, RoundedCornerShape(6.dp))
                        .padding(horizontal = 9.dp)
                } else {
                    Modifier
                        .fillMaxSize()
                        .padding(horizontal = 2.dp)
                },
                contentAlignment = if (textAlign == TextAlign.End) Alignment.CenterEnd else Alignment.CenterStart
            ) {
                if (value.isEmpty() && placeholder.isNotEmpty()) {
                    Text(
                        text = placeholder,
                        fontSize = if (phoneCompact) 12.5.sp else 13.sp,
                        color = palette.textTertiary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = textAlign,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
                innerTextField()
            }
        }
    )
}

@Composable
internal fun SettingsInputRow(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    visualTransformation: VisualTransformation = VisualTransformation.None,
    textAlign: TextAlign = TextAlign.Start,
    framed: Boolean = true,
    enabled: Boolean = true
) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = if (phoneCompact) 42.dp else if (framed) 31.dp else 36.dp)
            .alpha(if (enabled) 1f else 0.55f)
            .padding(
                horizontal = if (phoneCompact) 12.dp else 16.dp,
                vertical = if (phoneCompact) 4.dp else 4.dp
            ),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            fontSize = if (phoneCompact) 12.sp else if (framed) 14.sp else 13.sp,
            lineHeight = if (phoneCompact) 14.sp else 18.sp,
            color = palette.textPrimary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .weight(1f)
                .padding(end = if (phoneCompact) 8.dp else 12.dp)
        )
        SettingsCompactTextField(
            value = value,
            onValueChange = onValueChange,
            modifier = if (phoneCompact) Modifier.width(176.dp) else Modifier.width(if (framed) 250.dp else 246.dp),
            placeholder = placeholder,
            visualTransformation = visualTransformation,
            textAlign = textAlign,
            framed = framed,
            enabled = enabled
        )
    }
}

@Composable
internal fun <T> SettingsMenuRow(
    label: String,
    selected: T,
    options: List<Pair<T, String>>,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    var expanded by remember { mutableStateOf(false) }
    val selectedLabel = options.firstOrNull { it.first == selected }?.second ?: selected.toString()
    Box(modifier = modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = if (phoneCompact) 44.dp else 40.dp)
                .clickable { expanded = true }
                .padding(horizontal = 16.dp, vertical = if (phoneCompact) 10.dp else 9.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = label,
                fontSize = if (phoneCompact) 13.5.sp else 14.sp,
                fontWeight = FontWeight.Normal,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Box {
                Row(
                    modifier = Modifier.padding(start = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Text(
                        text = selectedLabel,
                        fontSize = if (phoneCompact) 12.5.sp else 13.sp,
                        color = palette.textPrimary,
                        maxLines = 1
                    )
                    Icon(
                        imageVector = Icons.Outlined.UnfoldMore,
                        contentDescription = null,
                        tint = palette.textSecondary,
                        modifier = Modifier.size(14.dp)
                    )
                }
                ClassFlowDropdownMenu(
                    expanded = expanded,
                    onDismissRequest = { expanded = false },
                    modifier = Modifier.widthIn(min = 150.dp)
                ) {
                    options.forEach { (value, labelText) ->
                        DropdownMenuItem(
                            text = {
                                Text(
                                    text = labelText,
                                    fontSize = 13.sp,
                                    color = palette.textPrimary
                                )
                            },
                            onClick = {
                                expanded = false
                                onSelect(value)
                            }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SettingsDoneButton(onClick: () -> Unit) {
    val palette = settingsPalette()
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    Box(
        modifier = Modifier
            .heightIn(min = if (phoneCompact) 48.dp else 40.dp)
            .widthIn(min = if (phoneCompact) 48.dp else 0.dp)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick
            ),
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .height(if (phoneCompact) 32.dp else 26.dp)
                .clip(CircleShape)
                .background(palette.accent)
                .padding(horizontal = if (phoneCompact) 16.dp else 14.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = "完成",
                fontSize = if (phoneCompact) 13.5.sp else 12.5.sp,
                fontWeight = FontWeight.SemiBold,
                color = palette.onAccent
            )
        }
    }
}

@Composable
fun MacSettingsDialog(
    appSettings: AppSettings,
    sectionTimes: List<SectionTime> = emptyList(),
    courses: List<Course> = emptyList(),
    schedules: List<CalendarEvent> = emptyList(),
    exceptions: List<ScheduleException> = emptyList(),
    semesters: List<Semester> = emptyList(),
    timetableProfiles: List<TimetableProfile> = emptyList(),
    activeProfileId: String = "",
    focusRecordCount: Int = 0,
    isDark: Boolean,
    onUpdateSettings: (AppSettings) -> Unit,
    onUpdateSections: (List<SectionTime>) -> Unit = {},
    onDeleteCourse: (Course) -> Unit = {},
    onImportRequest: (ImportType) -> Unit,
    onExportRequest: (Boolean) -> Unit,
    onClearFocusHistory: () -> Unit = {},
    onSelectTimetableProfile: (TimetableProfile) -> Unit = {},
    onSaveTimetableProfile: (TimetableProfile) -> Unit = {},
    onDeleteTimetableProfile: (TimetableProfile) -> Unit = {},
    onSyncSuccess: () -> Unit = {},
    initialCategory: String = "general",
    onCategoryChange: (String) -> Unit = {},
    onRequestAppearance: (() -> Unit)? = null,
    onRequestProfiles: (() -> Unit)? = null,
    bandPushStatus: String = "",
    onPushBand: (() -> Unit)? = null,
    onDismiss: () -> Unit
) {
    val palette = remember(isDark) { settingsPaletteFor(isDark) }
    val phoneCompact = LocalAdaptiveLayout.current.isCompact
    var selectedCategory by rememberSaveable { mutableStateOf(normalizeSettingsCategory(initialCategory)) }
    var isShowingBackup by rememberSaveable { mutableStateOf(initialCategory == "backup") }
    var isShowingAppearance by rememberSaveable { mutableStateOf(false) }
    var isShowingProfiles by rememberSaveable { mutableStateOf(false) }
    val contentScrollState = rememberScrollState()
    LaunchedEffect(selectedCategory, isShowingBackup) {
        contentScrollState.scrollTo(0)
    }

    val isFormCategory = selectedCategory in setOf("chatgpt", "calendar", "notifications", "sync")
    val categories = remember(phoneCompact) {
        listOf(
            SettingsCategory("general", "通用", Icons.Outlined.Settings),
            SettingsCategory("chatgpt", "AI / ChatGPT", Icons.Outlined.AutoAwesome),
            SettingsCategory("calendar", "日历", Icons.Outlined.CalendarMonth),
            SettingsCategory("notifications", "通知", Icons.Outlined.Notifications),
            SettingsCategory("sync", "云同步", Icons.Outlined.Cloud),
            SettingsCategory("about", "关于", Icons.Outlined.Info)
        ).filter { !(phoneCompact && it.id == "chatgpt") }
    }
    LaunchedEffect(phoneCompact) {
        if (phoneCompact && selectedCategory == "chatgpt") {
            selectedCategory = "general"
            onCategoryChange("general")
        }
    }

    val selectCategory: (String) -> Unit = { rawId ->
        val normalized = normalizeSettingsCategory(rawId)
        selectedCategory = normalized
        isShowingBackup = rawId == "backup"
        onCategoryChange(normalized)
    }

    BackHandler {
        if (isShowingBackup) {
            isShowingBackup = false
        } else {
            onDismiss()
        }
    }

    Dialog(
        onDismissRequest = {
            if (isShowingBackup) {
                isShowingBackup = false
            } else {
                onDismiss()
            }
        },
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false
        )
    ) {
        val dialogView = LocalView.current
        SideEffect {
            (dialogView.parent as? DialogWindowProvider)?.window?.setDimAmount(0f)
        }
        GlassBackdropBlur(22.dp)
        CompositionLocalProvider(LocalSettingsPalette provides palette) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.30f))
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null
                    ) { },
                contentAlignment = Alignment.Center
            ) {
                BoxWithConstraints(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .navigationBarsPadding()
                        .imePadding()
                        .padding(horizontal = if (phoneCompact) 8.dp else 16.dp),
                    contentAlignment = Alignment.Center
                ) {
                    val surfaceWidth = if (maxWidth < 530.dp) maxWidth else 530.dp
                    val surfaceHeight = if (phoneCompact) {
                        minOf(660.dp, (maxHeight - 32.dp).coerceAtLeast(360.dp))
                    } else {
                        minOf(530.dp, (maxHeight - 48.dp).coerceAtLeast(240.dp))
                    }
                    Surface(
                        modifier = Modifier
                            .width(surfaceWidth)
                            .height(surfaceHeight)
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null
                            ) { },
                        shape = RoundedCornerShape(14.dp),
                        color = palette.window,
                        tonalElevation = 0.dp,
                        shadowElevation = 16.dp,
                        border = BorderStroke(0.6.dp, classFlowDialogHairline(palette.isDark))
                    ) {
                        Column(modifier = Modifier.fillMaxSize()) {
                            ClassFlowDialogHeader(
                                title = "偏好设置",
                                isDark = palette.isDark,
                                trailing = {
                                    ClassFlowPillButton(
                                        text = "完成",
                                        onClick = onDismiss,
                                        style = ClassFlowPillStyle.Primary
                                    )
                                }
                            )

                            val categoryChip: @Composable (SettingsCategory, Boolean, Modifier) -> Unit = { category, compactChip, chipModifier ->
                                val selected = selectedCategory == category.id
                                val contentColor = if (selected) palette.selectedTabFg else palette.unselectedTabFg
                                Box(
                                    modifier = chipModifier
                                        .heightIn(min = if (compactChip) 36.dp else 48.dp)
                                        .clip(CircleShape)
                                        .clickable { selectCategory(category.id) },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(if (selected) palette.selectedTabBg else Color.Transparent)
                                            .padding(
                                                horizontal = if (compactChip) 7.dp else 10.dp,
                                                vertical = if (compactChip) 6.dp else 5.dp
                                            ),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(if (compactChip) 3.dp else 4.dp)
                                    ) {
                                        Icon(
                                            imageVector = category.icon,
                                            contentDescription = null,
                                            tint = contentColor,
                                            modifier = Modifier.size(if (compactChip) 12.5.dp else 12.dp)
                                        )
                                        Text(
                                            text = category.label,
                                            fontSize = if (compactChip) 12.sp else 12.sp,
                                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                            color = contentColor,
                                            maxLines = 1,
                                            softWrap = false
                                        )
                                    }
                                }
                            }
                            if (phoneCompact) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .horizontalScroll(rememberScrollState())
                                        .padding(horizontal = 16.dp, vertical = 4.dp),
                                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    categories.forEach { category ->
                                        categoryChip(category, true, Modifier)
                                    }
                                }
                            } else {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 16.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .horizontalScroll(rememberScrollState())
                                            .padding(top = 2.dp, bottom = 12.dp),
                                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        categories.forEach { category ->
                                            categoryChip(category, false, Modifier)
                                        }
                                    }
                                }
                            }

                            HorizontalDivider(
                                thickness = 0.5.dp,
                                color = palette.divider
                            )

                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .weight(1f)
                                        .background(
                                            if (isFormCategory) {
                                                if (palette.isDark) Color(0xFF2A2A2A) else Color(0xFFF6F6F6)
                                            } else Color.Transparent
                                        )
                                        .verticalScroll(contentScrollState)
                                        .padding(
                                            horizontal = if (phoneCompact) 16.dp else 20.dp,
                                            vertical = 20.dp
                                        ),
                                    verticalArrangement = Arrangement.spacedBy(14.dp)
                                ) {
                                    CompositionLocalProvider(LocalSettingsFormMode provides isFormCategory) {
                                        if (selectedCategory == "general" && isShowingBackup) {
                                        BackupPage(
                                            onBack = { isShowingBackup = false },
                                            onImportRequest = onImportRequest,
                                            onExportRequest = onExportRequest
                                        )
                                    } else {
                                        when (selectedCategory) {
                                            "chatgpt" -> MacChatGPTSettingsView()
                                            "calendar" -> CalendarSettingsView(
                                                appSettings = appSettings,
                                                courses = courses,
                                                schedules = schedules,
                                                exceptions = exceptions,
                                                semesters = semesters,
                                                sectionTimes = sectionTimes,
                                                isDark = isDark,
                                                cardBg = palette.card,
                                                textPrimary = palette.textPrimary,
                                                textSecondary = palette.textSecondary,
                                                onUpdateSettings = onUpdateSettings,
                                                onSyncSuccess = onSyncSuccess
                                            )
                                            "sync" -> SyncSettingsView(
                                                appSettings = appSettings,
                                                onUpdateSettings = onUpdateSettings,
                                                onSyncSuccess = onSyncSuccess
                                            )
                                            "notifications" -> NotificationsSettingsView()
                                            "about" -> AboutSettingsView()
                                            else -> GeneralSettingsView(
                                                appSettings = appSettings,
                                                onUpdateSettings = onUpdateSettings,
                                                onOpenAppearance = {
                                                    if (onRequestAppearance != null) onRequestAppearance()
                                                    else isShowingAppearance = true
                                                },
                                                onOpenProfiles = {
                                                    if (onRequestProfiles != null) onRequestProfiles()
                                                    else isShowingProfiles = true
                                                },
                                                onOpenBackup = { isShowingBackup = true },
                                                focusRecordCount = focusRecordCount,
                                                onClearFocusHistory = onClearFocusHistory,
                                                bandPushStatus = bandPushStatus,
                                                onPushBand = onPushBand
                                            )
                                        }
                                    }
                                    }
                                }
                        }
                    }
                }
            }
        }
    }

    if (isShowingAppearance) {
        TimetableAppearanceDialog(
            settings = appSettings,
            isDark = isDark,
            onUpdateSettings = onUpdateSettings,
            onDismiss = { isShowingAppearance = false }
        )
    }

    if (isShowingProfiles) {
        TimetableProfilesDialog(
            profiles = timetableProfiles,
            activeProfileId = activeProfileId,
            currentSections = sectionTimes,
            onSelectProfile = onSelectTimetableProfile,
            onSaveProfile = onSaveTimetableProfile,
            onDeleteProfile = onDeleteTimetableProfile,
            onDismiss = { isShowingProfiles = false }
        )
    }
}
