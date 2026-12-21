package org.classflow.data.local

import org.classflow.data.model.*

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

    fun calculateDateString(semesterStartDate: String?, selectedWeek: Int, dayOfWeek: Int): String {
        return try {
            val df = isoDateFormat.get()!!
            val baseDate = if (!semesterStartDate.isNullOrBlank()) {
                df.parse(semesterStartDate) ?: java.util.Date()
            } else {
                java.util.Date()
            }
            val cal = java.util.Calendar.getInstance()
            cal.time = baseDate
            val startDayOfWeek = cal.get(java.util.Calendar.DAY_OF_WEEK)
            val daysFromMon = if (startDayOfWeek == java.util.Calendar.SUNDAY) 6 else startDayOfWeek - java.util.Calendar.MONDAY
            cal.add(java.util.Calendar.DAY_OF_YEAR, -daysFromMon)
            cal.add(java.util.Calendar.DAY_OF_YEAR, (selectedWeek - 1) * 7 + (dayOfWeek - 1))
            df.format(cal.time)
        } catch (_: Exception) {
            val cal = java.util.Calendar.getInstance()
            isoDateFormat.get()!!.format(cal.time)
        }
    }

    fun calculateCurrentWeek(
        semesterStartDate: String?,
        totalWeeks: Int = 20,
        targetDate: java.util.Date = java.util.Date()
    ): Int {
        if (semesterStartDate.isNullOrBlank()) return 1
        return try {
            val df = isoDateFormat.get()!!
            val startDate = df.parse(semesterStartDate) ?: return 1
            val cal = java.util.Calendar.getInstance()
            cal.time = startDate
            val startDayOfWeek = cal.get(java.util.Calendar.DAY_OF_WEEK)
            val daysFromMon = if (startDayOfWeek == java.util.Calendar.SUNDAY) 6 else startDayOfWeek - java.util.Calendar.MONDAY
            cal.add(java.util.Calendar.DAY_OF_YEAR, -daysFromMon)
            val firstMonday = cal.timeInMillis

            val targetCal = java.util.Calendar.getInstance()
            targetCal.time = targetDate
            val targetDayOfWeek = targetCal.get(java.util.Calendar.DAY_OF_WEEK)
            val targetDaysFromMon = if (targetDayOfWeek == java.util.Calendar.SUNDAY) 6 else targetDayOfWeek - java.util.Calendar.MONDAY
            targetCal.add(java.util.Calendar.DAY_OF_YEAR, -targetDaysFromMon)
            val targetMonday = targetCal.timeInMillis

            val diffDays = (targetMonday - firstMonday) / (1000L * 60 * 60 * 24)
            val weekIndex = (diffDays / 7).toInt() + 1
            maxOf(1, minOf(weekIndex, totalWeeks))
        } catch (_: Exception) {
            1
        }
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
            .groupBy { it.scheduleId to it.originalDate }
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
                // Determine whether this schedule applies to selectedWeek
                val isWeekActive = when (sched.weekPattern) {
                    WeekPatternType.ALL -> {
                        if (sched.customWeeks.isNotEmpty()) sched.customWeeks.contains(selectedWeek) else true
                    }
                    WeekPatternType.ODD -> {
                        if (sched.customWeeks.isNotEmpty()) {
                            sched.customWeeks.contains(selectedWeek) && (selectedWeek % 2 == 1)
                        } else {
                            selectedWeek % 2 == 1
                        }
                    }
                    WeekPatternType.EVEN -> {
                        if (sched.customWeeks.isNotEmpty()) {
                            sched.customWeeks.contains(selectedWeek) && (selectedWeek % 2 == 0)
                        } else {
                            selectedWeek % 2 == 0
                        }
                    }
                    WeekPatternType.CUSTOM -> {
                        sched.customWeeks.contains(selectedWeek)
                    }
                }

                if (selectedWeek < sched.startWeek || selectedWeek > sched.endWeek) continue
                if (sched.weekPattern == WeekPatternType.CUSTOM && sched.customWeeks.isEmpty()) continue

                // If non-current week courses are disabled and this course is inactive this week, skip
                if (!isWeekActive) {
                    if (!showNonCurrentWeekCourses) {
                        continue
                    }
                    // A course schedule that has custom weeks (e.g. truncated via thisAndFuture deletion)
                    // must not linger as a ghost card in weeks past its last active custom week.
                    if (sched.customWeeks.isNotEmpty()) {
                        val maxCustom = sched.customWeeks.maxOrNull() ?: sched.endWeek
                        if (selectedWeek > maxCustom) {
                            continue
                        }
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
                val ex = resolvedExceptions[sched.id to dateStr]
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
            for (exception in arrivalExceptions) {
                val course = safeCourses.firstOrNull { c -> c.schedules.any { it.id == exception.scheduleId } } ?: continue
                val slot = course.schedules.first { it.id == exception.scheduleId }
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
        if (freq.isNullOrBlank()) return "none"
        val lower = freq.trim().lowercase()
        return when {
            lower.contains("none") || lower.contains("不重复") || lower.contains("一次性") -> "none"
            lower.contains("workday") || lower.contains("工作日") -> "workdays"
            lower.contains("weekend") || lower.contains("周末") -> "weekends"
            lower.contains("daily") || lower.contains("每天") || lower == "日" -> "daily"
            lower.contains("customdays") || lower.contains("自定义每周某几天") || lower.contains("自定义星期") -> "customDays"
            lower.contains("customweeks") || lower.contains("自定义周数") || lower.contains("按周次重复") || lower.contains("周次") -> "customWeeks"
            lower.contains("biweekly") || lower.contains("每两周") || lower.contains("两周") -> "biweekly"
            lower.contains("custom") || lower.contains("自定义") -> "customDays"
            lower.contains("weekly") || lower.contains("每周") || lower == "周" -> "weekly"
            lower.contains("monthly") || lower.contains("每月") || lower == "月" -> "monthly"
            else -> "none"
        }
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
