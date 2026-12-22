package org.classflow.data.local

import org.classflow.data.model.*
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/**
 * Unified Timeline Projection Engine for Android:
 * Mirrors macOS TimelineEngine parity. Dynamically projects raw domain courses and
 * calendar events into TimelineItem occurrences for any selected week.
 *
 * Rules:
 * 1. Courses is the single source of truth.
 * 2. An occurrence is generated for each schedule slot matching the week's criteria.
 * 3. Supports WeekPatternType (ALL, SINGLE, DOUBLE, CUSTOM) and customWeeks matrix.
 * 4. Respects showNonCurrentWeekCourses setting (whether to show ghost cards or hide them).
 */
object TimelineProjection {

    /** Device local zone: week / reminder / widget / calendar-sync civil dates follow the tablet clock (macOS TimelineEngine + Calendar.current). */
    fun deviceTimeZoneId(): String = ZoneId.systemDefault().id

    fun calculateDateString(semesterStartDate: String?, selectedWeek: Int, dayOfWeek: Int): String {
        return try {
            val base = parseCivilDate(semesterStartDate) ?: LocalDate.now()
            val firstMonday = base.minusDays((base.dayOfWeek.value - 1).toLong())
            firstMonday.plusDays((selectedWeek - 1).toLong() * 7L + (dayOfWeek.coerceIn(1, 7) - 1).toLong()).toString()
        } catch (_: Exception) {
            LocalDate.now().toString()
        }
    }

    /**
     * DST-safe civil-day week index (mirrors Swift WeekCalculator). The target instant is
     * resolved in the semester time zone when provided.
     */
    fun calculateCurrentWeek(
        semesterStartDate: String?,
        totalWeeks: Int = 20,
        targetDate: java.util.Date = java.util.Date(),
        timeZoneId: String? = null
    ): Int {
        val start = parseCivilDate(semesterStartDate) ?: return 1
        return try {
            val zone = runCatching { ZoneId.of(timeZoneId) }.getOrElse { ZoneId.systemDefault() }
            val targetLocal = Instant.ofEpochMilli(targetDate.time).atZone(zone).toLocalDate()
            val firstMonday = start.minusDays((start.dayOfWeek.value - 1).toLong())
            val targetMonday = targetLocal.minusDays((targetLocal.dayOfWeek.value - 1).toLong())
            val diffDays = ChronoUnit.DAYS.between(firstMonday, targetMonday)
            val weekIndex = Math.floorDiv(diffDays, 7L).toInt() + 1
            maxOf(1, minOf(weekIndex, totalWeeks.coerceAtLeast(1)))
        } catch (_: Exception) {
            1
        }
    }

    private fun parseCivilDate(raw: String?): LocalDate? {
        if (raw.isNullOrBlank()) return null
        val normalized = raw.trim().replace('/', '-')
        val prefix = if (normalized.length >= 10 && normalized[4] == '-' && normalized[7] == '-') normalized.substring(0, 10) else normalized
        return runCatching { LocalDate.parse(prefix) }.getOrNull()
    }

    internal fun exceptionPriority(exception: ScheduleException): Int = when (exception.type) {
        ExceptionType.CANCEL -> if (exception.reason == "单次删除") 5 else 4
        ExceptionType.RESCHEDULE -> 3
        ExceptionType.ROOM_CHANGE -> 2
        ExceptionType.MAKEUP -> 1
    }

    /** Resolves all recognized exceptions for one schedule/date deterministically. */
    internal fun resolveException(list: List<ScheduleException>?): ScheduleException? {
        if (list.isNullOrEmpty()) return null
        return list
            .filter { it.unrecognizedType == null }
            .maxWithOrNull(compareBy<ScheduleException> { exceptionPriority(it) }.thenBy { it.id })
    }

    internal fun resolveExceptionIndex(exceptions: List<ScheduleException>): Map<Pair<String, String>, ScheduleException> =
        exceptions.filter { it.unrecognizedType == null }
            .groupBy { it.scheduleId.lowercase() to it.originalDate }
            .mapNotNull { (key, list) -> resolveException(list)?.let { key to it } }
            .toMap()

    fun projectOccurrences(
        courses: List<Course>,
        schedules: List<CalendarEvent>,
        selectedWeek: Int,
        currentWeek: Int,
        sectionTimes: List<SectionTime>,
        totalWeeks: Int = 20,
        showNonCurrentWeekCourses: Boolean = true,
        semesterStartDate: String? = null,
        exceptions: List<ScheduleException> = emptyList()
    ): List<TimelineItem> {
        val safeCourses = CourseDataManager.consolidateCourses(courses)
        val safeSchedules = CourseDataManager.consolidateCalendarEvents(schedules)
        val results = mutableListOf<TimelineItem>()
        val resolvedExceptions = resolveExceptionIndex(exceptions)

        // 1. Project Course Schedules
        for (course in safeCourses) {
            for (sched in course.schedules) {
                if (sched.weekPattern == WeekPatternType.CUSTOM && sched.customWeeks.isEmpty()) continue
                val isWeekActive = WeekPatternRules.isActive(
                    type = sched.weekPattern,
                    startWeek = sched.startWeek,
                    endWeek = sched.endWeek,
                    customWeeks = sched.customWeeks,
                    weekNumber = selectedWeek,
                    totalWeeks = totalWeeks.coerceAtLeast(1)
                )

                // If non-current week courses are disabled and this course is inactive this week, skip.
                if (!isWeekActive) {
                    if (!showNonCurrentWeekCourses) {
                        continue
                    }
                    // A custom-week schedule (e.g. truncated by thisAndFuture deletion) must not
                    // linger as a ghost card past its last active week.
                    if (sched.weekPattern == WeekPatternType.CUSTOM) {
                        val maxCustom = sched.customWeeks.maxOrNull() ?: sched.endWeek
                        if (selectedWeek > maxCustom) continue
                    }
                }

                val secStart = sched.startSection
                val secEnd = maxOf(sched.startSection, sched.endSection)
                val startT = sched.customStartTime
                    ?: sectionTimes.find { it.section == secStart }?.startTime
                    ?: String.format("%02d:00", 7 + secStart)
                val endT = sched.customEndTime
                    ?: sectionTimes.find { it.section == secEnd }?.endTime
                    ?: String.format("%02d:45", 7 + secEnd)

                val dateStr = calculateDateString(semesterStartDate, selectedWeek, sched.dayOfWeek)
                var status = OccurrenceStatus.NORMAL
                var effectiveLocation = sched.classroom
                var effectiveNotes = course.notes

                // Apply matching schedule exceptions. Unknown/future types are ignored and multiple
                // rows resolve deterministically (single delete > cancel > reschedule > room change > makeup)
                // so sync order can never resurrect a cancelled class.
                var shouldSkipCourse = false
                val ex = resolvedExceptions[sched.id.lowercase() to dateStr]
                if (ex != null) {
                    when (ex.type) {
                        ExceptionType.CANCEL -> {
                            if (ex.reason == "单次删除") {
                                shouldSkipCourse = true
                            } else {
                                status = OccurrenceStatus.CANCELLED
                            }
                        }
                        ExceptionType.RESCHEDULE -> {
                            status = OccurrenceStatus.CANCELLED
                            if (!ex.reason.isNullOrBlank()) {
                                effectiveNotes = if (effectiveNotes.isNullOrBlank()) ex.reason else "$effectiveNotes (${ex.reason})"
                            }
                        }
                        ExceptionType.ROOM_CHANGE -> {
                            if (ex.targetClassroom != null) {
                                effectiveLocation = ex.targetClassroom
                            }
                        }
                        ExceptionType.MAKEUP -> Unit
                    }
                }
                if (shouldSkipCourse) continue

                results.add(
                    TimelineItem(
                        id = "occ_${course.id}_${sched.id}_$selectedWeek",
                        courseId = course.id,
                        scheduleId = sched.id,
                        title = course.name,
                        location = effectiveLocation,
                        date = dateStr,
                        dayOfWeek = sched.dayOfWeek,
                        startSection = secStart,
                        endSection = secEnd,
                        startTime = startT,
                        endTime = endT,
                        weekNumber = selectedWeek,
                        isCurrentWeek = isWeekActive, // Parity with macOS: true if course runs in this selectedWeek
                        status = status,
                        color = course.color,
                        teacher = sched.teacher ?: course.teacher,
                        notes = effectiveNotes,
                        credit = course.credit,
                        isRecurring = true
                    )
                )
            }
        }

        // Project arrivals on the target date, including moves across teaching weeks and makeup sessions.
        val arrivalExceptions = exceptions.filter {
            it.unrecognizedType == null &&
                (it.type == ExceptionType.RESCHEDULE || it.type == ExceptionType.MAKEUP) &&
                it.targetDate != null
        }
        if (arrivalExceptions.isNotEmpty()) {
            val weekDateToDay = HashMap<String, Int>(14)
            for (d in 1..7) {
                weekDateToDay[calculateDateString(semesterStartDate, selectedWeek, d)] = d
            }
            val courseByScheduleId = HashMap<String, Pair<Course, CourseSchedule>>()
            for (course in safeCourses) {
                for (schedule in course.schedules) {
                    courseByScheduleId[schedule.id.lowercase()] = course to schedule
                }
            }
            for (exception in arrivalExceptions) {
                val matched = courseByScheduleId[exception.scheduleId.lowercase()] ?: continue
                val course = matched.first
                val slot = matched.second
                val day = weekDateToDay[exception.targetDate] ?: continue
                val first = exception.targetStartSection ?: slot.startSection
                val last = exception.targetEndSection ?: slot.endSection
                results.add(TimelineItem(id = "course_arrival_${exception.id}", courseId = course.id, scheduleId = slot.id,
                    title = course.name, location = exception.targetClassroom ?: slot.classroom, date = exception.targetDate!!,
                    dayOfWeek = day, startSection = first, endSection = last,
                    startTime = sectionTimes.firstOrNull { it.section == first }?.startTime,
                    endTime = sectionTimes.firstOrNull { it.section == last }?.endTime,
                    weekNumber = selectedWeek, isCurrentWeek = true,
                    status = if (exception.type == ExceptionType.MAKEUP) OccurrenceStatus.MAKEUP else OccurrenceStatus.RESCHEDULED,
                    color = course.color, teacher = slot.teacher ?: course.teacher, notes = exception.reason ?: course.notes, credit = course.credit))
            }
        }

        // 2. Project Calendar Events / Agenda Schedules in one precomputed batch
        results.addAll(
            CalendarEventProjection.project(
                events = safeSchedules,
                semesterStart = semesterStartDate,
                week = selectedWeek,
                sections = sectionTimes,
                exceptions = exceptions
            )
        )

        // 3. Annotate conflicts across active COURSE occurrences on the same date.
        // Mirrors macOS: TimelineEngine runs ConflictDetector before CalendarEventProjector items are
        // appended, so exact-time calendar events (whose section range is only an approximation)
        // never receive conflict badges and never flag courses.
        val courseActiveItems = results.filter {
            it.calendarEventId == null && it.status != OccurrenceStatus.CANCELLED && it.isCurrentWeek
        }
        val conflictedIds = mutableSetOf<String>()
        for (dayItems in courseActiveItems.groupBy { it.date }.values) {
            if (dayItems.size < 2) continue
            for (i in dayItems.indices) {
                val a = dayItems[i]
                for (j in i + 1 until dayItems.size) {
                    val b = dayItems[j]
                    if (maxOf(a.startSection, b.startSection) <= minOf(a.endSection, b.endSection)) {
                        conflictedIds.add(a.id)
                        conflictedIds.add(b.id)
                    }
                }
            }
        }

        val deduplicatedResults = consolidateOccurrences(results)
        return if (conflictedIds.isEmpty()) {
            deduplicatedResults
        } else {
            deduplicatedResults.map { if (conflictedIds.contains(it.id)) it.copy(hasConflict = true) else it }
        }
    }

    // Only remove repeated projections of the same occurrence; titles are not identities.
    fun consolidateOccurrences(occurrences: List<TimelineItem>): List<TimelineItem> =
        occurrences.distinctBy { it.id }

    fun normalizeFrequency(freq: String?): String {
        val raw = (freq ?: "none").trim()
        if (raw.isEmpty()) return "none"
        val aliases = mapOf(
            "none" to "none", "不重复" to "none", "一次性" to "none",
            "daily" to "daily", "每天" to "daily", "日" to "daily",
            "workdays" to "workdays", "workday" to "workdays", "weekdays" to "workdays", "工作日" to "workdays",
            "weekends" to "weekends", "weekend" to "weekends", "周末" to "weekends",
            "weekly" to "weekly", "每周" to "weekly", "周" to "weekly",
            "biweekly" to "biweekly", "每两周" to "biweekly", "两周" to "biweekly",
            "monthly" to "monthly", "每月" to "monthly", "月" to "monthly",
            "customdays" to "customDays", "customDays" to "customDays",
            "自定义" to "customDays", "自定义星期" to "customDays", "自定义每周某几天" to "customDays",
            "customweeks" to "customWeeks", "customWeeks" to "customWeeks", "自定义周次" to "customWeeks", "按周次重复" to "customWeeks"
        )
        return aliases[raw] ?: aliases[raw.lowercase()] ?: raw
    }

    private val isoDateFormat = ThreadLocal.withInitial {
        java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.getDefault())
    }

    fun getDayOfWeekFromDateString(dateStr: String): Int {
        return try {
            val df = isoDateFormat.get()!!
            val date = df.parse(dateStr) ?: return 1
            val cal = java.util.Calendar.getInstance()
            cal.time = date
            val w = cal.get(java.util.Calendar.DAY_OF_WEEK)
            if (w == java.util.Calendar.SUNDAY) 7 else w - 1
        } catch (_: Exception) {
            1
        }
    }
}
