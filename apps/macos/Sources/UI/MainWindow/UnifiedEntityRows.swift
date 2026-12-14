import SwiftUI
import ClassFlowCore

/// Shared circular Edit / Delete icon action pair used across all UnifiedEntityManager tabs.
struct EntityRowActionButtons: View {
    let editHelp: String
    let deleteHelp: String
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Color.primary.opacity(0.05))
                    .clipShape(Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(editHelp)
            .accessibilityLabel(editHelp)

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.red.opacity(0.85))
                    .frame(width: 28, height: 28)
                    .background(Color.red.opacity(0.08))
                    .clipShape(Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(deleteHelp)
            .accessibilityLabel(deleteHelp)
        }
    }
}

private extension View {
    func entityRowSurface() -> some View {
        self
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                    )
            )
    }
}

struct CourseEntityCardRow: View {
    let course: Course
    let dayNames: [String]
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: course.color, defaultColor: Color(hex: "#5B7FB5")))
                .frame(width: 5, height: 50)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(course.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.primary)

                    if let credit = course.credit, credit > 0 {
                        let creditText = credit.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(credit)) 学分" : "\(credit) 学分"
                        Text(creditText)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.12))
                            .clipShape(Capsule())
                    }

                    if let notes = course.notes, !notes.isEmpty {
                        Text(notes)
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06))
                            .clipShape(Capsule())
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 10) {
                    if let teacher = course.teacher, !teacher.isEmpty {
                        Label(teacher, systemImage: "person")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }

                    Text("\(course.schedules.count) 个上课时段")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary.opacity(0.85))
                }

                VStack(alignment: .leading, spacing: 3) {
                    ForEach(course.schedules) { s in
                        let dayName = (s.dayOfWeek >= 1 && s.dayOfWeek <= 7) ? dayNames[s.dayOfWeek - 1] : "周\(s.dayOfWeek)"
                        let room = (s.classroom?.isEmpty ?? true) ? "未指定教室" : "@\(s.classroom ?? "")"
                        let slotLabel: String = {
                            if let cs = s.customStartTime, let ce = s.customEndTime, !cs.isEmpty, !ce.isEmpty {
                                return "\(cs)-\(ce)"
                            }
                            return ScheduleDisplayFormatters.sectionRangeLabel(start: s.startSection, end: s.endSection)
                        }()
                        HStack(spacing: 6) {
                            Text("\(dayName) \(slotLabel) (\(s.weekPattern.summary))")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundColor(.primary.opacity(0.8))
                            Text("•").font(.system(size: 10)).foregroundColor(.secondary)
                            Text(room).font(.system(size: 11)).foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.top, 2)
            }

            Spacer()

            EntityRowActionButtons(
                editHelp: "编辑课程",
                deleteHelp: "删除课程",
                onEdit: onEdit,
                onDelete: onDelete
            )
        }
        .entityRowSurface()
    }
}

struct ScheduleEntityCardRow: View {
    let event: CalendarEvent
    let frequencyLabel: String
    let timePart: (String) -> String
    let onEdit: () -> Void
    let onDelete: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var adaptiveGreen: Color {
        colorScheme == .dark ? Color(hex: "#30D158") : Color(hex: "#1E8E3E")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: event.color, defaultColor: Color(hex: "#FF5A5F")))
                .frame(width: 5, height: 50)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(event.title)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.primary)

                    Text(frequencyLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(adaptiveGreen)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(adaptiveGreen.opacity(0.12))
                        .clipShape(Capsule())
                }

                if let notes = event.description, !notes.isEmpty {
                    Text(notes)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }

                HStack(spacing: 10) {
                    let timeInfo: String = {
                        if event.isAllDay { return "全天日程" }
                        if let s = event.startSection, let e = event.endSection {
                            return "\(ScheduleDisplayFormatters.sectionRangeLabel(start: s, end: e)) (\(timePart(event.startTime)) ~ \(timePart(event.endTime)))"
                        }
                        return "\(timePart(event.startTime)) ~ \(timePart(event.endTime))"
                    }()

                    Label(timeInfo, systemImage: "clock")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(.secondary)

                    if let loc = event.location, !loc.isEmpty {
                        Label(loc, systemImage: "mappin.and.ellipse")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    let isRecurring = CalendarEventProjector.normalizedFrequency(event.frequency) != "none"
                    let effectiveEndDate: String? = (isRecurring && event.endRepeatType == "untilDate") ? event.endRepeatUntil : event.endDate
                    if let sDate = event.startDate {
                        if let uDate = effectiveEndDate, !uDate.isEmpty, uDate != sDate {
                            Text("日期范围：\(sDate) ~ \(uDate)")
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary.opacity(0.85))
                        } else {
                            Text("起始日期：\(sDate)")
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary.opacity(0.75))
                        }
                    } else if let uDate = effectiveEndDate, !uDate.isEmpty {
                        Text("截止日期：\(uDate)")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary.opacity(0.85))
                    }

                    if let weeks = event.customWeeks, !weeks.isEmpty {
                        Text("•").font(.system(size: 10)).foregroundColor(.secondary)
                        Text("指定周次：\(WeekPattern.custom(Array(weeks)).summary)")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary.opacity(0.85))
                    }
                }
            }

            Spacer()

            EntityRowActionButtons(
                editHelp: "编辑日程",
                deleteHelp: "删除日程",
                onEdit: onEdit,
                onDelete: onDelete
            )
        }
        .entityRowSurface()
    }
}

struct TaskEntityCardRow: View {
    let task: PomodoroTask
    let onToggleComplete: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var adaptiveGreen: Color {
        colorScheme == .dark ? Color(hex: "#30D158") : Color(hex: "#1E8E3E")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onToggleComplete) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundColor(task.isCompleted ? adaptiveGreen : .secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? "标记待办为未完成" : "标记待办为已完成")

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(task.title)
                        .font(.system(size: 14.5, weight: .bold))
                        .strikethrough(task.isCompleted)
                        .foregroundColor(task.isCompleted ? .secondary : .primary)

                    if let course = task.courseName, !course.isEmpty {
                        Text(course)
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06))
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 10) {
                    if let due = task.dueDate, !due.isEmpty {
                        Label("截止: \(due)", systemImage: "clock")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }

                    Label("\(task.effectiveTargetMinutes) 分钟 (\(task.estimatedPomodoros) 番茄)", systemImage: "timer")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            EntityRowActionButtons(
                editHelp: "编辑待办",
                deleteHelp: "删除待办",
                onEdit: onEdit,
                onDelete: onDelete
            )
        }
        .entityRowSurface()
    }
}
