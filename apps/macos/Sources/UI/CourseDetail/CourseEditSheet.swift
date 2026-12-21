import SwiftUI
import ClassFlowCore

/// Unified card-based editing sheet supporting both complete multi-schedule course updates (distinct teachers, rooms, times)
/// and temporary single-occurrence rescheduling, matching WakeUp's design language.
public struct CourseEditSheet: View {
    public typealias ScheduleDraft = CourseScheduleDraft

    public let course: Course
    public let occurrence: TimelineItem?
    public let availableSections: [SectionTime]
    public let totalWeeks: Int
    public let onSaveCourse: (Course) -> Void
    public let onApplyMutation: ((EditingScope, Int, Int, Int, String?) -> Void)?
    public let onDismiss: () -> Void

    public let courseNameSuggestions: [String]
    public let teacherSuggestions: [String]
    public let classroomSuggestions: [String]

    public enum EditMode: String, CaseIterable, Identifiable {
        case fullCourse = "全课程与所有时段"
        case singleOccurrence = "仅临时调课本次"

        public var id: String { rawValue }
    }

    @State private var editMode: EditMode = .fullCourse
    @State private var courseName: String
    @State private var creditString: String
    @State private var colorHex: String
    @State private var notes: String

    // Single occurrence mutation state
    @State private var mutationScope: EditingScope = .thisOnly
    @State private var mutationDayOfWeek: Int = 1
    @State private var mutationStartSection: Int = 1
    @State private var mutationEndSection: Int = 2
    @State private var mutationClassroom: String = ""

    @State private var schedules: [CourseScheduleDraft] = []

    public init(
        course: Course,
        occurrence: TimelineItem? = nil,
        initialMode: EditMode = .fullCourse,
        availableSections: [SectionTime],
        totalWeeks: Int = 20,
        courseNameSuggestions: [String] = [],
        teacherSuggestions: [String] = [],
        classroomSuggestions: [String] = [],
        onSaveCourse: @escaping (Course) -> Void,
        onApplyMutation: ((EditingScope, Int, Int, Int, String?) -> Void)? = nil,
        onDismiss: @escaping () -> Void
    ) {
        self.course = course
        self.occurrence = occurrence
        self.availableSections = availableSections
        self.totalWeeks = max(1, totalWeeks)
        self.courseNameSuggestions = courseNameSuggestions
        self.teacherSuggestions = teacherSuggestions
        self.classroomSuggestions = classroomSuggestions
        self.onSaveCourse = onSaveCourse
        self.onApplyMutation = onApplyMutation
        self.onDismiss = onDismiss

        _editMode = State(initialValue: occurrence != nil ? initialMode : .fullCourse)
        _courseName = State(initialValue: course.name)
        let crStr = course.credit != nil ? (course.credit!.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(course.credit!))" : "\(course.credit!)") : ""
        _creditString = State(initialValue: crStr)
        _colorHex = State(initialValue: course.color)
        _notes = State(initialValue: course.notes ?? "")

        if let occ = occurrence {
            _mutationDayOfWeek = State(initialValue: occ.dayOfWeek)
            _mutationStartSection = State(initialValue: occ.startSection)
            _mutationEndSection = State(initialValue: occ.endSection)
            _mutationClassroom = State(initialValue: occ.location ?? "")
        }

        let safeTotalWeeks = max(1, totalWeeks)
        let drafts: [CourseScheduleDraft] = course.schedules.isEmpty
            ? [CourseScheduleDraft(startWeek: 1, endWeek: safeTotalWeeks, customWeeks: Set(1...safeTotalWeeks))]
            : course.schedules.map { s in
                let sW = max(1, min(safeTotalWeeks, s.weekPattern.startWeek))
                let eW = max(sW, min(safeTotalWeeks, s.weekPattern.endWeek))
                let customSet: Set<Int>
                if let weeks = s.weekPattern.customWeeks, !weeks.isEmpty {
                    let clamped = Set(weeks.filter { $0 >= 1 && $0 <= safeTotalWeeks })
                    customSet = clamped.isEmpty ? Set(sW...eW) : clamped
                } else {
                    let active = (sW...eW).filter { s.weekPattern.isActive(inWeek: $0, totalWeeks: safeTotalWeeks) }
                    customSet = active.isEmpty ? Set(sW...eW) : Set(active)
                }

                return CourseScheduleDraft(
                    originalId: s.id,
                    dayOfWeek: s.dayOfWeek,
                    timeMode: (s.customStartTime != nil) ? .byCustomTime : .bySection,
                    startSection: s.startSection,
                    endSection: max(s.startSection, s.endSection),
                    customStartTime: s.customStartTime ?? "08:00",
                    customEndTime: s.customEndTime ?? "09:35",
                    classroom: s.classroom ?? "",
                    teacher: s.teacher ?? course.teacher ?? "",
                    startWeek: customSet.min() ?? sW,
                    endWeek: customSet.max() ?? eW,
                    customWeeks: customSet
                )
            }
        _schedules = State(initialValue: drafts)
    }

    private var canSaveCurrentMode: Bool {
        if editMode == .singleOccurrence {
            return onApplyMutation != nil
        }
        guard !courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return !schedules.isEmpty && schedules.allSatisfy { !$0.customWeeks.isEmpty }
    }

    private var effectiveSections: [SectionTime] {
        availableSections.isEmpty ? Semester.standardDefaultSections : availableSections
    }

    public var body: some View {
        VStack(spacing: 0) {
            ClassFlowFormHeader(
                title: editMode == .singleOccurrence ? "临时调课设置" : "编辑课程",
                confirmEnabled: canSaveCurrentMode,
                onCancel: onDismiss,
                onConfirm: handleSave
            )

            if occurrence != nil {
                Picker("", selection: $editMode) {
                    ForEach(EditMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.top, 14)
            }

            ScrollView {
                VStack(spacing: 16) {
                    if editMode == .singleOccurrence, let occ = occurrence {
                        singleOccurrenceCard(occ: occ)
                    } else {
                        CourseFormBasicInfoCard(
                            courseName: $courseName,
                            creditString: $creditString,
                            notes: $notes,
                            colorHex: $colorHex,
                            courseNamePlaceholder: "课程名称",
                            notesPlaceholder: "课程备注 (选填)",
                            courseNameSuggestions: courseNameSuggestions
                        )
                        .zIndex(50)

                        CourseSchedulesEditorSection(
                            schedules: $schedules,
                            effectiveSections: effectiveSections,
                            totalWeeks: totalWeeks,
                            colorHex: colorHex,
                            teacherSuggestions: teacherSuggestions,
                            classroomSuggestions: classroomSuggestions,
                            onAddSchedule: {
                                CourseFormHelpers.appendDraft(to: &schedules, totalWeeks: totalWeeks)
                            }
                        )
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 500)
        .frame(minHeight: 480, idealHeight: 580, maxHeight: 660)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func singleOccurrenceCard(occ: TimelineItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("本次课时 (\(occ.date) \(ScheduleDisplayFormatters.sectionRangeLabel(start: occ.startSection, end: occ.endSection)))")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.accentColor)

            VStack(alignment: .leading, spacing: 6) {
                Text("生效范围")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)

                Picker("", selection: $mutationScope) {
                    Text("仅修改本次 (\(occ.date))").tag(EditingScope.thisOnly)
                    Text("修改本次及后续周次").tag(EditingScope.thisAndFuture)
                    Text("修改整学期全部安排").tag(EditingScope.all)
                }
                .pickerStyle(.radioGroup)
            }

            Divider()

            HStack(spacing: 12) {
                Picker("调整至星期", selection: $mutationDayOfWeek) {
                    Text("周一").tag(1)
                    Text("周二").tag(2)
                    Text("周三").tag(3)
                    Text("周四").tag(4)
                    Text("周五").tag(5)
                    Text("周六").tag(6)
                    Text("周日").tag(7)
                }
                .pickerStyle(.menu)
                .frame(width: 140)

                HStack(spacing: 4) {
                    Picker("", selection: $mutationStartSection) {
                        ForEach(effectiveSections) { s in
                            Text("第 \(s.section) 节").tag(s.section)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 85)
                    .onChange(of: mutationStartSection) { _, newStart in
                        if mutationEndSection < newStart {
                            mutationEndSection = newStart
                        }
                    }

                    Text("至")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Picker("", selection: $mutationEndSection) {
                        ForEach(effectiveSections.filter { $0.section >= mutationStartSection }) { s in
                            Text("第 \(s.section) 节").tag(s.section)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 85)
                }
            }

            HStack {
                Text("调整后教室")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .frame(width: 72, alignment: .leading)
                SearchSuggestionTextField(
                    placeholder: "例如：新主楼 A205 (选填)",
                    text: $mutationClassroom,
                    suggestions: classroomSuggestions,
                    icon: "mappin.and.ellipse"
                )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .textBackgroundColor).opacity(0.6))
            )
        }
        .padding(16)
        .classFlowFormCard()
        .zIndex(50)
    }

    private func handleSave() {
        if editMode == .singleOccurrence {
            let trimmedRoom = mutationClassroom.trimmingCharacters(in: .whitespacesAndNewlines)
            onApplyMutation?(
                mutationScope,
                mutationDayOfWeek,
                mutationStartSection,
                max(mutationStartSection, mutationEndSection),
                trimmedRoom.isEmpty ? nil : trimmedRoom
            )
        } else {
            saveFullCourse()
        }
    }

    private func saveFullCourse() {
        let result = CourseFormHelpers.buildCourseSchedules(
            from: schedules,
            courseId: course.id,
            totalWeeks: totalWeeks,
            sections: effectiveSections
        )
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        var updatedCourse = course
        updatedCourse.name = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        updatedCourse.teacher = result.primaryTeacher
        updatedCourse.credit = CourseFormHelpers.parseCredit(creditString)
        updatedCourse.color = colorHex
        updatedCourse.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        updatedCourse.schedules = result.schedules
        onSaveCourse(updatedCourse)
    }
}
