import Foundation
import SwiftUI
import AppKit
import Observation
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
    public struct TimetableScrollRequest: Equatable, Sendable {
        public let occurrence: TimelineItem
        public let nonce: UUID

        public init(occurrence: TimelineItem, nonce: UUID = UUID()) {
            self.occurrence = occurrence
            self.nonce = nonce
        }
    }

    public var semesters: [Semester] = [] {
        didSet { invalidateOccurrencesCache() }
    }
    public var courses: [Course] = [] {
        didSet { invalidateOccurrencesCache() }
    }
    public var exceptions: [ScheduleException] = [] {
        didSet { invalidateOccurrencesCache() }
    }
    public var settings: AppSettings = AppSettings()
    public var calendarMappings: [CalendarMapping] = []

    public var currentSemesterId: UUID? {
        didSet {
            guard currentSemesterId != oldValue else { return }
            invalidateOccurrencesCache()
        }
    }
    public var selectedWeek: Int = 1 {
        didSet {
            guard selectedWeek != oldValue else { return }
            invalidateOccurrencesCache()
        }
    }

    // UI Presentation state
    public var selectedOccurrence: TimelineItem? = nil
    public var pendingTimetableScrollRequest: TimetableScrollRequest? = nil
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
    public var isShowingAppearance: Bool = false
    public var isShowingWidgets: Bool = false
    public var isShowingCourseList: Bool = false

    public var timetableProfiles: [TimetableProfile] = []
    public var activeProfileId: UUID? = nil
    public var focusSession: FocusSession?
    public var isFloatingPillHiddenForSession: Bool = false
    public var menuBarCountdownText: String? = nil
    public var isMainWindowVisible: Bool = true
    var isDisplayAwake: Bool = true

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

    // Calendar Events (通用日程)
    public var calendarEvents: [CalendarEvent] = [] {
        didSet { invalidateOccurrencesCache() }
    }

    // Pomodoro ToDo (番茄ToDo) State
    public var pomodoroTasks: [PomodoroTask] = []
    public var pomodoroRecords: [PomodoroRecord] = []
    public var tombstones: [SyncTombstone] = []
    public var activePomodoroTaskId: UUID? = nil

    // Services & Internal State (shared across AppState+*.swift domain extensions)
    @ObservationIgnored nonisolated(unsafe) var automationReceiver: MCPDesktopCommandReceiver?
    var calendarImportReceipts: [String: CalendarImportReceipt]?
    let database: LocalDatabase
    @ObservationIgnored public internal(set) var timelineEngine: TimelineEngine
    let mutationCoordinator: ScheduleMutationCoordinator
    public let backupService: ClassFlowBackupService
    public let icsExporter: ICSExporter
    public let icsImporter: ICSImporter

    public let calendarService: EventKitCalendarService
    public let calendarPlanner: CalendarSyncPlanner
    public let notificationService: any NotificationServiceProtocol
    public let reminderCoordinator: ReminderCoordinator
    public let widgetDataStore: WidgetDataStore
    public let syncEngine: SyncEngine
    public internal(set) var dataVersion: Int = 0

    var cloudSyncInProgress = false
    var cancellationPreview: (token: String, deadline: ContinuousClock.Instant, plan: CalendarCancellationCleanup.Plan)?
    var notificationUpdateTask: Task<Void, Never>?
    @ObservationIgnored var focusNotificationTask: Task<Void, Never>?

    @ObservationIgnored nonisolated(unsafe) var autoSyncTask: Task<Void, Never>? = nil
    @ObservationIgnored nonisolated(unsafe) var debouncedNotificationTask: Task<Void, Never>? = nil
    @ObservationIgnored nonisolated(unsafe) var wallpaperEvictionTask: Task<Void, Never>? = nil
    @ObservationIgnored nonisolated(unsafe) var pendingOccurrenceSelectionTask: Task<Void, Never>? = nil
    @ObservationIgnored nonisolated(unsafe) var distributedObservers: [NSObjectProtocol] = []
    @ObservationIgnored nonisolated(unsafe) var windowVisibilityObservers: [NSObjectProtocol] = []
    @ObservationIgnored nonisolated(unsafe) var workspaceSleepObservers: [NSObjectProtocol] = []

    @ObservationIgnored public var openMainWindowAction: (() -> Void)? = nil
    @ObservationIgnored public var openSettingsAction: (() -> Void)? = nil

    @ObservationIgnored let databaseWriter = CoalescingDatabaseWriter()
    @ObservationIgnored var lastWidgetContentPayload: WidgetTimelinePayload? = nil
    @ObservationIgnored var lastScheduleDomainFingerprint: Int? = nil
    @ObservationIgnored var lastWidgetScheduleFingerprint: Int? = nil
    @ObservationIgnored var lastScheduledNotificationFingerprint: Int? = nil
    @ObservationIgnored var lastAppliedNotificationPlanSignature: Int? = nil
    @ObservationIgnored var notifiedFocusSessionIds: Set<UUID> = []
    @ObservationIgnored var lastKnownCalendarDay: String = ""
    @ObservationIgnored var lastKnownCurrentWeek: Int = 1
    @ObservationIgnored var lastMenuBarTickerEnabled: Bool? = nil

    @ObservationIgnored var _cachedOccurrences: [TimelineItem]? = nil
    @ObservationIgnored var _cachedWeekDates: [String]? = nil
    @ObservationIgnored var _cachedDatesWeekNumber: Int? = nil
    @ObservationIgnored var _cachedDatesSemesterId: UUID? = nil
    @ObservationIgnored var _cachedWeekNumber: Int? = nil
    @ObservationIgnored var _cachedSemesterId: UUID? = nil
    @ObservationIgnored var _cachedDataVersion: Int = -1
    @ObservationIgnored var _cachedShowNonCurrent: Bool = true
    @ObservationIgnored var _cachedDaySchedule: MenuBarTimelinePolicy.DayMaterializedSchedule? = nil
    @ObservationIgnored var _cachedDayDataVersion: Int = -1
    @ObservationIgnored var _cachedDaySemesterId: UUID? = nil
    @ObservationIgnored var _cachedDayNumber: Int = Int.min
    @ObservationIgnored var _cachedDayTimeZoneId: String = ""
    @ObservationIgnored var _cachedMenuBarSnapshot: MenuBarScheduleSnapshot? = nil
    @ObservationIgnored var _cachedMenuBarDataVersion: Int = -1
    @ObservationIgnored var _cachedMenuBarSemesterId: UUID? = nil
    @ObservationIgnored var _cachedMenuBarMinuteBucket: Int = Int.min
    @ObservationIgnored var _cachedMenuBarTimeZoneId: String = ""

    deinit {
        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        for observer in windowVisibilityObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        for observer in workspaceSleepObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        autoSyncTask?.cancel()
        debouncedNotificationTask?.cancel()
        wallpaperEvictionTask?.cancel()
        pendingOccurrenceSelectionTask?.cancel()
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
        self.syncEngine = SyncEngine(
            deviceId: devId,
            deviceName: Host.current().localizedName ?? "Apple Silicon Mac",
            initialSequence: seq,
            initialPeerSequences: payload.syncPeerSequences ?? [:]
        )

        load(startup: true, preloadedPayload: payload)
        configureReminderBridge()
        setupDistributedObservers()
        if database.fileURL == LocalDatabase().fileURL {
            automationReceiver = MCPDesktopCommandReceiver(app: self)
        }
    }

    public func load(startup: Bool = false, preloadedPayload: LocalDatabase.DatabasePayload? = nil) {
        if !startup && preloadedPayload == nil {
            flushPendingSaves()
        }
        let previousSemesterId = currentSemesterId
        let payload = preloadedPayload ?? database.load()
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
            let resolvedWeek = calculateCurrentWeek(for: current)
            self.lastKnownCurrentWeek = resolvedWeek
            if previousSemesterId != current.id { self.selectedWeek = resolvedWeek }
        } else {
            self.lastKnownCurrentWeek = 1
        }
        self.lastKnownCalendarDay = timelineEngine.weekCalculator.formatDate(Date())
        let domainFP = computeScheduleDomainFingerprint()
        lastScheduleDomainFingerprint = domainFP
        lastWidgetScheduleFingerprint = domainFP
        updateWidgetData()
        refreshMenuBarCountdown()

        if startup && settings.syncOnStartup {
            Task { [weak self] in
                guard let self, let provider = await self.resolveConfiguredStorageProvider() else { return }
                _ = try? await self.executeCloudSync(storage: provider)
            }
        }
        if startup { restartAutoSyncTimer() }
    }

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
        let widgetFP = computeWidgetFingerprint(domainFP: domainFP)
        if scheduleChanged || lastWidgetScheduleFingerprint != widgetFP {
            lastWidgetScheduleFingerprint = widgetFP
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

    private func computeWidgetFingerprint(domainFP: Int) -> Int {
        var hasher = Hasher()
        hasher.combine(domainFP)
        hasher.combine(settings.widgetWeekDisplayMode)
        hasher.combine(settings.widgetWeekTimeRangeMode)
        hasher.combine(settings.widgetExtraLargeDisplayMode)
        hasher.combine(settings.widgetExtraLargeTimeRangeMode)
        hasher.combine(settings.headerColorHex)
        hasher.combine(settings.cardOpacity)
        hasher.combine(settings.cardCornerRadius)
        hasher.combine(settings.showAtPrefixForRoom)
        return hasher.finalize()
    }

    /// Computes a fast fingerprint of all fields that alter scheduled class/event/task/briefing
    /// notifications. Focus session changes use a fast-path targeted upsert instead of rescheduling all 63 OS alerts.
    nonisolated static func computeNotificationFingerprint(
        for payload: LocalDatabase.DatabasePayload,
        currentSemesterId: UUID?
    ) -> Int {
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
        return hasher.finalize()
    }

    private func scheduleNotificationsIfNeeded(for payload: LocalDatabase.DatabasePayload) {
        let fp = Self.computeNotificationFingerprint(for: payload, currentSemesterId: currentSemesterId)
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
