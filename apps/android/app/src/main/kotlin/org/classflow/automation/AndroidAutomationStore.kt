package org.classflow.automation

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

class AndroidAutomationStore(private val context: Context) : AutomationStore {
    private val prefs = context.getSharedPreferences("classflow_courses_prefs", Context.MODE_PRIVATE)
    private val keys = mapOf("semesters" to "semesters_json", "sections" to "sections_json", "courses" to "courses_json",
        "events" to "schedules_json", "tasks" to "study_tasks_json", "exceptions" to "exceptions_json", "tombstones" to "tombstones_json")

    // Shared monitor with CourseDataManager @Synchronized saves so a compare+commit cannot
    // interleave with a UI persistence call (and vice versa).
    private var baseline: JSONObject? = null

    private fun readLocked(): JSONObject = JSONObject().also { out ->
        keys.forEach { (kind, key) -> out.put(kind, JSONArray(prefs.getString(key, "[]"))) }
        out.put("receipts", JSONObject(prefs.getString("automation_receipts_json", "{}")!!))
    }

    override fun read(): JSONObject = synchronized(org.classflow.data.local.CourseDataManager) {
        val snapshot = readLocked()
        if (baseline == null) baseline = JSONObject(snapshot.toString())
        snapshot
    }

    override fun finishCall() {
        baseline = null
    }

    override fun applyCleanup(plan: org.classflow.data.local.CalendarCancellationCleanup.Plan) {
        synchronized(org.classflow.data.local.CourseDataManager) {
            org.classflow.data.local.CourseDataManager.applyCalendarCancellationCleanup(context, plan)
            prefs.edit().putString("automation_maintenance_change", java.util.UUID.randomUUID().toString()).apply()
        }
    }

    override fun commit(snapshot: JSONObject) {
        synchronized(org.classflow.data.local.CourseDataManager) {
            val expected = baseline
            val before = readLocked()
            if (expected != null && before.toString() != expected.toString()) {
                baseline = null
                error("本地数据在自动化执行期间已更新，请重新读取后重试")
            }
            fun write(value: JSONObject): Boolean {
                val editor = prefs.edit()
                keys.forEach { (kind, key) -> editor.putString(key, value.getJSONArray(kind).toString()) }
                return editor.putString("automation_receipts_json", value.getJSONObject("receipts").toString()).commit()
            }
            if (!write(snapshot)) {
                write(before)
                error("本地持久化失败")
            }
            baseline = null
        }
    }
}
