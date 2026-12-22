package org.classflow

import org.classflow.calendar.CalendarSyncRules
import org.classflow.data.local.ClassFlowBackupManager
import org.classflow.data.local.CalendarCancellationCleanup
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.ScheduleMutationCoordinator
import org.classflow.data.local.SyncMergeRules
import org.classflow.data.local.TaskRecurrence
import org.classflow.data.local.TimelineProjection
import org.classflow.data.model.FocusRecord
import org.classflow.data.model.ScheduleException
import org.classflow.data.model.Semester
import org.classflow.data.model.SectionTime
import org.classflow.data.model.StudyTask
import org.classflow.data.model.TimelineItem
import org.classflow.data.model.SyncTombstone
import org.classflow.data.model.Course
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.ExceptionType
import org.classflow.data.model.CalendarEvent
import org.classflow.data.model.TimetableProfile
import org.classflow.data.model.WeekPatternType
import org.classflow.sync.FullSyncManager
import org.classflow.sync.S3StorageProvider
import org.classflow.notifications.ReminderPlan
import org.json.JSONArray
import org.json.JSONObject
import org.classflow.ui.state.FocusTimerState
import org.classflow.ui.state.StudyFocusMode
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class AuditRound2RegressionTest {

    @Test fun jsonNullFieldsDoNotLeakLiteralNull() {
        val schedules = CourseDataManager.deserializeSchedules(
            """[{"id":"s1","title":"组会","location":null,"description":null,
               "startTime":null,"endTime":null,"semesterId":null,
               "reminderConfigured":null,"alertMinutesBefore":null}]"""
        )
        val event = schedules.single()
        assertEquals("s1", event.id)
        assertEquals("组会", event.title)
        assertEquals("08:00", event.startTime)
        assertEquals("09:00", event.endTime)
        assertNull(event.location)
        assertNull(event.description)
        assertNull(event.semesterId)
        assertNull(event.reminderConfigured)

        val courses = CourseDataManager.deserializeCourses(
            """[{"id":"c1","semesterId":null,"name":null,"teacher":null,"notes":null,
               "schedules":[{"id":"sc1","classroom":null,"teacher":null,
               "customStartTime":null,"customEndTime":null}]}]"""
        )
        val course = courses.single()
        assertEquals("未命名课程", course.name)
        assertEquals("sem_1", course.semesterId)
        assertNull(course.teacher)
        assertNull(course.notes)
        assertNull(course.schedules.single().classroom)
        assertNull(course.schedules.single().customStartTime)
    }

    @Test fun missingTaskTargetDefaultsTo50AndCreatedAtRoundTrips() {
        val tasks = CourseDataManager.deserializeStudyTasks(
            """[{"id":"t1","title":"旧任务"},
               {"id":"t2","title":"新任务","targetMinutes":60,"createdAt":"2026-09-07T08:00:00Z"}]"""
        )
        val legacy = tasks.single { it.id == "t1" }
        assertNull(legacy.targetMinutes)
        assertEquals(50, legacy.effectiveTargetMinutes)
        val timed = tasks.single { it.id == "t2" }
        assertEquals(60, timed.targetMinutes)
        assertNotNull(timed.createdAt)

        val serialized = CourseDataManager.serializeStudyTasks(tasks)
        val reparsed = CourseDataManager.deserializeStudyTasks(serialized)
        assertEquals(tasks.single { it.id == "t2" }.createdAt, reparsed.single { it.id == "t2" }.createdAt)
    }

    @Test fun mergeTaskKeepsNeutralTargetAndEarliestCreatedAt() {
        val local = StudyTask(id = "t1", title = "任务", targetMinutes = 45, createdAt = 2000L, updatedAt = 1000L)
        val peer = StudyTask(id = "T1", title = "任务", targetMinutes = 60, createdAt = 500L, updatedAt = 2000L)
        val merged = SyncMergeRules.mergeTask(local, peer, "sem_1", byTitle = false)
        assertEquals(500L, merged.createdAt)
        assertEquals(60, merged.targetMinutes)
    }

    @Test fun deserializersSkipMalformedArrayElements() {
        val courses = CourseDataManager.deserializeCourses(
            """[{"id":"c1","name":"好课"},{"id":"bad","schedules":[123]},{"id":"c2","name":"另一门好课"}]"""
        )
        assertEquals(setOf("c1", "c2"), courses.map { it.id }.toSet())

        val schedules = CourseDataManager.deserializeSchedules(
            """[{"id":"e1","title":"好日程"},"not-an-object",{"id":"e2","title":"另一个日程"}]"""
        )
        assertEquals(setOf("e1", "e2"), schedules.map { it.id }.toSet())
    }

    @Test fun taskRecurrenceUsesCreatedAtAndRejectsMissingCountLimit() {
        val createdAt = java.time.LocalDate.of(2026, 9, 7)
            .atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val task = StudyTask(
            id = "t1", title = "习惯", frequency = "weekly",
            startDate = null, dueDate = null, createdAt = createdAt
        )
        assertEquals("2026-09-14", TaskRecurrence.nextOccurrenceDate(task, "2026-09-07", "UTC"))

        val countTask = task.copy(frequency = "daily", endRepeatType = "count", endRepeatCount = null)
        assertNull(TaskRecurrence.nextOccurrenceDate(countTask, "2026-09-07", "UTC"))
        assertNull(TaskRecurrence.nextOccurrenceDate(countTask.copy(endRepeatCount = 1), "2026-09-07", "UTC"))
        assertEquals("2026-09-08", TaskRecurrence.nextOccurrenceDate(countTask.copy(endRepeatCount = 2), "2026-09-07", "UTC"))
    }

    @Test fun frequencyAliasesMatchCoreAndPreserveUnknown() {
        assertEquals("workdays", TimelineProjection.normalizeFrequency("workday"))
        assertEquals("workdays", TimelineProjection.normalizeFrequency("weekdays"))
        assertEquals("workdays", TimelineProjection.normalizeFrequency("工作日"))
        assertEquals("customDays", TimelineProjection.normalizeFrequency("自定义每周某几天"))
        assertEquals("yearly", TimelineProjection.normalizeFrequency("yearly"))
    }

    @Test fun icsMacExportDescriptionAndRruleGroupAsCourse() {
        val ics = """
            BEGIN:VCALENDAR
            BEGIN:VEVENT
            UID:course-week-1
            SUMMARY:线性代数
            DTSTART;TZID=Asia/Shanghai:20261012T080000
            DTEND;TZID=Asia/Shanghai:20261012T093500
            DESCRIPTION:教师: 张老师\n学分: 3 学分\n周次: 第 1 周 (第 1-2 节)
            RRULE:FREQ=WEEKLY;COUNT=3
            END:VEVENT
            END:VCALENDAR
        """.trimIndent().replace("\n", "\r\n")
        val result = ClassFlowBackupManager.importICS(
            ByteArrayInputStream(ics.toByteArray()),
            java.time.ZoneId.of("Asia/Shanghai"),
            semesterStartDate = "2026-10-12",
            totalWeeks = 6,
            semesterId = "sem_1"
        )
        assertTrue(result.schedules.isEmpty())
        val course = result.courses.single()
        assertEquals("线性代数", course.name)
        assertEquals("张老师", course.teacher)
        val slot = course.schedules.single()
        assertEquals(WeekPatternType.CUSTOM, slot.weekPattern)
        assertEquals(listOf(1, 2, 3), slot.customWeeks)
    }

    @Test fun icsGenericEventUsesStableUuidAcrossImports() {
        val ics = """
            BEGIN:VCALENDAR
            BEGIN:VEVENT
            UID:abc123@example.com
            SUMMARY:组会
            DTSTART:20261012T140000
            DTEND:20261012T150000
            DESCRIPTION:教师: 张老师
            END:VEVENT
            END:VCALENDAR
        """.trimIndent().replace("\n", "\r\n")
        val first = ClassFlowBackupManager.importICS(ByteArrayInputStream(ics.toByteArray()))
        val second = ClassFlowBackupManager.importICS(ByteArrayInputStream(ics.toByteArray()))
        val id = first.schedules.single().id
        assertEquals(CourseDataManager.ensureValidUuid("abc123@example.com"), id)
        assertEquals(id, second.schedules.single().id)
    }

    @Test fun backupZipCumulativeLimitCountsBytesWithinCurrentEntry() {
        val out = ByteArrayOutputStream()
        ZipOutputStream(out).use { zip ->
            repeat(3) { index ->
                zip.putNextEntry(ZipEntry("entry-$index.bin"))
                zip.write(ByteArray(20_000) { 1 })
                zip.closeEntry()
            }
        }
        assertThrows(IllegalArgumentException::class.java) {
            ClassFlowBackupManager.importPackageZip(
                ByteArrayInputStream(out.toByteArray()),
                maxEntries = 10,
                maxEntryBytes = 30_000,
                maxTotalBytes = 50_000
            )
        }
    }

    @Test fun calendarAllDayRulesUseUtcMidnightAndCalendarScopedHash() {
        val day = LocalDate.of(2026, 12, 21)
        val start = CalendarSyncRules.allDayStartMillis("2026-12-21")
        val end = CalendarSyncRules.allDayEndMillis("2026-12-21")
        assertEquals(day.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(), start)
        assertEquals(day.plusDays(1).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(), end)

        val hashA = CalendarSyncRules.contentHash("课", "", "", start!!, end!!, 15, "UTC", true, 1L)
        val hashB = CalendarSyncRules.contentHash("课", "", "", start, end, 15, "UTC", true, 2L)
        assertNotEquals(hashA, hashB)
    }

    @Test fun peerMergeTreatsUppercaseUuidsAsSameEntities() {
        val localSemesters = mutableListOf(
            Semester(id = "sem-1", name = "学期", startDate = "2026-09-07", endDate = "2027-01-10", totalWeeks = 16)
        )
        val localExceptions = mutableListOf(
            ScheduleException(id = "exc-1", scheduleId = "sched-1", originalDate = "2026-09-07", type = org.classflow.data.model.ExceptionType.CANCEL)
        )
        val localRecords = mutableListOf(
            FocusRecord(id = "fr-1", taskTitle = "专注", durationMinutes = 25, completedAt = "2026-09-07 10:00")
        )
        val peer = JSONObject().apply {
            put("semesters", JSONArray().put(JSONObject().apply {
                put("id", "SEM-1"); put("name", "学期"); put("startDate", "2026-09-07")
                put("endDate", "2027-01-10"); put("totalWeeks", 16)
            }))
            put("exceptions", JSONArray().put(JSONObject().apply {
                put("id", "EXC-1"); put("scheduleId", "SCHED-1"); put("originalDate", "2026-09-07"); put("type", "CANCEL")
            }))
            put("pomodoroRecords", JSONArray().put(JSONObject().apply {
                put("id", "FR-1"); put("taskTitle", "专注"); put("durationMinutes", 25); put("completedAt", "2026-09-07 10:00")
            }))
        }
        FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peer,
            localCourses = mutableListOf<Course>(),
            localSchedules = mutableListOf<CalendarEvent>(),
            localExceptions = localExceptions,
            localSemesters = localSemesters,
            localFocusRecords = localRecords,
            localStudyTasks = mutableListOf<StudyTask>(),
            localTombstones = mutableListOf<SyncTombstone>(),
            localTimetableProfiles = mutableListOf<TimetableProfile>()
        )
        assertEquals(1, localSemesters.size)
        assertEquals("sem-1", localSemesters.single().id)
        assertEquals(1, localExceptions.size)
        assertEquals(1, localRecords.size)
    }

    @Test fun focusStartForTaskUsesChosenModeAndSessionId() {
        val idle = FocusTimerState(mode = StudyFocusMode.COUNT_UP, durationMinutes = 50)
        val started = idle.startForTask("task-1", StudyFocusMode.COUNT_UP, 50)
        assertEquals(StudyFocusMode.COUNT_UP, started.mode)
        assertEquals(50, started.durationMinutes)
        assertTrue(started.isRunning)
        assertNotNull(started.sessionId)
        val paused = started.toggleRunning()
        assertEquals(started.sessionId, paused.sessionId)
        val resumed = paused.toggleRunning()
        assertEquals(started.sessionId, resumed.sessionId)
        val reset = resumed.reset()
        assertNull(reset.sessionId)
    }

    @Test fun legacyBundlePreservesWeekBoundsPatternCaseAndCustomTimes() {
        val schedule = CourseSchedule(
            id = "slot-1",
            courseId = "course-1",
            dayOfWeek = 3,
            startSection = 3,
            endSection = 4,
            classroom = "A101",
            teacher = "李老师",
            weekPattern = WeekPatternType.ODD,
            customWeeks = emptyList(),
            customStartTime = "10:00",
            customEndTime = "11:35",
            startWeek = 3,
            endWeek = 15
        )
        val course = Course(
            id = "course-1",
            semesterId = "sem-1",
            name = "算法",
            schedules = listOf(schedule)
        )
        val json = FullSyncManager.serializeBundle(
            org.classflow.sync.FullSyncBundle(courses = listOf(course))
        )
        val roundTrip = FullSyncManager.deserializeBundle(json).courses.single().schedules.single()
        assertEquals(WeekPatternType.ODD, roundTrip.weekPattern)
        assertEquals(3, roundTrip.startWeek)
        assertEquals(15, roundTrip.endWeek)
        assertEquals("10:00", roundTrip.customStartTime)
        assertEquals("11:35", roundTrip.customEndTime)
        assertEquals("course-1", roundTrip.courseId)

        val legacy = JSONObject().put("courses", JSONArray().put(JSONObject().apply {
            put("id", "course-2"); put("semesterId", "sem-1"); put("name", "旧课")
            put("schedules", JSONArray().put(JSONObject().apply {
                put("id", "slot-2"); put("dayOfWeek", 2); put("startSection", 1); put("endSection", 2)
                put("weekPattern", "even"); put("startWeek", 2); put("endWeek", 12)
                put("customStartTime", "08:00"); put("customEndTime", "09:35")
            }))
        })).toString()
        val parsed = FullSyncManager.deserializeBundle(legacy).courses.single().schedules.single()
        assertEquals(WeekPatternType.EVEN, parsed.weekPattern)
        assertEquals(2, parsed.startWeek)
        assertEquals(12, parsed.endWeek)
        assertEquals("08:00", parsed.customStartTime)
        assertEquals("09:35", parsed.customEndTime)
    }

    @Test fun explicitTargetMinutes45IsNotTreatedAsUnset() {
        val local = StudyTask(id = "t1", title = "任务", targetMinutes = 45)
        val peer = StudyTask(id = "t1", title = "任务", targetMinutes = 60)
        val mergedLocalPrimary = SyncMergeRules.mergeTask(local, peer, "sem_1", byTitle = true)
        assertEquals(45, mergedLocalPrimary.targetMinutes)
        val mergedPeerPrimary = SyncMergeRules.mergeTask(local, peer, "sem_1", byTitle = false)
        assertEquals(60, mergedPeerPrimary.targetMinutes)
        val unset = StudyTask(id = "t1", title = "任务", targetMinutes = null)
        assertEquals(60, SyncMergeRules.mergeTask(unset, peer, "sem_1", byTitle = true).targetMinutes)
    }

    @Test fun calendarCleanupNormalizesFrequencyAliases() {
        val weeklyEvent = org.classflow.data.model.CalendarEvent(
            id = "e-week", title = "每周", frequency = "每周", startDate = "2026-09-07"
        )
        val noneEvent = org.classflow.data.model.CalendarEvent(
            id = "e-none", title = "不重复", frequency = "不重复", startDate = "2026-09-07"
        )
        val exWeekly = ScheduleException(
            id = "x1", scheduleId = "e-week", originalDate = "2026-09-07", type = ExceptionType.CANCEL
        )
        val exNone = ScheduleException(
            id = "x2", scheduleId = "e-none", originalDate = "2026-09-07", type = ExceptionType.CANCEL
        )
        val planWeekly = CalendarCancellationCleanup.preview(listOf(weeklyEvent), listOf(exWeekly), emptySet())
        assertEquals(1, planWeekly.migratedDates)
        assertEquals(1, planWeekly.removed.size)
        val planNone = CalendarCancellationCleanup.preview(listOf(noneEvent), listOf(exNone), emptySet())
        assertEquals(0, planNone.migratedDates)
        assertEquals(1, planNone.skippedRecords)
    }

    @Test fun truncateBeforeHandlesOddEvenAndCustomPatterns() {
        val odd = CourseSchedule(
            id = "s", courseId = "c", dayOfWeek = 1, startSection = 1, endSection = 2,
            weekPattern = WeekPatternType.ODD, startWeek = 1, endWeek = 11
        )
        val oddCut = ScheduleMutationCoordinator.truncateBefore(odd, 9, 16)!!
        assertEquals(WeekPatternType.ODD, oddCut.weekPattern)
        assertEquals(1, oddCut.startWeek)
        assertEquals(7, oddCut.endWeek)
        val oddRemove = ScheduleMutationCoordinator.truncateBefore(odd, 1, 16)
        assertNull(oddRemove)
        val even = odd.copy(weekPattern = WeekPatternType.EVEN, startWeek = 2, endWeek = 12)
        val evenCut = ScheduleMutationCoordinator.truncateBefore(even, 8, 16)!!
        assertEquals(WeekPatternType.EVEN, evenCut.weekPattern)
        assertEquals(2, evenCut.startWeek)
        assertEquals(6, evenCut.endWeek)
        val all = odd.copy(weekPattern = WeekPatternType.ALL, startWeek = 1, endWeek = 16)
        val allCut = ScheduleMutationCoordinator.truncateBefore(all, 5, 16)!!
        assertEquals(WeekPatternType.ALL, allCut.weekPattern)
        assertEquals(4, allCut.endWeek)
        val custom = odd.copy(weekPattern = WeekPatternType.CUSTOM, customWeeks = listOf(1, 4, 7, 10), startWeek = 1, endWeek = 10)
        val customCut = ScheduleMutationCoordinator.truncateBefore(custom, 8, 16)!!
        assertEquals(listOf(1, 4, 7), customCut.customWeeks)
    }

    @Test fun xmlEntitiesDecodeOnceAndSupportNumeric() {
        val provider = S3StorageProvider("https://s3.example.com", "us-east-1", "bucket", "ak", "sk")
        assertEquals("a&lt;b", provider.decodeXmlEntities("a&amp;lt;b"))
        assertEquals("😀A&", provider.decodeXmlEntities("&#x1F600;&#65;&amp;"))
        assertEquals("&unknown;", provider.decodeXmlEntities("&unknown;"))
    }

    @Test fun taskSuccessorClearsBlankDueAndOldTimestamps() {
        val task = StudyTask(
            id = "t1", title = "重复", startDate = "2026-09-07", dueDate = "   ",
            frequency = "daily", createdAt = 1234L, updatedAt = 5678L
        )
        val successor = TaskRecurrence.nextTask(task, Semester(
            id = "sem", name = "学期", startDate = "2026-09-07", endDate = "2027-01-10", totalWeeks = 16
        ))!!
        assertNull(successor.dueDate)
        assertNull(successor.updatedAt)
        assertTrue((successor.createdAt ?: 0L) > 5678L)
    }

    @Test fun reminderOverlapFallsBackToSectionsWhenClockMissing() {
        val zone = java.time.ZoneId.of("Asia/Shanghai")
        val now = java.time.LocalDateTime.parse("2026-10-27T07:00:00").atZone(zone).toInstant().toEpochMilli()
        val sem = Semester(id = "term", name = "Term", startDate = "2026-09-01", endDate = "2027-02-01", totalWeeks = 20)
        val course = Course(id = "c", semesterId = "term", name = "数据结构", schedules = listOf(
            CourseSchedule(id = "s", dayOfWeek = 2, startSection = 3, endSection = 4, startWeek = 1, endWeek = 20)))
        val event = org.classflow.data.model.CalendarEvent(
            id = "e", semesterId = "term", title = "冲突日程", startDate = "2026-10-27",
            startTime = "08:40", endTime = "09:00", alertMinutes = 10, timeMode = "sections",
            startSection = 3, endSection = 4
        )
        val plans = ReminderPlan.build(sem, listOf(course), listOf(event), emptyList(), emptyList(), true, 15, now, zone)
        assertTrue(plans.none { it.title == "冲突日程" })
    }

    @Test fun calendarSyncMergesContiguousAllDaySpanButKeepsTimedSeparate() {
        fun allDay(date: String, origin: String, id: String = "e1") = TimelineItem(
            id = "occ_${id}_$date", calendarEventId = id, scheduleId = id,
            title = "全天活动", date = date, dayOfWeek = 1, startSection = 1, endSection = 1,
            isAllDay = true, recurrenceOriginDate = origin
        )
        val spans = CalendarSyncRules.occurrencesToSyncSpans(listOf(
            allDay("2026-12-21", "2026-12-21"),
            allDay("2026-12-22", "2026-12-21"),
            allDay("2026-12-23", "2026-12-21"),
            allDay("2026-12-25", "2026-12-25", id = "e2"),
            TimelineItem(
                id = "t1", title = "组会", date = "2026-12-21", dayOfWeek = 1,
                startSection = 1, endSection = 2, startTime = "14:00", endTime = "15:00"
            )
        ))
        val merged = spans.single { it.mappingDate == "2026-12-21" && it.item.isAllDay }
        assertEquals("2026-12-24", merged.endDateExclusive)
        val singleton = spans.single { it.mappingDate == "2026-12-25" && it.item.isAllDay }
        assertEquals("2026-12-26", singleton.endDateExclusive)
        val timed = spans.single { !it.item.isAllDay }
        assertEquals("2026-12-21", timed.mappingDate)
        assertEquals(3, spans.size)
    }

    @Test fun longRecurringEventProjectionOnlyEnumeratesOverlappingOrigins() {
        val event = CalendarEvent(
            id = "long", title = "Daily", startDate = "2010-01-04",
            startTime = "2010-01-04T07:00:00", endTime = "2010-01-04T08:00:00",
            frequency = "daily", endRepeatType = "never"
        )
        val week3 = org.classflow.data.local.CalendarEventProjection.project(
            event, "2026-09-07", 3, emptyList(), emptyList()
        )
        assertEquals((21..27).map { "2026-09-$it" }, week3.map { it.date }.sorted())

        val countEvent = event.copy(
            id = "count", startDate = "2026-09-07",
            startTime = "2026-09-07T07:00:00", endTime = "2026-09-07T08:00:00",
            endRepeatType = "count", endRepeatCount = 10
        )
        val firstWeek = org.classflow.data.local.CalendarEventProjection.project(
            countEvent, "2026-09-07", 1, emptyList(), emptyList()
        )
        assertEquals((7..13).map { "2026-09-%02d".format(it) }, firstWeek.map { it.date }.sorted())
        val secondWeek = org.classflow.data.local.CalendarEventProjection.project(
            countEvent, "2026-09-07", 2, emptyList(), emptyList()
        )
        assertEquals(listOf("2026-09-14", "2026-09-15", "2026-09-16"), secondWeek.map { it.date }.sorted())
    }

    @Test fun backupOptionalExtrasRoundTripAndCoreOnlyStayCompatible() {
        val sem = Semester(id = "sem", name = "Term", startDate = "2026-09-01", endDate = "2027-01-01", totalWeeks = 16)
        val task = StudyTask(id = "t", title = "任务", targetMinutes = 45, estimatedPomodoros = 2)
        val record = FocusRecord(id = "f", taskTitle = "任务", durationMinutes = 25, completedAt = "2026-09-07 08:00")
        val profileId = "88888888-8888-4888-8888-888888888888"
        val profile = TimetableProfile(
            id = profileId, name = "作息", sections = listOf(SectionTime(1, "08:00", "08:45")),
            fixedDuration = true, sectionDurationMinutes = 45
        )
        val bytes = ClassFlowBackupManager.exportPackageBytes(
            semesters = listOf(sem), courses = emptyList(),
            studyTasks = listOf(task), focusRecords = listOf(record),
            dailyMinutes = mapOf("2026-09-07" to 25), timetableProfiles = listOf(profile)
        )
        val imported = ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(bytes))
        assertTrue(imported.hasExtendedData)
        assertEquals("t", imported.studyTasks.single().id)
        assertEquals(2, imported.studyTasks.single().estimatedPomodoros)
        assertEquals(25, imported.dailyMinutes["2026-09-07"])
        assertEquals(profileId, imported.timetableProfiles.single().id)

        val coreOnlyBytes = ClassFlowBackupManager.exportPackageBytes(listOf(sem), emptyList())
        val coreImported = ClassFlowBackupManager.importPackageZip(ByteArrayInputStream(coreOnlyBytes))
        assertFalse(coreImported.hasExtendedData)
        assertEquals(1, coreImported.semesters.size)
    }

    @Test fun schedulingUsesDeviceTimeZoneNotSemesterField() {
        val old = java.util.TimeZone.getDefault()
        try {
            java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone("America/Los_Angeles"))
            assertEquals("America/Los_Angeles", TimelineProjection.deviceTimeZoneId())
            val instant = java.time.LocalDateTime.parse("2026-09-14T08:00:00")
                .atZone(java.time.ZoneId.of("Asia/Shanghai")).toInstant()
            // In Los Angeles this instant is still Sunday Sep 13, so the week stays on week 1.
            assertEquals(1, TimelineProjection.calculateCurrentWeek(
                "2026-09-07", 16, java.util.Date.from(instant), TimelineProjection.deviceTimeZoneId()
            ))
            val semester = Semester(
                id = "s", name = "s", startDate = "2026-09-07", endDate = "2027-01-01",
                totalWeeks = 16, timeZone = "Asia/Shanghai"
            )
            val task = StudyTask(
                id = "t", title = "t", frequency = "daily", createdAt = instant.toEpochMilli()
            )
            // Anchor uses device-local date (Sep 13), not semester.timeZone (Sep 14).
            assertEquals("2026-09-14", TaskRecurrence.nextTask(task, semester)!!.startDate)
        } finally {
            java.util.TimeZone.setDefault(old)
        }
    }

    @Test fun calendarSyncAllDaySpanMergesAcrossYearBoundary() {
        fun allDay(date: String, origin: String) = TimelineItem(
            id = "occ_$date", calendarEventId = "e", scheduleId = "e",
            title = "跨年活动", date = date, dayOfWeek = 1, startSection = 1, endSection = 1,
            isAllDay = true, recurrenceOriginDate = origin
        )
        val spans = CalendarSyncRules.occurrencesToSyncSpans(listOf(
            allDay("2026-12-30", "2026-12-30"),
            allDay("2026-12-31", "2026-12-30"),
            allDay("2027-01-01", "2026-12-30"),
            allDay("2027-01-03", "2026-12-30")
        ))
        assertEquals(2, spans.size)
        val merged = spans.first { it.mappingDate == "2026-12-30" }
        assertEquals("2027-01-02", merged.endDateExclusive)
        val tail = spans.first { it.mappingDate == "2027-01-03" }
        assertEquals("2027-01-04", tail.endDateExclusive)
    }
}
