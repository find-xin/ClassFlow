import Foundation
import ClassFlowCore

/// Reminder-side mirror of the timetable's "active course suppresses overlapping calendar event" rule.
///
/// The week/day canvas already hides timed calendar events that collide with a current-week course.
/// Notifications must apply the same precedence, otherwise the user receives an event reminder for a
/// slot where the app only displays the course.
enum CourseEventConflictResolver {
    /// Returns events with conflicting timed occurrences removed. All-day events are preserved because
    /// they occupy the dedicated all-day row rather than a course slot on the canvas.
    static func suppressingEventOccurrences(
        _ events: [TimelineItem],
        courseOccurrences: [TimelineItem],
        sections: [SectionTime] = []
    ) -> [TimelineItem] {
        guard !events.isEmpty, !courseOccurrences.isEmpty else { return events }
        let activeCourses = courseOccurrences.filter {
            $0.sourceType == .course && $0.isCurrentWeek && $0.status != .cancelled
        }
        guard !activeCourses.isEmpty else { return events }

        return events.filter { event in
            !isSuppressed(event: event, activeCourses: activeCourses, sections: sections)
        }
    }

    /// Whether a projected event occurrence collides with a current-week course on the same date.
    static func isSuppressed(
        event: TimelineItem,
        courseOccurrences: [TimelineItem],
        sections: [SectionTime] = []
    ) -> Bool {
        let activeCourses = courseOccurrences.filter {
            $0.sourceType == .course && $0.isCurrentWeek && $0.status != .cancelled
        }
        return isSuppressed(event: event, activeCourses: activeCourses, sections: sections)
    }

    private static func isSuppressed(
        event: TimelineItem,
        activeCourses: [TimelineItem],
        sections: [SectionTime]
    ) -> Bool {
        guard event.sourceType == .calendarEvent, !event.isAllDay else { return false }
        return activeCourses.contains { course in
            course.date == event.date &&
                TimelineItemOverlap.itemsOverlap(event, course, sections: sections)
        }
    }
}
