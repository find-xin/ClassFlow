import Foundation
import Testing
@testable import ClassFlowCore

@Suite("SyncMergeMatrixTests", .serialized)
struct SyncMergeMatrixTests {
    private let semId = UUID()
    private let t0 = Date(timeIntervalSince1970: 1_760_000_000)
    private let t1 = Date(timeIntervalSince1970: 1_760_003_600)
    private let t2 = Date(timeIntervalSince1970: 1_760_007_200)

    // MARK: - P1-A: PomodoroTask Field-Level Merge Matrix (12 Cases)

    @Test("M1: Newer updatedAt wins metadata including explicit clears while preserving monotonic progress")
    func testNewerTimestampWinsAndProtectsProgress() {
        let id = UUID()
        let courseA = UUID()
        let local = PomodoroTask(
            id: id,
            semesterId: semId,
            title: "旧标题",
            courseId: courseA,
            courseName: "高等数学",
            estimatedPomodoros: 4,
            targetMinutes: 90,
            completedPomodoros: 3,
            totalFocusMinutes: 75,
            isCompleted: true,
            priority: .high,
            notes: "旧备注",
            startDate: "2026-10-01",
            dueDate: "2026-10-02",
            frequency: "weekly",
            customDaysOfWeek: [1, 3],
            customWeeks: [1, 2],
            endRepeatType: "untilDate",
            endRepeatUntil: "2026-12-01",
            endRepeatCount: nil,
            createdAt: t1,
            completedAt: t1,
            updatedAt: t1
        )
        let peer = PomodoroTask(
            id: id,
            semesterId: semId,
            title: "新标题",
            courseId: nil,
            courseName: nil,
            estimatedPomodoros: 1,
            targetMinutes: nil,
            completedPomodoros: 1,
            totalFocusMinutes: 25,
            isCompleted: false,
            priority: .low,
            notes: nil,
            startDate: nil,
            dueDate: nil,
            frequency: "none",
            customDaysOfWeek: [],
            customWeeks: [],
            endRepeatType: "never",
            endRepeatUntil: nil,
            endRepeatCount: nil,
            createdAt: t0,
            completedAt: nil,
            updatedAt: t2
        )

        let merged = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .snapshotById)
        #expect(merged.title == "新标题")
        #expect(merged.notes == nil)
        #expect(merged.startDate == nil)
        #expect(merged.dueDate == nil)
        #expect(merged.courseId == nil)
        #expect(merged.courseName == nil)
        #expect(merged.priority == .low)
        #expect(merged.targetMinutes == nil)
        #expect(merged.estimatedPomodoros == 1)
        #expect(merged.frequency == "none")
        #expect(merged.customDaysOfWeek == nil)
        #expect(merged.customWeeks == nil)
        #expect(merged.endRepeatUntil == nil)
        // Monotonic progress
        #expect(merged.completedPomodoros == 3)
        #expect(merged.totalFocusMinutes == 75)
        #expect(merged.isCompleted == true)
        #expect(merged.completedAt == t1)
        #expect(merged.createdAt == t0)
        #expect(merged.updatedAt == t2)
    }

    @Test("M2: Older peer updatedAt loses metadata while still advancing monotonic progress")
    func testOlderPeerLosesMetadataButAdvancesProgress() {
        let id = UUID()
        let local = PomodoroTask(
            id: id,
            semesterId: semId,
            title: "本地最新",
            completedPomodoros: 1,
            totalFocusMinutes: 20,
            isCompleted: true,
            priority: .high,
            notes: "本地备注",
            createdAt: t1,
            completedAt: t2,
            updatedAt: t2
        )
        let peer = PomodoroTask(
            id: id,
            semesterId: semId,
            title: "远端较旧",
            completedPomodoros: 4,
            totalFocusMinutes: 100,
            isCompleted: true,
            priority: .low,
            notes: "旧备注",
            createdAt: t0,
            completedAt: t0,
            updatedAt: t1
        )

        let merged = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .snapshotById)
        #expect(merged.title == "本地最新")
        #expect(merged.notes == "本地备注")
        #expect(merged.priority == .high)
        #expect(merged.completedPomodoros == 4)
        #expect(merged.totalFocusMinutes == 100)
        #expect(merged.completedAt == t0)
        #expect(merged.createdAt == t0)
        #expect(merged.updatedAt == t2)
    }

    @Test("M3: Only one side has updatedAt makes it primary without strict clearing")
    func testSingleTimestampIsNonStrictPrimary() {
        let id = UUID()
        let local = PomodoroTask(
            id: id,
            semesterId: semId,
            title: "旧无时间戳",
            priority: .high,
            notes: "保留备注",
            dueDate: "2026-11-11",
            updatedAt: nil
        )
        let peer = PomodoroTask(
            id: id,
            semesterId: semId,
            title: "   ",
            priority: .medium,
            notes: nil,
            dueDate: nil,
            updatedAt: t1
        )

        let merged = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .snapshotById)
        // Whitespace-only primary title falls back to secondary
        #expect(merged.title == "旧无时间戳")
        // Non-strict allows secondary to fill empty notes/dueDate/priority
        #expect(merged.notes == "保留备注")
        #expect(merged.dueDate == "2026-11-11")
        #expect(merged.priority == .high)
        #expect(merged.updatedAt == t1)
    }

    @Test("M4: Context tie-breakers when both timestamps are nil")
    func testNilTimestampContextTieBreakers() {
        let id = UUID()
        let local = PomodoroTask(id: id, semesterId: semId, title: "本地标题", updatedAt: nil)
        let peer = PomodoroTask(id: id, semesterId: semId, title: "远端标题", updatedAt: nil)

        let byId = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .snapshotById)
        #expect(byId.title == "远端标题")

        let byTitle = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .snapshotByTitle)
        #expect(byTitle.title == "本地标题")

        let byOp = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .operationUpdate(opTimestamp: t1))
        #expect(byOp.title == "远端标题")
        #expect(byOp.updatedAt == t1)
    }

    @Test("M5: Equal non-nil updatedAt in snapshotById is commutative")
    func testEqualTimestampSnapshotByIdCommutative() {
        let id = UUID()
        let a = PomodoroTask(id: id, semesterId: semId, title: "Alpha", priority: .medium, notes: "note-a", updatedAt: t1)
        let b = PomodoroTask(id: id, semesterId: semId, title: "Beta", priority: .high, notes: "note-b", updatedAt: t1)

        let ab = SyncEngine.mergeTask(a, peer: b, resolvedSemesterId: semId, context: .snapshotById)
        let ba = SyncEngine.mergeTask(b, peer: a, resolvedSemesterId: semId, context: .snapshotById)
        #expect(ab.title == ba.title)
        #expect(ab.notes == ba.notes)
        #expect(ab.priority == ba.priority)
        #expect(ab.title == "Beta")
    }

    @Test("M6: PomodoroTask updatedAt Codable round-trip and completedMinutes compatibility")
    func testPomodoroTaskUpdatedAtCodableAndFingerprint() async throws {
        let iso = "2026-10-19T08:30:00Z"
        let json = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "title": "兼容测试",
          "completedMinutes": 40,
          "updatedAt": "\(iso)"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(PomodoroTask.self, from: json)
        #expect(decoded.totalFocusMinutes == 40)
        #expect(decoded.updatedAt == FastISODate.parseISO8601(iso))

        let encoded = try JSONEncoder().encode(decoded)
        let dict = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        #expect(dict["completedMinutes"] as? Int == 40)
        #expect(dict["totalFocusMinutes"] as? Int == 40)
        #expect(dict["updatedAt"] != nil)

        // Nil updatedAt omitted on encode
        let nilTask = PomodoroTask(title: "无更新时间")
        let nilDict = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(nilTask)) as! [String: Any]
        #expect(nilDict["updatedAt"] == nil)

        // Fingerprint detects updatedAt-only mutation
        let storage = MockStorageProvider()
        let engine = SyncEngine(deviceId: "dev_fp", deviceName: "FP Mac")
        var courses: [Course] = []
        var exceptions: [ScheduleException] = []
        var semesters: [Semester] = []
        var events: [CalendarEvent] = []
        var tasks = [nilTask]
        var records: [PomodoroRecord] = []
        var profiles: [TimetableProfile] = []
        var tombstones: [SyncTombstone] = []

        let s1 = try await engine.executeSync(
            storage: storage, courses: &courses, exceptions: &exceptions, semesters: &semesters,
            calendarEvents: &events, pomodoroTasks: &tasks, pomodoroRecords: &records,
            timetableProfiles: &profiles, tombstones: &tombstones
        )
        #expect(s1.snapshotPublished == true)

        let s2 = try await engine.executeSync(
            storage: storage, courses: &courses, exceptions: &exceptions, semesters: &semesters,
            calendarEvents: &events, pomodoroTasks: &tasks, pomodoroRecords: &records,
            timetableProfiles: &profiles, tombstones: &tombstones
        )
        #expect(s2.snapshotPublished == false)

        tasks[0].updatedAt = t2
        let s3 = try await engine.executeSync(
            storage: storage, courses: &courses, exceptions: &exceptions, semesters: &semesters,
            calendarEvents: &events, pomodoroTasks: &tasks, pomodoroRecords: &records,
            timetableProfiles: &profiles, tombstones: &tombstones
        )
        #expect(s3.snapshotPublished == true)
    }

    @Test("M7: Paired courseId and courseName merge with matching gap-fill")
    func testPairedCourseMerge() {
        let id = UUID()
        let cid = UUID()
        let local = PomodoroTask(id: id, semesterId: semId, title: "作业", courseId: cid, courseName: "线性代数", updatedAt: nil)
        let peer = PomodoroTask(id: id, semesterId: semId, title: "作业", courseId: nil, courseName: "线性代数", updatedAt: t1)

        let filled = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .snapshotById)
        #expect(filled.courseId == cid)
        #expect(filled.courseName == "线性代数")

        // Different course name must NOT borrow mismatched courseId
        let peerDifferent = PomodoroTask(id: id, semesterId: semId, title: "作业", courseId: nil, courseName: "大学物理", updatedAt: t1)
        let notBorrowed = SyncEngine.mergeTask(local, peer: peerDifferent, resolvedSemesterId: semId, context: .snapshotById)
        #expect(notBorrowed.courseId == nil)
        #expect(notBorrowed.courseName == "大学物理")
    }

    @Test("M8: Linked targetMinutes and estimatedPomodoros merge")
    func testTargetMinutesAndEstimatedPomodorosMerge() {
        let id = UUID()
        let local = PomodoroTask(id: id, semesterId: semId, title: "阅读", estimatedPomodoros: 4, targetMinutes: 90, updatedAt: nil)
        let peer = PomodoroTask(id: id, semesterId: semId, title: "阅读", estimatedPomodoros: 2, targetMinutes: nil, updatedAt: t1)

        let merged = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .snapshotById)
        #expect(merged.targetMinutes == 90)
        #expect(merged.estimatedPomodoros == 4)

        let localNoMin = PomodoroTask(id: id, semesterId: semId, title: "阅读", estimatedPomodoros: 5, targetMinutes: nil, updatedAt: nil)
        let mergedNoMin = SyncEngine.mergeTask(localNoMin, peer: peer, resolvedSemesterId: semId, context: .snapshotById)
        #expect(mergedNoMin.targetMinutes == nil)
        #expect(mergedNoMin.estimatedPomodoros == 5)
    }

    @Test("M9: Atomic recurrence rule group normalizes empty sets and never mixes fields")
    func testAtomicRecurrenceGroupMerge() {
        let id = UUID()
        let local = PomodoroTask(
            id: id,
            semesterId: semId,
            title: "周报",
            frequency: "weekly",
            customDaysOfWeek: [5],
            customWeeks: [1, 2, 3],
            endRepeatType: "count",
            endRepeatUntil: nil,
            endRepeatCount: 8,
            updatedAt: nil
        )
        let peer = PomodoroTask(
            id: id,
            semesterId: semId,
            title: "周报",
            frequency: "none",
            customDaysOfWeek: [],
            customWeeks: [],
            endRepeatType: "never",
            endRepeatUntil: "2026-12-31",
            endRepeatCount: nil,
            updatedAt: t1
        )

        let merged = SyncEngine.mergeTask(local, peer: peer, resolvedSemesterId: semId, context: .snapshotById)
        #expect(merged.frequency == "weekly")
        #expect(merged.customDaysOfWeek == [5])
        #expect(merged.customWeeks == [1, 2, 3])
        #expect(merged.endRepeatType == "count")
        #expect(merged.endRepeatUntil == nil)
        #expect(merged.endRepeatCount == 8)

        // When both have no recurrence, empty sets normalize to nil
        let noneA = PomodoroTask(id: id, semesterId: semId, title: "无重复", frequency: "none", customDaysOfWeek: [], customWeeks: [])
        let noneB = PomodoroTask(id: id, semesterId: semId, title: "无重复", frequency: "none", customDaysOfWeek: [], customWeeks: [])
        let mergedNone = SyncEngine.mergeTask(noneA, peer: noneB, resolvedSemesterId: semId, context: .snapshotById)
        #expect(mergedNone.customDaysOfWeek == nil)
        #expect(mergedNone.customWeeks == nil)
    }

    // MARK: - P1-B: WeekPattern & Overlapping Schedule Merge Matrix

    @Test("M10: WeekPattern custom sanitizes inputs and canonicalized compresses ranges")
    func testWeekPatternSanitizationAndCanonicalization() {
        let cleaned = WeekPattern.custom([0, -2, 3, 1, 3, 2])
        #expect(cleaned.customWeeks == [1, 2, 3])
        #expect(cleaned.startWeek == 1)
        #expect(cleaned.endWeek == 3)

        #expect(WeekPattern.canonicalized(from: [1, 2, 3, 4]) == WeekPattern(type: .all, startWeek: 1, endWeek: 4))
        #expect(WeekPattern.canonicalized(from: [1, 3, 5, 7]) == WeekPattern(type: .odd, startWeek: 1, endWeek: 7))
        #expect(WeekPattern.canonicalized(from: [2, 4, 6]) == WeekPattern(type: .even, startWeek: 2, endWeek: 6))
        #expect(WeekPattern.canonicalized(from: [5]) == .custom([5]))
        #expect(WeekPattern.canonicalized(from: [1, 3, 6]) == .custom([1, 3, 6]))
        #expect(WeekPattern.canonicalized(from: []).expandedWeeks().isEmpty)
    }

    @Test("M11: Overlapping schedule merge guards rooms, teachers, times, disjoint weeks and double-mismatch")
    func testOverlappingScheduleGuards() {
        let base = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "A101", teacher: "张老师", weekPattern: .custom([1, 2, 3]))
        let mergeableWeeks = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "a101 ", teacher: nil, weekPattern: .custom([3, 4]))
        #expect(SyncEngine.canMergeOverlappingSchedules(base, mergeableWeeks) == true)
        let merged = SyncEngine.mergedOverlappingSchedule(keeping: base, with: mergeableWeeks)
        #expect(merged.id == base.id)
        #expect(merged.weekPattern == WeekPattern(type: .all, startWeek: 1, endWeek: 4))

        // Different classroom -> do not merge
        let diffRoom = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "B202", weekPattern: .custom([3, 4]))
        #expect(SyncEngine.canMergeOverlappingSchedules(base, diffRoom) == false)

        // Different teacher -> do not merge
        let diffTeacher = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "A101", teacher: "李老师", weekPattern: .custom([3, 4]))
        #expect(SyncEngine.canMergeOverlappingSchedules(base, diffTeacher) == false)

        // Disjoint weeks (odd vs even) -> do not merge
        let disjoint = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "A101", weekPattern: .range(start: 1, end: 16, type: .even))
        let odd = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "A101", weekPattern: .range(start: 1, end: 16, type: .odd))
        #expect(SyncEngine.canMergeOverlappingSchedules(odd, disjoint) == false)

        // Neither same section range nor same week set -> do not merge
        let bothDiffer = CourseSchedule(dayOfWeek: 1, startSection: 2, endSection: 3, classroom: "A101", teacher: "张老师", weekPattern: .custom([2, 3, 4]))
        #expect(SyncEngine.canMergeOverlappingSchedules(base, bothDiffer) == false)

        // Different custom start/end time -> do not merge
        let customTime = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "A101", teacher: "张老师", weekPattern: .custom([3, 4]), customStartTime: "08:15", customEndTime: "09:50")
        #expect(SyncEngine.canMergeOverlappingSchedules(base, customTime) == false)

        // Consolidation preserves non-mergeable schedules separately
        let consolidated = SyncEngine.consolidateSchedules([base, mergeableWeeks, diffRoom])
        #expect(consolidated.count == 2)
    }

    @Test("M12: Operation UPDATE for pomodoroTask uses op.timestamp fallback")
    func testPomodoroTaskOperationUpdateUsesOpTimestamp() async throws {
        let taskId = UUID()
        let localTask = PomodoroTask(id: taskId, semesterId: semId, title: "本地任务", priority: .medium, updatedAt: t0)
        var peerTask = localTask
        peerTask.title = "远端通过op更新"
        peerTask.priority = .high
        peerTask.notes = nil
        peerTask.updatedAt = nil // force fallback to op.timestamp

        let op = SyncOperation(
            deviceId: "peer_dev",
            sequence: 1,
            timestamp: FastISODate.iso8601String(from: t2),
            entityType: "pomodoroTask",
            entityId: taskId,
            action: "UPDATE",
            payload: try JSONEncoder().encode(peerTask)
        )

        var courses: [Course] = []
        var exceptions: [ScheduleException] = []
        var semesters: [Semester] = []
        var events: [CalendarEvent] = []
        var tasks = [localTask]
        var records: [PomodoroRecord] = []
        var profiles: [TimetableProfile] = []
        var tombstones: [SyncTombstone] = []

        let engine = SyncEngine(deviceId: "local_dev", deviceName: "Local")
        engine.applyPeerOperation(
            op,
            courses: &courses,
            exceptions: &exceptions,
            semesters: &semesters,
            calendarEvents: &events,
            pomodoroTasks: &tasks,
            pomodoroRecords: &records,
            timetableProfiles: &profiles,
            tombstones: &tombstones,
            decoder: JSONDecoder()
        )
        #expect(tasks[0].title == "远端通过op更新")
        #expect(tasks[0].priority == .high)
        #expect(tasks[0].updatedAt == t2)
    }

    // MARK: - Core Latent Bug Regression Tests

    @Test("OpenFormatCourseImporter clamps startSection 0 safely without trapping")
    func testOpenFormatImporterZeroSectionSafety() throws {
        let importer = OpenFormatCourseImporter()
        let aiJSON = """
        {"courseInfos":[{"name":"零节课程","day":1,"startSection":0,"endSection":0,"weeks":[1,2]}]}
        """
        let aiResult = try importer.parse(jsonString: aiJSON, semesterId: semId)
        #expect(aiResult.courses[0].schedules[0].startSection == 1)
        #expect(aiResult.courses[0].schedules[0].endSection == 1)

        let wakeJSON = """
        {"courses":[{"name":"Wake零节","day":2,"start":0,"step":1,"weeks":[1]}]}
        """
        let wakeResult = try importer.parse(jsonString: wakeJSON, semesterId: semId)
        #expect(wakeResult.courses[0].schedules[0].startSection == 1)
        #expect(wakeResult.courses[0].schedules[0].endSection == 1)
    }

    @Test("ScheduleMutationCoordinator does not append empty custom schedule when futureWeeks is empty")
    func testScheduleMutationNoEmptyFutureWeeks() {
        let coordinator = ScheduleMutationCoordinator()
        let courseId = UUID()
        let sched = CourseSchedule(courseId: courseId, dayOfWeek: 1, startSection: 1, endSection: 2, weekPattern: .custom([1, 3, 5]))
        let course = Course(id: courseId, semesterId: semId, name: "单周实验", schedules: [sched])

        let result = coordinator.applyScheduleMutation(
            course: course,
            scheduleId: sched.id,
            scope: .thisAndFuture,
            currentWeek: 6,
            totalWeeks: 6,
            occurrenceDate: "2026-10-19",
            updatedDayOfWeek: 2,
            updatedStartSection: 3,
            updatedEndSection: 4,
            updatedClassroom: "B101"
        )
        #expect(result.updatedCourse.schedules.count == 1)
        #expect(result.updatedCourse.schedules[0].weekPattern.customWeeks == [1, 3, 5])
    }

    @Test("ICSImporter supports parameterized properties, single-pass unescape, and skips empty-week events")
    func testICSImporterParametersAndUnescape() {
        let importer = ICSImporter(timeZoneId: "Asia/Shanghai")
        let ics = """
        BEGIN:VCALENDAR
        VERSION:2.0
        BEGIN:VEVENT
        UID;X-CUSTOM=1:evt-123
        SUMMARY;LANGUAGE=zh-CN:线性代数\\,强化\\;版
        LOCATION;LANGUAGE=zh-CN:东楼\\N101室
        DESCRIPTION;LANGUAGE=zh-CN:第一行\\n字面反斜杠n:\\\\n
        DTSTART;TZID=Asia/Shanghai:20260907T080000
        DTEND;TZID=Asia/Shanghai:20260907T093500
        RRULE;X-TEST=1:FREQ=WEEKLY;COUNT=1
        END:VEVENT
        BEGIN:VEVENT
        UID:out-of-range
        SUMMARY:超范围课程
        DTSTART;TZID=Asia/Shanghai:20300907T080000
        DTEND;TZID=Asia/Shanghai:20300907T093500
        END:VEVENT
        END:VCALENDAR
        """
        let events = importer.parseICS(content: ics)
        #expect(events.count == 2)
        let first = events[0]
        #expect(first.uid == "evt-123")
        #expect(first.summary == "线性代数,强化;版")
        #expect(first.location == "东楼\n101室")
        #expect(first.description == "第一行\n字面反斜杠n:\\n")
        #expect(first.recurrenceRule == "FREQ=WEEKLY;COUNT=1")

        let semester = Semester(id: semId, name: "秋季", startDate: "2026-09-07", endDate: "2026-12-27", totalWeeks: 16)
        let courses = importer.convertToCourses(events: events, semester: semester)
        #expect(courses.count == 1)
        #expect(courses[0].name == "线性代数,强化;版")
    }

    @Test("Course UPDATE merges credit/notes/schedules and pomodoroRecord DELETE records tombstone")
    func testCourseUpdateAndPomodoroRecordDeleteOps() throws {
        let engine = SyncEngine(deviceId: "local", deviceName: "Local")
        let courseId = UUID()
        let s1 = CourseSchedule(courseId: courseId, dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "A101")
        let s2 = CourseSchedule(courseId: courseId, dayOfWeek: 3, startSection: 3, endSection: 4, classroom: "B202")
        let localCourse = Course(id: courseId, semesterId: semId, name: "编译原理", teacher: "张老师", credit: nil, notes: nil, schedules: [s1])
        let peerCourse = Course(id: courseId, semesterId: semId, name: "编译原理", teacher: "张老师", credit: 3.5, notes: "实验必修", schedules: [s2])

        let rec = PomodoroRecord(taskTitle: "写词法分析器", durationMinutes: 25)
        var courses = [localCourse]
        var exceptions: [ScheduleException] = []
        var semesters: [Semester] = []
        var events: [CalendarEvent] = []
        var tasks: [PomodoroTask] = []
        var records = [rec]
        var profiles: [TimetableProfile] = []
        var tombstones: [SyncTombstone] = []

        let updateOp = SyncOperation(
            deviceId: "peer",
            sequence: 1,
            entityType: "course",
            entityId: courseId,
            action: "UPDATE",
            payload: try JSONEncoder().encode(peerCourse)
        )
        let deleteRecOp = SyncOperation(
            deviceId: "peer",
            sequence: 2,
            entityType: "pomodoroRecord",
            entityId: rec.id,
            action: "DELETE"
        )

        let decoder = JSONDecoder()
        engine.applyPeerOperation(updateOp, courses: &courses, exceptions: &exceptions, semesters: &semesters, calendarEvents: &events, pomodoroTasks: &tasks, pomodoroRecords: &records, timetableProfiles: &profiles, tombstones: &tombstones, decoder: decoder)
        engine.applyPeerOperation(deleteRecOp, courses: &courses, exceptions: &exceptions, semesters: &semesters, calendarEvents: &events, pomodoroTasks: &tasks, pomodoroRecords: &records, timetableProfiles: &profiles, tombstones: &tombstones, decoder: decoder)

        #expect(courses[0].credit == 3.5)
        #expect(courses[0].notes == "实验必修")
        #expect(courses[0].schedules.count == 2)
        #expect(records.isEmpty)
        #expect(tombstones.contains { $0.entityId == rec.id.uuidString && $0.entityType == "pomodoroRecord" })
    }

    @Test("Peer revision read failure isolates peer and leaves cursor behind for retry")
    func testPeerRevisionFailureIsolatesAndRetries() async throws {
        let base = MockStorageProvider()
        let encoder = JSONEncoder()
        let failingPeer = SyncEngine(deviceId: "peer_fail", deviceName: "Fail Peer")
        let healthyPeer = SyncEngine(deviceId: "peer_ok", deviceName: "OK Peer")

        let cOk = Course(id: UUID(), semesterId: semId, name: "健康课程")
        var okCourses = [cOk]
        var ex1: [ScheduleException] = []
        _ = healthyPeer.recordOperation(action: "INSERT", entityType: "course", entityId: cOk.id, payload: try encoder.encode(cOk))
        _ = try await healthyPeer.executeSync(storage: base, courses: &okCourses, exceptions: &ex1)

        let cFail = Course(id: UUID(), semesterId: semId, name: "失败重试课程")
        var failCourses = [cFail]
        var ex2: [ScheduleException] = []
        _ = failingPeer.recordOperation(action: "INSERT", entityType: "course", entityId: cFail.id, payload: try encoder.encode(cFail))
        _ = try await failingPeer.executeSync(storage: base, courses: &failCourses, exceptions: &ex2)

        // Force target to rely on revision read by failing snapshot + first revision read for peer_fail
        let storage = FailOnceRevisionStorage(base: base, failingPeerId: "peer_fail")
        let target = SyncEngine(deviceId: "target", deviceName: "Target")
        var targetCourses: [Course] = []
        var targetEx: [ScheduleException] = []

        _ = try await target.executeSync(storage: storage, courses: &targetCourses, exceptions: &targetEx)
        #expect(targetCourses.contains { $0.id == cOk.id })
        #expect(!targetCourses.contains { $0.id == cFail.id })

        // Next sync retries peer_fail and succeeds
        _ = try await target.executeSync(storage: storage, courses: &targetCourses, exceptions: &targetEx)
        #expect(targetCourses.contains { $0.id == cFail.id })
    }

    @Test("S3ListBucketParser parses split metadata and paginates listObjects via NextContinuationToken")
    func testS3ListBucketParserAndPagination() async throws {
        let page1XML = """
        <ListBucketResult>
          <IsTruncated>true</IsTruncated>
          <NextContinuationToken>tok+1/==</NextContinuationToken>
          <Contents><Key>prefix/a.json</Key><Size>12</Size></Contents>
        </ListBucketResult>
        """.data(using: .utf8)!
        let parsed1 = S3ListBucketParser.parsePage(xmlData: page1XML)
        #expect(parsed1.isTruncated == true)
        #expect(parsed1.nextContinuationToken == "tok+1/==")
        #expect(parsed1.summaries == [StorageObjectSummary(key: "prefix/a.json", size: 12)])

        let page2XML = """
        <ListBucketResult>
          <IsTruncated>false</IsTruncated>
          <Contents><Key>prefix/b.json</Key><Size>34</Size></Contents>
        </ListBucketResult>
        """.data(using: .utf8)!

        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MatrixMockURLProtocol.self]
        let session = URLSession(configuration: cfg)
        MatrixMockURLProtocol.requestHandler = { request in
            let urlStr = request.url?.absoluteString ?? ""
            let body = urlStr.contains("continuation-token=") ? page2XML : page1XML
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, body)
        }
        let s3 = S3StorageProvider(
            config: .init(endpoint: "https://s3.example.com", region: "us-east-1", bucket: "bkt", accessKey: "ak", secretKey: "sk", pathPrefix: "prefix/"),
            session: session
        )
        let listed = try await s3.listObjects(prefix: "prefix/")
        #expect(listed.map(\.key) == ["prefix/a.json", "prefix/b.json"])
        #expect(listed.map(\.size) == [12, 34])
    }

    @Test("WebDAV collection regex ignores directory tags without dropping files named collection")
    func testWebDAVCollectionRegexAccuracy() async throws {
        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <D:multistatus xmlns:D="DAV:">
          <D:response>
            <D:href>/dav/ClassFlow/dir1/</D:href>
            <D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat>
          </D:response>
          <D:response>
            <D:href>/dav/ClassFlow/dir2/</D:href>
            <D:propstat><D:prop><D:resourcetype><collection></collection></D:resourcetype></D:prop></D:propstat>
          </D:response>
          <D:response>
            <D:href>/dav/ClassFlow/my_collection.json</D:href>
            <D:propstat><D:prop><D:getcontentlength>42</D:getcontentlength><D:getetag>"collection-1"</D:getetag></D:prop></D:propstat>
          </D:response>
        </D:multistatus>
        """.data(using: .utf8)!

        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MatrixMockURLProtocol.self]
        let session = URLSession(configuration: cfg)
        MatrixMockURLProtocol.requestHandler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 207, httpVersion: nil, headerFields: nil)!, xml)
        }
        let webdav = WebDAVStorageProvider(
            config: .init(serverURL: "https://dav.example.com/dav/", username: "u", password: "p", pathPrefix: "ClassFlow/"),
            session: session
        )
        let objects = try await webdav.listObjects(prefix: "ClassFlow/")
        #expect(objects.map(\.key) == ["my_collection.json"])
    }

    @Test("S3SignatureV4 encodes path segments with encodeSlash false")
    func testS3SignatureV4CanonicalURIEncoding() {
        let signer = S3SignatureV4(accessKey: "AK", secretKey: "SK", region: "us-east-1", service: "s3")
        let fixedDate = Date(timeIntervalSince1970: 1_760_400_000)
        let decodedURL = URL(string: "https://s3.example.com/bucket/a%20b/file.json")!
        let sig1 = signer.signRequest(method: "GET", url: decodedURL, headers: ["host": "s3.example.com"], payload: nil, requestDate: fixedDate)
        let preEncodedURL = URL(string: "https://s3.example.com/bucket/a%2520b/file.json")!
        let sig2 = signer.signRequest(method: "GET", url: preEncodedURL, headers: ["host": "s3.example.com"], payload: nil, requestDate: fixedDate)
        #expect(sig1.authorizationHeader != sig2.authorizationHeader)
        #expect(sig1.authorizationHeader.contains("AWS4-HMAC-SHA256"))
    }

    @Test("TaskRecurrence trims blank startDate and parses datetime prefixes")
    func testTaskRecurrenceTrimAndPrefixParsing() throws {
        let semester = Semester(name: "Fall", startDate: "2026-10-19", endDate: "2027-02-01", totalWeeks: 16, isCurrent: true)
        let task = PomodoroTask(
            title: "每日打卡",
            startDate: "   ",
            dueDate: "2026-10-23 18:30",
            frequency: "daily"
        )
        let next = try #require(TaskRecurrence.next(after: task, semester: semester))
        #expect(next.startDate == "2026-10-24")
        #expect(next.dueDate == "2026-10-24 18:30")

        let taskWithDateTimeStart = PomodoroTask(
            title: "每周复盘",
            startDate: "2026-10-23 09:00",
            dueDate: "2026-10-23 11:00",
            frequency: "weekly"
        )
        let nextWeekly = try #require(TaskRecurrence.next(after: taskWithDateTimeStart, semester: semester))
        #expect(nextWeekly.startDate == "2026-10-30")
        #expect(nextWeekly.dueDate == "2026-10-30 11:00")
    }
}

// MARK: - Test Doubles

private final class FailOnceRevisionStorage: StorageProvider, @unchecked Sendable {
    private let base: MockStorageProvider
    private let failingPeerId: String
    private let lock = NSLock()
    private var didFailRevision = false

    init(base: MockStorageProvider, failingPeerId: String) {
        self.base = base
        self.failingPeerId = failingPeerId
    }

    nonisolated func validateConfiguration() -> ConfigurationValidationResult { .valid }
    func testConnection() async throws -> ConnectionHealth { try await base.testConnection() }

    func readObject(path: String) async throws -> Data {
        if path.contains("devices/\(failingPeerId)/snapshots/") {
            throw NSError(domain: "FailOnceRevisionStorage", code: 404)
        }
        if path.contains("devices/\(failingPeerId)/revisions/") {
            let shouldFail = lock.withLock { () -> Bool in
                guard !didFailRevision else { return false }
                didFailRevision = true
                return true
            }
            if shouldFail {
                throw NSError(domain: "FailOnceRevisionStorage", code: 503)
            }
        }
        return try await base.readObject(path: path)
    }

    func writeObject(path: String, data: Data, metadata: [String: String]?) async throws {
        try await base.writeObject(path: path, data: data, metadata: metadata)
    }
    func deleteObject(path: String) async throws { try await base.deleteObject(path: path) }
    func listObjects(prefix: String) async throws -> [StorageObjectSummary] { try await base.listObjects(prefix: prefix) }
    func getObjectMetadata(path: String) async throws -> StorageObjectMetadata { try await base.getObjectMetadata(path: path) }
}

private final class MatrixMockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: NSError(domain: "MatrixMockURLProtocol", code: 500))
            return
        }
        do {
            let (resp, data) = try handler(request)
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}
