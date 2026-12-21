import SwiftUI
import ClassFlowCore

/// Interactive 1..25 week matrix multi-selection grid matching AISchedule & WakeUp conventions,
/// allowing students to customize non-consecutive teaching weeks with one-click toggles and presets.
public struct WeekMatrixPickerView: View {
    @Binding public var selectedWeeks: Set<Int>
    public let maxWeeks: Int
    public let accentColor: Color

    @State private var internalTrigger: Int = 0

    public init(
        selectedWeeks: Binding<Set<Int>>,
        maxWeeks: Int = 20,
        accentColor: Color = .accentColor
    ) {
        self._selectedWeeks = selectedWeeks
        self.maxWeeks = max(1, maxWeeks)
        self.accentColor = accentColor
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)

    public var body: some View {
        let _ = internalTrigger
        VStack(alignment: .leading, spacing: 10) {
            // Quick preset action pills (direct HStack without nested ScrollView to ensure instant click responsiveness in macOS AppKit)
            HStack(spacing: 6) {
                presetButton("全选") {
                    selectedWeeks = Set(1...maxWeeks)
                }
                presetButton("单周") {
                    selectedWeeks = Set((1...maxWeeks).filter { $0 % 2 == 1 })
                }
                presetButton("双周") {
                    selectedWeeks = Set((1...maxWeeks).filter { $0 % 2 == 0 })
                }
                presetButton("前八周") {
                    selectedWeeks = Set(1...min(8, maxWeeks))
                }
                if maxWeeks >= 9 {
                    presetButton("后八周") {
                        let end = min(16, maxWeeks)
                        selectedWeeks = Set(9...end)
                    }
                }
                presetButton("清空") {
                    selectedWeeks = []
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // 1..maxWeeks 5-column grid (eager layout to guarantee instant AppKit hit-testing without virtualization drops)
            let totalRows = (maxWeeks + 4) / 5
            VStack(spacing: 6) {
                ForEach(0..<totalRows, id: \.self) { r in
                    HStack(spacing: 6) {
                        ForEach(1...5, id: \.self) { c in
                            let week = r * 5 + c
                            if week <= maxWeeks {
                                let isSelected = selectedWeeks.contains(week)
                                Button(action: {
                                    var next = selectedWeeks
                                    if next.contains(week) {
                                        next.remove(week)
                                    } else {
                                        next.insert(week)
                                    }
                                    selectedWeeks = next
                                    internalTrigger &+= 1
                                }) {
                                    Text("\(week)")
                                        .font(.system(size: 12, weight: isSelected ? .bold : .medium, design: .monospaced))
                                        .foregroundColor(isSelected ? (accentColor.isLight ? Color.black.opacity(0.88) : .white) : .primary)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 28)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(isSelected ? accentColor : Color(nsColor: .textBackgroundColor).opacity(0.6))
                                        )
                                }
                                .buttonStyle(.plain)
                                .contentShape(Rectangle())
                                .accessibilityLabel("第 \(week) 周")
                            } else {
                                Spacer()
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }

            // Selection Summary
            HStack {
                Text(summaryText)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Text("共 \(selectedWeeks.count) 周")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(selectedWeeks.isEmpty ? .secondary : accentColor)
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
        .cornerRadius(10)
    }

    private func presetButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: {
            action()
            internalTrigger &+= 1
        }) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
                .foregroundColor(.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    Capsule()
                        .fill(Color(nsColor: .controlColor))
                )
                .overlay(
                    Capsule()
                        .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.8)
                )
        }
        .buttonStyle(.plain)
        .contentShape(Capsule())
    }

    private var summaryText: String {
        let valid = selectedWeeks.filter { $0 >= 1 && $0 <= maxWeeks }.sorted()
        guard !valid.isEmpty else { return "未选择任何周次" }
        if valid.count == maxWeeks {
            return "全学期每周上课 (1-\(maxWeeks)周)"
        }
        return "已选: \(formatRanges(valid))"
    }

    private func formatRanges(_ sorted: [Int]) -> String {
        guard let first = sorted.first else { return "" }
        var ranges: [String] = []
        var start = first
        var prev = first

        for w in sorted.dropFirst() {
            if w == prev + 1 {
                prev = w
            } else {
                ranges.append(start == prev ? "\(start)周" : "\(start)-\(prev)周")
                start = w
                prev = w
            }
        }
        ranges.append(start == prev ? "\(start)周" : "\(start)-\(prev)周")
        return ranges.joined(separator: ", ")
    }
}
