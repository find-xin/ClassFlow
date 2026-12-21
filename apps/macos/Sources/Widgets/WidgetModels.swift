import Foundation
import CoreGraphics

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
    public var weekDisplayMode: String // Large: "smart", "coursesOnly", "focusedGrid"
    public var weekTimeRangeMode: String // Large: "auto" or "fullDay"
    public var extraLargeDisplayMode: String // ExtraLarge: "smart", "coursesOnly", "focusedGrid"
    public var extraLargeTimeRangeMode: String // ExtraLarge: "auto" or "fullDay"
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

    public static func normalizedWeekTimeRangeMode(_ raw: String) -> String {
        raw == "fullDay" ? "fullDay" : "auto"
    }

    /// Resolves the per-family display mode (Large and ExtraLarge can be configured independently).
    public func resolvedDisplayMode(forExtraLarge isExtraLarge: Bool) -> String {
        Self.normalizedWeekDisplayMode(isExtraLarge ? extraLargeDisplayMode : weekDisplayMode)
    }

    public func resolvedTimeRangeMode(forExtraLarge isExtraLarge: Bool) -> String {
        Self.normalizedWeekTimeRangeMode(isExtraLarge ? extraLargeTimeRangeMode : weekTimeRangeMode)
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
        extraLargeDisplayMode: String? = nil,
        extraLargeTimeRangeMode: String? = nil,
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
        self.weekTimeRangeMode = Self.normalizedWeekTimeRangeMode(weekTimeRangeMode)
        self.extraLargeDisplayMode = Self.normalizedWeekDisplayMode(extraLargeDisplayMode ?? weekDisplayMode)
        self.extraLargeTimeRangeMode = Self.normalizedWeekTimeRangeMode(extraLargeTimeRangeMode ?? weekTimeRangeMode)
        self.headerColorHex = headerColorHex
        self.cardOpacity = cardOpacity
        self.cardCornerRadius = cardCornerRadius
        self.showAtPrefixForRoom = showAtPrefixForRoom
    }

    enum CodingKeys: String, CodingKey {
        case semesterName, currentWeek, todayDateString, nextClass, todayClasses
        case weekSchedule, nextWeekNumber, nextWeekSchedule, lastUpdated, weekDisplayMode, weekTimeRangeMode
        case extraLargeDisplayMode, extraLargeTimeRangeMode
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
        self.weekTimeRangeMode = Self.normalizedWeekTimeRangeMode(rawRange)
        // Legacy snapshots stored one shared mode for both L and XL; inherit it for ExtraLarge.
        let rawExtraDisplay = try container.decodeIfPresent(String.self, forKey: .extraLargeDisplayMode) ?? self.weekDisplayMode
        self.extraLargeDisplayMode = Self.normalizedWeekDisplayMode(rawExtraDisplay)
        let rawExtraRange = try container.decodeIfPresent(String.self, forKey: .extraLargeTimeRangeMode) ?? self.weekTimeRangeMode
        self.extraLargeTimeRangeMode = Self.normalizedWeekTimeRangeMode(rawExtraRange)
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

/// Dynamic height-aware typography and padding budget for proportional weekly grid widget cards.
public struct WidgetGridCardTypography: Equatable, Sendable {
    public let showsTitle: Bool
    public let titleFontSize: CGFloat
    public let titleLineLimit: Int
    public let lineSpacing: CGFloat
    public let showFooter: Bool
    public let footerFontSize: CGFloat
    public let paddingVertical: CGFloat
    public let minimumScaleFactor: CGFloat
}
