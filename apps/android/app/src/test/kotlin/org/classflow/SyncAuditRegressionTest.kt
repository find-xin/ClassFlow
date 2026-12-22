package org.classflow

import org.classflow.calendar.CalendarSyncRules
import org.classflow.data.local.CourseDataManager
import org.classflow.data.local.SyncMergeRules
import org.classflow.data.local.WeekPatternRules
import org.classflow.data.model.CourseSchedule
import org.classflow.data.model.StudyTask
import org.classflow.data.model.WeekPatternType
import org.classflow.ui.state.FocusTimerState
import org.classflow.ui.state.StudyFocusMode
import org.classflow.ui.state.TimerPhase
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class SyncAuditRegressionTest {
    @Test fun swiftSnapshotDatesAndPrioritiesDecodeCorrectly() {
        val refSeconds = 780_000_000.5
        val expectedMillis = ((refSeconds + 978_307_200.0) * 1000.0).toLong()
        val records = JSONArray().put(JSONObject().apply {
            put("id", "r1"); put("taskTitle", "阅读"); put("durationMinutes", 25)
            put("completedAt", refSeconds); put("focusMode", "番茄钟"); put("tag", "日常自习")
        })
        val decoded = CourseDataManager.deserializeFocusRecords(records.toString()).single()
        val expectedText = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).format(Date(expectedMillis))
        assertEquals(expectedText, decoded.completedAt)

        val tasks = JSONArray().put(JSONObject().apply {
            put("id", "t1"); put("title", "重要任务"); put("priority", "重要且紧急")
            put("updatedAt", refSeconds); put("targetMinutes", 60); put("completedMinutes", 30)
            put("isCompleted", false); put("frequency", "每周"); put("customWeeks", JSONArray().put(1).put(3))
        })
        val task = CourseDataManager.deserializeStudyTasks(tasks.toString()).single()
        assertEquals("high", task.priority)
        assertEquals(expectedMillis, task.updatedAt)
        assertEquals("weekly", task.frequency)
        assertEquals(listOf(1, 3), task.customWeeks)

        val roundTrip = CourseDataManager.deserializeStudyTasks(CourseDataManager.serializeStudyTasks(listOf(task))).single()
        // ISO8601 output is whole-second UTC so Swift ISO8601DateFormatter can parse it.
        assertEquals((expectedMillis / 1000L) * 1000L, roundTrip.updatedAt)
        assertEquals("high", roundTrip.priority)
    }

    @Test fun taskMergeUsesUpdatedAtStrictWinnerAndMonotonicProgress() {
        val local = StudyTask(
            id = "t1", title = "旧标题", startDate = "2026-10-19", dueDate = "2026-10-23 18:00",
            frequency = "weekly", targetMinutes = 45, completedMinutes = 10, isCompleted = false,
            priority = "medium", notes = "旧备注", updatedAt = 1000L
        )
        val peer = local.copy(
            title = "新标题", notes = "新备注", priority = "low", targetMinutes = 60,
            completedMinutes = 30, isCompleted = true, courseId = "c1", courseName = "数学", updatedAt = 2000L
        )
        val merged = SyncMergeRules.mergeTask(local, peer, "sem_1", byTitle = false)
        assertEquals("新标题", merged.title)
        assertEquals("新备注", merged.notes)
        assertEquals("low", merged.priority)
        assertEquals(60, merged.targetMinutes)
        assertEquals(30, merged.completedMinutes)
        assertTrue(merged.isCompleted)
        assertEquals(2000L, merged.updatedAt)
        assertEquals("sem_1", merged.semesterId)
        assertEquals("c1", merged.courseId)
        assertEquals("数学", merged.courseName)

        val stalePeer = peer.copy(title = "极旧标题", updatedAt = 500L, priority = "high", completedMinutes = 99)
        val merged2 = SyncMergeRules.mergeTask(merged, stalePeer, "sem_1", byTitle = false)
        assertEquals("新标题", merged2.title)
        assertEquals("low", merged2.priority)
        assertEquals(99, merged2.completedMinutes)
        assertEquals(2000L, merged2.updatedAt)

        // Legacy peers without timestamps: byTitle keeps local primary, byId accepts peer fields.
        val legacyLocal = local.copy(updatedAt = null)
        val legacyPeer = legacyLocal.copy(title = "Peer标题", updatedAt = null)
        assertEquals("旧标题", SyncMergeRules.mergeTask(legacyLocal, legacyPeer, null, byTitle = true).title)
        assertEquals("Peer标题", SyncMergeRules.mergeTask(legacyLocal, legacyPeer, null, byTitle = false).title)
    }

    @Test fun scheduleMergeRejectsDifferentRoomsAndKeepsSameUuidUpdate() {
        val odd = CourseSchedule(
            id = "s1", courseId = "c", dayOfWeek = 1, startSection = 1, endSection = 2, classroom = "A",
            teacher = "张", weekPattern = WeekPatternType.ODD, startWeek = 1, endWeek = 10
        )
        val evenSameRoom = odd.copy(id = "s2", weekPattern = WeekPatternType.EVEN)
        val oddOtherRoom = odd.copy(id = "s3", classroom = "B")
        assertFalse(SyncMergeRules.canMergeOverlappingSchedules(odd, evenSameRoom))
        assertFalse(SyncMergeRules.canMergeOverlappingSchedules(odd, oddOtherRoom))

        val peerUpdate = odd.copy(
            id = "S1", dayOfWeek = 2, classroom = null, teacher = null, customWeeks = emptyList(),
            weekPattern = WeekPatternType.CUSTOM
        )
        val merged = SyncMergeRules.mergeCourseSchedules(listOf(odd), listOf(peerUpdate), emptySet())
        val updated = merged.single()
        assertEquals("s1", updated.id)
        assertEquals(2, updated.dayOfWeek)
        assertEquals("A", updated.classroom)
        assertEquals("张", updated.teacher)
        // CUSTOM with an empty custom week list preserves the local pattern.
        assertEquals(WeekPatternType.ODD, updated.weekPattern)

        val both = SyncMergeRules.mergeCourseSchedules(listOf(odd), listOf(oddOtherRoom), emptySet())
        assertEquals(2, both.size)
        val sameWeeks = odd.copy(id = "s4", classroom = "A", teacher = "张")
        val overlapping = SyncMergeRules.mergedOverlappingSchedule(odd, sameWeeks)
        assertEquals(5, WeekPatternRules.expandedWeeks(overlapping.weekPattern, overlapping.startWeek, overlapping.endWeek, overlapping.customWeeks, 60).size)
    }

    @Test fun calendarSyncRulesRespectSemesterTimezoneAndReminderHash() {
        val ny = CalendarSyncRules.eventEpochMillis("2026-10-12", "08:00", "America/New_York")
        val sh = CalendarSyncRules.eventEpochMillis("2026-10-12", "08:00", "Asia/Shanghai")
        assertNotNull(ny); assertNotNull(sh)
        assertEquals(-12 * 3600 * 1000L, (sh!! - ny!!))
        assertNull(CalendarSyncRules.eventEpochMillis("bad-date", "08:00", "UTC"))
        val key1 = CalendarSyncRules.mappingKey("sem1", null, "evt1", "2026-10-12", 1, 2)
        val key2 = CalendarSyncRules.mappingKey("sem2", null, "evt1", "2026-10-12", 1, 2)
        assertNotEquals(key1, key2)
        val h15 = CalendarSyncRules.contentHash("课", "A101", "备注", 1000, 2000, 15, "Asia/Shanghai", false)
        val h5 = CalendarSyncRules.contentHash("课", "A101", "备注", 1000, 2000, 5, "Asia/Shanghai", false)
        val hNight = CalendarSyncRules.contentHash("课", "A101", "备注", 1000, 2000, 15, "Asia/Shanghai", true)
        assertNotEquals(h15, h5)
        assertNotEquals(h15, hNight)
    }

    @Test fun focusTimerDefaultsToZeroCompletedAndCompletesCorrectly() {
        val fresh = FocusTimerState()
        assertEquals(0, fresh.completedPomodoroCount)
        assertEquals(TimerPhase.SHORT_BREAK, fresh.completePomodoroNow().phase)
        val fourth = FocusTimerState(completedPomodoroCount = 3, phase = TimerPhase.FOCUSING)
        val completed = fourth.completePomodoroNow()
        assertEquals(4, completed.completedPomodoroCount)
        assertEquals(TimerPhase.LONG_BREAK, completed.phase)
        assertFalse(completed.isRunning)
        assertEquals(StudyFocusMode.POMODORO, completed.mode)
    }
}
