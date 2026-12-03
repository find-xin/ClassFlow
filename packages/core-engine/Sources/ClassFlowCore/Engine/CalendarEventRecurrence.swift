import Foundation

// Recurrence enumeration is separate from visible-week clipping. Counts always start
// at the series origin, including occurrences outside the displayed week.
extension CalendarEventProjector {
    private static let frequencyAliases: [String: String] = [
        "不重复": "none", "每天": "daily", "工作日": "workdays", "周末": "weekends", "每周": "weekly", "每两周": "biweekly",
        "每月": "monthly", "自定义": "customDays", "自定义星期": "customDays", "自定义每周某几天": "customDays",
        "自定义周次": "customWeeks",
    ]

    public static func normalizedFrequency(_ value: String?) -> String {
        let raw = value ?? "none"
        return Self.frequencyAliases[raw] ?? raw
    }
    public func occurrenceDates(_ event: CalendarEvent, semester: Semester, through: String, includingExcluded: Bool = false) -> [String] {
        var source = event
        if includingExcluded { source.excludedDates = [] }
        return occurrenceDates(source, semester: semester, through: through, formatter: formatter, calendar: calendar)
    }

    private static let dayFilteredFrequencies: Set<String> = ["daily", "workdays", "weekends"]

    // A projection batch owns its formatter; no shared mutable formatter or global lock.
    func occurrenceDates(
        _ event: CalendarEvent, semester: Semester, through: String,
        formatter dateFormatter: DateFormatter, calendar: Calendar
    ) -> [String] {
        let start = event.startDate ?? String(event.startTime.prefix(10))
        guard let first = dateFormatter.date(from: start), let last = dateFormatter.date(from: through),
            first <= last
        else { return [] }
        let frequency = Self.normalizedFrequency(event.frequency)
        if frequency == "none" { return event.excludedDates.contains(start) ? [] : [start] }
        let calculator = WeekCalculator(timeZoneId: timeZone.identifier)
        let firstMonday = calculator.mondayOfFirstWeek(semesterStartDate: semester.startDate)
        @inline(__always)
        func fastWeekIndex(for date: Date) -> Int {
            let weekday = (calendar.component(.weekday, from: date) + 5) % 7 + 1
            let monday = calendar.date(byAdding: .day, value: -(weekday - 1), to: date) ?? date
            let days = calendar.dateComponents([.day], from: firstMonday, to: monday).day ?? 0
            return (days / 7) + 1
        }
        let baseWeek = fastWeekIndex(for: first)
        let baseDay = (calendar.component(.weekday, from: first) + 5) % 7 + 1
        let interval = frequency == "biweekly" ? 2 : max(1, event.intervalWeeks ?? 1)
        let monthlyDay = calendar.component(.day, from: first)
        let endCapDate = event.endDate.flatMap { dateFormatter.date(from: $0) }
        let untilCapDate = event.endRepeatType == "untilDate" ? event.endRepeatUntil.flatMap { dateFormatter.date(from: $0) } : nil
        let effectiveLast: Date = {
            var bound = last
            if let endCapDate, endCapDate < bound { bound = endCapDate }
            if let untilCapDate, untilCapDate < bound { bound = untilCapDate }
            return bound
        }()
        guard first <= effectiveLast else { return [] }
        let isCountLimited = event.endRepeatType == "count"
        let maxCount = event.endRepeatCount ?? 0
        let customDaysSet = event.customDaysOfWeek.flatMap { $0.isEmpty ? nil : Set($0) }
        let customWeeksSet = event.customWeeks.flatMap { $0.isEmpty ? nil : Set($0) }
        let applyCustomDaysFilter = Self.dayFilteredFrequencies.contains(frequency)

        var result: [String] = []
        var date = first
        while date <= effectiveLast {
            if isCountLimited && result.count >= maxCount { break }
            let day = (calendar.component(.weekday, from: date) + 5) % 7 + 1
            var matches: Bool
            switch frequency {
            case "daily": matches = true
            case "workdays": matches = day <= 5
            case "weekends": matches = day >= 6
            case "weekly", "biweekly", "customDays", "customWeeks":
                if let days = customDaysSet {
                    matches = days.contains(day)
                } else {
                    matches = day == baseDay
                }
            case "monthly": matches = calendar.component(.day, from: date) == monthlyDay
            default: matches = false
            }
            // Android/legacy payloads encode unused filters as [] rather than null.
            // Empty filters add no restriction; nonempty filters retain their original semantics.
            if applyCustomDaysFilter, let days = customDaysSet {
                matches = days.contains(day)
            }
            if matches && (customWeeksSet != nil || interval > 1) {
                let week = fastWeekIndex(for: date)
                if let weeks = customWeeksSet {
                    matches = weeks.contains(week)
                }
                if interval > 1 {
                    matches = matches && (week - baseWeek) % interval == 0
                }
            }
            if matches {
                result.append(dateFormatter.string(from: date))
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
        }
        if event.excludedDates.isEmpty { return result }
        let excluded = Set(event.excludedDates)
        return result.filter { !excluded.contains($0) }
    }

}
