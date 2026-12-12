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
    public let isWindowVisible: Bool
    public let onDismissSelection: (() -> Void)?
    public let popoverContent: ((TimelineItem) -> AnyView)?

    private let periodSpacing: CGFloat = 4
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
        self.onDismissSelection = onDismissSelection
        self.popoverContent = popoverContent
    }

    public var visibleDays: [Int] {
        var days = [1, 2, 3, 4, 5]
        if settings.showWeekends {
            if settings.showSaturday {
                days.append(6)
            }
            if settings.showSunday {
                days.append(7)
            }
        }
        return days
    }

    private var visibleDayCount: Int {
        if displayMode == .day {
            return 1
        }
        return visibleDays.count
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

    /// Dynamically expands the section schedule to accommodate early morning, late night events, and custom section counts.
    private var effectiveSections: [SectionTime] {
        Self.expandedSections(base: semester.sections.isEmpty ? AppState.standardSectionTimes() : semester.sections,
                              occurrences: occurrences)
    }

    static func expandedSections(base: [SectionTime], occurrences: [TimelineItem]) -> [SectionTime] {
        var result = base
        let baseFirstStart = parseTimeToMinutes(base.first?.startTime ?? "08:00") ?? 480
        let baseLastEnd = parseTimeToMinutes(base.last?.endTime ?? "21:30") ?? 1290

        var earliestStart = baseFirstStart
        var latestEnd = baseLastEnd
        var maxOccurrenceSection = 0

        for item in occurrences where !item.isAllDay {
            if item.endSection > maxOccurrenceSection {
                maxOccurrenceSection = item.endSection
            }
            if let sStr = item.startTime, let sM = parseTimeToMinutes(sStr) {
                if sM < earliestStart {
                    earliestStart = sM
                }
            }
            if let eStr = item.endTime, let eM = parseTimeToMinutes(eStr) {
                if eM > latestEnd {
                    latestEnd = eM
                }
            }
        }

        if earliestStart < baseFirstStart {
            let h = earliestStart / 60
            let m = earliestStart % 60
            let earlyStartStr = String(format: "%02d:%02d", h, m)
            let earlySec = SectionTime(section: 0, startTime: earlyStartStr, endTime: base.first?.startTime ?? "08:00")
            result.insert(earlySec, at: 0)
        }

        // Accommodate any course whose endSection is beyond the base section count
        if let lastSec = result.filter({ $0.section < 90 }).last, maxOccurrenceSection > lastSec.section {
            var currentSec = lastSec.section
            var currentEnd = parseTimeToMinutes(lastSec.endTime) ?? 1290
            while currentSec < maxOccurrenceSection {
                currentSec += 1
                let nextStart = currentEnd + 10
                let nextEnd = nextStart + 45
                let sH = (nextStart / 60) % 24
                let sM = nextStart % 60
                let eH = (nextEnd / 60) % 24
                let eM = nextEnd % 60
                let sStr = String(format: "%02d:%02d", sH, sM)
                let eStr = String(format: "%02d:%02d", eH, eM)
                result.append(SectionTime(section: currentSec, startTime: sStr, endTime: eStr))
                currentEnd = nextEnd
            }
        }

        let updatedLastEnd = parseTimeToMinutes(result.last?.endTime ?? "21:30") ?? 1290
        if latestEnd > updatedLastEnd {
            let lateEndStr = String(format: "%02d:%02d", latestEnd / 60, latestEnd % 60)
            let lateSec = SectionTime(section: 99, startTime: result.last?.endTime ?? "21:30", endTime: lateEndStr)
            result.append(lateSec)
        }

        return result
    }

    private func formatDayNumber(_ isoDate: String) -> String {
        let parts = isoDate.split(separator: "-")
        guard parts.count == 3 else { return isoDate }
        if let dInt = Int(parts[2]) {
            return "\(dInt)"
        }
        return String(parts[2])
    }

    static func parseTimeToMinutes(_ timeStr: String) -> Int? {
        let bytes = Array(timeStr.utf8)
        if bytes.count >= 5, bytes[2] == 0x3A,
           bytes[0] >= 0x30 && bytes[0] <= 0x39,
           bytes[1] >= 0x30 && bytes[1] <= 0x39,
           bytes[3] >= 0x30 && bytes[3] <= 0x39,
           bytes[4] >= 0x30 && bytes[4] <= 0x39 {
            return (Int(bytes[0] - 0x30) * 10 + Int(bytes[1] - 0x30)) * 60
                + (Int(bytes[3] - 0x30) * 10 + Int(bytes[4] - 0x30))
        }
        let parts = timeStr.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return h * 60 + m
    }

    private func parseTimeToMinutes(_ timeStr: String) -> Int? {
        Self.parseTimeToMinutes(timeStr)
    }

    static func yOffset(forMinutes minutes: Int, sections: [SectionTime], periodHeight: CGFloat, periodSpacing: CGFloat) -> CGFloat {
        let secTimes = sections.compactMap { s -> (start: Int, end: Int)? in
            guard let sM = parseTimeToMinutes(s.startTime), let eM = parseTimeToMinutes(s.endTime) else { return nil }
            return (sM, eM)
        }
        return yOffset(forMinutes: minutes, sectionRanges: secTimes, periodHeight: periodHeight, periodSpacing: periodSpacing)
    }

    private static func yOffset(
        forMinutes minutes: Int,
        sectionRanges secTimes: [(start: Int, end: Int)],
        periodHeight: CGFloat,
        periodSpacing: CGFloat
    ) -> CGFloat {
        guard !secTimes.isEmpty else {
            return 0
        }

        let firstStart = secTimes.first!.start
        let lastEnd = secTimes.last!.end
        let totalSections = secTimes.count

        if minutes <= firstStart {
            return 0
        }

        if minutes >= lastEnd {
            let lastY = CGFloat(totalSections - 1) * (periodHeight + periodSpacing) + periodHeight
            return lastY
        }

        for (idx, st) in secTimes.enumerated() {
            let yTop = CGFloat(idx) * (periodHeight + periodSpacing)
            let yBottom = yTop + periodHeight

            if minutes >= st.start && minutes <= st.end {
                let span = CGFloat(max(1, st.end - st.start))
                let frac = CGFloat(minutes - st.start) / span
                return yTop + frac * periodHeight
            }

            if idx + 1 < secTimes.count {
                let nextSt = secTimes[idx + 1]
                if minutes > st.end && minutes < nextSt.start {
                    let breakSpan = CGFloat(max(1, nextSt.start - st.end))
                    let frac = CGFloat(minutes - st.end) / breakSpan
                    return yBottom + frac * periodSpacing
                }
            }
        }

        return CGFloat(totalSections - 1) * (periodHeight + periodSpacing)
    }

    private func yOffset(forMinutes minutes: Int, sections: [SectionTime], periodHeight: CGFloat, periodSpacing: CGFloat) -> CGFloat {
        Self.yOffset(forMinutes: minutes, sections: sections, periodHeight: periodHeight, periodSpacing: periodSpacing)
    }

    public nonisolated static func slotIndex(
        forY y: CGFloat,
        periodHeight: CGFloat,
        periodSpacing: CGFloat,
        sectionCount: Int
    ) -> Int? {
        guard sectionCount > 0, periodHeight > 0 else { return nil }
        let stride = periodHeight + max(0, periodSpacing)
        guard stride > 0 else { return nil }
        let totalHeight = CGFloat(sectionCount) * periodHeight + CGFloat(max(0, sectionCount - 1)) * max(0, periodSpacing)
        guard y >= 0, y < totalHeight else { return nil }
        return min(sectionCount - 1, max(0, Int(floor(y / stride))))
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

            VStack(alignment: .leading, spacing: 4) {
                // 1. Unified Pinned Header shared by both Week View and Day View (zero mode-switch jump)
                timetableHeaderRow(axisWidth: axisWidth, columnWidth: columnWidth)

                // 1.5 Pinned All-Day Banner Row
                allDayRow(axisWidth: axisWidth, columnWidth: columnWidth)

                // 2. Vertically Scrollable Timetable Canvas with native macOS scroll indicator
                ScrollViewReader { scrollProxy in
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
                                // Left Section Axis
                                SectionAxisView(
                                    sections: sections,
                                    periodHeight: dynamicPeriodHeight,
                                    showTime: settings.showSectionTimeInAxis
                                )
                                .frame(width: axisWidth)

                                if displayMode == .day {
                                    // Single Day Column for Day View
                                    let dayOfWeek = selectedDayOfWeek
                                    let dayItems = itemsByDay[dayOfWeek] ?? []
                                    let isToday = (dayOfWeek - 1 < dateStrings.count) && (dateStrings[dayOfWeek - 1] == todayDateString)

                                    dayColumn(dayOfWeek: dayOfWeek, items: dayItems, sections: sections, isToday: isToday, columnWidth: columnWidth, periodHeight: dynamicPeriodHeight)
                                        .frame(width: columnWidth)
                                } else {
                                    // Multi-day Columns for Week View
                                    ForEach(visibleDays, id: \.self) { dayOfWeek in
                                        let dayItems = itemsByDay[dayOfWeek] ?? []
                                        let isToday = (dayOfWeek - 1 < dateStrings.count) && (dateStrings[dayOfWeek - 1] == todayDateString)

                                        dayColumn(dayOfWeek: dayOfWeek, items: dayItems, sections: sections, isToday: isToday, columnWidth: columnWidth, periodHeight: dynamicPeriodHeight)
                                            .frame(width: columnWidth)
                                    }
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .frame(width: max(availableWidth, totalContentWidth), alignment: .leading)

                            // 3. Context-aware Empty State (distinguishes empty week vs empty semester)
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
                    .onChange(of: selectedOccurrenceId) { _, targetId in
                        if let targetId {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                scrollProxy.scrollTo(targetId, anchor: .center)
                            }
                        }
                    }
                }
            }
            .background {
                TrackpadSwipeCaptureView(
                    onSwipeLeft: {
                        if displayMode == .day {
                            onNextDay?()
                        } else {
                            onNextWeek?()
                        }
                    },
                    onSwipeRight: {
                        if displayMode == .day {
                            onPreviousDay?()
                        } else {
                            onPreviousWeek?()
                        }
                    }
                )
            }
        }
    }

    // MARK: - Unified Timetable Header (Identical Typography & Badge System for Week & Day Views)

    private func timetableHeaderRow(axisWidth: CGFloat, columnWidth: CGFloat) -> some View {
        let headerColor = Color(hex: settings.headerColorHex, defaultColor: Color(hex: "#1F1F1F"))
        let headerAppearance = Color.resolvedAppearance(hex: settings.headerColorHex)
        let badgeTextColor: Color = headerAppearance.isLight ? Color.black.opacity(0.88) : .white
        let isDayMode = (displayMode == .day)

        return HStack(alignment: .center, spacing: 4) {
            // Month indicator shared identically across Week View and Day View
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

    // MARK: - All-Day Banner Row (Native Mac / Google Calendar style)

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
                    Button(action: { onSelectOccurrence(it) }) {
                        Text(it.title)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color(hex: it.color, defaultColor: Color.accentColor))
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

    struct CardLayoutInfo: Identifiable {
        let id: String
        let item: TimelineItem
        let topOffset: CGFloat
        let cardHeight: CGFloat
        let cardWidth: CGFloat
        let xOffset: CGFloat
    }

    private struct ItemMetric {
        let item: TimelineItem
        let yTop: CGFloat
        let yBottom: CGFloat
        let height: CGFloat
    }

    // MARK: - Accurate Google Calendar Style Interval Conflict Layout

    static func itemsOverlap(_ a: TimelineItem, _ b: TimelineItem, sections: [SectionTime] = []) -> Bool {
        func minutesRange(for item: TimelineItem) -> (start: Int, end: Int)? {
            if let s = item.startTime, let e = item.endTime,
               let sm = parseTimeToMinutes(s), let em = parseTimeToMinutes(e), em > sm {
                return (sm, em)
            }
            var firstMatch: SectionTime?
            var lastMatch: SectionTime?
            for sec in sections where sec.section >= item.startSection && sec.section <= item.endSection {
                if firstMatch == nil { firstMatch = sec }
                lastMatch = sec
            }
            if let first = firstMatch, let last = lastMatch,
               let sm = parseTimeToMinutes(first.startTime), let em = parseTimeToMinutes(last.endTime), em > sm {
                return (sm, em)
            }
            if let s = item.startTime, let sm = parseTimeToMinutes(s) {
                return (sm, sm + 45)
            }
            return nil
        }

        if let aMin = minutesRange(for: a), let bMin = minutesRange(for: b) {
            return (aMin.start < bMin.end) && (bMin.start < aMin.end)
        }

        let aRange = min(a.startSection, a.endSection)...max(a.startSection, a.endSection)
        let bRange = min(b.startSection, b.endSection)...max(b.startSection, b.endSection)
        return aRange.overlaps(bRange)
    }

    static func computeDayLayout(
        items: [TimelineItem],
        sections: [SectionTime],
        columnWidth: CGFloat,
        periodHeight: CGFloat,
        periodSpacing: CGFloat,
        selectedOccurrenceId: String? = nil
    ) -> [CardLayoutInfo] {
        guard !items.isEmpty else { return [] }

        // Filter items:
        // 1. Active courses (current-week, non-cancelled) suppress overlapping calendar events
        //    UNLESS that event is explicitly selected (e.g., opened from a reminder notification).
        // 2. Surviving active items take absolute precedence over non-current week courses.
        let activeCourses = items.filter { $0.sourceType == .course && $0.isCurrentWeek && $0.status != .cancelled }
        let activeItems = items.filter { item in
            guard item.isCurrentWeek else { return false }
            if item.sourceType == .calendarEvent && item.id != selectedOccurrenceId {
                let overlapsActiveCourse = activeCourses.contains { course in
                    itemsOverlap(item, course, sections: sections)
                }
                if overlapsActiveCourse { return false }
            }
            return true
        }
        let nonCurrentItems = items.filter { !$0.isCurrentWeek }

        var displayItems = activeItems
        for nonCurr in nonCurrentItems {
            let overlapsActive = activeItems.contains { act in
                itemsOverlap(nonCurr, act, sections: sections)
            }
            if !overlapsActive {
                // If multiple non-current week courses overlap in the same empty slot,
                // keep the first one so they don't split the column unnecessarily.
                let overlapsExistingNonCurr = displayItems.contains { disp in
                    !disp.isCurrentWeek && itemsOverlap(disp, nonCurr, sections: sections)
                }
                if !overlapsExistingNonCurr {
                    displayItems.append(nonCurr)
                }
            }
        }

        // Precompute section time ranges and index map once for all items in the day.
        var sectionRanges: [(start: Int, end: Int)] = []
        sectionRanges.reserveCapacity(sections.count)
        var sectionIndexByNumber: [Int: Int] = [:]
        for (idx, s) in sections.enumerated() {
            sectionIndexByNumber[s.section] = idx
            if let sM = parseTimeToMinutes(s.startTime), let eM = parseTimeToMinutes(s.endTime) {
                sectionRanges.append((sM, eM))
            }
        }

        var metrics: [ItemMetric] = []
        metrics.reserveCapacity(displayItems.count)
        for item in displayItems {
            var yTop: CGFloat = 0
            var yBottom: CGFloat = 0

            if let sTime = item.startTime, let eTime = item.endTime,
               let sM = parseTimeToMinutes(sTime), let eM = parseTimeToMinutes(eTime), eM > sM {
                yTop = yOffset(forMinutes: sM, sectionRanges: sectionRanges, periodHeight: periodHeight, periodSpacing: periodSpacing)
                yBottom = yOffset(forMinutes: eM, sectionRanges: sectionRanges, periodHeight: periodHeight, periodSpacing: periodSpacing)
                let minH: CGFloat = 28
                if yBottom - yTop < minH {
                    yBottom = yTop + minH
                }
            } else {
                let sIdx = sectionIndexByNumber[item.startSection] ?? max(0, min(sections.count - 1, item.startSection - 1))
                let eIdx = sectionIndexByNumber[item.endSection] ?? max(sIdx, min(sections.count - 1, item.endSection - 1))
                yTop = CGFloat(sIdx) * (periodHeight + periodSpacing)
                let span = CGFloat(eIdx - sIdx + 1)
                let h = span * periodHeight + (span - 1) * periodSpacing
                yBottom = yTop + h
            }

            metrics.append(ItemMetric(item: item, yTop: yTop, yBottom: yBottom, height: max(24, yBottom - yTop)))
        }

        let sorted = metrics.sorted {
            if abs($0.yTop - $1.yTop) > 1.0 {
                return $0.yTop < $1.yTop
            }
            return $0.height > $1.height
        }

        // Form connected overlapping clusters
        var clusters: [[ItemMetric]] = []
        var currentCluster: [ItemMetric] = []
        var currentClusterBottom: CGFloat = -1

        for m in sorted {
            if currentCluster.isEmpty {
                currentCluster.append(m)
                currentClusterBottom = m.yBottom
            } else {
                if m.yTop < currentClusterBottom - 1.0 {
                    currentCluster.append(m)
                    currentClusterBottom = max(currentClusterBottom, m.yBottom)
                } else {
                    clusters.append(currentCluster)
                    currentCluster = [m]
                    currentClusterBottom = m.yBottom
                }
            }
        }
        if !currentCluster.isEmpty {
            clusters.append(currentCluster)
        }

        // Greedy column lane assignment for each cluster (Google Calendar algorithm)
        var result: [CardLayoutInfo] = []
        for cluster in clusters {
            var colEnds: [CGFloat] = []
            var assignedCols: [String: Int] = [:]

            for m in cluster {
                var placedCol: Int? = nil
                for c in 0..<colEnds.count {
                    if m.yTop >= colEnds[c] - 1.0 {
                        placedCol = c
                        colEnds[c] = m.yBottom
                        break
                    }
                }
                if let c = placedCol {
                    assignedCols[m.item.id] = c
                } else {
                    let newCol = colEnds.count
                    colEnds.append(m.yBottom)
                    assignedCols[m.item.id] = newCol
                }
            }

            let clusterColCount = max(1, colEnds.count)
            let spacing: CGFloat = 2
            let totalSpacing = CGFloat(clusterColCount - 1) * spacing
            let cardWidth = max(20, (columnWidth - totalSpacing) / CGFloat(clusterColCount))

            for m in cluster {
                let col = assignedCols[m.item.id] ?? 0
                let xOffset = CGFloat(col) * (cardWidth + spacing)
                result.append(CardLayoutInfo(
                    id: m.item.id,
                    item: m.item,
                    topOffset: m.yTop,
                    cardHeight: m.height,
                    cardWidth: cardWidth,
                    xOffset: xOffset
                ))
            }
        }

        return result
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

    private func computeDayLayout(items: [TimelineItem], sections: [SectionTime], columnWidth: CGFloat, periodHeight: CGFloat) -> [CardLayoutInfo] {
        Self.computeDayLayout(
            items: items,
            sections: sections,
            columnWidth: columnWidth,
            periodHeight: periodHeight,
            periodSpacing: periodSpacing,
            selectedOccurrenceId: selectedOccurrenceId
        )
    }

    @ViewBuilder
    private func dayColumn(dayOfWeek: Int, items: [TimelineItem], sections: [SectionTime], isToday: Bool, columnWidth: CGFloat, periodHeight: CGFloat) -> some View {
        let totalSections = sections.count
        let totalHeight = CGFloat(totalSections) * periodHeight + CGFloat(max(0, totalSections - 1)) * periodSpacing
        let layoutItems = computeDayLayout(items: items, sections: sections, columnWidth: columnWidth, periodHeight: periodHeight)

        ZStack(alignment: .topLeading) {
            // Distinct Today vertical column wash/highlight (adaptive Light/Dark contrast)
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

            // Single Canvas-backed slot track per column so empty slots never allocate 84+ SwiftUI buttons/popovers
            DayEmptySlotTrackView(
                sections: sections,
                isToday: isToday,
                cornerRadius: CGFloat(settings.cardCornerRadius),
                showGridLines: settings.showGridGuideLines,
                periodHeight: periodHeight,
                periodSpacing: periodSpacing,
                columnWidth: columnWidth,
                onAddCourse: { section in
                    onAddCourseAt?(dayOfWeek, section)
                },
                onAddCalendarEvent: { section in
                    onAddCalendarEventAt?(dayOfWeek, section)
                }
            )

            // Overlay Course & Calendar Event Cards (Side-by-side without collision)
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
                .id(layout.item.id)
                .popover(isPresented: occurrencePopoverBinding(for: layout.item), arrowEdge: edge) {
                    if let builder = popoverContent {
                        builder(layout.item)
                    }
                }
                .offset(x: layout.xOffset, y: layout.topOffset)
            }

            // Current Time Indicator (Accent line like Google Calendar if today)
            if isToday {
                currentTimeIndicator(sections: sections, periodHeight: periodHeight, totalWidth: columnWidth)
            }
        }
        .frame(width: columnWidth, height: totalHeight)
    }

    @ViewBuilder
    private func currentTimeIndicator(sections: [SectionTime], periodHeight: CGFloat, totalWidth: CGFloat) -> some View {
        let firstStart = sections.first.flatMap { parseTimeToMinutes($0.startTime) } ?? 480
        let lastEnd = sections.last.flatMap { parseTimeToMinutes($0.endTime) } ?? 1290

        if isWindowVisible {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                currentTimeIndicatorLine(
                    date: context.date,
                    firstStart: firstStart,
                    lastEnd: lastEnd,
                    sections: sections,
                    periodHeight: periodHeight,
                    totalWidth: totalWidth
                )
            }
        } else {
            currentTimeIndicatorLine(
                date: Date(),
                firstStart: firstStart,
                lastEnd: lastEnd,
                sections: sections,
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
        sections: [SectionTime],
        periodHeight: CGFloat,
        totalWidth: CGFloat
    ) -> some View {
        let cal = Calendar.current
        let currentMinutes = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        if currentMinutes >= firstStart && currentMinutes <= lastEnd {
            let yPos = yOffset(forMinutes: currentMinutes, sections: sections, periodHeight: periodHeight, periodSpacing: periodSpacing)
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

/// Isolated header day cell so hover highlights in Day View never invalidate the grid body.
private struct TimetableDayHeaderCellView: View {
    let dayName: String
    let dayNumber: String
    let isToday: Bool
    let isHighlighted: Bool
    let isDayMode: Bool
    let columnWidth: CGFloat
    let headerColor: Color
    let badgeTextColor: Color
    let onTap: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        let cell = VStack(spacing: 4) {
            Text(dayName)
                .font(.system(size: 12.5, weight: (isHighlighted || isToday) ? .bold : .medium))
                .foregroundColor((isHighlighted || isToday) ? .primary : .secondary.opacity(0.85))

            if isHighlighted {
                Text(dayNumber)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(badgeTextColor)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: ClassFlowDesign.dayBadgeRadius, style: .continuous)
                            .fill(headerColor)
                    )
            } else if isToday {
                Text(dayNumber)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: ClassFlowDesign.dayBadgeRadius, style: .continuous)
                            .strokeBorder(headerColor.opacity(0.65), lineWidth: 1.2)
                    )
            } else {
                Text(dayNumber)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundColor(.secondary.opacity(0.8))
                    .frame(width: 22, height: 22)
            }
        }

        if isDayMode {
            Button(action: onTap) {
                cell
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: ClassFlowDesign.controlRadius, style: .continuous)
                            .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: ClassFlowDesign.controlRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isHovered = hovering
            }
        } else {
            cell
                .frame(width: columnWidth)
        }
    }
}

/// Single-Canvas interactive track for all empty slots in a day column.
/// Replaces per-section SwiftUI Button/Popover instances (up to 84+ views per week) with one GPU Canvas + hit handler.
private struct DayEmptySlotTrackView: View {
    let sections: [SectionTime]
    let isToday: Bool
    let cornerRadius: CGFloat
    let showGridLines: Bool
    let periodHeight: CGFloat
    let periodSpacing: CGFloat
    let columnWidth: CGFloat
    let onAddCourse: (Int) -> Void
    let onAddCalendarEvent: (Int) -> Void

    @State private var hoveredIndex: Int? = nil
    @State private var popoverIndex: Int? = nil
    @State private var isShowingPopover: Bool = false

    private var totalHeight: CGFloat {
        CGFloat(sections.count) * periodHeight + CGFloat(max(0, sections.count - 1)) * periodSpacing
    }

    private func yOrigin(forIndex index: Int) -> CGFloat {
        CGFloat(index) * (periodHeight + periodSpacing)
    }

    private func targetSection(forIndex index: Int?) -> Int {
        guard !sections.isEmpty else { return 1 }
        if let index, index >= 0, index < sections.count {
            return sections[index].section
        }
        return sections[0].section
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas(rendersAsynchronously: false) { context, size in
                let strideY = periodHeight + periodSpacing
                for idx in 0..<sections.count {
                    let y = CGFloat(idx) * strideY
                    let rect = CGRect(x: 0, y: y, width: size.width, height: periodHeight)
                    let isHovered = (hoveredIndex == idx) || (isShowingPopover && popoverIndex == idx)
                    let path = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)

                    if isHovered {
                        context.fill(path, with: .color(.white.opacity(0.18)))
                    } else if isToday {
                        context.fill(path, with: .color(.white.opacity(0.04)))
                    }

                    if isHovered {
                        let strokePath = Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: max(0, cornerRadius - 0.5), style: .continuous)
                        context.stroke(strokePath, with: .color(.white.opacity(0.35)), lineWidth: 1.0)
                    } else if showGridLines {
                        let strokePath = Path(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25), cornerRadius: max(0, cornerRadius - 0.25), style: .continuous)
                        context.stroke(strokePath, with: .color(.white.opacity(0.12)), lineWidth: 0.5)
                    }
                }
            }
            .allowsHitTesting(false)

            if let hoverIdx = hoveredIndex, hoverIdx >= 0, hoverIdx < sections.count {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.6))
                    .frame(width: columnWidth, height: periodHeight)
                    .offset(y: yOrigin(forIndex: hoverIdx))
                    .allowsHitTesting(false)
            }

            let anchorIdx = max(0, min(max(0, sections.count - 1), popoverIndex ?? 0))
            Color.clear
                .frame(width: columnWidth, height: max(1, periodHeight))
                .offset(y: yOrigin(forIndex: anchorIdx))
                .allowsHitTesting(false)
                .popover(isPresented: $isShowingPopover, arrowEdge: .top) {
                    let secNumber = targetSection(forIndex: popoverIndex)
                    VStack(alignment: .leading, spacing: 2) {
                        Button {
                            isShowingPopover = false
                            onAddCourse(secNumber)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "book.pages")
                                    .font(.system(size: 13))
                                    .foregroundColor(.accentColor)
                                    .frame(width: 18)
                                Text("添加课程")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.primary)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.001)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Divider()
                            .padding(.vertical, 1)

                        Button {
                            isShowingPopover = false
                            onAddCalendarEvent(secNumber)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "calendar.badge.plus")
                                    .font(.system(size: 13))
                                    .foregroundColor(.accentColor)
                                    .frame(width: 18)
                                Text("添加日程")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.primary)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.001)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(6)
                    .frame(width: 130)
                }
        }
        .frame(width: columnWidth, height: totalHeight)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let location):
                let idx = TimetableGridView.slotIndex(
                    forY: location.y,
                    periodHeight: periodHeight,
                    periodSpacing: periodSpacing,
                    sectionCount: sections.count
                )
                if hoveredIndex != idx {
                    hoveredIndex = idx
                }
            case .ended:
                if hoveredIndex != nil {
                    hoveredIndex = nil
                }
            }
        }
        .onTapGesture(coordinateSpace: .local) { location in
            guard let idx = TimetableGridView.slotIndex(
                forY: location.y,
                periodHeight: periodHeight,
                periodSpacing: periodSpacing,
                sectionCount: sections.count
            ) else { return }
            popoverIndex = idx
            isShowingPopover = true
        }
        .contextMenu {
            let secNumber = targetSection(forIndex: hoveredIndex ?? popoverIndex)
            Button {
                onAddCourse(secNumber)
            } label: {
                Label("添加课程", systemImage: "book.pages")
            }

            Button {
                onAddCalendarEvent(secNumber)
            } label: {
                Label("添加日程", systemImage: "calendar.badge.plus")
            }
        }
        .help("点击添加课程或日程")
    }
}
