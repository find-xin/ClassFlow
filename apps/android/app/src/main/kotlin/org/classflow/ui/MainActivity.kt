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
import org.classflow.ui.components.isWallpaperDark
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

class MainActivity : ComponentActivity() {
    private val targetTabState = mutableStateOf<NavigationTab?>(null)
    private val widgetTargetState = mutableStateOf<Pair<String, Int>?>(null)

    @OptIn(ExperimentalMaterial3WindowSizeClassApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) {
            handleIntent(intent)
            // A user launch also repairs alarms that Android cleared during force-stop.
            org.classflow.notifications.ReminderScheduler.requestRebuild(this, rearm = true)
        }
        setContent {
            val windowSizeClass = calculateWindowSizeClass(this@MainActivity)
            MainApp(
                widthSizeClass = windowSizeClass.widthSizeClass,
                targetTab = targetTabState.value,
                widgetTarget = widgetTargetState.value,
                onWidgetTargetConsumed = { widgetTargetState.value = null },
                onTargetTabConsumed = { targetTabState.value = null }
            )
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        targetTabState.value = when (intent?.getStringExtra("open_tab")) {
            "study" -> NavigationTab.STUDY
            "schedule", "agenda" -> NavigationTab.AGENDA
            else -> NavigationTab.TIMETABLE
        }
        widgetTargetState.value = intent?.getStringExtra("widget_occurrence_id")?.let {
            it to intent.getIntExtra("widget_week", 0)
        }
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
    onWidgetTargetConsumed: () -> Unit = {},
    onTargetTabConsumed: () -> Unit = {}
) {
    val vm: ClassFlowViewModel = viewModel()
    val appSettings = vm.appSettings
    val isDark = when (appSettings.themeMode) {
        "dark" -> true
        "light" -> false
        else -> isSystemInDarkTheme()
    }
    val isWallpaperDark = isWallpaperDark(
        preset = appSettings.wallpaperPreset,
        isSystemDark = isDark,
        usePureColor = appSettings.usePureColorBackground,
        customWallpaperUri = appSettings.customWallpaperUri
    )
    val view = LocalView.current
    val appContext = androidx.compose.ui.platform.LocalContext.current.applicationContext
    LaunchedEffect(Unit) {
        runCatching {
            if (org.classflow.automation.ChatGPTConnection.isAutoStartEnabled(appContext)) {
                val (tunnel, key) = org.classflow.automation.ChatGPTConnection.load(appContext)
                if (tunnel.isNotBlank() && key.isNotBlank()) {
                    androidx.core.content.ContextCompat.startForegroundService(
                        appContext,
                        Intent(appContext, org.classflow.automation.ChatGPTService::class.java)
                    )
                }
            }
        }
    }
    SideEffect {
        (view.context as? Activity)?.window?.let { window ->
            WindowCompat.getInsetsController(window, view).apply {
                isAppearanceLightStatusBars = !isDark
                isAppearanceLightNavigationBars = !isDark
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
                MainScreenHost(
                    vm = vm,
                    isDark = isDark,
                    isWallpaperDark = isWallpaperDark,
                    targetTab = targetTab,
                    widgetTarget = widgetTarget,
                    onWidgetTargetConsumed = onWidgetTargetConsumed,
                    onTargetTabConsumed = onTargetTabConsumed
                )
            }
        }
    }
}
