package org.classflow.ui.settings

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.RemoveCircle
import androidx.compose.material.icons.outlined.UnfoldMore
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.ui.components.GlassBackdropBlur
import org.json.JSONArray
import org.json.JSONObject
import org.classflow.data.model.SectionTime
import org.classflow.data.model.TimetableProfile
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.theme.ClassFlowPalette
import org.classflow.ui.theme.ClassFlowTheme
import org.classflow.ui.timetable.CourseEditorHeader

private data class ProfileSectionDraft(
    val id: Int,
    var startTime: String,
    var endTime: String
)

private val ProfileSectionDraftListSaver: Saver<SnapshotStateList<ProfileSectionDraft>, String> = Saver(
    save = { list ->
        JSONArray().apply {
            list.forEach { draft ->
                put(JSONObject().put("id", draft.id).put("startTime", draft.startTime).put("endTime", draft.endTime))
            }
        }.toString()
    },
    restore = { raw ->
        runCatching {
            val arr = JSONArray(raw)
            mutableStateListOf<ProfileSectionDraft>().apply {
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    add(ProfileSectionDraft(o.optInt("id", i), o.optString("startTime", ""), o.optString("endTime", "")))
                }
            }
        }.getOrElse { mutableStateListOf() }
    }
)

private val profileTimeRegex = Regex("^([01]\\d|2[0-3]):[0-5]\\d$")

private fun addProfileMinutes(start: String, minutes: Int): String {
    val parts = start.trim().split(":")
    if (parts.size != 2) return start
    val h = parts[0].toIntOrNull() ?: return start
    val m = parts[1].toIntOrNull() ?: return start
    if (h !in 0..23 || m !in 0..59) return start
    val total = minOf(23 * 60 + 59, h * 60 + m + maxOf(1, minutes))
    return String.format("%02d:%02d", total / 60, total % 60)
}

@Composable
private fun ProfileRoundIconButton(
    icon: ImageVector,
    contentDescription: String,
    tint: Color,
    background: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    Box(
        modifier = modifier
            .size(30.dp)
            .clip(CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .size(24.dp)
                .clip(CircleShape)
                .background(background),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = contentDescription,
                tint = tint,
                modifier = Modifier.size(12.5.dp)
            )
        }
    }
}

@Composable
private fun ProfileEditCard(
    cardBg: Color,
    hairline: Color,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        shape = RoundedCornerShape(12.dp),
        color = cardBg,
        border = BorderStroke(0.6.dp, hairline),
        modifier = modifier.fillMaxWidth()
    ) {
        Column(modifier = Modifier.fillMaxWidth(), content = content)
    }
}

@Composable
private fun ProfileEditDivider(palette: ClassFlowPalette) {
    HorizontalDivider(
        color = palette.separator.copy(alpha = 0.75f),
        thickness = 0.5.dp,
        modifier = Modifier.padding(start = 16.dp)
    )
}

@Composable
private fun ProfileTimeField(
    value: String,
    onValueChange: (String) -> Unit,
    palette: ClassFlowPalette,
    fieldBg: Color
) {
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = true,
        textStyle = TextStyle(
            fontSize = 13.sp,
            fontFamily = FontFamily.Monospace,
            fontWeight = FontWeight.Medium,
            color = palette.textPrimary,
            textAlign = TextAlign.Center
        ),
        cursorBrush = SolidColor(palette.accent),
        modifier = Modifier
            .width(50.dp)
            .clip(RoundedCornerShape(6.dp))
            .background(fieldBg)
            .padding(vertical = 5.dp)
    )
}

@Composable
fun TimetableProfilesDialog(
    profiles: List<TimetableProfile>,
    activeProfileId: String,
    currentSections: List<SectionTime>,
    onSelectProfile: (TimetableProfile) -> Unit,
    onSaveProfile: (TimetableProfile) -> Unit,
    onDeleteProfile: (TimetableProfile) -> Unit,
    onDismiss: () -> Unit
) {
    var editingProfile by rememberSaveable(stateSaver = org.classflow.ui.state.TimetableProfileDraftSaver) { mutableStateOf<TimetableProfile?>(null) }
    var deleteTarget by remember { mutableStateOf<TimetableProfile?>(null) }
    val palette = ClassFlowTheme.colors
    val layout = LocalAdaptiveLayout.current
    val compact = layout.isCompact
    val pageBg = palette.windowBg
    val cardBg = if (palette.isDark) Color(0xFF2C2C2E) else Color.White
    val hairline = if (palette.isDark) Color.White.copy(alpha = 0.09f) else Color.Black.copy(alpha = 0.09f)
    val textPrimary = palette.textPrimary
    val textSecondary = palette.textSecondary
    val textTertiary = palette.textTertiary
    val dangerRed = if (palette.isDark) Color(0xFFFF453A) else Color(0xFFFF3B30)

    val availableDialogHeight = (androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp.dp - 32.dp).coerceAtLeast(240.dp)
    val listMaxHeight = minOf(560.dp, availableDialogHeight)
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
            border = BorderStroke(0.6.dp, hairline),
            shadowElevation = 12.dp,
            modifier = Modifier
                .widthIn(max = 511.dp)
                .fillMaxWidth(0.94f)
                .heightIn(min = minOf(if (compact) 360.dp else 560.dp, listMaxHeight), max = listMaxHeight)
                .imePadding()
                .navigationBarsPadding()
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                ClassFlowSheetHeader(
                    title = "设置时间表",
                    isDark = palette.isDark,
                    trailing = {
                        ClassFlowTintedPill(
                            text = "新建",
                            onClick = {
                                val newProfile = TimetableProfile(
                                    name = "时间表 ${profiles.size + 1}",
                                    sections = currentSections.sortedBy { it.section }.ifEmpty {
                                        TimetableProfile.standardDefault().sections
                                    }
                                )
                                editingProfile = newProfile
                            }
                        )
                        Spacer(modifier = Modifier.width(2.dp))
                        ClassFlowPrimaryPill(
                            text = "关闭",
                            onClick = onDismiss
                        )
                    }
                )

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = if (compact) 14.dp else 20.dp, vertical = if (compact) 14.dp else 16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    profiles.forEach { profile ->
                        val selected = profile.id == activeProfileId
                        Surface(
                            onClick = { onSelectProfile(profile) },
                            shape = RoundedCornerShape(14.dp),
                            color = cardBg,
                            border = BorderStroke(0.6.dp, hairline),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 16.dp, vertical = 16.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Text(
                                            text = profile.name,
                                            fontSize = 15.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = textPrimary,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f, fill = false)
                                        )
                                        ProfileRoundIconButton(
                                            icon = Icons.Default.Edit,
                                            contentDescription = "编辑时间表",
                                            tint = textSecondary,
                                            background = if (palette.isDark) {
                                                Color.White.copy(alpha = 0.08f)
                                            } else {
                                                Color.Black.copy(alpha = 0.05f)
                                            },
                                            onClick = { editingProfile = profile }
                                        )
                                        if (profiles.size > 1) {
                                            ProfileRoundIconButton(
                                                icon = Icons.Default.Delete,
                                                contentDescription = "删除时间表",
                                                tint = dangerRed.copy(alpha = 0.75f),
                                                background = dangerRed.copy(alpha = 0.07f),
                                                onClick = { deleteTarget = profile }
                                            )
                                        }
                                    }
                                    Text(
                                        text = "${profile.sections.size} 节课",
                                        fontSize = 12.sp,
                                        color = textSecondary
                                    )
                                    Text(
                                        text = if (selected) "当前主课表在用" else "备用时间表",
                                        fontSize = 11.sp,
                                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                                        color = if (selected) palette.accent else textTertiary.copy(alpha = 0.65f)
                                    )
                                }

                                Spacer(modifier = Modifier.width(8.dp))

                                if (selected) {
                                    Box(
                                        modifier = Modifier
                                            .size(22.dp)
                                            .clip(CircleShape)
                                            .background(palette.accent),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(
                                            imageVector = Icons.Default.Check,
                                            contentDescription = "已选中",
                                            tint = Color.White,
                                            modifier = Modifier.size(12.dp)
                                        )
                                    }
                                } else {
                                    Box(
                                        modifier = Modifier
                                            .size(22.dp)
                                            .clip(CircleShape)
                                            .border(
                                                width = 1.5.dp,
                                                color = textTertiary.copy(alpha = 0.35f),
                                                shape = CircleShape
                                            )
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    editingProfile?.let { profile ->
        TimetableProfileEditDialog(
            profile = profile,
            onSave = { updated ->
                onSaveProfile(updated)
                editingProfile = null
            },
            onDismiss = { editingProfile = null }
        )
    }

    deleteTarget?.let { target ->
        AlertDialog(
            onDismissRequest = { deleteTarget = null },
            shape = RoundedCornerShape(16.dp),
            containerColor = cardBg,
            title = {
                Text(
                    text = "删除时间表「${target.name}」？",
                    fontWeight = FontWeight.Bold,
                    fontSize = 16.sp,
                    color = textPrimary
                )
            },
            text = {
                Text(
                    text = "删除后不可恢复，已使用该时间表的学期课表节次将保持现状。",
                    fontSize = 13.sp,
                    color = textSecondary
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        onDeleteProfile(target)
                        deleteTarget = null
                    },
                    shape = RoundedCornerShape(8.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = dangerRed)
                ) {
                    Text("删除", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                }
            },
            dismissButton = {
                TextButton(onClick = { deleteTarget = null }) {
                    Text("取消", color = textSecondary, fontSize = 14.sp)
                }
            }
        )
    }
}

@Composable
private fun TimetableProfileEditDialog(
    profile: TimetableProfile,
    onSave: (TimetableProfile) -> Unit,
    onDismiss: () -> Unit
) {
    val palette = ClassFlowTheme.colors
    val layout = LocalAdaptiveLayout.current
    val compact = layout.isCompact
    val pageBg = palette.windowBg
    val cardBg = if (palette.isDark) Color(0xFF2C2C2E) else Color.White
    val hairline = if (palette.isDark) Color.White.copy(alpha = 0.09f) else Color.Black.copy(alpha = 0.09f)
    val fieldBg = if (palette.isDark) Color.White.copy(alpha = 0.08f) else Color.White
    val textPrimary = palette.textPrimary
    val textSecondary = palette.textSecondary
    val textTertiary = palette.textTertiary
    val dangerRed = if (palette.isDark) Color(0xFFFF453A) else Color(0xFFFF3B30)
    val editAvailableHeight = (androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp.dp - 32.dp).coerceAtLeast(240.dp)

    var name by rememberSaveable(profile.id) { mutableStateOf(profile.name) }
    var fixedDuration by rememberSaveable(profile.id) { mutableStateOf(profile.fixedDuration) }
    var durationMinutes by rememberSaveable(profile.id) { mutableIntStateOf(profile.sectionDurationMinutes) }
    var showDurationMenu by remember { mutableStateOf(false) }
    val drafts = rememberSaveable(profile.id, saver = ProfileSectionDraftListSaver) {
        mutableStateListOf<ProfileSectionDraft>().apply {
            profile.sections.sortedBy { it.section }.forEachIndexed { idx, sec ->
                add(ProfileSectionDraft(idx, sec.startTime, sec.endTime))
            }
        }
    }

    val invalidSection = drafts.any { d ->
        !profileTimeRegex.matches(d.startTime.trim()) ||
            !profileTimeRegex.matches(d.endTime.trim()) ||
            d.startTime.trim() >= d.endTime.trim()
    }
    val canSave = name.trim().isNotEmpty() && drafts.isNotEmpty() && !invalidSection

    fun recalcAll(minutes: Int) {
        for (i in drafts.indices) {
            drafts[i] = drafts[i].copy(endTime = addProfileMinutes(drafts[i].startTime, minutes))
        }
    }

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
            border = BorderStroke(0.6.dp, hairline),
            shadowElevation = 12.dp,
            modifier = Modifier
                .widthIn(max = 511.dp)
                .fillMaxWidth(0.94f)
                .heightIn(
                    min = minOf(if (layout.isExpanded) 600.dp else 360.dp, minOf(600.dp, editAvailableHeight)),
                    max = minOf(600.dp, editAvailableHeight)
                )
                .imePadding()
                .navigationBarsPadding()
        ) {
            Column(modifier = Modifier.fillMaxWidth()) {
                CourseEditorHeader(
                    title = "编辑时间表",
                    canSave = canSave,
                    isDark = palette.isDark,
                    onCancel = onDismiss,
                    onSave = {
                        val sections = drafts.mapIndexed { idx, d ->
                            SectionTime(idx + 1, d.startTime.trim(), d.endTime.trim())
                        }
                        onSave(
                            profile.copy(
                                name = name.trim(),
                                sections = sections,
                                fixedDuration = fixedDuration,
                                sectionDurationMinutes = durationMinutes
                            )
                        )
                    }
                )
                HorizontalDivider(
                    color = if (palette.isDark) Color.White.copy(alpha = 0.10f) else Color(0xFFE5E5EA),
                    thickness = 0.5.dp
                )

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(
                            horizontal = if (compact) 14.dp else 20.dp,
                            vertical = if (compact) 14.dp else 20.dp
                        ),
                    verticalArrangement = Arrangement.spacedBy(if (compact) 12.dp else 16.dp)
                ) {
                    // 1. Name card
                    ProfileEditCard(cardBg = cardBg, hairline = hairline) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Text(
                                text = "时间表名称",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = textPrimary,
                                maxLines = 1
                            )
                            Box(
                                modifier = Modifier.weight(1f),
                                contentAlignment = Alignment.CenterEnd
                            ) {
                                BasicTextField(
                                    value = name,
                                    onValueChange = { name = it },
                                    singleLine = true,
                                    textStyle = TextStyle(
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = textPrimary,
                                        textAlign = TextAlign.End
                                    ),
                                    cursorBrush = SolidColor(palette.accent),
                                    decorationBox = { inner ->
                                        Box(
                                            modifier = Modifier.fillMaxWidth(),
                                            contentAlignment = Alignment.CenterEnd
                                        ) {
                                            if (name.isEmpty()) {
                                                Text(
                                                    text = "例如：默认",
                                                    fontSize = 14.sp,
                                                    color = textTertiary.copy(alpha = 0.7f)
                                                )
                                            }
                                            inner()
                                        }
                                    },
                                    modifier = Modifier
                                        .widthIn(max = 220.dp)
                                        .fillMaxWidth()
                                )
                            }
                        }
                    }

                    // 2. Fixed duration & per-section duration card
                    ProfileEditCard(cardBg = cardBg, hairline = hairline) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = "固定上课时长",
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = textPrimary
                                )
                                Text(
                                    text = "修改上课时间会跟随联动",
                                    fontSize = 11.sp,
                                    color = textSecondary
                                )
                            }
                            SettingsSwitch(
                                checked = fixedDuration,
                                onCheckedChange = { checked ->
                                    fixedDuration = checked
                                    if (checked) recalcAll(durationMinutes)
                                }
                            )
                        }
                        ProfileEditDivider(palette)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Text(
                                text = "每节课上课时长",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
                                color = textPrimary
                            )
                            Box(modifier = Modifier.weight(1f)) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(7.dp))
                                        .background(fieldBg)
                                        .border(0.6.dp, if (palette.isDark) Color.White.copy(alpha = 0.12f) else Color(0xFFD1D1D6), RoundedCornerShape(7.dp))
                                        .clickable { showDurationMenu = true }
                                        .padding(horizontal = 10.dp, vertical = 6.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Text(
                                        text = "${durationMinutes}分钟",
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = textPrimary,
                                        modifier = Modifier.weight(1f)
                                    )
                                    Icon(
                                        imageVector = Icons.Outlined.UnfoldMore,
                                        contentDescription = null,
                                        tint = textSecondary,
                                        modifier = Modifier.size(16.dp)
                                    )
                                }
                                DropdownMenu(
                                    expanded = showDurationMenu,
                                    onDismissRequest = { showDurationMenu = false }
                                ) {
                                    listOf(30, 35, 40, 45, 50, 55, 60).forEach { d ->
                                        DropdownMenuItem(
                                            text = { Text("${d}分钟", fontSize = 13.sp) },
                                            onClick = {
                                                showDurationMenu = false
                                                durationMinutes = d
                                                if (fixedDuration) recalcAll(d)
                                            }
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // 3. Sections header (hint + add)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = "请注意是 24 小时制（HH:mm）！",
                            fontSize = 12.sp,
                            color = textSecondary,
                            modifier = Modifier.weight(1f)
                        )
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .clickable {
                                    val lastEnd = drafts.lastOrNull()?.endTime ?: "08:00"
                                    val newStart = addProfileMinutes(lastEnd, 10)
                                    drafts.add(
                                        ProfileSectionDraft(
                                            id = drafts.size,
                                            startTime = newStart,
                                            endTime = addProfileMinutes(newStart, durationMinutes)
                                        )
                                    )
                                }
                                .padding(horizontal = 4.dp, vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(3.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Default.Add,
                                contentDescription = null,
                                tint = palette.accent,
                                modifier = Modifier.size(14.dp)
                            )
                            Text(
                                text = "添加节次",
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.Bold,
                                color = palette.accent
                            )
                        }
                    }

                    // 4. Sections list card
                    ProfileEditCard(cardBg = cardBg, hairline = hairline) {
                        Column(modifier = Modifier.fillMaxWidth()) {
                            drafts.forEachIndexed { idx, draft ->
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 16.dp, vertical = 9.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Text(
                                        text = "第 ${idx + 1} 节课",
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = textPrimary,
                                        maxLines = 1
                                    )
                                    Spacer(modifier = Modifier.weight(1f))
                                    ProfileTimeField(
                                        value = draft.startTime,
                                        onValueChange = { value ->
                                            val safeValue = value.take(5)
                                            drafts[idx] = draft.copy(startTime = safeValue)
                                            if (fixedDuration) {
                                                drafts[idx] = drafts[idx].copy(
                                                    endTime = addProfileMinutes(safeValue, durationMinutes)
                                                )
                                            }
                                        },
                                        palette = palette,
                                        fieldBg = fieldBg
                                    )
                                    Text("-", fontSize = 13.sp, color = textSecondary)
                                    ProfileTimeField(
                                        value = draft.endTime,
                                        onValueChange = { value ->
                                            drafts[idx] = drafts[idx].copy(endTime = value.take(5))
                                        },
                                        palette = palette,
                                        fieldBg = fieldBg
                                    )
                                    if (drafts.size > 1) {
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(CircleShape)
                                                .clickable { drafts.removeAt(idx) },
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(
                                                imageVector = Icons.Default.RemoveCircle,
                                                contentDescription = "删除第 ${idx + 1} 节",
                                                tint = dangerRed.copy(alpha = 0.85f),
                                                modifier = Modifier.size(19.dp)
                                            )
                                        }
                                    }
                                }
                                if (idx < drafts.lastIndex) {
                                    ProfileEditDivider(palette)
                                }
                            }
                        }
                    }

                    // 5. Validation error under the sections card
                    if (invalidSection) {
                        Text(
                            text = "请检查时间格式（HH:mm）且结束时间晚于开始时间",
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.error,
                            modifier = Modifier.padding(horizontal = 4.dp)
                        )
                    }
                }
            }
        }
    }
}
