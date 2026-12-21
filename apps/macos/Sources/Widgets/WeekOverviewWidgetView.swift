import SwiftUI
import WidgetKit

/// Widget view for Large & Extra Large family: Harmonized 1:1 with the main "课程" WakeUp design language.
public struct WeekOverviewWidgetView: View {
    public let payload: WidgetTimelinePayload
    public var explicitFamily: WidgetFamily? = nil
    public var referenceDate: Date = Date()
    @Environment(\.widgetFamily) var environmentFamily
    @Environment(\.colorScheme) var colorScheme

    public init(payload: WidgetTimelinePayload, explicitFamily: WidgetFamily? = nil, referenceDate: Date = Date()) {
        self.payload = payload
        self.explicitFamily = explicitFamily
        self.referenceDate = referenceDate
    }

    private var activeFamily: WidgetFamily {
        explicitFamily ?? environmentFamily
    }

    private var effectiveReferenceDate: Date {
        resolvedWidgetReferenceDate(payload: payload, fallback: referenceDate)
    }

    private var todayDateString: String {
        if !payload.todayDateString.isEmpty {
            return payload.todayDateString
        }
        return WidgetDateFormatters.format(WidgetDateFormatters.yyyyMMdd, date: effectiveReferenceDate)
    }

    private var todayShortDateText: String {
        WidgetDateFormatters.format(WidgetDateFormatters.shortDateWeekday, date: effectiveReferenceDate)
    }

    private var currentMinutesFromMidnight: Int {
        WidgetWeekLayoutEngine.minutesFromMidnight(for: referenceDate)
    }

    private var headerAppearance: (color: Color, badgeTextColor: Color) {
        let resolved = Color.resolvedAppearance(hex: payload.headerColorHex, defaultHex: "#1F1F1F")
        if colorScheme == .dark && !resolved.isLight {
            return (widgetColor("#E86C62"), Color.preferredForeground(onHex: "#E86C62"))
        }
        return (
            resolved.color,
            Color.preferredForeground(onHex: payload.headerColorHex, defaultHex: "#1F1F1F")
        )
    }

    public var body: some View {
        let isExtraLarge = (activeFamily == .systemExtraLarge)
        let mode = WidgetTimelinePayload.normalizedWeekDisplayMode(payload.resolvedDisplayMode(forExtraLarge: isExtraLarge))

        Group {
            switch mode {
            case "coursesOnly":
                proportionalGridView(isExtraLarge: isExtraLarge, focusedWindow: false, coursesOnly: true)
            case "focusedGrid":
                proportionalGridView(isExtraLarge: isExtraLarge, focusedWindow: true, coursesOnly: false)
            default:
                if isExtraLarge {
                    smartExtraLargeView
                } else {
                    smartLargeView
                }
            }
        }
        .containerBackground(for: .widget) {
            WidgetFrostedBackground()
        }
    }

    // MARK: - Mode 1A: Smart Large

    private var smartLargeView: some View {
        let weekDays = payload.weekSchedule
        let prioritized = WidgetWeekLayoutEngine.prioritizeTodayItems(payload.todayClasses, limit: 5)
        let allCourses = !payload.todayClasses.isEmpty && payload.todayClasses.allSatisfy(\.isCourse)

        return VStack(alignment: .leading, spacing: 4) {
            WidgetWakeUpHeaderBar(
                currentWeek: payload.currentWeek,
                semesterName: payload.semesterName,
                days: weekDays,
                rightBadge: allCourses ? "今日 \(payload.todayClasses.count) 节" : "今日 \(payload.todayClasses.count) 项",
                compact: false,
                referenceDate: effectiveReferenceDate
            )

            HStack(spacing: 3) {
                ForEach(weekDays) { day in
                    let isToday = (!day.dateString.isEmpty && day.dateString == todayDateString)
                    let courseColors = day.courses.filter(\.isCourse).prefix(3).map(\.colorHex)
                    let hasEvents = day.courses.contains { !$0.isCourse }

                    VStack(spacing: 2.5) {
                        WidgetWakeUpDayHeaderCell(
                            day: day,
                            isToday: isToday,
                            hasMutedEventDot: false,
                            dense: true,
                            headerAppearance: headerAppearance
                        )

                        HStack(spacing: 2) {
                            if !courseColors.isEmpty {
                                ForEach(Array(courseColors.enumerated()), id: \.offset) { _, hex in
                                    Circle()
                                        .fill(Color.resolvedAppearance(hex: hex).color)
                                        .frame(width: 4, height: 4)
                                }
                            } else if hasEvents {
                                Circle()
                                    .fill(Color.secondary.opacity(0.4))
                                    .frame(width: 3.5, height: 3.5)
                            } else {
                                Color.clear
                                    .frame(width: 4, height: 4)
                            }
                        }
                        .frame(height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isToday ? Color.primary.opacity(0.05) : Color.clear)
                    )
                }
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.03))
            )

            VStack(alignment: .leading, spacing: 3.5) {
                if prioritized.visible.isEmpty {
                    Spacer(minLength: 4)
                    VStack(spacing: 5) {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(widgetColor("#FF9500", fallback: .orange))
                        Text("今日暂无课程或日程")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.primary.opacity(0.85))
                        Text("上方周条可一览本周课程分布")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer(minLength: 4)
                } else {
                    ForEach(prioritized.visible) { item in
                        WidgetTimelineRowCard(
                            item: item,
                            cardCornerRadius: payload.cardCornerRadius,
                            showAtPrefixForRoom: payload.showAtPrefixForRoom,
                            compact: false
                        )
                    }

                    Spacer(minLength: 0)

                    if prioritized.remainingCount > 0 {
                        Link(destination: URL(string: "classflow://today")!) {
                            Text(allCourses ? "+ 后续还有 \(prioritized.remainingCount) 节课" : "+ 后续还有 \(prioritized.remainingCount) 项日程")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.leading, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Mode 1B: Smart ExtraLarge Dual-Pane Dashboard

    private var smartExtraLargeView: some View {
        let prioritized = WidgetWeekLayoutEngine.prioritizeTodayItems(payload.todayClasses, limit: 6)
        let courseDays = WidgetWeekLayoutEngine.filteredDays(from: payload, coursesOnlyOverride: true)
        let courseCount = courseDays.reduce(0) { $0 + $1.courses.count }
        let allDays = WidgetWeekLayoutEngine.filteredDays(from: payload, coursesOnlyOverride: false)
        let hdr = headerAppearance

        return HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 4) {
                Link(destination: URL(string: "classflow://today")!) {
                    HStack(alignment: .center, spacing: 6) {
                        Text(todayShortDateText)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text("第\(payload.currentWeek)周")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(hdr.badgeTextColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(hdr.color)
                            )

                        Spacer(minLength: 2)

                        Text("今日 \(payload.todayClasses.count)项")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Divider().opacity(0.45)

                VStack(alignment: .leading, spacing: 3.5) {
                    if prioritized.visible.isEmpty {
                        Spacer(minLength: 4)
                        VStack(spacing: 5) {
                            Image(systemName: "sun.max.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(widgetColor("#FF9500", fallback: .orange))
                            Text("今日无安排")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.primary.opacity(0.85))
                            Text("享受空闲或专注科研吧 ☕")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        Spacer(minLength: 4)
                    } else {
                        ForEach(prioritized.visible) { item in
                            WidgetTimelineRowCard(
                                item: item,
                                cardCornerRadius: payload.cardCornerRadius,
                                showAtPrefixForRoom: payload.showAtPrefixForRoom,
                                compact: true
                            )
                        }

                        Spacer(minLength: 0)

                        if prioritized.remainingCount > 0 {
                            Link(destination: URL(string: "classflow://today")!) {
                                Text("+ 后续还有 \(prioritized.remainingCount) 项")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .frame(width: 232, alignment: .leading)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)
                .padding(.vertical, 2)

            Group {
                if courseCount > 0 {
                    let courseRange = WidgetWeekLayoutEngine.computeTimeRange(days: courseDays, mode: payload.resolvedTimeRangeMode(forExtraLarge: true))
                    WidgetWeekGridView(
                        payload: payload,
                        days: courseDays,
                        rawDaysForEventDots: payload.weekSchedule,
                        range: courseRange,
                        filterToRange: false,
                        headerBadge: "本周 \(courseCount) 节",
                        emptyPrompt: "本周暂无课程",
                        isDenseWidth: true,
                        todayDateString: todayDateString,
                        referenceDate: effectiveReferenceDate,
                        nowReferenceDate: referenceDate,
                        headerAppearance: headerAppearance,
                        showsHeaderBar: false
                    )
                } else {
                    let focusedRange = WidgetWeekLayoutEngine.focusedWindowRange(forMinutes: currentMinutesFromMidnight)
                    WidgetWeekGridView(
                        payload: payload,
                        days: allDays,
                        rawDaysForEventDots: nil,
                        range: focusedRange,
                        filterToRange: true,
                        headerBadge: focusedRange.windowLabel ?? "时段",
                        emptyPrompt: "此时段暂无日程",
                        isDenseWidth: true,
                        todayDateString: todayDateString,
                        referenceDate: effectiveReferenceDate,
                        nowReferenceDate: referenceDate,
                        headerAppearance: headerAppearance,
                        showsHeaderBar: false
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Mode 2 & 3: Standalone Full-Width 7-Day Proportional Grids

    @ViewBuilder
    private func proportionalGridView(isExtraLarge: Bool, focusedWindow: Bool, coursesOnly: Bool) -> some View {
        let days = WidgetWeekLayoutEngine.filteredDays(from: payload, coursesOnlyOverride: coursesOnly)
        let range = focusedWindow
            ? WidgetWeekLayoutEngine.focusedWindowRange(forMinutes: currentMinutesFromMidnight)
            : WidgetWeekLayoutEngine.computeTimeRange(days: days, mode: payload.resolvedTimeRangeMode(forExtraLarge: isExtraLarge))
        let totalCount = days.reduce(0) { $0 + $1.courses.count }
        let rawEventsCount = payload.weekSchedule.reduce(0) { $0 + $1.courses.filter { !$0.isCourse }.count }
        let badge = focusedWindow
            ? (range.windowLabel ?? "时段周表")
            : (coursesOnly ? "本周 \(totalCount) 节" : "本周 \(totalCount) 项")
        let emptyMsg: String = {
            if coursesOnly && rawEventsCount > 0 {
                return "本周暂无课程（另有 \(rawEventsCount) 项日程，可切换「智能双视图」）"
            }
            return focusedWindow ? "当前时段（\(range.windowLabel ?? "")）暂无日程" : "本周暂无课程安排"
        }()

        WidgetWeekGridView(
            payload: payload,
            days: days,
            rawDaysForEventDots: coursesOnly ? payload.weekSchedule : nil,
            range: range,
            filterToRange: focusedWindow,
            headerBadge: badge,
            emptyPrompt: emptyMsg,
            isDenseWidth: !isExtraLarge,
            todayDateString: todayDateString,
            referenceDate: effectiveReferenceDate,
            nowReferenceDate: referenceDate,
            headerAppearance: headerAppearance
        )
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
