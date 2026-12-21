import SwiftUI
import ClassFlowCore

/// Shared AppState-bound wrapper hosting `CoursePopoverView` inside card/row-anchored `.popover`s
/// so Timetable cards, All-Day pills, and Agenda rows never duplicate callback wiring.
@MainActor
public struct CourseDetailPopoverContent: View {
    @Bindable public var appState: AppState
    public let item: TimelineItem

    public init(appState: AppState, item: TimelineItem) {
        self.appState = appState
        self.item = item
    }

    public var body: some View {
        CoursePopoverView(
            item: item,
            showsSectionRange: AgendaTimelinePolicy.showsSections(item, events: appState.calendarEvents),
            onEdit: {
                if let courseId = item.courseId,
                   let course = appState.courses.first(where: { $0.id == courseId }) {
                    appState.selectedOccurrence = nil
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(120))
                        appState.editingCourseInitialMode = .fullCourse
                        appState.editingOccurrence = item
                        appState.editingCourse = course
                    }
                } else if let eventId = item.calendarEventId,
                          let event = appState.calendarEvents.first(where: { $0.id == eventId }) {
                    appState.selectedOccurrence = nil
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(120))
                        appState.startEditingCalendarEvent(event)
                    }
                }
            },
            onReschedule: {
                if let courseId = item.courseId,
                   let course = appState.courses.first(where: { $0.id == courseId }) {
                    appState.selectedOccurrence = nil
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(120))
                        appState.editingCourseInitialMode = .singleOccurrence
                        appState.editingOccurrence = item
                        appState.editingCourse = course
                    }
                }
            },
            onQuickCancel: {
                guard let courseId = item.courseId, let scheduleId = item.scheduleId else { return }
                appState.cancelSchedule(
                    courseId: courseId,
                    scheduleId: scheduleId,
                    scope: .thisOnly,
                    occurrenceDate: item.date
                )
                appState.selectedOccurrence = nil
            },
            onRestore: {
                if let courseId = item.courseId, let scheduleId = item.scheduleId {
                    appState.restoreCancelledOccurrence(
                        courseId: courseId,
                        scheduleId: scheduleId,
                        occurrenceDate: item.date
                    )
                }
                appState.selectedOccurrence = nil
            },
            onDelete: {
                if let courseId = item.courseId {
                    appState.deleteCourse(id: courseId)
                } else if let eventId = item.calendarEventId {
                    appState.deleteCalendarEvent(id: eventId)
                }
                appState.selectedOccurrence = nil
            },
            onDeleteScope: { scope in
                if let courseId = item.courseId, let scheduleId = item.scheduleId {
                    switch scope {
                    case .thisOnly:
                        appState.cancelSchedule(
                            courseId: courseId,
                            scheduleId: scheduleId,
                            scope: .thisOnly,
                            occurrenceDate: item.date,
                            asDeletion: true
                        )
                    case .thisAndFuture:
                        appState.cancelSchedule(
                            courseId: courseId,
                            scheduleId: scheduleId,
                            scope: .thisAndFuture,
                            occurrenceDate: item.date
                        )
                    case .all:
                        appState.deleteCourse(id: courseId)
                    }
                } else if let eventId = item.calendarEventId {
                    appState.deleteCalendarEvent(
                        id: eventId,
                        scope: scope,
                        occurrenceDate: item.recurrenceOriginDate ?? item.date
                    )
                }
                appState.selectedOccurrence = nil
            },
            onStartFocus: appState.settings.enableStudyModule ? {
                appState.startFocusForCourse(item)
            } : nil
        )
    }
}
