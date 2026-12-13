import SwiftUI
import ClassFlowCore

/// Clean, card-based modal sheet enabling creation of courses with multiple recurring schedules,
/// distinct instructors, classrooms, and custom recurrence patterns, unified with WakeUp's design system.
public struct CourseAddSheet: View {
    public let semesterId: UUID
    public let availableSections: [SectionTime]
    public let totalWeeks: Int
    public let onSave: (Course) -> Void
    public let onDismiss: () -> Void

    public let courseNameSuggestions: [String]
    public let teacherSuggestions: [String]
    public let classroomSuggestions: [String]

    @State private var courseName: String = ""
    @State private var creditString: String = ""
    @State private var colorHex: String = "#5B7FB5"
    @State private var notes: String = ""

    public struct ScheduleDraft: Identifiable {
        public enum TimeMode: String, CaseIterable, Identifiable {
            case bySection = "按节次"
            case byCustomTime = "具体时间"
            public var id: String { rawValue }
        }

        public let id: UUID = UUID()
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

        public init(
            dayOfWeek: Int = 1,
            timeMode: TimeMode = .bySection,
            startSection: Int = 1,
            endSection: Int = 2,
            customStartTime: String = "08:00",
            customEndTime: String = "09:35",
            classroom: String = "",
            teacher: String = "",
            startWeek: Int = 1,
            endWeek: Int = 20,
            customWeeks: Set<Int>? = nil
        ) {
            self.dayOfWeek = dayOfWeek
            self.timeMode = timeMode
            self.startSection = startSection
            self.endSection = endSection
            self.customStartTime = customStartTime
            self.customEndTime = customEndTime
            self.classroom = classroom
            self.teacher = teacher
            self.startWeek = startWeek
            self.endWeek = endWeek
            self.customWeeks = customWeeks ?? Set(startWeek...endWeek)
        }
    }

    @State private var schedules: [ScheduleDraft]

    private var effectiveSections: [SectionTime] {
        if !availableSections.isEmpty {
            return availableSections
        }
        return Semester.standardDefaultSections
    }

    private let colors = [
        "#5B7FB5", "#56A3A6", "#E37B75", "#8E7DBE",
        "#E8A87C", "#7BB38E", "#C38D9E", "#457B9D"
    ]

    public init(
        semesterId: UUID,
        availableSections: [SectionTime],
        totalWeeks: Int = 20,
        defaultDayOfWeek: Int = 1,
        initialSlot: (dayOfWeek: Int, startSection: Int, endSection: Int)? = nil,
        courseNameSuggestions: [String] = [],
        teacherSuggestions: [String] = [],
        classroomSuggestions: [String] = [],
        onSave: @escaping (Course) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.semesterId = semesterId
        self.availableSections = availableSections
        self.totalWeeks = max(1, totalWeeks)
        self.courseNameSuggestions = courseNameSuggestions
        self.teacherSuggestions = teacherSuggestions
        self.classroomSuggestions = classroomSuggestions
        self.onSave = onSave
        self.onDismiss = onDismiss

        let clampedWeeks = max(1, totalWeeks)
        if let slot = initialSlot {
            _schedules = State(initialValue: [
                ScheduleDraft(
                    dayOfWeek: slot.dayOfWeek,
                    startSection: slot.startSection,
                    endSection: slot.endSection,
                    startWeek: 1,
                    endWeek: clampedWeeks,
                    customWeeks: Set(1...clampedWeeks)
                )
            ])
        } else {
            _schedules = State(initialValue: [
                ScheduleDraft(
                    dayOfWeek: defaultDayOfWeek,
                    startSection: 1,
                    endSection: 2,
                    startWeek: 1,
                    endWeek: clampedWeeks,
                    customWeeks: Set(1...clampedWeeks)
                )
            ])
        }
    }

    private var canSaveCourse: Bool {
        !courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !schedules.isEmpty &&
        schedules.allSatisfy { !$0.customWeeks.isEmpty }
    }

    public var body: some View {
        VStack(spacing: 0) {
            ClassFlowFormHeader(
                title: "添加课程",
                confirmEnabled: canSaveCourse,
                onCancel: onDismiss,
                onConfirm: saveCourse
            )

            ScrollView {
                VStack(spacing: 16) {
                    // 1. Basic Info Card
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("课程名称")
                                .font(.system(size: 14, weight: .medium))
                                .frame(width: 72, alignment: .leading)
                            SearchSuggestionTextField(
                                placeholder: "例如：高等数学",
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
                            TextField("例如：期末闭卷考 / 需带实验手册", text: $notes)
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

                    // 2. Schedule Cards Section Header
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

                    // 3. Schedule Cards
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

    private func saveCourse() {
        let courseId = UUID()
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
                id: UUID(),
                courseId: courseId,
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
        let newCourse = Course(
            id: courseId,
            semesterId: semesterId,
            name: courseName.trimmingCharacters(in: .whitespacesAndNewlines),
            teacher: firstTeacher,
            credit: parsedCredit,
            color: colorHex,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
            schedules: courseSchedules
        )
        onSave(newCourse)
    }
}
