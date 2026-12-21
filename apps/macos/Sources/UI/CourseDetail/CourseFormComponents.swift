import SwiftUI
import ClassFlowCore

/// Shared draft model for course schedule slots edited in both `CourseAddSheet` and `CourseEditSheet`.
public struct CourseScheduleDraft: Identifiable {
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

    public init(
        originalId: UUID? = nil,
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
        self.originalId = originalId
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

/// Shared color presets and schedule-building helpers for course add/edit forms.
enum CourseFormHelpers {
    static let defaultColors = [
        "#5B7FB5", "#56A3A6", "#E37B75", "#8E7DBE",
        "#E8A87C", "#7BB38E", "#C38D9E", "#457B9D"
    ]

    static func appendDraft(to schedules: inout [CourseScheduleDraft], totalWeeks: Int) {
        let last = schedules.last
        let nextDay = (((last?.dayOfWeek ?? 1) - 1 + 2) % 7) + 1
        let safeWeeks = max(1, totalWeeks)
        let customWeeks = (last?.customWeeks.isEmpty == false) ? last!.customWeeks : Set(1...safeWeeks)
        schedules.append(
            CourseScheduleDraft(
                dayOfWeek: nextDay,
                startSection: last?.startSection ?? 1,
                endSection: last?.endSection ?? 2,
                classroom: last?.classroom ?? "",
                teacher: last?.teacher ?? "",
                startWeek: last?.startWeek ?? 1,
                endWeek: last?.endWeek ?? safeWeeks,
                customWeeks: customWeeks
            )
        )
    }

    static func buildCourseSchedules(
        from drafts: [CourseScheduleDraft],
        courseId: UUID,
        totalWeeks: Int,
        sections: [SectionTime]
    ) -> (schedules: [CourseSchedule], primaryTeacher: String?) {
        let built: [CourseSchedule] = drafts.map { draft in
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

        let primaryTeacher = drafts
            .map { $0.teacher.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty })
        return (built, primaryTeacher)
    }

    static func parseCredit(_ raw: String) -> Double? {
        Double(raw.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0 >= 0 ? $0 : nil }
    }
}

/// Shared basic metadata card (name, credit, notes, color swatch picker) for course sheets.
struct CourseFormBasicInfoCard: View {
    @Binding var courseName: String
    @Binding var creditString: String
    @Binding var notes: String
    @Binding var colorHex: String
    let courseNamePlaceholder: String
    let notesPlaceholder: String
    let courseNameSuggestions: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("课程名称")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 72, alignment: .leading)
                SearchSuggestionTextField(
                    placeholder: courseNamePlaceholder,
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
                TextField(notesPlaceholder, text: $notes)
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
                CompactColorPickerRow(selectedHex: $colorHex, presets: CourseFormHelpers.defaultColors)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .classFlowFormCard()
    }
}

/// Shared multi-slot schedule editor header + cards used by `CourseAddSheet` and `CourseEditSheet`.
struct CourseSchedulesEditorSection: View {
    @Binding var schedules: [CourseScheduleDraft]
    let effectiveSections: [SectionTime]
    let totalWeeks: Int
    let colorHex: String
    let teacherSuggestions: [String]
    let classroomSuggestions: [String]
    let onAddSchedule: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("上课安排 (\(schedules.count) 个时段)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)

                Spacer()

                Button(action: onAddSchedule) {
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

            ForEach(Array($schedules.enumerated()), id: \.element.id) { idx, $draft in
                CourseScheduleSlotCard(
                    slotIndex: idx,
                    draft: $draft,
                    canDelete: schedules.count > 1,
                    effectiveSections: effectiveSections,
                    totalWeeks: totalWeeks,
                    colorHex: colorHex,
                    teacherSuggestions: teacherSuggestions,
                    classroomSuggestions: classroomSuggestions,
                    onDelete: {
                        schedules.removeAll(where: { $0.id == draft.id })
                    }
                )
                .zIndex(Double(40 - idx))
            }
        }
    }
}

private struct CourseScheduleSlotCard: View {
    let slotIndex: Int
    @Binding var draft: CourseScheduleDraft
    let canDelete: Bool
    let effectiveSections: [SectionTime]
    let totalWeeks: Int
    let colorHex: String
    let teacherSuggestions: [String]
    let classroomSuggestions: [String]
    let onDelete: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let appearance = Color.resolvedAppearance(hex: colorHex)
        let badgeFg: Color = colorScheme == .dark
            ? (appearance.isLight ? appearance.color : Color.white.opacity(0.92))
            : (appearance.isLight ? appearance.foreground : appearance.color)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("时段 \(slotIndex + 1)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(badgeFg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(appearance.color.opacity(appearance.isLight ? 0.22 : 0.12))
                    .clipShape(Capsule())

                Spacer()

                if canDelete {
                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.red.opacity(0.85))
                            .frame(width: 24, height: 24)
                            .background(Color.red.opacity(0.08))
                            .clipShape(Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("删除此时段")
                    .accessibilityLabel("删除时段 \(slotIndex + 1)")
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
                .frame(width: 112)

                Picker("", selection: $draft.timeMode) {
                    ForEach(CourseScheduleDraft.TimeMode.allCases) { mode in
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

            // Teaching Weeks Matrix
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
                    .frame(width: 96)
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
                    .frame(width: 96)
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
    }
}
