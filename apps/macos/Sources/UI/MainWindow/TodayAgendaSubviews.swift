import SwiftUI
import ClassFlowCore

/// Equatable hero card for today's ongoing/upcoming class or event on the Agenda tab.
struct AgendaHeroCard: View, @preconcurrency Equatable {
    @Bindable var appState: AppState
    let item: TimelineItem
    let showsSections: Bool
    @Binding var popoverAnchorSource: String
    let isPopoverPresented: Bool
    var isTabActive: Bool = true

    static func == (lhs: AgendaHeroCard, rhs: AgendaHeroCard) -> Bool {
        lhs.item == rhs.item
            && lhs.showsSections == rhs.showsSections
            && lhs.isPopoverPresented == rhs.isPopoverPresented
            && lhs.isTabActive == rhs.isTabActive
    }

    var body: some View {
        let appearance = Color.resolvedAppearance(hex: item.color)
        let themeColor = appearance.color
        let heroFg: Color = appearance.foreground
        let heroSubFg: Color = heroFg.opacity(0.86)
        let sectionLabel = ScheduleDisplayFormatters.sectionRangeLabel(start: item.startSection, end: item.endSection)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(heroFg)
                        .frame(width: 8, height: 8)
                    Text("今日即将开始 / 正在进行")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(heroFg.opacity(0.92))
                }

                Spacer()

                if let time = item.startTime {
                    Text("\(item.sourceType == .calendarEvent ? "开始时间" : "开课时间"): \(time)")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(heroSubFg)
                }
            }

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(heroFg)

                    HStack(spacing: 12) {
                        if let room = item.location, !room.isEmpty {
                            Label(room, systemImage: "mappin.and.ellipse")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(heroFg.opacity(0.92))
                        }

                        if let teacher = item.teacher, !teacher.isEmpty {
                            Label(teacher, systemImage: "person")
                                .font(.system(size: 13))
                                .foregroundColor(heroSubFg)
                        }

                        if showsSections {
                            Text(sectionLabel)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundColor(heroSubFg)
                        }
                    }
                }

                Spacer()

                Button(action: {
                    popoverAnchorSource = "hero"
                    appState.selectedOccurrence = item
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 13))
                        Text("查看详情")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .foregroundColor(.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.94))
                            .overlay(
                                Capsule()
                                    .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                            )
                    )
                    .shadow(color: Color.black.opacity(0.12), radius: 6, y: 2)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .popover(
                    isPresented: Binding(
                        get: { appState.selectedOccurrence?.id == item.id && popoverAnchorSource == "hero" && isTabActive },
                        set: { if !$0 && appState.selectedOccurrence?.id == item.id { appState.selectedOccurrence = nil } }
                    ),
                    arrowEdge: .bottom
                ) {
                    CourseDetailPopoverContent(appState: appState, item: item)
                }
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [themeColor, themeColor.opacity(0.85)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: themeColor.opacity(0.35), radius: 10, y: 4)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            popoverAnchorSource = "hero"
            appState.selectedOccurrence = item
        }
    }
}

struct AgendaClassRowView: View {
    @Bindable var appState: AppState
    let item: TimelineItem
    let showsSections: Bool
    @Binding var popoverAnchorSource: String
    var isTabActive: Bool = true
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    private var adaptiveGreen: Color {
        colorScheme == .dark ? Color(hex: "#30D158") : Color(hex: "#1E8E3E")
    }

    var body: some View {
        let themeColor = Color(hex: item.color, defaultColor: Color(hex: "#5B7FB5"))

        HStack(spacing: 12) {
            VStack(alignment: .trailing, spacing: 2) {
                if item.isAllDay {
                    Text("全天")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.accentColor)
                } else {
                    Text(item.startTime ?? "--:--")
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.primary)

                    Text(item.endTime ?? "--:--")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 48)

            RoundedRectangle(cornerRadius: 2.5)
                .fill(item.status == .cancelled ? Color.secondary.opacity(0.35) : themeColor)
                .frame(width: 4, height: 42)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(item.status == .cancelled ? .secondary : .primary)
                        .strikethrough(item.status == .cancelled)

                    if item.status == .cancelled {
                        Text("已停课")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.red)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.red.opacity(0.12))
                            .clipShape(Capsule())
                    } else if item.status == .rescheduled {
                        Text("调课")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.orange.opacity(0.12))
                            .clipShape(Capsule())
                    } else if item.sourceType == .calendarEvent {
                        Text("日程")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(adaptiveGreen)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(adaptiveGreen.opacity(0.12))
                            .clipShape(Capsule())
                    } else if !item.isCurrentWeek {
                        Text("非本周")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.06))
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 8) {
                    if let room = item.location, !room.isEmpty {
                        Text("@\(room)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                    }

                    if let teacher = item.teacher, !teacher.isEmpty {
                        Text(teacher)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary.opacity(0.85))
                    }

                    if showsSections {
                        Text(ScheduleDisplayFormatters.sectionRangeLabel(start: item.startSection, end: item.endSection))
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(.secondary.opacity(0.7))
                    }
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary.opacity(0.45))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .classFlowInnerRow(
            cornerRadius: 12,
            isHovered: isHovered,
            isSelected: appState.selectedOccurrence?.id == item.id && popoverAnchorSource == "list"
        )
        .onHover { isHovered = $0 }
        .onTapGesture {
            popoverAnchorSource = "list"
            appState.selectedOccurrence = item
        }
        .popover(
            isPresented: Binding(
                get: { appState.selectedOccurrence?.id == item.id && popoverAnchorSource == "list" && isTabActive },
                set: { if !$0 && appState.selectedOccurrence?.id == item.id { appState.selectedOccurrence = nil } }
            ),
            arrowEdge: .trailing
        ) {
            CourseDetailPopoverContent(appState: appState, item: item)
        }
    }
}

struct AgendaTaskRowView: View {
    @Bindable var appState: AppState
    let task: PomodoroTask
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    private var adaptivePriorityColor: Color {
        if task.priority == .medium && colorScheme == .light {
            return Color(hex: "#C47A45")
        }
        return Color(hex: task.priority.colorHex)
    }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    appState.toggleTaskCompletion(id: task.id)
                }
            }) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundColor(task.isCompleted ? Color(hex: "#56A3A6") : .secondary.opacity(0.6))
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? "标记待办为未完成" : "标记待办为已完成")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(task.isCompleted ? .secondary : .primary)
                    .strikethrough(task.isCompleted, color: .secondary.opacity(0.6))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if let cName = task.courseName {
                        Text(cName)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.accentColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.12))
                            .clipShape(Capsule())
                            .lineLimit(1)
                    }

                    Text(task.priority.rawValue)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(adaptivePriorityColor)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(adaptivePriorityColor.opacity(0.12))
                        .clipShape(Capsule())

                    if let d = task.dueDate, !d.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "calendar.badge.clock")
                                .font(.system(size: 8.5))
                            Text(d)
                                .font(.system(size: 8.5, design: .monospaced))
                        }
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(Capsule())
                    }
                }

                if let n = task.notes, !n.isEmpty {
                    Text(n)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if appState.settings.enableStudyModule && task.totalFocusMinutes > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "clock")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                    Text("\(task.totalFocusMinutes)m")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.06))
                .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .classFlowInnerRow(cornerRadius: 10, isHovered: isHovered)
        .onHover { isHovered = $0 }
        .onTapGesture {
            appState.startEditingPomodoroTask(task)
        }
        .contextMenu {
            Button("编辑待办") {
                appState.startEditingPomodoroTask(task)
            }
            Button(task.isCompleted ? "标为待办" : "标为已完成") {
                appState.toggleTaskCompletion(id: task.id)
            }
            if appState.settings.enableStudyModule && !task.isCompleted {
                Button("开启专注") {
                    appState.startFocusForTask(task)
                }
            }
            Divider()
            Button(role: .destructive, action: {
                appState.deletePomodoroTask(id: task.id)
            }) {
                Text("删除待办")
            }
        }
    }
}
