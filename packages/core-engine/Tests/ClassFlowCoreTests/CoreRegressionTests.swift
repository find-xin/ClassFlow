import Foundation
import Testing
@testable import ClassFlowCore

@Suite("CoreRegressionTests")
struct CoreRegressionTests {
    @Test("Decoding clamps zero semester weeks and malformed schedule ranges")
    func decodedSemesterAndScheduleAreSanitized() throws {
        let semesterJSON = #"{"id":"11111111-1111-1111-1111-111111111111","name":"Bad","startDate":"2026-09-01","endDate":"2027-01-01","totalWeeks":0,"isCurrent":true}"#.data(using: .utf8)!
        let semester = try JSONDecoder().decode(Semester.self, from: semesterJSON)
        #expect(semester.totalWeeks == 1)
        #expect(Semester(name: "Zero", startDate: "2026-09-01", endDate: "2027-01-01", totalWeeks: 0).totalWeeks == 1)

        let scheduleJSON = #"{"id":"22222222-2222-2222-2222-222222222222","courseId":"33333333-3333-3333-3333-333333333333","dayOfWeek":0,"startSection":0,"endSection":0,"weekPattern":{"type":"all","startWeek":0,"endWeek":0}}"#.data(using: .utf8)!
        let schedule = try JSONDecoder().decode(CourseSchedule.self, from: scheduleJSON)
        #expect(schedule.dayOfWeek == 1)
        #expect(schedule.startSection == 1)
        #expect(schedule.endSection == 1)
        #expect(schedule.weekPattern.startWeek == 1)
        #expect(schedule.weekPattern.endWeek == 1)

        // Exporting a clamped semester with no schedules must not trap.
        let exporter = ICSExporter(timeZoneId: "Asia/Shanghai")
        let ics = try exporter.exportToICS(semester: semester, courses: [], exceptions: [])
        #expect(ics.contains("BEGIN:VCALENDAR"))
    }

    @Test("ICS export omits ghost course occurrences outside configured weeks")
    func icsExportSkipsInactiveWeeks() throws {
        let semester = Semester(
            name: "Fall",
            startDate: "2026-09-07",
            endDate: "2027-01-03",
            totalWeeks: 16,
            isCurrent: true,
            timeZone: "America/New_York"
        )
        let course = Course(
            semesterId: semester.id,
            name: "前半学期课程",
            schedules: [
                CourseSchedule(
                    dayOfWeek: 1,
                    startSection: 1,
                    endSection: 2,
                    weekPattern: .range(start: 1, end: 8)
                )
            ]
        )
        let ics = try ICSExporter(timeZoneId: semester.timeZone).exportToICS(
            semester: semester,
            courses: [course],
            exceptions: []
        )
        let eventCount = ics.components(separatedBy: "BEGIN:VEVENT").count - 1
        #expect(eventCount == 8)
        #expect(!ics.contains("20261102T080000")) // week 9 Monday must not appear
        #expect(ics.contains("TZOFFSETTO:-0400"))
        #expect(ics.contains("TZOFFSETTO:-0500"))
        #expect(!ics.contains("TZOFFSETTO:+0800"))
    }

    @Test("Recurrence aliases normalize no-repeat, workday and until_date")
    func recurrenceAliasesNormalized() throws {
        let semester = Semester(
            name: "Fall",
            startDate: "2026-10-19",
            endDate: "2027-02-01",
            totalWeeks: 16,
            isCurrent: true
        )
        let nonRepeating = PomodoroTask(
            title: "一次性任务",
            dueDate: "2026-10-19 18:00",
            frequency: "不重复"
        )
        #expect(TaskRecurrence.next(after: nonRepeating, semester: semester) == nil)

        let workdayTask = PomodoroTask(
            title: "工作日任务",
            startDate: "2026-10-23", // Friday
            dueDate: "2026-10-23 18:00",
            frequency: "workday",
            endRepeatType: "until_date",
            endRepeatUntil: "2026-10-27"
        )
        let next = try #require(TaskRecurrence.next(after: workdayTask, semester: semester))
        #expect(next.startDate == "2026-10-26") // Monday
        #expect(next.dueDate?.hasPrefix("2026-10-26") == true)

        let afterMonday = PomodoroTask(
            title: "工作日任务",
            startDate: "2026-10-26",
            frequency: "workday",
            endRepeatType: "until_date",
            endRepeatUntil: "2026-10-27"
        )
        let tuesday = try #require(TaskRecurrence.next(after: afterMonday, semester: semester))
        #expect(tuesday.startDate == "2026-10-27")
        let afterTuesday = PomodoroTask(
            title: "工作日任务",
            startDate: "2026-10-27",
            frequency: "workday",
            endRepeatType: "until_date",
            endRepeatUntil: "2026-10-27"
        )
        #expect(TaskRecurrence.next(after: afterTuesday, semester: semester) == nil)
    }

    @Test("Same-UUID peer schedule edits replace the local schedule")
    func syncMergesScheduleIdentityBeforeOverlapHeuristic() async throws {
        let storage = MockStorageProvider()
        let courseId = UUID()
        let scheduleId = UUID()
        let semesterId = UUID()

        // Device B publishes first with the moved same-UUID schedule.
        let movedSchedule = CourseSchedule(
            id: scheduleId,
            courseId: courseId,
            dayOfWeek: 2,
            startSection: 3,
            endSection: 4
        )
        let peerCourse = Course(id: courseId, semesterId: semesterId, name: "数据结构", schedules: [movedSchedule])
        let engineB = SyncEngine(deviceId: "dev_mac_b", deviceName: "Mac B")
        var coursesB = [peerCourse]
        var exceptionsB: [ScheduleException] = []
        _ = try await engineB.executeSync(storage: storage, courses: &coursesB, exceptions: &exceptionsB)

        // Device A still has the old Monday schedule locally, then syncs and ingests B's snapshot.
        let localSchedule = CourseSchedule(
            id: scheduleId,
            courseId: courseId,
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2
        )
        let localCourse = Course(id: courseId, semesterId: semesterId, name: "数据结构", schedules: [localSchedule])
        let engineA = SyncEngine(deviceId: "dev_mac_a", deviceName: "Mac A")
        var coursesA = [localCourse]
        var exceptionsA: [ScheduleException] = []
        _ = engineA.recordOperation(
            action: "INSERT",
            entityType: "course",
            entityId: courseId,
            payload: try JSONEncoder().encode(localCourse)
        )
        _ = try await engineA.executeSync(storage: storage, courses: &coursesA, exceptions: &exceptionsA)
        let merged = try #require(coursesA.first?.schedules.first)
        #expect(coursesA.first?.schedules.count == 1)
        #expect(merged.id == scheduleId)
        #expect(merged.dayOfWeek == 2)
        #expect(merged.startSection == 3)
        #expect(merged.endSection == 4)
    }
}
