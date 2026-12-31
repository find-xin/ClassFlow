package org.classflow.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.classflow.ui.state.ClassFlowViewModel
import org.classflow.ui.state.StudyFocusMode
import org.classflow.ui.state.TimerPhase
import org.classflow.ui.theme.ClassFlowTheme
import java.util.Locale

private fun focusTopClock(seconds: Int): String {
    val clamped = seconds.coerceAtLeast(0)
    val h = clamped / 3600
    val m = (clamped % 3600) / 60
    val s = clamped % 60
    return if (h > 0) String.format(Locale.US, "%d:%02d:%02d", h, m, s)
    else String.format(Locale.US, "%02d:%02d", m, s)
}

/**
 * Tablet adaptation of the macOS menu-bar focus banner: a compact glass strip visible across
 * tabs while a focus session is active, with live clock, pause/resume, settle and tap-to-open.
 * Reads vm.focusTimer inside this leaf so the 1 Hz tick never recomposes the timetable/agenda.
 */
@Composable
fun FocusTopBar(
    vm: ClassFlowViewModel,
    visible: Boolean,
    onOpenStudy: () -> Unit
) {
    if (!visible) return
    val state = vm.focusTimer
    val active = state.phase != TimerPhase.IDLE || state.isRunning ||
        (state.mode == StudyFocusMode.POMODORO && state.secondsRemaining < state.durationMinutes * 60) ||
        (state.mode == StudyFocusMode.COUNT_UP && state.countUpSeconds > 0)
    if (!active) return

    val palette = ClassFlowTheme.colors
    val activeTaskTitle = vm.studyTasks.firstOrNull { it.id == state.activeTaskId }?.title
    val seconds = if (state.isBreakPhase || state.mode == StudyFocusMode.POMODORO) {
        state.secondsRemaining
    } else {
        state.countUpSeconds
    }
    val statusText = when {
        state.phase == TimerPhase.SHORT_BREAK -> "短休息"
        state.phase == TimerPhase.LONG_BREAK -> "长休息"
        !state.isRunning -> "已暂停"
        state.mode == StudyFocusMode.COUNT_UP -> "正向计时"
        else -> "专注中"
    }
    val title = activeTaskTitle?.takeIf { it.isNotBlank() }
        ?: if (state.isBreakPhase) "放松一下" else "自由专注"
    val shape = RoundedCornerShape(50)
    val surface = if (palette.isDark) Color(0xFF2C2C2E).copy(alpha = 0.94f) else Color.White.copy(alpha = 0.94f)

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 4.dp, bottom = 2.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(
            modifier = Modifier
                .widthIn(max = 520.dp)
                .shadow(8.dp, shape, clip = false)
                .clip(shape)
                .background(surface)
                .border(0.6.dp, palette.textPrimary.copy(alpha = 0.10f), shape)
                .clickable(onClick = onOpenStudy)
                .padding(start = 14.dp, end = 6.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(7.dp)
                    .clip(CircleShape)
                    .background(if (state.isBreakPhase) palette.green else palette.accent)
            )
            Text(
                text = focusTopClock(seconds),
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold,
                fontFamily = FontFamily.Monospace,
                color = palette.textPrimary,
                maxLines = 1
            )
            Text(
                text = statusText,
                fontSize = 11.sp,
                color = palette.textSecondary,
                maxLines = 1
            )
            Spacer(Modifier.width(2.dp))
            Text(
                text = title,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = palette.textPrimary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false)
            )
            IconButton(
                onClick = { vm.toggleFocusTimer() },
                modifier = Modifier.size(48.dp)
            ) {
                Icon(
                    imageVector = if (state.isRunning) Icons.Default.Pause else Icons.Default.PlayArrow,
                    contentDescription = if (state.isRunning) "暂停" else "继续",
                    tint = palette.accent,
                    modifier = Modifier.size(17.dp)
                )
            }
            IconButton(
                onClick = { vm.settleFocusTimer() },
                modifier = Modifier.size(48.dp)
            ) {
                Icon(
                    imageVector = Icons.Default.Stop,
                    contentDescription = if (state.isBreakPhase) "跳过休息" else "结算",
                    tint = palette.textSecondary,
                    modifier = Modifier.size(16.dp)
                )
            }
        }
    }
}
