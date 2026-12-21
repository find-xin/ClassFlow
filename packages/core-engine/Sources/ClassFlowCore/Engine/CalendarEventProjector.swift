import Foundation

/// Recurrence and day clipping shared by MCP queries, native views, widgets and reminders.
public struct CalendarEventProjector: Sendable {
    public let timeZone: TimeZone
    public init(timeZone: TimeZone = .current) {
        self.timeZone = timeZone
    }

    public func project(
        _ event: CalendarEvent, semester: Semester, week: Int, exceptions: [ScheduleException] = []
    ) -> [TimelineItem] {
        project(events: [event], semester: semester, week: week, exceptions: exceptions)
    }

    /// Projects one data snapshot, preserving input event order and occurrence identity.
    /// Uses pure integer civil-date arithmetic (zero ICU `NSDateFormatter` allocations).
    public func project(
        events: [CalendarEvent], semester: Semester, week: Int,
        exceptions: [ScheduleException] = []
    ) -> [TimelineItem] {
        guard !events.isEmpty else { return [] }
        precondition(week >= 1, "weekNumber must be >= 1")
        guard let semesterStartDay = FastISODate.parseDayNumber(semester.startDate) else { return [] }
        let firstMondayDay = semesterStartDay - (FastISODate.weekdayISO(dayNumber: semesterStartDay) - 1)
        let firstDay = firstMondayDay + (week - 1) * 7
        let lastDay = firstDay + 6
        let weekDates = (0..<7).map { FastISODate.formatDayNumber(firstDay + $0) }

        var exceptionIndex: [UUID: [Int: ScheduleException]] = [:]
        for exception in exceptions {
            guard exception.unrecognizedType == nil,
                  let origDay = FastISODate.parseDayNumber(exception.originalDate) else { continue }
            if let existing = exceptionIndex[exception.scheduleId]?[origDay] {
                if Self.exceptionPriority(exception) > Self.exceptionPriority(existing) {
                    exceptionIndex[exception.scheduleId, default: [:]][origDay] = exception
                }
            } else {
                exceptionIndex[exception.scheduleId, default: [:]][origDay] = exception
            }
        }
        let context = WeekContext(
            firstMondayDay: firstMondayDay,
            firstDay: firstDay,
            lastDay: lastDay,
            weekDates: weekDates,
            exceptions: exceptionIndex
        )
        return events.flatMap { project($0, semester: semester, week: week, context: context) }
    }

    private static func exceptionPriority(_ exception: ScheduleException) -> Int {
        switch exception.exceptionType {
        case .cancel: return exception.reason == "单次删除" ? 5 : 4
        case .reschedule: return 3
        case .room_change: return 2
        case .makeup: return 1
        }
    }

    /// Transient resources for one synchronous batch; never retained or shared between threads.
    private struct WeekContext {
        let firstMondayDay: Int
        let firstDay: Int
        let lastDay: Int
        let weekDates: [String]
        let exceptions: [UUID: [Int: ScheduleException]]
    }

    private func project(
        _ event: CalendarEvent, semester: Semester, week: Int,
        context: WeekContext
    ) -> [TimelineItem] {
        guard let baseDay = (event.startDate.flatMap(FastISODate.parseDayNumber))
            ?? FastISODate.parsePrefixDayNumber(event.startTime) else { return [] }

        @inline(__always)
        func time(_ text: String) -> String {
            text.count >= 16 ? String(text.dropFirst(11).prefix(5)) : String(text.prefix(5))
        }
        let startClock =
            event.timeMode == "sections"
            ? semester.sectionTime(for: event.startSection ?? 1)?.startTime ?? time(event.startTime)
            : time(event.startTime)
        let endClock =
            event.timeMode == "sections"
            ? semester.sectionTime(for: event.endSection ?? event.startSection ?? 1)?.endTime
                ?? time(event.endTime) : time(event.endTime)
        let frequency = Self.normalizedFrequency(event.frequency)
        let endDay: Int? =
            frequency == "none"
            ? (event.endDate.flatMap(FastISODate.parseDayNumber) ?? FastISODate.parsePrefixDayNumber(event.endTime))
            : FastISODate.parsePrefixDayNumber(event.endTime)
        let durationStartDay =
            frequency == "none"
            ? baseDay
            : (FastISODate.parsePrefixDayNumber(event.startTime) ?? baseDay)
        let span = max(0, (endDay ?? durationStartDay) - durationStartDay)
        let eventExceptions = context.exceptions[event.id]

        var items: [TimelineItem] = []
        for originDay in occurrenceDayNumbers(
            event,
            firstMondayDay: context.firstMondayDay,
            throughDay: context.lastDay,
            fromDay: context.firstDay - span
        ) {
            let firstOffset = max(0, context.firstDay - originDay)
            let lastOffset = min(span, context.lastDay - originDay)
            guard firstOffset <= lastOffset else { continue }

            let exception = eventExceptions?[originDay]
            if exception?.exceptionType == .cancel && exception?.reason == "单次删除" { continue }

            let occurrenceStr: String
            if originDay >= context.firstDay && originDay <= context.lastDay {
                occurrenceStr = context.weekDates[originDay - context.firstDay]
            } else {
                occurrenceStr = FastISODate.formatDayNumber(originDay)
            }

            for offset in firstOffset...lastOffset {
                let visDay = originDay + offset
                let index = visDay - context.firstDay
                guard index >= 0 && index < 7 else { continue }
                let date = context.weekDates[index]
                let start = event.isAllDay || offset > 0 ? "00:00" : startClock
                let end = event.isAllDay || offset < span ? "23:59" : endClock
                if !event.isAllDay && start >= end { continue }
                let startSection =
                    event.timeMode == "sections"
                    ? event.startSection : semester.sections.first { $0.endTime > start }?.section
                let endSection =
                    event.timeMode == "sections"
                    ? event.endSection : semester.sections.last { $0.startTime < end }?.section
                items.append(
                    TimelineItem(
                        id: "event_occ_\(event.id)_\(date)", sourceType: .calendarEvent,
                        calendarEventId: event.id, title: event.title, location: event.location, date: date,
                        dayOfWeek: index + 1,
                        startSection: startSection ?? 1,
                        endSection: max(startSection ?? 1, endSection ?? startSection ?? 1),
                        startTime: start, endTime: end, weekNumber: week, isCurrentWeek: true,
                        status: exception?.exceptionType == .cancel ? .cancelled : .normal,
                        color: event.color, notes: event.description, isAllDay: event.isAllDay,
                        isRecurring: frequency != "none", recurrenceOriginDate: occurrenceStr))
            }
        }
        return items
    }
}
