import Foundation
import Testing
import ClassFlowCore
@testable import ClassFlow

@Suite("CourseEventConflictResolverTests")
struct CourseEventConflictResolverTests {
    private func makeFormatter() -> DateFormatter {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df
    }

    private func makeCourse(
        id: String = "course_occ_math",
        date: String = "2026-10-19",
        startTime: String? = "08:00",
        endTime: String? = "09:35",
        startSection: Int = 1,
        endSection: Int = 2,
        isCurrentWeek: Bool = true,
        status: TimelineItem.OccurrenceStatus = .normal
    ) -> TimelineItem {
        TimelineItem(
            id: id,
            sourceType: .course,
            title: "高等数学",
            date: date,
            dayOfWeek: 1,
            startSection: startSection,
            endSection: endSection,
            startTime: startTime,
            endTime: endTime,
            weekNumber: 1,
            isCurrentWeek: isCurrentWeek,
            status: status
        )
    }

    private func makeEventOccurrence(
        id: String = "event_occ_conflict",
        title: String = "冲突日程",
        date: String = "2026-10-19",
        startTime: String = "08:30",
        endTime: String = "09:00",
        startSection: Int = 1,
        endSection: Int = 1,
        isAllDay: Bool = false
    ) -> TimelineItem {
        TimelineItem(
            id: id,
            sourceType: .calendarEvent,
            title: title,
            date: date,
            dayOfWeek: 1,
            startSection: startSection,
            endSection: endSection,
            startTime: startTime,
            endTime: endTime,
            weekNumber: 1,
            isAllDay: isAllDay
        )
    }

    private func makeEvent(
        semesterId: UUID,
        id: String = "event_conflict",
        title: String = "冲突日程",
        startTime: String = "2026-10-19 08:30",
        endTime: String = "2026-10-19 09:00",
        isAllDay: Bool = false,
        alertMinutesBefore: Int? = 15
    ) -> CalendarEvent {
        CalendarEvent(
            semesterId: semesterId,
            title: title,
            startTime: startTime,
            endTime: endTime,
            isAllDay: isAllDay,
            location: nil,
            alertMinutesBefore: alertMinutesBefore,
            frequency: "none",
            startDate: String(startTime.prefix(10))
        )
    }

    @Test("Timed events yield only to same-day current-week course occurrences")
    func resolverSuppressesOnlyOverlappingCurrentWeekCourses() {
        let course = makeCourse()
        let conflict = makeEventOccurrence()
        let adjacent = makeEventOccurrence(id: "event_occ_adjacent", startTime: "09:35", endTime: "10:00")
        let otherDay = makeEventOccurrence(id: "event_occ_other_day", date: "2026-10-20")
        let allDay = makeEventOccurrence(
            id: "event_occ_all_day",
            startTime: "00:00",
            endTime: "23:59",
            isAllDay: true
        )

        let kept = CourseEventConflictResolver.suppressingEventOccurrences(
            [conflict, adjacent, otherDay, allDay],
            courseOccurrences: [course]
        )
        #expect(kept.map(\.id) == [adjacent.id, otherDay.id, allDay.id])

        let nonCurrentCourse = makeCourse(isCurrentWeek: false)
        #expect(!CourseEventConflictResolver.isSuppressed(event: conflict, courseOccurrences: [nonCurrentCourse]))

        let cancelledCourse = makeCourse(status: .cancelled)
        #expect(!CourseEventConflictResolver.isSuppressed(event: conflict, courseOccurrences: [cancelledCourse]))
    }

    @Test("Section-only courses suppress overlapping timed events through the section timetable")
    func resolverUsesSectionFallback() {
        let sectionCourse = makeCourse(startTime: nil, endTime: nil, startSection: 1, endSection: 2)
        let sections = [
            SectionTime(section: 1, startTime: "08:00", endTime: "08:45"),
            SectionTime(section: 2, startTime: "08:55", endTime: "09:40")
        ]
        let inside = makeEventOccurrence(id: "event_occ_inside", startTime: "08:10", endTime: "08:40")
        let after = makeEventOccurrence(id: "event_occ_after", startTime: "09:45", endTime: "10:15")

        let kept = CourseEventConflictResolver.suppressingEventOccurrences(
            [inside, after],
            courseOccurrences: [sectionCourse],
            sections: sections
        )
        #expect(kept.map(\.id) == [after.id])
    }

    @Test("Calendar alert planning drops conflicting events while keeping courses and free slots")
    func calendarAlertPlanDropsConflictingEvents() throws {
        let df = makeFormatter()
        let now = try #require(df.date(from: "2026-10-19 07:00"))
        let semester = Semester(
            name: "Fall",
            startDate: "2026-10-19",
            endDate: "2027-02-07",
            totalWeeks: 16,
            isCurrent: true
        )
        let course = makeCourse()
        let conflicting = makeEvent(semesterId: semester.id, title: "冲突日程")
        let freeSlot = makeEvent(
            semesterId: semester.id,
            title: "空闲日程",
            startTime: "2026-10-19 10:00",
            endTime: "2026-10-19 11:00"
        )
        let allDay = makeEvent(
            semesterId: semester.id,
            title: "全天日程",
            startTime: "2026-10-19 00:00",
            endTime: "2026-10-19 23:59",
            isAllDay: true
        )

        let withoutCourse = CalendarAlertPlan.make(
            events: [conflicting, freeSlot, allDay],
            semesters: [semester],
            exceptions: [],
            now: now
        )
        #expect(withoutCourse.count == 3)

        let filtered = CalendarAlertPlan.make(
            events: [conflicting, freeSlot, allDay],
            semesters: [semester],
            exceptions: [],
            courseOccurrences: [course],
            now: now
        )
        #expect(filtered.count == 2)
        #expect(filtered.map(\.title).sorted() == ["全天日程", "空闲日程"])

        // The course reminder itself remains eligible and is scheduled independently.
        let courseAlerts = CourseNotificationPlan.alerts(
            occurrences: [course],
            offsetMinutes: 15,
            now: now
        )
        #expect(courseAlerts.count == 1)
        #expect(courseAlerts[0].category == .course)
    }

    @Test("Daily briefing counts exclude events suppressed by course conflicts")
    func unifiedBriefingExcludesConflictingEvents() throws {
        let df = makeFormatter()
        let now = try #require(df.date(from: "2026-10-19 07:00"))
        let semester = Semester(
            name: "Fall",
            startDate: "2026-10-19",
            endDate: "2027-02-07",
            totalWeeks: 16,
            isCurrent: true
        )
        let course = makeCourse()
        let conflicting = makeEvent(semesterId: semester.id, title: "冲突日程")
        let freeSlot = makeEvent(
            semesterId: semester.id,
            title: "空闲日程",
            startTime: "2026-10-19 10:00",
            endTime: "2026-10-19 11:00"
        )

        let briefings = CourseNotificationPlan.unifiedBriefings(
            courseOccurrences: [course],
            events: [conflicting, freeSlot],
            tasks: [],
            semesters: [semester],
            exceptions: [],
            hour: 8,
            minute: 0,
            now: now
        )
        let today = try #require(briefings.first)
        #expect(today.subtitle?.contains("1 节课") == true)
        #expect(today.subtitle?.contains("1 个日程") == true)
        #expect(today.subtitle?.contains("2 个日程") == false)
    }
}
