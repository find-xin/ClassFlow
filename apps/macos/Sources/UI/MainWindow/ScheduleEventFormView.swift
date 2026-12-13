import SwiftUI
import ClassFlowCore

/// Calendar Event form body extracted from `ScheduleItemCreateSheet`.
struct ScheduleEventFormView: View {
    @Binding var eventTitle: String
    @Binding var eventDate: Date
    @Binding var eventEndDate: Date
    @Binding var isAllDay: Bool
    @Binding var timeMode: ScheduleItemCreateSheet.EventTimeMode
    @Binding var startSection: Int
    @Binding var endSection: Int
    @Binding var startTimeStr: String
    @Binding var endTimeStr: String
    @Binding var frequency: ScheduleItemCreateSheet.EventFrequency
    @Binding var customDaysOfWeek: Set<Int>
    @Binding var customWeeks: Set<Int>
    @Binding var endRepeatType: String
    @Binding var endRepeatUntil: Date
    @Binding var endRepeatCount: Int
    @Binding var excludedDates: [String]
    @Binding var location: String
    @Binding var alertOption: ScheduleItemCreateSheet.AlertOption
    @Binding var eventColor: String
    @Binding var eventNotes: String

    let availableSections: [SectionTime]
    let maxSemesterWeeks: Int
    let colors: [String]
    let editingEvent: CalendarEvent?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Title & Color
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    TextField("日程标题 (如：学院例会 / 期中考试)", text: $eventTitle)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15, weight: .medium))

                    Circle()
                        .fill(Color(hex: eventColor))
                        .frame(width: 18, height: 18)
                }
                .padding(14)

                Divider()

                HStack(spacing: 8) {
                    Text("标记颜色")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Spacer()
                    CompactColorPickerRow(selectedHex: $eventColor, presets: colors)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .classFlowFormCard(cornerRadius: 12)

            // Date & Time Configuration
            VStack(spacing: 0) {
                HStack {
                    Text(frequency == .none ? "日期" : "起始日期")
                        .font(.system(size: 13, weight: .medium))
                    DatePicker("", selection: $eventDate, displayedComponents: .date)
                        .labelsHidden()
                    Spacer()
                    Toggle("全天日程", isOn: $isAllDay)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

                if frequency == .none && isAllDay {
                    Divider()
                    HStack {
                        Text("结束日期")
                            .font(.system(size: 13, weight: .medium))
                        DatePicker("", selection: $eventEndDate, displayedComponents: .date)
                            .labelsHidden()
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }

                if !isAllDay {
                    Divider()

                    HStack {
                        Text("时间模式")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                        Spacer()
                        Picker("", selection: $timeMode) {
                            ForEach(ScheduleItemCreateSheet.EventTimeMode.allCases) { tm in
                                Text(tm.rawValue).tag(tm)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 170)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    Divider()

                    if timeMode == .bySection {
                        HStack(spacing: 8) {
                            Text("节次范围")
                                .font(.system(size: 13))
                            Spacer()
                            Picker("", selection: $startSection) {
                                ForEach(availableSections) { s in
                                    Text("第 \(s.section) 节 (\(s.startTime))").tag(s.section)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .onChange(of: startSection) { _, newStart in
                                if endSection < newStart {
                                    endSection = newStart
                                }
                            }

                            Text("至")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Picker("", selection: $endSection) {
                                ForEach(availableSections.filter { $0.section >= startSection }) { s in
                                    Text("第 \(s.section) 节 (\(s.endTime))").tag(s.section)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    } else {
                        HStack(spacing: 8) {
                            Text("单次起止时间")
                                .font(.system(size: 13))
                            Spacer()
                            TextField("09:00", text: $startTimeStr)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                            Text("至")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("10:30", text: $endTimeStr)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }
            }
            .classFlowFormCard(cornerRadius: 12)

            // Recurrence & Reminder Card
            VStack(spacing: 0) {
                ScheduleRecurrenceSection(
                    frequency: $frequency,
                    customDaysOfWeek: $customDaysOfWeek,
                    customWeeks: $customWeeks,
                    endRepeatType: $endRepeatType,
                    endRepeatUntil: $endRepeatUntil,
                    endRepeatCount: $endRepeatCount,
                    maxSemesterWeeks: maxSemesterWeeks,
                    accentColor: Color(hex: eventColor)
                )

                if editingEvent != nil && !excludedDates.isEmpty {
                    Divider()
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("已单独跳过 \(excludedDates.count) 个日期")
                                .font(.system(size: 12, weight: .medium))
                            let preview = excludedDates.prefix(3).joined(separator: "、")
                            let suffix = excludedDates.count > 3 ? " 等" : ""
                            Text(preview + suffix)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("恢复全部") {
                            withAnimation {
                                excludedDates = []
                            }
                        }
                        .font(.system(size: 12))
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }

                Divider()

                HStack {
                    Text("提醒通知")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("", selection: $alertOption) {
                        ForEach(ScheduleItemCreateSheet.AlertOption.allCases.filter { $0 != .custom || editingEvent?.alertMinutesBefore != nil }) { opt in
                            Text(opt == .custom ? "提前 \(editingEvent?.alertMinutesBefore ?? 0) 分钟" : opt.rawValue).tag(opt)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .classFlowFormCard(cornerRadius: 12)

            // Location & Notes
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                    TextField("地点 / 线上会议房间号 (选填)", text: $location)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "note.text")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                        .padding(.top, 2)
                    TextField("备注说明 (选填)", text: $eventNotes, axis: .vertical)
                        .lineLimit(3...8)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .classFlowFormCard(cornerRadius: 12)
        }
    }
}
