import SwiftUI
import ClassFlowCore

/// Unified card-based editing sheet supporting both complete multi-schedule course updates (distinct teachers, rooms, times)
/// and temporary single-occurrence rescheduling, matching WakeUp's design language.
public struct CourseEditSheet: View {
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

    public struct ScheduleDraft: Identifiable {
        public enum TimeMode: String, CaseIterable, Identifiable {
            case bySection = "按节次"
            case byCustomTime = "具体时间"
            public var id: String { rawValue }
        }

        public let id: UUID = UUID()
        public var originalId: UUID? = nil
        public var dayOfWeek: Int = 1
        public var timeMode: TimeMode = .bySection
        public var startSection: Int = 1
        public var endSection: Int = 2
        public var customStartTime: String = "08:00"
        public var customEndTime: String = "09:35"
        public var classroom: String = ""
        public var teacher: String = ""
        public var startWeek: Int = 1
        public var endWeek: Int = 20
        public var customWeeks: Set<Int> = Set(1...20)
    }

    @State private var schedules: [ScheduleDraft] = []

    private let colors = [
        "#5B7FB5", "#56A3A6", "#E37B75", "#8E7DBE",
        "#E8A87C", "#7BB38E", "#C38D9E", "#457B9D"
    ]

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
        let drafts: [ScheduleDraft] = course.schedules.isEmpty
            ? [ScheduleDraft(startWeek: 1, endWeek: safeTotalWeeks, customWeeks: Set(1...safeTotalWeeks))]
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

                return ScheduleDraft(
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
        if !availableSections.isEmpty {
            return availableSections
        }
        return Semester.standardDefaultSections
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
                        // 1. Single Occurrence Adjustment Card
                        VStack(alignment: .leading, spacing: 14) {
                            Text("本次课时 (\(occ.date) 第\(occ.startSection)-\(occ.endSection)节)")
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

                    } else {
                        // 2. Full Course Basic Info Card
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Text("课程名称")
                                    .font(.system(size: 14, weight: .medium))
                                    .frame(width: 72, alignment: .leading)
                                SearchSuggestionTextField(
                                    placeholder: "课程名称",
                                    text: $courseName,
                                    suggestions: courseNameSuggestions,
                                    icon: "book.closed"
                                )
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .zIndex(20)

                            Divider().padding(.leading, 16)

                            HStack {
                                Text("课程学分")
                                    .font(.system(size: 14, weight: .medium))
                                    .frame(width: 72, alignment: .leading)
                                TextField("例如：3.0 (选填)", text: $creditString)
                                    .textFieldStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)

                            Divider().padding(.leading, 16)

                            HStack {
                                Text("课程备注")
                                    .font(.system(size: 14, weight: .medium))
                                    .frame(width: 72, alignment: .leading)
                                TextField("课程备注 (选填)", text: $notes)
                                    .textFieldStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)

                            Divider().padding(.leading, 16)

                            HStack {
                                Text("卡片颜色")
                                    .font(.system(size: 14, weight: .medium))
                                    .frame(width: 72, alignment: .leading)
                                Spacer()
                                CompactColorPickerRow(selectedHex: $colorHex, presets: colors)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                        .classFlowFormCard()
                        .zIndex(50)

                        // 3. Schedules Header
                        HStack {
                            Text("上课安排 (\(schedules.count) 个时段)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.secondary)

                            Spacer()

                            Button(action: addScheduleDraft) {
                                HStack(spacing: 4) {
                                    Image(systemName: "plus")
                                    Text("添加时段")
                                }
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.accentColor)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 4)

                        // 4. Schedules Cards
                        ForEach($schedules) { $draft in
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("时段 \(scheduleIndex(for: draft.id) + 1)")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(Color(hex: colorHex))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color(hex: colorHex).opacity(0.12))
                                        .clipShape(Capsule())

                                    Spacer()

                                    if schedules.count > 1 {
                                        Button(role: .destructive, action: {
                                            schedules.removeAll(where: { $0.id == draft.id })
                                        }) {
                                            Image(systemName: "trash")
                                                .font(.system(size: 12))
                                                .foregroundColor(.red)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                // Day of Week & Time Mode
                                HStack(spacing: 10) {
                                    Picker("星期", selection: $draft.dayOfWeek) {
                                        Text("周一").tag(1)
                                        Text("周二").tag(2)
                                        Text("周三").tag(3)
                                        Text("周四").tag(4)
                                        Text("周五").tag(5)
                                        Text("周六").tag(6)
                                        Text("周日").tag(7)
                                    }
                                    .pickerStyle(.menu)
                                    .frame(width: 95)

                                    Picker("", selection: $draft.timeMode) {
                                        ForEach(ScheduleDraft.TimeMode.allCases) { mode in
                                            Text(mode.rawValue).tag(mode)
                                        }
                                    }
                                    .labelsHidden()
                                    .pickerStyle(.segmented)
                                    .frame(width: 150)
                                }

                                // Time Picker or Section Range
                                if draft.timeMode == .bySection {
                                    HStack(spacing: 8) {
                                        Text("时段:")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)

                                        Picker("", selection: $draft.startSection) {
                                            ForEach(effectiveSections) { s in
                                                Text("第 \(s.section) 节 (\(s.startTime))").tag(s.section)
                                            }
                                        }
                                        .labelsHidden()
                                        .pickerStyle(.menu)
                                        .onChange(of: draft.startSection) { _, newStart in
                                            if draft.endSection < newStart {
                                                draft.endSection = newStart
                                            }
                                        }

                                        Text("至")
                                            .font(.caption)
                                            .foregroundColor(.secondary)

                                        Picker("", selection: $draft.endSection) {
                                            ForEach(effectiveSections.filter { $0.section >= draft.startSection }) { s in
                                                Text("第 \(s.section) 节 (\(s.endTime))").tag(s.section)
                                            }
                                        }
                                        .labelsHidden()
                                        .pickerStyle(.menu)
                                    }
                                } else {
                                    HStack(spacing: 8) {
                                        Text("时间:")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)

                                        TextField("08:00", text: $draft.customStartTime)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 72)

                                        Text("至")
                                            .font(.caption)
                                            .foregroundColor(.secondary)

                                        TextField("09:35", text: $draft.customEndTime)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 72)
                                    }
                                }

                                // Classroom Location & Assigned Teacher
                                HStack(spacing: 10) {
                                    SearchSuggestionTextField(
                                        placeholder: "教室 (如：理学楼 302)",
                                        text: $draft.classroom,
                                        suggestions: classroomSuggestions,
                                        icon: "mappin.and.ellipse",
                                        hasContainer: true
                                    )
                                    .zIndex(5)

                                    SearchSuggestionTextField(
                                        placeholder: "任课教师 (可选)",
                                        text: $draft.teacher,
                                        suggestions: teacherSuggestions,
                                        icon: "person",
                                        hasContainer: true
                                    )
                                    .zIndex(4)
                                }
                                .zIndex(10)

                                // Teaching Weeks Matrix (周次范围 + 周次矩阵直选)
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Text("周次范围:")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(.secondary)

                                        Picker("", selection: $draft.startWeek) {
                                            ForEach(1...totalWeeks, id: \.self) { w in
                                                Text("第 \(w) 周").tag(w)
                                            }
                                        }
                                        .labelsHidden()
                                        .pickerStyle(.menu)
                                        .frame(width: 85)
                                        .onChange(of: draft.startWeek) { _, newStart in
                                            let low = min(newStart, draft.endWeek)
                                            let high = max(newStart, draft.endWeek)
                                            draft.customWeeks = Set(low...high)
                                        }

                                        Text("至")
                                            .font(.caption)
                                            .foregroundColor(.secondary)

                                        Picker("", selection: $draft.endWeek) {
                                            ForEach(1...totalWeeks, id: \.self) { w in
                                                Text("第 \(w) 周").tag(w)
                                            }
                                        }
                                        .labelsHidden()
                                        .pickerStyle(.menu)
                                        .frame(width: 85)
                                        .onChange(of: draft.endWeek) { _, newEnd in
                                            let low = min(draft.startWeek, newEnd)
                                            let high = max(draft.startWeek, newEnd)
                                            draft.customWeeks = Set(low...high)
                                        }
                                    }

                                    WeekMatrixPickerView(
                                        selectedWeeks: $draft.customWeeks,
                                        maxWeeks: totalWeeks,
                                        accentColor: Color(hex: colorHex)
                                    )
                                }
                            }
                            .padding(14)
                            .classFlowFormCard()
                            .zIndex(Double(40 - scheduleIndex(for: draft.id)))
                        }
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 500, height: 600)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func scheduleIndex(for id: UUID) -> Int {
        schedules.firstIndex(where: { $0.id == id }) ?? 0
    }

    private func addScheduleDraft() {
        let last = schedules.last
        let nextDay = (((last?.dayOfWeek ?? 1) - 1 + 2) % 7) + 1
        let safeWeeks = max(1, totalWeeks)
        schedules.append(
            ScheduleDraft(
                dayOfWeek: nextDay,
                startSection: last?.startSection ?? 1,
                endSection: last?.endSection ?? 2,
                classroom: last?.classroom ?? "",
                teacher: last?.teacher ?? "",
                startWeek: last?.startWeek ?? 1,
                endWeek: last?.endWeek ?? safeWeeks,
                customWeeks: (last?.customWeeks.isEmpty == false ? last!.customWeeks : Set(1...safeWeeks))
            )
        )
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
        let sections = effectiveSections
        let courseSchedules: [CourseSchedule] = schedules.map { draft in
            let teacherVal = draft.teacher.trimmingCharacters(in: .whitespacesAndNewlines)
            let roomVal = draft.classroom.trimmingCharacters(in: .whitespacesAndNewlines)
            let weeks = Array(draft.customWeeks).sorted()
            let pattern = WeekPattern.custom(weeks.isEmpty ? Array(1...max(1, totalWeeks)) : weeks)
            let customStart = (draft.timeMode == .byCustomTime) ? draft.customStartTime.trimmingCharacters(in: .whitespacesAndNewlines) : nil
            let customEnd = (draft.timeMode == .byCustomTime) ? draft.customEndTime.trimmingCharacters(in: .whitespacesAndNewlines) : nil

            var resolvedStartSec = draft.startSection
            var resolvedEndSec = max(draft.startSection, draft.endSection)
            if let cs = customStart, let ce = customEnd, !sections.isEmpty {
                let sMatch = sections.first(where: { $0.endTime >= cs })?.section ?? 1
                let eMatch = sections.last(where: { $0.startTime <= ce })?.section ?? sMatch
                resolvedStartSec = min(sMatch, eMatch)
                resolvedEndSec = max(sMatch, eMatch)
            }

            return CourseSchedule(
                id: draft.originalId ?? UUID(),
                courseId: course.id,
                dayOfWeek: draft.dayOfWeek,
                startSection: resolvedStartSec,
                endSection: resolvedEndSec,
                classroom: roomVal.isEmpty ? nil : roomVal,
                teacher: teacherVal.isEmpty ? nil : teacherVal,
                weekPattern: pattern,
                customStartTime: customStart,
                customEndTime: customEnd
            )
        }

        let firstTeacher = schedules.map { $0.teacher.trimmingCharacters(in: .whitespacesAndNewlines) }.first(where: { !$0.isEmpty })
        let rawCredit = Double(creditString.trimmingCharacters(in: .whitespacesAndNewlines))
        let parsedCredit = rawCredit.flatMap { $0 >= 0 ? $0 : nil }
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        var updatedCourse = course
        updatedCourse.name = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        updatedCourse.teacher = firstTeacher
        updatedCourse.credit = parsedCredit
        updatedCourse.color = colorHex
        updatedCourse.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        updatedCourse.schedules = courseSchedules
        onSaveCourse(updatedCourse)
    }
}
