import SwiftUI
import ClassFlowCore

/// Sheet replicating WakeUp's "设置时间表" screen with profile list, selection radio buttons, and creation entry.
public struct TimetableProfilesSheet: View {
    @Bindable public var appState: AppState
    @Binding public var isPresented: Bool

    @State private var profileToEdit: TimetableProfile? = nil
    @State private var profileToDelete: TimetableProfile? = nil

    public init(appState: AppState, isPresented: Binding<Bool>) {
        self.appState = appState
        self._isPresented = isPresented
    }

    public var body: some View {
        VStack(spacing: 0) {
            ClassFlowSheetHeader(
                title: "设置时间表",
                dismissTitle: "完成",
                onDismiss: { isPresented = false }
            ) {
                Button(action: createNewProfile) {
                    Text("新建")
                        .font(.system(size: 13, weight: .bold))
                        .classFlowPill(.tinted, horizontalPadding: 12, verticalPadding: 5)
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                VStack(spacing: 12) {
                    ForEach(appState.timetableProfiles) { profile in
                        let isSelected = (profile.id == appState.activeProfileId)

                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(profile.name)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(.primary)

                                    Button(action: {
                                        profileToEdit = profile
                                    }) {
                                        Image(systemName: "pencil")
                                            .font(.system(size: 12.5))
                                            .foregroundColor(.secondary)
                                            .frame(width: 24, height: 24)
                                            .background(Color.primary.opacity(0.05))
                                            .clipShape(Circle())
                                            .contentShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("编辑时间表")
                                    .accessibilityLabel("编辑时间表")

                                    if appState.timetableProfiles.count > 1 {
                                        Button(action: {
                                            profileToDelete = profile
                                        }) {
                                            Image(systemName: "trash")
                                                .font(.system(size: 12))
                                                .foregroundColor(.red.opacity(0.75))
                                                .frame(width: 24, height: 24)
                                                .background(Color.red.opacity(0.07))
                                                .clipShape(Circle())
                                                .contentShape(Circle())
                                        }
                                        .buttonStyle(.plain)
                                        .help("删除时间表")
                                        .accessibilityLabel("删除时间表")
                                    }
                                }

                                Text("\(profile.sections.count) 节课")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)

                                Text(isSelected ? "当前主课表在用" : "备用时间表")
                                    .font(.system(size: 11))
                                    .foregroundColor(isSelected ? .accentColor : .secondary.opacity(0.65))
                            }

                            Spacer()

                            // Radio Indicator
                            Button(action: {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                    appState.selectTimetableProfile(id: profile.id)
                                }
                            }) {
                                if isSelected {
                                    ZStack {
                                        Circle()
                                            .fill(Color.accentColor)
                                            .frame(width: 22, height: 22)
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                } else {
                                    Circle()
                                        .stroke(Color.secondary.opacity(0.35), lineWidth: 1.5)
                                        .frame(width: 22, height: 22)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        .classFlowCard(cornerRadius: 14, padding: 16)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                appState.selectTimetableProfile(id: profile.id)
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 480, height: 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(item: $profileToEdit) { profile in
            TimetableProfileEditSheet(
                profile: profile,
                onSave: { updated in
                    appState.saveTimetableProfile(updated)
                    profileToEdit = nil
                },
                onDismiss: {
                    profileToEdit = nil
                }
            )
        }
        .confirmationDialog(
            "删除时间表「\(profileToDelete?.name ?? "")」？",
            isPresented: Binding(
                get: { profileToDelete != nil },
                set: { if !$0 { profileToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) {
                if let target = profileToDelete {
                    appState.deleteTimetableProfile(id: target.id)
                }
                profileToDelete = nil
            }
            Button("取消", role: .cancel) { profileToDelete = nil }
        } message: {
            Text("删除后不可恢复，已使用该时间表的学期课表节次将保持现状。")
        }
    }

    private func createNewProfile() {
        let newProfile = TimetableProfile(
            name: "时间表 \(appState.timetableProfiles.count + 1)",
            sections: appState.currentSemester?.sections ?? TimetableProfile.standardDefault().sections,
            fixedDuration: true,
            sectionDurationMinutes: 45
        )
        profileToEdit = newProfile
    }
}
