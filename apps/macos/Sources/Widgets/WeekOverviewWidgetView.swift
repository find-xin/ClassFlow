import SwiftUI
import WidgetKit

/// Widget view for Large & Extra Large family: Harmonized 1:1 with the main "课程" WakeUp design language.
public struct WeekOverviewWidgetView: View {
    public let payload: WidgetTimelinePayload
    public var explicitFamily: WidgetFamily? = nil
    @Environment(\.widgetFamily) var environmentFamily
    @Environment(\.colorScheme) var colorScheme

    public init(payload: WidgetTimelinePayload, explicitFamily: WidgetFamily? = nil) {
        self.payload = payload
        self.explicitFamily = explicitFamily
    }

    private var activeFamily: WidgetFamily {
        explicitFamily ?? environmentFamily
    }

    private var todayDateString: String {
        WidgetDateFormatters.format(WidgetDateFormatters.yyyyMMdd, date: Date())
    }

    private var todayShortDateText: String {
        WidgetDateFormatters.format(WidgetDateFormatters.shortDateWeekday, date: Date())
    }

    private var currentMinutesFromMidnight: Int {
        let now = Date()
        let cal = Calendar.current
        return cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
    }

    private var headerAppearance: (color: Color, badgeTextColor: Color) {
        let resolved = Color.resolvedAppearance(hex: payload.headerColorHex, defaultHex: "#1F1F1F")
        if colorScheme == .dark && !resolved.isLight {
            return (widgetColor("#E86C62"), .white)
        }
        return (resolved.color, resolved.isLight ? Color.black.opacity(0.88) : .white)
    }

    private func extractDayNumber(from dateStr: String) -> String {
        let parts = dateStr.split(separator: "-")
        if parts.count == 3, let d = Int(parts[2]) {
            return "\(d)"
        }
        return ""
    }

    public var body: some View {
        let mode = WidgetTimelinePayload.normalizedWeekDisplayMode(payload.weekDisplayMode)
        let isExtraLarge = (activeFamily == .systemExtraLarge)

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

    // MARK: - Unified WakeUp Top Bar

    @ViewBuilder
    private func wakeUpHeaderBar(days: [WidgetDaySchedule], rightBadge: String?, compact: Bool) -> some View {
        let rangeStr = weekRangeText(from: days)
        let semText = payload.semesterName
        let subtitleParts = [rangeStr, semText].filter { !$0.isEmpty }.joined(separator: " · ")

        HStack(alignment: .center, spacing: 6) {
            Link(destination: URL(string: "classflow://timetable")!) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("第\(payload.currentWeek)周 · 周\(todayWeekdayChar())")
                        .font(.system(size: compact ? 12.5 : 14, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if !subtitleParts.isEmpty {
                        Text(subtitleParts)
                            .font(.system(size: compact ? 8.5 : 9.5, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.85))
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            if let rightBadge, !rightBadge.isEmpty {
                Text(rightBadge)
                    .font(.system(size: compact ? 8.5 : 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
                    .lineLimit(1)
            }
        }
    }

    // MARK: - Unified WakeUp Weekday Column Header Cell

    @ViewBuilder
    private func wakeUpDayHeaderCell(
        day: WidgetDaySchedule,
        isToday: Bool,
        hasMutedEventDot: Bool,
        dense: Bool
    ) -> some View {
        let hdr = headerAppearance
        let dayNum = extractDayNumber(from: day.dateString)
        let shortDayName = day.dayName.replacingOccurrences(of: "周", with: "")
        let badgeSize: CGFloat = dense ? 17 : 19

        VStack(spacing: 2) {
            HStack(spacing: 2) {
                Text(shortDayName)
                    .font(.system(size: dense ? 9.5 : 10, weight: isToday ? .bold : .medium))
                    .foregroundStyle(isToday ? Color.primary : Color.secondary.opacity(0.85))

                if hasMutedEventDot {
                    Circle()
                        .fill(Color.secondary.opacity(0.45))
                        .frame(width: 3, height: 3)
                }
            }

            if isToday {
                Text(dayNum.isEmpty ? "今" : dayNum)
                    .font(.system(size: dense ? 9 : 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(hdr.badgeTextColor)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(hdr.color)
                    )
            } else {
                Text(dayNum)
                    .font(.system(size: dense ? 9 : 9.5, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary.opacity(0.82))
                    .frame(width: badgeSize, height: badgeSize)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Mode 1A: Smart Large

    private var smartLargeView: some View {
        let weekDays = payload.weekSchedule
        let prioritized = WidgetWeekLayoutEngine.prioritizeTodayItems(payload.todayClasses, limit: 5)
        let allCourses = !payload.todayClasses.isEmpty && payload.todayClasses.allSatisfy(\.isCourse)

        return VStack(alignment: .leading, spacing: 6) {
            wakeUpHeaderBar(
                days: weekDays,
                rightBadge: allCourses ? "今日 \(payload.todayClasses.count) 节" : "今日 \(payload.todayClasses.count) 项",
                compact: false
            )

            HStack(spacing: 3) {
                ForEach(weekDays) { day in
                    let isToday = (!day.dateString.isEmpty && day.dateString == todayDateString)
                    let courseColors = day.courses.filter(\.isCourse).prefix(3).map(\.colorHex)
                    let hasEvents = day.courses.contains { !$0.isCourse }

                    VStack(spacing: 2.5) {
                        wakeUpDayHeaderCell(day: day, isToday: isToday, hasMutedEventDot: false, dense: true)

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
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isToday ? Color.primary.opacity(0.05) : Color.clear)
                    )
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.03))
            )

            VStack(alignment: .leading, spacing: 5) {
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
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Mode 1B: Smart ExtraLarge Dual-Pane Dashboard

    private var smartExtraLargeView: some View {
        let prioritized = WidgetWeekLayoutEngine.prioritizeTodayItems(payload.todayClasses, limit: 6)
        let courseDays = WidgetWeekLayoutEngine.filteredDays(from: payload, coursesOnlyOverride: true)
        let courseCount = courseDays.reduce(0) { $0 + $1.courses.count }
        let allDays = WidgetWeekLayoutEngine.filteredDays(from: payload, coursesOnlyOverride: false)
        let hdr = headerAppearance

        return HStack(spacing: 11) {
            VStack(alignment: .leading, spacing: 5) {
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

                VStack(alignment: .leading, spacing: 4.5) {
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
            .frame(width: 244, alignment: .leading)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)
                .padding(.vertical, 2)

            Group {
                if courseCount > 0 {
                    let courseRange = WidgetWeekLayoutEngine.computeTimeRange(days: courseDays, mode: payload.weekTimeRangeMode)
                    embeddedWeekGrid(
                        days: courseDays,
                        rawDaysForEventDots: payload.weekSchedule,
                        range: courseRange,
                        filterToRange: false,
                        headerBadge: "本周 \(courseCount) 节",
                        emptyPrompt: "本周暂无课程",
                        isDenseWidth: true
                    )
                } else {
                    let focusedRange = WidgetWeekLayoutEngine.focusedWindowRange(forMinutes: currentMinutesFromMidnight)
                    embeddedWeekGrid(
                        days: allDays,
                        rawDaysForEventDots: nil,
                        range: focusedRange,
                        filterToRange: true,
                        headerBadge: focusedRange.windowLabel ?? "时段",
                        emptyPrompt: "此时段暂无日程",
                        isDenseWidth: true
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Mode 2 & 3: Standalone Full-Width 7-Day Proportional Grids

    @ViewBuilder
    private func proportionalGridView(isExtraLarge: Bool, focusedWindow: Bool, coursesOnly: Bool) -> some View {
        let days = WidgetWeekLayoutEngine.filteredDays(from: payload, coursesOnlyOverride: coursesOnly)
        let range = focusedWindow
            ? WidgetWeekLayoutEngine.focusedWindowRange(forMinutes: currentMinutesFromMidnight)
            : WidgetWeekLayoutEngine.computeTimeRange(days: days, mode: payload.weekTimeRangeMode)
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

        embeddedWeekGrid(
            days: days,
            rawDaysForEventDots: coursesOnly ? payload.weekSchedule : nil,
            range: range,
            filterToRange: focusedWindow,
            headerBadge: badge,
            emptyPrompt: emptyMsg,
            isDenseWidth: !isExtraLarge
        )
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Reusable WakeUp Proportional Week Grid

    @ViewBuilder
    private func embeddedWeekGrid(
        days: [WidgetDaySchedule],
        rawDaysForEventDots: [WidgetDaySchedule]?,
        range: WidgetTimeRange,
        filterToRange: Bool,
        headerBadge: String,
        emptyPrompt: String,
        isDenseWidth: Bool
    ) -> some View {
        let axisWidth: CGFloat = isDenseWidth ? 23 : 33
        let axisGap: CGFloat = 4
        let colSpacing: CGFloat = isDenseWidth ? 3 : 4
        let monthParts = monthComponents(from: days)
        let dotDayIds: Set<Int> = Set(
            (rawDaysForEventDots ?? [])
                .filter { day in day.courses.contains { !$0.isCourse } }
                .map(\.id)
        )

        VStack(alignment: .leading, spacing: 5) {
            wakeUpHeaderBar(days: days, rightBadge: headerBadge, compact: isDenseWidth)

            HStack(alignment: .center, spacing: axisGap) {
                VStack(spacing: -1) {
                    Text(monthParts.0)
                        .font(.system(size: isDenseWidth ? 10 : 11, weight: .bold))
                        .foregroundStyle(.primary)
                    Text(monthParts.1)
                        .font(.system(size: isDenseWidth ? 8 : 8.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(width: axisWidth, alignment: .center)

                HStack(spacing: colSpacing) {
                    ForEach(days) { day in
                        let isToday = (!day.dateString.isEmpty && day.dateString == todayDateString)
                        wakeUpDayHeaderCell(
                            day: day,
                            isToday: isToday,
                            hasMutedEventDot: dotDayIds.contains(day.id),
                            dense: isDenseWidth
                        )
                    }
                }
            }

            GeometryReader { geo in
                let gridHeight = max(60, geo.size.height)
                let columnsWidth = max(70, geo.size.width - axisWidth - axisGap)
                let colCount = max(1, CGFloat(days.count))
                let colWidth = max(10, (columnsWidth - colSpacing * (colCount - 1)) / colCount)
                let nowMin = currentMinutesFromMidnight
                let suppressOverlapsInNarrow = true
                let renderedBlockCount = days.reduce(0) { sum, day in
                    sum + WidgetWeekLayoutEngine.layoutBlocks(
                        for: day.courses,
                        range: range,
                        filterToRange: filterToRange,
                        suppressOverlappingEventsInNarrowColumns: suppressOverlapsInNarrow
                    ).count
                }

                ZStack {
                    HStack(alignment: .top, spacing: axisGap) {
                        ZStack(alignment: .topTrailing) {
                            ForEach(range.hourTicks, id: \.self) { hour in
                                let frac = CGFloat(hour * 60 - range.startMinute) / CGFloat(range.totalMinutes)
                                let rawY = frac * gridHeight
                                let clampedOffset = min(max(rawY - 5, 0), max(0, gridHeight - 10))
                                let label = isDenseWidth ? String(format: "%02d", hour) : String(format: "%02d:00", hour)

                                Text(label)
                                    .font(.system(size: isDenseWidth ? 8 : 8.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary.opacity(0.85))
                                    .lineLimit(1)
                                    .frame(width: axisWidth, height: 10, alignment: .trailing)
                                    .offset(y: clampedOffset)
                            }
                        }
                        .frame(width: axisWidth, height: gridHeight, alignment: .topTrailing)

                        ZStack(alignment: .topLeading) {
                            ForEach(range.hourTicks, id: \.self) { hour in
                                let frac = CGFloat(hour * 60 - range.startMinute) / CGFloat(range.totalMinutes)
                                let lineY = min(max(0, frac * (gridHeight - 1)), gridHeight - 0.5)
                                let isEdge = (hour == range.hourTicks.first || hour == range.hourTicks.last)

                                Rectangle()
                                    .fill(Color.primary.opacity(isEdge ? 0.10 : 0.06))
                                    .frame(width: columnsWidth, height: 0.5)
                                    .offset(y: lineY)
                            }

                            HStack(alignment: .top, spacing: colSpacing) {
                                ForEach(days) { day in
                                    let isToday = (!day.dateString.isEmpty && day.dateString == todayDateString)
                                    let blocks = WidgetWeekLayoutEngine.layoutBlocks(
                                        for: day.courses,
                                        range: range,
                                        filterToRange: filterToRange,
                                        suppressOverlappingEventsInNarrowColumns: suppressOverlapsInNarrow
                                    )

                                    ZStack(alignment: .topLeading) {
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(isToday ? Color.primary.opacity(0.035) : Color.primary.opacity(0.014))
                                            .frame(width: colWidth, height: gridHeight)

                                        ForEach(blocks) { block in
                                            let rawTop = CGFloat(block.startFraction) * gridHeight
                                            let rawBottom = CGFloat(block.endFraction) * gridHeight
                                            let maxBottom: CGFloat = {
                                                if let nextFrac = block.nextSameLaneStartFraction {
                                                    return min(gridHeight, max(rawTop + 6, CGFloat(nextFrac) * gridHeight - 1.5))
                                                }
                                                return gridHeight
                                            }()
                                            let clampedTop = min(max(0, rawTop), max(0, maxBottom - 6))
                                            let idealHeight = max(isDenseWidth ? 9 : 11, rawBottom - clampedTop - 1.5)
                                            let blockHeight = max(6, min(maxBottom - clampedTop, idealHeight))

                                            let laneGap: CGFloat = 1.5
                                            let laneCountCG = CGFloat(max(1, block.laneCount))
                                            let laneWidth = max(4, (colWidth - (laneCountCG - 1) * laneGap) / laneCountCG)
                                            let xOffset = CGFloat(block.laneIndex) * (laneWidth + laneGap)
                                            let safeId = block.item.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? block.item.id

                                            Link(destination: URL(string: "classflow://occurrence/\(safeId)") ?? URL(string: "classflow://timetable")!) {
                                                weekBlockCard(
                                                    block: block,
                                                    width: laneWidth,
                                                    height: blockHeight,
                                                    isDenseWidth: isDenseWidth
                                                )
                                            }
                                            .buttonStyle(.plain)
                                            .offset(x: xOffset, y: clampedTop)
                                        }

                                        if isToday && nowMin >= range.startMinute && nowMin <= range.endMinute {
                                            let nowFrac = CGFloat(nowMin - range.startMinute) / CGFloat(range.totalMinutes)
                                            let nowY = min(max(2, nowFrac * gridHeight), max(2, gridHeight - 2))

                                            Rectangle()
                                                .fill(Color.red.opacity(0.85))
                                                .frame(width: colWidth, height: 1)
                                                .offset(y: nowY - 0.5)

                                            Circle()
                                                .fill(Color.red)
                                                .frame(width: 4, height: 4)
                                                .offset(x: -1.5, y: nowY - 2)
                                        }
                                    }
                                    .frame(width: colWidth, height: gridHeight, alignment: .topLeading)
                                    .clipped()
                                }
                            }
                        }
                        .frame(width: columnsWidth, height: gridHeight, alignment: .topLeading)
                    }

                    if renderedBlockCount == 0 {
                        VStack(spacing: 4) {
                            Image(systemName: "calendar.badge.clock")
                                .font(.system(size: 16))
                                .foregroundStyle(.secondary)

                            Text(emptyPrompt)
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
                                )
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
    }

    @ViewBuilder
    private func weekBlockCard(
        block: WidgetPositionedBlock,
        width: CGFloat,
        height: CGFloat,
        isDenseWidth: Bool
    ) -> some View {
        let item = block.item
        let appearance = Color.resolvedAppearance(hex: item.colorHex, defaultHex: "#5B7FB5")
        let themeColor = appearance.color
        let cornerRadius = CGFloat(min(isDenseWidth ? 5.5 : 7.0, max(3.5, payload.cardCornerRadius)))
        let baseCourseOpacity = min(0.92, max(0.75, payload.cardOpacity))
        let effectiveOpacity = colorScheme == .dark ? min(baseCourseOpacity, 0.82) : baseCourseOpacity

        let textColor: Color = item.isCourse
            ? (appearance.isLight ? appearance.deepShade : Color.white.opacity(0.96))
            : (colorScheme == .dark ? Color.white.opacity(0.95) : Color.primary.opacity(0.90))
        let secondaryTextColor: Color = item.isCourse ? textColor.opacity(0.82) : Color.secondary

        ZStack(alignment: .topLeading) {
            ZStack {
                if item.isCourse {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(themeColor.opacity(effectiveOpacity))

                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color.white.opacity(0.08), Color.white.opacity(0.0)]
                                    : [Color.white.opacity(0.18), Color.white.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )

                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(themeColor.opacity(colorScheme == .dark ? 0.35 : 0.22), lineWidth: 0.5)
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(themeColor.opacity(colorScheme == .dark ? 0.30 : 0.16))
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .fill(themeColor)
                                .frame(width: 2.5)
                                .padding(.vertical, 1)
                        }

                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(themeColor.opacity(colorScheme == .dark ? 0.28 : 0.16), lineWidth: 0.5)
                }
            }

            gridCardText(
                item: item,
                width: width,
                height: height,
                laneCount: block.laneCount,
                isDenseWidth: isDenseWidth,
                titleColor: textColor,
                metaColor: secondaryTextColor
            )
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    @ViewBuilder
    private func gridCardText(
        item: WidgetCourseItem,
        width: CGFloat,
        height: CGFloat,
        laneCount: Int,
        isDenseWidth: Bool,
        titleColor: Color,
        metaColor: Color
    ) -> some View {
        let padLeading: CGFloat = item.isCourse ? (isDenseWidth ? 3.5 : 4.5) : (isDenseWidth ? 5.5 : 6.5)
        let padTrailing: CGFloat = isDenseWidth ? 3.5 : 4.5
        let displayTitle = WidgetWeekLayoutEngine.compactGridTitle(item.title, stripLeadingEmoji: width < 58)
        let roomLabel = formattedRoom(item.location, showAtPrefix: payload.showAtPrefixForRoom)

        if height >= 32 {
            VStack(alignment: .leading, spacing: 1) {
                Text(displayTitle)
                    .font(.system(size: isDenseWidth ? 8 : 8.5, weight: item.isCourse ? .bold : .semibold))
                    .foregroundStyle(titleColor)
                    .lineLimit(height >= 44 ? 2 : 1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 0)

                HStack(spacing: 3) {
                    if let room = roomLabel, width >= 26 {
                        Text(room)
                            .font(.system(size: isDenseWidth ? 6.5 : 7, weight: .semibold))
                            .foregroundStyle(metaColor)
                            .lineLimit(1)
                    } else if !item.startTime.isEmpty && width >= 30 {
                        Text(!isDenseWidth && width >= 66 && !item.endTime.isEmpty ? "\(item.startTime)-\(item.endTime)" : item.startTime)
                            .font(.system(size: 6.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(metaColor)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.leading, padLeading)
            .padding(.trailing, padTrailing)
            .padding(.vertical, 2.5)
        } else if height >= 18 {
            VStack(alignment: .leading, spacing: 0.5) {
                Text(displayTitle)
                    .font(.system(size: isDenseWidth ? 7.5 : 8, weight: item.isCourse ? .bold : .semibold))
                    .foregroundStyle(titleColor)
                    .lineLimit(1)

                let subtitle = roomLabel ?? (item.startTime.isEmpty ? nil : item.startTime)
                if let subtitle, width >= 34 && height >= 23 {
                    Text(subtitle)
                        .font(.system(size: 6.5, weight: .medium))
                        .foregroundStyle(metaColor)
                        .lineLimit(1)
                }
            }
            .padding(.leading, padLeading)
            .padding(.trailing, padTrailing)
            .padding(.vertical, 1.5)
        } else if height >= 10 || laneCount == 1 {
            Text(displayTitle)
                .font(.system(size: isDenseWidth ? 6.5 : 7, weight: .semibold))
                .foregroundStyle(titleColor)
                .lineLimit(1)
                .padding(.leading, padLeading)
                .padding(.trailing, padTrailing)
                .padding(.vertical, 0.5)
        }
    }
}
