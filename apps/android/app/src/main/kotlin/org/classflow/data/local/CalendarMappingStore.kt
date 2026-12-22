package org.classflow.data.local

import android.content.Context
import org.classflow.data.model.CalendarMapping
import org.json.JSONArray
import org.json.JSONObject

/** Device-local mapping records for Android CalendarContract synchronization. */
object CalendarMappingStore {
    private const val PREFS_NAME = "classflow_calendar_state"
    private const val KEY_MAPPINGS = "calendar_mappings_json"
    private const val KEY_LAST_SYNC = "calendar_last_sync"

    fun loadMappings(context: Context): List<CalendarMapping> {
        val json = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_MAPPINGS, null) ?: return emptyList()
        return runCatching {
            val arr = JSONArray(json)
            (0 until arr.length()).mapNotNull { i ->
                val obj = arr.optJSONObject(i) ?: return@mapNotNull null
                CalendarMapping(
                    id = obj.optString("id"),
                    semesterId = obj.optString("semesterId"),
                    courseId = obj.optString("courseId"),
                    scheduleId = obj.optString("scheduleId"),
                    occurrenceDate = obj.optString("occurrenceDate"),
                    startSection = obj.optInt("startSection"),
                    endSection = obj.optInt("endSection"),
                    externalEventId = obj.optString("externalEventId"),
                    contentHash = obj.optString("contentHash"),
                    lastSyncedAt = obj.optString("lastSyncedAt"),
                    calendarId = if (obj.has("calendarId") && !obj.isNull("calendarId")) obj.optLong("calendarId") else null
                )
            }
        }.getOrDefault(emptyList())
    }

    fun saveMappings(context: Context, mappings: List<CalendarMapping>) {
        val arr = JSONArray()
        mappings.forEach { m ->
            arr.put(JSONObject().apply {
                put("id", m.id)
                put("semesterId", m.semesterId)
                put("courseId", m.courseId)
                put("scheduleId", m.scheduleId)
                put("occurrenceDate", m.occurrenceDate)
                put("startSection", m.startSection)
                put("endSection", m.endSection)
                put("externalEventId", m.externalEventId)
                put("contentHash", m.contentHash)
                put("lastSyncedAt", m.lastSyncedAt)
                m.calendarId?.let { put("calendarId", it) }
            })
        }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putString(KEY_MAPPINGS, arr.toString()).apply()
    }

    fun lastSyncTime(context: Context): String? =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_LAST_SYNC, null)

    fun saveLastSync(context: Context, time: String) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putString(KEY_LAST_SYNC, time).apply()
    }

    fun clear(context: Context) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().remove(KEY_MAPPINGS).remove(KEY_LAST_SYNC).apply()
    }
}
