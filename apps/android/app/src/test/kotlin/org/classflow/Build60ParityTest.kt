package org.classflow

import org.classflow.data.local.CalendarEventProjection
import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.*
import org.classflow.widgets.WidgetCardStyle
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.time.ZoneId

class Build60ParityTest {

    private fun semester() = Semester(
        id = "sem_60",
        name = "2026 秋季",
        startDate = "2026-09-07",
        endDate = "2027-01-10",
        totalWeeks = 16,
        isCurrent = true,
        timeZone = "Asia/Shanghai",
        sections = listOf(SectionTime(1, "08:00", "08:45"), SectionTime(2, "08:50", "09:35"))
    )

    private fun courseWithException(vararg exceptions: ScheduleException): Pair<Course, List<ScheduleException>> {
        val schedule = CourseSchedule(
            id = "sched_60",
            courseId = "course_60",
            dayOfWeek = 1,
            startSection = 1,
            endSection = 2,
            classroom = "原教室"
        )
        val course = Course(
            id = "course_60",
            semesterId = "sem_60",
            name = "编译原理",
            schedules = listOf(schedule)
        )
        return course to exceptions.toList()
    }

    @Test
    fun exceptionPrecedenceIsDeterministicAndUnknownTypesAreIgnored() {
        val date = "2026-09-07"
        val (course, _) = courseWithException()
        val room = ScheduleException(id = "a_room", scheduleId = "sched_60", originalDate = date,
            type = ExceptionType.ROOM_CHANGE, targetClassroom = "新教室")
        val reschedule = ScheduleException(id = "b_move", scheduleId = "sched_60", originalDate = date,
            type = ExceptionType.RESCHEDULE, reason = "调课")
        val cancel = ScheduleException(id = "c_cancel", scheduleId = "sched_60", originalDate = date,
            type = ExceptionType.CANCEL, reason = "停课")
        val unknown = ScheduleException(id = "z_future", scheduleId = "sched_60", originalDate = date,
            type = ExceptionType.CANCEL, unrecognizedType = "future_type")

        // Cancel wins over reschedule/room change; unknown future types are never coerced into cancellations.
        val projected = TimelineProjection.projectOccurrences(
            courses = listOf(course), schedules = emptyList(), selectedWeek = 1, currentWeek = 1,
            sectionTimes = semester().sections, totalWeeks = 16, showNonCurrentWeekCourses = false,
            semesterStartDate = semester().startDate, exceptions = listOf(room, reschedule, unknown, cancel)
        )
        val occ = projected.single { it.scheduleId == "sched_60" }
        assertEquals(OccurrenceStatus.CANCELLED, occ.status)
        assertEquals("原教室", occ.location)

        // Single-occurrence delete beats a generic cancel regardless of ordering/ids.
        val singleDelete = ScheduleException(id = "0_delete", scheduleId = "sched_60", originalDate = date,
            type = ExceptionType.CANCEL, reason = "单次删除")
        val skipped = TimelineProjection.projectOccurrences(
            courses = listOf(course), schedules = emptyList(), selectedWeek = 1, currentWeek = 1,
            sectionTimes = semester().sections, totalWeeks = 16, showNonCurrentWeekCourses = false,
            semesterStartDate = semester().startDate, exceptions = listOf(cancel, unknown, singleDelete)
        )
        assertTrue(skipped.none { it.scheduleId == "sched_60" })

        // Only unknown type -> untouched normal occurrence.
        val untouched = TimelineProjection.projectOccurrences(
            courses = listOf(course), schedules = emptyList(), selectedWeek = 1, currentWeek = 1,
            sectionTimes = semester().sections, totalWeeks = 16, showNonCurrentWeekCourses = false,
            semesterStartDate = semester().startDate, exceptions = listOf(unknown)
        ).single { it.scheduleId == "sched_60" }
        assertEquals(OccurrenceStatus.NORMAL, untouched.status)
    }

    @Test
    fun makeupExceptionAddsMakeupArrivalWithoutCancellingOriginal() {
        val makeup = ScheduleException(
            id = "mk_1",
            scheduleId = "sched_60",
            originalDate = "2026-09-07",
            type = ExceptionType.MAKEUP,
            targetDate = "2026-09-09",
            targetDayOfWeek = 3,
            targetStartSection = 3,
            targetEndSection = 4,
            targetClassroom = "补课教室"
        )
        val (course, _) = courseWithException()
        val projected = TimelineProjection.projectOccurrences(
            courses = listOf(course), schedules = emptyList(), selectedWeek = 1, currentWeek = 1,
            sectionTimes = semester().sections, totalWeeks = 16, showNonCurrentWeekCourses = false,
            semesterStartDate = semester().startDate, exceptions = listOf(makeup)
        )
        val original = projected.single { it.scheduleId == "sched_60" && it.date == "2026-09-07" }
        assertEquals(OccurrenceStatus.NORMAL, original.status)
        val arrival = projected.single { it.id == "course_arrival_mk_1" }
        assertEquals(OccurrenceStatus.MAKEUP, arrival.status)
        assertEquals("补课教室", arrival.location)
        assertEquals("2026-09-09", arrival.date)
        assertEquals(3, arrival.dayOfWeek)
    }

    @Test
    fun calendarEventProjectionUsesSameExceptionPriorityAndIgnoresUnknownTypes() {
        val event = CalendarEvent(
            id = "event_60",
            title = "晚自习",
            startTime = "19:00",
            endTime = "20:00",
            startDate = "2026-09-07",
            frequency = "none"
        )
        val date = "2026-09-07"
        val unknown = ScheduleException(id = "u", scheduleId = event.id, originalDate = date,
            type = ExceptionType.CANCEL, unrecognizedType = "future_type")
        val room = ScheduleException(id = "r", scheduleId = event.id, originalDate = date,
            type = ExceptionType.ROOM_CHANGE, targetClassroom = "新教室")
        val cancel = ScheduleException(id = "c", scheduleId = event.id, originalDate = date,
            type = ExceptionType.CANCEL)

        val ignored = CalendarEventProjection.project(event, semester().startDate, 1, semester().sections, listOf(unknown))
        assertEquals(OccurrenceStatus.NORMAL, ignored.single().status)
        val cancelled = CalendarEventProjection.project(
            event, semester().startDate, 1, semester().sections, listOf(room, unknown, cancel)
        )
        assertEquals(OccurrenceStatus.CANCELLED, cancelled.single().status)
        val deleted = CalendarEventProjection.project(
            event, semester().startDate, 1, semester().sections,
            listOf(cancel, ScheduleException(id = "d", scheduleId = event.id, originalDate = date,
                type = ExceptionType.CANCEL, reason = "单次删除"))
        )
        assertTrue(deleted.isEmpty())
    }

    @Test
    fun icsImportUnfoldsLinesIsolatesValarmAndConvertsTimezones() {
        val content = """
            BEGIN:VCALENDAR
            VERSION:2.0
            BEGIN:VEVENT
            UID:utc-event
            SUMMARY:UTC 跨日会议
            DTSTART:20261018T200000Z
            DTEND:20261018T210000Z
            DESCRIPTION:教师: 张老师
            BEGIN:VALARM
            ACTION:DISPLAY
            DESCRIPTION:提醒: UTC 跨日会议
            TRIGGER:-PT15M
            END:VALARM
            END:VEVENT
            BEGIN:VEVENT
            UID:folded-event
            SUMMARY:折行的会议标
             题
            DTSTART;TZID=America/New_York:20261019T080000
            DTEND;TZID=America/New_York:20261019T093000
            DESCRIPTION:任课教师：李老师\n备注第一行\n备注第二行
            END:VEVENT
            END:VCALENDAR
        """.trimIndent().replace("\n", "\r\n")

        val result = ClassFlowBackupManager.importICS(
            ByteArrayInputStream(content.toByteArray(Charsets.UTF_8)),
            ZoneId.of("Asia/Shanghai")
        )
        val utc = result.schedules.single { it.title == "UTC 跨日会议" }
        assertEquals(org.classflow.data.local.CourseDataManager.ensureValidUuid("utc-event"), utc.id)
        assertEquals("2026-10-19", utc.startDate)
        assertEquals("04:00", utc.startTime)
        assertEquals("05:00", utc.endTime)
        assertEquals("教师: 张老师", utc.description)
        assertFalse(utc.description?.contains("提醒:") == true)

        val folded = result.courses.single { it.name == "折行的会议标题" }
        val slot = folded.schedules.single()
        // NY 08:00 EDT converts to Shanghai 20:00 on the same Monday.
        assertEquals("20:00", slot.customStartTime)
        assertEquals("21:30", slot.customEndTime)
        assertEquals(1, slot.dayOfWeek)
        assertEquals("李老师", folded.teacher)
        assertTrue(folded.notes?.contains("备注第一行\n备注第二行") == true)
    }

    @Test
    fun icsExportEscapesTextAndGeneratesWindowedVtimezone() {
        val item = TimelineItem(
            id = "occ_escape",
            title = "数学, 分析; 专题",
            location = "一教, 101; 东侧",
            notes = "第一行\n第二行, 带逗号",
            date = "2026-11-02",
            dayOfWeek = 1,
            startSection = 1,
            endSection = 2,
            startTime = "08:00",
            endTime = "09:35"
        )
        val ics = ClassFlowBackupManager.generateICSCalendar(
            listOf(item), emptyList(), semester().copy(timeZone = "America/New_York")
        )
        assertTrue(ics.contains("SUMMARY:数学\\, 分析\\; 专题"))
        assertTrue(ics.contains("LOCATION:一教\\, 101\\; 东侧"))
        assertTrue(ics.contains("DESCRIPTION:第一行\\n第二行\\, 带逗号"))
        assertTrue(ics.contains("BEGIN:VTIMEZONE"))
        assertTrue(ics.contains("TZOFFSETTO:-0400"))
        assertTrue(ics.contains("TZOFFSETTO:-0500"))
        assertTrue(ics.contains("TZOFFSETFROM:-0400"))
    }

    @Test
    fun widgetForegroundUsesWcagContrast() {
        assertEquals(0xFFFFFFFF.toInt(), WidgetCardStyle.preferredForegroundArgb(0xFF1F1F1F.toInt()))
        assertEquals(0xFF1F1F1F.toInt(), WidgetCardStyle.preferredForegroundArgb(0xFFE86C62.toInt()))
        assertEquals(0xFF1F1F1F.toInt(), WidgetCardStyle.preferredForegroundArgb(0xFFFFEB3B.toInt()))
        assertTrue(WidgetCardStyle.isLightColor(0xFFFFEB3B.toInt()))
        assertFalse(WidgetCardStyle.isLightColor(0xFF1F1F1F.toInt()))
        assertEquals(0xFF68302C.toInt(), WidgetCardStyle.deepShadeArgb(0xFFE86C62.toInt()))
    }
}
