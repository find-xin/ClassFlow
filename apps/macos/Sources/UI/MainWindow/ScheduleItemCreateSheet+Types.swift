import SwiftUI
import ClassFlowCore

extension ScheduleItemCreateSheet {
    public enum ItemMode: String, CaseIterable, Identifiable {
        case event = "日程"
        case task = "待办"
        public var id: String { rawValue }
    }

    public enum EventTimeMode: String, CaseIterable, Identifiable {
        case bySection = "按作息节次"
        case byTime = "按具体时间"
        public var id: String { rawValue }
    }

    public enum EventFrequency: String, CaseIterable, Identifiable {
        case none = "不重复"
        case daily = "每天"
        case workdays = "工作日 (周一至周五)"
        case weekends = "周末 (周六周日)"
        case weekly = "每周"
        case biweekly = "每两周"
        case monthly = "每月"
        case customDays = "自定义每周某几天"
        case customWeeks = "按周次重复"
        public var id: String { rawValue }

        public var internalCode: String {
            switch self {
            case .none: return "none"
            case .daily: return "daily"
            case .workdays: return "workdays"
            case .weekends: return "weekends"
            case .weekly: return "weekly"
            case .biweekly: return "biweekly"
            case .monthly: return "monthly"
            case .customDays: return "customDays"
            case .customWeeks: return "customWeeks"
            }
        }

        public init(internalCode: String) {
            let norm = AppState.normalizeFrequency(internalCode)
            switch norm {
            case "daily": self = .daily
            case "workdays": self = .workdays
            case "weekends": self = .weekends
            case "weekly": self = .weekly
            case "biweekly": self = .biweekly
            case "monthly": self = .monthly
            case "customDays": self = .customDays
            case "customWeeks": self = .customWeeks
            default: self = .none
            }
        }
    }

    public enum AlertOption: String, CaseIterable, Identifiable {
        case none = "无提醒"
        case atTime = "日程开始时"
        case min5 = "提前 5 分钟"
        case min10 = "提前 10 分钟"
        case custom = "保留自定义提醒"
        case min15 = "提前 15 分钟"
        case min30 = "提前 30 分钟"
        case hour1 = "提前 1 小时"
        case day1 = "提前 1 天"
        public var id: String { rawValue }

        public var minutesBefore: Int? {
            switch self {
            case .none: return nil
            case .atTime: return 0
            case .min5: return 5
            case .min10: return 10
            case .custom: return nil
            case .min15: return 15
            case .min30: return 30
            case .hour1: return 60
            case .day1: return 1440
            }
        }

        public init(minutesBefore: Int?) {
            switch minutesBefore {
            case 0: self = .atTime
            case 5: self = .min5
            case 10: self = .min10
            case 15: self = .min15
            case 30: self = .min30
            case 60: self = .hour1
            case 1440: self = .day1
            case nil: self = .none
            default: self = .custom
            }
        }

        public func resolvedMinutes(preserving value: Int?) -> Int? {
            self == .custom ? value : minutesBefore
        }
    }
}
