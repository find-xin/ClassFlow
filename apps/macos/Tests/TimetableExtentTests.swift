import Foundation
import Testing
import ClassFlowCore
@testable import ClassFlow

struct TimetableExtentTests {
    @Test("Late-night cards fit within the scrollable section bounds")
    @MainActor func lateNightExtent() throws {
        for end in ["23:40", "23:59", "24:00"] {
            let item = TimelineItem(id: "late", sourceType: .calendarEvent, title: "Sleep",
                date: "2026-10-27", dayOfWeek: 2, startSection: 14, endSection: 14,
                startTime: "23:30", endTime: end, weekNumber: 9, isCurrentWeek: true, status: .normal)
            let sections = TimetableGridView.expandedSections(
                base: [SectionTime(section: 14, startTime: "22:30", endTime: "23:30")], occurrences: [item])
            let last = try #require(sections.last)
            #expect(last.endTime == end)
            let start = try #require(TimetableGridView.parseTimeToMinutes(last.startTime))
            let finish = try #require(TimetableGridView.parseTimeToMinutes(last.endTime))
            #expect(finish > start)
            let bottom = TimetableGridView.yOffset(forMinutes: finish, sections: sections, periodHeight: 80, periodSpacing: 4)
            let top = TimetableGridView.yOffset(forMinutes: start, sections: sections, periodHeight: 80, periodSpacing: 4)
            #expect(bottom > top)
            #expect(bottom <= CGFloat(sections.count) * 84)
        }
    }

    @Test("targetScrollOffsetY centers late-evening items and clamps cleanly within scroll bounds")
    @MainActor func targetScrollOffsetCentersLateItems() throws {
        let sections = Semester.standardDefaultSections
        let periodHeight: CGFloat = 68
        let periodSpacing: CGFloat = 4
        let viewportHeight: CGFloat = 520
        let bottomPadding: CGFloat = 72
        let totalGridHeight = CGFloat(sections.count) * periodHeight + CGFloat(max(0, sections.count - 1)) * periodSpacing
        let maxScrollY = max(0, (8 + totalGridHeight + bottomPadding) - viewportHeight)

        let allDay = TimelineItem(
            id: "all-day", sourceType: .calendarEvent, title: "里程碑",
            date: "2026-10-19", dayOfWeek: 1, startSection: 1, endSection: 1,
            startTime: "00:00", endTime: "23:59", weekNumber: 1, isCurrentWeek: true, isAllDay: true
        )
        #expect(TimetableGridView.targetScrollOffsetY(
            for: allDay, sections: sections, periodHeight: periodHeight, periodSpacing: periodSpacing, viewportHeight: viewportHeight
        ) == 0)

        let morning = TimelineItem(
            id: "morning", sourceType: .course, title: "数据结构",
            date: "2026-10-19", dayOfWeek: 1, startSection: 1, endSection: 2,
            startTime: "08:00", endTime: "09:35", weekNumber: 1, isCurrentWeek: true
        )
        #expect(TimetableGridView.targetScrollOffsetY(
            for: morning, sections: sections, periodHeight: periodHeight, periodSpacing: periodSpacing, viewportHeight: viewportHeight
        ) == 0)

        let afternoon = TimelineItem(
            id: "afternoon", sourceType: .course, title: "操作系统",
            date: "2026-10-19", dayOfWeek: 1, startSection: 5, endSection: 6,
            startTime: "14:00", endTime: "15:35", weekNumber: 1, isCurrentWeek: true
        )
        let afternoonScrollY = TimetableGridView.targetScrollOffsetY(
            for: afternoon, sections: sections, periodHeight: periodHeight, periodSpacing: periodSpacing, viewportHeight: viewportHeight
        )
        #expect(afternoonScrollY > 0)
        #expect(afternoonScrollY <= maxScrollY)

        let lateEvening = TimelineItem(
            id: "evening", sourceType: .calendarEvent, title: "晚间复盘",
            date: "2026-10-19", dayOfWeek: 1, startSection: 11, endSection: 12,
            startTime: "21:30", endTime: "22:30", weekNumber: 1, isCurrentWeek: true
        )
        let lateScrollY = TimetableGridView.targetScrollOffsetY(
            for: lateEvening, sections: sections, periodHeight: periodHeight, periodSpacing: periodSpacing, viewportHeight: viewportHeight
        )
        #expect(lateScrollY > afternoonScrollY)
        #expect(lateScrollY <= maxScrollY)

        // Verify the late-evening item's start Y falls inside the scrolled visible viewport above the bottom tab bar
        let lateStartMinutes = try #require(TimetableGridView.parseTimeToMinutes("21:30"))
        let cardY = 4 + TimetableGridView.yOffset(forMinutes: lateStartMinutes, sections: sections, periodHeight: periodHeight, periodSpacing: periodSpacing)
        #expect(cardY >= lateScrollY)
        #expect(cardY <= lateScrollY + viewportHeight - 48)
    }
}
