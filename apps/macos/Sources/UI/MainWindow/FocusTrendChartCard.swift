import SwiftUI
import ClassFlowCore

/// Multi-period Bar + Line trend card for Pomodoro/Focus duration and session frequency.
struct FocusTrendChartSection: View {
    let dailyMinutes: [String: Int]
    let dailyCounts: [String: Int]
    let dataSignature: Int

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTrendPeriod: PomodoroStatisticsView.TrendPeriod = .past7Days
    @State private var cachedPoints: [TrendDataPoint]

    private struct TrendDataPoint: Identifiable {
        let id: String
        let label: String
        let minutes: Int
        let count: Int
        let isCurrent: Bool
    }

    init(dailyMinutes: [String: Int], dailyCounts: [String: Int], dataSignature: Int) {
        self.dailyMinutes = dailyMinutes
        self.dailyCounts = dailyCounts
        self.dataSignature = dataSignature
        self._cachedPoints = State(initialValue: Self.computeTrendPoints(
            for: .past7Days,
            dailyMinutes: dailyMinutes,
            dailyCounts: dailyCounts
        ))
    }

    private var trendAccent: Color {
        colorScheme == .dark ? Color(hex: "#E8A87C") : Color(hex: "#C47A45")
    }

    var body: some View {
        let dataPoints = cachedPoints
        let maxMinutes = max(60, dataPoints.map(\.minutes).max() ?? 60)
        let maxCount = max(4, dataPoints.map(\.count).max() ?? 4)
        let barSpacing: CGFloat = selectedTrendPeriod == .past7Days ? 14 : 8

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
                .controlSize(.small)
                .frame(width: 196)
            }

            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: barSpacing) {
                    ForEach(dataPoints) { point in
                        VStack(spacing: 5) {
                            Text(point.minutes > 0 ? "\(point.minutes)m" : "")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundColor(point.isCurrent ? .accentColor : .secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(height: 12)

                            let barHeight = CGFloat(point.minutes) / CGFloat(maxMinutes) * 106.0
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
                            .frame(height: 110)

                            Text(point.label)
                                .font(.system(size: 10, weight: point.isCurrent ? .bold : .medium))
                                .foregroundColor(point.isCurrent ? .accentColor : .secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    let count = dataPoints.count
                    guard count > 1 else { return }
                    let colWidth = max(1, (w - barSpacing * CGFloat(count - 1)) / CGFloat(count))
                    let topInset: CGFloat = 17
                    let bottomInset: CGFloat = 22
                    let plotHeight = max(1, h - topInset - bottomInset)
                    let accent = trendAccent

                    var path = Path()
                    for (index, point) in dataPoints.enumerated() {
                        let x = CGFloat(index) * (colWidth + barSpacing) + colWidth / 2
                        let ratio = CGFloat(point.count) / CGFloat(maxCount)
                        let y = topInset + plotHeight * (1.0 - ratio)
                        if index == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    context.stroke(
                        path,
                        with: .color(accent),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round, dash: [4, 3])
                    )

                    for (index, point) in dataPoints.enumerated() {
                        let x = CGFloat(index) * (colWidth + barSpacing) + colWidth / 2
                        let ratio = CGFloat(point.count) / CGFloat(maxCount)
                        let y = topInset + plotHeight * (1.0 - ratio)
                        let dotRect = CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5)
                        context.fill(Path(ellipseIn: dotRect), with: .color(accent))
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
                        .stroke(trendAccent, lineWidth: 2)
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
        .onChange(of: selectedTrendPeriod) { _, _ in rebuildPoints() }
        .onChange(of: dataSignature) { _, _ in rebuildPoints() }
    }

    private func rebuildPoints() {
        cachedPoints = Self.computeTrendPoints(
            for: selectedTrendPeriod,
            dailyMinutes: dailyMinutes,
            dailyCounts: dailyCounts
        )
    }

    private static func computeTrendPoints(
        for period: PomodoroStatisticsView.TrendPeriod,
        dailyMinutes: [String: Int],
        dailyCounts: [String: Int]
    ) -> [TrendDataPoint] {
        let cal = Calendar.current
        let now = Date()
        let todayKey = SharedFormatters.formatYYYYMMDD(now)

        switch period {
        case .past7Days:
            var points: [TrendDataPoint] = []
            let dfLabel = PomodoroStatisticsView.DateFormatters.weekdayShort

            for i in (0..<7).reversed() {
                if let d = cal.date(byAdding: .day, value: -i, to: now) {
                    let key = SharedFormatters.formatYYYYMMDD(d)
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
                            let key = SharedFormatters.formatYYYYMMDD(d)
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
