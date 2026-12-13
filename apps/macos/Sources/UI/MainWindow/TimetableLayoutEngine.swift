import SwiftUI
import ClassFlowCore

/// Pure geometric layout, time-axis, and conflict-lane clustering calculations for `TimetableGridView`.
extension TimetableGridView {
    struct CardLayoutInfo: Identifiable {
        let id: String
        let item: TimelineItem
        let topOffset: CGFloat
        let cardHeight: CGFloat
        let cardWidth: CGFloat
        let xOffset: CGFloat
    }

    private struct ItemMetric {
        let item: TimelineItem
        let yTop: CGFloat
        let yBottom: CGFloat
        let height: CGFloat
    }

    static func expandedSections(base: [SectionTime], occurrences: [TimelineItem]) -> [SectionTime] {
        var result = base
        let baseFirstStart = parseTimeToMinutes(base.first?.startTime ?? "08:00") ?? 480
        let baseLastEnd = parseTimeToMinutes(base.last?.endTime ?? "21:30") ?? 1290

        var earliestStart = baseFirstStart
        var latestEnd = baseLastEnd
        var maxOccurrenceSection = 0

        for item in occurrences where !item.isAllDay {
            if item.endSection > maxOccurrenceSection {
                maxOccurrenceSection = item.endSection
            }
            if let sStr = item.startTime, let sM = parseTimeToMinutes(sStr) {
                if sM < earliestStart {
                    earliestStart = sM
                }
            }
            if let eStr = item.endTime, let eM = parseTimeToMinutes(eStr) {
                if eM > latestEnd {
                    latestEnd = eM
                }
            }
        }

        if earliestStart < baseFirstStart {
            let earlyStartStr = SharedFormatters.formatClock(earliestStart)
            let earlySec = SectionTime(section: 0, startTime: earlyStartStr, endTime: base.first?.startTime ?? "08:00")
            result.insert(earlySec, at: 0)
        }

        // Accommodate any course whose endSection is beyond the base section count
        if let lastSec = result.filter({ $0.section < 90 }).last, maxOccurrenceSection > lastSec.section {
            var currentSec = lastSec.section
            var currentEnd = parseTimeToMinutes(lastSec.endTime) ?? 1290
            while currentSec < maxOccurrenceSection {
                currentSec += 1
                let nextStart = currentEnd + 10
                let nextEnd = nextStart + 45
                let sStr = SharedFormatters.formatClock(nextStart % 1440)
                let eStr = SharedFormatters.formatClock(nextEnd % 1440)
                result.append(SectionTime(section: currentSec, startTime: sStr, endTime: eStr))
                currentEnd = nextEnd
            }
        }

        let updatedLastEnd = parseTimeToMinutes(result.last?.endTime ?? "21:30") ?? 1290
        if latestEnd > updatedLastEnd {
            let lateEndStr = latestEnd >= 1440 ? "24:00" : SharedFormatters.formatClock(latestEnd)
            let lateSec = SectionTime(section: 99, startTime: result.last?.endTime ?? "21:30", endTime: lateEndStr)
            result.append(lateSec)
        }

        return result
    }

    static func parseTimeToMinutes(_ timeStr: String) -> Int? {
        let utf8 = timeStr.utf8
        if utf8.count >= 5 {
            var idx = utf8.startIndex
            let b0 = utf8[idx]; idx = utf8.index(after: idx)
            let b1 = utf8[idx]; idx = utf8.index(after: idx)
            let b2 = utf8[idx]; idx = utf8.index(after: idx)
            let b3 = utf8[idx]; idx = utf8.index(after: idx)
            let b4 = utf8[idx]
            if b2 == 0x3A,
               b0 >= 0x30, b0 <= 0x39,
               b1 >= 0x30, b1 <= 0x39,
               b3 >= 0x30, b3 <= 0x39,
               b4 >= 0x30, b4 <= 0x39 {
                return (Int(b0 - 0x30) * 10 + Int(b1 - 0x30)) * 60
                    + (Int(b3 - 0x30) * 10 + Int(b4 - 0x30))
            }
        }
        return SharedFormatters.parseClockMinutes(timeStr)
    }

    static func sectionMinuteRanges(for sections: [SectionTime]) -> [(start: Int, end: Int)] {
        sections.compactMap { s in
            guard let sM = parseTimeToMinutes(s.startTime), let eM = parseTimeToMinutes(s.endTime) else { return nil }
            return (sM, eM)
        }
    }

    static func yOffset(forMinutes minutes: Int, sections: [SectionTime], periodHeight: CGFloat, periodSpacing: CGFloat) -> CGFloat {
        yOffset(
            forMinutes: minutes,
            sectionRanges: sectionMinuteRanges(for: sections),
            periodHeight: periodHeight,
            periodSpacing: periodSpacing
        )
    }

    static func yOffset(
        forMinutes minutes: Int,
        sectionRanges secTimes: [(start: Int, end: Int)],
        periodHeight: CGFloat,
        periodSpacing: CGFloat
    ) -> CGFloat {
        guard !secTimes.isEmpty else {
            return 0
        }

        let firstStart = secTimes.first!.start
        let lastEnd = secTimes.last!.end
        let totalSections = secTimes.count

        if minutes <= firstStart {
            return 0
        }

        if minutes >= lastEnd {
            let lastY = CGFloat(totalSections - 1) * (periodHeight + periodSpacing) + periodHeight
            return lastY
        }

        for (idx, st) in secTimes.enumerated() {
            let yTop = CGFloat(idx) * (periodHeight + periodSpacing)
            let yBottom = yTop + periodHeight

            if minutes >= st.start && minutes <= st.end {
                let span = CGFloat(max(1, st.end - st.start))
                let frac = CGFloat(minutes - st.start) / span
                return yTop + frac * periodHeight
            }

            if idx + 1 < secTimes.count {
                let nextSt = secTimes[idx + 1]
                if minutes > st.end && minutes < nextSt.start {
                    let breakSpan = CGFloat(max(1, nextSt.start - st.end))
                    let frac = CGFloat(minutes - st.end) / breakSpan
                    return yBottom + frac * periodSpacing
                }
            }
        }

        return CGFloat(totalSections - 1) * (periodHeight + periodSpacing)
    }

    public nonisolated static func slotIndex(
        forY y: CGFloat,
        periodHeight: CGFloat,
        periodSpacing: CGFloat,
        sectionCount: Int
    ) -> Int? {
        guard sectionCount > 0, periodHeight > 0 else { return nil }
        let stride = periodHeight + max(0, periodSpacing)
        guard stride > 0 else { return nil }
        let totalHeight = CGFloat(sectionCount) * periodHeight + CGFloat(max(0, sectionCount - 1)) * max(0, periodSpacing)
        guard y >= 0, y < totalHeight else { return nil }
        return min(sectionCount - 1, max(0, Int(floor(y / stride))))
    }

    static func itemsOverlap(_ a: TimelineItem, _ b: TimelineItem, sections: [SectionTime] = []) -> Bool {
        func minutesRange(for item: TimelineItem) -> (start: Int, end: Int)? {
            if let s = item.startTime, let e = item.endTime,
               let sm = parseTimeToMinutes(s), let em = parseTimeToMinutes(e), em > sm {
                return (sm, em)
            }
            var firstMatch: SectionTime?
            var lastMatch: SectionTime?
            for sec in sections where sec.section >= item.startSection && sec.section <= item.endSection {
                if firstMatch == nil { firstMatch = sec }
                lastMatch = sec
            }
            if let first = firstMatch, let last = lastMatch,
               let sm = parseTimeToMinutes(first.startTime), let em = parseTimeToMinutes(last.endTime), em > sm {
                return (sm, em)
            }
            if let s = item.startTime, let sm = parseTimeToMinutes(s) {
                return (sm, sm + 45)
            }
            return nil
        }

        if let aMin = minutesRange(for: a), let bMin = minutesRange(for: b) {
            return (aMin.start < bMin.end) && (bMin.start < aMin.end)
        }

        let aRange = min(a.startSection, a.endSection)...max(a.startSection, a.endSection)
        let bRange = min(b.startSection, b.endSection)...max(b.startSection, b.endSection)
        return aRange.overlaps(bRange)
    }

    static func computeDayLayout(
        items: [TimelineItem],
        sections: [SectionTime],
        columnWidth: CGFloat,
        periodHeight: CGFloat,
        periodSpacing: CGFloat,
        selectedOccurrenceId: String? = nil
    ) -> [CardLayoutInfo] {
        guard !items.isEmpty else { return [] }

        // 1. Active courses (current-week, non-cancelled) suppress overlapping calendar events
        //    UNLESS that event is explicitly selected (e.g., opened from a reminder notification).
        // 2. Surviving active items take absolute precedence over non-current week courses.
        let activeCourses = items.filter { $0.sourceType == .course && $0.isCurrentWeek && $0.status != .cancelled }
        let activeItems = items.filter { item in
            guard item.isCurrentWeek else { return false }
            if item.sourceType == .calendarEvent && item.id != selectedOccurrenceId {
                let overlapsActiveCourse = activeCourses.contains { course in
                    itemsOverlap(item, course, sections: sections)
                }
                if overlapsActiveCourse { return false }
            }
            return true
        }
        let nonCurrentItems = items.filter { !$0.isCurrentWeek }

        var displayItems = activeItems
        for nonCurr in nonCurrentItems {
            let overlapsActive = activeItems.contains { act in
                itemsOverlap(nonCurr, act, sections: sections)
            }
            if !overlapsActive {
                let overlapsExistingNonCurr = displayItems.contains { disp in
                    !disp.isCurrentWeek && itemsOverlap(disp, nonCurr, sections: sections)
                }
                if !overlapsExistingNonCurr {
                    displayItems.append(nonCurr)
                }
            }
        }

        let sectionLookup = buildSectionLookup(sections)

        var metrics: [ItemMetric] = []
        metrics.reserveCapacity(displayItems.count)
        for item in displayItems {
            let range = yRange(
                for: item,
                sectionsCount: sections.count,
                sectionRanges: sectionLookup.ranges,
                sectionIndexByNumber: sectionLookup.indexByNumber,
                periodHeight: periodHeight,
                periodSpacing: periodSpacing
            )
            metrics.append(ItemMetric(
                item: item,
                yTop: range.yTop,
                yBottom: range.yBottom,
                height: max(24, range.yBottom - range.yTop)
            ))
        }

        let sorted = metrics.sorted {
            if abs($0.yTop - $1.yTop) > 1.0 {
                return $0.yTop < $1.yTop
            }
            return $0.height > $1.height
        }

        var clusters: [[ItemMetric]] = []
        var currentCluster: [ItemMetric] = []
        var currentClusterBottom: CGFloat = -1

        for m in sorted {
            if currentCluster.isEmpty {
                currentCluster.append(m)
                currentClusterBottom = m.yBottom
            } else {
                if m.yTop < currentClusterBottom - 1.0 {
                    currentCluster.append(m)
                    currentClusterBottom = max(currentClusterBottom, m.yBottom)
                } else {
                    clusters.append(currentCluster)
                    currentCluster = [m]
                    currentClusterBottom = m.yBottom
                }
            }
        }
        if !currentCluster.isEmpty {
            clusters.append(currentCluster)
        }

        var result: [CardLayoutInfo] = []
        for cluster in clusters {
            var colEnds: [CGFloat] = []
            var assignedCols: [String: Int] = [:]

            for m in cluster {
                var placedCol: Int? = nil
                for c in 0..<colEnds.count {
                    if m.yTop >= colEnds[c] - 1.0 {
                        placedCol = c
                        colEnds[c] = m.yBottom
                        break
                    }
                }
                if let c = placedCol {
                    assignedCols[m.item.id] = c
                } else {
                    let newCol = colEnds.count
                    colEnds.append(m.yBottom)
                    assignedCols[m.item.id] = newCol
                }
            }

            let clusterColCount = max(1, colEnds.count)
            let spacing: CGFloat = 2
            let totalSpacing = CGFloat(clusterColCount - 1) * spacing
            let cardWidth = max(20, (columnWidth - totalSpacing) / CGFloat(clusterColCount))

            for m in cluster {
                let col = assignedCols[m.item.id] ?? 0
                let xOffset = CGFloat(col) * (cardWidth + spacing)
                result.append(CardLayoutInfo(
                    id: m.item.id,
                    item: m.item,
                    topOffset: m.yTop,
                    cardHeight: m.height,
                    cardWidth: cardWidth,
                    xOffset: xOffset
                ))
            }
        }

        return result
    }

    private static func buildSectionLookup(_ sections: [SectionTime]) -> (ranges: [(start: Int, end: Int)], indexByNumber: [Int: Int]) {
        var ranges: [(start: Int, end: Int)] = []
        ranges.reserveCapacity(sections.count)
        var indexByNumber: [Int: Int] = [:]
        for (idx, s) in sections.enumerated() {
            indexByNumber[s.section] = idx
            if let sM = parseTimeToMinutes(s.startTime), let eM = parseTimeToMinutes(s.endTime) {
                ranges.append((sM, eM))
            }
        }
        return (ranges, indexByNumber)
    }

    private static func yRange(
        for item: TimelineItem,
        sectionsCount: Int,
        sectionRanges: [(start: Int, end: Int)],
        sectionIndexByNumber: [Int: Int],
        periodHeight: CGFloat,
        periodSpacing: CGFloat
    ) -> (yTop: CGFloat, yBottom: CGFloat) {
        if let sTime = item.startTime, let eTime = item.endTime,
           let sM = parseTimeToMinutes(sTime), let eM = parseTimeToMinutes(eTime), eM > sM {
            let yTop = yOffset(forMinutes: sM, sectionRanges: sectionRanges, periodHeight: periodHeight, periodSpacing: periodSpacing)
            var yBottom = yOffset(forMinutes: eM, sectionRanges: sectionRanges, periodHeight: periodHeight, periodSpacing: periodSpacing)
            let minH: CGFloat = 28
            if yBottom - yTop < minH {
                yBottom = yTop + minH
            }
            return (yTop, yBottom)
        }
        let sIdx = sectionIndexByNumber[item.startSection] ?? max(0, min(sectionsCount - 1, item.startSection - 1))
        let eIdx = sectionIndexByNumber[item.endSection] ?? max(sIdx, min(sectionsCount - 1, item.endSection - 1))
        let yTop = CGFloat(sIdx) * (periodHeight + periodSpacing)
        let span = CGFloat(eIdx - sIdx + 1)
        let h = span * periodHeight + (span - 1) * periodSpacing
        return (yTop, yTop + h)
    }

    /// Computes vertical scroll offset (`y`) so a deep-linked or reminder-opened occurrence
    /// centers comfortably in the visible viewport above the floating bottom tab bar.
    public static func targetScrollOffsetY(
        for item: TimelineItem,
        sections: [SectionTime],
        periodHeight: CGFloat,
        periodSpacing: CGFloat,
        viewportHeight: CGFloat,
        bottomPadding: CGFloat = 72
    ) -> CGFloat {
        guard !item.isAllDay, !sections.isEmpty, viewportHeight > 0 else { return 0 }

        let lookup = buildSectionLookup(sections)
        let range = yRange(
            for: item,
            sectionsCount: sections.count,
            sectionRanges: lookup.ranges,
            sectionIndexByNumber: lookup.indexByNumber,
            periodHeight: periodHeight,
            periodSpacing: periodSpacing
        )

        let totalGridHeight = CGFloat(sections.count) * periodHeight + CGFloat(max(0, sections.count - 1)) * periodSpacing
        let totalContentHeight = 8 + totalGridHeight + bottomPadding
        let cardCenterY = 4 + (range.yTop + range.yBottom) / 2
        let usableHeight = max(80, viewportHeight - 48)
        let maxScrollY = max(0, totalContentHeight - viewportHeight)
        return min(maxScrollY, max(0, cardCenterY - usableHeight / 2))
    }
}
