import Foundation
import ClassFlowCore

/// Validates edited section times before they reach `Semester.sections` or `TimetableProfile.sections`.
/// Invalid values used to save silently and shift timetable card coordinates off the section axis.
enum SectionTimeValidator {
    static func minutes(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              parts[0].count == 2,
              parts[1].count == 2,
              parts[0].allSatisfy(\.isNumber),
              parts[1].allSatisfy(\.isNumber),
              let minutes = SharedFormatters.parseClockMinutes(trimmed) else {
            return nil
        }
        return minutes
    }

    static func errorMessage(sections: [(start: String, end: String)]) -> String? {
        guard !sections.isEmpty else { return "至少保留 1 节课程时间" }
        var previousEnd: Int?
        for (index, section) in sections.enumerated() {
            let label = "第 \(index + 1) 节"
            guard let start = minutes(section.start), let end = minutes(section.end) else {
                return "\(label)时间格式无效，请使用 24 小时制 HH:mm（例如 08:00）"
            }
            guard end > start else {
                return "\(label)结束时间必须晚于开始时间"
            }
            if let previousEnd, start < previousEnd {
                return "\(label)开始时间不能早于上一节结束时间"
            }
            previousEnd = end
        }
        return nil
    }

    static func errorMessage(sections: [SectionTime]) -> String? {
        errorMessage(sections: sections.map { (start: $0.startTime, end: $0.endTime) })
    }
}
