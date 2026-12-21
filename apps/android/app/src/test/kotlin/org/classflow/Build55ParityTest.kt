package org.classflow

import org.classflow.data.local.CalendarEventProjection
import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.TaskRecurrence
import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.Semester
import org.classflow.data.model.SectionTime
import org.classflow.data.model.StudyTask
import org.classflow.data.model.TimelineItem
import org.classflow.data.model.WeekPatternType
import org.classflow.sync.FullSyncManager
import org.classflow.widgets.NextClassWidgetPlan
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.time.ZonedDateTime
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

class Build55ParityTest {

    private fun sampleSemester(totalWeeks: Int = 16) = Semester(
        id = "sem_1",
        name = "2026 秋季",
        startDate = "2026-09-07",
        endDate = "2027-01-10",
        totalWeeks = totalWeeks,
        isCurrent = true,
        timeZone = "Asia/Shanghai",
        sections = listOf(SectionTime(1, "08:00", "08:45"), SectionTime(2, "08:50", "09:35"))
    )

    private fun storedZip(name: String, data: ByteArray, crcValue: Long? = null): ByteArray {
        val bos = ByteArrayOutputStream()
        ZipOutputStream(bos).use { zos ->
            val entry = ZipEntry(name).apply { method = ZipEntry.STORED }
            entry.size = data.size.toLong()
            entry.compressedSize = data.size.toLong()
            val crc = CRC32().apply { update(data) }
            entry.crc = crcValue ?: crc.value
            zos.putNextEntry(entry)
            zos.write(data)
            zos.closeEntry()
        }
        return bos.toByteArray()
    }

    @Test fun backupZipEnforcesEntrySizeTotalAndEntryCountLimits() {
        val bytes = ClassFlowBackupManager.exportPackageBytes(
            semesters = listOf(sampleSemester()),
            courses = emptyList(),
            exceptions = emptyList(),
            settings = emptyMap(),
            schedules = emptyList()
        )
        val names = mutableListOf<String>()
        val times = mutableListOf<Long>()
        ZipInputStream(ByteArrayInputStream(bytes)).use { zis ->
            var e = zis.nextEntry
            while (e != null) { names += e.name; times += e.time; zis.closeEntry(); e = zis.nextEntry }
        }
        assertEquals(listOf("manifest.json", "semesters.json", "courses.json", "exceptions.json", "settings.json", "calendarEvents.json"), names)
        assertTrue("Entry timestamps should be deterministic", times.distinct().size <= 1)

        assertThrows(Exception::class.java) {
            ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(bytes), maxEntries = 2)
        }
        assertThrows(Exception::class.java) {
            ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(bytes), maxEntryBytes = 8)
        }
        assertThrows(Exception::class.java) {
            ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(bytes), maxTotalBytes = 16)
        }
        // Truncated payload must not silently import.
        val truncated = bytes.copyOf(bytes.size / 3)
        assertThrows(Exception::class.java) {
            ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(truncated))
        }
    }

    @Test fun backupZipRejectsLieAboutCrcAndStoreSize() {
        val validStored = storedZip("manifest.json", "{}".toByteArray())
        val tamperedCrc = validStored.copyOf()
        // Local header CRC-32 field is at offset 14; central directory CRC at its header offset 16.
        tamperedCrc[14] = 0x78; tamperedCrc[15] = 0x56; tamperedCrc[16] = 0x34; tamperedCrc[17] = 0x12
        assertThrows(Exception::class.java) {
            ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(tamperedCrc))
        }
        val data = "{\"a\":1}".toByteArray()
        val valid = storedZip("manifest.json", data)
        // Patch local-header compressed size to disagree with STORE uncompressed size.
        val compressedOffset = 18
        valid[compressedOffset] = (data.size - 1).toByte()
        assertThrows(Exception::class.java) {
            ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(valid))
        }
    }

    @Test fun recurrenceAliasesNormalizeAndHonorUntilDate() {
        listOf("until_date", "until", "untildate", "untilDate").forEach {
            assertEquals("untilDate", TaskRecurrence.normalizeEndRepeatType(it))
        }
        assertEquals("never", TaskRecurrence.normalizeEndRepeatType("不重复"))
        assertEquals("workdays", TimelineProjection.normalizeFrequency("workday"))
        assertEquals("biweekly", TimelineProjection.normalizeFrequency("每两周"))

        val event = CalendarEvent(
            id = "evt_until",
            title = "晚间复习",
            startTime = "2026-09-07T20:00:00",
            endTime = "2026-09-07T21:00:00",
            startDate = "2026-09-07",
            frequency = "daily",
            endRepeatType = "until_date",
            endRepeatUntil = "2026-09-09"
        )
        val items = CalendarEventProjection.project(event, "2026-09-07", 1, emptyList(), emptyList())
        assertEquals(3, items.size)
        assertEquals(listOf("2026-09-07", "2026-09-08", "2026-09-09"), items.map { it.date })

        // until_date alias also respected by TimelineProjection's event projection path.
        val projected = TimelineProjection.projectOccurrences(
            courses = emptyList(),
            schedules = listOf(event),
            selectedWeek = 1,
            currentWeek = 1,
            sectionTimes = emptyList(),
            totalWeeks = 16,
            showNonCurrentWeekCourses = true,
            semesterStartDate = "2026-09-07",
            exceptions = emptyList()
        )
        assertEquals(3, projected.size)
    }

    @Test fun taskRecurrenceProducesStrictlyLaterSuccessorAndStopsAtEnd() {
        val base = StudyTask(
            id = "t1",
            title = "复习",
            targetMinutes = 30,
            startDate = "2026-09-07",
            dueDate = "2026-09-07",
            frequency = "daily"
        )
        assertEquals("2026-09-08", TaskRecurrence.nextOccurrenceDate(base))
        assertEquals(null, TaskRecurrence.nextOccurrenceDate(base.copy(frequency = "不重复")))
        assertEquals(null, TaskRecurrence.nextOccurrenceDate(base.copy(endRepeatType = "until_date", endRepeatUntil = "2026-09-07")))
        assertEquals("2026-09-08", TaskRecurrence.nextOccurrenceDate(base.copy(endRepeatType = "until_date", endRepeatUntil = "2026-09-08")))

        // Friday workday -> Monday, always strictly after origin.
        val friday = base.copy(startDate = "2026-09-11", dueDate = "2026-09-11", frequency = "workday")
        assertEquals("2026-09-14", TaskRecurrence.nextOccurrenceDate(friday))
        val custom = base.copy(frequency = "customDays", customDaysOfWeek = listOf(1, 3, 5))
        assertEquals("2026-09-09", TaskRecurrence.nextOccurrenceDate(custom))
    }

    @Test fun modelDecodersClampOutOfRangeValues() {
        val semJson = JSONArray().put(JSONObject().apply {
            put("id", "s"); put("name", "x"); put("startDate", "2026-09-07"); put("endDate", "2027-01-10")
            put("totalWeeks", 999); put("isCurrent", true)
        }).put(JSONObject().apply {
            put("id", "s2"); put("name", "y"); put("startDate", "2026-09-07"); put("endDate", "2027-01-10")
            put("totalWeeks", 0); put("isCurrent", false)
        })
        val semesters = CourseDataManager.deserializeSemesters(semJson.toString())
        assertEquals(60, semesters[0].totalWeeks)
        assertEquals(1, semesters[1].totalWeeks)

        val courseJson = JSONArray().put(JSONObject().apply {
            put("id", "c"); put("semesterId", "s"); put("name", "数学")
            put("schedules", JSONArray().put(JSONObject().apply {
                put("id", "sc"); put("dayOfWeek", 9); put("startSection", 5); put("endSection", 2)
                put("weekPattern", JSONObject().apply {
                    put("type", "CUSTOM"); put("startWeek", 0); put("endWeek", 99)
                    put("customWeeks", JSONArray().put(0).put(3).put(99))
                })
            }))
        })
        val course = CourseDataManager.deserializeCourses(courseJson.toString()).single()
        val sched = course.schedules.single()
        assertEquals(7, sched.dayOfWeek)
        assertEquals(5, sched.startSection)
        assertEquals(5, sched.endSection)
        assertEquals(1, sched.startWeek)
        assertEquals(60, sched.endWeek)
        assertEquals(listOf(3), sched.customWeeks)

        val badDay = CourseDataManager.deserializeCourses(JSONArray().put(JSONObject().apply {
            put("id", "c2"); put("semesterId", "s"); put("name", "语文")
            put("schedules", JSONArray().put(JSONObject().apply {
                put("id", "sc2"); put("dayOfWeek", 0); put("startSection", -3); put("endSection", 0)
            }))
        }).toString()).single().schedules.single()
        assertEquals(1, badDay.dayOfWeek)
        assertEquals(1, badDay.startSection)
        assertEquals(1, badDay.endSection)
    }

    @Test fun icsExportsTimezoneAndSkipsGhostWeeks() {
        val semester = sampleSemester(totalWeeks = 3)
        val course = Course(
            id = "c_ghost",
            semesterId = semester.id,
            name = "只在第二周",
            color = "#007AFF",
            schedules = listOf(CourseSchedule(
                id = "sc1",
                courseId = "c_ghost",
                dayOfWeek = 1,
                startSection = 1,
                endSection = 2,
                weekPattern = WeekPatternType.CUSTOM,
                customWeeks = listOf(2),
                startWeek = 2,
                endWeek = 2
            ))
        )
        val ics = ClassFlowBackupManager.generateSemesterICSCalendar(
            semester = semester,
            courses = listOf(course),
            schedules = emptyList(),
            sectionTimes = semester.sections,
            currentWeek = 1
        )
        assertTrue(ics.contains("BEGIN:VTIMEZONE"))
        assertTrue(ics.contains("TZID:Asia/Shanghai"))
        assertTrue(ics.contains("TZOFFSETFROM:+0800"))
        assertTrue(ics.contains("TZOFFSETTO:+0800"))
        assertTrue(ics.contains("DTSTART;TZID=Asia/Shanghai:"))
        // Only the active week 2 emits a VEVENT, not ghost weeks 1 or 3.
        assertEquals(1, Regex("BEGIN:VEVENT").findAll(ics).count())

        val ny = ClassFlowBackupManager.generateICSCalendar(emptyList(), emptyList(), semester.copy(timeZone = "America/New_York"))
        assertTrue(ny.contains("TZID:America/New_York"))
        // Windowed VTIMEZONE: semester starts in EDT (-0400) and transitions to EST (-0500).
        assertTrue(ny.contains("TZOFFSETFROM:-0400"))
        assertTrue(ny.contains("TZOFFSETTO:-0400"))
        assertTrue(ny.contains("TZOFFSETTO:-0500"))

        val nested = sampleSemester(totalWeeks = 0)
        val nestedIcs = ClassFlowBackupManager.generateSemesterICSCalendar(nested, emptyList(), emptyList())
        assertTrue(nestedIcs.contains("BEGIN:VCALENDAR"))
    }

    @Test fun syncUpdatesSameUuidScheduleInPlaceBeforeOverlapHeuristic() {
        val local = mutableListOf(
            Course(
                id = "c_1", semesterId = "sem_1", name = "数学",
                schedules = listOf(
                    CourseSchedule(id = "sched-a", courseId = "c_1", dayOfWeek = 1, startSection = 1, endSection = 2, classroom = "本地教室", teacher = "本地老师"),
                    CourseSchedule(id = "sched-b", courseId = "c_1", dayOfWeek = 2, startSection = 1, endSection = 2, classroom = "另一间")
                )
            )
        )
        val peerSnap = JSONObject().apply {
            put("courses", JSONArray().put(JSONObject().apply {
                put("id", "c_1"); put("semesterId", "sem_1"); put("name", "数学")
                put("schedules", JSONArray().put(JSONObject().apply {
                    put("id", "sched-a"); put("dayOfWeek", 2); put("startSection", 1); put("endSection", 2)
                    put("classroom", ""); put("teacher", ""); put("customWeeks", JSONArray())
                }))
            }))
        }
        val downloaded = FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peerSnap,
            localCourses = local,
            localSchedules = mutableListOf(),
            localExceptions = mutableListOf(),
            localSemesters = mutableListOf(),
            localFocusRecords = mutableListOf(),
            localStudyTasks = mutableListOf(),
            localTombstones = mutableListOf(),
            localTimetableProfiles = mutableListOf()
        )
        assertEquals(0, downloaded)
        val schedules = local.single().schedules
        assertEquals(2, schedules.size)
        val updated = schedules.first { it.id == "sched-a" }
        assertEquals(2, updated.dayOfWeek)
        assertEquals("本地教室", updated.classroom)
        assertEquals("本地老师", updated.teacher)
        // sched-b was not swallowed by the overlap heuristic.
        assertTrue(schedules.any { it.id == "sched-b" })
    }

    @Test fun widgetPlanArmsFifteenMinuteFallbackRefresh() {
        val now = ZonedDateTime.parse("2026-11-07T10:00:00+08:00[Asia/Shanghai]")
        val item = TimelineItem(
            id = "late", title = "late", date = "2026-11-07", dayOfWeek = 6,
            startSection = 1, endSection = 1, startTime = "12:00", endTime = "13:00"
        )
        val plan = NextClassWidgetPlan.build(listOf(item), now)
        assertEquals(now.plusHours(2).toInstant(), plan.refreshAt)
        assertEquals(now.plusMinutes(15).toInstant(), plan.fallbackAt)
        val midnightPlan = NextClassWidgetPlan.build(emptyList(), now)
        assertEquals(now.plusMinutes(15).toInstant(), midnightPlan.fallbackAt)
    }
}
