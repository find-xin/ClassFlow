import Foundation
import CoreGraphics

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

    public static func gridCardTypography(
        height: CGFloat,
        width: CGFloat,
        isDenseWidth: Bool,
        isCourse: Bool,
        hasFooter: Bool,
        laneCount: Int,
        title: String? = nil,
        leadingPadding: CGFloat = 0,
        trailingPadding: CGFloat = 0
    ) -> WidgetGridCardTypography {
        let base = baseGridCardTypography(
            height: height,
            width: width,
            isDenseWidth: isDenseWidth,
            isCourse: isCourse,
            hasFooter: hasFooter,
            laneCount: laneCount
        )

        // Give the title priority when sacrificing the footer lets it occupy more lines.
        // This removes the remaining "space is available, but the title is still ellipsized" cases.
        guard let title, !title.isEmpty, base.showFooter, hasFooter else { return base }
        let textWidth = max(1, width - leadingPadding - trailingPadding)
        // Account for the card's minimum scale factor: SwiftUI may shrink one line slightly
        // instead of wrapping, so only yield the footer when the scaled title still needs more lines.
        let requiredLines = estimatedTitleLineCount(
            title,
            fontSize: base.titleFontSize * base.minimumScaleFactor,
            availableWidth: textWidth
        )
        guard requiredLines > base.titleLineLimit else { return base }

        let withoutFooter = baseGridCardTypography(
            height: height,
            width: width,
            isDenseWidth: isDenseWidth,
            isCourse: isCourse,
            hasFooter: false,
            laneCount: laneCount
        )
        return withoutFooter.titleLineLimit > base.titleLineLimit ? withoutFooter : base
    }

    private static func baseGridCardTypography(
        height: CGFloat,
        width: CGFloat,
        isDenseWidth: Bool,
        isCourse: Bool,
        hasFooter: Bool,
        laneCount: Int
    ) -> WidgetGridCardTypography {
        if height >= 30 {
            let padV: CGFloat = 2.5
            // Grow the title font on taller cards instead of only adding more tiny lines.
            let sizeTier: CGFloat = height >= 70 ? 2 : (height >= 52 ? 1 : 0)
            let fontSize: CGFloat = (isDenseWidth ? 8.0 : 8.5) + sizeTier * 1.0
            let footerFontSize: CGFloat = (isDenseWidth ? 6.5 : 7.0) + (sizeTier >= 1 ? 0.5 : 0)
            let estLineH: CGFloat = fontSize * 1.2
            let footerReserve: CGFloat = hasFooter ? (footerFontSize + 3.5) : 0.0
            let availH = max(0, height - padV * 2 - footerReserve)
            let lines = max(1, Int(floor((availH + 0.5) / estLineH)))
            return WidgetGridCardTypography(
                showsTitle: true,
                titleFontSize: fontSize,
                titleLineLimit: lines,
                lineSpacing: -0.5,
                showFooter: hasFooter,
                footerFontSize: footerFontSize,
                paddingVertical: padV,
                minimumScaleFactor: lines >= 2 ? 0.85 : 0.80
            )
        } else if height >= 19 {
            let padV: CGFloat = 1.5
            let fontSize: CGFloat = isDenseWidth ? 7.5 : 8.0
            let estLineH: CGFloat = isDenseWidth ? 9.0 : 9.6
            // Prioritize multi-line title at 20-29pt; only show footer for courses with tight room metadata if >= 26pt
            let allowFooter = isCourse && hasFooter && height >= 26 && width >= 30
            let footerReserve: CGFloat = allowFooter ? 8.5 : 0.0
            let availH = max(0, height - padV * 2 - footerReserve)
            let lines = max(1, Int(floor((availH + 0.5) / estLineH)))
            return WidgetGridCardTypography(
                showsTitle: true,
                titleFontSize: fontSize,
                titleLineLimit: lines,
                lineSpacing: -0.5,
                showFooter: allowFooter,
                footerFontSize: 6.5,
                paddingVertical: padV,
                minimumScaleFactor: lines >= 2 ? 0.84 : 0.80
            )
        } else if height >= 10 || laneCount == 1 {
            return WidgetGridCardTypography(
                showsTitle: true,
                titleFontSize: isDenseWidth ? 6.8 : 7.2,
                titleLineLimit: 1,
                lineSpacing: 0,
                showFooter: false,
                footerFontSize: 6.5,
                paddingVertical: 0.5,
                minimumScaleFactor: 0.78
            )
        } else {
            return WidgetGridCardTypography(
                showsTitle: false,
                titleFontSize: 6.5,
                titleLineLimit: 1,
                lineSpacing: 0,
                showFooter: false,
                footerFontSize: 6.5,
                paddingVertical: 0.5,
                minimumScaleFactor: 0.78
            )
        }
    }

    /// Conservative glyph-width estimate used only to decide whether the footer should yield to the title.
    public static func estimatedTitleLineCount(
        _ title: String,
        fontSize: CGFloat,
        availableWidth: CGFloat
    ) -> Int {
        guard !title.isEmpty, fontSize > 0, availableWidth > 0 else { return 1 }
        var lines = 1
        var usedWidth: CGFloat = 0
        for scalar in title.unicodeScalars {
            let glyphWidth = estimatedGlyphWidth(scalar, fontSize: fontSize)
            if usedWidth > 0, usedWidth + glyphWidth > availableWidth {
                lines += 1
                usedWidth = glyphWidth
            } else {
                usedWidth += glyphWidth
            }
        }
        return lines
    }

    private static func estimatedGlyphWidth(_ scalar: Unicode.Scalar, fontSize: CGFloat) -> CGFloat {
        switch scalar.value {
        case 0x20:
            return fontSize * 0.35
        case 0x21...0x7E:
            return fontSize * 0.56
        case 0x3000, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF:
            return fontSize
        default:
            return fontSize * 0.78
        }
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

    public static func minutesFromMidnight(for date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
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

        // Group blocks by horizontal column slot and keep start-sorted arrays. Each block only
        // needs the earliest later start in columns whose x-range overlaps its own, avoiding the
        // previous O(n²) nested scan on dense schedules.
        let columnsBySlot: [String: [PreliminaryBlock]] = Dictionary(grouping: preliminary) { blk in
            "\(blk.laneIndex)/\(blk.laneCount)"
        }
        let columns: [[PreliminaryBlock]] = columnsBySlot.keys.sorted().compactMap { key in
            columnsBySlot[key]?.sorted { $0.startFraction < $1.startFraction }
        }

        return preliminary.map { blk in
            let x0 = Double(blk.laneIndex) / Double(blk.laneCount)
            let x1 = Double(blk.laneIndex + 1) / Double(blk.laneCount)
            var nextStart: Double? = nil

            for column in columns {
                guard let first = column.first else { continue }
                let ox0 = Double(first.laneIndex) / Double(first.laneCount)
                let ox1 = Double(first.laneIndex + 1) / Double(first.laneCount)
                guard ox0 < x1 - 0.0001 && x0 < ox1 - 0.0001 else { continue }
                var lo = 0
                var hi = column.count
                while lo < hi {
                    let mid = (lo + hi) / 2
                    if column[mid].startFraction > blk.startFraction {
                        hi = mid
                    } else {
                        lo = mid + 1
                    }
                }
                if lo < column.count {
                    let candidate = column[lo].startFraction
                    nextStart = nextStart.map { min($0, candidate) } ?? candidate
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
        let active = sorted.filter { $0.isOngoing || ($0.minutesUntilStart ?? -1) >= 0 }
        guard !active.isEmpty else { return ([], 0) }
        let visible = Array(active.prefix(limit))
        return (visible, max(0, active.count - visible.count))
    }

    /// Returns the stable IDs of blocks that should be wrapped in `Link`. Normal grids link every
    /// card; grids over `maxLinks` blocks keep at most `maxLinks` course links and render routine
    /// events (and excess courses) as static cards so WidgetKit stays within its archiving budget.
    public static func gridLinkableItemIDs(
        blocksByDay: [[WidgetPositionedBlock]],
        maxLinks: Int = 36
    ) -> Set<String> {
        let total = blocksByDay.reduce(0) { $0 + $1.count }
        guard maxLinks > 0 else { return [] }
        if total <= maxLinks {
            return Set(blocksByDay.flatMap { $0.map(\.item.id) })
        }
        var linked = Set<String>()
        linked.reserveCapacity(maxLinks)
        for blocks in blocksByDay {
            for block in blocks where block.item.isCourse {
                linked.insert(block.item.id)
                if linked.count >= maxLinks { return linked }
            }
        }
        return linked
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
                // Offline snapshot has aged beyond the bundled 14-day window; clear the stale day
                // and week schedules so widgets never keep rendering an expired timetable.
                working.todayDateString = dateString
                working.todayClasses = []
                working.nextClass = nil
                working.weekSchedule = []
                working.nextWeekNumber = nil
                working.nextWeekSchedule = nil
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
        maxCount: Int = 48,
        lookaheadMinutes: Int? = nil
    ) -> [Date] {
        guard maxCount > 0 else { return [] }
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: now)
        let nextDayStart = cal.date(byAdding: .day, value: 1, to: dayStart)
        let horizon: Date? = lookaheadMinutes.map { now.addingTimeInterval(TimeInterval(max(0, $0) * 60)) }

        var candidates: [Date] = [now]
        var seenSeconds: Set<Int> = [Int(now.timeIntervalSince1970)]

        func appendCandidate(_ candidate: Date) {
            guard candidate > now else { return }
            if let horizon, candidate > horizon { return }
            let secKey = Int(candidate.timeIntervalSince1970)
            if seenSeconds.insert(secKey).inserted {
                candidates.append(candidate)
            }
        }

        // Cover every remaining start/end transition of the day. The old 6-hour horizon
        // silently dropped evening entries when the widget refreshed in the morning.
        for item in payload.todayClasses {
            for timeStr in [item.startTime, item.endTime] {
                guard let mins = parseMinutes(timeStr), mins < 1440 else { continue }
                if let candidate = cal.date(byAdding: .minute, value: mins, to: dayStart) {
                    appendCandidate(candidate)
                }
            }
        }

        // Always include the next midnight boundary so Day / Sunday->Monday rollovers fire at 00:00 sharp.
        if let nextDayStart {
            let midnightSec = Int(nextDayStart.timeIntervalSince1970)
            if seenSeconds.insert(midnightSec).inserted {
                candidates.append(nextDayStart)
            }
            // Include tomorrow's transitions too, so a timeline built before midnight keeps
            // updating through the first day even if WidgetKit delays the post-midnight reload.
            let comps = cal.dateComponents([.year, .month, .day], from: nextDayStart)
            let tomorrowString = String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
            let tomorrowItems = (payload.weekSchedule + (payload.nextWeekSchedule ?? []))
                .filter { $0.dateString == tomorrowString }
                .flatMap(\.courses)
            for item in tomorrowItems {
                for timeStr in [item.startTime, item.endTime] {
                    guard let mins = parseMinutes(timeStr), mins < 1440 else { continue }
                    if let candidate = cal.date(byAdding: .minute, value: mins, to: nextDayStart) {
                        guard nextDayStart > now else { continue }
                        if let horizon, candidate > horizon { continue }
                        let secKey = Int(candidate.timeIntervalSince1970)
                        if seenSeconds.insert(secKey).inserted {
                            candidates.append(candidate)
                        }
                    }
                }
            }
        }

        let sorted = candidates.sorted()
        guard sorted.count > maxCount else { return sorted }
        // Keep the nearest transitions (always including `now`) within the bounded entry budget;
        // the midnight fallback refresh still fires at 00:00:05 if midnight is trimmed from a
        // densely packed near-term window.
        return Array(sorted.prefix(maxCount))
    }

    /// Returns the earlier of the periodic fallback refresh and the next midnight rollover (00:00:05).
    /// Previously the provider anchored refresh to the last entry (often midnight), leaving sparse
    /// timelines stuck on an afternoon entry for hours.
    public static func nextTimelineRefreshDate(
        from now: Date,
        fallbackMinutes: Int = 15,
        calendar: Calendar = .current
    ) -> Date {
        let fallback = calendar.date(byAdding: .minute, value: max(1, fallbackMinutes), to: now)
            ?? now.addingTimeInterval(900)
        let nextMidnight = calendar.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 0, second: 5),
            matchingPolicy: .nextTime
        ) ?? fallback
        return min(fallback, nextMidnight)
    }
}
