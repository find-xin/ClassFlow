import SwiftUI

/// Shared recurrence configuration UI used across Calendar Events, Schedule Tasks, and Pomodoro ToDo sheets.
public struct ScheduleRecurrenceSection: View {
    @Binding public var frequency: ScheduleItemCreateSheet.EventFrequency
    @Binding public var customDaysOfWeek: Set<Int>
    @Binding public var customWeeks: Set<Int>
    @Binding public var endRepeatType: String
    @Binding public var endRepeatUntil: Date
    @Binding public var endRepeatCount: Int

    public let maxSemesterWeeks: Int
    public let accentColor: Color
    public let horizontalPadding: CGFloat

    private static let weekdayLabels: [(Int, String)] = [
        (7, "日"), (1, "一"), (2, "二"), (3, "三"),
        (4, "四"), (5, "五"), (6, "六")
    ]

    public init(
        frequency: Binding<ScheduleItemCreateSheet.EventFrequency>,
        customDaysOfWeek: Binding<Set<Int>>,
        customWeeks: Binding<Set<Int>>,
        endRepeatType: Binding<String>,
        endRepeatUntil: Binding<Date>,
        endRepeatCount: Binding<Int>,
        maxSemesterWeeks: Int,
        accentColor: Color = .accentColor,
        horizontalPadding: CGFloat = 14
    ) {
        self._frequency = frequency
        self._customDaysOfWeek = customDaysOfWeek
        self._customWeeks = customWeeks
        self._endRepeatType = endRepeatType
        self._endRepeatUntil = endRepeatUntil
        self._endRepeatCount = endRepeatCount
        self.maxSemesterWeeks = maxSemesterWeeks
        self.accentColor = accentColor
        self.horizontalPadding = horizontalPadding
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("重复频次")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Picker("", selection: $frequency) {
                    ForEach(ScheduleItemCreateSheet.EventFrequency.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 10)

            if frequency == .customDays || frequency == .customWeeks {
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    if frequency == .customDays {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("生效星期")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            HStack(spacing: 4) {
                                ForEach(Self.weekdayLabels, id: \.0) { day, name in
                                    let isSelected = customDaysOfWeek.contains(day)
                                    Button(action: {
                                        if isSelected {
                                            if customDaysOfWeek.count > 1 {
                                                customDaysOfWeek.remove(day)
                                            }
                                        } else {
                                            customDaysOfWeek.insert(day)
                                        }
                                    }) {
                                        Text(name)
                                            .font(.system(size: 12, weight: isSelected ? .bold : .regular))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 6)
                                            .background(
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                                            )
                                            .foregroundColor(isSelected ? .white : .primary)
                                    }
                                    .buttonStyle(.plain)
                                    .contentShape(Rectangle())
                                }
                            }
                        }
                    } else if frequency == .customWeeks {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("学期生效周次 (共 \(maxSemesterWeeks) 周)")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("已选 \(customWeeks.count) 周")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            WeekMatrixPickerView(
                                selectedWeeks: $customWeeks,
                                maxWeeks: maxSemesterWeeks,
                                accentColor: accentColor
                            )
                        }
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, 12)
            }

            if frequency != .none {
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("重复终止条件")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Spacer()
                        Picker("", selection: $endRepeatType) {
                            Text("从不终止 (一直重复)").tag("never")
                            Text("按日期终止 (指定最后一天)").tag("untilDate")
                            Text("按次数终止 (达到次数后)").tag("count")
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }

                    if endRepeatType == "untilDate" {
                        HStack {
                            Text("最后重复日期:")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            Spacer()
                            DatePicker("", selection: $endRepeatUntil, displayedComponents: .date)
                                .labelsHidden()
                        }
                    } else if endRepeatType == "count" {
                        HStack {
                            Text("发生次数:")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            Spacer()
                            Stepper("共重复 \(endRepeatCount) 次后停止", value: $endRepeatCount, in: 1...100)
                                .font(.system(size: 12))
                        }
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, 12)
            }
        }
    }
}
