import SwiftUI
import ClassFlowCore

/// Sheet replicating WakeUp's "编辑时间表" screen with fixed duration auto-linkage and per-section time editing.
public struct TimetableProfileEditSheet: View {
    public let profile: TimetableProfile
    public let onSave: (TimetableProfile) -> Void
    public let onDismiss: () -> Void

    @State private var name: String
    @State private var fixedDuration: Bool
    @State private var sectionDurationMinutes: Int

    public struct SectionDraft: Identifiable {
        public let id: UUID = UUID()
        public var section: Int
        public var startTime: String
        public var endTime: String
    }

    @State private var sections: [SectionDraft]

    private let availableDurations = [30, 35, 40, 45, 50, 55, 60]

    public init(
        profile: TimetableProfile,
        onSave: @escaping (TimetableProfile) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.profile = profile
        self.onSave = onSave
        self.onDismiss = onDismiss

        _name = State(initialValue: profile.name)
        _fixedDuration = State(initialValue: profile.fixedDuration)
        _sectionDurationMinutes = State(initialValue: profile.sectionDurationMinutes)
        _sections = State(initialValue: profile.sections.map {
            SectionDraft(section: $0.section, startTime: $0.startTime, endTime: $0.endTime)
        })
    }

    public var body: some View {
        let isNameValid = !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let validationMessage = SectionTimeValidator.errorMessage(
            sections: sections.map { (start: $0.startTime, end: $0.endTime) }
        )
        return VStack(spacing: 0) {
            ClassFlowFormHeader(
                title: "编辑时间表",
                confirmEnabled: isNameValid && validationMessage == nil,
                onCancel: onDismiss,
                onConfirm: saveProfile
            )

            ScrollView {
                VStack(spacing: 16) {
                    // 1. Top Card: Name
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("时间表名称")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.primary)

                            Spacer()

                            TextField("例如：默认", text: $name)
                                .textFieldStyle(.plain)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 220)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    }
                    .classFlowFormCard(cornerRadius: 12)

                    // 2. Middle Card: Fixed duration & per-section duration
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("固定上课时长")
                                    .font(.system(size: 14, weight: .medium))
                                Text("修改上课时间会跟随联动")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            Toggle("", isOn: $fixedDuration)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)

                        Divider()
                            .padding(.leading, 16)

                        HStack {
                            Text("每节课上课时长")
                                .font(.system(size: 14, weight: .medium))

                            Spacer()

                            Picker("", selection: $sectionDurationMinutes) {
                                ForEach(availableDurations, id: \.self) { duration in
                                    Text("\(duration)分钟").tag(duration)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .onChange(of: sectionDurationMinutes) { _, newDuration in
                                if fixedDuration {
                                    recalculateAllEndTimes(duration: newDuration)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                    .classFlowFormCard(cornerRadius: 12)

                    // 3. Sections Header
                    HStack {
                        Text(validationMessage ?? "请注意是 24 小时制（HH:mm）！")
                            .font(.system(size: 12))
                            .foregroundColor(validationMessage == nil ? .secondary : .red)

                        Spacer()

                        Button(action: addSection) {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                Text("添加节次")
                            }
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(.accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)

                    // 4. Sections List
                    VStack(spacing: 0) {
                        ForEach($sections) { $draft in
                            HStack {
                                Text("第 \(draft.section) 节课")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.primary)

                                Spacer()

                                HStack(spacing: 6) {
                                    TextField("08:30", text: $draft.startTime)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                                        .frame(width: 50)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 4)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(ClassFlowDesign.innerRowFill)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                                                )
                                        )
                                        .onChange(of: draft.startTime) { _, newStart in
                                            if fixedDuration {
                                                draft.endTime = computeEndTime(start: newStart, minutes: sectionDurationMinutes)
                                            }
                                        }

                                    Text("-")
                                        .foregroundColor(.secondary)

                                    TextField("09:15", text: $draft.endTime)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                                        .frame(width: 50)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 4)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(ClassFlowDesign.innerRowFill)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .strokeBorder(ClassFlowDesign.hairlineBorder, lineWidth: 0.6)
                                                )
                                        )
                                }

                                if sections.count > 1 {
                                    Button(role: .destructive, action: {
                                        removeSection(id: draft.id)
                                    }) {
                                        Image(systemName: "minus.circle.fill")
                                            .font(.system(size: 15))
                                            .foregroundColor(.red.opacity(0.8))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("删除节次")
                                    .padding(.leading, 6)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)

                            if draft.section < sections.count {
                                Divider()
                                    .padding(.leading, 16)
                            }
                        }
                    }
                    .classFlowFormCard(cornerRadius: 12)
                }
                .padding(20)
            }
        }
        .frame(width: 480, height: 600)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func addSection() {
        let nextSecNum = sections.count + 1
        var newStart = "08:00"
        if let last = sections.last {
            newStart = computeEndTime(start: last.endTime, minutes: 10) // 10 min break
        }
        let newEnd = computeEndTime(start: newStart, minutes: sectionDurationMinutes)
        sections.append(SectionDraft(section: nextSecNum, startTime: newStart, endTime: newEnd))
    }

    private func removeSection(id: UUID) {
        sections.removeAll(where: { $0.id == id })
        for i in 0..<sections.count {
            sections[i].section = i + 1
        }
    }

    private func recalculateAllEndTimes(duration: Int) {
        for i in 0..<sections.count {
            sections[i].endTime = computeEndTime(start: sections[i].startTime, minutes: duration)
        }
    }

    private func computeEndTime(start: String, minutes: Int) -> String {
        let parts = start.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]), let m = Int(parts[1]),
              (0...23).contains(h), (0...59).contains(m) else { return start }
        // Clamp at 23:59 instead of wrapping past midnight into an inverted end < start time.
        let totalMinutes = min(23 * 60 + 59, h * 60 + m + max(1, minutes))
        let newH = totalMinutes / 60
        let newM = totalMinutes % 60
        return String(format: "%02d:%02d", newH, newM)
    }

    private func saveProfile() {
        let cleanSections = sections.map {
            SectionTime(section: $0.section, startTime: $0.startTime.trimmingCharacters(in: .whitespaces), endTime: $0.endTime.trimmingCharacters(in: .whitespaces))
        }
        guard SectionTimeValidator.errorMessage(sections: cleanSections) == nil else { return }
        let updated = TimetableProfile(
            id: profile.id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            sections: cleanSections,
            fixedDuration: fixedDuration,
            sectionDurationMinutes: sectionDurationMinutes
        )
        onSave(updated)
    }
}
