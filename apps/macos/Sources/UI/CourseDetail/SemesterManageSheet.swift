import SwiftUI
import ClassFlowCore

/// Comprehensive Timetable / Semester Management Sheet for macOS.
/// Supports switching active timetable, editing semester information,
/// customizing section times, creating new timetables, and deleting timetables with safe guards.
public struct SemesterManageSheet: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var editingSemester: Semester? = nil
    @State private var isShowingNestedCreateSemester: Bool = false
    @State private var editingSectionTimesSemester: Semester? = nil
    @State private var semesterToDelete: Semester? = nil
    @State private var isShowingDeleteConfirm: Bool = false

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        VStack(spacing: 0) {
            ClassFlowSheetHeader(
                title: "课表管理",
                onDismiss: { dismiss() }
            ) {
                Button(action: {
                    isShowingNestedCreateSemester = true
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("新建课表")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .classFlowPill(.tinted, horizontalPadding: 12, verticalPadding: 5)
                }
                .buttonStyle(.plain)
            }

            // List of Semesters
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(appState.semesters) { sem in
                        let isCurrent = (sem.id == appState.currentSemesterId)
                        let courseCount = appState.courses.filter { $0.semesterId == sem.id }.count

                        HStack(alignment: .center, spacing: 12) {
                            Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18))
                                .foregroundColor(isCurrent ? .accentColor : .secondary)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(sem.name)
                                        .font(.system(size: 14, weight: .semibold))
                                        .lineLimit(1)

                                    if isCurrent {
                                        Text("当前主课表")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.accentColor)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.accentColor.opacity(0.12))
                                            .clipShape(Capsule())
                                            .lineLimit(1)
                                    }
                                }

                                HStack(spacing: 6) {
                                    Text("开学: \(sem.startDate)")
                                    Text("•")
                                    Text("共 \(sem.totalWeeks) 周")
                                    Text("•")
                                    Text("\(courseCount) 门课程")
                                    Text("•")
                                    Text("\(sem.sections.count) 节/天")
                                }
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            }

                            Spacer()

                            // Action buttons
                            HStack(spacing: 6) {
                                if !isCurrent {
                                    Button {
                                        appState.selectSemester(id: sem.id)
                                    } label: {
                                        Text("设为主课表")
                                            .font(.system(size: 11, weight: .semibold))
                                            .classFlowPill(.tinted, horizontalPadding: 10, verticalPadding: 4)
                                    }
                                    .buttonStyle(.plain)
                                    .lineLimit(1)
                                }

                                Button {
                                    editingSectionTimesSemester = sem
                                } label: {
                                    Text("上课时间")
                                        .font(.system(size: 11, weight: .medium))
                                        .classFlowPill(.material, horizontalPadding: 10, verticalPadding: 4)
                                }
                                .buttonStyle(.plain)
                                .lineLimit(1)

                                Button(action: {
                                    editingSemester = sem
                                }) {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 12))
                                        .foregroundColor(.secondary)
                                        .frame(width: 26, height: 26)
                                        .background(Color.primary.opacity(0.05))
                                        .clipShape(Circle())
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .help("编辑基本信息")
                                .accessibilityLabel("编辑基本信息")

                                Button(action: {
                                    semesterToDelete = sem
                                    isShowingDeleteConfirm = true
                                }) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11.5))
                                        .foregroundColor(appState.semesters.count <= 1 ? .secondary.opacity(0.4) : .red.opacity(0.85))
                                        .frame(width: 26, height: 26)
                                        .background(appState.semesters.count <= 1 ? Color.primary.opacity(0.03) : Color.red.opacity(0.08))
                                        .clipShape(Circle())
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .disabled(appState.semesters.count <= 1)
                                .help(appState.semesters.count <= 1 ? "至少保留一个课表" : "删除课表")
                                .accessibilityLabel("删除课表")
                            }
                        }
                        .classFlowCard(cornerRadius: 14, padding: 14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(isCurrent ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1.2)
                        )
                    }
                }
                .padding(20)
            }

            Divider()

            // Footer info
            HStack {
                Text("共 \(appState.semesters.count) 个课表。点击「设为主课表」即可在主视图显示对应学期课程。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .frame(width: 600, height: 440)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $isShowingNestedCreateSemester) {
            SemesterCreateSheet(appState: appState)
        }
        .sheet(item: $editingSectionTimesSemester) { sem in
            SectionTimeEditSheet(appState: appState, targetSemester: sem)
        }
        .sheet(item: $editingSemester) { sem in
            SemesterEditInlineSheet(semester: sem, appState: appState)
        }
        .confirmationDialog(
            "确定要删除课表「\(semesterToDelete?.name ?? "")」吗？",
            isPresented: $isShowingDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("删除课表及其全部课程", role: .destructive) {
                if let sem = semesterToDelete {
                    appState.deleteSemester(id: sem.id)
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("该课表下的所有课程安排与调课记录都将被移除，此操作不可撤销。")
        }
    }
}

/// Inline sheet to edit name, start date, and total weeks of an existing semester.
private struct SemesterEditInlineSheet: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var semesterId: UUID
    @State private var name: String
    @State private var startDate: Date
    @State private var totalWeeks: Int

    init(semester: Semester, appState: AppState) {
        self.appState = appState
        self._semesterId = State(initialValue: semester.id)
        self._name = State(initialValue: semester.name)
        self._startDate = State(initialValue: SharedFormatters.parseYYYYMMDD(semester.startDate) ?? Date())
        self._totalWeeks = State(initialValue: max(1, semester.totalWeeks))
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            ClassFlowFormHeader(
                title: "编辑课表信息",
                confirmTitle: "保存修改",
                confirmEnabled: canSave,
                onCancel: { dismiss() },
                onConfirm: saveChanges
            )

            VStack(spacing: 0) {
                HStack {
                    Text("课表名称")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 110, alignment: .leading)
                    TextField("课表名称", text: $name)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().padding(.leading, 16)

                HStack {
                    Text("开学日期")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 110, alignment: .leading)
                    Spacer()
                    DatePicker("", selection: $startDate, displayedComponents: [.date])
                        .labelsHidden()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider().padding(.leading, 16)

                HStack {
                    Text("总教学周数")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 110, alignment: .leading)
                    Spacer()
                    Text("\(totalWeeks) 周")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundColor(.secondary)
                    Stepper("", value: $totalWeeks, in: 1...35)
                        .labelsHidden()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .classFlowFormCard()
            .padding(20)

            Spacer(minLength: 0)
        }
        .frame(width: 440, height: 270)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func saveChanges() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = appState.semesters.firstIndex(where: { $0.id == semesterId }) else { return }
        let dateStr = SharedFormatters.formatYYYYMMDD(startDate)

        var sem = appState.semesters[idx]
        sem.name = trimmed
        sem.startDate = dateStr
        sem.totalWeeks = max(1, totalWeeks)
        appState.updateSemester(sem)
        dismiss()
    }
}
