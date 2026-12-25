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

    @Environment(\.colorScheme) var colorScheme
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var lastHandledScrollNonce: UUID? = nil
    @State private var scrollViewportHeight: CGFloat = 0
    let periodSpacing: CGFloat = 4
    let dayNames = ["一", "二", "三", "四", "五", "六", "日"]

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

    private var effectiveSections: [SectionTime] {
        Self.expandedSections(
            base: semester.sections.isEmpty ? AppState.standardSectionTimes() : semester.sections,
            occurrences: occurrences
        )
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

    func occurrencePopoverBinding(for item: TimelineItem) -> Binding<Bool> {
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

        let highlightToday = (displayMode != .day) && isToday

        ZStack(alignment: .topLeading) {
            if highlightToday {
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
                isToday: highlightToday,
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
}
