package org.classflow.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.ui.theme.ClassFlowTheme

/** Shared hairline for every native ClassFlow dialog surface. */
fun classFlowDialogHairline(isDark: Boolean): Color =
    if (isDark) Color.White.copy(alpha = 0.09f) else Color.Black.copy(alpha = 0.09f)

/** Canonical rounded sheet surface shared by all dialogs (radius 14, window background, hairline border). */
@Composable
fun ClassFlowDialogSurface(
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    val palette = ClassFlowTheme.colors
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(14.dp),
        color = palette.windowBg,
        tonalElevation = 0.dp,
        shadowElevation = 16.dp,
        border = BorderStroke(0.6.dp, classFlowDialogHairline(palette.isDark))
    ) {
        Column(modifier = Modifier.fillMaxWidth(), content = content)
    }
}

/** Canonical centered-dialog frame: identical margins, max height and chrome for every dialog. */
@Composable
fun ClassFlowDialogFrame(
    onDismissRequest: () -> Unit,
    maxWidth: Dp = 520.dp,
    fixedHeight: Dp? = null,
    maxHeight: Dp = 660.dp,
    content: @Composable ColumnScope.() -> Unit
) {
    Dialog(
        onDismissRequest = onDismissRequest,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false
        )
    ) {
        GlassBackdropBlur(20.dp)
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding()
                .padding(horizontal = 8.dp, vertical = 16.dp),
            contentAlignment = Alignment.Center
        ) {
            val availableHeight = maxHeight
            val resolvedHeight = minOf(fixedHeight ?: maxHeight, availableHeight)
            val sizeModifier = if (fixedHeight != null) {
                Modifier
                    .widthIn(max = maxWidth)
                    .fillMaxWidth()
                    .height(resolvedHeight)
            } else {
                Modifier
                    .widthIn(max = maxWidth)
                    .fillMaxWidth()
                    .heightIn(max = resolvedHeight)
            }
            ClassFlowDialogSurface(modifier = sizeModifier, content = content)
        }
    }
}

/**
 * Canonical pill button used in every dialog header/action row.
 * Primary = accent fill, Tinted = accent soft fill, Plain = text only, Danger = destructive fill.
 */
enum class ClassFlowPillStyle { Primary, Tinted, Plain, Danger }

@Composable
fun ClassFlowPillButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    style: ClassFlowPillStyle = ClassFlowPillStyle.Primary,
    enabled: Boolean = true,
    leadingIcon: ImageVector? = null,
    tint: Color? = null
) {
    val palette = ClassFlowTheme.colors
    val compact = LocalAdaptiveLayout.current.isCompact
    val danger = if (palette.isDark) Color(0xFFFF453A) else Color(0xFFFF3B30)
    val accent = palette.accent
    val background = when (style) {
        ClassFlowPillStyle.Primary -> if (enabled) accent else palette.textTertiary.copy(alpha = 0.22f)
        ClassFlowPillStyle.Tinted -> accent.copy(alpha = if (enabled) 0.13f else 0.06f)
        ClassFlowPillStyle.Plain -> Color.Transparent
        ClassFlowPillStyle.Danger -> if (enabled) danger else danger.copy(alpha = 0.35f)
    }
    val contentColor = when (style) {
        ClassFlowPillStyle.Primary -> if (enabled) palette.onAccent else palette.textSecondary.copy(alpha = 0.82f)
        ClassFlowPillStyle.Danger -> if (enabled) palette.onAccent else danger.copy(alpha = 0.55f)
        ClassFlowPillStyle.Tinted -> if (enabled) accent else palette.textTertiary.copy(alpha = 0.6f)
        ClassFlowPillStyle.Plain -> if (enabled) palette.textSecondary else palette.textTertiary.copy(alpha = 0.55f)
    }.let { tint ?: it }
    Box(
        modifier = modifier
            .heightIn(min = if (compact) 44.dp else 32.dp)
            .widthIn(min = if (compact) 44.dp else 0.dp)
            .clip(CircleShape)
            .clickable(
                enabled = enabled,
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick
            ),
        contentAlignment = Alignment.Center
    ) {
        Row(
            modifier = Modifier
                .clip(CircleShape)
                .background(background)
                .then(
                    if (style == ClassFlowPillStyle.Tinted) {
                        Modifier.border(0.5.dp, accent.copy(alpha = 0.22f), CircleShape)
                    } else {
                        Modifier
                    }
                )
                .padding(
                    horizontal = if (leadingIcon != null) 11.dp else if (style == ClassFlowPillStyle.Plain) 6.dp else 14.dp,
                    vertical = 6.dp
                ),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            if (leadingIcon != null) {
                Icon(
                    imageVector = leadingIcon,
                    contentDescription = null,
                    tint = contentColor,
                    modifier = Modifier.size(13.dp)
                )
            }
            Text(
                text = text,
                fontSize = 13.sp,
                fontWeight = if (style == ClassFlowPillStyle.Plain) FontWeight.Medium else FontWeight.Bold,
                color = contentColor,
                maxLines = 1
            )
        }
    }
}

/** Canonical header: title left, optional subtitle, trailing actions; identical across every dialog. */
@Composable
fun ClassFlowDialogHeader(
    title: String,
    subtitle: String? = null,
    isDark: Boolean = ClassFlowTheme.colors.isDark,
    trailing: @Composable RowScope.() -> Unit = {}
) {
    val palette = ClassFlowTheme.colors
    val compact = LocalAdaptiveLayout.current.isCompact
    Column(modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(Color.Transparent)
                .heightIn(min = 48.dp)
                .padding(horizontal = if (compact) 16.dp else 20.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = palette.textPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                if (!subtitle.isNullOrEmpty()) {
                    Text(
                        text = subtitle,
                        fontSize = 11.sp,
                        color = palette.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(2.dp),
                content = trailing
            )
        }
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
    }
}

/** Canonical three-part editor header: 取消 | centered title | primary pill confirm. */
@Composable
fun ClassFlowEditorHeader(
    title: String,
    canSave: Boolean,
    onCancel: () -> Unit,
    onSave: () -> Unit,
    confirmTitle: String = "保存",
    cancelTitle: String = "取消",
    centerContent: (@Composable () -> Unit)? = null
) {
    val palette = ClassFlowTheme.colors
    val compact = LocalAdaptiveLayout.current.isCompact
    Column(modifier = Modifier.fillMaxWidth()) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(Color.Transparent)
                .height(48.dp)
                .padding(horizontal = if (compact) 8.dp else 14.dp)
        ) {
            Box(
                modifier = Modifier
                    .align(Alignment.CenterStart)
                    .heightIn(min = 40.dp)
                    .clip(CircleShape)
                    .clickable(
                        interactionSource = remember { MutableInteractionSource() },
                        indication = null,
                        onClick = onCancel
                    )
                    .padding(horizontal = 10.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = cancelTitle,
                    fontSize = 14.5.sp,
                    fontWeight = FontWeight.Medium,
                    color = palette.textSecondary
                )
            }
            if (centerContent != null) {
                Box(
                    modifier = Modifier.align(Alignment.Center),
                    contentAlignment = Alignment.Center
                ) {
                    centerContent()
                }
            } else {
                Text(
                    text = title,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = palette.textPrimary,
                    maxLines = 1,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .align(Alignment.Center)
                        .padding(horizontal = 68.dp)
                )
            }
            ClassFlowPillButton(
                text = confirmTitle,
                onClick = onSave,
                enabled = canSave,
                style = ClassFlowPillStyle.Primary,
                modifier = Modifier.align(Alignment.CenterEnd)
            )
        }
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
    }
}

/** Canonical confirmation dialog replacing Material AlertDialog across the app. */
@Composable
fun ClassFlowConfirmDialog(
    title: String,
    message: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
    confirmText: String = "确定",
    dismissText: String = "取消",
    destructive: Boolean = true,
    confirmEnabled: Boolean = true
) {
    val palette = ClassFlowTheme.colors
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false
        )
    ) {
        GlassBackdropBlur(20.dp)
        Box(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = 24.dp),
            contentAlignment = Alignment.Center
        ) {
            ClassFlowDialogSurface(
                modifier = Modifier
                    .widthIn(max = 360.dp)
                    .fillMaxWidth()
            ) {
                ClassFlowDialogHeader(title = title)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 20.dp, vertical = 14.dp)
                ) {
                    Text(
                        text = message,
                        fontSize = 13.sp,
                        lineHeight = 19.sp,
                        color = palette.textSecondary
                    )
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.End),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    ClassFlowPillButton(
                        text = dismissText,
                        onClick = onDismiss,
                        style = ClassFlowPillStyle.Plain
                    )
                    ClassFlowPillButton(
                        text = confirmText,
                        onClick = onConfirm,
                        style = if (destructive) ClassFlowPillStyle.Danger else ClassFlowPillStyle.Primary,
                        enabled = confirmEnabled
                    )
                }
            }
        }
    }
}

data class ClassFlowChoiceOption(
    val label: String,
    val destructive: Boolean = false,
    val onClick: () -> Unit
)

/** Dialog with stacked actions (e.g. recurring delete scope selection), sharing the same chrome. */
@Composable
fun ClassFlowChoiceDialog(
    title: String,
    message: String,
    options: List<ClassFlowChoiceOption>,
    onDismiss: () -> Unit,
    dismissText: String = "取消"
) {
    val palette = ClassFlowTheme.colors
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
            dismissOnClickOutside = false
        )
    ) {
        GlassBackdropBlur(20.dp)
        Box(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = 16.dp),
            contentAlignment = Alignment.Center
        ) {
            ClassFlowDialogSurface(
                modifier = Modifier
                    .widthIn(max = 380.dp)
                    .fillMaxWidth()
            ) {
                ClassFlowDialogHeader(title = title)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 20.dp, vertical = 14.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = message,
                        fontSize = 13.sp,
                        lineHeight = 19.sp,
                        color = palette.textSecondary
                    )
                    options.forEach { option ->
                        ClassFlowPillButton(
                            text = option.label,
                            onClick = option.onClick,
                            style = if (option.destructive) ClassFlowPillStyle.Danger else ClassFlowPillStyle.Tinted,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    ClassFlowPillButton(
                        text = dismissText,
                        onClick = onDismiss,
                        style = ClassFlowPillStyle.Plain
                    )
                }
            }
        }
    }
}

/** Canonical form/sheet dialog with header, scrollable body and cancel/save actions in the header. */
@Composable
fun ClassFlowFormDialog(
    title: String,
    onDismiss: () -> Unit,
    confirmText: String = "保存",
    cancelText: String = "取消",
    confirmEnabled: Boolean = true,
    subtitle: String? = null,
    maxWidth: Dp = 520.dp,
    fixedHeight: Dp? = null,
    onConfirm: (() -> Unit)? = null,
    footer: (@Composable () -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit
) {
    ClassFlowDialogFrame(
        onDismissRequest = onDismiss,
        maxWidth = maxWidth,
        fixedHeight = fixedHeight
    ) {
        ClassFlowDialogHeader(
            title = title,
            subtitle = subtitle,
            trailing = {
                ClassFlowPillButton(
                    text = cancelText,
                    onClick = onDismiss,
                    style = ClassFlowPillStyle.Plain
                )
                if (onConfirm != null) {
                    ClassFlowPillButton(
                        text = confirmText,
                        onClick = onConfirm,
                        enabled = confirmEnabled,
                        style = ClassFlowPillStyle.Primary
                    )
                }
            }
        )
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f, fill = false)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            content = content
        )
        footer?.invoke()
    }
}

/** Canonical dropdown menu used by every form/header selector (frosted popover surface + hairline). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ClassFlowDropdownMenu(
    expanded: Boolean,
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    offset: DpOffset = DpOffset(0.dp, 0.dp),
    content: @Composable ColumnScope.() -> Unit
) {
    val dark = ClassFlowTheme.colors.isDark
    DropdownMenu(
        expanded = expanded,
        onDismissRequest = onDismissRequest,
        modifier = modifier,
        offset = offset,
        containerColor = frostPopoverColor(dark),
        shape = RoundedCornerShape(12.dp),
        tonalElevation = 0.dp,
        shadowElevation = 12.dp,
        border = BorderStroke(0.5.dp, frostPopoverBorder(dark)),
        content = content
    )
}
