import SwiftUI
import ClassFlowCore

extension TimetableGridView {
    var currentMonthComponents: (String, String) {
        let sourceDate = (displayMode == .day && !selectedDayDateString.isEmpty)
            ? selectedDayDateString
            : (dateStrings.first ?? "")
        guard let month = sourceDate.split(separator: "-").dropFirst().first, let mInt = Int(month) else {
            return ("\(Calendar.current.component(.month, from: Date()))", "月")
        }
        return ("\(mInt)", "月")
    }

    var selectedDayDateString: String {
        let idx = selectedDayOfWeek - 1
        if idx >= 0 && idx < dateStrings.count {
            return dateStrings[idx]
        }
        return ""
    }

    func formatDayNumber(_ isoDate: String) -> String {
        let parts = isoDate.split(separator: "-")
        guard parts.count == 3 else { return isoDate }
        if let dInt = Int(parts[2]) { return "\(dInt)" }
        return String(parts[2])
    }

    // MARK: - Unified Timetable Header

    func timetableHeaderRow(axisWidth: CGFloat, columnWidth: CGFloat) -> some View {
        let headerAppearance = Color.resolvedAppearance(hex: settings.headerColorHex)
        let useDarkFallback = (colorScheme == .dark && !headerAppearance.isLight)
        let headerColorHex = useDarkFallback ? "#E86C62" : settings.headerColorHex
        let headerColor = Color(hex: headerColorHex, defaultColor: Color(hex: "#1F1F1F"))
        let badgeTextColor = Color.preferredForeground(onHex: headerColorHex, defaultHex: "#1F1F1F")
        let isDayMode = (displayMode == .day)

        return HStack(alignment: .center, spacing: 4) {
            VStack(spacing: 0) {
                Text(currentMonthComponents.0)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.primary)
                Text(currentMonthComponents.1)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .frame(width: axisWidth)

            ForEach(visibleDays, id: \.self) { dayOfWeek in
                let index = dayOfWeek - 1
                let dateStr = index < dateStrings.count ? dateStrings[index] : ""
                let isToday = (dateStr == todayDateString)
                let isSelected = isDayMode && (dayOfWeek == selectedDayOfWeek)

                TimetableDayHeaderCellView(
                    dayName: dayNames[index],
                    dayNumber: formatDayNumber(dateStr),
                    isToday: isToday,
                    isHighlighted: isDayMode ? isSelected : isToday,
                    isDayMode: isDayMode,
                    columnWidth: columnWidth,
                    headerColor: headerColor,
                    badgeTextColor: badgeTextColor,
                    onTap: { onSelectDayOfWeek?(dayOfWeek) }
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
    }

    // MARK: - All-Day Banner Row

    @ViewBuilder
    func allDayRow(axisWidth: CGFloat, columnWidth: CGFloat) -> some View {
        let allDayList = occurrences.filter { $0.isAllDay }
        if !allDayList.isEmpty {
            let dayAllDayMap = Dictionary(grouping: allDayList, by: { $0.dayOfWeek })

            HStack(alignment: .center, spacing: 4) {
                Text("全天")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: axisWidth)

                if displayMode == .day {
                    let items = dayAllDayMap[selectedDayOfWeek] ?? []
                    allDayItemsContainer(items: items, width: columnWidth)
                } else {
                    ForEach(visibleDays, id: \.self) { dow in
                        let items = dayAllDayMap[dow] ?? []
                        allDayItemsContainer(items: items, width: columnWidth)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
        }
    }

    func allDayItemsContainer(items: [TimelineItem], width: CGFloat) -> some View {
        VStack(spacing: 2) {
            if items.isEmpty {
                Color.clear.frame(height: 14)
            } else {
                ForEach(items) { it in
                    let isSel = (selectedOccurrenceId == it.id)
                    let pillAppearance = Color.resolvedAppearance(hex: it.color)
                    let pillTextColor: Color = pillAppearance.foreground
                    Button(action: { onSelectOccurrence(it) }) {
                        Text(it.title)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(pillTextColor)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(pillAppearance.color)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .strokeBorder(Color.accentColor, lineWidth: isSel ? 1.8 : 0)
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: occurrencePopoverBinding(for: it), arrowEdge: .bottom) {
                        if let builder = popoverContent {
                            builder(it)
                        }
                    }
                }
            }
        }
        .frame(width: width)
    }
}
