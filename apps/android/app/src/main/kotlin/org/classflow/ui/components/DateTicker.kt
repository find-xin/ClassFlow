package org.classflow.ui.components

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import org.classflow.ui.AppForeground
import kotlinx.coroutines.delay
import java.time.Duration
import java.time.LocalDate
import java.time.LocalDateTime

/** Civil date that invalidates itself exactly after midnight so today/week UI never stays stale. */
@Composable
fun rememberTodayLocalDate(): LocalDate {
    val foreground = AppForeground.isForeground
    val today by produceState(initialValue = LocalDate.now(), foreground) {
        value = LocalDate.now()
        if (!foreground) return@produceState
        while (true) {
            val now = LocalDateTime.now()
            val nextMidnight = now.toLocalDate().plusDays(1).atStartOfDay()
            val waitMillis = Duration.between(now, nextMidnight).toMillis().coerceAtLeast(1000L) + 500L
            delay(waitMillis)
            value = LocalDate.now()
        }
    }
    return today
}
