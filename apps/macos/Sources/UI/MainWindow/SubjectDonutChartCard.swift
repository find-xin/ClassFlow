import SwiftUI
import ClassFlowCore

/// Interactive Donut chart card showing subject focus distribution across selectable time windows.
struct SubjectDonutChartSection: View {
    let records: [PomodoroRecord]
    let dataSignature: Int

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedDonutRange: PomodoroStatisticsView.DonutTimeRange = .month
    @State private var hoveredDonutIndex: Int? = nil
    @State private var cachedSlices: [CourseSliceItem]
    @State private var cachedTotalMinutes: Int

    private struct CourseSliceItem: Identifiable {
        let id: String
        let name: String
        let minutes: Int
        let percentage: Double
        let paletteIndex: Int
        let startAngle: Angle
        let endAngle: Angle
    }

    init(records: [PomodoroRecord], dataSignature: Int) {
        self.records = records
        self.dataSignature = dataSignature
        let initial = Self.computeDonut(records: records, range: .month)
        self._cachedSlices = State(initialValue: initial.slices)
        self._cachedTotalMinutes = State(initialValue: initial.totalMinutes)
    }

    private func sliceColor(for paletteIndex: Int) -> Color {
        let amber = colorScheme == .dark ? Color(hex: "#E8A87C") : Color(hex: "#C47A45")
        let palette: [Color] = [
            .accentColor,
            Color(hex: "#5B7FB5"),
            Color(hex: "#56A3A6"),
            amber,
            Color(hex: "#9B59B6"),
            Color(hex: "#3498DB")
        ]
        return palette[paletteIndex % palette.count]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("学科投入环形分布")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()

                Picker("", selection: $selectedDonutRange) {
                    Text("7天").tag(PomodoroStatisticsView.DonutTimeRange.week)
                    Text("30天").tag(PomodoroStatisticsView.DonutTimeRange.month)
                    Text("按年").tag(PomodoroStatisticsView.DonutTimeRange.year)
                    Text("全部").tag(PomodoroStatisticsView.DonutTimeRange.all)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .frame(width: 188)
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
                            .fill(sliceColor(for: slice.paletteIndex))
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
                                    .foregroundColor(sliceColor(for: item.paletteIndex))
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
                                    .fill(sliceColor(for: slice.paletteIndex))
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

                        if cachedSlices.count > 5 {
                            let overflowCount = cachedSlices.count - 5
                            let overflowMinutes = cachedSlices.dropFirst(5).reduce(0) { $0 + $1.minutes }
                            let overflowPct = cachedSlices.dropFirst(5).reduce(0.0) { $0 + $1.percentage }
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(Color.secondary.opacity(0.4))
                                    .frame(width: 8, height: 8)

                                Text("+ 其余 \(overflowCount) 项")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)

                                Spacer()

                                Text("\(Int(round(overflowPct * 100)))%")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundColor(.secondary)

                                Text("\(overflowMinutes)m")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(.secondary.opacity(0.8))
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(minHeight: 155)
            }
        }
        .classFlowCard()
        .onChange(of: selectedDonutRange) { _, _ in rebuildDonut() }
        .onChange(of: dataSignature) { _, _ in rebuildDonut() }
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
        let result = Self.computeDonut(records: records, range: selectedDonutRange)
        cachedSlices = result.slices
        cachedTotalMinutes = result.totalMinutes
    }

    private static func computeDonut(
        records: [PomodoroRecord],
        range: PomodoroStatisticsView.DonutTimeRange
    ) -> (slices: [CourseSliceItem], totalMinutes: Int) {
        let now = Date()
        let filtered = records.filter { rec in
            let elapsed = now.timeIntervalSince(rec.completedAt)
            switch range {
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

        let total = max(1, totalMins)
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
                paletteIndex: idx,
                startAngle: start,
                endAngle: end
            ))
        }
        return (slices, totalMins)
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
