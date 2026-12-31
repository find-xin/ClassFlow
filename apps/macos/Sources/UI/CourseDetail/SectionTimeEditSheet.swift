import SwiftUI
import ClassFlowCore

/// Sheet enabling users to customize the start and end times for each section/period of a semester.
public struct SectionTimeEditSheet: View {
    @Bindable public var appState: AppState
    public let targetSemester: Semester
    @Environment(\.dismiss) private var dismiss

    @State private var sections: [EditableSection] = []

    public struct EditableSection: Identifiable {
        public let id: UUID = UUID()
        public var sectionNumber: Int
        public var startTime: String
        public var endTime: String
    }

    public init(appState: AppState, targetSemester: Semester? = nil) {
        self.appState = appState
        self.targetSemester = targetSemester ?? appState.currentSemester ?? Semester(name: "默认学期", startDate: "2026-09-01", endDate: "2027-01-31")
    }

    public var body: some View {
        let validationMessage = SectionTimeValidator.errorMessage(
            sections: sections.map { (start: $0.startTime, end: $0.endTime) }
        )
        return VStack(spacing: 0) {
            ClassFlowFormHeader(
                title: "上课时间设置",
                confirmTitle: "保存并应用",
                confirmEnabled: !sections.isEmpty && validationMessage == nil,
                onCancel: { dismiss() },
                onConfirm: saveSections
            )

            // 2. Preset & Quick Auto-Generator Toolbar
            HStack(spacing: 10) {
                Text("快捷模板:")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)

                Button {
                    applyPreset(AppState.standardSectionTimes())
                } label: {
                    Text("标准作息 (08:30起)")
                        .font(.system(size: 11.5, weight: .medium))
                        .classFlowPill(.material, horizontalPadding: 10, verticalPadding: 4)
                }
                .buttonStyle(.plain)

                Button {
                    applyPreset(AppState.earlySectionTimes())
                } label: {
                    Text("早八作息 (08:00起)")
                        .font(.system(size: 11.5, weight: .medium))
                        .classFlowPill(.material, horizontalPadding: 10, verticalPadding: 4)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: addSection) {
                    Label("添加节次", systemImage: "plus.circle")
                        .font(.system(size: 11.5, weight: .bold))
                        .classFlowPill(.tinted, horizontalPadding: 10, verticalPadding: 4)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            Divider()

            // 3. Section List
            ScrollView {
                VStack(spacing: 0) {
                    ForEach($sections) { $item in
                        HStack(spacing: 12) {
                            Text("第 \(item.sectionNumber) 节")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundColor(.primary)
                                .frame(width: 62, alignment: .leading)

                            Spacer()

                            HStack(spacing: 6) {
                                Text("开始")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                TextField("08:30", text: $item.startTime)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                    .frame(width: 52)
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

                            HStack(spacing: 6) {
                                Text("结束")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                TextField("09:15", text: $item.endTime)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                    .frame(width: 52)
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

                            Button(action: {
                                deleteSection(id: item.id)
                            }) {
                                Image(systemName: "trash")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(sections.count <= 4 ? .secondary.opacity(0.35) : .red.opacity(0.85))
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(sections.count <= 4)
                            .help(sections.count <= 4 ? "至少保留4节课" : "删除此节次")
                            .accessibilityLabel("删除此节次")
                            .padding(.leading, 4)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)

                        if item.sectionNumber < sections.count {
                            Divider()
                                .padding(.leading, 16)
                        }
                    }
                }
                .classFlowFormCard(cornerRadius: 12)
                .padding(20)
            }

            Divider()

            // 4. Footer Info
            HStack {
                if let validationMessage {
                    Text(validationMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                } else {
                    Text("当前课表：\(targetSemester.name) (共 \(sections.count) 节) · 24小时制 HH:mm，保存后即刻更新课表坐标轴")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .frame(width: 520, height: 480)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            loadExistingSections()
        }
    }

    private func loadExistingSections() {
        if targetSemester.sections.isEmpty {
            applyPreset(AppState.standardSectionTimes())
        } else {
            sections = targetSemester.sections.sorted(by: { $0.section < $1.section }).map { s in
                EditableSection(sectionNumber: s.section, startTime: s.startTime, endTime: s.endTime)
            }
        }
    }

    private func applyPreset(_ presetSections: [SectionTime]) {
        sections = presetSections.map { s in
            EditableSection(sectionNumber: s.section, startTime: s.startTime, endTime: s.endTime)
        }
    }

    private func addSection() {
        let nextIndex = (sections.last?.sectionNumber ?? 0) + 1
        var nextStart = "21:55"
        var nextEnd = "22:40"

        if let last = sections.last {
            let parts = last.endTime.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
            if parts.count == 2, let lastEndHour = Int(parts[0]), let lastEndMin = Int(parts[1]),
               (0...23).contains(lastEndHour), (0...59).contains(lastEndMin) {
                let startTotal = min(23 * 60 + 49, lastEndHour * 60 + lastEndMin + 10)
                let endTotal = min(23 * 60 + 59, startTotal + 45)
                nextStart = String(format: "%02d:%02d", startTotal / 60, startTotal % 60)
                nextEnd = String(format: "%02d:%02d", endTotal / 60, endTotal % 60)
            }
        }

        sections.append(
            EditableSection(sectionNumber: nextIndex, startTime: nextStart, endTime: nextEnd)
        )
    }

    private func deleteSection(id: UUID) {
        sections.removeAll(where: { $0.id == id })
        // Renumber remaining sections sequentially
        for i in 0..<sections.count {
            sections[i].sectionNumber = i + 1
        }
    }

    private func saveSections() {
        let validSections: [SectionTime] = sections.enumerated().map { index, sec in
            let cleanStart = sec.startTime.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanEnd = sec.endTime.trimmingCharacters(in: .whitespacesAndNewlines)
            return SectionTime(
                section: index + 1,
                startTime: cleanStart.isEmpty ? "08:00" : cleanStart,
                endTime: cleanEnd.isEmpty ? "08:45" : cleanEnd
            )
        }
        guard SectionTimeValidator.errorMessage(sections: validSections) == nil else { return }

        appState.updateSectionTimes(semesterId: targetSemester.id, sections: validSections)
        dismiss()
    }
}
