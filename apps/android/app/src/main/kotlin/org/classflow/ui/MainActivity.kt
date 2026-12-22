package org.classflow.ui

import android.app.Activity
import android.content.Intent
import androidx.activity.enableEdgeToEdge
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.core.view.WindowCompat
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext
import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.ClassFlowImportMode
import org.classflow.data.local.ClassFlowImportPlanner
import org.classflow.data.local.ClassFlowImportResult
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.ScheduleMutationCoordinator
import org.classflow.data.local.TimelineProjection
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.windowsizeclass.ExperimentalMaterial3WindowSizeClassApi
import androidx.compose.material3.windowsizeclass.WindowWidthSizeClass
import androidx.compose.material3.windowsizeclass.calculateWindowSizeClass
import androidx.compose.runtime.*
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.saveable.rememberSaveable
import org.classflow.ui.components.AdaptiveLayoutProvider
import org.classflow.ui.components.LocalAdaptiveLayout
import org.classflow.ui.navigation.AdaptiveAppShell
import org.classflow.ui.state.ClassFlowViewModel
import org.classflow.ui.theme.ClassFlowTheme
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import org.classflow.data.model.*
import org.classflow.sync.FullSyncBundle
import org.classflow.sync.FullSyncManager
import org.classflow.ui.agenda.AgendaScreen
import org.classflow.ui.components.GlassBackdropBlur
import org.classflow.ui.components.LocalMacPopoverAnchor
import org.classflow.ui.components.MacPopoverAnchorState
import org.classflow.ui.components.WallpaperBackground
import org.classflow.ui.components.rememberWallpaperDark
import org.classflow.ui.detail.CourseDetailBottomSheet
import org.classflow.ui.import.ImportArchiveKind
import org.classflow.ui.import.ImportPreviewDialog
import org.classflow.ui.import.PendingImportPreview
import org.classflow.ui.settings.MacSettingsDialog
import org.classflow.ui.settings.TimetableAppearanceDialog
import org.classflow.ui.settings.TimetableProfilesDialog
import org.classflow.ui.study.StudyScreen
import org.classflow.ui.timetable.*
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

data class ReminderOpenTarget(
    val key: String? = null,
    val sourceId: String? = null,
    val eventDate: String? = null,
    val occurrenceId: String? = null,
    val scheduleId: String? = null
)

class MainActivity : ComponentActivity() {
    private val targetTabState = mutableStateOf<NavigationTab?>(null)
    private val widgetTargetState = mutableStateOf<Pair<String, Int>?>(null)
    private val reminderTargetState = mutableStateOf<ReminderOpenTarget?>(null)

    @OptIn(ExperimentalMaterial3WindowSizeClassApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) {
            handleIntent(intent)
            // A user launch also repairs alarms that Android cleared during force-stop.
            org.classflow.notifications.ReminderScheduler.requestRebuild(this, rearm = true)
        } else {
            restorePendingTargets(savedInstanceState)
        }
        setContent {
            val windowSizeClass = calculateWindowSizeClass(this@MainActivity)
            MainApp(
                widthSizeClass = windowSizeClass.widthSizeClass,
                targetTab = targetTabState.value,
                widgetTarget = widgetTargetState.value,
                reminderTarget = reminderTargetState.value,
                onWidgetTargetConsumed = { widgetTargetState.value = null },
                onReminderTargetConsumed = { reminderTargetState.value = null },
                onTargetTabConsumed = { targetTabState.value = null }
            )
        }
    }

    override fun onStart() {
        super.onStart()
        AppForeground.update(true)
        runCatching {
            ViewModelProvider(this)[ClassFlowViewModel::class.java].setAppForeground(true)
        }
    }

    override fun onStop() {
        AppForeground.update(false)
        // Persist debounced settings/sync/ChatGPT drafts and stop foreground tickers before
        // the process can be reclaimed or frozen in the background.
        runCatching {
            val vm = ViewModelProvider(this)[ClassFlowViewModel::class.java]
            vm.setAppForeground(false)
            vm.flushSettings()
        }
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        targetTabState.value?.let { outState.putString(KEY_TARGET_TAB, it.name) }
        widgetTargetState.value?.let { (id, week) ->
            outState.putString(KEY_WIDGET_OCCURRENCE, id)
            outState.putInt(KEY_WIDGET_WEEK, week)
        }
        reminderTargetState.value?.let { target ->
            target.key?.let { outState.putString(KEY_REMINDER_KEY, it) }
            target.sourceId?.let { outState.putString(KEY_REMINDER_SOURCE, it) }
            target.eventDate?.let { outState.putString(KEY_REMINDER_DATE, it) }
            target.occurrenceId?.let { outState.putString(KEY_REMINDER_OCCURRENCE, it) }
            target.scheduleId?.let { outState.putString(KEY_REMINDER_SCHEDULE, it) }
        }
    }

    private fun restorePendingTargets(state: Bundle) {
        state.getString(KEY_TARGET_TAB)?.let { name ->
            runCatching { NavigationTab.valueOf(name) }.getOrNull()?.let { targetTabState.value = it }
        }
        state.getString(KEY_WIDGET_OCCURRENCE)?.let { id ->
            widgetTargetState.value = id to state.getInt(KEY_WIDGET_WEEK, 0)
        }
        val reminderKey = state.getString(KEY_REMINDER_KEY)
        val reminderSource = state.getString(KEY_REMINDER_SOURCE)
        val reminderDate = state.getString(KEY_REMINDER_DATE)
        if (reminderKey != null || reminderSource != null || reminderDate != null) {
            reminderTargetState.value = ReminderOpenTarget(
                key = reminderKey,
                sourceId = reminderSource,
                eventDate = reminderDate,
                occurrenceId = state.getString(KEY_REMINDER_OCCURRENCE),
                scheduleId = state.getString(KEY_REMINDER_SCHEDULE)
            )
        }
    }

    private fun handleIntent(intent: Intent?) {
        val tabExtra = intent?.getStringExtra("open_tab")
        if (tabExtra != null) {
            targetTabState.value = when (tabExtra) {
                "study" -> NavigationTab.STUDY
                "schedule", "agenda" -> NavigationTab.AGENDA
                "timetable" -> NavigationTab.TIMETABLE
                else -> NavigationTab.TIMETABLE
            }
        }
        val widgetOccurrence = intent?.getStringExtra("widget_occurrence_id")
        if (widgetOccurrence != null) {
            widgetTargetState.value = widgetOccurrence to intent.getIntExtra("widget_week", 0)
        }
        val reminderKey = intent?.getStringExtra("reminder_key")
        val reminderSourceId = intent?.getStringExtra("reminder_source_id")
        val reminderEventDate = intent?.getStringExtra("reminder_event_date")
        val reminderOccurrenceId = intent?.getStringExtra("reminder_occurrence_id")
        val reminderScheduleId = intent?.getStringExtra("reminder_schedule_id")
        if (reminderKey != null || reminderSourceId != null || reminderEventDate != null) {
            reminderTargetState.value = ReminderOpenTarget(
                key = reminderKey,
                sourceId = reminderSourceId,
                eventDate = reminderEventDate,
                occurrenceId = reminderOccurrenceId,
                scheduleId = reminderScheduleId
            )
        }
    }

    private companion object {
        const val KEY_TARGET_TAB = "cf_target_tab"
        const val KEY_WIDGET_OCCURRENCE = "cf_target_widget_occurrence"
        const val KEY_WIDGET_WEEK = "cf_target_widget_week"
        const val KEY_REMINDER_KEY = "cf_target_reminder_key"
        const val KEY_REMINDER_SOURCE = "cf_target_reminder_source"
        const val KEY_REMINDER_DATE = "cf_target_reminder_date"
        const val KEY_REMINDER_OCCURRENCE = "cf_target_reminder_occurrence"
        const val KEY_REMINDER_SCHEDULE = "cf_target_reminder_schedule"
    }
}

enum class NavigationTab {
    AGENDA,
    TIMETABLE,
    STUDY
}

@Composable
fun MainApp(
    widthSizeClass: WindowWidthSizeClass? = null,
    targetTab: NavigationTab? = null,
    widgetTarget: Pair<String, Int>? = null,
    reminderTarget: ReminderOpenTarget? = null,
    onWidgetTargetConsumed: () -> Unit = {},
    onReminderTargetConsumed: () -> Unit = {},
    onTargetTabConsumed: () -> Unit = {}
) {
    val vm: ClassFlowViewModel = viewModel()
    val appSettings = vm.appSettings
    val isDark = when (appSettings.themeMode) {
        "dark" -> true
        "light" -> false
        else -> isSystemInDarkTheme()
    }
    val isWallpaperDark = rememberWallpaperDark(
        preset = appSettings.wallpaperPreset,
        isSystemDark = isDark,
        usePureColor = appSettings.usePureColorBackground,
        customWallpaperUri = appSettings.customWallpaperUri
    )
    val view = LocalView.current
    val appContext = androidx.compose.ui.platform.LocalContext.current.applicationContext
    LaunchedEffect(AppForeground.isForeground) {
        vm.setAppForeground(AppForeground.isForeground)
    }
    LaunchedEffect(Unit) {
        val shouldStart = withContext(Dispatchers.IO) {
            runCatching {
                if (org.classflow.automation.ChatGPTConnection.isAutoStartEnabled(appContext)) {
                    val (tunnel, key) = org.classflow.automation.ChatGPTConnection.load(appContext)
                    tunnel.isNotBlank() && key.isNotBlank()
                } else false
            }.getOrDefault(false)
        }
        if (shouldStart) {
            runCatching {
                androidx.core.content.ContextCompat.startForegroundService(
                    appContext,
                    Intent(appContext, org.classflow.automation.ChatGPTService::class.java)
                )
            }
        }
    }
    ClassFlowTheme(darkTheme = isDark) {
        WallpaperBackground(
            isDark = isDark,
            wallpaperPreset = appSettings.wallpaperPreset,
            customWallpaperUri = appSettings.customWallpaperUri,
            usePureColorBackground = appSettings.usePureColorBackground
        ) {
            AdaptiveLayoutProvider(widthSizeClass = widthSizeClass) {
                val adaptiveLayout = LocalAdaptiveLayout.current
                // Floating capsule sits over wallpaper (follow wallpaper luminance); the compact
                // Material bottom bar draws the themed card color behind the navigation inset.
                val navBarDark = if (adaptiveLayout.usesFloatingCapsule) isWallpaperDark else isDark
                SideEffect {
                    (view.context as? Activity)?.window?.let { window ->
                        WindowCompat.getInsetsController(window, view).apply {
                            isAppearanceLightStatusBars = !isWallpaperDark
                            isAppearanceLightNavigationBars = !navBarDark
                        }
                    }
                }
                MainScreenHost(
                    vm = vm,
                    isDark = isDark,
                    isWallpaperDark = isWallpaperDark,
                    targetTab = targetTab,
                    widgetTarget = widgetTarget,
                    reminderTarget = reminderTarget,
                    onWidgetTargetConsumed = onWidgetTargetConsumed,
                    onReminderTargetConsumed = onReminderTargetConsumed,
                    onTargetTabConsumed = onTargetTabConsumed
                )
            }
        }
    }
}
