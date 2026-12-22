package org.classflow.ui.state

import androidx.compose.runtime.saveable.Saver
import org.classflow.data.local.CourseDataManager
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.OccurrenceStatus
import org.classflow.data.model.StudyTask
import org.classflow.data.model.TimetableProfile
import org.classflow.data.model.TimelineItem
import org.json.JSONObject

/** Saveable bridges for editor targets so process recreation reopens the same edit sheet. */
val CourseDraftSaver: Saver<Course?, String> = Saver(
    save = { course -> course?.let { runCatching { CourseDataManager.serializeCourses(listOf(it)) }.getOrNull() } },
    restore = { raw -> runCatching { CourseDataManager.deserializeCourses(raw).firstOrNull() }.getOrNull() }
)

val CalendarEventDraftSaver: Saver<CalendarEvent?, String> = Saver(
    save = { event -> event?.let { runCatching { CourseDataManager.serializeSchedules(listOf(it)) }.getOrNull() } },
    restore = { raw -> runCatching { CourseDataManager.deserializeSchedules(raw).firstOrNull() }.getOrNull() }
)

val StudyTaskDraftSaver: Saver<StudyTask?, String> = Saver(
    save = { task -> task?.let { runCatching { CourseDataManager.serializeStudyTasks(listOf(it)) }.getOrNull() } },
    restore = { raw -> runCatching { CourseDataManager.deserializeStudyTasks(raw).firstOrNull() }.getOrNull() }
)

val TimetableProfileDraftSaver: Saver<TimetableProfile?, String> = Saver(
    save = { profile -> profile?.let { runCatching { CourseDataManager.serializeTimetableProfiles(listOf(it)) }.getOrNull() } },
    restore = { raw -> runCatching { CourseDataManager.deserializeTimetableProfiles(raw).firstOrNull() }.getOrNull() }
)

private fun JSONObject.putNullable(key: String, value: Any?) {
    if (value != null) put(key, value)
}

private fun JSONObject.nullableString(key: String): String? =
    if (has(key) && !isNull(key)) optString(key) else null

val TimelineItemDraftSaver: Saver<TimelineItem?, String> = Saver(
    save = { item ->
        item?.let {
            JSONObject().apply {
                put("id", it.id)
                putNullable("recurrenceOriginDate", it.recurrenceOriginDate)
                putNullable("courseId", it.courseId)
                putNullable("scheduleId", it.scheduleId)
                putNullable("calendarEventId", it.calendarEventId)
                put("title", it.title)
                putNullable("location", it.location)
                put("date", it.date)
                put("dayOfWeek", it.dayOfWeek)
                put("startSection", it.startSection)
                put("endSection", it.endSection)
                putNullable("startTime", it.startTime)
                putNullable("endTime", it.endTime)
                put("weekNumber", it.weekNumber)
                put("isCurrentWeek", it.isCurrentWeek)
                put("status", it.status.name)
                put("color", it.color)
                putNullable("teacher", it.teacher)
                putNullable("notes", it.notes)
                putNullable("credit", it.credit)
                put("hasConflict", it.hasConflict)
                put("isAllDay", it.isAllDay)
                put("isTask", it.isTask)
                put("isCompleted", it.isCompleted)
                put("isRecurring", it.isRecurring)
            }.toString()
        }
    },
    restore = { raw ->
        runCatching {
            val o = JSONObject(raw)
            TimelineItem(
                id = o.getString("id"),
                recurrenceOriginDate = o.nullableString("recurrenceOriginDate"),
                courseId = o.nullableString("courseId"),
                scheduleId = o.nullableString("scheduleId"),
                calendarEventId = o.nullableString("calendarEventId"),
                title = o.getString("title"),
                location = o.nullableString("location"),
                date = o.getString("date"),
                dayOfWeek = o.optInt("dayOfWeek", 1),
                startSection = o.optInt("startSection", 1),
                endSection = o.optInt("endSection", 1),
                startTime = o.nullableString("startTime"),
                endTime = o.nullableString("endTime"),
                weekNumber = o.optInt("weekNumber", 1),
                isCurrentWeek = o.optBoolean("isCurrentWeek", true),
                status = runCatching { OccurrenceStatus.valueOf(o.optString("status", "NORMAL")) }
                    .getOrDefault(OccurrenceStatus.NORMAL),
                color = o.optString("color", "#4F46E5"),
                teacher = o.nullableString("teacher"),
                notes = o.nullableString("notes"),
                credit = if (o.has("credit") && !o.isNull("credit")) o.optDouble("credit") else null,
                hasConflict = o.optBoolean("hasConflict", false),
                isAllDay = o.optBoolean("isAllDay", false),
                isTask = o.optBoolean("isTask", false),
                isCompleted = o.optBoolean("isCompleted", false),
                isRecurring = o.optBoolean("isRecurring", false)
            )
        }.getOrNull()
    }
)
