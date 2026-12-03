import Foundation
import Testing
@testable import ClassFlow
import ClassFlowCore

@Suite("MenuBarTimelinePolicy")
struct MenuBarTimelinePolicyTests {
    private func makeDate(_ value: String) -> Date {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df.date(from: value)!
    }

    private var shanghaiCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    @Test("Projects real today, suppresses overlapping calendar events under active courses, sorts chronologically, and partitions now/next/later/completed")
    func buildPartitionsAndFormatsCleanly() {
        let semId = UUID()
        let semester = Semester(
            id: semId,
            name: "大四上学期",
            startDate: "2026-09-01",
            endDate: "2027-01-20",
            totalWeeks: 25,
            sections: [
                SectionTime(section: 1, startTime: "08:30", endTime: "09:15"),
                SectionTime(section: 2, startTime: "09:20", endTime: "10:05"),
                SectionTime(section: 3, startTime: "10:15", endTime: "11:00"),
                SectionTime(section: 4, startTime: "11:05", endTime: "11:50"),
                SectionTime(section: 5, startTime: "14:30", endTime: "15:15"),
            ]
        )

        // Today is Thursday 2026-12-03 (Week 14, dayOfWeek 4) at 10:30
        let now = makeDate("2026-12-03 10:30")

        let courseId = UUID()
        let activeCourse = Course(
            id: courseId,
            semesterId: semId,
            name: "程序分析与安全",
            color: "#56A3A6",
            schedules: [
                CourseSchedule(
                    courseId: courseId,
                    dayOfWeek: 4,
                    startSection: 3,
                    endSection: 4,
                    classroom: "A415",
                    teacher: "文刚",
                    weekPattern: .custom([13, 14, 15])
                )
            ]
        )

        let inactiveCourseId = UUID()
        let nonCurrentWeekCourse = Course(
            id: inactiveCourseId,
            semesterId: semId,
            name: "非本周课程",
            color: "#5B7FB5",
            schedules: [
                CourseSchedule(
                    courseId: inactiveCourseId,
                    dayOfWeek: 4,
                    startSection: 5,
                    endSection: 5,
                    classroom: "B101",
                    weekPattern: .custom([1, 2])
                )
            ]
        )

        let breakfast = CalendarEvent(
            semesterId: semId,
            title: "起床与早餐",
            startTime: "2026-12-03T08:00:00",
            endTime: "2026-12-03T08:30:00",
            timeMode: "time",
            frequency: "daily",
            startDate: "2026-10-15"
        )
        let morningResearch = CalendarEvent(
            semesterId: semId,
            title: "科研深度工作 A",
            startTime: "2026-12-03T09:00:00",
            endTime: "2026-12-03T11:30:00",
            timeMode: "time",
            frequency: "daily",
            startDate: "2026-10-15"
        )
        let lunch = CalendarEvent(
            semesterId: semId,
            title: "午餐与午休",
            startTime: "2026-12-03T11:55:00",
            endTime: "2026-12-03T13:00:00",
            timeMode: "time",
            frequency: "daily",
            startDate: "2026-10-15"
        )
        let techStudy = CalendarEvent(
            semesterId: semId,
            title: "技术学习与实践",
            startTime: "2026-12-03T13:00:00",
            endTime: "2026-12-03T15:00:00",
            timeMode: "time",
            frequency: "daily",
            startDate: "2026-10-15"
        )
        let dinner = CalendarEvent(
            semesterId: semId,
            title: "晚餐",
            startTime: "2026-12-03T17:30:00",
            endTime: "2026-12-03T18:00:00",
            timeMode: "time",
            frequency: "daily",
            startDate: "2026-10-15"
        )
        let allDay = CalendarEvent(
            semesterId: semId,
            title: "论文提交截止",
            startTime: "2026-12-03T00:00:00",
            endTime: "2026-12-03T23:59:00",
            isAllDay: true,
            frequency: "none",
            startDate: "2026-12-03",
            endDate: "2026-12-03"
        )

        let snapshot = MenuBarTimelinePolicy.build(
            semester: semester,
            courses: [activeCourse, nonCurrentWeekCourse],
            events: [dinner, breakfast, techStudy, lunch, morningResearch, allDay],
            exceptions: [],
            allSemesters: [semester],
            now: now,
            calendar: shanghaiCalendar
        )

        #expect(snapshot.todayDateString == "2026-12-03")
        #expect(snapshot.currentWeek == 14)
        #expect(snapshot.allDayItems.map(\.title) == ["论文提交截止"])

        // 1. Overlapping morningResearch (09:00-11:30) MUST be hidden by activeCourse (10:15-11:50)
        // 2. Non-current week course MUST NOT appear in today's menu bar
        let allTimedTitles = (snapshot.completed + [snapshot.ongoing].compactMap { $0 } + [snapshot.next].compactMap { $0 } + snapshot.later).map(\.item.title)
        #expect(!allTimedTitles.contains("科研深度工作 A"))
        #expect(!allTimedTitles.contains("非本周课程"))

        // 3. Partitioning at 10:30:
        #expect(snapshot.completed.map(\.item.title) == ["起床与早餐"])
        #expect(snapshot.completed.first?.subtitleText == "") // no trailing dot, no fake sections for clock-time event

        #expect(snapshot.ongoing?.item.title == "程序分析与安全")
        #expect(snapshot.ongoing?.timeRangeText == "10:15–11:50")
        #expect(snapshot.ongoing?.subtitleText == "第 3–4 节 · A415")
        #expect(snapshot.ongoing?.remainingMinutes(at: 10 * 60 + 30) == 80)

        #expect(snapshot.next?.item.title == "午餐与午休")
        #expect(snapshot.later.map(\.item.title) == ["技术学习与实践", "晚餐"])
    }

    @Test("Formats single-section courses without duplicate section range and handles empty/finished states")
    func singleSectionFormattingAndDuration() {
        #expect(MenuBarTimelinePolicy.formatDuration(45) == "45 分钟")
        #expect(MenuBarTimelinePolicy.formatDuration(60) == "1 小时")
        #expect(MenuBarTimelinePolicy.formatDuration(85) == "1 小时 25 分钟")

        let semId = UUID()
        let semester = Semester(
            id: semId,
            name: "秋季",
            startDate: "2026-09-01",
            endDate: "2027-01-20",
            totalWeeks: 20,
            sections: [SectionTime(section: 5, startTime: "14:30", endTime: "15:15")]
        )
        let course = Course(
            semesterId: semId,
            name: "实验课",
            schedules: [
                CourseSchedule(courseId: UUID(), dayOfWeek: 4, startSection: 5, endSection: 5, classroom: nil, weekPattern: .range(start: 1, end: 20))
            ]
        )
        let snapshot = MenuBarTimelinePolicy.build(
            semester: semester,
            courses: [course],
            events: [],
            exceptions: [],
            allSemesters: [semester],
            now: makeDate("2026-12-03 14:40"),
            calendar: shanghaiCalendar
        )

        #expect(snapshot.ongoing?.item.title == "实验课")
        #expect(snapshot.ongoing?.subtitleText == "第 5 节")
    }

    @Test("AppState caches menuBarSnapshot per minute and invalidates immediately on data mutations")
    @MainActor
    func appStateMenuBarSnapshotCacheAndInvalidation() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("cf-menubar-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let db = LocalDatabase(customURL: tempDir.appendingPathComponent("db.json"))
        let state = AppState(database: db, notificationService: MockNotificationService())
        let sem = Semester(
            name: "秋季",
            startDate: "2026-09-01",
            endDate: "2027-01-20",
            totalWeeks: 20,
            isCurrent: true,
            sections: [SectionTime(section: 1, startTime: "08:30", endTime: "09:15")]
        )
        state.semesters = [sem]
        state.currentSemesterId = sem.id
        state.invalidateOccurrencesCache()

        let now = makeDate("2026-12-03 08:40")
        let initial = state.menuBarSnapshot(at: now)
        #expect(initial.ongoing == nil)

        // Same minute hits cache
        let sameMinuteLater = now.addingTimeInterval(20)
        #expect(state.menuBarSnapshot(at: sameMinuteLater).completed.count == initial.completed.count)

        // Adding a live event invalidates cache immediately even within the same minute
        let ev = CalendarEvent(
            semesterId: sem.id,
            title: "晨会",
            startTime: "2026-12-03T08:30:00",
            endTime: "2026-12-03T09:15:00",
            timeMode: "time",
            frequency: "none",
            startDate: "2026-12-03",
            endDate: "2026-12-03"
        )
        state.addCalendarEvent(ev)
        let afterAdd = state.menuBarSnapshot(at: now)
        #expect(afterAdd.ongoing?.item.title == "晨会")
    }
}
