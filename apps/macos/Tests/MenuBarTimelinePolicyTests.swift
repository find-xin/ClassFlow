import Foundation
import Testing
@testable import ClassFlow
@testable import ClassFlowCore

@Suite("MenuBarTimelinePolicy materialization & partition tests")
struct MenuBarTimelinePolicyTests {

    private func makeTestCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return cal
    }

    @Test("materializeDay + partition produces identical snapshot to build across minute boundaries")
    func materializeAndPartitionMatchesBuild() throws {
        let cal = makeTestCalendar()
        let semId = UUID()
        let semester = Semester(
            id: semId,
            name: "2026 秋季学期",
            startDate: "2026-10-19",
            endDate: "2027-02-07",
            totalWeeks: 16,
            sections: Semester.standardDefaultSections
        )

        var course = Course(semesterId: semId, name: "编译原理", teacher: "李教授", credit: 3.0, color: "#5B7FB5")
        course.schedules = [
            CourseSchedule(
                courseId: course.id,
                dayOfWeek: 1,
                startSection: 1,
                endSection: 2,
                classroom: "一教 101",
                weekPattern: .all
            ),
            CourseSchedule(
                courseId: course.id,
                dayOfWeek: 1,
                startSection: 5,
                endSection: 6,
                classroom: "实验楼 202",
                weekPattern: .all
            )
        ]

        let allDay = CalendarEvent(
            semesterId: semId,
            title: "实验周启动",
            startTime: "2026-10-19T00:00:00+08:00",
            endTime: "2026-10-19T23:59:00+08:00",
            isAllDay: true,
            frequency: "none",
            startDate: "2026-10-19",
            endDate: "2026-10-19"
        )

        let anchorDate = try #require(cal.date(from: DateComponents(year: 2026, month: 10, day: 19, hour: 7, minute: 0)))
        let materialized = MenuBarTimelinePolicy.materializeDay(
            semester: semester,
            courses: [course],
            events: [allDay],
            exceptions: [],
            allSemesters: [semester],
            date: anchorDate,
            calendar: cal
        )

        #expect(materialized.entries.count == 2)
        #expect(materialized.allDayItems.count == 1)

        // Probe before first class, mid first class, between classes, and after last class
        for (hour, minute) in [(7, 45), (8, 50), (12, 0), (14, 15), (22, 30)] {
            let probe = try #require(cal.date(from: DateComponents(year: 2026, month: 10, day: 19, hour: hour, minute: minute)))
            let direct = MenuBarTimelinePolicy.build(
                semester: semester,
                courses: [course],
                events: [allDay],
                exceptions: [],
                allSemesters: [semester],
                now: probe,
                calendar: cal
            )
            let partitioned = MenuBarTimelinePolicy.partition(materialized, at: probe, calendar: cal)
            #expect(partitioned == direct)
        }
    }
}
