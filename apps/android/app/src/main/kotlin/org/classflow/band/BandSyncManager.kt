package org.classflow.band

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.classflow.data.local.CourseDataManager
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.Semester
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.SectionTime
import org.classflow.data.model.TimelineItem
import org.classflow.data.model.WeekPatternType
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.*

/**
 * Xiaomi Smart Band 10 & AstroBox Timetable Bridge.
 * Generates compact JSON payload formatted for Nexio / ClassFlow band applets,
 * and exports it to the AstroBox app storage directory or Bluetooth BLE cache.
 */
class BandSyncManager(private val context: Context) {


    /**
     * Serializes the complete timetable rules (semester, sections, course week matrix and recurring
     * calendar events) for the Vela QuickApp interconnect push. The band projects the current
     * teaching week locally, so pushes stay small and survive reopening without the phone.
     */
    fun serializeScheduleData(
        courses: List<Course>,
        calendarEvents: List<CalendarEvent>,
        semester: Semester,
        exceptions: List<ScheduleException> = emptyList()
    ): JSONObject {
        val totalWeeks = semester.totalWeeks.coerceIn(1, 60)
        val sections = (if (semester.sections.isNotEmpty()) semester.sections else CourseDataManager.defaultSectionTimes())
            .sortedBy { it.section }
        val sectionMap = sections.associateBy { it.section }

        val root = JSONObject()
        root.put("semester", JSONObject().apply {
            put("n", semester.name)
            put("sd", semester.startDate.take(10))
            put("tw", totalWeeks)
        })
        root.put("sections", JSONArray().apply {
            for (sec in sections) {
                put(JSONObject().apply {
                    put("n", sec.section)
                    put("s", sec.startTime)
                    put("e", sec.endTime)
                })
            }
        })

        val courseArray = JSONArray()
        for (course in courses) {
            for (schedule in course.schedules) {
                val weeks: List<Int> = when (schedule.weekPattern) {
                    WeekPatternType.ALL -> (1..totalWeeks).toList()
                    WeekPatternType.ODD -> (1..totalWeeks).filter { it % 2 == 1 }
                    WeekPatternType.EVEN -> (1..totalWeeks).filter { it % 2 == 0 }
                    WeekPatternType.CUSTOM -> {
                        val explicit = schedule.customWeeks.filter { it in 1..totalWeeks }.distinct().sorted()
                        if (explicit.isNotEmpty()) explicit else {
                            val start = schedule.startWeek.coerceIn(1, totalWeeks)
                            val end = schedule.endWeek.coerceIn(start, totalWeeks)
                            (start..end).toList()
                        }
                    }
                }
                if (weeks.isEmpty()) continue
                courseArray.put(JSONObject().apply {
                    put("i", schedule.id)
                    put("t", course.name)
                    put("r", schedule.teacher ?: course.teacher ?: "")
                    put("l", schedule.classroom ?: "")
                    put("c", course.color)
                    put("d", schedule.dayOfWeek)
                    put("a", schedule.startSection)
                    put("b", schedule.endSection)
                    put("w", JSONArray(weeks))
                })
            }
        }
        root.put("courses", courseArray)

        val eventsArray = JSONArray()
        for (event in calendarEvents) {
            val startDate = (event.startDate ?: event.startTime.take(10)).trim().take(10)
            if (startDate.isBlank()) continue
            val secondary = if (event.timeMode == "sections") {
                sectionMap[event.startSection ?: 1]
            } else null
            val secondaryEnd = if (event.timeMode == "sections") {
                sectionMap[event.endSection ?: event.startSection ?: 1]
            } else null
            val startClock = secondary?.startTime ?: normalizeClock(event.startTime, "08:00")
            val endClock = secondaryEnd?.endTime ?: normalizeClock(event.endTime, "09:00")
            eventsArray.put(JSONObject().apply {
                put("i", event.id)
                put("t", event.title)
                put("c", event.color)
                put("s", startClock)
                put("e", endClock)
                put("f", event.frequency.ifBlank { "none" })
                put("sd", startDate)
                event.endDate?.take(10)?.takeIf { it.isNotBlank() }?.let { put("ed", it) }
                if (event.customDaysOfWeek.isNotEmpty()) put("d", JSONArray(event.customDaysOfWeek))
                val repeatType = event.endRepeatType.ifBlank { "never" }
                if (repeatType != "never") put("et", repeatType)
                event.endRepeatUntil?.take(10)?.takeIf { it.isNotBlank() }?.let { put("eu", it) }
                event.endRepeatCount?.takeIf { it > 0 }?.let { put("ec", it) }
                if (event.excludedDates.isNotEmpty()) put("ex", JSONArray(event.excludedDates))
                event.location?.takeIf { it.isNotBlank() }?.let { put("l", it) }
            })
        }
        root.put("events", eventsArray)

        val exceptionsArray = JSONArray()
        for (exception in exceptions) {
            if (exception.unrecognizedType != null) continue
            exceptionsArray.put(JSONObject().apply {
                put("i", exception.id)
                put("sid", exception.scheduleId)
                put("od", exception.originalDate.take(10))
                put("ty", exception.type.name.lowercase(Locale.US))
                exception.targetDate?.take(10)?.takeIf { it.isNotBlank() }?.let { put("td", it) }
                exception.targetDayOfWeek?.let { put("dw", it) }
                exception.targetStartSection?.let { put("sa", it) }
                exception.targetEndSection?.let { put("sb", it) }
                exception.targetClassroom?.takeIf { it.isNotBlank() }?.let { put("tc", it) }
                exception.reason?.takeIf { it.isNotBlank() }?.let { put("rs", it) }
            })
        }
        root.put("exceptions", exceptionsArray)
        return root
    }

    private fun normalizeClock(raw: String?, fallback: String): String {
        val match = Regex("(\\d{1,2}):(\\d{2})").find(raw ?: "") ?: return fallback
        val hour = match.groupValues[1].toIntOrNull() ?: return fallback
        val minute = match.groupValues[2].toIntOrNull() ?: return fallback
        if (hour !in 0..23 || minute !in 0..59) return fallback
        return String.format(Locale.US, "%02d:%02d", hour, minute)
    }

    /**
     * Serializes current week occurrences into the Nexio-compatible band JSON structure.
     */
    fun serializeForBand(
        currentWeek: Int,
        occurrences: List<TimelineItem>,
        nextClass: TimelineItem? = null
    ): String {
        val root = JSONObject()
        root.put("version", 1)
        root.put("currentWeek", currentWeek)
        root.put("updatedAt", SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.getDefault()).format(Date()))

        // 1. Next Class Hero Item
        if (nextClass != null) {
            val nextObj = JSONObject()
            nextObj.put("title", nextClass.title)
            nextObj.put("location", nextClass.location ?: "")
            nextObj.put("teacher", nextClass.teacher ?: "")
            nextObj.put("startSection", nextClass.startSection)
            nextObj.put("endSection", nextClass.endSection)
            nextObj.put("startTime", nextClass.startTime ?: "")
            nextObj.put("endTime", nextClass.endTime ?: "")
            nextObj.put("statusText", "即将上课 ⏱")
            root.put("nextClass", nextObj)
        }

        // 2. Schedule Data by Day Index (0: Mon, 1: Tue, ... 6: Sun)
        val scheduleData = JSONObject()
        for (dayIdx in 0..6) {
            val dayOfWeekNum = dayIdx + 1 // 1: Mon .. 7: Sun
            val dayItems = occurrences.filter { it.dayOfWeek == dayOfWeekNum }
            val courseArr = JSONArray()

            for (item in dayItems) {
                val cObj = JSONObject()
                cObj.put("title", item.title)
                cObj.put("location", item.location ?: "")
                cObj.put("startSection", item.startSection)
                cObj.put("endSection", item.endSection)
                cObj.put("startTime", item.startTime ?: "")
                cObj.put("endTime", item.endTime ?: "")
                cObj.put("colorHex", item.color)
                courseArr.put(cObj)
            }
            scheduleData.put(dayIdx.toString(), courseArr)
        }
        root.put("scheduleData", scheduleData)

        return root.toString(2)
    }

    /**
     * Writes the timetable payload to the shared AstroBox staging path.
     * Path: /sdcard/Android/data/com.astrobox.band/files/apps/org.classflow.band/data.json
     * or app's external files directory for AstroBox manual import.
     */
    suspend fun pushToAstroBox(jsonPayload: String): Result<File> = withContext(Dispatchers.IO) {
        try {
            val targetDir = File(context.getExternalFilesDir(null), "band_exports")
            if (!targetDir.exists() && !targetDir.mkdirs()) {
                return@withContext Result.failure(IllegalStateException("Cannot create $targetDir"))
            }
            val targetFile = File(targetDir, "classflow_band_schedule.json")
            writeAtomically(targetFile, jsonPayload)

            // Legacy AstroBox shared path is best-effort only: direct /sdcard writes are
            // blocked by scoped storage on Android 11+, and a failure there must not
            // invalidate the export that already landed in the app's external files.
            val astroBoxDir = File("/sdcard/AstroBox/apps/org.classflow.band")
            if (astroBoxDir.isDirectory) {
                runCatching {
                    writeAtomically(File(astroBoxDir, "data.json"), jsonPayload)
                }
            }

            Result.success(targetFile)
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    private fun writeAtomically(target: File, content: String) {
        val temp = File(target.parentFile, "${target.name}.tmp")
        temp.writeText(content, Charsets.UTF_8)
        if (!temp.renameTo(target)) {
            target.writeText(content, Charsets.UTF_8)
            temp.delete()
        }
    }
}
