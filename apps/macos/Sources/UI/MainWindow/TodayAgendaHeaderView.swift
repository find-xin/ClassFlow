import SwiftUI
import ClassFlowCore

/// Top header bar for TodayAgendaTimelineView matching the minimalist macOS Calendar toolbar style.
struct TodayAgendaHeaderView: View {
    @Bindable var appState: AppState
    @Binding var selectedDayOfWeek: Int
    @Binding var isShowingWeekPicker: Bool
    let formattedDateTitle: String
    let todayWeekday: Int
    let dayNames: [String]
    let dayDateLabel: (Int) -> String
    let onCreateTapped: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 5) {
            Text(formattedDateTitle)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.primary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            HStack(spacing: 1) {
                Button(action: { appState.previousWeek() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(appState.selectedWeek > 1 ? .primary : .secondary.opacity(0.4))
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(appState.selectedWeek <= 1)
                .help("上一周")
                .accessibilityLabel("上一周")

                Button(action: { isShowingWeekPicker.toggle() }) {
                    HStack(spacing: 3) {
                        Text("第 \(appState.selectedWeek) 周")
                            .font(.system(size: 11.5, weight: .bold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                    }
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .classFlowPill(.material, horizontalPadding: 7, verticalPadding: 4.5)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $isShowingWeekPicker) {
                    weekPickerPopover
                }

                Button(action: { appState.nextWeek() }) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(appState.selectedWeek < (appState.currentSemester?.totalWeeks ?? 20) ? .primary : .secondary.opacity(0.4))
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(appState.selectedWeek >= (appState.currentSemester?.totalWeeks ?? 20))
                .help("下一周")
                .accessibilityLabel("下一周")
            }

            Spacer(minLength: 4)

            if selectedDayOfWeek != todayWeekday || !appState.isViewingCurrentWeek {
                Button(action: {
                    appState.jumpToCurrentWeek()
                    selectedDayOfWeek = todayWeekday
                }) {
                    Text("回到今日")
                        .font(.system(size: 11, weight: .bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .classFlowPill(.tinted, horizontalPadding: 7, verticalPadding: 4.5)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 2) {
                ForEach(1...7, id: \.self) { day in
                    let isSelected = (day == selectedDayOfWeek)
                    let isToday = (day == todayWeekday && appState.isViewingCurrentWeek)
                    let dateLabel = dayDateLabel(day)

                    Button(action: {
                        selectedDayOfWeek = day
                        appState.selectedDayOfWeek = day
                    }) {
                        VStack(spacing: 1) {
                            Text(dayNames[day - 1])
                                .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                                .lineLimit(1)

                            if !dateLabel.isEmpty {
                                Text(dateLabel)
                                    .font(.system(size: 8.5, weight: isSelected ? .semibold : .regular, design: .monospaced))
                                    .lineLimit(1)
                                    .opacity(isSelected ? 0.92 : 0.65)
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundColor(isSelected ? .white : (isToday ? .accentColor : .secondary))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? Color.accentColor : (isToday ? Color.accentColor.opacity(0.12) : Color.clear))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2.5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                    )
            )
            .fixedSize(horizontal: true, vertical: false)

            Button(action: onCreateTapped) {
                HStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 10.5, weight: .bold))
                    Text("新建")
                        .font(.system(size: 11.5, weight: .bold))
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .classFlowPill(.material, horizontalPadding: 9, verticalPadding: 5.5)
            }
            .buttonStyle(.plain)
            .help("新建日程或待办")
            .accessibilityLabel("新建日程或待办")
        }
        .padding(.leading, ClassFlowDesign.topBarLeading)
        .padding(.trailing, ClassFlowDesign.topBarTrailing)
        .padding(.top, ClassFlowDesign.topBarTop)
        .padding(.bottom, ClassFlowDesign.topBarBottom)
    }

    private var weekPickerPopover: some View {
        let total = max(1, appState.currentSemester?.totalWeeks ?? 20)
        return VStack(alignment: .leading, spacing: 10) {
            Text("跳转至周次")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.secondary)

            ScrollView(showsIndicators: total > 25) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                    ForEach(1...total, id: \.self) { w in
                        let isSelected = (w == appState.selectedWeek)
                        let isCurrent = (w == appState.calculatedCurrentWeek)

                        Button(action: {
                            appState.selectedWeek = w
                            isShowingWeekPicker = false
                        }) {
                            VStack(spacing: 1) {
                                Text("\(w)")
                                    .font(.system(size: 12, weight: isSelected ? .bold : .medium, design: .monospaced))
                                if isCurrent {
                                    Circle()
                                        .fill(isSelected ? Color.white : Color.accentColor)
                                        .frame(width: 3.5, height: 3.5)
                                }
                            }
                            .foregroundColor(isSelected ? .white : .primary)
                            .frame(width: 36, height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 220)
        }
        .padding(14)
        .frame(width: 230)
    }
}
