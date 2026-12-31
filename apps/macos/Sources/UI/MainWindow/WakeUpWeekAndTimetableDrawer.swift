import SwiftUI
import ClassFlowCore

/// Shared week scrubber slider without `GeometryReader`, guarding against redundant state writes.
private struct WeekScrubberSlider: View {
    @Binding var selectedWeek: Int
    let totalWeeks: Int
    let controlWidth: CGFloat

    private let thumbWidth: CGFloat = 44

    var body: some View {
        let trackWidth = max(10, controlWidth - thumbWidth)
        let step = trackWidth / CGFloat(max(1, totalWeeks - 1))
        let clampedWeek = min(max(1, selectedWeek), max(1, totalWeeks))
        let currentOffset = CGFloat(clampedWeek - 1) * step

        VStack(spacing: 4) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.primary.opacity(0.04), Color.primary.opacity(0.08)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: controlWidth, height: 28)

                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(NSColor.controlBackgroundColor))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                        )
                        .frame(width: thumbWidth, height: 26)
                        .shadow(color: Color.black.opacity(0.16), radius: 3, x: 0, y: 1)

                    Text("\(clampedWeek)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.primary)
                }
                .offset(x: min(max(0, currentOffset), trackWidth))
            }
            .frame(width: controlWidth, height: 28, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let clampedX = max(0, min(trackWidth, value.location.x - thumbWidth / 2))
                        let progress = clampedX / max(1, trackWidth)
                        let targetWeek = max(1, min(totalWeeks, Int(round(progress * CGFloat(totalWeeks - 1))) + 1))
                        if targetWeek != selectedWeek {
                            selectedWeek = targetWeek
                        }
                    }
            )

            HStack {
                Text("第1周")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                Spacer()
                Text("第\(totalWeeks)周")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
            }
        }
    }
}

/// Shared horizontal semester card switcher strip with 78pt cards, 2-line titles, and adaptive selected border.
private struct SemesterCardStrip: View {
    @Bindable var appState: AppState
    @Binding var isPresented: Bool
    let showCreateCard: Bool
    let cardHeight: CGFloat
    let cornerRadius: CGFloat

    private let cardWidth: CGFloat = 78

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(appState.semesters) { sem in
                    let isSelected = (sem.id == appState.currentSemesterId)

                    Button(action: {
                        appState.selectSemester(id: sem.id)
                    }) {
                        VStack(spacing: 5) {
                            ZStack {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                        .fill(Color(hex: "#2C2C2E"))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                                .strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 1.5)
                                        )
                                        .frame(width: cardWidth, height: cardHeight)

                                    Image(systemName: "checkmark")
                                        .font(.system(size: cardHeight > 56 ? 20 : 18, weight: .bold))
                                        .foregroundColor(.white)
                                } else {
                                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: [Color(hex: "#5B7FB5"), Color(hex: "#7A68A5")],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                                .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                                        )
                                        .frame(width: cardWidth, height: cardHeight)

                                    Image(systemName: "calendar")
                                        .font(.system(size: cardHeight > 56 ? 18 : 16))
                                        .foregroundColor(.white.opacity(0.9))
                                }
                            }

                            Text(sem.name)
                                .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                                .foregroundColor(isSelected ? .primary : .secondary)
                                .multilineTextAlignment(.center)
                                .frame(width: cardWidth)
                                .lineLimit(2)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if !isSelected {
                            Button("设为主课表") {
                                appState.selectSemester(id: sem.id)
                            }
                        }
                        Button("课表管理...") {
                            isPresented = false
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(120))
                                appState.isShowingManageSemesters = true
                            }
                        }
                        if appState.semesters.count > 1 {
                            Button("删除此课表", role: .destructive) {
                                appState.deleteSemester(id: sem.id)
                            }
                        }
                    }
                }

                if showCreateCard {
                    Button(action: {
                        isPresented = false
                        appState.isShowingCreateSemester = true
                    }) {
                        VStack(spacing: 5) {
                            ZStack {
                                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                    .strokeBorder(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                                    .frame(width: cardWidth, height: cardHeight)

                                Image(systemName: "plus")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.secondary)
                            }

                            Text("新建")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }
}

/// Floating bottom-left drawer replicating WakeUp's Week Slider and Timetable Switcher card.
public struct WakeUpWeekAndTimetableDrawer: View {
    @Bindable public var appState: AppState
    @Binding public var isPresented: Bool

    public init(appState: AppState, isPresented: Binding<Bool>) {
        self.appState = appState
        self._isPresented = isPresented
    }

    private var totalWeeks: Int {
        max(1, appState.currentSemester?.totalWeeks ?? 20)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("周数")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                if !appState.isViewingCurrentWeek {
                    Button(action: {
                        appState.jumpToCurrentWeek()
                    }) {
                        Text("回到本周")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: {
                        exportICSDialog()
                    }) {
                        Text("分享当前课表")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }

            WeekScrubberSlider(
                selectedWeek: $appState.selectedWeek,
                totalWeeks: totalWeeks,
                controlWidth: 328
            )

            HStack {
                Text("切换课表")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                HStack(spacing: 10) {
                    Button(action: {
                        isPresented = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(120))
                            appState.isShowingCreateSemester = true
                        }
                    }) {
                        Text("新建课表")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        isPresented = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(120))
                            appState.isShowingManageSemesters = true
                        }
                    }) {
                        Text("管理")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            SemesterCardStrip(
                appState: appState,
                isPresented: $isPresented,
                showCreateCard: true,
                cardHeight: 58,
                cornerRadius: 12
            )
        }
        .padding(16)
        .frame(width: 360)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                )
                .shadow(color: Color.black.opacity(0.12), radius: 16, x: 0, y: 6)
        )
    }

    @MainActor
    private func exportICSDialog() {
        guard let icsText = appState.exportCurrentSemesterICS() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(appState.currentSemester?.name ?? "ClassFlow").ics"
        if panel.runModal() == .OK, let url = panel.url {
            try? icsText.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

/// In-place popover anchored to the top center week button, providing instant week slider,
/// quick week jump pills (1-20+), "回到本周", and semester timetable switching.
public struct WakeUpWeekPopoverView: View {
    @Bindable public var appState: AppState
    @Binding public var isPresented: Bool

    public init(appState: AppState, isPresented: Binding<Bool>) {
        self.appState = appState
        self._isPresented = isPresented
    }

    private var totalWeeks: Int {
        max(1, appState.currentSemester?.totalWeeks ?? 20)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("周次选择")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                if !appState.isViewingCurrentWeek {
                    Button(action: {
                        appState.jumpToCurrentWeek()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.uturn.backward")
                            Text("回到本周")
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("当前正是本周")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }

            WeekScrubberSlider(
                selectedWeek: $appState.selectedWeek,
                totalWeeks: totalWeeks,
                controlWidth: 328
            )

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                    ForEach(1...max(1, totalWeeks), id: \.self) { w in
                        let isSel = (w == appState.selectedWeek)
                        let isCur = (w == appState.calculatedCurrentWeek)

                        Button(action: {
                            appState.selectedWeek = w
                        }) {
                            ZStack(alignment: .topTrailing) {
                                Text("\(w)")
                                    .font(.system(size: 12, weight: isSel ? .bold : .medium))
                                    .foregroundColor(isSel ? .white : .primary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 28)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isSel ? Color.accentColor : Color.primary.opacity(0.05))
                                    )

                                if isCur && !isSel {
                                    Circle()
                                        .fill(Color.accentColor)
                                        .frame(width: 5, height: 5)
                                        .padding(4)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: totalWeeks > 20 ? 220 : nil)
            .fixedSize(horizontal: false, vertical: totalWeeks <= 20)

            Divider()

            HStack {
                Text("切换课表")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                HStack(spacing: 8) {
                    Button(action: {
                        isPresented = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(120))
                            appState.isShowingCreateSemester = true
                        }
                    }) {
                        Text("新建课表")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        isPresented = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(120))
                            appState.isShowingManageSemesters = true
                        }
                    }) {
                        Text("管理")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            SemesterCardStrip(
                appState: appState,
                isPresented: $isPresented,
                showCreateCard: false,
                cardHeight: 52,
                cornerRadius: 10
            )
        }
        .padding(16)
        .frame(width: 360)
    }
}
