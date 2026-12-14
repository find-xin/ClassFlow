import SwiftUI
import ClassFlowCore

/// Clean, card-based modal sheet enabling creation of courses with multiple recurring schedules,
/// distinct instructors, classrooms, and custom recurrence patterns, unified with WakeUp's design system.
public struct CourseAddSheet: View {
    public typealias ScheduleDraft = CourseScheduleDraft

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
    @State private var schedules: [CourseScheduleDraft]

    private var effectiveSections: [SectionTime] {
        availableSections.isEmpty ? Semester.standardDefaultSections : availableSections
    }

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
                CourseScheduleDraft(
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
                CourseScheduleDraft(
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
                    CourseFormBasicInfoCard(
                        courseName: $courseName,
                        creditString: $creditString,
                        notes: $notes,
                        colorHex: $colorHex,
                        courseNamePlaceholder: "例如：高等数学",
                        notesPlaceholder: "例如：期末闭卷考 / 需带实验手册",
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
                .padding(20)
            }
        }
        .frame(width: 500, height: 600)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func saveCourse() {
        let courseId = UUID()
        let result = CourseFormHelpers.buildCourseSchedules(
            from: schedules,
            courseId: courseId,
            totalWeeks: totalWeeks,
            sections: effectiveSections
        )
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let newCourse = Course(
            id: courseId,
            semesterId: semesterId,
            name: courseName.trimmingCharacters(in: .whitespacesAndNewlines),
            teacher: result.primaryTeacher,
            credit: CourseFormHelpers.parseCredit(creditString),
            color: colorHex,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
            schedules: result.schedules
        )
        onSave(newCourse)
    }
}
