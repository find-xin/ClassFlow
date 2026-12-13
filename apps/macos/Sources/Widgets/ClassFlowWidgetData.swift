import Foundation
import WidgetKit

/// Lightweight serialized data model representing a course or event for widget display.
public struct WidgetCourseItem: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var title: String
    public var location: String?
    public var teacher: String?
    public var startTime: String
    public var endTime: String
    public var startSection: Int
    public var endSection: Int
    public var colorHex: String
    public var isOngoing: Bool
    public var minutesUntilStart: Int?
    public var isCourse: Bool

    public init(
        id: String,
        title: String,
        location: String?,
        teacher: String?,
        startTime: String,
        endTime: String,
        startSection: Int,
        endSection: Int,
        colorHex: String,
        isOngoing: Bool = false,
        minutesUntilStart: Int? = nil,
        isCourse: Bool = true
    ) {
        self.id = id
        self.title = title
        self.location = location
        self.teacher = teacher
        self.startTime = startTime
        self.endTime = endTime
        self.startSection = startSection
        self.endSection = endSection
        self.colorHex = colorHex
        self.isOngoing = isOngoing
        self.minutesUntilStart = minutesUntilStart
        self.isCourse = isCourse
    }

    enum CodingKeys: String, CodingKey {
        case id, title, location, teacher, startTime, endTime
        case startSection, endSection, colorHex, isOngoing, minutesUntilStart, isCourse
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        self.id = id
        self.title = try container.decode(String.self, forKey: .title)
        self.location = try container.decodeIfPresent(String.self, forKey: .location)
        self.teacher = try container.decodeIfPresent(String.self, forKey: .teacher)
        self.startTime = try container.decodeIfPresent(String.self, forKey: .startTime) ?? ""
        self.endTime = try container.decodeIfPresent(String.self, forKey: .endTime) ?? ""
        self.startSection = try container.decodeIfPresent(Int.self, forKey: .startSection) ?? 1
        self.endSection = try container.decodeIfPresent(Int.self, forKey: .endSection) ?? 1
        self.colorHex = try container.decodeIfPresent(String.self, forKey: .colorHex) ?? "#4A90E2"
        self.isOngoing = try container.decodeIfPresent(Bool.self, forKey: .isOngoing) ?? false
        self.minutesUntilStart = try container.decodeIfPresent(Int.self, forKey: .minutesUntilStart)
        self.isCourse = try container.decodeIfPresent(Bool.self, forKey: .isCourse) ?? !id.hasPrefix("event_")
    }
}

/// Day bundle containing courses for week overview widgets.
public struct WidgetDaySchedule: Codable, Sendable, Identifiable, Equatable {
    public var id: Int // 1 (Mon) - 7 (Sun)
    public var dayName: String
    public var dateString: String
    public var courses: [WidgetCourseItem]

    public init(id: Int, dayName: String, dateString: String, courses: [WidgetCourseItem]) {
        self.id = id
        self.dayName = dayName
        self.dateString = dateString
        self.courses = courses
    }
}

/// Complete snapshot payload serialized for WidgetKit extensions.
public struct WidgetTimelinePayload: Codable, Sendable, Equatable {
    public var semesterName: String
    public var currentWeek: Int
    public var todayDateString: String
    public var nextClass: WidgetCourseItem?
    public var todayClasses: [WidgetCourseItem]
    public var weekSchedule: [WidgetDaySchedule]
    public var nextWeekNumber: Int?
    public var nextWeekSchedule: [WidgetDaySchedule]?
    public var lastUpdated: String
    public var weekDisplayMode: String // "smart", "coursesOnly", "focusedGrid"
    public var weekTimeRangeMode: String // "auto" or "fullDay"
    public var headerColorHex: String
    public var cardOpacity: Double
    public var cardCornerRadius: Double
    public var showAtPrefixForRoom: Bool

    public static func normalizedWeekDisplayMode(_ raw: String) -> String {
        switch raw {
        case "coursesOnly":
            return "coursesOnly"
        case "focusedGrid":
            return "focusedGrid"
        default:
            return "smart"
        }
    }

    private static let isoLock = NSLock()
    nonisolated(unsafe) private static let sharedISOFormatter = ISO8601DateFormatter()

    public static func iso8601Timestamp(from date: Date = Date()) -> String {
        isoLock.withLock {
            sharedISOFormatter.string(from: date)
        }
    }

    public init(
        semesterName: String = "ClassFlow",
        currentWeek: Int = 1,
        todayDateString: String = "",
        nextClass: WidgetCourseItem? = nil,
        todayClasses: [WidgetCourseItem] = [],
        weekSchedule: [WidgetDaySchedule] = [],
        nextWeekNumber: Int? = nil,
        nextWeekSchedule: [WidgetDaySchedule]? = nil,
        lastUpdated: String = WidgetTimelinePayload.iso8601Timestamp(),
        weekDisplayMode: String = "smart",
        weekTimeRangeMode: String = "auto",
        headerColorHex: String = "#1F1F1F",
        cardOpacity: Double = 0.88,
        cardCornerRadius: Double = 6.0,
        showAtPrefixForRoom: Bool = true
    ) {
        self.semesterName = semesterName
        self.currentWeek = currentWeek
        self.todayDateString = todayDateString
        self.nextClass = nextClass
        self.todayClasses = todayClasses
        self.weekSchedule = weekSchedule
        self.nextWeekNumber = nextWeekNumber
        self.nextWeekSchedule = nextWeekSchedule
        self.lastUpdated = lastUpdated
        self.weekDisplayMode = Self.normalizedWeekDisplayMode(weekDisplayMode)
        self.weekTimeRangeMode = (weekTimeRangeMode == "fullDay") ? "fullDay" : "auto"
        self.headerColorHex = headerColorHex
        self.cardOpacity = cardOpacity
        self.cardCornerRadius = cardCornerRadius
        self.showAtPrefixForRoom = showAtPrefixForRoom
    }

    enum CodingKeys: String, CodingKey {
        case semesterName, currentWeek, todayDateString, nextClass, todayClasses
        case weekSchedule, nextWeekNumber, nextWeekSchedule, lastUpdated, weekDisplayMode, weekTimeRangeMode
        case headerColorHex, cardOpacity, cardCornerRadius, showAtPrefixForRoom
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.semesterName = try container.decodeIfPresent(String.self, forKey: .semesterName) ?? "ClassFlow"
        self.currentWeek = try container.decodeIfPresent(Int.self, forKey: .currentWeek) ?? 1
        self.todayDateString = try container.decodeIfPresent(String.self, forKey: .todayDateString) ?? ""
        self.nextClass = try container.decodeIfPresent(WidgetCourseItem.self, forKey: .nextClass)
        self.todayClasses = try container.decodeIfPresent([WidgetCourseItem].self, forKey: .todayClasses) ?? []
        self.weekSchedule = try container.decodeIfPresent([WidgetDaySchedule].self, forKey: .weekSchedule) ?? []
        self.nextWeekNumber = try container.decodeIfPresent(Int.self, forKey: .nextWeekNumber)
        self.nextWeekSchedule = try container.decodeIfPresent([WidgetDaySchedule].self, forKey: .nextWeekSchedule)
        self.lastUpdated = try container.decodeIfPresent(String.self, forKey: .lastUpdated) ?? ""
        let rawDisplay = try container.decodeIfPresent(String.self, forKey: .weekDisplayMode) ?? "smart"
        self.weekDisplayMode = Self.normalizedWeekDisplayMode(rawDisplay)
        let rawRange = try container.decodeIfPresent(String.self, forKey: .weekTimeRangeMode) ?? "auto"
        self.weekTimeRangeMode = (rawRange == "fullDay") ? "fullDay" : "auto"
        self.headerColorHex = try container.decodeIfPresent(String.self, forKey: .headerColorHex) ?? "#1F1F1F"
        self.cardOpacity = try container.decodeIfPresent(Double.self, forKey: .cardOpacity) ?? 0.88
        self.cardCornerRadius = try container.decodeIfPresent(Double.self, forKey: .cardCornerRadius) ?? 6.0
        self.showAtPrefixForRoom = try container.decodeIfPresent(Bool.self, forKey: .showAtPrefixForRoom) ?? true
    }
}

/// Time axis range in minutes from midnight along with 2-hour grid ticks.
public struct WidgetTimeRange: Equatable, Sendable {
    public let startMinute: Int
    public let endMinute: Int
    public let hourTicks: [Int]
    public let windowLabel: String?

    public var totalMinutes: Int {
        max(60, endMinute - startMinute)
    }

    public init(startMinute: Int, endMinute: Int, hourTicks: [Int], windowLabel: String? = nil) {
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.hourTicks = hourTicks
        self.windowLabel = windowLabel
    }
}

/// Positioned card descriptor inside a bounded proportional day column.
public struct WidgetPositionedBlock: Identifiable, Equatable, Sendable {
    public var id: String { item.id }
    public let item: WidgetCourseItem
    public let startFraction: Double
    public let endFraction: Double
    public let laneIndex: Int
    public let laneCount: Int
    public let nextSameLaneStartFraction: Double?

    public init(
        item: WidgetCourseItem,
        startFraction: Double,
        endFraction: Double,
        laneIndex: Int,
        laneCount: Int,
        nextSameLaneStartFraction: Double? = nil
    ) {
        self.item = item
        self.startFraction = startFraction
        self.endFraction = endFraction
        self.laneIndex = laneIndex
        self.laneCount = laneCount
        self.nextSameLaneStartFraction = nextSameLaneStartFraction
    }
}

/// Pure deterministic proportional time-grid layout engine shared between main app and widget extension.
public enum WidgetWeekLayoutEngine {
    public static func parseMinutes(_ hhmm: String) -> Int? {
        let trimmed = hhmm.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0...24).contains(hour),
              (0...59).contains(minute) else {
            return nil
        }
        let total = hour * 60 + minute
        return (0...1440).contains(total) ? total : nil
    }

    public static func sortItemsChronologically(_ items: [WidgetCourseItem]) -> [WidgetCourseItem] {
        guard items.count > 1 else { return items }
        return items
            .map { item in
                (
                    item: item,
                    startMin: parseMinutes(item.startTime) ?? (item.startSection * 60),
                    endMin: parseMinutes(item.endTime) ?? (item.endSection * 60)
                )
            }
            .sorted { lhs, rhs in
                if lhs.startMin != rhs.startMin { return lhs.startMin < rhs.startMin }
                if lhs.endMin != rhs.endMin { return lhs.endMin < rhs.endMin }
                if lhs.item.isCourse != rhs.item.isCourse { return lhs.item.isCourse && !rhs.item.isCourse }
                return lhs.item.title < rhs.item.title
            }
            .map(\.item)
    }

    public static func suppressingEventsOverlappingCourses(_ items: [WidgetCourseItem]) -> [WidgetCourseItem] {
        let courseSpans = items.filter(\.isCourse).map(rawMinutes(for:))
        guard !courseSpans.isEmpty else { return items }
        return items.filter { item in
            if item.isCourse { return true }
            let raw = rawMinutes(for: item)
            return !courseSpans.contains { raw.start < $0.end && raw.end > $0.start }
        }
    }

    public static func filteredDays(from payload: WidgetTimelinePayload, coursesOnlyOverride: Bool? = nil) -> [WidgetDaySchedule] {
        let mode = WidgetTimelinePayload.normalizedWeekDisplayMode(payload.weekDisplayMode)
        let coursesOnly = coursesOnlyOverride ?? (mode == "coursesOnly")
        return payload.weekSchedule.map { day in
            let filtered = coursesOnly
                ? day.courses.filter(\.isCourse)
                : suppressingEventsOverlappingCourses(day.courses)
            return WidgetDaySchedule(
                id: day.id,
                dayName: day.dayName,
                dateString: day.dateString,
                courses: sortItemsChronologically(filtered)
            )
        }
    }

    private static func rawMinutes(for item: WidgetCourseItem) -> (start: Int, end: Int) {
        let fallbackStart = max(480, min(1320, 480 + (max(1, item.startSection) - 1) * 55))
        let rawStart = parseMinutes(item.startTime) ?? fallbackStart
        let fallbackEnd = min(1440, rawStart + max(45, (item.endSection - item.startSection + 1) * 50))
        let parsedEnd = parseMinutes(item.endTime) ?? fallbackEnd
        let safeEnd = parsedEnd > rawStart ? parsedEnd : min(1440, rawStart + 30)
        return (rawStart, safeEnd)
    }

    public static func focusedWindowRange(forMinutes nowMinutes: Int) -> WidgetTimeRange {
        if nowMinutes < 13 * 60 {
            return WidgetTimeRange(
                startMinute: 8 * 60,
                endMinute: 16 * 60,
                hourTicks: [8, 10, 12, 14, 16],
                windowLabel: "上午–午后"
            )
        } else if nowMinutes < 18 * 60 {
            return WidgetTimeRange(
                startMinute: 12 * 60,
                endMinute: 20 * 60,
                hourTicks: [12, 14, 16, 18, 20],
                windowLabel: "午后–傍晚"
            )
        } else {
            return WidgetTimeRange(
                startMinute: 16 * 60,
                endMinute: 24 * 60,
                hourTicks: [16, 18, 20, 22, 24],
                windowLabel: "傍晚–夜间"
            )
        }
    }

    public static func computeTimeRange(days: [WidgetDaySchedule], mode: String) -> WidgetTimeRange {
        let allItems = days.flatMap(\.courses)

        if mode == "fullDay" {
            var startHour = 8
            var endHour = 24
            if !allItems.isEmpty {
                let bounds = allItems.map(rawMinutes(for:))
                if let earliest = bounds.map(\.start).min() {
                    startHour = max(6, min(8, (earliest / 120) * 2))
                }
                if let latest = bounds.map(\.end).max() {
                    endHour = min(24, max(24, ((latest + 119) / 120) * 2))
                }
            }
            let ticks = stride(from: startHour, through: endHour, by: 2).map { $0 }
            return WidgetTimeRange(startMinute: startHour * 60, endMinute: endHour * 60, hourTicks: ticks)
        }

        guard !allItems.isEmpty else {
            let ticks = [8, 10, 12, 14, 16, 18, 20]
            return WidgetTimeRange(startMinute: 480, endMinute: 1200, hourTicks: ticks)
        }

        let bounds = allItems.map(rawMinutes(for:))
        let earliest = bounds.map(\.start).min() ?? 480
        let latest = bounds.map(\.end).max() ?? 1200

        let startHour = max(6, min(8, (earliest / 120) * 2))
        let endHour = min(24, max(20, ((latest + 119) / 120) * 2))
        let ticks = stride(from: startHour, through: endHour, by: 2).map { $0 }
        return WidgetTimeRange(startMinute: startHour * 60, endMinute: endHour * 60, hourTicks: ticks)
    }

    public static func compactGridTitle(_ title: String, stripLeadingEmoji: Bool) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard stripLeadingEmoji, !trimmed.isEmpty else { return trimmed }

        var scalars = trimmed.unicodeScalars[...]
        var strippedAnyEmoji = false
        while let first = scalars.first {
            let val = first.value
            let isVariationOrJoiner = (val == 0xFE0F || val == 0xFE0E || val == 0x200D || (0x1F3FB...0x1F3FF).contains(val))
            let isEmojiChar = !first.isASCII && (first.properties.isEmojiPresentation || first.properties.isEmoji)
            if isEmojiChar || isVariationOrJoiner {
                scalars = scalars.dropFirst()
                strippedAnyEmoji = true
            } else if strippedAnyEmoji && first.properties.isWhitespace {
                scalars = scalars.dropFirst()
            } else {
                break
            }
        }

        let cleaned = String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? trimmed : cleaned
    }

    public static func layoutBlocks(
        for items: [WidgetCourseItem],
        range: WidgetTimeRange,
        filterToRange: Bool = false,
        suppressOverlappingEventsInNarrowColumns: Bool = true
    ) -> [WidgetPositionedBlock] {
        guard !items.isEmpty else { return [] }
        let total = Double(range.totalMinutes)
        let minVisibleDuration = 20

        struct NormalizedSpan {
            let item: WidgetCourseItem
            let startMin: Int
            let endMin: Int
        }

        var candidates: [WidgetCourseItem]
        if filterToRange {
            candidates = items.filter { item in
                let raw = rawMinutes(for: item)
                return raw.end > range.startMinute && raw.start < range.endMinute
            }
        } else {
            candidates = items
        }

        if suppressOverlappingEventsInNarrowColumns {
            candidates = suppressingEventsOverlappingCourses(candidates)
        }

        guard !candidates.isEmpty else { return [] }

        let spans: [NormalizedSpan] = candidates.map { item in
            let raw = rawMinutes(for: item)
            let clampedStart = max(range.startMinute, min(range.endMinute - minVisibleDuration, raw.start))
            let desiredEnd = max(clampedStart + minVisibleDuration, raw.end)
            let clampedEnd = min(range.endMinute, desiredEnd)
            return NormalizedSpan(item: item, startMin: clampedStart, endMin: clampedEnd)
        }.sorted { lhs, rhs in
            if lhs.startMin != rhs.startMin { return lhs.startMin < rhs.startMin }
            let lDur = lhs.endMin - lhs.startMin
            let rDur = rhs.endMin - rhs.startMin
            if lDur != rDur { return lDur > rDur }
            if lhs.item.isCourse != rhs.item.isCourse { return lhs.item.isCourse && !rhs.item.isCourse }
            return lhs.item.title < rhs.item.title
        }

        struct PreliminaryBlock {
            let item: WidgetCourseItem
            let startFraction: Double
            let endFraction: Double
            let laneIndex: Int
            let laneCount: Int
        }

        var preliminary: [PreliminaryBlock] = []
        var cluster: [NormalizedSpan] = []
        var clusterMaxEnd = -1

        func flushCluster(_ group: [NormalizedSpan]) {
            guard !group.isEmpty else { return }
            var laneEndTimes: [Int] = []
            var assigned: [(span: NormalizedSpan, lane: Int)] = []

            for span in group {
                if let reusableLane = laneEndTimes.firstIndex(where: { $0 <= span.startMin }) {
                    laneEndTimes[reusableLane] = span.endMin
                    assigned.append((span, reusableLane))
                } else {
                    laneEndTimes.append(span.endMin)
                    assigned.append((span, laneEndTimes.count - 1))
                }
            }

            let laneCount = max(1, laneEndTimes.count)
            for entry in assigned {
                let sFrac = max(0.0, min(1.0, Double(entry.span.startMin - range.startMinute) / total))
                let eFrac = max(sFrac + 0.001, min(1.0, Double(entry.span.endMin - range.startMinute) / total))
                preliminary.append(
                    PreliminaryBlock(
                        item: entry.span.item,
                        startFraction: sFrac,
                        endFraction: eFrac,
                        laneIndex: entry.lane,
                        laneCount: laneCount
                    )
                )
            }
        }

        for span in spans {
            if cluster.isEmpty {
                cluster.append(span)
                clusterMaxEnd = span.endMin
            } else if span.startMin < clusterMaxEnd {
                cluster.append(span)
                clusterMaxEnd = max(clusterMaxEnd, span.endMin)
            } else {
                flushCluster(cluster)
                cluster = [span]
                clusterMaxEnd = span.endMin
            }
        }
        flushCluster(cluster)

        // Compute horizontal overlap ceiling for zero vertical collisions in any lane
        return preliminary.enumerated().map { idx, blk in
            let x0 = Double(blk.laneIndex) / Double(blk.laneCount)
            let x1 = Double(blk.laneIndex + 1) / Double(blk.laneCount)
            var nextStart: Double? = nil

            for (otherIdx, other) in preliminary.enumerated() where otherIdx != idx {
                guard other.startFraction > blk.startFraction else { continue }
                let ox0 = Double(other.laneIndex) / Double(other.laneCount)
                let ox1 = Double(other.laneIndex + 1) / Double(other.laneCount)
                if ox0 < x1 - 0.0001 && x0 < ox1 - 0.0001 {
                    if let currentNext = nextStart {
                        nextStart = min(currentNext, other.startFraction)
                    } else {
                        nextStart = other.startFraction
                    }
                }
            }

            return WidgetPositionedBlock(
                item: blk.item,
                startFraction: blk.startFraction,
                endFraction: blk.endFraction,
                laneIndex: blk.laneIndex,
                laneCount: blk.laneCount,
                nextSameLaneStartFraction: nextStart
            )
        }
    }

    public static func prioritizeTodayItems(_ items: [WidgetCourseItem], limit: Int = 3) -> (visible: [WidgetCourseItem], remainingCount: Int) {
        let nonOverlapping = suppressingEventsOverlappingCourses(items)
        guard limit > 0 else { return ([], nonOverlapping.count) }
        let sorted = sortItemsChronologically(nonOverlapping)
        guard sorted.count > limit else {
            return (sorted, 0)
        }

        if let nextIndex = sorted.firstIndex(where: { $0.isOngoing || ($0.minutesUntilStart ?? -1) >= 0 }) {
            let maxStart = max(0, sorted.count - limit)
            let start = min(nextIndex, maxStart)
            let slice = Array(sorted[start..<min(sorted.count, start + limit)])
            let upcomingOrRemaining = max(0, sorted.count - start - slice.count)
            return (slice, upcomingOrRemaining)
        }

        let slice = Array(sorted.suffix(limit))
        return (slice, 0)
    }

    public static func recomputeLivePayload(_ payload: WidgetTimelinePayload, at date: Date) -> WidgetTimelinePayload {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let dateString = String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
        var working = payload

        if !working.todayDateString.isEmpty && working.todayDateString != dateString {
            if let matchedDay = working.weekSchedule.first(where: { $0.dateString == dateString }) {
                working.todayDateString = dateString
                working.todayClasses = matchedDay.courses
            } else if let nextWeek = working.nextWeekSchedule,
                      let matchedDay = nextWeek.first(where: { $0.dateString == dateString }) {
                working.currentWeek = working.nextWeekNumber ?? (working.currentWeek + 1)
                working.weekSchedule = nextWeek
                working.nextWeekSchedule = nil
                working.nextWeekNumber = nil
                working.todayDateString = dateString
                working.todayClasses = matchedDay.courses
            } else {
                // Offline snapshot has aged beyond the bundled 14-day window; clear stale day classes.
                working.todayDateString = dateString
                working.todayClasses = []
                working.nextClass = nil
                return working
            }
        }

        let nowMinutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let filteredToday = suppressingEventsOverlappingCourses(working.todayClasses)
        let updatedToday = sortItemsChronologically(filteredToday).map { item in
            var copy = item
            let bounds = rawMinutes(for: item)
            if nowMinutes >= bounds.start && nowMinutes < bounds.end {
                copy.isOngoing = true
                copy.minutesUntilStart = nil
            } else if bounds.start > nowMinutes {
                copy.isOngoing = false
                copy.minutesUntilStart = bounds.start - nowMinutes
            } else {
                copy.isOngoing = false
                copy.minutesUntilStart = nil
            }
            return copy
        }

        working.todayClasses = updatedToday
        working.nextClass = updatedToday.first(where: { $0.isOngoing || ($0.minutesUntilStart ?? -1) >= 0 })
        return working
    }

    public static func upcomingTransitionDates(
        for payload: WidgetTimelinePayload,
        from now: Date,
        maxCount: Int = 8
    ) -> [Date] {
        guard maxCount > 0 else { return [] }
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: now)
        let nextDayStart = cal.date(byAdding: .day, value: 1, to: dayStart)
        let horizon = now.addingTimeInterval(6 * 3600)

        var candidates: [Date] = [now]
        var seenSeconds: Set<Int> = [Int(now.timeIntervalSince1970)]

        func appendCandidate(_ candidate: Date) {
            guard candidate > now else { return }
            let secKey = Int(candidate.timeIntervalSince1970)
            if seenSeconds.insert(secKey).inserted {
                candidates.append(candidate)
            }
        }

        for item in payload.todayClasses {
            for timeStr in [item.startTime, item.endTime] {
                guard let mins = parseMinutes(timeStr), mins < 1440 else { continue }
                if let candidate = cal.date(byAdding: .minute, value: mins, to: dayStart),
                   candidate <= horizon {
                    appendCandidate(candidate)
                }
            }
        }

        // Always include the next midnight boundary so Day / Sunday->Monday rollovers fire at 00:00 sharp.
        if let nextDayStart {
            appendCandidate(nextDayStart)
        }

        let sorted = candidates.sorted()
        guard sorted.count > maxCount else { return sorted }

        var sliced = Array(sorted.prefix(maxCount - 1))
        if let nextDayStart, nextDayStart > now {
            let midnightSec = Int(nextDayStart.timeIntervalSince1970)
            if !sliced.contains(where: { Int($0.timeIntervalSince1970) == midnightSec }) {
                sliced.append(nextDayStart)
            } else if sorted.count >= maxCount {
                sliced.append(sorted[maxCount - 1])
            }
        } else if sorted.count >= maxCount {
            sliced.append(sorted[maxCount - 1])
        }
        return sliced.sorted()
    }
}

/// Shared data manager handling disk synchronization between main app and widget extensions.
public struct WidgetDataStore: Sendable {
    public let fileURL: URL
    private let isCustomURL: Bool

    public init(customURL: URL? = nil) {
        if let customURL {
            self.fileURL = customURL
            self.isCustomURL = true
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("ClassFlow", isDirectory: true)
            self.fileURL = dir.appendingPathComponent("widget_data.json")
            self.isCustomURL = false
        }
    }

    private var candidateURLs: [URL] {
        if isCustomURL {
            return [fileURL]
        }
        var urls = [fileURL]
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        let containerDir = homeDir.appendingPathComponent("Library/Containers/org.classflow.ClassFlow.ClassFlowWidgets/Data/Library/Application Support/ClassFlow", isDirectory: true)
        urls.append(containerDir.appendingPathComponent("widget_data.json"))
        urls.append(URL(fileURLWithPath: "/tmp/classflow_widget_data.json"))
        return urls
    }

    private static let sharedEncoder: JSONEncoder = JSONEncoder()

    public func save(_ payload: WidgetTimelinePayload) throws {
        let data = try Self.sharedEncoder.encode(payload)

        for url in candidateURLs {
            let folder = url.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Enqueues widget payload encoding and atomic writes off the main actor via a shared coalescing writer.
    public func saveAsync(_ payload: WidgetTimelinePayload, reloadTimelines: Bool = true) {
        CoalescingWidgetWriter.shared.enqueue(payload, store: self, reloadTimelines: reloadTimelines)
    }

    public func load() -> WidgetTimelinePayload {
        for url in candidateURLs {
            if FileManager.default.fileExists(atPath: url.path),
               let data = try? Data(contentsOf: url),
               let payload = try? JSONDecoder().decode(WidgetTimelinePayload.self, from: data) {
                return payload
            }
        }
        return WidgetTimelinePayload()
    }
}

private final class CoalescingWidgetWriter: @unchecked Sendable {
    static let shared = CoalescingWidgetWriter()
    private let queue = DispatchQueue(label: "org.classflow.widget.writer", qos: .utility)
    private let lock = NSLock()
    private var pending: (payload: WidgetTimelinePayload, store: WidgetDataStore, reloadTimelines: Bool)?
    private var isScheduled = false

    func enqueue(_ payload: WidgetTimelinePayload, store: WidgetDataStore, reloadTimelines: Bool) {
        let shouldSchedule: Bool = lock.withLock {
            let shouldReload = reloadTimelines || (pending?.reloadTimelines ?? false)
            pending = (payload, store, shouldReload)
            if isScheduled { return false }
            isScheduled = true
            return true
        }
        guard shouldSchedule else { return }
        queue.async { [weak self] in
            self?.drain()
        }
    }

    private func drain() {
        while true {
            let work: (payload: WidgetTimelinePayload, store: WidgetDataStore, reloadTimelines: Bool)? = lock.withLock {
                guard let next = pending else {
                    isScheduled = false
                    return nil
                }
                pending = nil
                return next
            }
            guard let work else { break }
            try? work.store.save(work.payload)
            if work.reloadTimelines && Bundle.main.bundleIdentifier != nil {
                DispatchQueue.main.async {
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
        }
    }
}
