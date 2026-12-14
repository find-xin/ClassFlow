import Foundation

/// Shared display formatters normalizing schedule section ranges and recurrence labels across macOS views.
public enum ScheduleDisplayFormatters {
    public static func frequencyLabel(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "none" else { return nil }
        switch trimmed.lowercased() {
        case "daily", "每天":
            return "每天"
        case "workdays", "工作日":
            return "工作日"
        case "weekends", "周末":
            return "周末"
        case "weekly", "每周":
            return "每周"
        case "biweekly", "双周", "隔周":
            return "每两周"
        case "monthly", "每月":
            return "每月"
        case "customdays":
            return "自定义日期"
        case "customweeks":
            return "自定义周次"
        default:
            return trimmed
        }
    }

    public static func sectionRangeLabel(start: Int, end: Int, spaced: Bool = false) -> String {
        let gap = spaced ? " " : ""
        if start == end {
            return "第\(gap)\(start)\(gap)节"
        }
        return "第\(gap)\(start)-\(end)\(gap)节"
    }
}
