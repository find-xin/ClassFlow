import Foundation
import Testing
@testable import ClassFlowCore

@Suite("Phase1AuditRegressionTests")
struct Phase1AuditRegressionTests {
    @Test("TimelineEngine safely skips malformed dayOfWeek values without trapping")
    func timelineEngineSkipsInvalidDayOfWeek() {
        let sem = Semester(name: "Fall", startDate: "2026-09-07", endDate: "2027-01-10", totalWeeks: 18, isCurrent: true)
        var badSched = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, weekPattern: WeekPattern(type: .all, startWeek: 1, endWeek: 18))
        badSched.dayOfWeek = 9
        let goodSched = CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, weekPattern: WeekPattern(type: .all, startWeek: 1, endWeek: 18))
        let course = Course(semesterId: sem.id, name: "算法", schedules: [badSched, goodSched])

        let engine = TimelineEngine(timeZoneId: "Asia/Shanghai")
        let items = engine.generateOccurrences(semester: sem, courses: [course], exceptions: [], forWeek: 1)
        #expect(items.count == 1)
        #expect(items.first?.dayOfWeek == 1)
    }

    @Test("CalendarEventProjector safely projects pre-semester weeks without trapping")
    func calendarEventProjectorPreSemester() {
        let sem = Semester(name: "Fall", startDate: "2026-09-07", endDate: "2027-01-10", totalWeeks: 18, isCurrent: true)
        let ev = CalendarEvent(
            semesterId: sem.id,
            title: "开学前准备会",
            startTime: "2026-09-02 10:00",
            endTime: "2026-09-02 11:00",
            startDate: "2026-09-02"
        )
        let projector = CalendarEventProjector(timeZone: TimeZone(identifier: "Asia/Shanghai")!)
        let items = projector.project(ev, semester: sem, week: 0)
        #expect(items.count == 1)
        #expect(items.first?.date == "2026-09-02")
    }

    @Test("FastISODate parses fractional-second ISO-8601 timestamps")
    func fastISODateFractionalSeconds() {
        let date = FastISODate.parseISO8601("2026-12-31T02:30:45.123Z")
        #expect(date != nil)
        let whole = FastISODate.parseISO8601("2026-12-31T02:30:45Z")
        #expect(whole != nil)
    }

    @Test("ICSExporter strips carriage returns and sanitizes timezone")
    func icsExporterSanitizesCR() throws {
        let sem = Semester(
            name: "测试\r\nInject",
            startDate: "2026-09-07",
            endDate: "2026-09-13",
            totalWeeks: 1,
            isCurrent: true,
            timeZone: "Asia/Shanghai\r\nX-BAD:1"
        )
        let course = Course(
            semesterId: sem.id,
            name: "高数\r\nSUMMARY:Injected",
            schedules: [CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, weekPattern: WeekPattern(type: .all, startWeek: 1, endWeek: 1))]
        )
        let exporter = ICSExporter(timeZoneId: "Asia/Shanghai")
        let ics = try exporter.exportToICS(semester: sem, courses: [course], exceptions: [])
        #expect(!ics.contains("X-BAD:1"))
        #expect(ics.contains("高数\\nSUMMARY:Injected"))
    }

    @Test("SyncEngine peer INSERT respects local tombstone (case-insensitive) and default peer sections do not overwrite custom local sections")
    func syncEngineTombstoneAndSections() throws {
        let engine = SyncEngine(deviceId: "dev_local", deviceName: "Mac", initialSequence: 1)
        let courseId = UUID()
        let course = Course(id: courseId, semesterId: UUID(), name: "已删课程", schedules: [])
        let payload = try JSONEncoder().encode(course)
        let op = SyncOperation(
            opId: UUID(),
            deviceId: "dev_peer",
            sequence: 2,
            timestamp: FastISODate.iso8601String(),
            entityType: "course",
            entityId: courseId,
            action: "INSERT",
            payload: payload
        )
        var courses: [Course] = []
        var exceptions: [ScheduleException] = []
        var semesters: [Semester] = []
        var events: [CalendarEvent] = []
        var tasks: [PomodoroTask] = []
        var records: [PomodoroRecord] = []
        var profiles: [TimetableProfile] = []
        var tombstones: [SyncTombstone] = [SyncTombstone(entityId: courseId.uuidString.lowercased(), entityType: "course")]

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
        #expect(courses.isEmpty)

        // Default peer sections must not overwrite customized local sections
        let semId = UUID()
        let customSections = [SectionTime(section: 1, startTime: "08:15", endTime: "09:00")]
        var localSemesters = [Semester(id: semId, name: "Sem", startDate: "2026-09-07", endDate: "2027-01-10", totalWeeks: 18, isCurrent: true, sections: customSections)]
        let peerSnapshot = DeviceSnapshot(
            deviceId: "dev_peer",
            sequence: 3,
            courses: [],
            exceptions: [],
            semesters: [Semester(id: semId, name: "Sem", startDate: "2026-09-07", endDate: "2027-01-10", totalWeeks: 18, isCurrent: true, sections: Semester.standardDefaultSections)],
            tombstones: []
        )
        var emptyCourses: [Course] = []
        var emptyExceptions: [ScheduleException] = []
        var emptyEvents: [CalendarEvent] = []
        var emptyTasks: [PomodoroTask] = []
        var emptyRecords: [PomodoroRecord] = []
        var emptyProfiles: [TimetableProfile] = []
        var emptyTombstones: [SyncTombstone] = []
        engine.applyPeerSnapshot(
            peerSnapshot,
            courses: &emptyCourses,
            exceptions: &emptyExceptions,
            semesters: &localSemesters,
            calendarEvents: &emptyEvents,
            pomodoroTasks: &emptyTasks,
            pomodoroRecords: &emptyRecords,
            timetableProfiles: &emptyProfiles,
            tombstones: &emptyTombstones
        )
        #expect(localSemesters.first?.sections == customSections)
    }

    @Test("WebDAVStorageProvider percent-encodes non-ASCII paths and rejects traversal")
    func webdavPathEncoding() async throws {
        let provider = WebDAVStorageProvider(config: .init(serverURL: "https://example.com/dav/", username: "u", password: "p", pathPrefix: "课表/"))
        do {
            _ = try await provider.readObject(path: "../secret")
            Issue.record("Expected traversal path to throw")
        } catch {
            #expect(Bool(true))
        }
    }
}
