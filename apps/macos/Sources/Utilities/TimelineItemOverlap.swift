import Foundation
import ClassFlowCore

/// Nonisolated time/section overlap rule shared by the timetable canvas and reminder planning.
/// Keeping it outside the SwiftUI view type lets background notification planning use the same
/// course-over-event precedence without hopping to the main actor.
enum TimelineItemOverlap {
    static func itemsOverlap(
        _ a: TimelineItem,
        _ b: TimelineItem,
        sections: [SectionTime] = []
    ) -> Bool {
        if let aMin = minutesRange(for: a, sections: sections),
           let bMin = minutesRange(for: b, sections: sections) {
            return (aMin.start < bMin.end) && (bMin.start < aMin.end)
        }

        let aRange = min(a.startSection, a.endSection)...max(a.startSection, a.endSection)
        let bRange = min(b.startSection, b.endSection)...max(b.startSection, b.endSection)
        return aRange.overlaps(bRange)
    }

    static func minutesRange(
        for item: TimelineItem,
        sections: [SectionTime]
    ) -> (start: Int, end: Int)? {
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
}
