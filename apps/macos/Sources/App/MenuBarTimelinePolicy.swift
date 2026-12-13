import Foundation
import ClassFlowCore

/// Pure time-aware snapshot for the macOS menu bar companion popover.
/// Always evaluates real "today" regardless of which week the user is browsing in the main window.
public struct MenuBarScheduleSnapshot: Sendable, Equatable {
    public struct Entry: Identifiable, Sendable, Equatable {
        public let item: TimelineItem
        public let startMinutes: Int
        public let endMinutes: Int
        public let timeRangeText: String
        public let subtitleText: String

        public var id: String { item.id }

        public func progress(at nowMinutes: Int) -> Double {
            let duration = max(1, endMinutes - startMinutes)
            let elapsed = max(0, min(duration, nowMinutes - startMinutes))
            return Double(elapsed) / Double(duration)
        }

        public func remainingMinutes(at nowMinutes: Int) -> Int {
            max(0, endMinutes - nowMinutes)
        }

        public func startsInMinutes(at nowMinutes: Int) -> Int {
            max(0, startMinutes - nowMinutes)
        }
    }

    public let todayDateString: String
    public let currentWeek: Int
    public let allDayItems: [TimelineItem]
    public let completed: [Entry]
    public let ongoing: Entry?
    public let concurrentOngoing: [Entry]
    public let next: Entry?
    public let later: [Entry]

    public var totalTimedCount: Int {
        completed.count + (ongoing == nil ? 0 : 1 + concurrentOngoing.count) + (next == nil ? 0 : 1) + later.count
    }

    public var remainingCount: Int {
        (ongoing == nil ? 0 : 1 + concurrentOngoing.count) + (next == nil ? 0 : 1) + later.count
    }
}

public enum MenuBarTimelinePolicy {
    public struct DayMaterializedSchedule: Sendable, Equatable {
        public let todayDateString: String
        public let currentWeek: Int
        public let allDayItems: [TimelineItem]
        public let entries: [MenuBarScheduleSnapshot.Entry]
    }

    /// Materializes today's schedule entries once per day / dataVersion / timezone.
    public static func materializeDay(
        semester: Semester?,
        courses: [Course],
        events: [CalendarEvent],
        exceptions: [ScheduleException],
        allSemesters: [Semester],
        date: Date = Date(),
        calendar: Calendar = .current
    ) -> DayMaterializedSchedule {
        let calculator = WeekCalculator(timeZoneId: calendar.timeZone.identifier)
        let today = calculator.formatDate(date)

        guard let semester else {
            return DayMaterializedSchedule(
                todayDateString: today,
                currentWeek: 1,
                allDayItems: [],
                entries: []
            )
        }

        let rawWeek = calculator.weekIndex(for: date, semesterStartDate: semester.startDate)
        let week = max(1, min(semester.totalWeeks, rawWeek))
        let sections = semester.sections.isEmpty ? Semester.standardDefaultSections : semester.sections

        let semesterCourses = courses.filter { $0.semesterId == semester.id }
        var occurrences = TimelineEngine(timeZoneId: calendar.timeZone.identifier).generateOccurrences(
            semester: semester,
            courses: semesterCourses,
            exceptions: exceptions,
            forWeek: week,
            activeWeek: week,
            showNonCurrentWeekCourses: false
        )

        let defaultSemesterId = allSemesters.first?.id
        let semesterEvents = events.filter {
            $0.semesterId == semester.id || ($0.semesterId == nil && semester.id == defaultSemesterId)
        }
        occurrences.append(
            contentsOf: CalendarEventProjector(timeZone: calendar.timeZone).project(
                events: semesterEvents,
                semester: semester,
                week: week,
                exceptions: exceptions
            )
        )

        let todayActive = occurrences.filter {
            $0.date == today && $0.isCurrentWeek && $0.status != .cancelled
        }

        let allDayItems = todayActive
            .filter(\.isAllDay)
            .sorted { $0.id < $1.id }

        let timedRaw = todayActive.filter { !$0.isAllDay }
        let activeCourses = timedRaw.filter { $0.sourceType == .course }
        let visibleTimed = timedRaw.filter { item in
            guard item.sourceType == .calendarEvent else { return true }
            return !activeCourses.contains { course in
                intervalsOverlap(item, course, sections: sections)
            }
        }

        let entries = visibleTimed
            .compactMap { makeEntry(for: $0, sections: sections, events: semesterEvents) }
            .sorted {
                if $0.startMinutes != $1.startMinutes { return $0.startMinutes < $1.startMinutes }
                if $0.endMinutes != $1.endMinutes { return $0.endMinutes < $1.endMinutes }
                return $0.id < $1.id
            }

        return DayMaterializedSchedule(
            todayDateString: today,
            currentWeek: week,
            allDayItems: allDayItems,
            entries: entries
        )
    }

    /// O(N) partition of a pre-materialized daily schedule against the current wall-clock minute.
    public static func partition(
        _ day: DayMaterializedSchedule,
        at now: Date = Date(),
        calendar: Calendar = .current
    ) -> MenuBarScheduleSnapshot {
        let nowMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        var completed: [MenuBarScheduleSnapshot.Entry] = []
        var ongoingAll: [MenuBarScheduleSnapshot.Entry] = []
        var upcomingAll: [MenuBarScheduleSnapshot.Entry] = []

        for entry in day.entries {
            if entry.endMinutes <= nowMinutes {
                completed.append(entry)
            } else if entry.startMinutes <= nowMinutes {
                ongoingAll.append(entry)
            } else {
                upcomingAll.append(entry)
            }
        }

        return MenuBarScheduleSnapshot(
            todayDateString: day.todayDateString,
            currentWeek: day.currentWeek,
            allDayItems: day.allDayItems,
            completed: completed,
            ongoing: ongoingAll.first,
            concurrentOngoing: Array(ongoingAll.dropFirst()),
            next: upcomingAll.first,
            later: Array(upcomingAll.dropFirst())
        )
    }

    public static func build(
        semester: Semester?,
        courses: [Course],
        events: [CalendarEvent],
        exceptions: [ScheduleException],
        allSemesters: [Semester],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> MenuBarScheduleSnapshot {
        let day = materializeDay(
            semester: semester,
            courses: courses,
            events: events,
            exceptions: exceptions,
            allSemesters: allSemesters,
            date: now,
            calendar: calendar
        )
        return partition(day, at: now, calendar: calendar)
    }

    public static func formatDuration(_ minutes: Int) -> String {
        let clamped = max(0, minutes)
        if clamped < 60 {
            return "\(clamped) 分钟"
        }
        let hours = clamped / 60
        let mins = clamped % 60
        if mins == 0 {
            return "\(hours) 小时"
        }
        return "\(hours) 小时 \(mins) 分钟"
    }

    /// Concise status bar countdown label for upcoming (<= 60m) or ongoing items.
    public static func statusBarCountdownText(
        snapshot: MenuBarScheduleSnapshot,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String? {
        let nowMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        // If an item is currently ongoing, keep displaying it unless the next item is imminent (<= 15m).
        if let ongoing = snapshot.ongoing {
            if let next = snapshot.next {
                let startsIn = next.startsInMinutes(at: nowMinutes)
                if startsIn <= 15 {
                    let shortTitle = truncatedMenuBarTitle(next.item.title)
                    return startsIn <= 1 ? "即将 · \(shortTitle)" : "\(startsIn)m · \(shortTitle)"
                }
            }
            let remaining = ongoing.remainingMinutes(at: nowMinutes)
            let shortTitle = truncatedMenuBarTitle(ongoing.item.title)
            return "\(shortTitle) · 余\(remaining)m"
        }
        if let next = snapshot.next {
            let startsIn = next.startsInMinutes(at: nowMinutes)
            if startsIn <= 60 {
                let shortTitle = truncatedMenuBarTitle(next.item.title)
                if startsIn <= 1 {
                    return "即将 · \(shortTitle)"
                }
                return "\(startsIn)m · \(shortTitle)"
            }
        }
        return nil
    }

    private static func truncatedMenuBarTitle(_ raw: String, maxChars: Int = 8) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxChars else { return trimmed }
        return String(trimmed.prefix(maxChars)) + "…"
    }

    static func minutesRange(for item: TimelineItem, sections: [SectionTime]) -> (start: Int, end: Int)? {
        if let s = item.startTime, let e = item.endTime,
           let sm = parseClockMinutes(s), let em = parseClockMinutes(e), em > sm {
            return (sm, em)
        }
        let low = min(item.startSection, item.endSection)
        let high = max(item.startSection, item.endSection)
        let matching = sections.filter { $0.section >= low && $0.section <= high }.sorted { $0.section < $1.section }
        if let first = matching.first, let last = matching.last,
           let sm = parseClockMinutes(first.startTime), let em = parseClockMinutes(last.endTime), em > sm {
            return (sm, em)
        }
        if let s = item.startTime, let sm = parseClockMinutes(s) {
            return (sm, sm + 45)
        }
        return nil
    }

    static func intervalsOverlap(_ lhs: TimelineItem, _ rhs: TimelineItem, sections: [SectionTime]) -> Bool {
        if let a = minutesRange(for: lhs, sections: sections),
           let b = minutesRange(for: rhs, sections: sections) {
            return a.start < b.end && b.start < a.end
        }
        let aRange = min(lhs.startSection, lhs.endSection)...max(lhs.startSection, lhs.endSection)
        let bRange = min(rhs.startSection, rhs.endSection)...max(rhs.startSection, rhs.endSection)
        return aRange.overlaps(bRange)
    }

    private static func makeEntry(
        for item: TimelineItem,
        sections: [SectionTime],
        events: [CalendarEvent]
    ) -> MenuBarScheduleSnapshot.Entry? {
        guard let range = minutesRange(for: item, sections: sections) else { return nil }
        let startClock = item.startTime ?? formatClock(range.start)
        let endClock = item.endTime ?? formatClock(range.end)
        let timeRangeText = "\(startClock)–\(endClock)"

        var parts: [String] = []
        if AgendaTimelinePolicy.showsSections(item, events: events) {
            let low = min(item.startSection, item.endSection)
            let high = max(item.startSection, item.endSection)
            parts.append(low == high ? "第 \(low) 节" : "第 \(low)–\(high) 节")
        }
        if let loc = item.location?.trimmingCharacters(in: .whitespacesAndNewlines), !loc.isEmpty {
            parts.append(loc)
        } else if item.sourceType == .course, let teacher = item.teacher?.trimmingCharacters(in: .whitespacesAndNewlines), !teacher.isEmpty {
            parts.append(teacher)
        }

        return MenuBarScheduleSnapshot.Entry(
            item: item,
            startMinutes: range.start,
            endMinutes: range.end,
            timeRangeText: timeRangeText,
            subtitleText: parts.joined(separator: " · ")
        )
    }

    private static func parseClockMinutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":")
        guard parts.count >= 2,
              let h = Int(parts[0]),
              let m = Int(parts[1]),
              (0...23).contains(h),
              (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    private static func formatClock(_ minutes: Int) -> String {
        let clamped = max(0, min(23 * 60 + 59, minutes))
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }
}
