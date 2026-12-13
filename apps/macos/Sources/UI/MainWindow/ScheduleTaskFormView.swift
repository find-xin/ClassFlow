import SwiftUI
import ClassFlowCore

/// Task / ToDo form body extracted from `ScheduleItemCreateSheet`.
struct ScheduleTaskFormView: View {
    @Binding var taskTitle: String
    @Binding var selectedCourseId: UUID?
    @Binding var hasStartDate: Bool
    @Binding var taskStartDate: Date
    @Binding var hasDueDate: Bool
    @Binding var taskDueDate: Date
    @Binding var taskFrequency: ScheduleItemCreateSheet.EventFrequency
    @Binding var customDaysOfWeek: Set<Int>
    @Binding var customWeeks: Set<Int>
    @Binding var endRepeatType: String
    @Binding var endRepeatUntil: Date
    @Binding var endRepeatCount: Int
    @Binding var taskPriority: TaskPriority
    @Binding var targetMinutes: Int
    @Binding var taskNotes: String

    let courses: [Course]
    let maxSemesterWeeks: Int
    let showFocusEstimation: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Task Title
            VStack(spacing: 0) {
                TextField("待办事项名称 (如：完成编译原理大作业)", text: $taskTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .padding(14)
            }
            .classFlowFormCard(cornerRadius: 12)

            // Course Linkage & Recurrence
            VStack(spacing: 0) {
                HStack {
                    Text("关联课程")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("", selection: $selectedCourseId) {
                        Text("无关联课程").tag(UUID?.none)
                        ForEach(courses) { c in
                            Text(c.name).tag(UUID?.some(c.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack {
                    Text("优先级")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Picker("", selection: $taskPriority) {
                        Text("普通").tag(TaskPriority.low)
                        Text("重要").tag(TaskPriority.medium)
                        Text("紧急").tag(TaskPriority.high)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack {
                    Toggle("设置开始日期", isOn: $hasStartDate)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    if hasStartDate {
                        DatePicker("", selection: $taskStartDate, displayedComponents: .date)
                            .labelsHidden()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                HStack {
                    Toggle("设置截止时间", isOn: $hasDueDate)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    if hasDueDate {
                        DatePicker("", selection: $taskDueDate, displayedComponents: [.date, .hourAndMinute])
                            .labelsHidden()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Divider()

                ScheduleRecurrenceSection(
                    frequency: $taskFrequency,
                    customDaysOfWeek: $customDaysOfWeek,
                    customWeeks: $customWeeks,
                    endRepeatType: $endRepeatType,
                    endRepeatUntil: $endRepeatUntil,
                    endRepeatCount: $endRepeatCount,
                    maxSemesterWeeks: maxSemesterWeeks,
                    accentColor: .accentColor
                )
            }
            .classFlowFormCard(cornerRadius: 12)

            // Focus Estimation (Only shown if study module is enabled)
            if showFocusEstimation {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Text("预计专注时长")
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        TextField("45", value: $targetMinutes, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 52)
                            .multilineTextAlignment(.center)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        Text("分钟")
                            .font(.system(size: 12.5))
                            .foregroundColor(.secondary)
                        Stepper("", value: $targetMinutes, in: 5...480, step: 15)
                            .labelsHidden()
                    }

                    HStack(spacing: 8) {
                        ForEach([15, 30, 45, 60, 90, 120], id: \.self) { mins in
                            Button(action: { targetMinutes = mins }) {
                                Text("\(mins)m")
                                    .font(.system(size: 11.5, weight: targetMinutes == mins ? .bold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule()
                                            .fill(targetMinutes == mins ? Color.accentColor : Color.primary.opacity(0.06))
                                    )
                                    .foregroundColor(targetMinutes == mins ? .white : .primary)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .classFlowFormCard(cornerRadius: 12)
            }

            // Task Notes
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "note.text")
                        .foregroundColor(.secondary)
                        .font(.system(size: 12))
                        .padding(.top, 2)
                    TextField("待办详情与备忘说明 (选填)", text: $taskNotes, axis: .vertical)
                        .lineLimit(3...8)
                        .textFieldStyle(.plain)
                }
                .padding(14)
            }
            .classFlowFormCard(cornerRadius: 12)
        }
    }
}
