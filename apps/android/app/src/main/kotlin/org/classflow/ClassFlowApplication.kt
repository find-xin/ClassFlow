package org.classflow

import android.app.Application
import androidx.room.Room
import org.classflow.data.local.ClassFlowDatabase

class ClassFlowApplication : Application() {
    private val handler = android.os.Handler(android.os.Looper.getMainLooper())
    private val refreshScheduledUpdates = Runnable {
        org.classflow.notifications.ReminderScheduler.requestRebuild(this)
        org.classflow.widgets.NextClassWidgetRefresh.request(this)
    }
    private val dataListener = android.content.SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key in setOf("courses_json", "schedules_json", "sections_json", "semesters_json", "exceptions_json", "study_tasks_json")) {
            handler.removeCallbacks(refreshScheduledUpdates)
            handler.postDelayed(refreshScheduledUpdates, 500)
        }
    }
    // Most process starts are for widgets, alarms or MCP. Room is not used by these paths.
    val database: ClassFlowDatabase by lazy {
        Room.databaseBuilder(applicationContext, ClassFlowDatabase::class.java, "classflow_database")
            .fallbackToDestructiveMigration().build()
    }

    override fun onCreate() {
        super.onCreate()
        org.classflow.notifications.FocusNotificationController.installContext(this)
        getSharedPreferences("classflow_courses_prefs", MODE_PRIVATE).registerOnSharedPreferenceChangeListener(dataListener)
        syncExtraLargeWidgetAvailability()
    }

    // Phone builds do not offer the XL (6x4) home-screen widget; tablets keep it enabled.
    private fun syncExtraLargeWidgetAvailability() {
        val component = android.content.ComponentName(
            this,
            org.classflow.widgets.ExtraLargeWeekTimetableWidgetReceiver::class.java
        )
        val desired = if (resources.configuration.smallestScreenWidthDp >= 600) {
            android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } else {
            android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        }
        runCatching {
            if (packageManager.getComponentEnabledSetting(component) != desired) {
                packageManager.setComponentEnabledSetting(
                    component,
                    desired,
                    android.content.pm.PackageManager.DONT_KILL_APP
                )
            }
        }
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        org.classflow.data.local.WidgetDataManager.triggerWidgetUpdate(this)
    }
}
