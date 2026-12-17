import Foundation

// Recurrence enumeration is separate from visible-week clipping. Counts always start
// at the series origin, including occurrences outside the displayed week.
extension CalendarEventProjector {
    private static let frequencyAliases: [String: String] = [
        "不重复": "none", "每天": "daily", "工作日": "workdays", "workday": "workdays", "周末": "weekends",
        "每周": "weekly", "每两周": "biweekly", "每月": "monthly", "自定义": "customDays",
        "自定义星期": "customDays", "自定义每周某几天": "customDays", "自定义周次": "customWeeks",
    ]

    public static func normalizedFrequency(_ value: String?) -> String {
        let raw = (value ?? "none").trimmingCharacters(in: .whitespacesAndNewlines)
        return Self.frequencyAliases[raw] ?? Self.frequencyAliases[raw.lowercased()] ?? raw
    }

    public static func normalizedEndRepeatType(_ value: String?) -> String {
        let raw = (value ?? "never").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch raw {
        case "until_date", "until", "untildate": return "untilDate"
        case "count": return "count"
        default: return raw
        }
    }

    public func occurrenceDates(_ event: CalendarEvent, semester: Semester, through: String, includingExcluded: Bool = false) -> [String] {
        guard let semesterStartDay = FastISODate.parseDayNumber(semester.startDate),
              let throughDay = FastISODate.parseDayNumber(through) else { return [] }
        let firstMondayDay = semesterStartDay - (FastISODate.weekdayISO(dayNumber: semesterStartDay) - 1)
        var source = event
        if includingExcluded { source.excludedDates = [] }
        return occurrenceDayNumbers(source, firstMondayDay: firstMondayDay, throughDay: throughDay)
            .map(FastISODate.formatDayNumber)
    }

    private static let dayFilteredFrequencies: Set<String> = ["daily", "workdays", "weekends"]

    /// Pure integer day-number recurrence enumeration (zero Date/DateFormatter/ICU allocations).
    /// When `fromDay` is provided for non-count-limited recurrences, days before `fromDay` are skipped directly.
    /// When `maxResults` is set on a non-count-limited call, stops once `maxResults` unexcluded matches are collected.
    func occurrenceDayNumbers(
        _ event: CalendarEvent,
        firstMondayDay: Int,
        throughDay last: Int,
        fromDay: Int? = nil,
        maxResults: Int? = nil
    ) -> [Int] {
        guard let first = (event.startDate.flatMap(FastISODate.parseDayNumber))
            ?? FastISODate.parsePrefixDayNumber(event.startTime),
              first <= last else {
            return []
        }

        let frequency = Self.normalizedFrequency(event.frequency)
        if frequency == "none" {
            if !event.excludedDates.isEmpty {
                let excluded = Set(event.excludedDates.compactMap(FastISODate.parseDayNumber))
                if excluded.contains(first) { return [] }
            }
            return [first]
        }

        @inline(__always)
        func fastWeekIndex(for dayNumber: Int) -> Int {
            let weekday = FastISODate.weekdayISO(dayNumber: dayNumber)
            let monday = dayNumber - (weekday - 1)
            return ((monday - firstMondayDay) / 7) + 1
        }

        let baseWeek = fastWeekIndex(for: first)
        let baseDay = FastISODate.weekdayISO(dayNumber: first)
        let interval = frequency == "biweekly" ? 2 : max(1, event.intervalWeeks ?? 1)
        let monthlyDay = FastISODate.civilFromDays(first).day
        let endCapDay = event.endDate.flatMap(FastISODate.parseDayNumber)
        let endType = Self.normalizedEndRepeatType(event.endRepeatType)
        let untilCapDay = endType == "untilDate"
            ? event.endRepeatUntil.flatMap(FastISODate.parseDayNumber)
            : nil

        var effectiveLast = last
        if let endCapDay, endCapDay < effectiveLast { effectiveLast = endCapDay }
        if let untilCapDay, untilCapDay < effectiveLast { effectiveLast = untilCapDay }
        guard first <= effectiveLast else { return [] }

        let isCountLimited = endType == "count"
        let maxCount = event.endRepeatCount ?? 0
        let customDaysSet = event.customDaysOfWeek.flatMap { $0.isEmpty ? nil : Set($0) }
        let customWeeksSet = event.customWeeks.flatMap { $0.isEmpty ? nil : Set($0) }
        let applyCustomDaysFilter = Self.dayFilteredFrequencies.contains(frequency)
        let excludedSet: Set<Int> = event.excludedDates.isEmpty
            ? []
            : Set(event.excludedDates.compactMap(FastISODate.parseDayNumber))

        var result: [Int] = []
        var dayNum = (!isCountLimited && fromDay != nil) ? max(first, fromDay!) : first
        while dayNum <= effectiveLast {
            if isCountLimited && result.count >= maxCount { break }
            if !isCountLimited, let maxResults, result.count >= maxResults { break }
            let day = FastISODate.weekdayISO(dayNumber: dayNum)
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
            case "monthly":
                matches = FastISODate.civilFromDays(dayNum).day == monthlyDay
            default:
                matches = false
            }
            // Android/legacy payloads encode unused filters as [] rather than null.
            // Empty filters add no restriction; nonempty filters retain their original semantics.
            if applyCustomDaysFilter, let days = customDaysSet {
                matches = days.contains(day)
            }
            if matches && (customWeeksSet != nil || interval > 1) {
                let week = fastWeekIndex(for: dayNum)
                if let weeks = customWeeksSet {
                    matches = weeks.contains(week)
                }
                if interval > 1 {
                    matches = matches && (week - baseWeek) % interval == 0
                }
            }
            if matches {
                if isCountLimited || !excludedSet.contains(dayNum) {
                    result.append(dayNum)
                }
            }
            dayNum += 1
        }
        if isCountLimited && !excludedSet.isEmpty {
            return result.filter { !excludedSet.contains($0) }
        }
        return result
    }
}
