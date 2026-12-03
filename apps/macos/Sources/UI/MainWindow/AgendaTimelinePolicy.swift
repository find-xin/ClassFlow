import Foundation
import ClassFlowCore

/// Agenda ordering uses concrete occurrence clocks, never timetable drawing coordinates.
enum AgendaTimelinePolicy {
    static func sorted(_ items: [TimelineItem]) -> [TimelineItem] {
        items.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
            if $0.startTime != $1.startTime { return ($0.startTime ?? "99:99") < ($1.startTime ?? "99:99") }
            if $0.endTime != $1.endTime { return ($0.endTime ?? "99:99") < ($1.endTime ?? "99:99") }
            return $0.id < $1.id
        }
    }

    static func upcoming(_ items: [TimelineItem], now: Date, calendar: Calendar = .current) -> TimelineItem? {
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        let today = String(format: "%04d-%02d-%02d", comps.year ?? 1970, comps.month ?? 1, comps.day ?? 1)
        let minutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        return sorted(items).first { item in
            guard item.date == today, item.isCurrentWeek, item.status != .cancelled, !item.isAllDay,
                  let start = clockMinutes(item.startTime), let end = clockMinutes(item.endTime) else { return false }
            return end > start && end > minutes
        }
    }

    private static func clockMinutes(_ value: String?) -> Int? {
        guard let value else { return nil }
        let bytes = Array(value.utf8)
        if bytes.count == 5, bytes[2] == 0x3A,
           let h = twoDigits(bytes[0], bytes[1]),
           let m = twoDigits(bytes[3], bytes[4]),
           h <= 23, m <= 59 {
            return h * 60 + m
        }
        let parts = value.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    @inline(__always)
    private static func twoDigits(_ b0: UInt8, _ b1: UInt8) -> Int? {
        guard b0 >= 0x30 && b0 <= 0x39 && b1 >= 0x30 && b1 <= 0x39 else { return nil }
        return Int(b0 - 0x30) * 10 + Int(b1 - 0x30)
    }

    static func showsSections(_ item: TimelineItem, events: [CalendarEvent]) -> Bool {
        item.startSection > 0 && (item.sourceType == .course || events.contains {
            $0.id == item.calendarEventId && $0.timeMode == "sections"
        })
    }
}
