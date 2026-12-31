import WidgetKit
import SwiftUI

/// Timeline entry holding snapshot data for WidgetKit rendering.
public struct ClassFlowWidgetEntry: TimelineEntry {
    public let date: Date
    public let payload: WidgetTimelinePayload

    public init(date: Date, payload: WidgetTimelinePayload) {
        self.date = date
        self.payload = payload
    }
}

/// Unified timeline provider reading synced schedule data from local container.
public struct ClassFlowTimelineProvider: TimelineProvider {
    private let dataStore: WidgetDataStore

    public init(dataStore: WidgetDataStore = WidgetDataStore()) {
        self.dataStore = dataStore
    }

    public func placeholder(in context: Context) -> ClassFlowWidgetEntry {
        ClassFlowWidgetEntry(date: Date(), payload: Self.makePreviewPayload())
    }

    public func getSnapshot(in context: Context, completion: @escaping (ClassFlowWidgetEntry) -> Void) {
        let payload = dataStore.load()
        let now = Date()
        let resolvedPayload: WidgetTimelinePayload
        if payload.todayDateString.isEmpty {
            resolvedPayload = context.isPreview ? Self.makePreviewPayload() : Self.makeEmptyPayload()
        } else {
            // Recompute even for gallery previews so persisted snapshots never expose stale countdown/ongoing badges.
            resolvedPayload = WidgetWeekLayoutEngine.recomputeLivePayload(payload, at: now)
        }
        completion(ClassFlowWidgetEntry(date: now, payload: resolvedPayload))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<ClassFlowWidgetEntry>) -> Void) {
        let payload = dataStore.load()
        let now = Date()

        if payload.todayDateString.isEmpty {
            let emptyEntry = ClassFlowWidgetEntry(date: now, payload: Self.makeEmptyPayload())
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: now) ?? now.addingTimeInterval(900)
            completion(Timeline(entries: [emptyEntry], policy: .after(nextUpdate)))
            return
        }

        let livePayload = WidgetWeekLayoutEngine.recomputeLivePayload(payload, at: now)
        let refreshDate = WidgetWeekLayoutEngine.nextTimelineRefreshDate(from: now)
        let lookahead = max(1, Int(ceil(refreshDate.timeIntervalSince(now) / 60)) + 5)
        let dates = WidgetWeekLayoutEngine.upcomingTransitionDates(
            for: livePayload,
            from: now,
            maxCount: 4,
            lookaheadMinutes: lookahead
        )
        let compactFamily = (context.family == .systemSmall || context.family == .systemMedium)
        func trimmedPayload(_ source: WidgetTimelinePayload) -> WidgetTimelinePayload {
            guard compactFamily else { return source }
            var compact = source
            compact.weekSchedule = []
            compact.nextWeekSchedule = nil
            return compact
        }
        let entries = dates.map { entryDate in
            ClassFlowWidgetEntry(
                date: entryDate,
                payload: trimmedPayload(WidgetWeekLayoutEngine.recomputeLivePayload(livePayload, at: entryDate))
            )
        }

        // Keep a 15-minute fallback refresh so a delayed/throttled timeline can never stay
        // pinned to a stale afternoon entry until midnight.
        let refreshAnchor = WidgetWeekLayoutEngine.nextTimelineRefreshDate(from: now)
        completion(Timeline(entries: entries, policy: .after(refreshAnchor)))
    }

    public static func makeEmptyPayload() -> WidgetTimelinePayload {
        WidgetTimelinePayload(
            semesterName: "",
            currentWeek: 1,
            todayDateString: "",
            nextClass: nil,
            todayClasses: [],
            weekSchedule: []
        )
    }

    public static func makePreviewPayload() -> WidgetTimelinePayload {
        let mathCourse = WidgetCourseItem(
            id: "preview_math",
            title: "高等数学",
            location: "三教 204",
            teacher: "李教授",
            startTime: "08:30",
            endTime: "10:05",
            startSection: 1,
            endSection: 2,
            colorHex: "#5B6AD0",
            isOngoing: false,
            minutesUntilStart: 25
        )
        let osCourse = WidgetCourseItem(
            id: "preview_os",
            title: "操作系统",
            location: "信工楼 302",
            teacher: "王老师",
            startTime: "10:25",
            endTime: "12:00",
            startSection: 3,
            endSection: 4,
            colorHex: "#2F9E66"
        )
        let aiCourse = WidgetCourseItem(
            id: "preview_ai",
            title: "机器学习",
            location: "科研楼 B105",
            teacher: "陈副教授",
            startTime: "14:00",
            endTime: "15:35",
            startSection: 6,
            endSection: 7,
            colorHex: "#E07A35"
        )
        let netCourse = WidgetCourseItem(
            id: "preview_net",
            title: "计算机网络",
            location: "计科楼 401",
            teacher: "张教授",
            startTime: "10:25",
            endTime: "12:00",
            startSection: 3,
            endSection: 4,
            colorHex: "#3C8CE7"
        )
        let dbCourse = WidgetCourseItem(
            id: "preview_db",
            title: "数据库系统",
            location: "二教 108",
            teacher: "赵老师",
            startTime: "14:00",
            endTime: "15:35",
            startSection: 6,
            endSection: 7,
            colorHex: "#9B5DE5"
        )
        let seCourse = WidgetCourseItem(
            id: "preview_se",
            title: "软件工程",
            location: "信工楼 201",
            teacher: "周老师",
            startTime: "08:30",
            endTime: "10:05",
            startSection: 1,
            endSection: 2,
            colorHex: "#E66C8C"
        )

        return WidgetTimelinePayload(
            semesterName: "2026年秋季学期",
            currentWeek: 6,
            todayDateString: "2026-10-12",
            nextClass: mathCourse,
            todayClasses: [mathCourse, osCourse, aiCourse],
            weekSchedule: [
                WidgetDaySchedule(id: 1, dayName: "周一", dateString: "2026-10-12", courses: [mathCourse, osCourse, aiCourse]),
                WidgetDaySchedule(id: 2, dayName: "周二", dateString: "2026-10-13", courses: [netCourse, dbCourse]),
                WidgetDaySchedule(id: 3, dayName: "周三", dateString: "2026-10-14", courses: [seCourse, aiCourse]),
                WidgetDaySchedule(id: 4, dayName: "周四", dateString: "2026-10-15", courses: [mathCourse, netCourse]),
                WidgetDaySchedule(id: 5, dayName: "周五", dateString: "2026-10-16", courses: [osCourse, dbCourse]),
                WidgetDaySchedule(id: 6, dayName: "周六", dateString: "2026-10-17", courses: []),
                WidgetDaySchedule(id: 7, dayName: "周日", dateString: "2026-10-18", courses: [])
            ]
        )
    }
}

/// Small widget: Countdown and next upcoming class.
public struct NextClassWidget: Widget {
    public let kind: String = "ClassFlowNextClassWidget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ClassFlowTimelineProvider()) { entry in
            NextClassWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("下节课程")
        .description("显示即将开始的课程与倒计时")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

/// Medium widget: Today's chronological classes.
public struct TodayClassesWidget: Widget {
    public let kind: String = "ClassFlowTodayClassesWidget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ClassFlowTimelineProvider()) { entry in
            TodayClassesWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("今日课程")
        .description("显示今日所有课程安排与上课地点")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

/// Large widget: Weekly timetable overview.
public struct WeekOverviewWidget: Widget {
    public let kind: String = "ClassFlowWeekOverviewWidget"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ClassFlowTimelineProvider()) { entry in
            WeekOverviewWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("周课程表")
        .description("概览本周所有课程与日程分布")
        .supportedFamilies([.systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

/// WidgetBundle registering ClassFlow desktop widgets with macOS.
#if WIDGET_EXTENSION
@main
#endif
public struct ClassFlowWidgetBundle: WidgetBundle {
    public init() {}

    public var body: some Widget {
        NextClassWidget()
        TodayClassesWidget()
        WeekOverviewWidget()
    }
}
