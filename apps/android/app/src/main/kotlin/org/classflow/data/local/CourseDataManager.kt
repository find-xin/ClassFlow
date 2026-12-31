package org.classflow.data.local

import android.content.Context
import org.classflow.data.model.*
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/**
 * Unified Local First Course & Schedule Storage Manager:
 * Serves as the single local source of truth for all courses, schedules, section times,
 * semesters, and focus records.
 * Persists deterministically to SharedPreferences JSON, ensuring immediate persistence
 * across process restarts, widget refreshes, and app kills.
 */
object CourseDataManager {
    private const val PREFS_NAME = "classflow_courses_prefs"
    private const val KEY_COURSES = "courses_json"
    private const val KEY_SCHEDULES = "schedules_json"
    private const val KEY_SECTIONS = "sections_json"
    private const val KEY_SEMESTERS = "semesters_json"
    private const val KEY_FOCUS_RECORDS = "focus_records_json"
    private const val KEY_STUDY_TASKS = "study_tasks_json"
    private const val KEY_DAILY_MINUTES = "daily_minutes_json"
    private const val KEY_TOP_COURSES = "top_courses_json"
    private const val KEY_EXCEPTIONS = "exceptions_json"
    private const val KEY_TOMBSTONES = "tombstones_json"

    // MARK: - Courses Persistence & Serialization

    fun deserializeCourses(jsonStr: String, strict: Boolean = false): List<Course> {
        val arr = try { JSONArray(jsonStr) } catch (e: Exception) { if (strict) throw e; return emptyList() }
        val courses = mutableListOf<Course>()
        for (i in 0 until arr.length()) {
            try {
                val cObj = arr.getJSONObject(i)
                val courseId = cObj.optNullableString("id").orEmpty().ifBlank { UUID.randomUUID().toString() }
                val schedList = mutableListOf<CourseSchedule>()
                val schedArr = cObj.optJSONArray("schedules")
                if (schedArr != null) {
                    for (j in 0 until schedArr.length()) {
                        val sObj = schedArr.getJSONObject(j)
                        val customWeeks = mutableListOf<Int>()
                        var startW = 1
                        var endW = 30
                        var wp = WeekPatternType.ALL

                        val wpRaw = sObj.opt("weekPattern")
                        if (wpRaw is JSONObject) {
                            val typeStr = wpRaw.optStringOr("type", "all").uppercase()
                            wp = try { WeekPatternType.valueOf(typeStr) } catch (_: Exception) { WeekPatternType.ALL }
                            startW = wpRaw.optInt("startWeek", 1)
                            endW = wpRaw.optInt("endWeek", 30)
                            val cwArr = wpRaw.optJSONArray("customWeeks")
                            if (cwArr != null) {
                                for (w in 0 until cwArr.length()) customWeeks.add(cwArr.getInt(w))
                            }
                        } else if (wpRaw is String) {
                            wp = try { WeekPatternType.valueOf(wpRaw.uppercase()) } catch (_: Exception) { WeekPatternType.ALL }
                        }

                        if (customWeeks.isEmpty()) {
                            val weeksArr = sObj.optJSONArray("customWeeks")
                            if (weeksArr != null) {
                                for (w in 0 until weeksArr.length()) customWeeks.add(weeksArr.getInt(w))
                            }
                        }
                        val customStart = sObj.optNonEmptyString("customStartTime")
                        val customEnd = sObj.optNonEmptyString("customEndTime")
                        val safeStartWeek = startW.coerceIn(1, 60)
                        val safeEndWeek = endW.coerceIn(safeStartWeek, 60)
                        val safeCustomWeeks = customWeeks.filter { it in 1..60 }.distinct().sorted()
                        val safeDay = sObj.optInt("dayOfWeek", 1).coerceIn(1, 7)
                        val safeStartSection = sObj.optInt("startSection", 1).coerceIn(1, 60)
                        val safeEndSection = sObj.optInt("endSection", safeStartSection + 1).coerceIn(safeStartSection, 60)

                        schedList.add(
                            CourseSchedule(
                                id = sObj.optNullableString("id").orEmpty().ifBlank { UUID.randomUUID().toString() },
                                courseId = courseId,
                                dayOfWeek = safeDay,
                                startSection = safeStartSection,
                                endSection = safeEndSection,
                                classroom = sObj.optNonEmptyString("classroom"),
                                teacher = sObj.optNonEmptyString("teacher"),
                                weekPattern = wp,
                                customWeeks = safeCustomWeeks,
                                customStartTime = customStart,
                                customEndTime = customEnd,
                                startWeek = safeStartWeek,
                                endWeek = safeEndWeek
                            )
                        )
                    }
                }

                courses.add(
                    Course(
                        id = courseId,
                        semesterId = cObj.optStringOr("semesterId", "sem_1"),
                        name = cObj.optStringOr("name", "未命名课程"),
                        teacher = cObj.optNonEmptyString("teacher"),
                        credit = if (cObj.has("credit") && !cObj.isNull("credit")) {
                            val num = cObj.optDouble("credit")
                            if (num.isNaN()) null else num
                        } else null,
                        color = cObj.optStringOr("color", "#4F46E5"),
                        notes = cObj.optNonEmptyString("notes"),
                        schedules = schedList
                    )
                )
            } catch (e: Exception) {
                if (strict) throw e
            }
        }
        return courses
    }


    fun ensureValidUuid(rawId: String?): String {
        if (rawId.isNullOrBlank()) return UUID.randomUUID().toString()
        return try {
            UUID.fromString(rawId).toString()
        } catch (_: Exception) {
            UUID.nameUUIDFromBytes(rawId.toByteArray(Charsets.UTF_8)).toString()
        }
    }

    fun serializeCourses(courses: List<Course>): String {
        val arr = JSONArray()
        for (c in courses) {
            val cObj = JSONObject()
            cObj.put("id", c.id)
            cObj.put("semesterId", c.semesterId)
            cObj.put("name", c.name)
            cObj.put("teacher", c.teacher ?: "")
            if (c.credit != null) cObj.put("credit", c.credit)
            cObj.put("color", c.color)
            cObj.put("notes", c.notes ?: "")

            val schedArr = JSONArray()
            for (s in c.schedules) {
                val sObj = JSONObject()
                sObj.put("id", s.id)
                sObj.put("courseId", s.courseId ?: c.id)
                sObj.put("dayOfWeek", s.dayOfWeek)
                sObj.put("startSection", s.startSection)
                sObj.put("endSection", s.endSection)
                sObj.put("classroom", s.classroom ?: "")
                sObj.put("teacher", s.teacher ?: "")

                // Schema compliant weekPattern object
                val wpObj = JSONObject()
                wpObj.put("type", s.weekPattern.name.lowercase())
                wpObj.put("startWeek", s.startWeek)
                wpObj.put("endWeek", s.endWeek)
                val weeksArr = JSONArray()
                s.customWeeks.forEach { weeksArr.put(it) }
                wpObj.put("customWeeks", weeksArr)
                sObj.put("weekPattern", wpObj)

                // Top-level customWeeks for legacy backwards compatibility
                sObj.put("customWeeks", weeksArr)

                if (s.customStartTime != null) sObj.put("customStartTime", s.customStartTime)
                if (s.customEndTime != null) sObj.put("customEndTime", s.customEndTime)
                schedArr.put(sObj)
            }
            cObj.put("schedules", schedArr)
            arr.put(cObj)
        }
        return arr.toString()
    }

    // UUIDs identify distinct courses and time slots; matching labels and times do not.
    fun consolidateSchedules(schedules: List<CourseSchedule>): List<CourseSchedule> =
        schedules.distinctBy { it.id.lowercase() }

    fun consolidateCourses(courses: List<Course>): List<Course> =
        courses.distinctBy { it.id.lowercase() }.map { it.copy(schedules = consolidateSchedules(it.schedules)) }

    fun loadCourses(context: Context): List<Course> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val tombstones = loadTombstones(context).map { it.entityId.lowercase() }.toSet()
        fun filterByTombstones(items: List<Course>): List<Course> {
            if (tombstones.isEmpty()) return items
            return items.filterNot { it.id.lowercase() in tombstones }.map { course ->
                course.copy(schedules = course.schedules.filterNot { it.id.lowercase() in tombstones })
            }
        }
        if (!prefs.contains(KEY_COURSES)) {
            val filtered = filterByTombstones(defaultCourses())
            saveCourses(context, filtered)
            return filtered
        }
        val jsonStr = prefs.getString(KEY_COURSES, "[]") ?: "[]"
        return filterByTombstones(deserializeCourses(jsonStr))
    }

    @Synchronized
    fun saveCourses(context: Context, courses: List<Course>) {
        val consolidated = courses
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_COURSES, serializeCourses(consolidated)).apply()
    }

    // MARK: - Schedules (Calendar Events) Persistence & Serialization

    fun deserializeSchedules(jsonStr: String, strict: Boolean = false): List<CalendarEvent> {
        val arr = try { JSONArray(jsonStr) } catch (e: Exception) { if (strict) throw e; return emptyList() }
        val list = mutableListOf<CalendarEvent>()
        for (i in 0 until arr.length()) {
            try {
                val obj = arr.getJSONObject(i)
                val daysList = mutableListOf<Int>()
                val daysArr = obj.optJSONArray("customDaysOfWeek")
                if (daysArr != null) {
                    for (d in 0 until daysArr.length()) daysList.add(daysArr.getInt(d))
                }
                val weeksList = mutableListOf<Int>()
                val weeksArr = obj.optJSONArray("customWeeks")
                if (weeksArr != null) {
                    for (w in 0 until weeksArr.length()) weeksList.add(weeksArr.getInt(w))
                }
                val rawStartSection = if (obj.has("startSection") && !obj.isNull("startSection")) obj.getInt("startSection").coerceAtLeast(1) else null
                val rawEndSection = if (obj.has("endSection") && !obj.isNull("endSection")) obj.getInt("endSection").coerceAtLeast(1) else null
                val safeEndSection = rawEndSection?.let { if (rawStartSection != null) maxOf(it, rawStartSection) else it }

                list.add(
                    CalendarEvent(
                        id = obj.optNullableString("id").orEmpty().ifBlank { UUID.randomUUID().toString() },
                        calendarId = obj.optNullableString("calendarId").orEmpty().ifBlank { UUID.randomUUID().toString() },
                        semesterId = obj.optNonEmptyString("semesterId"),
                        title = obj.optStringOr("title", "未命名日程"),
                        startTime = obj.optStringOr("startTime", "08:00"),
                        endTime = obj.optStringOr("endTime", "09:00"),
                        isAllDay = obj.optBoolean("isAllDay", false),
                        isTask = obj.optBoolean("isTask", false),
                        isCompleted = obj.optBoolean("isCompleted", false),
                        courseId = obj.optNonEmptyString("courseId"),
                        courseName = obj.optNonEmptyString("courseName"),
                        priority = TaskRecurrence.normalizePriority(obj.optStringOr("priority", "medium")),
                        dueDate = obj.optNonEmptyString("dueDate"),
                        targetMinutes = if (obj.has("targetMinutes") && !obj.isNull("targetMinutes")) obj.getInt("targetMinutes") else null,
                        location = obj.optNonEmptyString("location"),
                        description = obj.optNonEmptyString("description"),
                        color = obj.optStringOr("color", "#039BE5"),
                        frequency = obj.optStringOr("frequency", "none"),
                        timeMode = obj.optNullableString("timeMode")?.takeIf { it == "sections" || it == "time" },
                        reminderConfigured = if (obj.has("reminderConfigured") && !obj.isNull("reminderConfigured")) obj.optBoolean("reminderConfigured") else if (obj.has("alertMinutesBefore") && !obj.isNull("alertMinutesBefore")) true else null,
                        alertMinutes = if (obj.has("alertMinutesBefore") && !obj.isNull("alertMinutesBefore")) obj.getInt("alertMinutesBefore") else if (obj.has("alertMinutes") && !obj.isNull("alertMinutes")) obj.getInt("alertMinutes") else null,
                        intervalWeeks = obj.optInt("intervalWeeks", 1),
                        startSection = rawStartSection,
                        endSection = safeEndSection,
                        customDaysOfWeek = daysList.filter { it in 1..7 }.distinct().sorted(),
                        customWeeks = weeksList.filter { it in 1..60 }.distinct().sorted(),
                        excludedDates = obj.optJSONArray("excludedDates")?.let { dates -> (0 until dates.length()).map { dates.getString(it) }.distinct().sorted() } ?: emptyList(),
                        endRepeatType = TaskRecurrence.normalizeEndRepeatType(obj.optStringOr("endRepeatType", "never")),
                        endRepeatUntil = obj.optNonEmptyString("endRepeatUntil"),
                        endRepeatCount = if (obj.has("endRepeatCount") && !obj.isNull("endRepeatCount")) obj.getInt("endRepeatCount") else null,
                        startDate = obj.optNonEmptyString("startDate"),
                        endDate = obj.optNonEmptyString("endDate")
                    )
                )
            } catch (e: Exception) {
                if (strict) throw e
            }
        }
        return list
    }


    fun serializeSchedules(schedules: List<CalendarEvent>): String {
        val arr = JSONArray()
        for (s in schedules) {
            val obj = JSONObject()
            obj.put("id", s.id)
            obj.put("calendarId", s.calendarId)
            if (s.semesterId != null) obj.put("semesterId", s.semesterId)
            obj.put("title", s.title)
            obj.put("startTime", s.startTime)
            obj.put("endTime", s.endTime)
            obj.put("isAllDay", s.isAllDay)
            obj.put("isTask", s.isTask)
            obj.put("isCompleted", s.isCompleted)
            if (s.courseId != null) obj.put("courseId", s.courseId)
            if (s.courseName != null) obj.put("courseName", s.courseName)
            obj.put("priority", s.priority)
            if (s.dueDate != null) obj.put("dueDate", s.dueDate)
            if (s.targetMinutes != null) obj.put("targetMinutes", s.targetMinutes)
            obj.put("location", s.location ?: "")
            obj.put("description", s.description ?: "")
            obj.put("color", s.color)
            obj.put("frequency", s.frequency)
            obj.put("excludedDates", JSONArray(s.excludedDates.distinct().sorted()))
            if (s.timeMode != null) obj.put("timeMode", s.timeMode)
            if (s.alertMinutes != null) obj.put("alertMinutesBefore", s.alertMinutes)
            if (s.reminderConfigured != null) obj.put("reminderConfigured", s.reminderConfigured)
            obj.put("intervalWeeks", s.intervalWeeks)
            if (s.startSection != null) obj.put("startSection", s.startSection)
            if (s.endSection != null) obj.put("endSection", s.endSection)
            val daysArr = JSONArray()
            s.customDaysOfWeek.forEach { daysArr.put(it) }
            obj.put("customDaysOfWeek", daysArr)
            val weeksArr = JSONArray()
            s.customWeeks.forEach { weeksArr.put(it) }
            obj.put("customWeeks", weeksArr)
            obj.put("endRepeatType", s.endRepeatType)
            if (s.endRepeatUntil != null) obj.put("endRepeatUntil", s.endRepeatUntil)
            if (s.endRepeatCount != null) obj.put("endRepeatCount", s.endRepeatCount)
            if (s.startDate != null) obj.put("startDate", s.startDate)
            if (s.endDate != null) obj.put("endDate", s.endDate)
            arr.put(obj)
        }
        return arr.toString()
    }

    // Separate series can share names and times while having different date ranges or alerts.
    fun consolidateCalendarEvents(events: List<CalendarEvent>): List<CalendarEvent> =
        events.distinctBy { it.id.lowercase() }

    fun loadSchedules(context: Context): List<CalendarEvent> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_SCHEDULES)) {
            val defaults = defaultSchedules()
            val tombstones = loadTombstones(context).map { it.entityId.lowercase() }.toSet()
            val filtered = defaults.filterNot { it.id.lowercase() in tombstones }
            saveSchedules(context, filtered)
            return filtered
        }
        val jsonStr = prefs.getString(KEY_SCHEDULES, "[]") ?: "[]"
        val schedules = deserializeSchedules(jsonStr)
        val consolidated = schedules
        val tombstones = loadTombstones(context).map { it.entityId.lowercase() }.toSet()
        return if (tombstones.isEmpty()) consolidated else consolidated.filterNot { it.id.lowercase() in tombstones }
    }

    @Synchronized
    fun saveSchedules(context: Context, schedules: List<CalendarEvent>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val local = deserializeSchedules(prefs.getString(KEY_SCHEDULES, "[]") ?: "[]").associateBy { it.id.lowercase() }
        val preserved = schedules.map { incoming -> incoming.copy(excludedDates = (incoming.excludedDates + (local[incoming.id.lowercase()]?.excludedDates ?: emptyList())).distinct().sorted()) }
        prefs.edit().putString(KEY_SCHEDULES, serializeSchedules(preserved)).apply()
    }

    @Synchronized
    fun replaceSchedules(context: Context, schedules: List<CalendarEvent>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_SCHEDULES, serializeSchedules(schedules)).apply()
    }

    // MARK: - Section Times Persistence & Serialization

    fun deserializeSectionTimes(jsonStr: String): List<SectionTime> {
        return try {
            val list = mutableListOf<SectionTime>()
            val arr = JSONArray(jsonStr)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                list.add(
                    SectionTime(
                        section = obj.getInt("section"),
                        startTime = obj.getString("startTime"),
                        endTime = obj.getString("endTime")
                    )
                )
            }
            if (list.isEmpty()) defaultSectionTimes() else list
        } catch (_: Exception) {
            defaultSectionTimes()
        }
    }

    fun serializeSectionTimes(sections: List<SectionTime>): String {
        val arr = JSONArray()
        for (sec in sections) {
            val obj = JSONObject()
            obj.put("section", sec.section)
            obj.put("startTime", sec.startTime)
            obj.put("endTime", sec.endTime)
            arr.put(obj)
        }
        return arr.toString()
    }

    fun loadSectionTimes(context: Context): List<SectionTime> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val jsonStr = prefs.getString(KEY_SECTIONS, null)
        if (jsonStr.isNullOrBlank()) {
            val defaults = defaultSectionTimes()
            saveSectionTimes(context, defaults)
            return defaults
        }
        return deserializeSectionTimes(jsonStr)
    }

    @Synchronized
    fun saveSectionTimes(context: Context, sections: List<SectionTime>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_SECTIONS, serializeSectionTimes(sections)).apply()
    }

    // MARK: - Semesters Persistence & Serialization

    fun deserializeSemesters(jsonStr: String, strict: Boolean = false): List<Semester> {
        val arr = try { JSONArray(jsonStr) } catch (e: Exception) { if (strict) throw e; return defaultSemesters() }
        val list = mutableListOf<Semester>()
        for (i in 0 until arr.length()) {
            try {
                val obj = arr.getJSONObject(i)
                val rawId = obj.optStringOr("id", "")
                val validId = if (rawId.isBlank()) UUID.randomUUID().toString() else rawId
                val secList = mutableListOf<SectionTime>()
                val secArr = obj.optJSONArray("sections")
                if (secArr != null) {
                    for (k in 0 until secArr.length()) {
                        val secObj = secArr.getJSONObject(k)
                        secList.add(
                            SectionTime(
                                section = secObj.optInt("section", k + 1).coerceAtLeast(1),
                                startTime = secObj.optStringOr("startTime", "08:00"),
                                endTime = secObj.optStringOr("endTime", "08:45")
                            )
                        )
                    }
                }
                list.add(
                    Semester(
                        id = validId,
                        name = obj.optStringOr("name", "新学期"),
                        startDate = obj.optStringOr("startDate", "2026-09-01"),
                        endDate = obj.optStringOr("endDate", "2027-01-20"),
                        totalWeeks = obj.optInt("totalWeeks", 16).coerceIn(1, 60),
                        isCurrent = obj.optBoolean("isCurrent", false),
                        timeZone = obj.optStringOr("timeZone", "Asia/Shanghai"),
                        sections = secList
                    )
                )
            } catch (e: Exception) {
                if (strict) throw e
            }
        }
        return if (list.isEmpty() && !strict) defaultSemesters() else list
    }


    fun serializeSemesters(semesters: List<Semester>): String {
        val arr = JSONArray()
        for (s in semesters) {
            val obj = JSONObject()
            obj.put("id", s.id.ifBlank { UUID.randomUUID().toString() })
            obj.put("name", s.name)
            obj.put("startDate", s.startDate)
            obj.put("endDate", s.endDate)
            obj.put("totalWeeks", s.totalWeeks)
            obj.put("isCurrent", s.isCurrent)
            obj.put("timeZone", s.timeZone)
            val secArr = JSONArray()
            s.sections.forEach { sec ->
                val secObj = JSONObject()
                secObj.put("section", sec.section)
                secObj.put("startTime", sec.startTime)
                secObj.put("endTime", sec.endTime)
                secArr.put(secObj)
            }
            obj.put("sections", secArr)
            arr.put(obj)
        }
        return arr.toString()
    }

    // MARK: - Timetable Profiles Persistence

    private const val KEY_TIMETABLE_PROFILES = "timetable_profiles_json"
    private const val KEY_ACTIVE_PROFILE_ID = "active_profile_id"

    fun defaultTimetableProfiles(): List<TimetableProfile> = listOf(
        TimetableProfile.standardDefault(),
        TimetableProfile.earlyDefault()
    )

    fun serializeTimetableProfiles(profiles: List<TimetableProfile>): String {
        val arr = JSONArray()
        profiles.forEach { profile ->
            val obj = JSONObject()
            obj.put("id", profile.id)
            obj.put("name", profile.name)
            obj.put("fixedDuration", profile.fixedDuration)
            obj.put("sectionDurationMinutes", profile.sectionDurationMinutes)
            val secArr = JSONArray()
            profile.sections.sortedBy { it.section }.forEach { sec ->
                secArr.put(JSONObject().apply {
                    put("section", sec.section)
                    put("startTime", sec.startTime)
                    put("endTime", sec.endTime)
                })
            }
            obj.put("sections", secArr)
            arr.put(obj)
        }
        return arr.toString()
    }

    fun deserializeTimetableProfiles(jsonStr: String): List<TimetableProfile> {
        return try {
            val arr = JSONArray(jsonStr)
            (0 until arr.length()).mapNotNull { i ->
                val obj = arr.optJSONObject(i) ?: return@mapNotNull null
                val secArr = obj.optJSONArray("sections") ?: JSONArray()
                val sections = (0 until secArr.length()).mapNotNull { j ->
                    val s = secArr.optJSONObject(j) ?: return@mapNotNull null
                    SectionTime(
                        section = s.optInt("section", j + 1).coerceAtLeast(1),
                        startTime = s.optStringOr("startTime", "08:00"),
                        endTime = s.optStringOr("endTime", "08:45")
                    )
                }.sortedBy { it.section }
                if (sections.isEmpty()) return@mapNotNull null
                TimetableProfile(
                    id = ensureValidUuid(obj.optNullableString("id")),
                    name = obj.optStringOr("name", "默认").trim().ifEmpty { "默认" },
                    sections = sections,
                    fixedDuration = obj.optBoolean("fixedDuration", true),
                    sectionDurationMinutes = obj.optInt("sectionDurationMinutes", 45).coerceIn(1, 180)
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun loadTimetableProfiles(context: Context): List<TimetableProfile> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val json = prefs.getString(KEY_TIMETABLE_PROFILES, null)
        val parsed = if (json.isNullOrBlank()) emptyList() else deserializeTimetableProfiles(json)
        if (parsed.isNotEmpty()) return parsed
        val defaults = defaultTimetableProfiles()
        saveTimetableProfiles(context, defaults)
        return defaults
    }

    @Synchronized
    fun saveTimetableProfiles(context: Context, profiles: List<TimetableProfile>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_TIMETABLE_PROFILES, serializeTimetableProfiles(profiles)).apply()
    }

    fun loadActiveProfileId(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getString(KEY_ACTIVE_PROFILE_ID, null)
    }

    fun saveActiveProfileId(context: Context, profileId: String?) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (profileId.isNullOrBlank()) prefs.edit().remove(KEY_ACTIVE_PROFILE_ID).apply()
        else prefs.edit().putString(KEY_ACTIVE_PROFILE_ID, profileId).apply()
    }

    fun loadSemesters(context: Context): List<Semester> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val jsonStr = prefs.getString(KEY_SEMESTERS, null)
        if (jsonStr.isNullOrBlank()) {
            val defaults = defaultSemesters()
            saveSemesters(context, defaults)
            return defaults
        }
        return deserializeSemesters(jsonStr)
    }

    @Synchronized
    fun saveSemesters(context: Context, semesters: List<Semester>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_SEMESTERS, serializeSemesters(semesters)).apply()
    }

    // MARK: - Top Course Overlap Selections

    fun loadTopCourseSelections(context: Context): Map<String, String> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val jsonStr = prefs.getString(KEY_TOP_COURSES, null) ?: return emptyMap()
        return try {
            val obj = JSONObject(jsonStr)
            val map = mutableMapOf<String, String>()
            val keys = obj.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                map[key] = obj.getString(key)
            }
            map
        } catch (_: Exception) {
            emptyMap()
        }
    }

    fun saveTopCourseSelections(context: Context, selections: Map<String, String>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val obj = JSONObject()
        selections.forEach { (k, v) -> obj.put(k, v) }
        prefs.edit().putString(KEY_TOP_COURSES, obj.toString()).apply()
    }

    // MARK: - Focus Records Persistence & Serialization

    /** Swift JSONEncoder dates are seconds since 2001-01-01; Android uses strings or epoch millis. */
    internal fun parseSyncTimestamp(raw: Any?): Long? {
        if (raw == null || raw == JSONObject.NULL) return null
        return when (raw) {
            is Number -> {
                val value = raw.toDouble()
                if (value.isNaN() || value.isInfinite()) null
                else if (kotlin.math.abs(value) < 100_000_000_000.0) {
                    ((value + 978_307_200.0) * 1000.0).toLong()
                } else value.toLong()
            }
            is String -> {
                val text = raw.trim()
                if (text.isEmpty()) return null
                text.toDoubleOrNull()?.let { return parseSyncTimestamp(it) }
                runCatching { java.time.Instant.parse(text).toEpochMilli() }.getOrNull()
                    ?: runCatching { java.time.OffsetDateTime.parse(text).toInstant().toEpochMilli() }.getOrNull()
                    ?: listOf("yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd").firstNotNullOfOrNull { pattern ->
                        runCatching {
                            java.text.SimpleDateFormat(pattern, java.util.Locale.US).apply { isLenient = false }.parse(text)?.time
                        }.getOrNull()
                    }
            }
            else -> null
        }
    }

    internal fun formatFocusTimestamp(millis: Long): String =
        java.text.SimpleDateFormat("yyyy-MM-dd HH:mm", java.util.Locale.US).format(java.util.Date(millis))

    fun deserializeFocusRecords(jsonStr: String, strict: Boolean = false): List<FocusRecord> {
        val arr = try { JSONArray(jsonStr) } catch (e: Exception) { if (strict) throw e; return defaultFocusRecords() }
        val list = mutableListOf<FocusRecord>()
        for (i in 0 until arr.length()) {
            try {
                val obj = arr.getJSONObject(i)
                val rawCompleted = obj.opt("completedAt")
                val completedAt = when (rawCompleted) {
                    is Number -> parseSyncTimestamp(rawCompleted)?.let(::formatFocusTimestamp) ?: ""
                    is String -> rawCompleted
                    else -> ""
                }
                list.add(
                    FocusRecord(
                        id = obj.optNullableString("id").orEmpty().ifBlank { UUID.randomUUID().toString() },
                        taskTitle = obj.optStringOr("taskTitle", "自由专注"),
                        courseName = obj.optNonEmptyString("courseName"),
                        durationMinutes = obj.optInt("durationMinutes", 25),
                        completedAt = completedAt,
                        taskId = obj.optNullableString("taskId")?.takeIf { it.isNotBlank() },
                        focusMode = FocusRecord.normalizeFocusMode(obj.optStringOr("focusMode", "番茄钟")),
                        tag = obj.optStringOr("tag", "日常自习").ifBlank { "日常自习" }
                    )
                )
            } catch (e: Exception) {
                if (strict) throw e
            }
        }
        return list
    }


    fun serializeFocusRecords(records: List<FocusRecord>): String {
        val arr = JSONArray()
        for (r in records) {
            val obj = JSONObject()
            obj.put("id", r.id)
            obj.put("taskTitle", r.taskTitle)
            obj.put("courseName", r.courseName ?: "")
            if (r.taskId != null) obj.put("taskId", r.taskId)
            obj.put("focusMode", FocusRecord.normalizeFocusMode(r.focusMode))
            obj.put("durationMinutes", r.durationMinutes)
            obj.put("completedAt", r.completedAt)
            obj.put("tag", r.tag.ifBlank { "日常自习" })
            arr.put(obj)
        }
        return arr.toString()
    }

    fun loadFocusRecords(context: Context): List<FocusRecord> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val jsonStr = prefs.getString(KEY_FOCUS_RECORDS, null)
        if (jsonStr.isNullOrBlank()) {
            val defaults = defaultFocusRecords()
            saveFocusRecords(context, defaults)
            return defaults
        }
        return deserializeFocusRecords(jsonStr)
    }

    @Synchronized
    fun saveFocusRecords(context: Context, records: List<FocusRecord>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_FOCUS_RECORDS, serializeFocusRecords(records)).apply()
    }

    // MARK: - Study Tasks Persistence & Serialization

    fun deserializeStudyTasks(jsonStr: String, strict: Boolean = false): List<StudyTask> {
        val arr = try { JSONArray(jsonStr) } catch (e: Exception) { if (strict) throw e; return emptyList() }
        val tasks = mutableListOf<StudyTask>()
        for (i in 0 until arr.length()) {
            try {
                val o = arr.getJSONObject(i)
                val daysArr = o.optJSONArray("customDaysOfWeek")
                val customDays = mutableListOf<Int>()
                if (daysArr != null) {
                    for (j in 0 until daysArr.length()) customDays.add(daysArr.getInt(j))
                }
                val weeksArr = o.optJSONArray("customWeeks")
                val customWeeks = mutableListOf<Int>()
                if (weeksArr != null) {
                    for (j in 0 until weeksArr.length()) customWeeks.add(weeksArr.getInt(j))
                }
                val rawCompleted = if (o.has("completedMinutes") && !o.isNull("completedMinutes")) o.getInt("completedMinutes") else null
                val rawTotalFocus = if (o.has("totalFocusMinutes") && !o.isNull("totalFocusMinutes")) o.getInt("totalFocusMinutes") else null
                val parsedTask = StudyTask(
                    id = o.optNullableString("id").orEmpty().ifBlank { UUID.randomUUID().toString() },
                    semesterId = o.optNonEmptyString("semesterId"),
                    title = o.optStringOr("title", "自习任务"),
                    courseName = o.optNonEmptyString("courseName"),
                    courseId = o.optNonEmptyString("courseId"),
                    targetMinutes = if (o.has("targetMinutes") && !o.isNull("targetMinutes")) {
                        o.getInt("targetMinutes")
                    } else null,
                    completedMinutes = maxOf(rawCompleted ?: 0, rawTotalFocus ?: 0),
                    isCompleted = o.optBoolean("isCompleted", false),
                    startDate = o.optNonEmptyString("startDate"),
                    dueDate = o.optNonEmptyString("dueDate"),
                    frequency = o.optStringOr("frequency", "none"),
                    customDaysOfWeek = customDays,
                    customWeeks = customWeeks,
                    endRepeatType = o.optStringOr("endRepeatType", "never"),
                    endRepeatUntil = o.optNonEmptyString("endRepeatUntil"),
                    endRepeatCount = if (o.has("endRepeatCount") && !o.isNull("endRepeatCount")) o.optInt("endRepeatCount") else null,
                    priority = TaskRecurrence.normalizePriority(o.optStringOr("priority", "medium")),
                    notes = o.optNonEmptyString("notes"),
                    estimatedPomodoros = if (o.has("estimatedPomodoros") && !o.isNull("estimatedPomodoros")) {
                        o.getInt("estimatedPomodoros").takeIf { it > 0 }
                    } else null,
                    completedPomodoros = if (o.has("completedPomodoros") && !o.isNull("completedPomodoros")) o.getInt("completedPomodoros") else 0,
                    completedAt = parseSyncTimestamp(o.opt("completedAt")),
                    createdAt = parseSyncTimestamp(o.opt("createdAt")),
                    updatedAt = parseSyncTimestamp(o.opt("updatedAt"))
                )
                tasks.add(TaskRecurrence.normalizeTask(parsedTask))
            } catch (e: Exception) {
                if (strict) throw e
            }
        }
        return tasks
    }


    fun serializeStudyTasks(tasks: List<StudyTask>): String {
        val arr = JSONArray()
        for (t in tasks) {
            val o = JSONObject()
            o.put("id", t.id)
            if (t.semesterId != null) o.put("semesterId", t.semesterId)
            o.put("title", t.title)
            o.put("courseName", t.courseName ?: "")
            if (t.courseId != null) o.put("courseId", t.courseId)
            if (t.targetMinutes != null) o.put("targetMinutes", t.targetMinutes)
            if (t.estimatedPomodoros != null && t.estimatedPomodoros > 0) o.put("estimatedPomodoros", t.estimatedPomodoros)
            o.put("completedPomodoros", t.completedPomodoros)
            o.put("completedMinutes", t.completedMinutes)
            o.put("totalFocusMinutes", t.completedMinutes)
            o.put("isCompleted", t.isCompleted)
            t.completedAt?.let { o.put("completedAt", java.time.Instant.ofEpochMilli(it).truncatedTo(java.time.temporal.ChronoUnit.SECONDS).toString()) }
            if (t.startDate != null) o.put("startDate", t.startDate)
            if (t.dueDate != null) o.put("dueDate", t.dueDate)
            o.put("frequency", t.frequency)
            val daysArr = JSONArray()
            t.customDaysOfWeek.forEach { daysArr.put(it) }
            o.put("customDaysOfWeek", daysArr)
            val weeksArr = JSONArray()
            t.customWeeks.forEach { weeksArr.put(it) }
            o.put("customWeeks", weeksArr)
            o.put("endRepeatType", t.endRepeatType)
            if (t.endRepeatUntil != null) o.put("endRepeatUntil", t.endRepeatUntil)
            if (t.endRepeatCount != null) o.put("endRepeatCount", t.endRepeatCount)
            o.put("priority", TaskRecurrence.normalizePriority(t.priority))
            if (t.notes != null) o.put("notes", t.notes)
            t.createdAt?.let { o.put("createdAt", java.time.Instant.ofEpochMilli(it).truncatedTo(java.time.temporal.ChronoUnit.SECONDS).toString()) }
            t.updatedAt?.let { o.put("updatedAt", java.time.Instant.ofEpochMilli(it).truncatedTo(java.time.temporal.ChronoUnit.SECONDS).toString()) }
            arr.put(o)
        }
        return arr.toString()
    }

    fun defaultStudyTasks(): List<StudyTask> = emptyList()

    fun loadStudyTasks(context: Context): List<StudyTask> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_STUDY_TASKS)) {
            val defaults = defaultStudyTasks()
            val tombstones = loadTombstones(context).map { it.entityId.lowercase() }.toSet()
            val filtered = defaults.filterNot { it.id.lowercase() in tombstones }
            saveStudyTasks(context, filtered)
            return filtered
        }
        val jsonStr = prefs.getString(KEY_STUDY_TASKS, "[]") ?: "[]"
        val tasks = deserializeStudyTasks(jsonStr)
        val tombstones = loadTombstones(context).map { it.entityId.lowercase() }.toSet()
        return if (tombstones.isEmpty()) tasks else tasks.filterNot { it.id.lowercase() in tombstones }
    }

    @Synchronized
    fun saveStudyTasks(context: Context, tasks: List<StudyTask>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_STUDY_TASKS, serializeStudyTasks(tasks)).apply()
    }

    // MARK: - Daily Focus Minutes Persistence & Serialization

    fun deserializeDailyMinutes(jsonStr: String): Map<String, Int> {
        return try {
            val map = mutableMapOf<String, Int>()
            val obj = JSONObject(jsonStr)
            val keys = obj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                map[k] = obj.getInt(k)
            }
            map
        } catch (_: Exception) {
            defaultDailyMinutes()
        }
    }

    fun serializeDailyMinutes(map: Map<String, Int>): String {
        val obj = JSONObject()
        for ((k, v) in map) {
            obj.put(k, v)
        }
        return obj.toString()
    }

    /** Derives daily focus minutes from focus records (Swift uses records as the single source of truth). */
    fun deriveDailyMinutes(records: List<FocusRecord>): Map<String, Int> {
        val map = mutableMapOf<String, Int>()
        for (record in records) {
            val day = record.completedAt.trim().take(10)
            if (!Regex("\\d{4}-\\d{2}-\\d{2}").matches(day)) continue
            val minutes = record.durationMinutes.coerceAtLeast(0)
            if (minutes > 0) map[day] = (map[day] ?: 0) + minutes
        }
        return map
    }

    fun loadDailyMinutes(context: Context): Map<String, Int> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val jsonStr = prefs.getString(KEY_DAILY_MINUTES, null)
        if (jsonStr.isNullOrBlank()) {
            val defaults = defaultDailyMinutes()
            saveDailyMinutes(context, defaults)
            return defaults
        }
        return deserializeDailyMinutes(jsonStr)
    }

    @Synchronized
    fun saveDailyMinutes(context: Context, map: Map<String, Int>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_DAILY_MINUTES, serializeDailyMinutes(map)).apply()
    }

    // MARK: - Schedule Exceptions Persistence & Serialization

    fun deserializeExceptions(jsonStr: String, strict: Boolean = false): List<ScheduleException> {
        val arr = try { JSONArray(jsonStr) } catch (e: Exception) { if (strict) throw e; return emptyList() }
        val list = mutableListOf<ScheduleException>()
        for (i in 0 until arr.length()) {
            try {
                val obj = arr.getJSONObject(i)
                val typeRaw = obj.optNonEmptyString("type") ?: obj.optNonEmptyString("exceptionType").orEmpty()
                val type = try {
                    ExceptionType.valueOf(typeRaw.uppercase())
                } catch (_: Exception) {
                    ExceptionType.CANCEL
                }
                list.add(
                    ScheduleException(
                        id = obj.optNullableString("id").orEmpty().ifEmpty { UUID.randomUUID().toString() },
                        scheduleId = obj.optNullableString("scheduleId").orEmpty(),
                        originalDate = obj.optNullableString("originalDate").orEmpty(),
                        type = type,
                        unrecognizedType = if (ExceptionType.entries.none { it.name.equals(typeRaw, true) }) typeRaw else null,
                        targetDate = obj.optNonEmptyString("targetDate"),
                        targetDayOfWeek = if (obj.has("targetDayOfWeek") && !obj.isNull("targetDayOfWeek")) obj.optInt("targetDayOfWeek") else null,
                        targetStartSection = if (obj.has("targetStartSection") && !obj.isNull("targetStartSection")) obj.optInt("targetStartSection") else null,
                        targetEndSection = if (obj.has("targetEndSection") && !obj.isNull("targetEndSection")) obj.optInt("targetEndSection") else null,
                        targetClassroom = obj.optNonEmptyString("targetClassroom"),
                        reason = obj.optNonEmptyString("reason")
                    )
                )
            } catch (e: Exception) {
                if (strict) throw e
            }
        }
        return list
    }


    fun serializeExceptions(exceptions: List<ScheduleException>): String {
        val arr = JSONArray()
        for (e in exceptions) {
            val obj = JSONObject()
            obj.put("id", e.id)
            obj.put("scheduleId", e.scheduleId)
            obj.put("originalDate", e.originalDate)
            obj.put("type", e.unrecognizedType ?: e.type.name)
            obj.put("exceptionType", e.unrecognizedType ?: e.type.name.lowercase())
            if (e.targetDate != null) obj.put("targetDate", e.targetDate)
            if (e.targetDayOfWeek != null) obj.put("targetDayOfWeek", e.targetDayOfWeek)
            if (e.targetStartSection != null) obj.put("targetStartSection", e.targetStartSection)
            if (e.targetEndSection != null) obj.put("targetEndSection", e.targetEndSection)
            if (e.targetClassroom != null) obj.put("targetClassroom", e.targetClassroom)
            if (e.reason != null) obj.put("reason", e.reason)
            arr.put(obj)
        }
        return arr.toString()
    }

    fun loadExceptions(context: Context): List<ScheduleException> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val jsonStr = prefs.getString(KEY_EXCEPTIONS, null)
        if (jsonStr.isNullOrBlank()) return emptyList()
        return deserializeExceptions(jsonStr)
    }

    @Synchronized
    fun saveExceptions(context: Context, exceptions: List<ScheduleException>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_EXCEPTIONS, serializeExceptions(exceptions)).apply()
    }

    /** Single atomic preferences-file commit: exclusions and exception deletion cannot be separated. */
    @Synchronized
    fun applyCalendarCancellationCleanup(context: Context, plan: CalendarCancellationCleanup.Plan) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val rawEvents = prefs.getString(KEY_SCHEDULES, "[]") ?: "[]"
        val rawExceptions = prefs.getString(KEY_EXCEPTIONS, "[]") ?: "[]"
        val events = deserializeSchedules(rawEvents)
        val exceptions = deserializeExceptions(rawExceptions)
        require(events.size == JSONArray(rawEvents).length() && exceptions.size == JSONArray(rawExceptions).length()) { "本地日程数据无法完整读取，已停止清理。" }
        val scheduleIds = loadCourses(context).flatMap { it.schedules }.map { it.id }.toSet()
        require(events == plan.sourceEvents && exceptions == plan.sourceExceptions && scheduleIds == plan.courseScheduleIds) { "数据已变化，请重新预览后再清理。" }
        val rawTombstones = prefs.getString(KEY_TOMBSTONES, "[]") ?: "[]"
        val tombstones = deserializeTombstones(rawTombstones)
        require(tombstones.size == JSONArray(rawTombstones).length()) { "删除记录无法完整读取，已停止清理。" }
        val directory = java.io.File(context.filesDir, "maintenance-backups").apply { mkdirs() }
        val backup = android.util.AtomicFile(java.io.File(directory, "calendar-cancellations-${UUID.randomUUID()}.json"))
        val recovery = JSONObject().put("calendarEvents", JSONArray(rawEvents)).put("exceptions", JSONArray(rawExceptions)).put("tombstones", JSONArray(rawTombstones))
        val stream = backup.startWrite()
        try { stream.write(recovery.toString().toByteArray(Charsets.UTF_8)); backup.finishWrite(stream) }
        catch (error: Exception) { backup.failWrite(stream); throw error }
        val removed = plan.removed.map { it.id }.toSet()
        val updatedTombstones = tombstones.filterNot { tombstone -> removed.any { it.equals(tombstone.entityId, true) } } + removed.map { SyncTombstone(entityId = it, entityType = "exception", deletedAt = System.currentTimeMillis()) }
        val committed = prefs.edit().putString(KEY_SCHEDULES, serializeSchedules(plan.events))
            .putString(KEY_EXCEPTIONS, serializeExceptions(plan.exceptions))
            .putString(KEY_TOMBSTONES, serializeTombstones(updatedTombstones)).commit()
        if (!committed) {
            val restored = prefs.edit().putString(KEY_SCHEDULES, rawEvents).putString(KEY_EXCEPTIONS, rawExceptions)
                .putString(KEY_TOMBSTONES, rawTombstones).commit()
            error(if (restored) "清理未能写入磁盘，已恢复原数据。" else "本地写入失败；已保留备份，请重启后核对数据。")
        }
    }

    // MARK: - Tombstones Persistence & Serialization

    fun deserializeTombstones(jsonStr: String): List<SyncTombstone> {
        val arr = try { JSONArray(jsonStr) } catch (_: Exception) { return emptyList() }
        val list = mutableListOf<SyncTombstone>()
        for (i in 0 until arr.length()) {
            try {
                val obj = arr.getJSONObject(i)
                list.add(
                    SyncTombstone(
                        entityId = obj.optNullableString("entityId").orEmpty(),
                        entityType = obj.optNullableString("entityType").orEmpty(),
                        deletedAt = obj.optLong("deletedAt", System.currentTimeMillis())
                    )
                )
            } catch (_: Exception) { /* skip malformed tombstone */ }
        }
        return list
    }


    const val TOMBSTONE_RETENTION_DAYS = 90
    const val MAX_TOMBSTONES_COUNT = 1000

    fun garbageCollectTombstones(tombstones: List<SyncTombstone>, referenceTime: Long = System.currentTimeMillis()): List<SyncTombstone> {
        val cutoff = referenceTime - (TOMBSTONE_RETENTION_DAYS * 86400000L)
        val active = tombstones.filter { it.deletedAt >= cutoff }
        return if (active.size > MAX_TOMBSTONES_COUNT) {
            active.sortedByDescending { it.deletedAt }.take(MAX_TOMBSTONES_COUNT)
        } else {
            active
        }
    }

    fun serializeTombstones(tombstones: List<SyncTombstone>): String {
        val arr = JSONArray()
        for (t in tombstones) {
            val obj = JSONObject()
            obj.put("entityId", t.entityId)
            obj.put("entityType", t.entityType)
            obj.put("deletedAt", t.deletedAt)
            arr.put(obj)
        }
        return arr.toString()
    }

    fun loadTombstones(context: Context): List<SyncTombstone> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val jsonStr = prefs.getString(KEY_TOMBSTONES, null)
        if (jsonStr.isNullOrBlank()) return emptyList()
        val list = deserializeTombstones(jsonStr)
        val gced = garbageCollectTombstones(list)
        if (gced.size != list.size) {
            prefs.edit().putString(KEY_TOMBSTONES, serializeTombstones(gced)).apply()
        }
        return gced
    }

    @Synchronized
    fun saveTombstones(context: Context, tombstones: List<SyncTombstone>) {
        val gced = garbageCollectTombstones(tombstones)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_TOMBSTONES, serializeTombstones(gced)).apply()
    }

    /** Atomically commits all synced entities in a single SharedPreferences commit under lock. */
    @Synchronized
    fun commitSyncState(
        context: Context,
        courses: List<Course>,
        schedules: List<CalendarEvent>,
        exceptions: List<ScheduleException>,
        semesters: List<Semester>?,
        sectionTimes: List<SectionTime>?,
        focusRecords: List<FocusRecord>,
        studyTasks: List<StudyTask>,
        tombstones: List<SyncTombstone>,
        timetableProfiles: List<TimetableProfile>?,
        preserveLocalScheduleExclusions: Boolean,
        expectedSignature: (() -> Boolean)? = null
    ): Boolean {
        if (expectedSignature != null && !expectedSignature()) return false
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val resolvedSchedules = if (preserveLocalScheduleExclusions) {
            val local = deserializeSchedules(prefs.getString(KEY_SCHEDULES, "[]") ?: "[]").associateBy { it.id.lowercase() }
            schedules.map { incoming ->
                incoming.copy(excludedDates = (incoming.excludedDates + (local[incoming.id.lowercase()]?.excludedDates ?: emptyList())).distinct().sorted())
            }
        } else {
            schedules
        }
        val editor = prefs.edit()
            .putString(KEY_COURSES, serializeCourses(courses))
            .putString(KEY_SCHEDULES, serializeSchedules(resolvedSchedules))
            .putString(KEY_EXCEPTIONS, serializeExceptions(exceptions))
            .putString(KEY_FOCUS_RECORDS, serializeFocusRecords(focusRecords))
            .putString(KEY_DAILY_MINUTES, serializeDailyMinutes(deriveDailyMinutes(focusRecords)))
            .putString(KEY_STUDY_TASKS, serializeStudyTasks(studyTasks))
            .putString(KEY_TOMBSTONES, serializeTombstones(garbageCollectTombstones(tombstones)))
        if (semesters != null) {
            editor.putString(KEY_SEMESTERS, serializeSemesters(semesters))
        }
        if (sectionTimes != null) {
            editor.putString(KEY_SECTIONS, serializeSectionTimes(sectionTimes))
        }
        if (timetableProfiles != null) {
            editor.putString(KEY_TIMETABLE_PROFILES, serializeTimetableProfiles(timetableProfiles))
        }
        return editor.commit()
    }

    fun addTombstone(context: Context, entityId: String, entityType: String) {
        addTombstones(context, listOf(entityId to entityType))
    }

    /** Batch tombstone insert with a single serialize+apply (avoids O(n²) churn on cascades). */
    @Synchronized
    fun addTombstones(context: Context, entries: List<Pair<String, String>>) {
        if (entries.isEmpty()) return
        val current = loadTombstones(context).toMutableList()
        val now = System.currentTimeMillis()
        for ((entityId, entityType) in entries) {
            if (entityId.isBlank()) continue
            current.removeAll { it.entityId.equals(entityId, ignoreCase = true) }
            current.add(SyncTombstone(entityId = entityId, entityType = entityType, deletedAt = now))
        }
        saveTombstones(context, current)
    }

    /** Clears tombstones for entities restored by an explicit import/merge. */
    @Synchronized
    fun clearTombstonesForIds(context: Context, entityIds: Collection<String>) {
        if (entityIds.isEmpty()) return
        val ids = entityIds.filter { it.isNotBlank() }.map { it.lowercase() }.toSet()
        val current = loadTombstones(context)
        val remaining = current.filterNot { it.entityId.lowercase() in ids }
        if (remaining.size != current.size) saveTombstones(context, remaining)
    }

    // MARK: - Default Data Providers

    fun defaultCourses(): List<Course> = emptyList()

    fun defaultSchedules(): List<CalendarEvent> = emptyList()

    fun defaultSectionTimes(): List<SectionTime> {
        return listOf(
            SectionTime(1, "08:00", "08:45"),
            SectionTime(2, "08:50", "09:35"),
            SectionTime(3, "10:00", "10:45"),
            SectionTime(4, "10:50", "11:35"),
            SectionTime(5, "13:30", "14:15"),
            SectionTime(6, "14:20", "15:05"),
            SectionTime(7, "15:25", "16:10"),
            SectionTime(8, "16:15", "17:00"),
            SectionTime(9, "18:30", "19:15"),
            SectionTime(10, "19:20", "20:05"),
            SectionTime(11, "20:15", "21:00"),
            SectionTime(12, "21:05", "21:50")
        )
    }

    fun defaultSemesters(): List<Semester> {
        val mainId = "sem_main"
        return listOf(
            Semester(id = mainId, name = "2026-2027 秋季学期", startDate = "2026-09-01", endDate = "2027-01-20", totalWeeks = 16, isCurrent = true)
        )
    }

    fun defaultFocusRecords(): List<FocusRecord> = emptyList()

    fun defaultDailyMinutes(): Map<String, Int> = emptyMap()
}
