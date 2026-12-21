package org.classflow

import org.classflow.data.model.*
import org.classflow.sync.FullSyncBundle
import org.classflow.sync.FullSyncManager
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class FullSyncTest {

    @Test
    fun testFullSyncSerializationAndDeserialization() {
        val course = Course(
            id = "c_1",
            semesterId = "sem_1",
            name = "计算机操作系统",
            teacher = "张教授",
            color = "#4285F4",
            schedules = listOf(
                CourseSchedule(
                    id = "s_1",
                    dayOfWeek = 2,
                    startSection = 1,
                    endSection = 2,
                    classroom = "信息大楼 402",
                    weekPattern = WeekPatternType.ALL
                )
            )
        )

        val schedule = CalendarEvent(
            id = "sched_1",
            title = "学术研讨会",
            startTime = "14:00",
            endTime = "16:00",
            location = "学术交流中心",
            frequency = "每周"
        )

        val todo = CalendarEvent(
            id = "todo_1",
            title = "完成期中作业",
            isTask = true,
            isCompleted = false
        )

        val studyTask = StudyTask(
            id = "st_1",
            title = "阅读内核源码",
            courseName = "操作系统",
            targetMinutes = 60,
            completedMinutes = 30
        )

        val focusRecord = FocusRecord(
            id = "fr_1",
            taskTitle = "阅读内核源码",
            courseName = "操作系统",
            durationMinutes = 30,
            completedAt = "2026-10-16 10:30",
            taskId = "st_1",
            focusMode = "正向计时",
            tag = "日常自习"
        )

        val settings = AppSettings(
            themeMode = "dark",
            enableStudyModule = true,
            cardOpacity = 0.85f,
            wallpaperPreset = "anime_blue",
            syncInterval = "30m",
            autoSyncEnabled = true
        )

        val bundle = FullSyncBundle(
            courses = listOf(course),
            schedules = listOf(schedule),
            todos = listOf(todo),
            studyTasks = listOf(studyTask),
            focusRecords = listOf(focusRecord),
            settings = settings
        )

        // 1. Serialize
        val json = FullSyncManager.serializeBundle(bundle)
        assertNotNull(json)
        assertTrue(json.contains("计算机操作系统"))
        assertTrue(json.contains("学术研讨会"))
        assertTrue(json.contains("完成期中作业"))
        assertTrue(json.contains("阅读内核源码"))
        assertTrue(json.contains("anime_blue"))
        assertTrue(json.contains("30m"))

        // 2. Deserialize
        val deserialized = FullSyncManager.deserializeBundle(json)
        assertEquals(1, deserialized.courses.size)
        assertEquals("计算机操作系统", deserialized.courses[0].name)
        assertEquals("信息大楼 402", deserialized.courses[0].schedules[0].classroom)

        assertEquals(1, deserialized.schedules.size)
        assertEquals("学术研讨会", deserialized.schedules[0].title)

        assertEquals(1, deserialized.todos.size)
        assertEquals("完成期中作业", deserialized.todos[0].title)

        assertEquals(1, deserialized.studyTasks.size)
        assertEquals(60, deserialized.studyTasks[0].targetMinutes)

        assertEquals(1, deserialized.focusRecords.size)
        assertEquals(30, deserialized.focusRecords[0].durationMinutes)
        assertEquals("st_1", deserialized.focusRecords[0].taskId)
        assertEquals("正向计时", deserialized.focusRecords[0].focusMode)
        assertEquals("日常自习", deserialized.focusRecords[0].tag)

        assertEquals("dark", deserialized.settings.themeMode)
        assertEquals("anime_blue", deserialized.settings.wallpaperPreset)
        assertEquals("30m", deserialized.settings.syncInterval)
        assertTrue(deserialized.settings.autoSyncEnabled)
    }

    @Test
    fun testEmptyBundleHandling() {
        val emptyBundle = FullSyncBundle()
        val json = FullSyncManager.serializeBundle(emptyBundle)
        val deserialized = FullSyncManager.deserializeBundle(json)

        assertTrue(deserialized.courses.isEmpty())
        assertTrue(deserialized.schedules.isEmpty())
        assertTrue(deserialized.todos.isEmpty())
        assertTrue(deserialized.studyTasks.isEmpty())
        assertTrue(deserialized.focusRecords.isEmpty())
        assertEquals("system", deserialized.settings.themeMode)
    }

    @Test
    fun testPeerMergeCourseBlockedByTombstoneWhenAllCoursesDeleted() {
        // Local state: courses were deleted (empty), but schedule "晨读早自习" remains
        val localCourses = mutableListOf<Course>()
        val localSchedules = mutableListOf(
            CalendarEvent(id = "sched_morning", title = "晨读早自习", startTime = "07:00", endTime = "07:40")
        )
        val localExceptions = mutableListOf<ScheduleException>()
        val localSemesters = mutableListOf<Semester>()
        val localFocusRecords = mutableListOf<FocusRecord>()
        val localStudyTasks = mutableListOf<StudyTask>()

        // Local has a tombstone for peer course c_oop because it was deleted locally
        val localTombstones = mutableListOf(
            SyncTombstone(entityId = "c_oop", entityType = "course", deletedAt = System.currentTimeMillis() - 1000)
        )

        // Peer remote snapshot contains course c_oop
        val peerCourseJson = JSONObject().apply {
            put("id", "c_oop")
            put("semesterId", "sem_1")
            put("name", "面向对象程序设计")
            put("schedules", JSONArray())
        }
        val peerSnapJson = JSONObject().apply {
            put("courses", JSONArray().put(peerCourseJson))
        }

        val downloaded = FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peerSnapJson,
            localCourses = localCourses,
            localSchedules = localSchedules,
            localExceptions = localExceptions,
            localSemesters = localSemesters,
            localFocusRecords = localFocusRecords,
            localStudyTasks = localStudyTasks,
            localTombstones = localTombstones,
            localTimetableProfiles = mutableListOf()
        )

        // Verifications:
        // 1. The deleted course c_oop MUST NOT be resurrected!
        assertTrue(localCourses.isEmpty())
        assertEquals(0, downloaded)

        // 2. The tombstone for c_oop MUST be preserved to propagate deletion across peers
        assertTrue(localTombstones.any { it.entityId == "c_oop" })

        // 3. The existing schedule "晨读早自习" remains intact
        assertEquals(1, localSchedules.size)
        assertEquals("sched_morning", localSchedules[0].id)
    }

    @Test
    fun testFreshDeviceWithNoTombstonesPullsPeerCoursesSuccessfully() {
        // Fresh install: empty courses and empty tombstones
        val localCourses = mutableListOf<Course>()
        val localSchedules = mutableListOf<CalendarEvent>()
        val localExceptions = mutableListOf<ScheduleException>()
        val localSemesters = mutableListOf<Semester>()
        val localFocusRecords = mutableListOf<FocusRecord>()
        val localStudyTasks = mutableListOf<StudyTask>()
        val localTombstones = mutableListOf<SyncTombstone>()

        // Peer remote snapshot contains course c_oop
        val peerCourseJson = JSONObject().apply {
            put("id", "c_oop")
            put("semesterId", "sem_1")
            put("name", "面向对象程序设计")
            put("schedules", JSONArray())
        }
        val peerSnapJson = JSONObject().apply {
            put("courses", JSONArray().put(peerCourseJson))
        }

        val downloaded = FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peerSnapJson,
            localCourses = localCourses,
            localSchedules = localSchedules,
            localExceptions = localExceptions,
            localSemesters = localSemesters,
            localFocusRecords = localFocusRecords,
            localStudyTasks = localStudyTasks,
            localTombstones = localTombstones,
            localTimetableProfiles = mutableListOf()
        )

        // Fresh install cleanly downloads peer courses
        assertEquals(1, localCourses.size)
        assertEquals("c_oop", localCourses[0].id)
        assertEquals("面向对象程序设计", localCourses[0].name)
        assertEquals(1, downloaded)
        assertTrue(localTombstones.isEmpty())
    }

    @Test
    fun testDeletedCourseSchedulesDoNotResurrectFromPeerSnapshot() {
        val courseId = "20418424-8AA7-44E8-B9DD-B23ED0C82EB3"
        val morningTueId = "11111111-1111-1111-1111-111111111111"
        val afternoonTueId = "6AFA9A44-9149-421C-B45D-6C58491A1EAF"

        val localCourses = mutableListOf(
            Course(
                id = courseId,
                semesterId = "sem_1",
                name = "认证与访问控制",
                schedules = listOf(
                    CourseSchedule(id = afternoonTueId, courseId = courseId, dayOfWeek = 2, startSection = 7, endSection = 8)
                )
            )
        )
        val localTombstones = mutableListOf<SyncTombstone>()

        // Peer snapshot has both morning (deleted on Mac with uppercase tombstone) and afternoon slots
        val peerScheds = JSONArray().apply {
            put(JSONObject().apply {
                put("id", morningTueId)
                put("courseId", courseId)
                put("dayOfWeek", 2)
                put("startSection", 2)
                put("endSection", 4)
            })
            put(JSONObject().apply {
                put("id", afternoonTueId)
                put("courseId", courseId)
                put("dayOfWeek", 2)
                put("startSection", 7)
                put("endSection", 8)
            })
        }
        val peerCourse = JSONObject().apply {
            put("id", courseId)
            put("semesterId", "sem_1")
            put("name", "认证与访问控制")
            put("schedules", peerScheds)
        }
        val peerTombstones = JSONArray().apply {
            put(JSONObject().apply {
                put("entityId", morningTueId.uppercase())
                put("entityType", "schedule")
                put("deletedAt", System.currentTimeMillis())
            })
        }
        val peerSnapJson = JSONObject().apply {
            put("courses", JSONArray().put(peerCourse))
            put("tombstones", peerTombstones)
        }

        FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peerSnapJson,
            localCourses = localCourses,
            localSchedules = mutableListOf(),
            localExceptions = mutableListOf(),
            localSemesters = mutableListOf(Semester(id = "sem_1", name = "大四上学期", startDate = "2026-09-01", endDate = "2027-01-20", totalWeeks = 25)),
            localFocusRecords = mutableListOf(),
            localStudyTasks = mutableListOf(),
            localTombstones = localTombstones,
            localTimetableProfiles = mutableListOf()
        )

        assertEquals(1, localCourses.size)
        assertEquals(listOf(afternoonTueId), localCourses[0].schedules.map { it.id })
    }

    @Test
    fun testSelectBestPeerSnapshotPrefersMostRecentNonEmptySnapshot() {
        val staleSnap = JSONObject().apply {
            put("sequence", 10)
            put("courses", JSONArray().put(JSONObject().put("id", "c1")).put(JSONObject().put("id", "c2")))
        }
        val freshSnap = JSONObject().apply {
            put("sequence", 12)
            put("courses", JSONArray().put(JSONObject().put("id", "c1")))
        }
        val emptyFreshSnap = JSONObject().apply {
            put("sequence", 20)
            put("courses", JSONArray())
        }

        val chosen = FullSyncManager.selectBestPeerSnapshot(
            listOf(
                FullSyncManager.PeerSnapshotCandidate(
                    peerId = "stale_mac",
                    snapshot = staleSnap,
                    lastUpdatedMillis = FullSyncManager.parseManifestUpdatedMillis("2026-11-01T10:00:00Z"),
                    sequence = 10
                ),
                FullSyncManager.PeerSnapshotCandidate(
                    peerId = "fresh_mac",
                    snapshot = freshSnap,
                    lastUpdatedMillis = FullSyncManager.parseManifestUpdatedMillis("2026-12-03T10:00:00Z"),
                    sequence = 12
                ),
                FullSyncManager.PeerSnapshotCandidate(
                    peerId = "fresh_empty_device",
                    snapshot = emptyFreshSnap,
                    lastUpdatedMillis = FullSyncManager.parseManifestUpdatedMillis("2026-12-03T11:00:00Z"),
                    sequence = 20
                )
            )
        )

        assertEquals(12, chosen?.optInt("sequence"))
    }

    @Test
    fun testMergePeerAddsNewTimetableProfile() {
        val localProfiles = mutableListOf(
            TimetableProfile.standardDefault(),
            TimetableProfile.earlyDefault()
        )
        val peerProfile = TimetableProfile(
            id = "22222222-2222-4222-8222-222222222222",
            name = "夏季作息",
            sections = listOf(SectionTime(1, "08:00", "08:45"), SectionTime(2, "08:55", "09:40")),
            fixedDuration = false,
            sectionDurationMinutes = 50
        )
        val peerSnapJson = JSONObject().apply {
            put("timetableProfiles", JSONArray(org.classflow.data.local.CourseDataManager.serializeTimetableProfiles(listOf(peerProfile))))
        }

        val downloaded = FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peerSnapJson,
            localCourses = mutableListOf(),
            localSchedules = mutableListOf(),
            localExceptions = mutableListOf(),
            localSemesters = mutableListOf(),
            localFocusRecords = mutableListOf(),
            localStudyTasks = mutableListOf(),
            localTombstones = mutableListOf(),
            localTimetableProfiles = localProfiles
        )

        assertEquals(1, downloaded)
        assertEquals(3, localProfiles.size)
        val added = localProfiles.first { it.id == peerProfile.id }
        assertEquals("夏季作息", added.name)
        assertEquals(2, added.sections.size)
        assertFalse(added.fixedDuration)
        assertEquals(50, added.sectionDurationMinutes)
    }

    @Test
    fun testMergePeerKeepsLocalTimetableProfileOnSameId() {
        val profileId = "33333333-3333-4333-8333-333333333333"
        val localProfile = TimetableProfile(
            id = profileId,
            name = "本地作息",
            sections = listOf(SectionTime(1, "08:10", "08:55")),
            fixedDuration = true,
            sectionDurationMinutes = 45
        )
        val peerProfile = TimetableProfile(
            id = profileId,
            name = "云端作息",
            sections = listOf(SectionTime(1, "09:00", "09:45")),
            fixedDuration = false,
            sectionDurationMinutes = 40
        )
        val localProfiles = mutableListOf(localProfile)
        val peerSnapJson = JSONObject().apply {
            put("timetableProfiles", JSONArray(org.classflow.data.local.CourseDataManager.serializeTimetableProfiles(listOf(peerProfile))))
        }

        val downloaded = FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peerSnapJson,
            localCourses = mutableListOf(),
            localSchedules = mutableListOf(),
            localExceptions = mutableListOf(),
            localSemesters = mutableListOf(),
            localFocusRecords = mutableListOf(),
            localStudyTasks = mutableListOf(),
            localTombstones = mutableListOf(),
            localTimetableProfiles = localProfiles
        )

        assertEquals(0, downloaded)
        assertEquals(1, localProfiles.size)
        assertEquals("本地作息", localProfiles[0].name)
        assertEquals("08:10", localProfiles[0].sections[0].startTime)
        assertEquals(45, localProfiles[0].sectionDurationMinutes)
    }

    @Test
    fun testTimetableProfileTombstoneRemovesLocalAndBlocksPeer() {
        val profileId = "44444444-4444-4444-8444-444444444444"
        val localProfile = TimetableProfile(
            id = profileId,
            name = "待删除作息",
            sections = listOf(SectionTime(1, "07:30", "08:15"))
        )
        val peerProfile = localProfile.copy(name = "云端残留作息")
        val localProfiles = mutableListOf(localProfile)
        val peerTombstones = JSONArray().apply {
            put(JSONObject().apply {
                put("entityId", profileId)
                put("entityType", "timetableProfile")
                put("deletedAt", System.currentTimeMillis())
            })
        }
        val peerSnapJson = JSONObject().apply {
            put("timetableProfiles", JSONArray(org.classflow.data.local.CourseDataManager.serializeTimetableProfiles(listOf(peerProfile))))
            put("tombstones", peerTombstones)
        }
        val localTombstones = mutableListOf<SyncTombstone>()

        val downloaded = FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peerSnapJson,
            localCourses = mutableListOf(),
            localSchedules = mutableListOf(),
            localExceptions = mutableListOf(),
            localSemesters = mutableListOf(),
            localFocusRecords = mutableListOf(),
            localStudyTasks = mutableListOf(),
            localTombstones = localTombstones,
            localTimetableProfiles = localProfiles
        )

        assertEquals(0, downloaded)
        assertTrue(localProfiles.isEmpty())
        assertTrue(localTombstones.any { it.entityId == profileId && it.entityType == "timetableProfile" })
    }

    @Test
    fun testMergePeerToleratesMalformedTimetableProfiles() {
        val localProfiles = mutableListOf(TimetableProfile.standardDefault())
        val peerSnapJson = JSONObject().apply {
            put("timetableProfiles", "not-an-array")
        }

        val downloaded = FullSyncManager.mergePeerSnapshot(
            peerSnapJson = peerSnapJson,
            localCourses = mutableListOf(),
            localSchedules = mutableListOf(),
            localExceptions = mutableListOf(),
            localSemesters = mutableListOf(),
            localFocusRecords = mutableListOf(),
            localStudyTasks = mutableListOf(),
            localTombstones = mutableListOf(),
            localTimetableProfiles = localProfiles
        )

        assertEquals(0, downloaded)
        assertEquals(1, localProfiles.size)
    }

    @Test
    fun testFullSyncBundleTimetableProfilesRoundTrip() {
        val custom = TimetableProfile(
            id = "55555555-5555-4555-8555-555555555555",
            name = "夜间作息",
            sections = listOf(SectionTime(1, "19:00", "19:45")),
            fixedDuration = false,
            sectionDurationMinutes = 45
        )
        val bundle = FullSyncBundle(timetableProfiles = listOf(TimetableProfile.standardDefault(), custom))
        val json = FullSyncManager.serializeBundle(bundle)
        assertTrue(json.contains("timetableProfiles"))
        val parsed = FullSyncManager.deserializeBundle(json)
        assertEquals(2, parsed.timetableProfiles.size)
        assertEquals("夜间作息", parsed.timetableProfiles[1].name)
        assertEquals("19:00", parsed.timetableProfiles[1].sections[0].startTime)

        // Missing field defaults to empty list
        val legacyParsed = FullSyncManager.deserializeBundle(JSONObject().toString())
        assertTrue(legacyParsed.timetableProfiles.isEmpty())
    }
}
