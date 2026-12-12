import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ClassFlowCore

/// Root view of the primary macOS window hosting the WakeUp-inspired aesthetic layout, floating drawers, and sheets.
public struct MainWindowView: View {
    @Bindable public var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var visitedTabs: Set<String> = []

    public init(appState: AppState) {
        self.appState = appState
    }

    private static let isoDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        return df
    }()

    private var todayDateString: String {
        Self.isoDateFormatter.string(from: Date())
    }

    public var body: some View {
        let tab = activeTab
        ZStack(alignment: .bottom) {
            // Lazy keep-alive ZStack preserves visited tab hierarchies full-bleed behind the floating capsule
            ZStack {
                if visitedTabs.contains("timetable") || tab == "timetable" {
                    timetableContent(isActive: tab == "timetable")
                        .opacity(tab == "timetable" ? 1 : 0)
                        .allowsHitTesting(tab == "timetable")
                        .accessibilityHidden(tab != "timetable")
                        .zIndex(tab == "timetable" ? 1 : 0)
                }
                if visitedTabs.contains("schedule") || tab == "schedule" {
                    TodayAgendaTimelineView(appState: appState, isTabActive: tab == "schedule")
                        .opacity(tab == "schedule" ? 1 : 0)
                        .allowsHitTesting(tab == "schedule")
                        .accessibilityHidden(tab != "schedule")
                        .zIndex(tab == "schedule" ? 1 : 0)
                }
                if appState.settings.enableStudyModule && (visitedTabs.contains("study") || tab == "study") {
                    StudyFocusView(appState: appState, isTabActive: tab == "study")
                        .opacity(tab == "study" ? 1 : 0)
                        .allowsHitTesting(tab == "study")
                        .accessibilityHidden(tab != "study")
                        .zIndex(tab == "study" ? 1 : 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Floating Bottom Navigation Capsule (日程, 课程, [学习])
            WakeUpTabBar(
                selectedTab: $appState.settings.selectedTab,
                showStudyTab: appState.settings.enableStudyModule,
                onTabSelected: { tab in
                    handleTabSelection(tab)
                }
            )
            .padding(.bottom, 12)
        }
        .frame(minWidth: 780, minHeight: 560)
        .onAppear {
            visitedTabs.insert(tab)
            appState.openMainWindowAction = { openWindow(id: "main") }
            appState.openSettingsAction = { openSettings() }
        }
        .onChange(of: appState.settings.selectedTab) { _, _ in
            visitedTabs.insert(activeTab)
        }
        .onChange(of: appState.settings.enableStudyModule) { _, enabled in
            if !enabled {
                visitedTabs.remove("study")
            }
        }
        .background {
            WallpaperBackgroundView(settings: appState.settings)
                .equatable()
        }
        // Course Edit Sheet (Supports both full course and single-occurrence 临时调课)
        .sheet(item: $appState.editingCourse) { course in
            if let semester = appState.currentSemester {
                CourseEditSheet(
                    course: course,
                    occurrence: appState.editingOccurrence,
                    initialMode: appState.editingCourseInitialMode,
                    availableSections: semester.sections,
                    totalWeeks: semester.totalWeeks,
                    courseNameSuggestions: existingCourseNames,
                    teacherSuggestions: existingTeachers,
                    classroomSuggestions: existingClassrooms,
                    onSaveCourse: { updatedCourse in
                        appState.updateCourse(updatedCourse)
                        appState.editingCourse = nil
                        appState.editingOccurrence = nil
                    },
                    onApplyMutation: { scope, day, start, end, room in
                        if let occ = appState.editingOccurrence, let courseId = occ.courseId, let scheduleId = occ.scheduleId {
                            appState.applyMutation(
                                courseId: courseId,
                                scheduleId: scheduleId,
                                scope: scope,
                                occurrenceDate: occ.date,
                                updatedDayOfWeek: day,
                                updatedStartSection: start,
                                updatedEndSection: end,
                                updatedClassroom: room
                            )
                        }
                        appState.editingCourse = nil
                        appState.editingOccurrence = nil
                    },
                    onDismiss: {
                        appState.editingCourse = nil
                        appState.editingOccurrence = nil
                    }
                )
            } else {
                VStack(spacing: 12) {
                    Text("请先创建学期课表")
                        .font(.system(size: 14, weight: .medium))
                    Button("关闭") {
                        appState.editingCourse = nil
                        appState.editingOccurrence = nil
                    }
                    .keyboardShortcut(.cancelAction)
                }
                .padding(24)
            }
        }
        // Add Course Sheet
        .sheet(isPresented: $appState.isAddingCourse) {
            if let semester = appState.currentSemester {
                CourseAddSheet(
                    semesterId: semester.id,
                    availableSections: semester.sections,
                    totalWeeks: semester.totalWeeks,
                    defaultDayOfWeek: appState.selectedDayOfWeek,
                    initialSlot: appState.prefilledSlotForAdd,
                    courseNameSuggestions: existingCourseNames,
                    teacherSuggestions: existingTeachers,
                    classroomSuggestions: existingClassrooms,
                    onSave: { newCourse in
                        appState.addCourse(newCourse)
                        appState.isAddingCourse = false
                        appState.prefilledSlotForAdd = nil
                    },
                    onDismiss: {
                        appState.isAddingCourse = false
                        appState.prefilledSlotForAdd = nil
                    }
                )
            } else {
                VStack(spacing: 12) {
                    Text("请先创建学期后再添加课程")
                        .font(.system(size: 14, weight: .medium))
                    HStack(spacing: 10) {
                        Button("取消") {
                            appState.isAddingCourse = false
                            appState.prefilledSlotForAdd = nil
                        }
                        .keyboardShortcut(.cancelAction)
                        Button("新建学期") {
                            appState.isAddingCourse = false
                            appState.isShowingCreateSemester = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(24)
            }
        }
        // Add Calendar Event / Task Sheet (from Timetable, Quick Menu, Entity Manager, or Toolbar)
        .sheet(isPresented: $appState.isAddingCalendarEvent) {
            ScheduleItemCreateSheet(
                appState: appState,
                initialMode: appState.initialScheduleItemMode,
                prefilledDayOfWeek: appState.prefilledSlotForEvent?.dayOfWeek,
                prefilledSection: appState.prefilledSlotForEvent?.startSection,
                onDismiss: {
                    appState.isAddingCalendarEvent = false
                    appState.prefilledSlotForEvent = nil
                    appState.initialScheduleItemMode = .event
                }
            )
        }
        // Settings Sheet
        .sheet(isPresented: $appState.isShowingSettings) {
            SettingsView(appState: appState, onDismiss: {
                appState.isShowingSettings = false
            })
        }
        // Create Semester Sheet
        .sheet(isPresented: $appState.isShowingCreateSemester) {
            SemesterCreateSheet(appState: appState)
        }
        // Manage Semesters Sheet
        .sheet(isPresented: $appState.isShowingManageSemesters) {
            SemesterManageSheet(appState: appState)
        }

        // Timetable Profiles Sheet ("设置时间表" - Image 1)
        .sheet(isPresented: $appState.isShowingSectionProfiles) {
            TimetableProfilesSheet(
                appState: appState,
                isPresented: $appState.isShowingSectionProfiles
            )
        }
        // Appearance Settings Sheet ("课表外观" - Images 3 & 4)
        .sheet(isPresented: $appState.isShowingAppearance) {
            TimetableAppearanceSheet(
                appState: appState,
                isPresented: $appState.isShowingAppearance
            )
        }
        // Widgets Sheet (Direct Live Previews & Status)
        .sheet(isPresented: $appState.isShowingWidgets) {
            VStack(spacing: 0) {
                ClassFlowSheetHeader(
                    title: "桌面与通知中心小组件",
                    onDismiss: { appState.isShowingWidgets = false }
                )

                WidgetSettingsTab(appState: appState)
            }
            .frame(width: 580, height: 620)
        }
        // Unified Entity Manager Sheet (课程、日程与待办统一管理)
        .sheet(isPresented: $appState.isShowingCourseList) {
            UnifiedEntityManagerSheet(appState: appState)
        }
        // Edit Calendar Event Sheet
        .sheet(item: $appState.editingCalendarEvent) { event in
            ScheduleItemCreateSheet(
                appState: appState,
                initialMode: .event,
                editingEvent: event,
                onDismiss: {
                    appState.editingCalendarEvent = nil
                }
            )
        }
        // Edit Pomodoro Task Sheet
        .sheet(item: $appState.editingPomodoroTask) { task in
            ScheduleItemCreateSheet(
                appState: appState,
                initialMode: .task,
                editingTask: task,
                onDismiss: {
                    appState.editingPomodoroTask = nil
                }
            )
        }
        // Edit Section Times Sheet
        .sheet(isPresented: $appState.isShowingEditSectionTimes) {
            SectionTimeEditSheet(appState: appState, targetSemester: appState.editingSemesterForSections)
        }
        // Import Preview Sheet
        .sheet(isPresented: $appState.isShowingImportPreview) {
            if let preview = appState.stagedImportPreview {
                ImportPreviewSheet(
                    preview: preview,
                    onConfirm: { mode in
                        appState.commitClassFlowImport(mode: mode)
                    },
                    onDismiss: {
                        appState.isShowingImportPreview = false
                        appState.stagedImportPackage = nil
                        appState.stagedImportPreview = nil
                    }
                )
            } else {
                VStack(spacing: 12) {
                    Text("导入预览已失效")
                        .font(.system(size: 14, weight: .medium))
                    Button("关闭") {
                        appState.isShowingImportPreview = false
                        appState.stagedImportPackage = nil
                        appState.stagedImportPreview = nil
                    }
                    .keyboardShortcut(.cancelAction)
                }
                .padding(24)
            }
        }
        .alert("导入失败", isPresented: .init(
            get: { appState.importErrorMessage != nil },
            set: { if !$0 { appState.importErrorMessage = nil } }
        )) {
            Button("好", role: .cancel) { appState.importErrorMessage = nil }
        } message: {
            Text(appState.importErrorMessage ?? "")
        }
    }

    private var activeTab: String {
        let selected = appState.settings.selectedTab
        if selected == "study" && !appState.settings.enableStudyModule {
            return "timetable"
        }
        if selected == "schedule" || selected == "study" {
            return selected
        }
        return "timetable"
    }

    @ViewBuilder
    private func timetableContent(isActive: Bool) -> some View {
        VStack(spacing: 0) {
            WakeUpHeaderView(appState: appState)
                .padding(.leading, ClassFlowDesign.topBarLeading)
                .padding(.trailing, ClassFlowDesign.topBarTrailing)
                .padding(.top, ClassFlowDesign.topBarTop)
                .padding(.bottom, 6)

            if let semester = appState.currentSemester {
                let weekDates = appState.currentWeekDates

                TimetableGridView(
                    semester: semester,
                    occurrences: appState.currentWeekOccurrences,
                    dateStrings: weekDates,
                    todayDateString: todayDateString,
                    displayMode: appState.timetableDisplayMode,
                    selectedDayOfWeek: appState.selectedDayOfWeek,
                    settings: appState.settings,
                    hasAnyCoursesInSemester: appState.courses.contains(where: { $0.semesterId == semester.id }) || !appState.calendarEvents.isEmpty,
                    isViewingCurrentWeek: appState.isViewingCurrentWeek,
                    isWindowVisible: appState.isMainWindowVisible && isActive,
                    onSelectOccurrence: { item in
                        appState.selectedOccurrence = item
                    },
                    onSelectDayOfWeek: { day in
                        appState.selectedDayOfWeek = day
                    },
                    onAddCourseAt: { dayOfWeek, section in
                        appState.startAddingCourse(dayOfWeek: dayOfWeek, startSection: section)
                    },
                    onAddCalendarEventAt: { dayOfWeek, section in
                        appState.startAddingCalendarEvent(dayOfWeek: dayOfWeek, section: section)
                    },
                    onQuickImport: {
                        openImportDialog()
                    },
                    onPreviousWeek: {
                        appState.previousWeek()
                    },
                    onNextWeek: {
                        appState.nextWeek()
                    },
                    onPreviousDay: {
                        appState.selectPreviousDay()
                    },
                    onNextDay: {
                        appState.selectNextDay()
                    },
                    onToday: {
                        appState.selectToday()
                    },
                    selectedOccurrenceId: appState.selectedOccurrence?.id,
                    onDismissSelection: {
                        appState.selectedOccurrence = nil
                    },
                    popoverContent: { item in
                        AnyView(CourseDetailPopoverContent(appState: appState, item: item))
                    }
                )
            } else {
                emptySemesterPlaceholder
            }
        }
    }

    private func handleTabSelection(_ tab: String) {
        if tab == "study" && !appState.settings.enableStudyModule {
            appState.settings.selectedTab = "timetable"
            return
        }
    }

    private var emptySemesterPlaceholder: some View {
        VStack(spacing: 14) {
            Text("无课表，通过教务导课")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.primary.opacity(0.8))

            HStack(spacing: 12) {
                Button {
                    openImportDialog()
                } label: {
                    Text("一键导入")
                        .font(.system(size: 13, weight: .semibold))
                        .classFlowPill(.material, horizontalPadding: 16, verticalPadding: 8)
                }
                .buttonStyle(.plain)

                Button {
                    appState.isShowingCreateSemester = true
                } label: {
                    Text("新建课表")
                        .font(.system(size: 13, weight: .semibold))
                        .classFlowPill(.primary, horizontalPadding: 16, verticalPadding: 8)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @MainActor
    private func openImportDialog() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        let types = ["classflow", "ics", "json"].compactMap { UTType(filenameExtension: $0) }
        if !types.isEmpty {
            panel.allowedContentTypes = types
        }
        if panel.runModal() == .OK, let url = panel.url {
            let ext = url.pathExtension.lowercased()
            do {
                if ext == "classflow" {
                    let data = try Data(contentsOf: url)
                    appState.stageClassFlowImport(from: data)
                } else if ext == "ics" {
                    let content = try String(contentsOf: url, encoding: .utf8)
                    appState.importICS(content: content)
                } else if ext == "json" {
                    let content = try String(contentsOf: url, encoding: .utf8)
                    appState.importOpenFormatJSON(content: content)
                } else {
                    appState.importErrorMessage = "不支持的文件格式（.\(ext)），请选择 .classflow、.ics 或 .json 文件。"
                }
            } catch {
                appState.importErrorMessage = "读取文件失败：\(error.localizedDescription)"
            }
        }
    }

    // MARK: - Autocomplete Search Candidates
    private var existingCourseNames: [String] {
        Array(Set(appState.courses.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })).sorted()
    }

    private var existingTeachers: [String] {
        let courseTeachers = appState.courses.compactMap { $0.teacher?.trimmingCharacters(in: .whitespacesAndNewlines) }
        let scheduleTeachers = appState.courses.flatMap { $0.schedules.compactMap { $0.teacher?.trimmingCharacters(in: .whitespacesAndNewlines) } }
        return Array(Set((courseTeachers + scheduleTeachers).filter { !$0.isEmpty })).sorted()
    }

    private var existingClassrooms: [String] {
        let rooms = appState.courses.flatMap { $0.schedules.compactMap { $0.classroom?.trimmingCharacters(in: .whitespacesAndNewlines) } }
        return Array(Set(rooms.filter { !$0.isEmpty })).sorted()
    }
}

// MARK: - Extension for Helper Access
extension AppState {
    public var timelineEngineWeekCalculator: WeekCalculator {
        timelineEngine.weekCalculator
    }
}
