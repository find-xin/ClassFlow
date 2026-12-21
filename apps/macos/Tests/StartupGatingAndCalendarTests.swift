import Foundation
import Testing
import ClassFlowCore
@testable import ClassFlow

struct StartupGatingAndCalendarTests {
    @Test @MainActor
    func deferredInitialLoadBlocksSaveReplaysDeepLinksAutomationAndRestoresFocusSession() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-startup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let dbURL = root.appendingPathComponent("database.json")
        let db = LocalDatabase(customURL: dbURL)
        var initial = db.makeBootstrapData()
        let semId = initial.semesters[0].id
        let task = PomodoroTask(semesterId: semId, title: "复习高数", estimatedPomodoros: 2)
        let session = FocusSession(
            taskId: task.id,
            title: task.title,
            mode: .pomodoro,
            durationMinutes: 25,
            startedAt: Date(),
            courseName: "高等数学"
        )
        initial.pomodoroTasks = [task]
        initial.focusSession = session
        initial.settings.selectedTab = "timetable"
        initial.settings.enableStudyModule = true
        initial.calendarEvents = [
            CalendarEvent(
                semesterId: semId,
                title: "OriginalEvent",
                startTime: "2026-10-19T09:00:00",
                endTime: "2026-10-19T10:00:00"
            )
        ]
        try db.save(initial)
        let originalBytes = try Data(contentsOf: dbURL)

        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            deferInitialLoad: true
        )

        #expect(!app.isInitialLoadComplete)
        // Calling save() before initial load completes must NEVER overwrite disk.
        app.settings.calendarName = "ShouldNeverOverwrite"
        app.save()
        #expect(try Data(contentsOf: dbURL) == originalBytes)

        // Queue a deep link and an automation tool call before initial load finishes.
        app.handleDeepLink(URL(string: "classflow://tab?name=schedule")!)
        let toolTask = Task { @MainActor in
            try await app.executeAutomationTool(name: "add_task", arguments: ["title": "QueuedAutomationTask"])
        }

        await app.waitForInitialLoadIfNeeded()
        _ = try await toolTask.value

        #expect(app.isInitialLoadComplete)
        // Deep link was replayed after initial load completed.
        #expect(app.settings.selectedTab == "schedule")
        // Persisted focusSession and activePomodoroTaskId were restored.
        #expect(app.focusSession?.id == session.id)
        #expect(app.activePomodoroTaskId == task.id)
        // Original event stayed intact and queued automation task was persisted.
        let reloaded = db.load()
        #expect(reloaded.calendarEvents.map(\.title) == ["OriginalEvent"])
        #expect(reloaded.pomodoroTasks.contains(where: { $0.title == "QueuedAutomationTask" }))
        #expect(reloaded.settings.calendarName != "ShouldNeverOverwrite")
    }

    @Test @MainActor
    func calendarSyncRejectsReentrantCallWith409() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-calsync-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("database.json"))
        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json"))
        )

        app.calendarSyncInProgress = true
        defer { app.calendarSyncInProgress = false }

        do {
            _ = try await app.syncToSystemCalendar()
            Issue.record("Expected 409 conflict error for re-entrant syncToSystemCalendar")
        } catch let error as NSError {
            #expect(error.code == 409)
        }

        do {
            _ = try await app.clearSystemCalendar()
            Issue.record("Expected 409 conflict error for re-entrant clearSystemCalendar")
        } catch let error as NSError {
            #expect(error.code == 409)
        }
    }

    @Test @MainActor
    func pomodoroTaskMutationsStampUpdatedAt() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-task-ts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("database.json"))
        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json"))
        )

        let task = PomodoroTask(semesterId: app.currentSemester?.id, title: "算法作业", estimatedPomodoros: 1)
        app.addPomodoroTask(task)
        let added = try #require(app.pomodoroTasks.first(where: { $0.id == task.id }))
        let addTS = try #require(added.updatedAt)

        var edited = added
        edited.title = "算法作业 v2"
        app.updatePomodoroTask(edited)
        let updated = try #require(app.pomodoroTasks.first(where: { $0.id == task.id }))
        let updateTS = try #require(updated.updatedAt)
        #expect(updateTS >= addTS)

        app.toggleTaskCompletion(id: task.id)
        let toggled = try #require(app.pomodoroTasks.first(where: { $0.id == task.id }))
        let toggleTS = try #require(toggled.updatedAt)
        #expect(toggled.isCompleted)
        #expect(toggleTS >= updateTS)
    }
}
