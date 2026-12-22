package org.classflow

import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.OpenFormatCourseImporter
import org.classflow.data.local.WeekPatternRules
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.Semester
import org.classflow.data.model.TimelineItem
import org.classflow.data.model.WeekPatternType
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

class ImportAuditRegressionTest {
    private fun updateZip(bytes: ByteArray, edit: (String, ByteArray) -> ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        ZipOutputStream(out).use { zip ->
            ZipInputStream(ByteArrayInputStream(bytes)).use { input ->
                var entry = input.nextEntry
                while (entry != null) {
                    val data = input.readBytes()
                    zip.putNextEntry(ZipEntry(entry.name))
                    zip.write(edit(entry.name, data))
                    zip.closeEntry()
                    entry = input.nextEntry
                }
            }
        }
        return out.toByteArray()
    }

    @Test fun backupRejectsManifestCountMismatchAndMalformedCourseJson() {
        val course = Course(
            id = "c1", semesterId = "s1", name = "数学",
            schedules = listOf(CourseSchedule(id = "sc1", courseId = "c1", dayOfWeek = 1, startSection = 1, endSection = 2))
        )
        val semester = Semester(id = "s1", name = "学期", startDate = "2026-09-07", endDate = "2027-01-10", totalWeeks = 16)
        val valid = ClassFlowBackupManager.exportPackageBytes(listOf(semester), listOf(course))
        val mismatch = updateZip(valid) { name, data ->
            if (name == "manifest.json") {
                JSONObject(String(data)).apply { put("coursesCount", 2) }.toString().toByteArray()
            } else data
        }
        assertThrows(IllegalArgumentException::class.java) {
            ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(mismatch))
        }

        assertThrows(Exception::class.java) {
            CourseDataManager.deserializeCourses("[{\"id\":\"x\",\"schedules\":[123]}]", strict = true)
        }
        assertThrows(Exception::class.java) {
            CourseDataManager.deserializeSchedules("not-json", strict = true)
        }
    }

    @Test fun icsImportGroupsWeeklyCourseOccurrencesAndPreservesAllDaySpan() {
        val ics = """
            BEGIN:VCALENDAR
            BEGIN:VEVENT
            UID:math-w1
            SUMMARY:高等数学
            DTSTART:20261012T080000
            DTEND:20261012T093500
            DESCRIPTION:任课教师：张老师
            END:VEVENT
            BEGIN:VEVENT
            UID:math-w2
            SUMMARY:高等数学
            DTSTART:20261019T080000
            DTEND:20261019T093500
            DESCRIPTION:任课教师：张老师
            END:VEVENT
            BEGIN:VEVENT
            UID:trip
            SUMMARY:国庆旅行
            DTSTART;VALUE=DATE:20261015
            DTEND;VALUE=DATE:20261018
            LOCATION:杭州
            END:VEVENT
            END:VCALENDAR
        """.trimIndent().replace("\n", "\r\n")
        val result = ClassFlowBackupManager.importICS(
            ByteArrayInputStream(ics.toByteArray()),
            java.time.ZoneId.of("Asia/Shanghai"),
            semesterStartDate = "2026-10-12",
            totalWeeks = 4,
            semesterId = "sem_1"
        )
        assertEquals(1, result.courses.size)
        val course = result.courses.single()
        assertEquals("高等数学", course.name)
        assertEquals("张老师", course.teacher)
        val slot = course.schedules.single()
        assertEquals(WeekPatternType.CUSTOM, slot.weekPattern)
        assertEquals(listOf(1, 2), slot.customWeeks)
        assertEquals("08:00", slot.customStartTime)
        assertEquals("09:35", slot.customEndTime)

        val trip = result.schedules.single { it.title == "国庆旅行" }
        assertTrue(trip.isAllDay)
        assertEquals("2026-10-15", trip.startDate)
        assertEquals("2026-10-17", trip.endDate)
        assertEquals("杭州", trip.location)
    }

    @Test fun icsExportIncludesValarmForReminderConfiguredEvents() {
        val event = CalendarEvent(
            id = "e1", title = "组会", startTime = "14:00", endTime = "15:00",
            startDate = "2026-10-12", alertMinutes = 15, reminderConfigured = true
        )
        val item = TimelineItem(
            id = "occ_e1", calendarEventId = "e1", scheduleId = "e1", title = "组会",
            date = "2026-10-12", dayOfWeek = 1, startSection = 1, endSection = 2,
            startTime = "14:00", endTime = "15:00", weekNumber = 1
        )
        val ics = ClassFlowBackupManager.generateICSCalendar(listOf(item), listOf(event))
        assertTrue(ics.contains("BEGIN:VALARM"))
        assertTrue(ics.contains("TRIGGER:-PT15M"))
        val muted = ClassFlowBackupManager.generateICSCalendar(
            listOf(item), listOf(event.copy(reminderConfigured = false))
        )
        assertFalse(muted.contains("BEGIN:VALARM"))
    }

    @Test fun openFormatImporterParsesAiScheduleAndWakeUpWithClamping() {
        val ai = JSONObject().apply {
            put("courseInfos", JSONArray()
                .put(JSONObject().apply {
                    put("name", "线性代数"); put("teacher", "李老师"); put("position", "A101")
                    put("day", 9); put("sections", JSONArray().put(1).put(2)); put("weeks", JSONArray().put(1).put(2).put(3))
                })
                .put(JSONObject().apply {
                    put("name", "线性代数"); put("teacher", "李老师"); put("position", "A101")
                    put("day", 3); put("sections", JSONArray().put(3).put(4)); put("credit", 3.0)
                })
            )
            put("sectionTimes", JSONArray()
                .put(JSONObject().apply { put("section", 1); put("startTime", "08:00"); put("endTime", "08:45") })
                .put(JSONObject().apply { put("section", 2); put("startTime", "08:50"); put("endTime", "09:35") })
            )
        }.toString()
        val aiResult = OpenFormatCourseImporter.parse(ai, "sem_1")
        assertEquals("AISchedule (小爱课程表规范)", aiResult.detectedFormat)
        assertEquals(2, aiResult.parsedSections?.size)
        val aiCourse = aiResult.courses.single()
        assertEquals("线性代数", aiCourse.name)
        assertEquals(2, aiCourse.schedules.size)
        assertEquals(7, aiCourse.schedules[0].dayOfWeek)
        assertEquals(3, aiCourse.schedules[1].dayOfWeek)
        assertEquals(3, aiCourse.schedules[1].startSection)
        assertEquals(4, aiCourse.schedules[1].endSection)
        assertTrue(WeekPatternRules.isActive(aiCourse.schedules[0].weekPattern, aiCourse.schedules[0].startWeek, aiCourse.schedules[0].endWeek, aiCourse.schedules[0].customWeeks, 3, 20))

        val wake = JSONObject().apply {
            put("courses", JSONArray().put(JSONObject().apply {
                put("name", "操作系统"); put("room", "B202"); put("day", 0)
                put("start", 0); put("step", 4); put("weeks", JSONArray().put(1).put(2).put(3))
            }))
        }.toString()
        val wakeResult = OpenFormatCourseImporter.parse(wake, "sem_1")
        assertEquals("WakeUp 课程表规范", wakeResult.detectedFormat)
        val slot = wakeResult.courses.single().schedules.single()
        assertEquals(1, slot.dayOfWeek)
        assertEquals(1, slot.startSection)
        assertEquals(4, slot.endSection)
    }
}
