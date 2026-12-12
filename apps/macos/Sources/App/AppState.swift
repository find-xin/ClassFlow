import Foundation
import SwiftUI
import AppKit
import WidgetKit
import Observation
import UserNotifications
import ClassFlowCore

public struct MainWindowCandidate: Sendable, Equatable {
    public let id: String?
    public let title: String
    public let canBecomeMain: Bool
    public let isPanel: Bool
    public let isSettings: Bool
    public let isVisible: Bool
    public let isMiniaturized: Bool
    public let isKeyWindow: Bool

    public init(
        id: String?,
        title: String,
        canBecomeMain: Bool,
        isPanel: Bool,
        isSettings: Bool,
        isVisible: Bool,
        isMiniaturized: Bool,
        isKeyWindow: Bool
    ) {
        self.id = id
        self.title = title
        self.canBecomeMain = canBecomeMain
        self.isPanel = isPanel
        self.isSettings = isSettings
        self.isVisible = isVisible
        self.isMiniaturized = isMiniaturized
        self.isKeyWindow = isKeyWindow
    }
}

public enum MainWindowSelectionPolicy {
    public static func isLiveMainWindow(_ candidate: MainWindowCandidate) -> Bool {
        candidate.canBecomeMain &&
        !candidate.isPanel &&
        !candidate.isSettings &&
        (candidate.isVisible || candidate.isMiniaturized)
    }

    public static func primaryIndex(in candidates: [MainWindowCandidate]) -> Int? {
        let liveIndices = candidates.indices.filter { isLiveMainWindow(candidates[$0]) }
        if let keyMatch = liveIndices.first(where: { candidates[$0].isKeyWindow }) {
            return keyMatch
        }
        if let mainIdMatch = liveIndices.first(where: { candidates[$0].id == "main" }) {
            return mainIdMatch
        }
        return liveIndices.first
    }

    public static func duplicateIndices(in candidates: [MainWindowCandidate]) -> [Int] {
        guard let primary = primaryIndex(in: candidates) else { return [] }
        return candidates.indices.filter { $0 != primary && isLiveMainWindow(candidates[$0]) }
    }
}

@Observable
@MainActor
public final class AppState {
    public var semesters: [Semester] = [] {
        didSet {
            invalidateOccurrencesCache()
        }
    }
    public var courses: [Course] = [] {
        didSet {
            invalidateOccurrencesCache()
        }
    }
    public var exceptions: [ScheduleException] = [] {
        didSet {
            invalidateOccurrencesCache()
        }
    }
    public var settings: AppSettings = AppSettings()
    public var calendarMappings: [CalendarMapping] = []

    public var currentSemesterId: UUID? {
        didSet {
            invalidateOccurrencesCache()
        }
    }
    public var selectedWeek: Int = 1 {
        didSet {
            invalidateOccurrencesCache()
        }
    }

    // UI Presentation state
    public var selectedOccurrence: TimelineItem? = nil
    public var editingCourse: Course? = nil
    public var editingOccurrence: TimelineItem? = nil
    public var editingCourseInitialMode: CourseEditSheet.EditMode = .fullCourse
    public var isAddingCourse: Bool = false
    public var prefilledSlotForAdd: (dayOfWeek: Int, startSection: Int, endSection: Int)? = nil
    public var isAddingCalendarEvent: Bool = false
    public var initialScheduleItemMode: ScheduleItemCreateSheet.ItemMode = .event
    public var prefilledSlotForEvent: (dayOfWeek: Int, startSection: Int, endSection: Int)? = nil
    public var editingCalendarEvent: CalendarEvent? = nil
    public var editingPomodoroTask: PomodoroTask? = nil
    public var isEditingOccurrence: Bool = false
    public var isShowingSettings: Bool = false
    public var isShowingImportPreview: Bool = false
    public var stagedImportPackage: ClassFlowPackage? = nil
    public var stagedImportPreview: ImportPreview? = nil
    public var importErrorMessage: String? = nil

    public var isShowingCreateSemester: Bool = false
    public var isShowingManageSemesters: Bool = false
    public var isShowingEditSectionTimes: Bool = false
    public var editingSemesterForSections: Semester? = nil
    public var isShowingSectionProfiles: Bool = false
    public var editingProfile: TimetableProfile? = nil
    public var isShowingAppearance: Bool = false
    public var isShowingWidgets: Bool = false
    public var isShowingCourseList: Bool = false

    public var timetableProfiles: [TimetableProfile] = []
    public var activeProfileId: UUID? = nil
    public var focusSession: FocusSession?
    public var isFloatingPillHiddenForSession: Bool = false
    public var menuBarCountdownText: String? = nil
    public var isMainWindowVisible: Bool = true

    // Timetable Display Mode (Week vs Day View)
    public enum TimetableDisplayMode: String, CaseIterable, Identifiable {
        case week = "周"
        case day = "日"
        public var id: String { rawValue }
    }
    public var timetableDisplayMode: TimetableDisplayMode = .week
    public var selectedDayOfWeek: Int = {
        let weekday = Calendar.current.component(.weekday, from: Date())
        return weekday == 1 ? 7 : (weekday - 1)
    }()

    // Calendar Events (通用日程) & Scheduling State
    public var calendarEvents: [CalendarEvent] = [] {
        didSet {
            invalidateOccurrencesCache()
        }
    }
    public var isShowingCreateScheduleItem: Bool = false
    public var selectedScheduleItemTab: String = "event" // "event" vs "task"

    // Pomodoro ToDo (番茄ToDo) State
    public var pomodoroTasks: [PomodoroTask] = []
    public var pomodoroRecords: [PomodoroRecord] = []
    public var tombstones: [SyncTombstone] = []
    public var activePomodoroTaskId: UUID? = nil
    public var isShowingNewTaskSheet: Bool = false

    private var automationReceiver: MCPDesktopCommandReceiver?
    private var calendarImportReceipts: [String: CalendarImportReceipt]?
    private let database: LocalDatabase
    public let timelineEngine: TimelineEngine
    private let mutationCoordinator: ScheduleMutationCoordinator
    public let backupService: ClassFlowBackupService
    public let icsExporter: ICSExporter
    public let icsImporter: ICSImporter

    // Calendar, Notifications & Widgets Services
    public let calendarService: EventKitCalendarService
    public let calendarPlanner: CalendarSyncPlanner
    public let notificationService: any NotificationServiceProtocol
    public let reminderCoordinator: ReminderCoordinator
    public let widgetDataStore: WidgetDataStore
    public let syncEngine: SyncEngine
    public private(set) var dataVersion: Int = 0
    private var autoSyncTask: Task<Void, Never>? = nil
    @ObservationIgnored nonisolated(unsafe) private var distributedObservers: [NSObjectProtocol] = []
    @ObservationIgnored public var openMainWindowAction: (() -> Void)? = nil
    @ObservationIgnored public var openSettingsAction: (() -> Void)? = nil

    deinit {
        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    public init(
        database: LocalDatabase = LocalDatabase(),
        calendarService: EventKitCalendarService = EventKitCalendarService(),
        notificationService: any NotificationServiceProtocol = NotificationService(),
        widgetDataStore: WidgetDataStore = WidgetDataStore(),
        reminderCoordinator: ReminderCoordinator = ReminderCoordinator()
    ) {
        self.database = database
        self.timelineEngine = TimelineEngine(timeZoneId: TimeZone.current.identifier)
        self.mutationCoordinator = ScheduleMutationCoordinator()
        self.backupService = ClassFlowBackupService()
        self.icsExporter = ICSExporter()
        self.icsImporter = ICSImporter()
        self.calendarService = calendarService
        self.calendarPlanner = CalendarSyncPlanner()
        self.notificationService = notificationService
        self.reminderCoordinator = reminderCoordinator
        self.widgetDataStore = widgetDataStore

        let payload = database.load()
        let devId = payload.syncDeviceId ?? ("dev_mac_" + UUID().uuidString.prefix(8).lowercased())
        let seq = payload.syncSequence ?? 0
        self.syncEngine = SyncEngine(deviceId: devId, deviceName: Host.current().localizedName ?? "Apple Silicon Mac", initialSequence: seq, initialPeerSequences: payload.syncPeerSequences ?? [:])

        load(startup: true)
        configureReminderBridge()
        setupDistributedObservers()
        if database.fileURL == LocalDatabase().fileURL { automationReceiver = MCPDesktopCommandReceiver(app: self) }
    }

    private var cancellationPreview: (token: String, deadline: ContinuousClock.Instant, plan: CalendarCancellationCleanup.Plan)?

    func executeAutomationTool(name: String, arguments: [String: Any]) async throws -> String {
        let before = try database.loadForAutomation()
        if name == "preview_calendar_cancellation_cleanup" || name == "apply_calendar_cancellation_cleanup" {
            let handlers = MCPToolHandlers(database: database, enablesAppIntegration: false)
            try MCPServer(handlers: handlers).validateEditingArguments(name: name, arguments: arguments)
            let clock = ContinuousClock()
            if name == "preview_calendar_cancellation_cleanup" {
                let remove = arguments["remove_redundant"] as? Bool ?? true
                let plan = CalendarCancellationCleanup.preview(events: before.calendarEvents, exceptions: before.exceptions,
                    courseScheduleIDs: Set(before.courses.flatMap { $0.schedules.map(\.id) }), removeRedundant: remove)
                let token = UUID().uuidString
                cancellationPreview = (token, clock.now.advanced(by: .seconds(600)), plan)
                let previous = Dictionary(before.calendarEvents.map { ($0.id, Set($0.excludedDates)) }, uniquingKeysWith: { first, _ in first })
                let removed = Dictionary(grouping: plan.removed, by: \.scheduleId)
                let series = plan.affectedSeries.map { event -> [String: Any] in
                    ["event_id": event.id.uuidString, "title": event.title,
                     "dates": Set(event.excludedDates).subtracting(previous[event.id] ?? []).union(removed[event.id, default: []].map(\.originalDate)).sorted()]
                }
                return try handlers.textJSON(["preview_token": token, "expires_in_seconds": 600, "series": series,
                    "migrated_dates": plan.migratedDates, "removed_records": plan.removed.count, "duplicate_records": plan.duplicateRecords,
                    "skipped_records": plan.skippedRecords, "skip_policy": "保留课程、非重复或无归属、日期无效及存在冲突的取消记录。"])
            }
            guard arguments["confirmed"] as? Bool == true, let pending = cancellationPreview,
                  arguments["preview_token"] as? String == pending.token, clock.now < pending.deadline else {
                throw handlers.automationError("需要用户确认及有效预览；请重新预览。")
            }
            cancellationPreview = nil
            if pending.plan.migratedDates > 0 || !pending.plan.removed.isEmpty {
                try await applyCalendarCancellationCleanup(pending.plan)
            }
            return try handlers.textJSON(["applied": true, "migrated_dates": pending.plan.migratedDates, "removed_records": pending.plan.removed.count])
        }
        if name == "trigger_cloud_sync" {
            guard let provider = createConfiguredStorageProvider() else {
                throw NSError(domain: "ClassFlowAutomation", code: 1, userInfo: [NSLocalizedDescriptionKey: "请先在 App 设置中配置云同步凭据。"])
            }
            let summary = try await executeCloudSync(storage: provider)
            return "云同步完成：推送 \(summary.uploadedOperationsCount) 项，拉取 \(summary.downloadedPeerOperationsCount) 项。"
        }
        let workspace = LocalDatabase(automationPayload: before)
        let handlers = MCPToolHandlers(database: workspace, enablesAppIntegration: false)
        let server = MCPServer(handlers: handlers)
        let result = try server.invokeTool(name: name, arguments: arguments)
        if name == "get_status", let status = await notificationService.diagnosticStatus(),
           var response = try JSONSerialization.jsonObject(with: Data(result.utf8)) as? [String: Any] {
            response["notification_status"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(status))
            return String(decoding: try JSONSerialization.data(withJSONObject: response, options: [.sortedKeys]), as: UTF8.self)
        }
        let reads: Set<String> = ["get_editing_context", "get_status", "query_timetable", "list_courses", "list_calendar_events", "list_tasks", "get_focus_statistics"]
        if reads.contains(name) || (["import_calendar_events", "batch_edit_items"].contains(name) && arguments["dry_run"] as? Bool == true) { return result }
        var after = workspace.load()
        recordAutomationChanges(before: before, after: after)
        after.syncDeviceId = syncEngine.deviceId
        after.syncSequence = syncEngine.latestSequence
        after.syncPeerSequences = syncEngine.peerSequenceSnapshot
        try database.save(after)
        load()
        if name == "switch_semester_or_week", let week = arguments["week"] as? Int { selectedWeek = week }
        let alertChanges: Set<String> = [
            "add_course", "update_course", "delete_course", "manage_course_schedule",
            "add_calendar_event", "update_calendar_event", "delete_calendar_event",
            "import_calendar_events", "batch_edit_items", "switch_semester_or_week",
            "add_task", "update_task", "complete_task", "delete_task",
            "start_focus_timer", "pause_focus_timer", "resume_focus_timer", "stop_focus_timer", "reset_focus_timer"
        ]
        if alertChanges.contains(name) { await scheduleNotifications() }
        let focusTools: Set<String> = ["start_focus_timer", "pause_focus_timer", "resume_focus_timer", "stop_focus_timer", "reset_focus_timer"]
        if focusTools.contains(name) {
            if name == "start_focus_timer" {
                isFloatingPillHiddenForSession = false
            }
            syncFloatingFocusPill()
            reminderCoordinator.restartMenuBarTicker()
        }
        if name == "open_app" {
            // Navigation must run in the main actor, with an acknowledgement to the caller.
            let tab = arguments["tab"] as? String ?? "timetable"
            if tab == "settings" {
                openSettingsWindow()
                return result
            } else {
                settings.selectedTab = ["timetable": "timetable", "courses": "timetable", "focus": "study", "calendar": "schedule"][tab] ?? tab
                if settings.selectedTab == "study" { settings.enableStudyModule = true }
            }
            save()
            bringMainWindowToFront()
        }
        return result
    }

    private func recordAutomationChanges(before: LocalDatabase.DatabasePayload, after: LocalDatabase.DatabasePayload) {
        func record<T: Encodable & Identifiable>(_ old: [T], _ new: [T], type: String) where T.ID == UUID {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let oldByID = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let newIDs = Set(new.map(\.id))
            for value in new {
                guard let data = try? encoder.encode(value) else { continue }
                let previous = oldByID[value.id]
                let previousData = previous.flatMap { try? encoder.encode($0) }
                if previousData != data {
                    _ = syncEngine.recordOperation(action: previous == nil ? "INSERT" : "UPDATE", entityType: type, entityId: value.id, payload: data)
                }
            }
            for value in old where !newIDs.contains(value.id) {
                _ = syncEngine.recordOperation(action: "DELETE", entityType: type, entityId: value.id)
            }
        }
        record(before.courses, after.courses, type: "course")
        record(before.semesters, after.semesters, type: "semester")
        record(before.exceptions, after.exceptions, type: "exception")
        record(before.calendarEvents, after.calendarEvents, type: "calendarEvent")
        record(before.pomodoroTasks, after.pomodoroTasks, type: "pomodoroTask")
        record(before.pomodoroRecords, after.pomodoroRecords, type: "pomodoroRecord")
    }

    private func setupDistributedObservers() {
        let dbObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("org.classflow.databaseDidChange"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.load()
            }
        }

        let cmdObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("org.classflow.commandTriggered"),
            object: nil,
            queue: .main
        ) { [weak self] notif in
            guard let urlStr = notif.userInfo?["url"] as? String, let url = URL(string: urlStr) else { return }
            Task { @MainActor [weak self] in
                self?.handleDeepLink(url)
            }
        }
        distributedObservers = [dbObserver, cmdObserver]
    }

    @ObservationIgnored private let databaseWriter = CoalescingDatabaseWriter()

    public func load(startup: Bool = false) {
        if !startup {
            flushPendingSaves()
        }
        let previousSemesterId = currentSemesterId
        let payload = database.load()
        self.semesters = payload.semesters
        self.courses = payload.courses
        self.exceptions = payload.exceptions
        self.settings = payload.settings
        self.calendarMappings = payload.calendarMappings
        self.timetableProfiles = payload.timetableProfiles
        self.activeProfileId = payload.activeProfileId ?? timetableProfiles.first?.id
        self.focusSession = payload.focusSession
        if let session = payload.focusSession { self.activePomodoroTaskId = session.taskId }
        self.pomodoroTasks = payload.pomodoroTasks
        self.pomodoroRecords = payload.pomodoroRecords
        self.calendarEvents = payload.calendarEvents
        self.calendarImportReceipts = payload.calendarImportReceipts
        self.tombstones = SyncEngine.garbageCollectTombstones(payload.tombstones)

        for idx in self.semesters.indices {
            if self.semesters[idx].sections.isEmpty {
                self.semesters[idx].sections = timetableProfiles.first?.sections ?? Semester.standardDefaultSections
            }
        }
        if activePomodoroTaskId == nil {
            activePomodoroTaskId = pomodoroTasks.first(where: { !$0.isCompleted })?.id
        }

        if let current = semesters.first(where: { $0.isCurrent }) ?? semesters.first {
            self.currentSemesterId = current.id
            if previousSemesterId != current.id { self.selectedWeek = calculateCurrentWeek(for: current) }
        }
        let domainFP = computeScheduleDomainFingerprint()
        lastScheduleDomainFingerprint = domainFP
        lastWidgetScheduleFingerprint = domainFP
        updateWidgetData()
        refreshMenuBarCountdown()

        if startup && settings.syncOnStartup {
            if let provider = createConfiguredStorageProvider() {
                Task { [weak self] in
                    guard let self = self else { return }
                    _ = try? await self.executeCloudSync(storage: provider)
                }
            }
        }
        if startup { restartAutoSyncTimer() }
    }

    @ObservationIgnored private var lastWidgetContentPayload: WidgetTimelinePayload? = nil
    @ObservationIgnored private var lastScheduleDomainFingerprint: Int? = nil
    @ObservationIgnored private var lastWidgetScheduleFingerprint: Int? = nil
    @ObservationIgnored private var lastScheduledNotificationFingerprint: Int? = nil
    @ObservationIgnored private var debouncedNotificationTask: Task<Void, Never>? = nil
    @ObservationIgnored private var notifiedFocusSessionIds: Set<UUID> = []
    @ObservationIgnored private var lastMenuBarTickerEnabled: Bool? = nil
    @ObservationIgnored private var windowVisibilityObservers: [NSObjectProtocol] = []

    private func computeScheduleDomainFingerprint() -> Int {
        var hasher = Hasher()
        hasher.combine(currentSemesterId)
        hasher.combine(settings.showNonCurrentWeekCourses)
        hasher.combine(semesters.count)
        for s in semesters {
            hasher.combine(s.id); hasher.combine(s.name); hasher.combine(s.startDate); hasher.combine(s.totalWeeks); hasher.combine(s.sections)
        }
        hasher.combine(courses)
        hasher.combine(exceptions)
        hasher.combine(calendarEvents)
        return hasher.finalize()
    }

    public func save() {
        for idx in self.semesters.indices {
            if self.semesters[idx].sections.isEmpty {
                self.semesters[idx].sections = timetableProfiles.first?.sections ?? Semester.standardDefaultSections
            }
        }
        let domainFP = computeScheduleDomainFingerprint()
        let scheduleChanged = (domainFP != lastScheduleDomainFingerprint)
        if scheduleChanged {
            lastScheduleDomainFingerprint = domainFP
            invalidateOccurrencesCache()
        }
        self.tombstones = SyncEngine.garbageCollectTombstones(tombstones)
        let payload = LocalDatabase.DatabasePayload(
            semesters: semesters,
            courses: courses,
            exceptions: exceptions,
            settings: settings,
            calendarMappings: calendarMappings,
            timetableProfiles: timetableProfiles,
            activeProfileId: activeProfileId,
            pomodoroTasks: pomodoroTasks,
            pomodoroRecords: pomodoroRecords,
            calendarEvents: calendarEvents,
            tombstones: tombstones,
            syncDeviceId: syncEngine.deviceId,
            syncSequence: syncEngine.latestSequence,
            syncPeerSequences: syncEngine.peerSequenceSnapshot,
            focusSession: focusSession,
            calendarImportReceipts: calendarImportReceipts
        )
        if Bundle.main.bundleIdentifier != nil && !database.isInMemoryWorkspace {
            databaseWriter.enqueue(payload, to: database)
        } else {
            do {
                try database.save(payload)
            } catch {
                print("[AppState] Error saving database: \(error)")
            }
        }
        if scheduleChanged || lastWidgetScheduleFingerprint != domainFP {
            lastWidgetScheduleFingerprint = domainFP
            updateWidgetData()
        }
        refreshMenuBarCountdown()
        let tickerEnabled = settings.enableMenuBarExtra && settings.showMenuBarCountdown
        if lastMenuBarTickerEnabled != nil && lastMenuBarTickerEnabled != tickerEnabled {
            reminderCoordinator.restartMenuBarTicker()
        }
        lastMenuBarTickerEnabled = tickerEnabled
        scheduleNotificationsIfNeeded(for: payload)
    }

    /// Computes a fast fingerprint of all fields that can alter scheduled notifications so
    /// pure visual/UI setting changes (theme, opacity, wallpaper, etc.) skip expensive `usernoted` IPC.
    private func notificationFingerprint(for payload: LocalDatabase.DatabasePayload) -> Int {
        var hasher = Hasher()
        hasher.combine(currentSemesterId)
        hasher.combine(payload.semesters.count)
        for s in payload.semesters {
            hasher.combine(s.id); hasher.combine(s.startDate); hasher.combine(s.totalWeeks); hasher.combine(s.sections)
        }
        hasher.combine(payload.courses)
        hasher.combine(payload.exceptions)
        hasher.combine(payload.calendarEvents)
        hasher.combine(payload.pomodoroTasks.count)
        for t in payload.pomodoroTasks {
            hasher.combine(t.id); hasher.combine(t.title); hasher.combine(t.isCompleted); hasher.combine(t.dueDate)
        }
        let s = payload.settings
        hasher.combine(s.enableClassAlerts)
        hasher.combine(s.classAlertMinutes)
        hasher.combine(s.enableClassStartAlert)
        hasher.combine(s.enableCalendarAlerts)
        hasher.combine(s.defaultCalendarAlertMinutes)
        hasher.combine(s.allDayAlertHour)
        hasher.combine(s.allDayAlertMinute)
        hasher.combine(s.enableTaskDueAlerts)
        hasher.combine(s.taskAlertMinutes)
        hasher.combine(s.enableDailyBriefing)
        hasher.combine(s.dailyBriefingHour)
        hasher.combine(s.dailyBriefingMinute)
        hasher.combine(s.notificationSoundName)
        hasher.combine(s.enableTimeSensitiveAlerts)
        hasher.combine(s.enableFloatingReminderHUD)
        hasher.combine(payload.focusSession?.id)
        hasher.combine(payload.focusSession?.mode)
        hasher.combine(payload.focusSession?.durationMinutes)
        hasher.combine(payload.focusSession?.startedAt)
        hasher.combine(payload.focusSession?.accumulatedSeconds)
        hasher.combine(payload.focusSession?.pausedAt)
        return hasher.finalize()
    }

    private func scheduleNotificationsIfNeeded(for payload: LocalDatabase.DatabasePayload) {
        let fp = notificationFingerprint(for: payload)
        guard fp != lastScheduledNotificationFingerprint else { return }
        lastScheduledNotificationFingerprint = fp
        debouncedNotificationTask?.cancel()
        debouncedNotificationTask = Task { @MainActor [weak self] in
            // Coalesce rapid sequential saves (e.g. toggling multiple settings or batch UI edits)
            try? await Task.sleep(for: .milliseconds(200), tolerance: .milliseconds(50))
            guard !Task.isCancelled else { return }
            await self?.scheduleNotifications()
        }
    }

    // MARK: - BYOC Cloud Synchronization

    private func requeueLocalSyncEdits<T: Codable & Equatable & Identifiable>(baseline: [T], local: [T], merged: [T], type: String) where T.ID == UUID {
        let before = Dictionary(baseline.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let currentIDs = Set(local.map(\.id))
        for item in local where before[item.id] != item {
            if let final = merged.first(where: { $0.id == item.id }), let data = try? JSONEncoder().encode(final) {
                _ = syncEngine.recordOperation(action: before[item.id] == nil ? "INSERT" : "UPDATE", entityType: type, entityId: item.id, payload: data)
            }
        }
        for old in baseline where !currentIDs.contains(old.id) {
            _ = syncEngine.recordOperation(action: "DELETE", entityType: type, entityId: old.id)
        }
    }

    private var cloudSyncInProgress = false

    public func flushPendingSaves() {
        databaseWriter.flushSync()
    }

    public func executeCloudSync(storage: StorageProvider) async throws -> SyncEngine.SyncSummary {
        guard !cloudSyncInProgress else { throw NSError(domain: "ClassFlowSync", code: 409, userInfo: [NSLocalizedDescriptionKey: "云同步正在进行，请稍后重试。"] ) }
        cloudSyncInProgress = true
        defer { cloudSyncInProgress = false }
        flushPendingSaves()
        syncEngine.queueInitialDataIfNeeded(
            courses: courses,
            exceptions: exceptions,
            semesters: semesters,
            calendarEvents: calendarEvents,
            pomodoroTasks: pomodoroTasks,
            pomodoroRecords: pomodoroRecords,
            timetableProfiles: timetableProfiles
        )
        let baseline = try database.loadForAutomation()
        var localCourses = courses
        var localExceptions = exceptions
        var localSemesters = semesters
        var localCalendarEvents = calendarEvents
        var localPomodoroTasks = pomodoroTasks
        var localPomodoroRecords = pomodoroRecords
        var localProfiles = timetableProfiles
        var localTombstones = tombstones

        let summary = try await syncEngine.executeSync(
            storage: storage,
            courses: &localCourses,
            exceptions: &localExceptions,
            semesters: &localSemesters,
            calendarEvents: &localCalendarEvents,
            pomodoroTasks: &localPomodoroTasks,
            pomodoroRecords: &localPomodoroRecords,
            timetableProfiles: &localProfiles,
            tombstones: &localTombstones
        )
        // Network awaits allow UI/MCP edits on the main actor. Rebase those edits before saving.
        localCourses = try LocalSyncRebase.merge(baseline: baseline.courses, local: courses, remote: localCourses)
        localExceptions = try LocalSyncRebase.merge(baseline: baseline.exceptions, local: exceptions, remote: localExceptions)
        localSemesters = try LocalSyncRebase.merge(baseline: baseline.semesters, local: semesters, remote: localSemesters)
        localCalendarEvents = try LocalSyncRebase.merge(baseline: baseline.calendarEvents, local: calendarEvents, remote: localCalendarEvents)
        let exclusionSources = Dictionary(calendarEvents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        localCalendarEvents = localCalendarEvents.map { event in exclusionSources[event.id].map { event.preservingExclusions(from: $0) } ?? event }
        localPomodoroTasks = try LocalSyncRebase.merge(baseline: baseline.pomodoroTasks, local: pomodoroTasks, remote: localPomodoroTasks)
        localPomodoroRecords = try LocalSyncRebase.merge(baseline: baseline.pomodoroRecords, local: pomodoroRecords, remote: localPomodoroRecords)
        localProfiles = try LocalSyncRebase.merge(baseline: baseline.timetableProfiles, local: timetableProfiles, remote: localProfiles)
        // Requeue only concurrent local edits, carrying the merged record so peer fields survive.
        requeueLocalSyncEdits(baseline: baseline.courses, local: courses, merged: localCourses, type: "course")
        requeueLocalSyncEdits(baseline: baseline.exceptions, local: exceptions, merged: localExceptions, type: "exception")
        requeueLocalSyncEdits(baseline: baseline.semesters, local: semesters, merged: localSemesters, type: "semester")
        requeueLocalSyncEdits(baseline: baseline.calendarEvents, local: calendarEvents, merged: localCalendarEvents, type: "calendarEvent")
        requeueLocalSyncEdits(baseline: baseline.pomodoroTasks, local: pomodoroTasks, merged: localPomodoroTasks, type: "pomodoroTask")
        requeueLocalSyncEdits(baseline: baseline.pomodoroRecords, local: pomodoroRecords, merged: localPomodoroRecords, type: "pomodoroRecord")
        requeueLocalSyncEdits(baseline: baseline.timetableProfiles, local: timetableProfiles, merged: localProfiles, type: "timetableProfile")
        localTombstones += tombstones.filter { local in !localTombstones.contains(where: { $0.entityId == local.entityId && $0.deletedAt == local.deletedAt }) }
        self.courses = localCourses
        self.exceptions = localExceptions
        self.semesters = localSemesters
        self.calendarEvents = localCalendarEvents
        self.pomodoroTasks = localPomodoroTasks
        self.pomodoroRecords = localPomodoroRecords
        self.timetableProfiles = localProfiles
        self.tombstones = localTombstones
        if let current = semesters.first(where: { $0.id == currentSemesterId })
            ?? semesters.first(where: { $0.isCurrent })
            ?? semesters.first {
            self.currentSemesterId = current.id
            self.selectedWeek = min(max(1, selectedWeek), max(1, current.totalWeeks))
        }
        save()
        return summary
    }

    public func executeForceCloudPull(storage: StorageProvider) async throws -> SyncEngine.SyncSummary {
        guard !cloudSyncInProgress else { throw NSError(domain: "ClassFlowSync", code: 409, userInfo: [NSLocalizedDescriptionKey: "云同步正在进行，请稍后重试。"] ) }
        cloudSyncInProgress = true
        defer { cloudSyncInProgress = false }
        var localCourses = courses
        var localExceptions = exceptions
        var localSemesters = semesters
        var localCalendarEvents = calendarEvents
        var localPomodoroTasks = pomodoroTasks
        var localPomodoroRecords = pomodoroRecords
        var localProfiles = timetableProfiles
        var localTombstones = tombstones

        let summary = try await syncEngine.executeForcePull(
            storage: storage,
            courses: &localCourses,
            exceptions: &localExceptions,
            semesters: &localSemesters,
            calendarEvents: &localCalendarEvents,
            pomodoroTasks: &localPomodoroTasks,
            pomodoroRecords: &localPomodoroRecords,
            timetableProfiles: &localProfiles,
            tombstones: &localTombstones
        )
        self.courses = SyncEngine.consolidateCourses(localCourses)
        self.exceptions = localExceptions
        self.semesters = localSemesters
        self.calendarEvents = localCalendarEvents
        self.pomodoroTasks = localPomodoroTasks
        self.pomodoroRecords = localPomodoroRecords
        self.timetableProfiles = localProfiles
        self.tombstones = localTombstones
        if let current = semesters.first(where: { $0.id == currentSemesterId })
            ?? semesters.first(where: { $0.isCurrent })
            ?? semesters.first {
            self.currentSemesterId = current.id
            self.selectedWeek = min(max(1, selectedWeek), max(1, current.totalWeeks))
        }
        save()
        return summary
    }

    public func createConfiguredStorageProvider() -> (any StorageProvider)? {
        let providerType = CloudSettings.defaults.string(forKey: "sync_provider_type") ?? "webdav"
        if providerType == "webdav" {
            guard let url = CloudSettings.defaults.string(forKey: "webdav_url"), !url.isEmpty,
                  let user = CloudSettings.defaults.string(forKey: "webdav_user"), !user.isEmpty,
                  let pwd = CloudSettings.secret("webdav_pwd"), !pwd.isEmpty else {
                return nil
            }
            let prefix = CloudSettings.defaults.string(forKey: "webdav_path_prefix") ?? "ClassFlow/"
            let config = WebDAVStorageProvider.Configuration(
                serverURL: url,
                username: user,
                password: pwd,
                pathPrefix: prefix.isEmpty ? "ClassFlow/" : prefix
            )
            return WebDAVStorageProvider(config: config)
        } else {
            guard let ak = CloudSettings.secret("s3_access_key"), !ak.isEmpty,
                  let sk = CloudSettings.secret("s3_secret_key"), !sk.isEmpty,
                  let endpoint = CloudSettings.defaults.string(forKey: "s3_endpoint"), !endpoint.isEmpty,
                  let bucket = CloudSettings.defaults.string(forKey: "s3_bucket"), !bucket.isEmpty else {
                return nil
            }
            let region = CloudSettings.defaults.string(forKey: "s3_region") ?? ""
            let prefix = CloudSettings.defaults.string(forKey: "s3_path_prefix") ?? "classflow-sync/"
            let config = S3StorageProvider.Configuration(
                endpoint: endpoint,
                region: region,
                bucket: bucket,
                accessKey: ak,
                secretKey: sk,
                pathPrefix: prefix.isEmpty ? "classflow-sync/" : prefix
            )
            return S3StorageProvider(config: config)
        }
    }

    public func restartAutoSyncTimer() {
        autoSyncTask?.cancel()
        autoSyncTask = nil

        let intervalStr = settings.autoSyncInterval
        let seconds: Double
        switch intervalStr {
        case "15m": seconds = 15 * 60
        case "30m": seconds = 30 * 60
        case "1h": seconds = 60 * 60
        case "2h": seconds = 120 * 60
        case "6h": seconds = 360 * 60
        default: return
        }

        autoSyncTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(min(60.0, seconds * 0.05)))
                guard !Task.isCancelled, let self = self else { break }
                if let provider = self.createConfiguredStorageProvider() {
                    _ = try? await self.executeCloudSync(storage: provider)
                }
            }
        }
    }

    // MARK: - Pomodoro ToDo Management (番茄ToDo)

    public var currentSemesterPomodoroTasks: [PomodoroTask] {
        guard let current = currentSemester else { return [] }
        let defaultSemId = semesters.first?.id
        return pomodoroTasks.filter {
            $0.semesterId == current.id || ($0.semesterId == nil && current.id == defaultSemId)
        }
    }

    public func addPomodoroTask(_ task: PomodoroTask, setAsActive: Bool = true) {
        var t = task
        if t.semesterId == nil {
            t.semesterId = currentSemester?.id
        }
        pomodoroTasks.insert(t, at: 0)
        if setAsActive || activePomodoroTaskId == nil {
            activePomodoroTaskId = t.id
        }
        if let data = try? JSONEncoder().encode(t) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "pomodoroTask", entityId: t.id, payload: data)
        }
        save()
    }

    public func startFocusForCourse(_ item: TimelineItem) {
        selectedOccurrence = nil
        let targetTasks = currentSemesterPomodoroTasks
        if let existing = targetTasks.first(where: { !$0.isCompleted && ($0.courseName == item.title || $0.courseId == item.courseId) }) {
            activePomodoroTaskId = existing.id
        } else {
            let newTask = PomodoroTask(
                semesterId: currentSemester?.id,
                title: "\(item.title) 课前预习与复习",
                courseId: item.courseId,
                courseName: item.title,
                estimatedPomodoros: 2,
                priority: .medium
            )
            addPomodoroTask(newTask, setAsActive: true)
        }
        settings.selectedTab = "study"
    }

    public func startFocusForTask(_ task: PomodoroTask) {
        activePomodoroTaskId = task.id
        settings.selectedTab = "study"
    }

    public static func focusCompletionNotificationId(for sessionId: UUID) -> String {
        "classflow_focus_complete_\(sessionId.uuidString)"
    }

    public func startFocusSession(
        taskId: UUID?,
        title: String,
        mode: FocusMode,
        durationMinutes: Int,
        courseId: UUID?,
        courseName: String?
    ) {
        let safeDuration = max(1, min(360, durationMinutes))
        isFloatingPillHiddenForSession = false
        focusSession = FocusSession(
            taskId: taskId,
            title: title,
            mode: mode,
            durationMinutes: safeDuration,
            startedAt: Date(),
            courseId: courseId,
            courseName: courseName
        )
        save()
        syncFloatingFocusPill()
        reminderCoordinator.restartMenuBarTicker()
    }

    public func cancelActiveFocusSession() {
        let activeId = focusSession?.id
        focusSession = nil
        isFloatingPillHiddenForSession = false
        if let activeId {
            let notifId = Self.focusCompletionNotificationId(for: activeId)
            Task { [weak self] in
                await self?.notificationService.cancelNotifications(withIdentifiers: [notifId])
            }
        }
        save()
        syncFloatingFocusPill()
        reminderCoordinator.restartMenuBarTicker()
    }

    public func finishFocusSession(now: Date = Date()) throws {
        guard let session = focusSession else { return }
        let finishedSessionId = session.id
        let elapsedSeconds = session.elapsedSeconds(at: now)
        let elapsedMinutes = elapsedSeconds / 60
        let reachedPomodoroTarget = session.mode == .pomodoro && elapsedSeconds >= max(1, session.durationMinutes * 60 - 2)
        let recordedMinutes = reachedPomodoroTarget ? max(1, session.durationMinutes) : elapsedMinutes

        focusSession = nil
        isFloatingPillHiddenForSession = false

        let notifId = Self.focusCompletionNotificationId(for: finishedSessionId)
        Task { [weak self] in
            await self?.notificationService.cancelNotifications(withIdentifiers: [notifId])
        }

        if recordedMinutes >= 1 {
            let record = PomodoroRecord(
                taskId: session.taskId,
                taskTitle: session.title,
                courseName: session.courseName,
                focusMode: session.mode == .countUp ? .countUp : .pomodoro,
                durationMinutes: recordedMinutes,
                completedAt: now,
                tag: "日常自习"
            )
            pomodoroRecords.insert(record, at: 0)
            if let data = try? JSONEncoder().encode(record) {
                _ = syncEngine.recordOperation(action: "INSERT", entityType: "pomodoroRecord", entityId: record.id, payload: data)
            }

            if let tId = session.taskId, let idx = pomodoroTasks.firstIndex(where: { $0.id == tId }) {
                pomodoroTasks[idx].totalFocusMinutes += recordedMinutes
                if session.mode == .pomodoro {
                    pomodoroTasks[idx].completedPomodoros += 1
                    if pomodoroTasks[idx].completedPomodoros >= pomodoroTasks[idx].estimatedPomodoros && !pomodoroTasks[idx].isCompleted {
                        pomodoroTasks[idx].isCompleted = true
                        pomodoroTasks[idx].completedAt = now
                    }
                }
                if let tData = try? JSONEncoder().encode(pomodoroTasks[idx]) {
                    _ = syncEngine.recordOperation(action: "UPDATE", entityType: "pomodoroTask", entityId: tId, payload: tData)
                }
            }
        }

        save()
        syncFloatingFocusPill()
        reminderCoordinator.restartMenuBarTicker()
    }

    /// Toggles pause/resume for the active focus session from any entry point (Study page, Menu Bar, or Floating Pill).
    public func toggleFocusPause(now: Date = Date()) {
        guard var session = focusSession else { return }
        if session.pausedAt == nil {
            session.pausedAt = now
        } else {
            session.accumulatedSeconds = session.elapsedSeconds(at: now)
            session.startedAt = now
            session.pausedAt = nil
        }
        focusSession = session
        save()
        syncFloatingFocusPill()
        reminderCoordinator.restartMenuBarTicker()
    }

    /// Toggles persisted visibility preference for the compact draggable desktop focus pill.
    public func setFloatingFocusPillVisible(_ visible: Bool) {
        let changed = (settings.enableFloatingFocusPill != visible)
        settings.enableFloatingFocusPill = visible
        isFloatingPillHiddenForSession = false
        if changed {
            save()
        }
        syncFloatingFocusPill()
    }

    /// Temporarily hides the desktop focus pill for the current session only, without forgetting the user's saved toggle preference.
    public func hideFloatingFocusPillForCurrentSession() {
        isFloatingPillHiddenForSession = true
        syncFloatingFocusPill()
    }

    /// Synchronizes the floating desktop focus pill with the current active session.
    public func syncFloatingFocusPill() {
        let targetMins = focusSession?.taskId.flatMap { id in
            pomodoroTasks.first(where: { $0.id == id })?.effectiveTargetMinutes
        }
        FocusFloatingHUDController.shared.sync(
            session: focusSession,
            targetMinutes: targetMins,
            enabled: settings.enableFloatingFocusPill && !isFloatingPillHiddenForSession
        )
    }

    /// Completes and saves the active focus session (works even when the Study tab or main window is closed)
    /// and notifies the user with sound and a single completion alert (never duplicating across HUD & OS banners).
    public func completeActiveFocusSessionAndNotify(now: Date = Date()) {
        guard let session = focusSession else { return }
        if notifiedFocusSessionIds.count > 64 {
            notifiedFocusSessionIds.removeAll(keepingCapacity: true)
        }
        guard notifiedFocusSessionIds.insert(session.id).inserted else { return }

        let elapsedSecs = session.elapsedSeconds(at: now)
        let reachedTarget = session.mode == .pomodoro && elapsedSecs >= max(1, session.durationMinutes * 60 - 2)
        let elapsedMins = reachedTarget ? max(1, session.durationMinutes) : (elapsedSecs / 60)
        let title = session.title
        do {
            try finishFocusSession(now: now)
        } catch {
            importErrorMessage = "保存专注记录失败：\(error.localizedDescription)"
            return
        }
        refreshMenuBarCountdown(now: now)

        let subtitleText = elapsedMins >= 1
            ? "本次专注 \(elapsedMins) 分钟"
            : "本次专注 \(elapsedSecs) 秒（不足 1 分钟未计入统计）"
        let completionReminder = ScheduledReminder(
            id: Self.focusCompletionNotificationId(for: session.id),
            category: .focusComplete,
            title: "专注完成：\(title)",
            subtitle: subtitleText,
            body: "已完成本次专注目标，站起来活动一下、喝口水吧。",
            fireDate: now,
            eventStartDate: now,
            startTimeText: nil,
            location: nil,
            colorHex: ReminderCategory.focusComplete.defaultAccentHex,
            targetTab: "study",
            sourceId: session.taskId?.uuidString,
            isStartAlert: true,
            allowsSnooze: false
        )
        if settings.enableFloatingReminderHUD {
            reminderCoordinator.presentImmediate(completionReminder, soundName: settings.notificationSoundName)
        } else {
            let soundName = settings.notificationSoundName
            let timeSensitive = settings.enableTimeSensitiveAlerts
            Task { @MainActor [weak self] in
                guard let self else { return }
                let delivered = await self.notificationService.deliverImmediateReminder(
                    completionReminder,
                    soundName: soundName,
                    timeSensitive: timeSensitive
                )
                if !delivered {
                    ReminderSoundOption.resolved(from: soundName).playPreview()
                }
            }
        }
    }

    public func updatePomodoroTask(_ task: PomodoroTask) {
        if let idx = pomodoroTasks.firstIndex(where: { $0.id == task.id }) {
            pomodoroTasks[idx] = task
            if let data = try? JSONEncoder().encode(task) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "pomodoroTask", entityId: task.id, payload: data)
            }
            save()
        }
    }

    public func toggleTaskCompletion(id: UUID) {
        if let idx = pomodoroTasks.firstIndex(where: { $0.id == id }) {
            pomodoroTasks[idx].isCompleted.toggle()
            pomodoroTasks[idx].completedAt = pomodoroTasks[idx].isCompleted ? Date() : nil
            if pomodoroTasks[idx].isCompleted, let semester = semesters.first(where: { $0.id == pomodoroTasks[idx].semesterId }) ?? currentSemester,
               let next = TaskRecurrence.next(after: pomodoroTasks[idx], semester: semester), !pomodoroTasks.contains(where: { $0.id == next.id }) {
                pomodoroTasks.append(next)
                if let data = try? JSONEncoder().encode(next) { _ = syncEngine.recordOperation(action: "INSERT", entityType: "pomodoroTask", entityId: next.id, payload: data) }
            }
            if let data = try? JSONEncoder().encode(pomodoroTasks[idx]) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "pomodoroTask", entityId: id, payload: data)
            }
            save()
        }
    }

    public func deletePomodoroTask(id: UUID) {
        pomodoroTasks.removeAll(where: { $0.id == id })
        if activePomodoroTaskId == id {
            activePomodoroTaskId = pomodoroTasks.first(where: { !$0.isCompleted })?.id
        }
        if focusSession?.taskId == id {
            focusSession?.taskId = nil
        }
        tombstones.append(SyncTombstone(entityId: id.uuidString, entityType: "pomodoroTask"))
        _ = syncEngine.recordOperation(action: "DELETE", entityType: "pomodoroTask", entityId: id)
        save()
    }

    public func recordCompletedPomodoro(
        taskId: UUID?,
        taskTitle: String,
        courseName: String?,
        focusMode: FocusMode,
        durationMinutes: Int,
        tag: String = "日常自习"
    ) {
        let record = PomodoroRecord(
            taskId: taskId,
            taskTitle: taskTitle,
            courseName: courseName,
            focusMode: focusMode,
            durationMinutes: durationMinutes,
            completedAt: Date(),
            tag: tag
        )
        pomodoroRecords.insert(record, at: 0)
        if let data = try? JSONEncoder().encode(record) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "pomodoroRecord", entityId: record.id, payload: data)
        }

        if let tId = taskId, let idx = pomodoroTasks.firstIndex(where: { $0.id == tId }) {
            pomodoroTasks[idx].completedPomodoros += 1
            pomodoroTasks[idx].totalFocusMinutes += durationMinutes
            if pomodoroTasks[idx].completedPomodoros >= pomodoroTasks[idx].estimatedPomodoros && !pomodoroTasks[idx].isCompleted {
                pomodoroTasks[idx].isCompleted = true
                pomodoroTasks[idx].completedAt = Date()
            }
            if let tData = try? JSONEncoder().encode(pomodoroTasks[idx]) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "pomodoroTask", entityId: tId, payload: tData)
            }
        }
        save()
    }

    public func clearPomodoroRecords() {
        for record in pomodoroRecords {
            tombstones.append(SyncTombstone(entityId: record.id.uuidString, entityType: "pomodoroRecord"))
            _ = syncEngine.recordOperation(action: "DELETE", entityType: "pomodoroRecord", entityId: record.id)
        }
        pomodoroRecords.removeAll()
        save()
    }

    // MARK: - Timetable Profile Management (Images 1 & 2)

    public func selectTimetableProfile(id: UUID) {
        guard let profile = timetableProfiles.first(where: { $0.id == id }) else { return }
        self.activeProfileId = id
        if let currentSem = currentSemester {
            updateSectionTimes(semesterId: currentSem.id, sections: profile.sections)
        }
        save()
    }

    public func saveTimetableProfile(_ profile: TimetableProfile) {
        if let idx = timetableProfiles.firstIndex(where: { $0.id == profile.id }) {
            timetableProfiles[idx] = profile
        } else {
            timetableProfiles.append(profile)
        }
        if activeProfileId == profile.id || activeProfileId == nil {
            activeProfileId = profile.id
            if let currentSem = currentSemester {
                updateSectionTimes(semesterId: currentSem.id, sections: profile.sections)
            }
        }
        save()
    }

    public func deleteTimetableProfile(id: UUID) {
        guard timetableProfiles.count > 1 else { return }
        timetableProfiles.removeAll(where: { $0.id == id })
        if activeProfileId == id {
            activeProfileId = timetableProfiles.first?.id
            if let first = timetableProfiles.first, let currentSem = currentSemester {
                updateSectionTimes(semesterId: currentSem.id, sections: first.sections)
            }
        }
        save()
    }

    // MARK: - Computed Properties

    public var currentSemester: Semester? {
        guard let id = currentSemesterId else {
            if var first = semesters.first {
                if first.sections.isEmpty {
                    first.sections = timetableProfiles.first?.sections ?? Semester.standardDefaultSections
                }
                return first
            }
            return nil
        }
        if var sem = semesters.first(where: { $0.id == id }) ?? semesters.first {
            if sem.sections.isEmpty {
                sem.sections = timetableProfiles.first?.sections ?? Semester.standardDefaultSections
            }
            return sem
        }
        return nil
    }

    public var calculatedCurrentWeek: Int {
        guard let current = currentSemester else { return 1 }
        return calculateCurrentWeek(for: current)
    }

    public var isViewingCurrentWeek: Bool {
        selectedWeek == calculatedCurrentWeek
    }

    // MARK: - Performance Optimized Caching & Reusable Formatters

    private static let isoDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .autoupdatingCurrent
        return df
    }()

    private static let hhmmFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .autoupdatingCurrent
        return df
    }()

    private static let isoDateTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .autoupdatingCurrent
        return df
    }()

    public nonisolated static func normalizeFrequency(_ freq: String?) -> String {
        guard let freq = freq?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !freq.isEmpty else {
            return "none"
        }
        if freq.contains("none") || freq.contains("不重复") || freq.contains("一次性") {
            return "none"
        } else if freq.contains("workday") || freq.contains("工作日") {
            return "workdays"
        } else if freq.contains("weekend") || freq.contains("周末") {
            return "weekends"
        } else if freq.contains("daily") || freq.contains("每天") || freq == "日" {
            return "daily"
        } else if freq.contains("biweekly") || freq.contains("双周") || freq.contains("隔周") {
            return "biweekly"
        } else if freq.contains("customdays") || freq.contains("自定义每周某几天") {
            return "customDays"
        } else if freq.contains("customweeks") || freq.contains("自定义周数") || freq.contains("周次") {
            return "customWeeks"
        } else if freq.contains("weekly") || freq.contains("每周") || freq == "周" {
            return "weekly"
        } else if freq.contains("monthly") || freq.contains("每月") || freq == "月" {
            return "monthly"
        }
        return "none"
    }

    @ObservationIgnored private var _cachedOccurrences: [TimelineItem]? = nil
    @ObservationIgnored private var _cachedWeekDates: [String]? = nil
    @ObservationIgnored private var _cachedDatesWeekNumber: Int? = nil
    @ObservationIgnored private var _cachedDatesSemesterId: UUID? = nil
    @ObservationIgnored private var _cachedWeekNumber: Int? = nil
    @ObservationIgnored private var _cachedSemesterId: UUID? = nil
    @ObservationIgnored private var _cachedDataVersion: Int = -1
    @ObservationIgnored private var _cachedShowNonCurrent: Bool = true
    @ObservationIgnored private var _cachedMenuBarSnapshot: MenuBarScheduleSnapshot? = nil
    @ObservationIgnored private var _cachedMenuBarDataVersion: Int = -1
    @ObservationIgnored private var _cachedMenuBarSemesterId: UUID? = nil
    @ObservationIgnored private var _cachedMenuBarMinuteBucket: Int = Int.min
    @ObservationIgnored private var _cachedMenuBarTimeZoneId: String = ""

    /// Updates the menu bar status string out-of-band so `MenuBarExtra.label` stays pure and side-effect free.
    /// Live focus sessions take priority over schedule countdowns so elapsed/remaining time stays visible anywhere.
    public func refreshMenuBarCountdown(now: Date = Date()) {
        if let session = focusSession {
            if session.isCompleted(at: now) {
                completeActiveFocusSessionAndNotify(now: now)
                return
            }
            let focusLabel = session.menuBarStatusText(at: now)
            if menuBarCountdownText != focusLabel {
                menuBarCountdownText = focusLabel
            }
            return
        }

        let nextText: String? = settings.showMenuBarCountdown
            ? MenuBarTimelinePolicy.statusBarCountdownText(snapshot: menuBarSnapshot(at: now), now: now)
            : nil
        if menuBarCountdownText != nextText {
            menuBarCountdownText = nextText
        }
    }

    public func invalidateOccurrencesCache() {
        dataVersion += 1
        _cachedOccurrences = nil
        _cachedWeekDates = nil
        _cachedDatesWeekNumber = nil
        _cachedDatesSemesterId = nil
        _cachedWeekNumber = nil
        _cachedSemesterId = nil
        _cachedMenuBarSnapshot = nil
    }

    /// Returns today's menu bar timeline snapshot cached at minute granularity and invalidated on data edits.
    public func menuBarSnapshot(at now: Date) -> MenuBarScheduleSnapshot {
        let minuteBucket = Int(floor(now.timeIntervalSince1970 / 60.0))
        let tzId = TimeZone.current.identifier
        let semId = currentSemester?.id
        if let cached = _cachedMenuBarSnapshot,
           _cachedMenuBarDataVersion == dataVersion,
           _cachedMenuBarSemesterId == semId,
           _cachedMenuBarMinuteBucket == minuteBucket,
           _cachedMenuBarTimeZoneId == tzId {
            return cached
        }
        let snapshot = MenuBarTimelinePolicy.build(
            semester: currentSemester,
            courses: courses,
            events: calendarEvents,
            exceptions: exceptions,
            allSemesters: semesters,
            now: now
        )
        _cachedMenuBarSnapshot = snapshot
        _cachedMenuBarDataVersion = dataVersion
        _cachedMenuBarSemesterId = semId
        _cachedMenuBarMinuteBucket = minuteBucket
        _cachedMenuBarTimeZoneId = tzId
        return snapshot
    }

    public var currentWeekDates: [String] {
        guard let current = currentSemester else { return [] }
        if let cached = _cachedWeekDates, _cachedDatesWeekNumber == selectedWeek, _cachedDatesSemesterId == current.id {
            return cached
        }
        let dates = timelineEngine.weekCalculator.dateStringsInWeek(
            weekNumber: selectedWeek,
            semesterStartDate: current.startDate
        )
        _cachedWeekDates = dates
        _cachedDatesWeekNumber = selectedWeek
        _cachedDatesSemesterId = current.id
        return dates
    }

    public var currentWeekOccurrences: [TimelineItem] {
        guard let current = currentSemester else { return [] }
        if let cached = _cachedOccurrences,
           _cachedDataVersion == dataVersion,
           _cachedWeekNumber == selectedWeek,
           _cachedSemesterId == current.id,
           _cachedShowNonCurrent == settings.showNonCurrentWeekCourses {
            return cached
        }

        let currentCourses = courses.filter { $0.semesterId == current.id }
        var items = timelineEngine.generateOccurrences(
            semester: current,
            courses: currentCourses,
            exceptions: exceptions,
            forWeek: selectedWeek,
            activeWeek: calculatedCurrentWeek,
            showNonCurrentWeekCourses: settings.showNonCurrentWeekCourses
        )

        let defaultSemId = semesters.first?.id
        let currentEvents = calendarEvents.filter {
            $0.semesterId == current.id || ($0.semesterId == nil && current.id == defaultSemId)
        }

        items.append(contentsOf: CalendarEventProjector().project(
            events: currentEvents, semester: current, week: selectedWeek, exceptions: exceptions))

        _cachedOccurrences = items
        _cachedWeekNumber = selectedWeek
        _cachedSemesterId = current.id
        _cachedDataVersion = dataVersion
        _cachedShowNonCurrent = settings.showNonCurrentWeekCourses
        return items
    }

    // MARK: - Calendar Event CRUD

    public func addCalendarEvent(_ event: CalendarEvent) {
        var ev = event
        if ev.semesterId == nil {
            ev.semesterId = currentSemester?.id
        }
        calendarEvents.append(ev)
        if let data = try? JSONEncoder().encode(ev) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "calendarEvent", entityId: ev.id, payload: data)
        }
        save()
    }

    public func updateCalendarEvent(_ event: CalendarEvent, preserveExclusions: Bool = true) {
        if let idx = calendarEvents.firstIndex(where: { $0.id == event.id }) {
            let previous = calendarEvents[idx]
            if !preserveExclusions && !Set(previous.excludedDates).isSubset(of: event.excludedDates) {
                var replacement = event
                replacement.id = UUID()
                calendarEvents.remove(at: idx)
                exceptions = exceptions.map { ex in
                    guard ex.scheduleId == previous.id else { return ex }
                    var migrated = ex
                    migrated.scheduleId = replacement.id
                    return migrated
                }
                tombstones.append(SyncTombstone(entityId: previous.id.uuidString, entityType: "calendarEvent"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "calendarEvent", entityId: previous.id)
                calendarEvents.append(replacement)
                if let data = try? JSONEncoder().encode(replacement) {
                    _ = syncEngine.recordOperation(action: "INSERT", entityType: "calendarEvent", entityId: replacement.id, payload: data)
                }
                save()
                return
            }
            let preserved = preserveExclusions ? event.preservingExclusions(from: previous) : event
            calendarEvents[idx] = preserved
            if let data = try? JSONEncoder().encode(preserved) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "calendarEvent", entityId: event.id, payload: data)
            }
            save()
        }
    }

    public func deleteCalendarEvent(id: UUID) {
        calendarEvents.removeAll(where: { $0.id == id })
        exceptions.removeAll(where: { $0.scheduleId == id })
        tombstones.append(SyncTombstone(entityId: id.uuidString, entityType: "calendarEvent"))
        _ = syncEngine.recordOperation(action: "DELETE", entityType: "calendarEvent", entityId: id)
        save()
    }

    public func deleteCalendarEvent(id: UUID, scope: EditingScope, occurrenceDate: String) {
        guard let event = calendarEvents.first(where: { $0.id == id }) else { return }
        switch scope {
        case .thisOnly:
            guard CalendarEventProjector.normalizedFrequency(event.frequency) != "none" else { deleteCalendarEvent(id: id); return }
            var updated = event
            updated.excludedDates = Array(Set(event.excludedDates + [occurrenceDate])).sorted()
            updateCalendarEvent(updated)
        case .thisAndFuture:
            let df = Self.isoDateFormatter
            let startDStr = event.startDate ?? event.startTime.split(separator: "T").first.map(String.init) ?? event.startTime.split(separator: " ").first.map(String.init) ?? occurrenceDate
            if occurrenceDate <= startDStr {
                deleteCalendarEvent(id: id)
            } else {
                guard let curDate = df.date(from: occurrenceDate),
                      let prevDate = Calendar.current.date(byAdding: .day, value: -1, to: curDate) else {
                    deleteCalendarEvent(id: id)
                    return
                }
                var updated = event
                let prevDateStr = df.string(from: prevDate)
                updated.endRepeatType = "untilDate"
                updated.endRepeatUntil = prevDateStr
                updated.endDate = prevDateStr
                if let weeks = updated.customWeeks {
                    let curWeek = selectedWeek
                    let filtered = weeks.filter { $0 < curWeek }
                    if filtered.isEmpty {
                        deleteCalendarEvent(id: id)
                        return
                    }
                    updated.customWeeks = filtered
                }
                updateCalendarEvent(updated)
            }
        case .all:
            deleteCalendarEvent(id: id)
        }
    }

    public func cancelCalendarEvent(id: UUID, occurrenceDate: String) {
        let ex = ScheduleException(
            id: UUID(),
            scheduleId: id,
            originalDate: occurrenceDate,
            exceptionType: .cancel,
            reason: "停课"
        )
        exceptions.append(ex)
        save()
    }

    public func calculateCurrentWeek(for semester: Semester) -> Int {
        let todayStr = timelineEngine.weekCalculator.formatDate(Date())
        let week = timelineEngine.weekCalculator.weekIndex(for: todayStr, semesterStartDate: semester.startDate) ?? 1
        return max(1, min(week, semester.totalWeeks))
    }

    // MARK: - Navigation

    public func nextWeek() {
        guard let semester = currentSemester else { return }
        if selectedWeek < semester.totalWeeks {
            selectedWeek += 1
        }
    }

    public func previousWeek() {
        if selectedWeek > 1 {
            selectedWeek -= 1
        }
    }

    public func jumpToCurrentWeek() {
        selectedWeek = calculatedCurrentWeek
    }

    private var visibleDayNumbers: [Int] {
        var days = [1, 2, 3, 4, 5]
        if settings.showSaturday { days.append(6) }
        if settings.showSunday { days.append(7) }
        return days
    }

    public func selectPreviousDay() {
        let days = visibleDayNumbers
        if let prev = days.last(where: { $0 < selectedDayOfWeek }) {
            selectedDayOfWeek = prev
        } else if selectedWeek > 1 {
            previousWeek()
            selectedDayOfWeek = days.last ?? 7
        }
    }

    public func selectNextDay() {
        let days = visibleDayNumbers
        let maxWeeks = currentSemester?.totalWeeks ?? 30
        if let next = days.first(where: { $0 > selectedDayOfWeek }) {
            selectedDayOfWeek = next
        } else if selectedWeek < maxWeeks {
            nextWeek()
            selectedDayOfWeek = days.first ?? 1
        }
    }

    public func selectToday() {
        jumpToCurrentWeek()
        let weekday = Calendar.current.component(.weekday, from: Date())
        selectedDayOfWeek = weekday == 1 ? 7 : (weekday - 1)
    }

    public func selectSemester(id: UUID) {
        guard let semester = semesters.first(where: { $0.id == id }) else { return }
        self.currentSemesterId = id
        for i in 0..<semesters.count {
            semesters[i].isCurrent = (semesters[i].id == id)
        }
        self.selectedWeek = calculateCurrentWeek(for: semester)
        save()
    }

    // MARK: - Semester Management

    @discardableResult
    public func createSemester(
        name: String,
        startDate: String,
        totalWeeks: Int = 20,
        sections: [SectionTime]? = nil
    ) -> Semester {
        let defaultSections = sections ?? defaultSectionTimes()
        let cal = Calendar.current
        let df = Self.isoDateFormatter
        let startD = df.date(from: startDate) ?? Date()
        let endD = cal.date(byAdding: .weekOfYear, value: totalWeeks, to: startD) ?? startD
        let endDateStr = df.string(from: endD)

        let newSemester = Semester(
            id: UUID(),
            name: name,
            startDate: startDate,
            endDate: endDateStr,
            totalWeeks: totalWeeks,
            isCurrent: true,
            sections: defaultSections
        )

        for i in 0..<semesters.count {
            semesters[i].isCurrent = false
        }
        semesters.append(newSemester)
        self.currentSemesterId = newSemester.id
        self.selectedWeek = calculateCurrentWeek(for: newSemester)
        save()
        return newSemester
    }

    public func updateSemester(_ semester: Semester) {
        if let idx = semesters.firstIndex(where: { $0.id == semester.id }) {
            var updated = semester
            let safeWeeks = max(1, updated.totalWeeks)
            updated.totalWeeks = safeWeeks
            if let startD = Self.isoDateFormatter.date(from: updated.startDate),
               let endD = Calendar.current.date(byAdding: .weekOfYear, value: safeWeeks, to: startD) {
                updated.endDate = Self.isoDateFormatter.string(from: endD)
            }
            semesters[idx] = updated
            if currentSemesterId == updated.id {
                selectedWeek = min(max(1, selectedWeek), safeWeeks)
            }
            if let data = try? JSONEncoder().encode(updated) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "semester", entityId: updated.id, payload: data)
            }
            save()
        }
    }

    public func deleteSemester(id: UUID) {
        guard semesters.count > 1 else { return }
        let defaultSemId = semesters.first?.id
        let removedCourses = courses.filter { $0.semesterId == id }
        let removedScheduleIds = Set(removedCourses.flatMap { $0.schedules.map(\.id) })
        let removedEvents = calendarEvents.filter { $0.semesterId == id || ($0.semesterId == nil && id == defaultSemId) }
        let removedEventIds = Set(removedEvents.map(\.id))
        let removedTasks = pomodoroTasks.filter { $0.semesterId == id || ($0.semesterId == nil && id == defaultSemId) }
        let removedTaskIds = Set(removedTasks.map(\.id))
        let removedExceptions = exceptions.filter { removedScheduleIds.contains($0.scheduleId) || removedEventIds.contains($0.scheduleId) }

        for c in removedCourses {
            for s in c.schedules {
                tombstones.append(SyncTombstone(entityId: s.id.uuidString, entityType: "schedule"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "schedule", entityId: s.id)
            }
            tombstones.append(SyncTombstone(entityId: c.id.uuidString, entityType: "course"))
            _ = syncEngine.recordOperation(action: "DELETE", entityType: "course", entityId: c.id)
        }
        for ev in removedEvents {
            tombstones.append(SyncTombstone(entityId: ev.id.uuidString, entityType: "calendarEvent"))
            _ = syncEngine.recordOperation(action: "DELETE", entityType: "calendarEvent", entityId: ev.id)
        }
        for tk in removedTasks {
            tombstones.append(SyncTombstone(entityId: tk.id.uuidString, entityType: "pomodoroTask"))
            _ = syncEngine.recordOperation(action: "DELETE", entityType: "pomodoroTask", entityId: tk.id)
        }
        for ex in removedExceptions {
            tombstones.append(SyncTombstone(entityId: ex.id.uuidString, entityType: "exception"))
            _ = syncEngine.recordOperation(action: "DELETE", entityType: "exception", entityId: ex.id)
        }

        semesters.removeAll(where: { $0.id == id })
        courses.removeAll(where: { $0.semesterId == id })
        calendarEvents.removeAll(where: { removedEventIds.contains($0.id) })
        pomodoroTasks.removeAll(where: { removedTaskIds.contains($0.id) })
        exceptions.removeAll(where: { removedScheduleIds.contains($0.scheduleId) || removedEventIds.contains($0.scheduleId) })
        calendarMappings.removeAll(where: { $0.semesterId == id })
        if let activeTask = activePomodoroTaskId, removedTaskIds.contains(activeTask) {
            activePomodoroTaskId = pomodoroTasks.first(where: { !$0.isCompleted })?.id
        }
        if let focusTaskId = focusSession?.taskId, removedTaskIds.contains(focusTaskId) {
            focusSession?.taskId = nil
        }

        tombstones.append(SyncTombstone(entityId: id.uuidString, entityType: "semester"))
        _ = syncEngine.recordOperation(action: "DELETE", entityType: "semester", entityId: id)
        if currentSemesterId == id {
            if let first = semesters.first {
                selectSemester(id: first.id)
            }
        } else {
            save()
        }
    }

    public func updateSectionTimes(semesterId: UUID, sections: [SectionTime]) {
        if let idx = semesters.firstIndex(where: { $0.id == semesterId }) {
            semesters[idx].sections = sections.sorted(by: { $0.section < $1.section })
            save()
        }
    }

    public static func standardSectionTimes() -> [SectionTime] {
        let defaultSlots: [(start: (Int, Int), end: (Int, Int))] = [
            ((8, 30), (9, 15)),
            ((9, 20), (10, 05)),
            ((10, 15), (11, 00)),
            ((11, 05), (11, 50)),
            ((14, 30), (15, 15)),
            ((15, 20), (16, 05)),
            ((16, 15), (17, 00)),
            ((17, 05), (17, 50)),
            ((18, 30), (19, 15)),
            ((19, 20), (20, 05)),
            ((20, 15), (21, 00)),
            ((21, 05), (21, 50))
        ]
        return defaultSlots.enumerated().map { index, slot in
            let sStr = String(format: "%02d:%02d", slot.start.0, slot.start.1)
            let eStr = String(format: "%02d:%02d", slot.end.0, slot.end.1)
            return SectionTime(section: index + 1, startTime: sStr, endTime: eStr)
        }
    }

    public static func earlySectionTimes() -> [SectionTime] {
        let defaultSlots: [(start: (Int, Int), end: (Int, Int))] = [
            ((8, 00), (8, 45)),
            ((8, 50), (9, 35)),
            ((10, 05), (10, 50)),
            ((10, 55), (11, 40)),
            ((14, 00), (14, 45)),
            ((14, 50), (15, 35)),
            ((15, 55), (16, 40)),
            ((16, 45), (17, 30)),
            ((18, 30), (19, 15)),
            ((19, 20), (20, 05)),
            ((20, 10), (20, 55)),
            ((21, 00), (21, 45))
        ]
        return defaultSlots.enumerated().map { index, slot in
            let sStr = String(format: "%02d:%02d", slot.start.0, slot.start.1)
            let eStr = String(format: "%02d:%02d", slot.end.0, slot.end.1)
            return SectionTime(section: index + 1, startTime: sStr, endTime: eStr)
        }
    }

    public func defaultSectionTimes() -> [SectionTime] {
        Self.standardSectionTimes()
    }

    // MARK: - Course Management & Mutations

    public func startAddingCourse(dayOfWeek: Int? = nil, startSection: Int? = nil, endSection: Int? = nil) {
        guard currentSemester != nil else {
            isShowingCreateSemester = true
            return
        }
        if let day = dayOfWeek, let rawStart = startSection {
            let maxSec = max(1, currentSemester?.sections.count ?? 12)
            let start = max(1, min(rawStart, maxSec))
            let end = endSection.map { max(start, min($0, maxSec)) } ?? max(start, min(start + 1, maxSec))
            self.prefilledSlotForAdd = (day, start, end)
        } else {
            self.prefilledSlotForAdd = nil
        }
        self.isAddingCourse = true
    }

    public func startAddingCalendarEvent(dayOfWeek: Int? = nil, section: Int? = nil) {
        self.initialScheduleItemMode = .event
        if let day = dayOfWeek, let rawSec = section {
            let maxSec = max(1, currentSemester?.sections.count ?? 12)
            let sec = max(1, min(rawSec, maxSec))
            self.prefilledSlotForEvent = (day, sec, sec)
        } else {
            self.prefilledSlotForEvent = nil
        }
        self.isAddingCalendarEvent = true
    }

    public func startAddingPomodoroTask() {
        self.initialScheduleItemMode = .task
        self.prefilledSlotForEvent = nil
        self.isAddingCalendarEvent = true
    }

    public func startEditingCalendarEvent(_ event: CalendarEvent) {
        self.editingCalendarEvent = event
    }

    public func startEditingPomodoroTask(_ task: PomodoroTask) {
        self.editingPomodoroTask = task
    }

    public func addCourse(_ course: Course) {
        courses.append(course)
        if let data = try? JSONEncoder().encode(course) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "course", entityId: course.id, payload: data)
        }
        save()
    }

    public func updateCourse(_ course: Course) {
        if let idx = courses.firstIndex(where: { $0.id == course.id }) {
            let previousSchedules = courses[idx].schedules
            let retainedIds = Set(course.schedules.map(\.id))
            for removed in previousSchedules where !retainedIds.contains(removed.id) {
                tombstones.append(SyncTombstone(entityId: removed.id.uuidString, entityType: "schedule"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "schedule", entityId: removed.id)
                let orphanedExceptions = exceptions.filter { $0.scheduleId == removed.id }
                for ex in orphanedExceptions {
                    tombstones.append(SyncTombstone(entityId: ex.id.uuidString, entityType: "exception"))
                    _ = syncEngine.recordOperation(action: "DELETE", entityType: "exception", entityId: ex.id)
                }
                exceptions.removeAll { $0.scheduleId == removed.id }
            }
            for kept in course.schedules {
                tombstones.removeAll {
                    $0.entityType == "schedule" && $0.entityId.caseInsensitiveCompare(kept.id.uuidString) == .orderedSame
                }
            }
            courses[idx] = course
            if let data = try? JSONEncoder().encode(course) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "course", entityId: course.id, payload: data)
            }
            save()
        }
    }

    public func deleteCourse(id: UUID) {
        if let course = courses.first(where: { $0.id == id }) {
            let scheduleIds = Set(course.schedules.map(\.id))
            for sched in course.schedules {
                tombstones.append(SyncTombstone(entityId: sched.id.uuidString, entityType: "schedule"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "schedule", entityId: sched.id)
            }
            for ex in exceptions where scheduleIds.contains(ex.scheduleId) {
                tombstones.append(SyncTombstone(entityId: ex.id.uuidString, entityType: "exception"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "exception", entityId: ex.id)
            }
            exceptions.removeAll { scheduleIds.contains($0.scheduleId) }
        }
        courses.removeAll(where: { $0.id == id })
        tombstones.append(SyncTombstone(entityId: id.uuidString, entityType: "course"))
        _ = syncEngine.recordOperation(action: "DELETE", entityType: "course", entityId: id)
        save()
    }

    public func applyMutation(
        courseId: UUID,
        scheduleId: UUID,
        scope: EditingScope,
        occurrenceDate: String,
        updatedDayOfWeek: Int,
        updatedStartSection: Int,
        updatedEndSection: Int,
        updatedClassroom: String?
    ) {
        guard let course = courses.first(where: { $0.id == courseId }),
              let semester = currentSemester else { return }

        let result = mutationCoordinator.applyScheduleMutation(
            course: course,
            scheduleId: scheduleId,
            scope: scope,
            currentWeek: selectedWeek,
            totalWeeks: semester.totalWeeks,
            occurrenceDate: occurrenceDate,
            updatedDayOfWeek: updatedDayOfWeek,
            updatedStartSection: updatedStartSection,
            updatedEndSection: updatedEndSection,
            updatedClassroom: updatedClassroom
        )

        updateCourse(result.updatedCourse)
        exceptions.append(contentsOf: result.newExceptions)
        let encoder = JSONEncoder()
        for ex in result.newExceptions {
            if let data = try? encoder.encode(ex) {
                _ = syncEngine.recordOperation(action: "INSERT", entityType: "exception", entityId: ex.id, payload: data)
            }
        }
        save()
    }

    public func cancelSchedule(
        courseId: UUID,
        scheduleId: UUID,
        scope: EditingScope,
        occurrenceDate: String,
        asDeletion: Bool = false
    ) {
        guard let course = courses.first(where: { $0.id == courseId }),
              let semester = currentSemester else { return }

        let effectiveWeek = timelineEngine.weekCalculator.weekIndex(for: occurrenceDate, semesterStartDate: semester.startDate) ?? selectedWeek
        let result = mutationCoordinator.cancelSchedule(
            course: course,
            scheduleId: scheduleId,
            scope: scope,
            currentWeek: max(1, effectiveWeek),
            totalWeeks: semester.totalWeeks,
            occurrenceDate: occurrenceDate
        )

        let newExceptions = result.newExceptions.map { ex -> ScheduleException in
            guard asDeletion && scope == .thisOnly && ex.exceptionType == .cancel else { return ex }
            var copy = ex
            copy.reason = "单次删除"
            return copy
        }

        if result.updatedCourse.schedules.isEmpty {
            deleteCourse(id: courseId)
        } else {
            updateCourse(result.updatedCourse)
        }
        exceptions.append(contentsOf: newExceptions)
        let encoder = JSONEncoder()
        for ex in newExceptions {
            if let data = try? encoder.encode(ex) {
                _ = syncEngine.recordOperation(action: "INSERT", entityType: "exception", entityId: ex.id, payload: data)
            }
        }
        save()
    }

    public func restoreCancelledOccurrence(
        courseId: UUID,
        scheduleId: UUID,
        occurrenceDate: String
    ) {
        let toRemove = exceptions.filter { ex in
            ex.scheduleId == scheduleId && ex.originalDate == occurrenceDate && ex.exceptionType == .cancel
        }
        for ex in toRemove {
            tombstones.append(SyncTombstone(entityId: ex.id.uuidString, entityType: "exception"))
            _ = syncEngine.recordOperation(action: "DELETE", entityType: "exception", entityId: ex.id)
        }
        exceptions.removeAll { ex in
            ex.scheduleId == scheduleId && ex.originalDate == occurrenceDate && ex.exceptionType == .cancel
        }
        save()
    }

    // MARK: - Calendar Synchronization (EventKit)

    public func allSemesterOccurrences(for semester: Semester) -> [TimelineItem] {
        let semesterCourses = courses.filter { $0.semesterId == semester.id }
        var allItems: [TimelineItem] = []
        let currentWeek = calculatedCurrentWeek
        for week in 1...semester.totalWeeks {
            let weekItems = timelineEngine.generateOccurrences(
                semester: semester,
                courses: semesterCourses,
                exceptions: exceptions,
                forWeek: week,
                activeWeek: currentWeek,
                showNonCurrentWeekCourses: false
            )
            allItems.append(contentsOf: weekItems)
        }
        return allItems
    }

    public func syncToSystemCalendar() async throws -> CalendarSyncExecutionResult {
        guard let current = currentSemester else {
            throw NSError(domain: "ClassFlow", code: 400, userInfo: [NSLocalizedDescriptionKey: "未选择当前学期"])
        }

        let allOccurrences = allSemesterOccurrences(for: current)
        let options = CalendarSyncOptions(
            calendarName: settings.calendarName,
            reminderMinutes: settings.calendarReminderMinutes,
            includeTeacherAndNotes: settings.calendarIncludeNotes
        )

        let plan = calendarPlanner.generatePlan(
            occurrences: allOccurrences,
            semester: current,
            existingMappings: calendarMappings,
            options: options
        )

        let result = try await calendarService.executePlan(plan, inCalendarNamed: settings.calendarName)

        // Prune deleted mappings
        let deletedKeys = Set(plan.toDelete.map { $0.logicalKey })
        calendarMappings.removeAll(where: { deletedKeys.contains($0.logicalKey) })

        // Apply new/updated mappings (deduplicate keys safely)
        let updatedDict = Dictionary(result.newMappings.map { ($0.logicalKey, $0) }, uniquingKeysWith: { _, latest in latest })
        for i in 0..<calendarMappings.count {
            if let updated = updatedDict[calendarMappings[i].logicalKey] {
                calendarMappings[i] = updated
            }
        }
        for newMapping in result.newMappings {
            if !calendarMappings.contains(where: { $0.logicalKey == newMapping.logicalKey }) {
                calendarMappings.append(newMapping)
            }
        }

        settings.lastCalendarSyncTime = ISO8601DateFormatter().string(from: Date())
        save()
        return result
    }

    public func clearSystemCalendar() async throws -> Int {
        let count = try calendarService.clearMappedEvents(calendarMappings, inCalendarNamed: settings.calendarName)
        calendarMappings.removeAll()
        settings.lastCalendarSyncTime = nil
        save()
        return count
    }

    // MARK: - Notifications

    private var notificationUpdateTask: Task<Void, Never>?

    private func configureReminderBridge() {
        reminderCoordinator.onOpenReminder = { [weak self] reminder in
            self?.openFromReminder(reminder)
        }
        reminderCoordinator.onSnoozeReminder = { [weak self] reminder, minutes in
            Task { @MainActor [weak self] in
                await self?.snoozeReminder(reminder, minutes: minutes)
            }
        }
        reminderCoordinator.onRefreshRequested = { [weak self] in
            await self?.scheduleNotifications()
        }
        reminderCoordinator.onDayChanged = { [weak self] in
            guard let self else { return }
            self.invalidateOccurrencesCache()
            if self.isViewingCurrentWeek {
                let weekday = Calendar.current.component(.weekday, from: Date())
                self.selectedDayOfWeek = weekday == 1 ? 7 : (weekday - 1)
            }
            self.updateWidgetData()
            self.reminderCoordinator.restartMenuBarTicker()
        }
        reminderCoordinator.onMenuBarTick = { [weak self] in
            self?.refreshMenuBarCountdown()
        }
        reminderCoordinator.nextMenuBarSleepSeconds = { [weak self] now in
            guard let self else { return nil }
            let hasUnpausedFocus = (self.focusSession != nil && self.focusSession?.pausedAt == nil)
            let focusRemaining: TimeInterval? = hasUnpausedFocus
                ? self.focusSession.flatMap { $0.mode == .countUp ? nil : TimeInterval($0.remainingSeconds(at: now)) }
                : nil
            let snapshot: MenuBarScheduleSnapshot? = (self.settings.enableMenuBarExtra && self.settings.showMenuBarCountdown && !hasUnpausedFocus)
                ? self.menuBarSnapshot(at: now)
                : nil
            return Self.computeMenuBarSleepSeconds(
                hasActiveUnpausedFocus: hasUnpausedFocus,
                enableMenuBarExtra: self.settings.enableMenuBarExtra,
                showMenuBarCountdown: self.settings.showMenuBarCountdown,
                snapshot: snapshot,
                now: now,
                focusRemainingSeconds: focusRemaining
            )
        }
        // Only register delegate eagerly outside a bundled GUI app (e.g. unit tests);
        // bundled GUI launches register inside `startReminderServices()` after AppKit finishes launching.
        if Bundle.main.bundleIdentifier == nil {
            installNotificationDelegate()
        }
    }

    private func bindFocusFloatingHUD() {
        FocusFloatingHUDController.shared.onTogglePause = { [weak self] in
            self?.toggleFocusPause()
        }
        FocusFloatingHUDController.shared.onFinish = { [weak self] in
            self?.completeActiveFocusSessionAndNotify()
        }
        FocusFloatingHUDController.shared.onOpenStudy = { [weak self] in
            self?.openFromReminder(targetTab: "study")
        }
        FocusFloatingHUDController.shared.onHidePill = { [weak self] in
            self?.hideFloatingFocusPillForCurrentSession()
        }
    }

    private func installNotificationDelegate() {
        notificationService.configureDelegate { [weak self] interaction in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch interaction {
                case .open(let targetTab, let sourceId, let reminderId, let eventDate):
                    self.openFromReminder(
                        targetTab: targetTab,
                        sourceId: sourceId,
                        reminderId: reminderId,
                        eventDateString: eventDate
                    )
                case .snooze(let reminder, let minutes):
                    await self.snoozeReminder(reminder, minutes: minutes)
                }
            }
        }
    }

    /// Pure calculation returning optimal background sleep seconds (or `nil` to stop waking entirely).
    public static func computeMenuBarSleepSeconds(
        hasActiveUnpausedFocus: Bool,
        enableMenuBarExtra: Bool,
        showMenuBarCountdown: Bool,
        snapshot: MenuBarScheduleSnapshot?,
        now: Date,
        calendar: Calendar = .current,
        focusRemainingSeconds: TimeInterval? = nil
    ) -> TimeInterval? {
        if hasActiveUnpausedFocus {
            if enableMenuBarExtra {
                return 1.0
            }
            guard let remaining = focusRemainingSeconds else { return nil }
            return max(1.0, min(21600.0, remaining))
        }
        guard enableMenuBarExtra, showMenuBarCountdown else {
            return nil
        }
        let nowMinutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let secondsIntoMinute = calendar.component(.second, from: now)
        let toNextMinute = max(5.0, Double(60 - secondsIntoMinute) + 0.5)
        if snapshot?.ongoing != nil {
            return toNextMinute
        }
        if let next = snapshot?.next {
            let startsIn = next.startsInMinutes(at: nowMinutes)
            if startsIn <= 62 {
                return toNextMinute
            }
            return min(7200.0, Double(max(1, startsIn - 61)) * 60.0)
        }
        if let tomorrowStart = calendar.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 0, second: 5),
            matchingPolicy: .nextTime
        ) {
            return min(21600.0, max(60.0, tomorrowStart.timeIntervalSince(now)))
        }
        return 3600.0
    }

    /// Starts app-level notification lifecycle monitoring (persists even when the main window is closed).
    public func startReminderServices() {
        installNotificationDelegate()
        installWindowVisibilityObservers()
        bindFocusFloatingHUD()
        lastMenuBarTickerEnabled = settings.enableMenuBarExtra && settings.showMenuBarCountdown
        refreshMenuBarCountdown()
        syncFloatingFocusPill()
        updateMainWindowVisibility()
        reminderCoordinator.startLifecycleMonitoring()
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.requestNotificationAccessIfNeededOnLaunch()
            await self.scheduleNotifications()
        }
    }

    public func stopReminderServices() {
        for observer in windowVisibilityObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        windowVisibilityObservers.removeAll()
        reminderCoordinator.stop()
        FocusFloatingHUDController.shared.hide()
    }

    private func installWindowVisibilityObservers() {
        guard Bundle.main.bundleIdentifier != nil, windowVisibilityObservers.isEmpty else { return }
        let names: [Notification.Name] = [
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.willMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification,
            NSWindow.willCloseNotification,
            NSWindow.didBecomeMainNotification,
            NSApplication.didHideNotification,
            NSApplication.didUnhideNotification,
            NSApplication.didBecomeActiveNotification
        ]
        windowVisibilityObservers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    if name == NSWindow.didBecomeMainNotification {
                        self?.closeDuplicateMainWindowsIfNeeded()
                    }
                    self?.updateMainWindowVisibility()
                }
            }
        }
    }

    public func updateMainWindowVisibility() {
        guard Bundle.main.bundleIdentifier != nil else {
            isMainWindowVisible = true
            return
        }
        let visible = !NSApp.isHidden && (primaryMainWindow().map {
            $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible)
        } ?? false)
        guard isMainWindowVisible != visible else { return }
        isMainWindowVisible = visible
        if !visible {
            trimTransientCachesOnBackground()
        }
    }

    /// Frees materialized weekly timeline caches when the main window is hidden/occluded without invalidating SwiftUI state.
    public func trimTransientCachesOnBackground() {
        _cachedOccurrences = nil
        _cachedWeekDates = nil
        _cachedDatesWeekNumber = nil
        _cachedDatesSemesterId = nil
        _cachedWeekNumber = nil
        _cachedSemesterId = nil
        if Bundle.main.bundleIdentifier != nil && primaryMainWindow() == nil {
            WallpaperImageCache.shared.clearCache()
        }
    }

    /// Prompts for macOS notification authorization once on launch when reminders are enabled and status is notDetermined.
    public func requestNotificationAccessIfNeededOnLaunch() async {
        let wantsAlerts = settings.enableClassAlerts || settings.enableCalendarAlerts || settings.enableDailyBriefing || settings.enableTaskDueAlerts
        guard wantsAlerts else { return }
        let rawStatus = await notificationService.authorizationStatusRaw()
        if rawStatus == UNAuthorizationStatus.notDetermined.rawValue {
            _ = try? await notificationService.requestAccess()
        }
    }

    private func isSettingsWindow(_ win: NSWindow) -> Bool {
        win.identifier?.rawValue.localizedCaseInsensitiveContains("settings") == true ||
        win.title == "Settings" ||
        win.title == "设置" ||
        win.title == "偏好设置"
    }

    private func mainWindowCandidates(in windows: [NSWindow]) -> [MainWindowCandidate] {
        windows.map { win in
            MainWindowCandidate(
                id: win.identifier?.rawValue,
                title: win.title,
                canBecomeMain: win.canBecomeMain,
                isPanel: win is NSPanel,
                isSettings: isSettingsWindow(win),
                isVisible: win.isVisible,
                isMiniaturized: win.isMiniaturized,
                isKeyWindow: win.isKeyWindow
            )
        }
    }

    private func primaryMainWindow() -> NSWindow? {
        guard Bundle.main.bundleIdentifier != nil else { return nil }
        let windows = NSApp.windows
        let candidates = mainWindowCandidates(in: windows)
        guard let idx = MainWindowSelectionPolicy.primaryIndex(in: candidates) else { return nil }
        return windows[idx]
    }

    public func closeDuplicateMainWindowsIfNeeded() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let windows = NSApp.windows
        let candidates = mainWindowCandidates(in: windows)
        let dupIndices = MainWindowSelectionPolicy.duplicateIndices(in: candidates)
        for idx in dupIndices {
            let win = windows[idx]
            win.close()
        }
    }

    @discardableResult
    public func bringMainWindowToFront() -> Bool {
        guard Bundle.main.bundleIdentifier != nil else { return false }
        closeDuplicateMainWindowsIfNeeded()
        NSApp.activate(ignoringOtherApps: true)
        if let mainWin = primaryMainWindow() {
            if mainWin.isMiniaturized { mainWin.deminiaturize(nil) }
            mainWin.makeKeyAndOrderFront(nil)
            return true
        } else if let openMainWindowAction {
            openMainWindowAction()
            return true
        }
        return false
    }

    public func openSettingsWindow() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        NSApp.activate(ignoringOtherApps: true)
        if let openSettingsAction {
            openSettingsAction()
        } else {
            bringMainWindowToFront()
            isShowingSettings = true
        }
    }

    public func openFromReminder(_ reminder: ScheduledReminder) {
        let anchorDate = reminder.eventStartDate ?? reminder.fireDate
        let eventDateStr = (reminder.category == .course || reminder.category == .calendarEvent)
            ? Self.isoDateFormatter.string(from: anchorDate)
            : nil
        let targetTab = reminder.category == .calendarEvent ? "timetable" : reminder.targetTab
        openFromReminder(
            targetTab: targetTab,
            sourceId: reminder.sourceId,
            reminderId: reminder.id,
            eventDateString: eventDateStr
        )
    }

    public func openFromReminder(
        targetTab: String,
        sourceId: String? = nil,
        reminderId: String? = nil,
        eventDateString: String? = nil
    ) {
        let baseReminderId = reminderId?.components(separatedBy: "_snooze_").first ?? reminderId
        var normalized = (targetTab == "courses" || targetTab == "profile") ? "timetable" : targetTab
        if let baseReminderId, baseReminderId.hasPrefix("classflow_event_") || baseReminderId.hasPrefix("classflow_alert_") {
            normalized = "timetable"
        }

        let previousTab = settings.selectedTab
        if normalized == "study" {
            settings.selectedTab = settings.enableStudyModule ? "study" : "timetable"
        } else if ["timetable", "schedule"].contains(normalized) {
            settings.selectedTab = normalized
        }
        let tabChanged = (settings.selectedTab != previousTab)
        let wasVisible = primaryMainWindow()?.isVisible ?? false

        let resolvedDateStr: String? = {
            if let explicit = eventDateString, FastISODate.parseDayNumber(explicit) != nil {
                return explicit
            }
            if let base = baseReminderId, base.count >= 10 {
                let candidate = String(base.suffix(10))
                if FastISODate.parseDayNumber(candidate) != nil {
                    return candidate
                }
            }
            return nil
        }()

        if let dateStr = resolvedDateStr, let sem = currentSemester {
            if let weekIdx = timelineEngine.weekCalculator.weekIndex(for: dateStr, semesterStartDate: sem.startDate) {
                selectedWeek = max(1, min(sem.totalWeeks, weekIdx))
            }
            if let dayNum = FastISODate.parseDayNumber(dateStr) {
                selectedDayOfWeek = FastISODate.weekdayISO(dayNumber: dayNum)
            }
        } else {
            jumpToCurrentWeek()
        }

        let matchedItem: TimelineItem? = (settings.selectedTab == "timetable")
            ? resolveReminderOccurrence(sourceId: sourceId, baseReminderId: baseReminderId, dateString: resolvedDateStr)
            : nil

        bringMainWindowToFront()

        if let matched = matchedItem {
            presentOccurrenceSelection(matched, deferred: Bundle.main.bundleIdentifier != nil && (tabChanged || !wasVisible))
        }
    }

    public func openOccurrenceInTimetable(_ item: TimelineItem) {
        let tabChanged = (settings.selectedTab != "timetable")
        let wasVisible = primaryMainWindow()?.isVisible ?? false
        settings.selectedTab = "timetable"
        if let sem = currentSemester,
           let weekIdx = timelineEngine.weekCalculator.weekIndex(for: item.date, semesterStartDate: sem.startDate) {
            selectedWeek = max(1, min(sem.totalWeeks, weekIdx))
        } else {
            jumpToCurrentWeek()
        }
        selectedDayOfWeek = item.dayOfWeek
        bringMainWindowToFront()
        presentOccurrenceSelection(item, deferred: Bundle.main.bundleIdentifier != nil && (tabChanged || !wasVisible))
    }

    private func presentOccurrenceSelection(_ item: TimelineItem, deferred: Bool) {
        if deferred {
            selectedOccurrence = nil
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(160))
                self?.selectedOccurrence = item
            }
        } else {
            selectedOccurrence = item
        }
    }

    private func resolveReminderOccurrence(
        sourceId: String?,
        baseReminderId: String?,
        dateString: String?
    ) -> TimelineItem? {
        let weekItems = currentWeekOccurrences
        if let baseReminderId {
            let candidateOccurrenceId: String?
            if baseReminderId.hasPrefix("classflow_alert_start_") {
                candidateOccurrenceId = String(baseReminderId.dropFirst("classflow_alert_start_".count))
            } else if baseReminderId.hasPrefix("classflow_alert_") {
                candidateOccurrenceId = String(baseReminderId.dropFirst("classflow_alert_".count))
            } else {
                candidateOccurrenceId = nil
            }
            if let candidateOccurrenceId, let exact = weekItems.first(where: { $0.id == candidateOccurrenceId }) {
                return exact
            }
        }

        if let sId = sourceId, let uuid = UUID(uuidString: sId) {
            let eventMatches = weekItems.filter { $0.calendarEventId == uuid }
            if !eventMatches.isEmpty {
                if let dateString, let dated = eventMatches.first(where: { $0.date == dateString }) {
                    return dated
                }
                return eventMatches.first
            }

            let courseMatches = weekItems.filter { $0.courseId == uuid }
            if !courseMatches.isEmpty {
                if let dateString, let dated = courseMatches.first(where: { $0.date == dateString }) {
                    return dated
                }
                return courseMatches.first
            }
        }

        if let sId = sourceId {
            return weekItems.first(where: { $0.id == sId })
        }
        return nil
    }

    public func snoozeReminder(_ reminder: ScheduledReminder, minutes: Int, now: Date = Date()) async {
        let options = NotificationScheduleOptions(settings: settings)
        let snoozed = reminder.snoozed(byMinutes: minutes, from: now)
        reminderCoordinator.enqueueSnooze(snoozed, options: options, now: now)
        await notificationService.scheduleSnooze(snoozed, options: options)
    }

    public func cancelAllNotifications() async {
        reminderCoordinator.cancelAll()
        await notificationService.cancelAll()
    }

    public func scheduleNotifications() async {
        let previous = notificationUpdateTask
        let update = Task { @MainActor in
            await previous?.value
            await self.rebuildNotifications()
        }
        notificationUpdateTask = update
        await update.value
    }

    private func rebuildNotifications() async {
        // Flush queued async saves before reading disk so notifications always reflect the latest edit.
        await databaseWriter.flushAsync()
        // Persisted business data is authoritative; view caches may lag an IPC/sync commit.
        guard let snapshot = try? database.loadForAutomation() else { return }
        lastScheduledNotificationFingerprint = notificationFingerprint(for: snapshot)
        let snapshotSettings = snapshot.settings
        let options = NotificationScheduleOptions(settings: snapshotSettings)
        let semesters = snapshot.semesters
        let courses = snapshot.courses
        let exceptions = snapshot.exceptions
        let calendarEvents = snapshot.calendarEvents
        let tasks = snapshot.pomodoroTasks

        guard var current = semesters.first(where: { $0.id == currentSemesterId }) ?? semesters.first else {
            await notificationService.cancelAll()
            reminderCoordinator.cancelAll()
            return
        }
        if current.sections.isEmpty {
            current.sections = snapshot.timetableProfiles.first?.sections ?? Semester.standardDefaultSections
        }

        let now = Date()
        let today = timelineEngine.weekCalculator.formatDate(now)
        let end = Calendar.current.date(byAdding: .day, value: 7, to: now) ?? now
        let lastDate = timelineEngine.weekCalculator.formatDate(end)
        let firstWeek = calculateCurrentWeek(for: current)
        let lastWeek = timelineEngine.weekCalculator.weekIndex(for: lastDate, semesterStartDate: current.startDate) ?? firstWeek

        var occurrences: [TimelineItem] = []
        for week in max(1, firstWeek)...max(1, lastWeek) {
            occurrences += timelineEngine.generateOccurrences(
                semester: current,
                courses: courses.filter { $0.semesterId == current.id },
                exceptions: exceptions,
                forWeek: week,
                activeWeek: week,
                showNonCurrentWeekCourses: false
            ).filter { $0.date >= today && $0.date < lastDate }
        }

        var allReminders: [ScheduledReminder] = []

        if options.enableClassAlerts {
            let courseAlerts = CourseNotificationPlan.alerts(
                occurrences: occurrences,
                offsetMinutes: options.classAlertMinutes,
                includeStartAlert: options.enableClassStartAlert,
                now: now,
                limit: 36
            )
            allReminders.append(contentsOf: courseAlerts)
        }

        var plannedCalendarCount = 0
        if options.enableCalendarAlerts {
            let calendarPlans = CalendarAlertPlan.make(
                events: calendarEvents,
                semesters: semesters,
                exceptions: exceptions,
                now: now,
                limit: 32,
                defaultAlertMinutes: options.defaultCalendarAlertMinutes,
                allDayAlertHour: options.allDayAlertHour,
                allDayAlertMinute: options.allDayAlertMinute
            )
            plannedCalendarCount = calendarPlans.count
            allReminders.append(contentsOf: calendarPlans.map { $0.toScheduledReminder() })
        }

        if options.enableTaskDueAlerts {
            let taskAlerts = TaskAlertPlan.make(
                tasks: tasks,
                offsetMinutes: options.taskAlertMinutes,
                allDayAlertHour: options.allDayAlertHour,
                allDayAlertMinute: options.allDayAlertMinute,
                now: now,
                limit: 12
            )
            allReminders.append(contentsOf: taskAlerts)
        }

        if options.enableDailyBriefing {
            let briefings = CourseNotificationPlan.unifiedBriefings(
                courseOccurrences: occurrences,
                events: calendarEvents,
                tasks: tasks,
                semesters: semesters,
                exceptions: exceptions,
                hour: options.dailyBriefingHour,
                minute: options.dailyBriefingMinute,
                now: now
            )
            allReminders.append(contentsOf: briefings)
        }

        if let session = snapshot.focusSession,
           let completionDate = session.expectedCompletionDate(),
           completionDate > now {
            // Schedule the OS notification 3s after target solely as a quit-app fallback;
            // while ClassFlow is running, `completeActiveFocusSessionAndNotify` cancels it
            // and presents exactly one completion alert.
            let fallbackDate = completionDate.addingTimeInterval(3)
            allReminders.append(ScheduledReminder(
                id: Self.focusCompletionNotificationId(for: session.id),
                category: .focusComplete,
                title: "专注完成：\(session.title)",
                subtitle: "已完成 \(session.durationMinutes) 分钟专注",
                body: "本次专注已到时，休息一下再继续吧。",
                fireDate: fallbackDate,
                eventStartDate: completionDate,
                startTimeText: nil,
                location: nil,
                colorHex: ReminderCategory.focusComplete.defaultAccentHex,
                targetTab: "study",
                sourceId: session.taskId?.uuidString,
                isStartAlert: true,
                allowsSnooze: false
            ))
        }

        await notificationService.scheduleReminders(
            allReminders,
            options: options,
            plannedCalendarCount: plannedCalendarCount,
            sourceCalendarEvents: calendarEvents
        )
        // Exclude `.focusComplete` from the in-app HUD polling schedule because the focus engine
        // itself presents the single completion HUD card when the session finishes.
        reminderCoordinator.updateSchedule(
            reminders: allReminders.filter { $0.category != .focusComplete },
            options: options,
            now: now
        )
    }

    // MARK: - Desktop Widgets

    public func updateWidgetData() {
        guard let current = currentSemester else { return }
        let now = Date()
        let todayStr = timelineEngine.weekCalculator.formatDate(now)
        let weekNum = calculatedCurrentWeek

        var weekOccurrences = timelineEngine.generateOccurrences(
            semester: current,
            courses: courses.filter { $0.semesterId == current.id },
            exceptions: exceptions,
            forWeek: weekNum,
            activeWeek: weekNum
        )

        let weekDates = timelineEngine.weekCalculator.dateStringsInWeek(
            weekNumber: weekNum,
            semesterStartDate: current.startDate
        )
        let defaultSemId = semesters.first?.id
        let currentEvents = calendarEvents.filter {
            $0.semesterId == current.id || ($0.semesterId == nil && current.id == defaultSemId)
        }

        weekOccurrences.append(contentsOf: CalendarEventProjector().project(
            events: currentEvents, semester: current, week: weekNum, exceptions: exceptions))

        let cal = Calendar.current
        let nowMinutes = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let currentTimeStr = String(format: "%02d:%02d", nowMinutes / 60, nowMinutes % 60)

        let todayItems = weekOccurrences.filter { $0.date == todayStr && $0.status != .cancelled }.sorted {
            ($0.startTime ?? "00:00") < ($1.startTime ?? "00:00")
        }

        let todayWidgetItems: [WidgetCourseItem] = todayItems.map { item in
            let start = item.startTime ?? "00:00"
            let end = item.endTime ?? "23:59"
            let isOngoing = currentTimeStr >= start && currentTimeStr <= end

            var minutesUntil: Int? = nil
            if let startMins = TimetableGridView.parseTimeToMinutes(start) {
                let diff = startMins - nowMinutes
                if diff > 0 {
                    minutesUntil = diff
                }
            }

            return WidgetCourseItem(
                id: item.id,
                title: item.title,
                location: item.location,
                teacher: item.teacher,
                startTime: start,
                endTime: end,
                startSection: item.startSection,
                endSection: item.endSection,
                colorHex: item.color,
                isOngoing: isOngoing,
                minutesUntilStart: minutesUntil
            )
        }

        let nextItem = todayWidgetItems.first(where: { $0.isOngoing || ($0.minutesUntilStart != nil && $0.minutesUntilStart! >= 0) })

        let dayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        let activeByDay = Dictionary(grouping: weekOccurrences.filter { $0.status != .cancelled }, by: \.dayOfWeek)
        var weekSchedules: [WidgetDaySchedule] = []
        for dayIdx in 1...7 {
            let dateStr = (dayIdx <= weekDates.count) ? weekDates[dayIdx - 1] : ""
            let dayCourses = (activeByDay[dayIdx] ?? []).map { item in
                WidgetCourseItem(
                    id: item.id,
                    title: item.title,
                    location: item.location,
                    teacher: item.teacher,
                    startTime: item.startTime ?? "",
                    endTime: item.endTime ?? "",
                    startSection: item.startSection,
                    endSection: item.endSection,
                    colorHex: item.color
                )
            }
            weekSchedules.append(
                WidgetDaySchedule(
                    id: dayIdx,
                    dayName: dayNames[dayIdx - 1],
                    dateString: dateStr,
                    courses: dayCourses
                )
            )
        }

        let payload = WidgetTimelinePayload(
            semesterName: current.name,
            currentWeek: weekNum,
            todayDateString: todayStr,
            nextClass: nextItem,
            todayClasses: todayWidgetItems,
            weekSchedule: weekSchedules
        )

        var normalized = payload
        normalized.lastUpdated = ""
        if normalized == lastWidgetContentPayload {
            return
        }
        lastWidgetContentPayload = normalized

        try? widgetDataStore.save(payload)
        if Bundle.main.bundleIdentifier != nil {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: - Deep Link Routing

    public func handleDeepLink(_ url: URL) {
        guard url.scheme == "classflow" else { return }
        let host = url.host ?? ""
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var queryParams: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            queryParams[item.name] = item.value
        }
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let targetId = queryParams["id"] ?? (!path.isEmpty ? path : "")

        if host == "occurrence", !targetId.isEmpty {
            // 1. Search in current week's occurrences
            if let occ = currentWeekOccurrences.first(where: { $0.id == targetId }) {
                selectedOccurrence = occ
                return
            }
            // 2. Search across entire semester
            if let semester = currentSemester {
                let currentCourses = courses.filter { $0.semesterId == semester.id }
                let defaultSemId = semesters.first?.id
                let currentEvents = calendarEvents.filter {
                    $0.semesterId == semester.id || ($0.semesterId == nil && semester.id == defaultSemId)
                }
                for w in 1...semester.totalWeeks {
                    var occs = timelineEngine.generateOccurrences(
                        semester: semester,
                        courses: currentCourses,
                        exceptions: exceptions,
                        forWeek: w,
                        activeWeek: calculatedCurrentWeek,
                        showNonCurrentWeekCourses: true
                    )
                    occs.append(contentsOf: CalendarEventProjector().project(
                        events: currentEvents, semester: semester, week: w, exceptions: exceptions))
                    if let occ = occs.first(where: { $0.id == targetId }) {
                        selectedWeek = w
                        selectedOccurrence = occ
                        return
                    }
                }
            }
        } else if host == "add" {
            startAddingCourse()
        } else if host == "today" || host == "schedule" {
            settings.selectedTab = "schedule"
            jumpToCurrentWeek()
        } else if host == "tab" {
            let tabName = queryParams["name"] ?? queryParams["tab"] ?? "timetable"
            switch tabName {
            case "study":
                settings.enableStudyModule = true
                settings.selectedTab = "study"
            case "schedule":
                settings.selectedTab = "schedule"
            case "timetable", "courses":
                settings.selectedTab = "timetable"
            case "settings":
                openSettingsWindow()
            default:
                settings.selectedTab = "timetable"
            }
        } else if host == "week" {
            if let weekStr = queryParams["number"] ?? queryParams["week"], let w = Int(weekStr) {
                selectedWeek = max(1, min(w, currentSemester?.totalWeeks ?? 30))
            }
        } else if host == "focus" {
            let action = queryParams["action"] ?? "start"
            if action == "start" {
                settings.enableStudyModule = true
                settings.selectedTab = "study"
                let minutes = max(1, min(360, Int(queryParams["minutes"] ?? "25") ?? 25))
                if focusSession == nil {
                    let activeTask = pomodoroTasks.first(where: { $0.id == activePomodoroTaskId })
                    startFocusSession(
                        taskId: activeTask?.id,
                        title: activeTask?.title ?? "专注学习",
                        mode: .pomodoro,
                        durationMinutes: minutes,
                        courseId: activeTask?.courseId,
                        courseName: activeTask?.courseName
                    )
                }
            } else if action == "stop" {
                if focusSession != nil {
                    completeActiveFocusSessionAndNotify()
                }
            }
        } else if host == "sync" {
            if let provider = createConfiguredStorageProvider() {
                Task {
                    _ = try? await self.executeCloudSync(storage: provider)
                }
            }
        } else if host == "reload" {
            load()
        }

        // Generic query parameter fallbacks (e.g. ?tab=study or ?week=3)
        if let tab = queryParams["tab"], host != "tab" {
            if tab == "study" {
                settings.enableStudyModule = true
                settings.selectedTab = "study"
            } else if tab == "schedule" {
                settings.selectedTab = "schedule"
            } else if tab == "courses" || tab == "timetable" {
                settings.selectedTab = "timetable"
            }
        }
        if let weekStr = queryParams["week"], host != "week", let w = Int(weekStr) {
            selectedWeek = max(1, min(w, currentSemester?.totalWeeks ?? 30))
        }
    }

    // MARK: - Import & Export Operations

    public func exportClassFlowBackup() throws -> Data {
        try backupService.exportBackup(
            semesters: semesters,
            courses: courses,
            exceptions: exceptions,
            settings: [
                "showWeekends": String(settings.showWeekends),
                "themeMode": settings.themeMode
            ],
            calendarEvents: calendarEvents
        )
    }

    public func exportCurrentSemesterICS() -> String? {
        guard let current = currentSemester else { return nil }
        let currentCourses = courses.filter { $0.semesterId == current.id }
        do {
            return try icsExporter.exportToICS(
                semester: current,
                courses: currentCourses,
                exceptions: exceptions,
                calendarEvents: calendarEvents.filter { $0.semesterId == current.id || ($0.semesterId == nil && current.id == semesters.first?.id) }
            )
        } catch { importErrorMessage = "日历导出失败：\(error.localizedDescription)"; return nil }
    }

    public func stageClassFlowImport(from data: Data) {
        do {
            let package = try backupService.importBackup(from: data)
            let preview = backupService.generateImportPreview(package: package, existingCourses: courses)
            self.stagedImportPackage = package
            self.stagedImportPreview = preview
            self.isShowingImportPreview = true
        } catch {
            self.importErrorMessage = error.localizedDescription
        }
    }

    public func commitClassFlowImport(mode: ImportPreviewSheet.ImportMode) {
        guard let package = stagedImportPackage else { return }

        switch mode {
        case .merge:
            for s in package.semesters {
                if !semesters.contains(where: { $0.id == s.id }) {
                    semesters.append(s)
                }
            }
            for c in package.courses {
                if !courses.contains(where: { $0.id == c.id }) {
                    courses.append(c)
                }
            }
            for event in package.calendarEvents {
                if let index = calendarEvents.firstIndex(where: { $0.id == event.id }) {
                    calendarEvents[index] = calendarEvents[index].preservingExclusions(from: event)
                } else { calendarEvents.append(event) }
            }
            let existingExceptionIDs = Set(exceptions.map(\.id))
            exceptions.append(contentsOf: package.exceptions.filter { !existingExceptionIDs.contains($0.id) })

        case .replace:
            self.semesters = package.semesters
            self.courses = package.courses
            self.exceptions = package.exceptions
            if package.manifest.formatVersion >= 2 { self.calendarEvents = package.calendarEvents }
            if let firstSem = semesters.first {
                self.currentSemesterId = firstSem.id
                self.selectedWeek = calculateCurrentWeek(for: firstSem)
            }
        }

        save()
        self.stagedImportPackage = nil
        self.stagedImportPreview = nil
        self.isShowingImportPreview = false
    }

    public func importICS(content: String) {
        guard let current = currentSemester else { return }
        do {
            for event in try CalendarEventICSMetadata.events(content: content) {
                if let index = calendarEvents.firstIndex(where: { $0.id == event.id }) {
                    updateCalendarEvent(calendarEvents[index].preservingExclusions(from: event))
                } else {
                    var imported = event; imported.semesterId = current.id
                    addCalendarEvent(imported)
                }
            }
        } catch { self.importErrorMessage = "日程系列元数据无效，未导入：\(error.localizedDescription)"; return }
        let events = icsImporter.parseICS(content: content)
        let candidateCourses = icsImporter.convertToCourses(events: events, semester: current)
        save()
        for c in candidateCourses {
            addCourse(c)
        }
    }

    public func importOpenFormatJSON(content: String) {
        guard let current = currentSemester else {
            self.importErrorMessage = "请先创建或选择一个学期后再导入课程"
            return
        }
        let importer = OpenFormatCourseImporter()
        do {
            let result = try importer.parse(jsonString: content, semesterId: current.id)
            for c in result.courses {
                addCourse(c)
            }
            if let sections = result.parsedSections, !sections.isEmpty {
                var updated = current
                updated.sections = sections
                updateSemester(updated)
            }
        } catch {
            self.importErrorMessage = "解析失败: \(error.localizedDescription)"
        }
    }
}

extension AppState {
    public func previewCalendarCancellationCleanup(removeRedundant: Bool = true) -> CalendarCancellationCleanup.Plan {
        CalendarCancellationCleanup.preview(events: calendarEvents, exceptions: exceptions,
            courseScheduleIDs: Set(courses.flatMap { $0.schedules.map(\.id) }), removeRedundant: removeRedundant)
    }

    public func applyCalendarCancellationCleanup(_ plan: CalendarCancellationCleanup.Plan) async throws {
        await databaseWriter.flushAsync()
        let before = try database.loadForAutomation()
        try database.applyCalendarCancellationCleanup(plan)
        // Use the same change journal as the desktop executor, then refresh all local consumers.
        let after = try database.loadForAutomation()
        recordAutomationChanges(before: before, after: after)
        var persisted = after
        persisted.syncSequence = syncEngine.latestSequence
        try database.save(persisted)
        load()
        await scheduleNotifications()
    }
}

/// Coalesces rapid main-thread saves onto a serial utility queue so disk encoding and atomic fsync
/// never stall UI interactions or animations, while `flushSync()` guarantees latest-state durability.
internal final class CoalescingDatabaseWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "org.classflow.database.writer", qos: .utility)
    private let lock = NSLock()
    private var pendingWork: (payload: LocalDatabase.DatabasePayload, database: LocalDatabase)?
    private var isScheduled = false

    func enqueue(_ payload: LocalDatabase.DatabasePayload, to database: LocalDatabase) {
        let shouldSchedule: Bool = lock.withLock {
            pendingWork = (payload, database)
            if isScheduled { return false }
            isScheduled = true
            return true
        }
        guard shouldSchedule else { return }
        queue.async { [weak self] in
            self?.drainPending()
        }
    }

    func flushSync() {
        queue.sync {
            drainPending()
        }
    }

    func flushAsync() async {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                self?.drainPending()
                continuation.resume()
            }
        }
    }

    private func drainPending() {
        while true {
            let work: (payload: LocalDatabase.DatabasePayload, database: LocalDatabase)? = lock.withLock {
                guard let next = pendingWork else {
                    isScheduled = false
                    return nil
                }
                pendingWork = nil
                return next
            }
            guard let work else { break }
            do {
                try work.database.save(work.payload)
            } catch {
                print("[AppState] Error saving database: \(error)")
            }
        }
    }
}
