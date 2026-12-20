import SwiftUI
import WidgetKit

/// Reusable WakeUp-harmonized proportional weekly grid shared across Large & ExtraLarge widgets.
struct WidgetWeekGridView: View {
    let payload: WidgetTimelinePayload
    let days: [WidgetDaySchedule]
    let rawDaysForEventDots: [WidgetDaySchedule]?
    let range: WidgetTimeRange
    let filterToRange: Bool
    let headerBadge: String
    let emptyPrompt: String
    let isDenseWidth: Bool
    let todayDateString: String
    let referenceDate: Date
    let headerAppearance: (color: Color, badgeTextColor: Color)
    /// Smart ExtraLarge already shows the week/weekday in its left agenda pane, so the right grid can omit its own header.
    var showsHeaderBar: Bool = true

    @Environment(\.colorScheme) private var colorScheme

    private var currentMinutesFromMidnight: Int {
        let cal = Calendar.current
        return cal.component(.hour, from: referenceDate) * 60 + cal.component(.minute, from: referenceDate)
    }

    var body: some View {
        let axisWidth: CGFloat = isDenseWidth ? 23 : 33
        let axisGap: CGFloat = 4
        let colSpacing: CGFloat = isDenseWidth ? 3 : 4
        let monthParts = monthComponents(from: days, fallbackDate: referenceDate)
        let dotDayIds: Set<Int> = Set(
            (rawDaysForEventDots ?? [])
                .filter { day in day.courses.contains { !$0.isCourse } }
                .map(\.id)
        )

        VStack(alignment: .leading, spacing: 3) {
            if showsHeaderBar {
                WidgetWakeUpHeaderBar(
                    currentWeek: payload.currentWeek,
                    semesterName: payload.semesterName,
                    days: days,
                    rightBadge: headerBadge,
                    compact: isDenseWidth,
                    referenceDate: referenceDate
                )
            }

            HStack(alignment: .center, spacing: axisGap) {
                VStack(spacing: -2) {
                    Text(monthParts.0)
                        .font(.system(size: isDenseWidth ? 9 : 9.5, weight: .bold))
                        .foregroundStyle(.primary)
                    Text(monthParts.1)
                        .font(.system(size: isDenseWidth ? 7 : 7.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(width: axisWidth, alignment: .center)

                HStack(spacing: colSpacing) {
                    ForEach(days) { day in
                        let isToday = (!day.dateString.isEmpty && day.dateString == todayDateString)
                        WidgetWakeUpDayHeaderCell(
                            day: day,
                            isToday: isToday,
                            hasMutedEventDot: dotDayIds.contains(day.id),
                            dense: isDenseWidth,
                            headerAppearance: headerAppearance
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
                // Precompute day block layouts once per GeometryReader pass.
                let blocksByDay: [(day: WidgetDaySchedule, blocks: [WidgetPositionedBlock])] = days.map { day in
                    (
                        day,
                        WidgetWeekLayoutEngine.layoutBlocks(
                            for: day.courses,
                            range: range,
                            filterToRange: filterToRange,
                            suppressOverlappingEventsInNarrowColumns: true
                        )
                    )
                }
                let renderedBlockCount = blocksByDay.reduce(0) { $0 + $1.blocks.count }
                // Keep deep links for every card on normal schedules; on very dense grids (many
                // routine events) only courses stay tappable so WidgetKit archiving stays fast.
                let linkAllBlocks = renderedBlockCount <= 36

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
                                ForEach(blocksByDay, id: \.day.id) { entry in
                                    let day = entry.day
                                    let isToday = (!day.dateString.isEmpty && day.dateString == todayDateString)

                                    ZStack(alignment: .topLeading) {
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(isToday ? Color.primary.opacity(0.035) : Color.primary.opacity(0.014))
                                            .frame(width: colWidth, height: gridHeight)

                                        ForEach(entry.blocks) { block in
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
                                            if linkAllBlocks || block.item.isCourse {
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
                                            } else {
                                                weekBlockCard(
                                                    block: block,
                                                    width: laneWidth,
                                                    height: blockHeight,
                                                    isDenseWidth: isDenseWidth
                                                )
                                                .offset(x: xOffset, y: clampedTop)
                                            }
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
        let padLeading: CGFloat = item.isCourse ? (isDenseWidth ? 3.0 : 4.5) : (isDenseWidth ? 4.5 : 5.5)
        let padTrailing: CGFloat = isDenseWidth ? 2.5 : 4.0
        let displayTitle = WidgetWeekLayoutEngine.compactGridTitle(item.title, stripLeadingEmoji: width < 58)
        let roomLabel = formattedRoom(item.location, showAtPrefix: payload.showAtPrefixForRoom)
        let footerText: String? = {
            if let room = roomLabel, width >= 24 {
                return room
            }
            if !item.startTime.isEmpty && width >= 28 {
                return (!isDenseWidth && width >= 66 && !item.endTime.isEmpty) ? "\(item.startTime)-\(item.endTime)" : item.startTime
            }
            return nil
        }()

        let typo = WidgetWeekLayoutEngine.gridCardTypography(
            height: height,
            width: width,
            isDenseWidth: isDenseWidth,
            isCourse: item.isCourse,
            hasFooter: footerText != nil,
            laneCount: laneCount,
            title: displayTitle,
            leadingPadding: padLeading,
            trailingPadding: padTrailing
        )

        if typo.showsTitle {
            VStack(alignment: .leading, spacing: 0.5) {
                Text(displayTitle)
                    .font(.system(size: typo.titleFontSize, weight: item.isCourse ? .bold : .semibold))
                    .foregroundStyle(titleColor)
                    .lineSpacing(typo.lineSpacing)
                    .lineLimit(typo.titleLineLimit)
                    .minimumScaleFactor(typo.minimumScaleFactor)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .layoutPriority(1)

                if typo.showFooter, let footerText {
                    Spacer(minLength: 0)
                    Text(footerText)
                        .font(.system(size: typo.footerFontSize, weight: roomLabel != nil ? .semibold : .medium, design: roomLabel != nil ? .default : .monospaced))
                        .foregroundStyle(metaColor)
                        .lineLimit(1)
                        .layoutPriority(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, padLeading)
            .padding(.trailing, padTrailing)
            .padding(.vertical, typo.paddingVertical)
        }
    }
}
