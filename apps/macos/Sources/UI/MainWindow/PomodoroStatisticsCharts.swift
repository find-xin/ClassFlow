import SwiftUI
import ClassFlowCore

/// 24-week GitHub-style focus contribution heatmap rendered via a single GPU `Canvas`
/// with one `.onContinuousHover` region (replacing 168 individual subviews & NSTrackingAreas).
struct HeatmapCardSection: View {
    let weeks: [PomodoroStatisticsView.HeatmapWeekItem]
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredDayInfo: (dateStr: String, minutes: Int, count: Int)? = nil

    private let cellWidth: CGFloat = 15
    private let cellHeight: CGFloat = 14
    private let spacing: CGFloat = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Text("🧱")
                    Text("专注热力图谱")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.primary)
                }

                Spacer()

                HStack(spacing: 5) {
                    Text("少")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)

                    heatCell(level: 0)
                    heatCell(level: 1)
                    heatCell(level: 2)
                    heatCell(level: 3)
                    heatCell(level: 4)

                    Text("多")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }

            heatmapGrid

            HStack(spacing: 8) {
                if let info = hoveredDayInfo {
                    Circle()
                        .fill(heatColor(for: info.minutes))
                        .frame(width: 8, height: 8)
                    Text(info.dateStr)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.primary)
                    Text("•")
                        .foregroundColor(.secondary)
                    Text("专注 \(info.minutes) 分钟（\(info.count) 次专注）")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                } else {
                    Text("悬停任意方格查看当日专注详情")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary.opacity(0.75))
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
        }
        .classFlowCard()
    }

    private var heatmapGrid: some View {
        let weekDaysLabels = ["一", "二", "三", "四", "五", "六", "日"]
        let cols = max(1, weeks.count)
        let canvasWidth = CGFloat(cols) * cellWidth + CGFloat(max(0, cols - 1)) * spacing
        let canvasHeight = 7 * cellHeight + 6 * spacing
        let borderDefaultColor = colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04)

        return HStack(alignment: .top, spacing: 8) {
            VStack(spacing: spacing) {
                ForEach(0..<7, id: \.self) { dayIndex in
                    Text(weekDaysLabels[dayIndex])
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.secondary.opacity(0.75))
                        .frame(height: cellHeight)
                }
            }
            .padding(.top, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                Canvas(opaque: false, rendersAsynchronously: true) { context, _ in
                    let stepX = cellWidth + spacing
                    let stepY = cellHeight + spacing
                    for (colIdx, week) in weeks.enumerated() {
                        let x = CGFloat(colIdx) * stepX
                        for (rowIdx, day) in week.days.enumerated() where rowIdx < 7 {
                            guard !day.isFuture else { continue }
                            let y = CGFloat(rowIdx) * stepY
                            let rect = CGRect(x: x, y: y, width: cellWidth, height: cellHeight)
                            let path = Path(roundedRect: rect, cornerRadius: 3.5, style: .continuous)
                            context.fill(path, with: .color(heatColor(for: day.minutes)))
                            let strokeColor = day.isToday ? Color.accentColor : borderDefaultColor
                            context.stroke(path, with: .color(strokeColor), lineWidth: day.isToday ? 1.5 : 0.5)
                        }
                    }
                }
                .frame(width: canvasWidth, height: canvasHeight)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        let stepX = cellWidth + spacing
                        let stepY = cellHeight + spacing
                        let adjY = loc.y - 2
                        guard loc.x >= 0, adjY >= 0 else {
                            if hoveredDayInfo != nil { hoveredDayInfo = nil }
                            return
                        }
                        let col = Int(loc.x / stepX)
                        let row = Int(adjY / stepY)
                        let inCellX = loc.x - CGFloat(col) * stepX <= cellWidth
                        let inCellY = adjY - CGFloat(row) * stepY <= cellHeight
                        if col >= 0 && col < weeks.count && row >= 0 && row < weeks[col].days.count && inCellX && inCellY {
                            let day = weeks[col].days[row]
                            if !day.isFuture {
                                if hoveredDayInfo?.dateStr != day.dateKey {
                                    hoveredDayInfo = (day.dateKey, day.minutes, day.count)
                                }
                                return
                            }
                        }
                        if hoveredDayInfo != nil { hoveredDayInfo = nil }
                    case .ended:
                        if hoveredDayInfo != nil { hoveredDayInfo = nil }
                    }
                }
            }
        }
    }

    private func heatLevel(for minutes: Int) -> Int {
        if minutes == 0 { return 0 }
        if minutes <= 25 { return 1 }
        if minutes <= 50 { return 2 }
        if minutes <= 100 { return 3 }
        return 4
    }

    private func heatColor(for minutes: Int) -> Color {
        switch heatLevel(for: minutes) {
        case 0: return Color.primary.opacity(0.05)
        case 1: return Color.accentColor.opacity(0.32)
        case 2: return Color.accentColor.opacity(0.58)
        case 3: return Color.accentColor.opacity(0.82)
        default: return Color.accentColor
        }
    }

    private func heatCell(level: Int) -> some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(heatColor(for: level == 0 ? 0 : (level == 1 ? 20 : (level == 2 ? 40 : (level == 3 ? 80 : 150)))))
            .frame(width: 10, height: 10)
    }
}

struct FocusTrendChartSection: View {
    let dailyMinutes: [String: Int]
    let dailyCounts: [String: Int]
    let dataSignature: Int

    @State private var selectedTrendPeriod: PomodoroStatisticsView.TrendPeriod = .past7Days
    @State private var cachedPoints: [TrendDataPoint] = []

    private struct TrendDataPoint: Identifiable {
        let id: String
        let label: String
        let minutes: Int
        let count: Int
        let isCurrent: Bool
    }

    var body: some View {
        let dataPoints = cachedPoints
        let maxMinutes = max(60, dataPoints.map { $0.minutes }.max() ?? 60)
        let maxCount = max(4, dataPoints.map { $0.count }.max() ?? 4)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("专注趋势洞察")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                Picker("", selection: $selectedTrendPeriod) {
                    ForEach(PomodoroStatisticsView.TrendPeriod.allCases) { period in
                        Text(period.rawValue).tag(period)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 210)
            }

            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: selectedTrendPeriod == .past7Days ? 14 : 8) {
                    ForEach(dataPoints) { point in
                        VStack(spacing: 5) {
                            Text(point.minutes > 0 ? "\(point.minutes)m" : "")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundColor(point.isCurrent ? .accentColor : .secondary)
                                .frame(height: 12)

                            GeometryReader { barProxy in
                                let barHeight = CGFloat(point.minutes) / CGFloat(maxMinutes) * (barProxy.size.height - 4)
                                VStack {
                                    Spacer(minLength: 0)
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(
                                            point.isCurrent
                                                ? LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                                                : LinearGradient(colors: [Color(hex: "#5B7FB5"), Color(hex: "#7A9FD3")], startPoint: .top, endPoint: .bottom)
                                        )
                                        .frame(height: max(4, barHeight))
                                }
                            }
                            .frame(height: 110)

                            Text(point.label)
                                .font(.system(size: 10, weight: point.isCurrent ? .bold : .medium))
                                .foregroundColor(point.isCurrent ? .accentColor : .secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                GeometryReader { lineProxy in
                    let w = lineProxy.size.width
                    let h = lineProxy.size.height - 20
                    let count = dataPoints.count
                    if count > 1 {
                        let stepX = w / CGFloat(count)

                        Path { path in
                            for (index, point) in dataPoints.enumerated() {
                                let x = stepX * CGFloat(index) + stepX / 2
                                let ratio = CGFloat(point.count) / CGFloat(maxCount)
                                let y = h - (ratio * (h - 20))

                                if index == 0 {
                                    path.move(to: CGPoint(x: x, y: y))
                                } else {
                                    path.addLine(to: CGPoint(x: x, y: y))
                                }
                            }
                        }
                        .stroke(
                            Color(hex: "#E8A87C"),
                            style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round, dash: [4, 3])
                        )

                        ForEach(Array(dataPoints.enumerated()), id: \.offset) { index, point in
                            let x = stepX * CGFloat(index) + stepX / 2
                            let ratio = CGFloat(point.count) / CGFloat(maxCount)
                            let y = h - (ratio * (h - 20))

                            Circle()
                                .fill(Color(hex: "#E8A87C"))
                                .frame(width: 5, height: 5)
                                .position(x: x, y: y)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .frame(height: 155)

            HStack(spacing: 16) {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(LinearGradient(colors: [Color(hex: "#5B7FB5"), Color(hex: "#7A9FD3")], startPoint: .top, endPoint: .bottom))
                        .frame(width: 10, height: 10)
                    Text("专注时长 (柱状)")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 5) {
                    Circle()
                        .stroke(Color(hex: "#E8A87C"), lineWidth: 2)
                        .frame(width: 8, height: 8)
                    Text("专注频次 (趋势折线)")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }

                Spacer()
            }
            .padding(.top, 4)
        }
        .classFlowCard()
        .onAppear { rebuildPoints() }
        .onChange(of: selectedTrendPeriod) { _, _ in rebuildPoints() }
        .onChange(of: dataSignature) { _, _ in rebuildPoints() }
    }

    private func rebuildPoints() {
        cachedPoints = computeTrendPoints(for: selectedTrendPeriod)
    }

    private func computeTrendPoints(for period: PomodoroStatisticsView.TrendPeriod) -> [TrendDataPoint] {
        let cal = Calendar.current
        let dfDay = PomodoroStatisticsView.DateFormatters.yyyyMMdd
        let now = Date()
        let todayKey = dfDay.string(from: now)

        switch period {
        case .past7Days:
            var points: [TrendDataPoint] = []
            let dfLabel = PomodoroStatisticsView.DateFormatters.weekdayShort

            for i in (0..<7).reversed() {
                if let d = cal.date(byAdding: .day, value: -i, to: now) {
                    let key = dfDay.string(from: d)
                    let mins = dailyMinutes[key] ?? 0
                    let count = dailyCounts[key] ?? 0
                    let label = dfLabel.string(from: d).replacingOccurrences(of: "周", with: "")
                    points.append(TrendDataPoint(
                        id: key,
                        label: label,
                        minutes: mins,
                        count: count,
                        isCurrent: (key == todayKey)
                    ))
                }
            }
            return points

        case .weekly:
            var points: [TrendDataPoint] = []
            let todayWeekday = cal.component(.weekday, from: now)
            let mondayOffset = (todayWeekday == 1 ? -6 : 2 - todayWeekday)
            let thisMonday = cal.date(byAdding: .day, value: mondayOffset, to: now) ?? now
            for w in (0..<8).reversed() {
                if let weekStart = cal.date(byAdding: .weekOfYear, value: -w, to: thisMonday) {
                    let weekNum = cal.component(.weekOfYear, from: weekStart)
                    var totalMins = 0
                    var totalSessions = 0

                    for dayOffset in 0..<7 {
                        if let d = cal.date(byAdding: .day, value: dayOffset, to: weekStart) {
                            let key = dfDay.string(from: d)
                            totalMins += dailyMinutes[key] ?? 0
                            totalSessions += dailyCounts[key] ?? 0
                        }
                    }

                    points.append(TrendDataPoint(
                        id: "w\(weekNum)_\(w)",
                        label: "第\(weekNum)周",
                        minutes: totalMins,
                        count: totalSessions,
                        isCurrent: (w == 0)
                    ))
                }
            }
            return points

        case .monthly:
            var points: [TrendDataPoint] = []
            let dfMonth = PomodoroStatisticsView.DateFormatters.monthOnly

            for m in (0..<6).reversed() {
                if let monthDate = cal.date(byAdding: .month, value: -m, to: now) {
                    let mLabel = dfMonth.string(from: monthDate)
                    let year = cal.component(.year, from: monthDate)
                    let month = cal.component(.month, from: monthDate)
                    let prefix = String(format: "%04d-%02d", year, month)

                    var totalMins = 0
                    var totalSessions = 0

                    for (dateStr, mins) in dailyMinutes where dateStr.hasPrefix(prefix) {
                        totalMins += mins
                        totalSessions += dailyCounts[dateStr] ?? 0
                    }

                    points.append(TrendDataPoint(
                        id: mLabel,
                        label: mLabel,
                        minutes: totalMins,
                        count: totalSessions,
                        isCurrent: (m == 0)
                    ))
                }
            }
            return points
        }
    }
}

struct SubjectDonutChartSection: View {
    let records: [PomodoroRecord]

    @State private var selectedDonutRange: PomodoroStatisticsView.DonutTimeRange = .month
    @State private var hoveredDonutIndex: Int? = nil
    @State private var cachedSlices: [CourseSliceItem] = []
    @State private var cachedTotalMinutes: Int = 0

    private struct CourseSliceItem: Identifiable {
        let id: String
        let name: String
        let minutes: Int
        let percentage: Double
        let color: Color
        let startAngle: Angle
        let endAngle: Angle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("学科投入环形分布")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()

                Picker("", selection: $selectedDonutRange) {
                    ForEach(PomodoroStatisticsView.DonutTimeRange.allCases) { r in
                        Text(r.rawValue).tag(r)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 230)
            }

            if cachedSlices.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "chart.pie.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary.opacity(0.35))
                    Text("暂无学科专注数据")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    Text("在待办中关联课表课程即可生成环形投入图")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.8))
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            } else {
                HStack(spacing: 18) {
                    ZStack {
                        ForEach(Array(cachedSlices.enumerated()), id: \.element.id) { index, slice in
                            DonutSlice(
                                startAngle: slice.startAngle,
                                endAngle: slice.endAngle,
                                innerRadiusRatio: 0.62
                            )
                            .fill(slice.color)
                            .scaleEffect(hoveredDonutIndex == index ? 1.05 : 1.0)
                            .animation(.easeOut(duration: 0.12), value: hoveredDonutIndex)
                        }

                        VStack(spacing: 2) {
                            if let hIdx = hoveredDonutIndex, hIdx < cachedSlices.count {
                                let item = cachedSlices[hIdx]
                                Text(item.name)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                Text("\(item.minutes)m")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundColor(item.color)
                                Text("\(Int(round(item.percentage * 100)))%")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                            } else {
                                Text("总投入")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text(String(format: "%.1f", Double(cachedTotalMinutes) / 60.0))
                                    .font(.system(size: 18, weight: .bold, design: .rounded))
                                    .foregroundColor(.primary)
                                Text("小时")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(width: 80)
                    }
                    .frame(width: 140, height: 140)
                    .contentShape(Circle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let loc):
                            updateHoveredSlice(at: loc, size: CGSize(width: 140, height: 140))
                        case .ended:
                            if hoveredDonutIndex != nil {
                                hoveredDonutIndex = nil
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(Array(cachedSlices.prefix(5).enumerated()), id: \.element.id) { index, slice in
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(slice.color)
                                    .frame(width: 8, height: 8)

                                Text(slice.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)

                                Spacer()

                                Text("\(Int(round(slice.percentage * 100)))%")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundColor(.secondary)

                                Text("\(slice.minutes)m")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(.secondary.opacity(0.8))
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                            .onHover { isHovered in
                                let target = isHovered ? index : nil
                                if hoveredDonutIndex != target {
                                    hoveredDonutIndex = target
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(minHeight: 155)
            }
        }
        .classFlowCard()
        .onAppear { rebuildDonut() }
        .onChange(of: selectedDonutRange) { _, _ in rebuildDonut() }
        .onChange(of: records) { _, _ in rebuildDonut() }
    }

    private func updateHoveredSlice(at location: CGPoint, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let dx = location.x - center.x
        let dy = location.y - center.y
        let radius = sqrt(dx * dx + dy * dy)
        let innerRadius = (min(size.width, size.height) / 2) * 0.62
        let outerRadius = (min(size.width, size.height) / 2) + 6

        guard radius >= innerRadius && radius <= outerRadius else {
            if hoveredDonutIndex != nil { hoveredDonutIndex = nil }
            return
        }

        let rad = atan2(dy, dx)
        var deg = rad * 180.0 / .pi
        if deg < -90.0 {
            deg += 360.0
        }

        var matchIndex: Int? = nil
        for (index, slice) in cachedSlices.enumerated() {
            if deg >= slice.startAngle.degrees && deg < slice.endAngle.degrees {
                matchIndex = index
                break
            }
        }
        if hoveredDonutIndex != matchIndex {
            hoveredDonutIndex = matchIndex
        }
    }

    private func rebuildDonut() {
        hoveredDonutIndex = nil
        let now = Date()
        let filtered = records.filter { rec in
            let elapsed = now.timeIntervalSince(rec.completedAt)
            switch selectedDonutRange {
            case .week: return elapsed >= 0 && elapsed < 7 * 86400
            case .month: return elapsed >= 0 && elapsed < 30 * 86400
            case .year: return elapsed >= 0 && elapsed < 365 * 86400
            case .all: return true
            }
        }

        var map: [String: Int] = [:]
        var totalMins = 0
        for rec in filtered {
            let name = rec.courseName ?? rec.tag
            map[name, default: 0] += rec.durationMinutes
            totalMins += rec.durationMinutes
        }
        cachedTotalMinutes = totalMins

        let total = max(1, totalMins)
        let colors: [Color] = [
            .accentColor,
            Color(hex: "#5B7FB5"),
            Color(hex: "#56A3A6"),
            Color(hex: "#E8A87C"),
            Color(hex: "#9B59B6"),
            Color(hex: "#3498DB")
        ]

        var slices: [CourseSliceItem] = []
        var currentAngle: Double = -90.0
        for (idx, entry) in map.sorted(by: { $0.value > $1.value }).enumerated() {
            let pct = Double(entry.value) / Double(total)
            let angleDelta = pct * 360.0
            let start = Angle(degrees: currentAngle)
            let end = Angle(degrees: currentAngle + angleDelta)
            currentAngle += angleDelta

            slices.append(CourseSliceItem(
                id: entry.key,
                name: entry.key,
                minutes: entry.value,
                percentage: pct,
                color: colors[idx % colors.count],
                startAngle: start,
                endAngle: end
            ))
        }
        cachedSlices = slices
    }
}

/// Custom Donut Slice Shape in native SwiftUI
public struct DonutSlice: Shape {
    public var startAngle: Angle
    public var endAngle: Angle
    public var innerRadiusRatio: CGFloat = 0.6

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = min(rect.width, rect.height) / 2
        let innerRadius = outerRadius * innerRadiusRatio

        path.addArc(center: center, radius: outerRadius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        path.addArc(center: center, radius: innerRadius, startAngle: endAngle, endAngle: startAngle, clockwise: true)
        path.closeSubpath()
        return path
    }
}
