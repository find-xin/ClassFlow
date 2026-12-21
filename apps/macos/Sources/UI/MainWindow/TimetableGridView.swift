import SwiftUI
import ClassFlowCore

/// The primary timetable canvas blending seamlessly with wallpaper, filling 100% of the window width,
/// handling multi-course overlapping conflict layouts side-by-side (like Google Calendar & WakeUp),
/// supporting both Week View (周视图) and Day View (日视图), and respecting user appearance settings.
public struct TimetableGridView: View {
    public let semester: Semester
    public let occurrences: [TimelineItem]
    public let dateStrings: [String]
    public let todayDateString: String
    public let displayMode: AppState.TimetableDisplayMode
    public let selectedDayOfWeek: Int
    public let settings: AppSettings
    public let hasAnyCoursesInSemester: Bool
    public let isViewingCurrentWeek: Bool
    public let onSelectOccurrence: (TimelineItem) -> Void
    public let onSelectDayOfWeek: ((Int) -> Void)?
    public let onAddCourseAt: ((Int, Int) -> Void)?
    public let onAddCalendarEventAt: ((Int, Int) -> Void)?
    public let onQuickImport: () -> Void
    public let onPreviousWeek: (() -> Void)?
    public let onNextWeek: (() -> Void)?
    public let onPreviousDay: (() -> Void)?
    public let onNextDay: (() -> Void)?
    public let onToday: (() -> Void)?
    public let selectedOccurrenceId: String?
    public let scrollRequest: AppState.TimetableScrollRequest?
    public let isWindowVisible: Bool
    public let onDismissSelection: (() -> Void)?
    public let popoverContent: ((TimelineItem) -> AnyView)?

    @Environment(\.colorScheme) private var colorScheme
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var lastHandledScrollNonce: UUID? = nil
    @State private var scrollViewportHeight: CGFloat = 0
    let periodSpacing: CGFloat = 4
    private let dayNames = ["一", "二", "三", "四", "五", "六", "日"]

    public init(
        semester: Semester,
        occurrences: [TimelineItem],
        dateStrings: [String],
        todayDateString: String,
        displayMode: AppState.TimetableDisplayMode = .week,
        selectedDayOfWeek: Int = 1,
        settings: AppSettings = AppSettings(),
        hasAnyCoursesInSemester: Bool = false,
        isViewingCurrentWeek: Bool = true,
        isWindowVisible: Bool = true,
        onSelectOccurrence: @escaping (TimelineItem) -> Void = { _ in },
        onSelectDayOfWeek: ((Int) -> Void)? = nil,
        onAddCourseAt: ((Int, Int) -> Void)? = nil,
        onAddCalendarEventAt: ((Int, Int) -> Void)? = nil,
        onQuickImport: (() -> Void)? = nil,
        onPreviousWeek: (() -> Void)? = nil,
        onNextWeek: (() -> Void)? = nil,
        onPreviousDay: (() -> Void)? = nil,
        onNextDay: (() -> Void)? = nil,
        onToday: (() -> Void)? = nil,
        selectedOccurrenceId: String? = nil,
        scrollRequest: AppState.TimetableScrollRequest? = nil,
        onDismissSelection: (() -> Void)? = nil,
        popoverContent: ((TimelineItem) -> AnyView)? = nil
    ) {
        self.semester = semester
        self.occurrences = occurrences
        self.dateStrings = dateStrings
        self.todayDateString = todayDateString
        self.displayMode = displayMode
        self.selectedDayOfWeek = selectedDayOfWeek
        self.settings = settings
        self.hasAnyCoursesInSemester = hasAnyCoursesInSemester
        self.isViewingCurrentWeek = isViewingCurrentWeek
        self.isWindowVisible = isWindowVisible
        self.onSelectOccurrence = onSelectOccurrence
        self.onSelectDayOfWeek = onSelectDayOfWeek
        self.onAddCourseAt = onAddCourseAt
        self.onAddCalendarEventAt = onAddCalendarEventAt
        self.onQuickImport = onQuickImport ?? {}
        self.onPreviousWeek = onPreviousWeek
        self.onNextWeek = onNextWeek
        self.onPreviousDay = onPreviousDay
        self.onNextDay = onNextDay
        self.onToday = onToday
        self.selectedOccurrenceId = selectedOccurrenceId
        self.scrollRequest = scrollRequest
        self.onDismissSelection = onDismissSelection
        self.popoverContent = popoverContent
    }

    public var visibleDays: [Int] {
        var days = [1, 2, 3, 4, 5]
        if settings.showWeekends {
            if settings.showSaturday { days.append(6) }
            if settings.showSunday { days.append(7) }
        }
        return days
    }

    private var visibleDayCount: Int {
        displayMode == .day ? 1 : visibleDays.count
    }

    private var currentMonthComponents: (String, String) {
        let sourceDate = (displayMode == .day && !selectedDayDateString.isEmpty)
            ? selectedDayDateString
            : (dateStrings.first ?? "")
        guard let month = sourceDate.split(separator: "-").dropFirst().first, let mInt = Int(month) else {
            return ("\(Calendar.current.component(.month, from: Date()))", "月")
        }
        return ("\(mInt)", "月")
    }

    private var selectedDayDateString: String {
        let idx = selectedDayOfWeek - 1
        if idx >= 0 && idx < dateStrings.count {
            return dateStrings[idx]
        }
        return ""
    }

    private var effectiveSections: [SectionTime] {
        Self.expandedSections(
            base: semester.sections.isEmpty ? AppState.standardSectionTimes() : semester.sections,
            occurrences: occurrences
        )
    }

    private func formatDayNumber(_ isoDate: String) -> String {
        let parts = isoDate.split(separator: "-")
        guard parts.count == 3 else { return isoDate }
        if let dInt = Int(parts[2]) { return "\(dInt)" }
        return String(parts[2])
    }

    public var body: some View {
        GeometryReader { proxy in
            let availableWidth = proxy.size.width
            let availableHeight = proxy.size.height
            let horizontalPadding: CGFloat = 20
            let axisWidth: CGFloat = 44

            let columnWidth: CGFloat = {
                if displayMode == .day {
                    return max(240, availableWidth - horizontalPadding - axisWidth - 8)
                } else {
                    let spacingTotal = CGFloat(visibleDayCount) * 4
                    let remainingWidth = availableWidth - horizontalPadding - axisWidth - spacingTotal
                    return max(50, remainingWidth / CGFloat(visibleDayCount))
                }
            }()

            let totalContentWidth: CGFloat = {
                if displayMode == .day {
                    return availableWidth
                } else {
                    let spacingTotal = CGFloat(visibleDayCount) * 4
                    return axisWidth + spacingTotal + CGFloat(visibleDayCount) * columnWidth + horizontalPadding
                }
            }()

            let sections = effectiveSections
            let totalSections = max(1, sections.count)
            let totalSpacingY = CGFloat(max(0, totalSections - 1)) * periodSpacing
            let headerOverhead: CGFloat = 58
            let gridAvailableHeight = max(0, availableHeight - headerOverhead - totalSpacingY)
            let computedPeriodHeight = (availableHeight > 100) ? floor(gridAvailableHeight / CGFloat(totalSections)) : CGFloat(settings.gridHeight)
            let dynamicPeriodHeight = max(CGFloat(settings.gridHeight), computedPeriodHeight)
            // Light appearance always uses dark guide/hover ink; default pastel wallpapers and light
            // custom images previously received barely visible white guides.
            let isLightSolidBackground = (colorScheme == .light)

            VStack(alignment: .leading, spacing: 4) {
                timetableHeaderRow(axisWidth: axisWidth, columnWidth: columnWidth)
                allDayRow(axisWidth: axisWidth, columnWidth: columnWidth)

                ScrollView(.vertical, showsIndicators: true) {
                    let itemsByDay: [Int: [TimelineItem]] = {
                        var grouped: [Int: [TimelineItem]] = [:]
                        for item in occurrences where !item.isAllDay {
                            grouped[item.dayOfWeek, default: []].append(item)
                        }
                        return grouped
                    }()

                    ZStack(alignment: .topLeading) {
                        HStack(alignment: .top, spacing: 4) {
                            SectionAxisView(
                                sections: sections,
                                periodHeight: dynamicPeriodHeight,
                                showTime: settings.showSectionTimeInAxis
                            )
                            .frame(width: axisWidth)

                            if displayMode == .day {
                                let dayOfWeek = selectedDayOfWeek
                                let dayItems = itemsByDay[dayOfWeek] ?? []
                                let isToday = (dayOfWeek - 1 < dateStrings.count) && (dateStrings[dayOfWeek - 1] == todayDateString)

                                dayColumn(
                                    dayOfWeek: dayOfWeek,
                                    items: dayItems,
                                    sections: sections,
                                    isToday: isToday,
                                    isLightSolidBackground: isLightSolidBackground,
                                    columnWidth: columnWidth,
                                    periodHeight: dynamicPeriodHeight
                                )
                                .frame(width: columnWidth)
                            } else {
                                ForEach(visibleDays, id: \.self) { dayOfWeek in
                                    let dayItems = itemsByDay[dayOfWeek] ?? []
                                    let isToday = (dayOfWeek - 1 < dateStrings.count) && (dateStrings[dayOfWeek - 1] == todayDateString)

                                    dayColumn(
                                        dayOfWeek: dayOfWeek,
                                        items: dayItems,
                                        sections: sections,
                                        isToday: isToday,
                                        isLightSolidBackground: isLightSolidBackground,
                                        columnWidth: columnWidth,
                                        periodHeight: dynamicPeriodHeight
                                    )
                                    .frame(width: columnWidth)
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .frame(width: max(availableWidth, totalContentWidth), alignment: .leading)

                        if occurrences.isEmpty {
                            VStack(spacing: 12) {
                                Text(hasAnyCoursesInSemester ? "本周暂无课程或日程" : "当前学期还没有课程")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.primary.opacity(0.75))

                                HStack(spacing: 10) {
                                    if hasAnyCoursesInSemester && !isViewingCurrentWeek {
                                        Button(action: { onToday?() }) {
                                            Text("回到本周")
                                                .font(.system(size: 13, weight: .medium))
                                                .classFlowPill(.material, horizontalPadding: 18, verticalPadding: 7.5)
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    if !hasAnyCoursesInSemester {
                                        Button(action: onQuickImport) {
                                            Text("一键导入课表")
                                                .font(.system(size: 13, weight: .medium))
                                                .classFlowPill(.material, horizontalPadding: 18, verticalPadding: 7.5)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .frame(width: max(availableWidth, totalContentWidth), height: min(360, CGFloat(sections.count) * (dynamicPeriodHeight + periodSpacing)))
                        }
                    }
                    .padding(.bottom, 72)
                }
                .scrollPosition($scrollPosition)
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.containerSize.height }) { _, newHeight in
                    if newHeight > 0 {
                        scrollViewportHeight = newHeight
                    }
                }
                .onAppear {
                    performScrollIfNeeded(
                        sections: sections,
                        periodHeight: dynamicPeriodHeight,
                        fallbackViewportHeight: max(120, availableHeight - headerOverhead)
                    )
                }
                .onChange(of: scrollRequest?.nonce) { _, _ in
                    performScrollIfNeeded(
                        sections: sections,
                        periodHeight: dynamicPeriodHeight,
                        fallbackViewportHeight: max(120, availableHeight - headerOverhead)
                    )
                }
                .onChange(of: isWindowVisible) { _, visible in
                    if visible {
                        performScrollIfNeeded(
                            sections: sections,
                            periodHeight: dynamicPeriodHeight,
                            fallbackViewportHeight: max(120, availableHeight - headerOverhead)
                        )
                    }
                }
            }
            .background {
                TrackpadSwipeCaptureView(
                    isEnabled: isWindowVisible,
                    onSwipeLeft: {
                        if displayMode == .day { onNextDay?() } else { onNextWeek?() }
                    },
                    onSwipeRight: {
                        if displayMode == .day { onPreviousDay?() } else { onPreviousWeek?() }
                    }
                )
            }
        }
    }

    private func performScrollIfNeeded(
        sections: [SectionTime],
        periodHeight: CGFloat,
        fallbackViewportHeight: CGFloat
    ) {
        guard isWindowVisible, let req = scrollRequest, req.nonce != lastHandledScrollNonce else { return }
        lastHandledScrollNonce = req.nonce
        let effectiveViewport = scrollViewportHeight > 60 ? scrollViewportHeight : max(120, fallbackViewportHeight)
        let targetY = Self.targetScrollOffsetY(
            for: req.occurrence,
            sections: sections,
            periodHeight: periodHeight,
            periodSpacing: periodSpacing,
            viewportHeight: effectiveViewport
        )
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.20)) {
                scrollPosition.scrollTo(y: targetY)
            }
        }
    }

    // MARK: - Unified Timetable Header

    private func timetableHeaderRow(axisWidth: CGFloat, columnWidth: CGFloat) -> some View {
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
    private func allDayRow(axisWidth: CGFloat, columnWidth: CGFloat) -> some View {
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

    private func allDayItemsContainer(items: [TimelineItem], width: CGFloat) -> some View {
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

    private func occurrencePopoverBinding(for item: TimelineItem) -> Binding<Bool> {
        Binding(
            get: { selectedOccurrenceId == item.id && popoverContent != nil },
            set: { isPresented in
                if !isPresented && selectedOccurrenceId == item.id {
                    onDismissSelection?()
                }
            }
        )
    }

    private func preferredPopoverEdge(forDayOfWeek dayOfWeek: Int, topOffset: CGFloat, totalHeight: CGFloat) -> Edge {
        if displayMode == .day {
            return topOffset > totalHeight * 0.52 ? .top : .bottom
        }
        let colIdx = visibleDays.firstIndex(of: dayOfWeek) ?? 0
        let splitPoint = max(1, visibleDays.count / 2)
        return colIdx < splitPoint ? .trailing : .leading
    }

    @ViewBuilder
    private func dayColumn(
        dayOfWeek: Int,
        items: [TimelineItem],
        sections: [SectionTime],
        isToday: Bool,
        isLightSolidBackground: Bool,
        columnWidth: CGFloat,
        periodHeight: CGFloat
    ) -> some View {
        let totalSections = sections.count
        let totalHeight = CGFloat(totalSections) * periodHeight + CGFloat(max(0, totalSections - 1)) * periodSpacing
        let layoutItems = Self.computeDayLayout(
            items: items,
            sections: sections,
            columnWidth: columnWidth,
            periodHeight: periodHeight,
            periodSpacing: periodSpacing,
            selectedOccurrenceId: selectedOccurrenceId ?? scrollRequest?.occurrence.id
        )

        ZStack(alignment: .topLeading) {
            if isToday {
                RoundedRectangle(cornerRadius: CGFloat(settings.cardCornerRadius), style: .continuous)
                    .fill(Color.accentColor.opacity(0.045))
                    .overlay(
                        RoundedRectangle(cornerRadius: CGFloat(settings.cardCornerRadius), style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.16), lineWidth: 0.8)
                    )
                    .frame(width: columnWidth, height: totalHeight)
                    .allowsHitTesting(false)
            }

            DayEmptySlotTrackView(
                sections: sections,
                isToday: isToday,
                isLightSolidBackground: isLightSolidBackground,
                cornerRadius: CGFloat(settings.cardCornerRadius),
                showGridLines: settings.showGridGuideLines,
                periodHeight: periodHeight,
                periodSpacing: periodSpacing,
                columnWidth: columnWidth,
                onAddCourse: { section in onAddCourseAt?(dayOfWeek, section) },
                onAddCalendarEvent: { section in onAddCalendarEventAt?(dayOfWeek, section) }
            )

            ForEach(layoutItems) { layout in
                let edge = preferredPopoverEdge(forDayOfWeek: dayOfWeek, topOffset: layout.topOffset, totalHeight: totalHeight)
                CourseCardView(
                    item: layout.item,
                    height: layout.cardHeight,
                    settings: settings,
                    isSelected: selectedOccurrenceId == layout.item.id,
                    onTap: { onSelectOccurrence(layout.item) }
                )
                .equatable()
                .frame(width: layout.cardWidth)
                .popover(isPresented: occurrencePopoverBinding(for: layout.item), arrowEdge: edge) {
                    if let builder = popoverContent {
                        builder(layout.item)
                    }
                }
                .offset(x: layout.xOffset, y: layout.topOffset)
            }

            if isToday {
                currentTimeIndicator(sections: sections, periodHeight: periodHeight, totalWidth: columnWidth)
            }
        }
        .frame(width: columnWidth, height: totalHeight)
    }

    @ViewBuilder
    private func currentTimeIndicator(sections: [SectionTime], periodHeight: CGFloat, totalWidth: CGFloat) -> some View {
        let sectionRanges = Self.sectionMinuteRanges(for: sections)
        let firstStart = sectionRanges.first?.start ?? 480
        let lastEnd = sectionRanges.last?.end ?? 1290

        if isWindowVisible {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                currentTimeIndicatorLine(
                    date: context.date,
                    firstStart: firstStart,
                    lastEnd: lastEnd,
                    sectionRanges: sectionRanges,
                    periodHeight: periodHeight,
                    totalWidth: totalWidth
                )
            }
        } else {
            currentTimeIndicatorLine(
                date: Date(),
                firstStart: firstStart,
                lastEnd: lastEnd,
                sectionRanges: sectionRanges,
                periodHeight: periodHeight,
                totalWidth: totalWidth
            )
        }
    }

    @ViewBuilder
    private func currentTimeIndicatorLine(
        date: Date,
        firstStart: Int,
        lastEnd: Int,
        sectionRanges: [(start: Int, end: Int)],
        periodHeight: CGFloat,
        totalWidth: CGFloat
    ) -> some View {
        let cal = Calendar.current
        let currentMinutes = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        if currentMinutes >= firstStart && currentMinutes <= lastEnd {
            let yPos = Self.yOffset(forMinutes: currentMinutes, sectionRanges: sectionRanges, periodHeight: periodHeight, periodSpacing: periodSpacing)
            HStack(spacing: 0) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 7, height: 7)
                    .offset(x: -3.5)

                Rectangle()
                    .fill(Color.accentColor.opacity(0.85))
                    .frame(height: 1.5)
            }
            .frame(width: totalWidth)
            .offset(y: yPos - 3.5)
            .allowsHitTesting(false)
        }
    }
}
