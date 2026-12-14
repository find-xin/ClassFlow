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
