import Foundation
import Testing
import ClassFlowCore
@testable import ClassFlow

@Suite("macOS parity and audit regression tests", .serialized)
struct MacOSParityAndAuditTests {
    private struct Fixture {
        let root: URL
        let database: LocalDatabase
        let app: AppState

        @MainActor
        init(
            semesters: [Semester]? = nil,
            courses: [Course] = [],
            exceptions: [ScheduleException] = [],
            calendarEvents: [CalendarEvent] = [],
            pomodoroTasks: [PomodoroTask] = []
        ) throws {
            let root = FileManager.default.temporaryDirectory
                .appendingPathComponent("classflow-parity-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let db = LocalDatabase(customURL: root.appendingPathComponent("database.json"))
            let targetSemesters = semesters ?? [
                Semester(
                    name: "2026 秋季",
                    startDate: "2026-10-19",
                    endDate: "2027-02-07",
                    totalWeeks: 16,
                    isCurrent: true
                )
            ]
            try db.save(LocalDatabase.DatabasePayload(
                semesters: targetSemesters,
                courses: courses,
                exceptions: exceptions,
                pomodoroTasks: pomodoroTasks,
                calendarEvents: calendarEvents
            ))
            let app = AppState(
                database: db,
                notificationService: MockNotificationService(),
                widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json"))
            )
            self.root = root
            self.database = db
            self.app = app
        }

        @MainActor
        func cleanup() {
            app.flushPendingSaves()
            try? FileManager.default.removeItem(at: root)
        }
    }

    @MainActor
    private func recordedOperations(from app: AppState) async throws -> [SyncOperation] {
        let storage = MockStorageProvider()
        _ = try await app.executeCloudSync(storage: storage)
        let prefix = "devices/\(app.syncEngine.deviceId)/revisions/"
        let objects = try await storage.listObjects(prefix: prefix)
        let decoder = JSONDecoder()
        var ops: [SyncOperation] = []
        for obj in objects {
            let data = try await storage.readObject(path: obj.key)
            ops.append(try decoder.decode(SyncOperation.self, from: data))
        }
        return ops
    }

    @Test("setFocusTargetTitle trims, creates, reuses, filters semester/completion, and truncates to 80 chars")
    @MainActor
    func focusTargetTitleLifecycle() throws {
        let currentSem = Semester(name: "当前学期", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)
        let otherSem = Semester(name: "其他学期", startDate: "2026-03-02", endDate: "2026-06-21", totalWeeks: 16, isCurrent: false)
        let completedTask = PomodoroTask(
            semesterId: currentSem.id,
            title: "已完成任务",
            estimatedPomodoros: 1,
            isCompleted: true,
            priority: .low
        )
        let otherSemTask = PomodoroTask(
            semesterId: otherSem.id,
            title: "跨学期任务",
            estimatedPomodoros: 3,
            isCompleted: false,
            priority: .high
        )
        let fixture = try Fixture(
            semesters: [currentSem, otherSem],
            pomodoroTasks: [completedTask, otherSemTask]
        )
        defer { fixture.cleanup() }
        let app = fixture.app

        #expect(app.setFocusTargetTitle("") == nil)
        #expect(app.setFocusTargetTitle("   \n\t  ") == nil)
        #expect(app.pomodoroTasks.count == 2)
        #expect(app.activePomodoroTaskId == nil)

        // Creates a new 2-pomodoro medium-priority task inserted at index 0 and activates it.
        let created = try #require(app.setFocusTargetTitle("  刷题复习  "))
        #expect(created.title == "刷题复习")
        #expect(created.estimatedPomodoros == 2)
        #expect(created.priority == .medium)
        #expect(created.semesterId == currentSem.id)
        #expect(app.pomodoroTasks.first?.id == created.id)
        #expect(app.activePomodoroTaskId == created.id)
        #expect(app.pomodoroTasks.count == 3)

        // Repeating the same unfinished title reuses the existing task without creating a duplicate.
        let reused = try #require(app.setFocusTargetTitle("刷题复习"))
        #expect(reused.id == created.id)
        #expect(app.pomodoroTasks.count == 3)

        // Ignores completed task with the same title.
        let recreatedFromCompleted = try #require(app.setFocusTargetTitle("已完成任务"))
        #expect(recreatedFromCompleted.id != completedTask.id)
        #expect(!recreatedFromCompleted.isCompleted)
        #expect(recreatedFromCompleted.semesterId == currentSem.id)
        #expect(app.pomodoroTasks.first?.id == recreatedFromCompleted.id)

        // Ignores unfinished task belonging to a different semester.
        let recreatedFromOtherSem = try #require(app.setFocusTargetTitle("跨学期任务"))
        #expect(recreatedFromOtherSem.id != otherSemTask.id)
        #expect(recreatedFromOtherSem.semesterId == currentSem.id)
        #expect(app.activePomodoroTaskId == recreatedFromOtherSem.id)

        // Truncates titles longer than 80 characters to exactly 80 characters.
        let longTitle = String(repeating: "学", count: 95)
        let truncated = try #require(app.setFocusTargetTitle(longTitle))
        #expect(truncated.title.count == 80)
        #expect(truncated.title == String(repeating: "学", count: 80))
    }

    @Test(".classflow REPLACE import tombstones removed schedules on retained courses")
    @MainActor
    func classFlowReplaceTombstonesRemovedSchedules() async throws {
        let sem = Semester(name: "2026 秋季", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)
        let keptCourseId = UUID()
        let keptSchedule = CourseSchedule(courseId: keptCourseId, dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "A101")
        let removedSchedule = CourseSchedule(courseId: keptCourseId, dayOfWeek: 3, startSection: 3, endSection: 4, classroom: "A102")
        let keptCourse = Course(id: keptCourseId, semesterId: sem.id, name: "高等数学", schedules: [keptSchedule, removedSchedule])

        let removedCourseId = UUID()
        let removedCourseSchedule = CourseSchedule(courseId: removedCourseId, dayOfWeek: 5, startSection: 1, endSection: 2, classroom: "B201")
        let removedCourse = Course(id: removedCourseId, semesterId: sem.id, name: "线性代数", schedules: [removedCourseSchedule])

        let fixture = try Fixture(semesters: [sem], courses: [keptCourse, removedCourse])
        defer { fixture.cleanup() }
        let app = fixture.app

        var retainedImportCourse = keptCourse
        retainedImportCourse.schedules = [keptSchedule]
        let backupData = try ClassFlowBackupService().exportBackup(
            semesters: [sem],
            courses: [retainedImportCourse],
            exceptions: [],
            calendarEvents: []
        )

        app.stageClassFlowImport(from: backupData)
        app.commitClassFlowImport(mode: .replace)

        #expect(app.courses.map(\.id) == [keptCourseId])
        #expect(app.courses.first?.schedules.map(\.id) == [keptSchedule.id])

        // Tombstones include removed schedule on retained course, plus removed course and its schedule.
        #expect(app.tombstones.contains { $0.entityType == "schedule" && $0.entityId == removedSchedule.id.uuidString })
        #expect(app.tombstones.contains { $0.entityType == "schedule" && $0.entityId == removedCourseSchedule.id.uuidString })
        #expect(app.tombstones.contains { $0.entityType == "course" && $0.entityId == removedCourseId.uuidString })
        #expect(!app.tombstones.contains { $0.entityType == "schedule" && $0.entityId == keptSchedule.id.uuidString })
        #expect(!app.tombstones.contains { $0.entityType == "course" && $0.entityId == keptCourseId.uuidString })

        let ops = try await recordedOperations(from: app)
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "schedule" && $0.entityId == removedSchedule.id })
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "schedule" && $0.entityId == removedCourseSchedule.id })
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "course" && $0.entityId == removedCourseId })
        #expect(!ops.contains { $0.action == "DELETE" && $0.entityType == "schedule" && $0.entityId == keptSchedule.id })
        #expect(!ops.contains { $0.action == "DELETE" && $0.entityType == "course" && $0.entityId == keptCourseId })
    }

    @Test("Overwriting exceptions on same slot removes old entries and records tombstones and DELETE ops")
    @MainActor
    func replaceExceptionsForSameSlot() async throws {
        let sem = Semester(name: "2026 秋季", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)
        let courseId = UUID()
        let schedule = CourseSchedule(courseId: courseId, dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "C101")
        let course = Course(id: courseId, semesterId: sem.id, name: "大学物理", schedules: [schedule])
        let event = CalendarEvent(
            semesterId: sem.id,
            title: "组会",
            startTime: "2026-10-19T14:00:00",
            endTime: "2026-10-19T15:00:00",
            frequency: "daily",
            startDate: "2026-10-19"
        )
        let fixture = try Fixture(semesters: [sem], courses: [course], calendarEvents: [event])
        defer { fixture.cleanup() }
        let app = fixture.app

        // 1. Repeated cancelCalendarEvent on same (event.id, date) replaces old exception.
        app.cancelCalendarEvent(id: event.id, occurrenceDate: "2026-10-19")
        let firstEventEx = try #require(app.exceptions.first { $0.scheduleId == event.id && $0.originalDate == "2026-10-19" })
        app.cancelCalendarEvent(id: event.id, occurrenceDate: "2026-10-19")
        let eventSlotExceptions = app.exceptions.filter { $0.scheduleId == event.id && $0.originalDate == "2026-10-19" }
        #expect(eventSlotExceptions.count == 1)
        let secondEventEx = try #require(eventSlotExceptions.first)
        #expect(secondEventEx.id != firstEventEx.id)
        #expect(app.tombstones.contains { $0.entityType == "exception" && $0.entityId == firstEventEx.id.uuidString })

        // 2. cancelSchedule -> applyMutation -> cancelSchedule on same (schedule.id, date) never stacks duplicates.
        app.cancelSchedule(courseId: courseId, scheduleId: schedule.id, scope: .thisOnly, occurrenceDate: "2026-10-19")
        let firstCourseEx = try #require(app.exceptions.first { $0.scheduleId == schedule.id && $0.originalDate == "2026-10-19" })

        app.applyMutation(
            courseId: courseId,
            scheduleId: schedule.id,
            scope: .thisOnly,
            occurrenceDate: "2026-10-19",
            updatedDayOfWeek: 1,
            updatedStartSection: 3,
            updatedEndSection: 4,
            updatedClassroom: "C202"
        )
        let afterMutationSlot = app.exceptions.filter { $0.scheduleId == schedule.id && $0.originalDate == "2026-10-19" }
        #expect(afterMutationSlot.count == 1)
        let secondCourseEx = try #require(afterMutationSlot.first)
        #expect(secondCourseEx.id != firstCourseEx.id)
        #expect(app.tombstones.contains { $0.entityType == "exception" && $0.entityId == firstCourseEx.id.uuidString })

        app.cancelSchedule(courseId: courseId, scheduleId: schedule.id, scope: .thisOnly, occurrenceDate: "2026-10-19")
        let afterSecondCancelSlot = app.exceptions.filter { $0.scheduleId == schedule.id && $0.originalDate == "2026-10-19" }
        #expect(afterSecondCancelSlot.count == 1)
        let thirdCourseEx = try #require(afterSecondCancelSlot.first)
        #expect(thirdCourseEx.id != secondCourseEx.id)
        #expect(app.tombstones.contains { $0.entityType == "exception" && $0.entityId == secondCourseEx.id.uuidString })

        let ops = try await recordedOperations(from: app)
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "exception" && $0.entityId == firstEventEx.id })
        #expect(ops.contains { $0.action == "INSERT" && $0.entityType == "exception" && $0.entityId == secondEventEx.id })
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "exception" && $0.entityId == firstCourseEx.id })
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "exception" && $0.entityId == secondCourseEx.id })
        #expect(ops.contains { $0.action == "INSERT" && $0.entityType == "exception" && $0.entityId == thirdCourseEx.id })
    }

    @Test("deleteCalendarEvent tombstones exceptions for full delete and .thisAndFuture")
    @MainActor
    func deleteCalendarEventTombstonesExceptions() async throws {
        let sem = Semester(name: "2026 秋季", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)

        let fullEvent = CalendarEvent(
            semesterId: sem.id,
            title: "全量删除日程",
            startTime: "2026-10-19T09:00:00",
            endTime: "2026-10-19T10:00:00",
            frequency: "daily",
            startDate: "2026-10-19"
        )
        let fullEx = ScheduleException(scheduleId: fullEvent.id, originalDate: "2026-10-20", exceptionType: .cancel, reason: "取消")

        let seriesEvent = CalendarEvent(
            semesterId: sem.id,
            title: "未来删除日程",
            startTime: "2026-10-19T11:00:00",
            endTime: "2026-10-19T12:00:00",
            frequency: "daily",
            startDate: "2026-10-19"
        )
        let exBefore = ScheduleException(scheduleId: seriesEvent.id, originalDate: "2026-10-19", exceptionType: .cancel, reason: "历史取消")
        let exOn = ScheduleException(scheduleId: seriesEvent.id, originalDate: "2026-10-21", exceptionType: .cancel, reason: "当日取消")
        let exAfter = ScheduleException(scheduleId: seriesEvent.id, originalDate: "2026-10-22", exceptionType: .cancel, reason: "未来取消")

        let fixture = try Fixture(
            semesters: [sem],
            exceptions: [fullEx, exBefore, exOn, exAfter],
            calendarEvents: [fullEvent, seriesEvent]
        )
        defer { fixture.cleanup() }
        let app = fixture.app

        app.deleteCalendarEvent(id: fullEvent.id)
        #expect(!app.exceptions.contains { $0.id == fullEx.id })
        #expect(app.tombstones.contains { $0.entityType == "exception" && $0.entityId == fullEx.id.uuidString })
        #expect(app.tombstones.contains { $0.entityType == "calendarEvent" && $0.entityId == fullEvent.id.uuidString })

        app.deleteCalendarEvent(id: seriesEvent.id, scope: .thisAndFuture, occurrenceDate: "2026-10-21")
        #expect(app.exceptions.contains { $0.id == exBefore.id })
        #expect(!app.exceptions.contains { $0.id == exOn.id })
        #expect(!app.exceptions.contains { $0.id == exAfter.id })
        #expect(!app.tombstones.contains { $0.entityType == "exception" && $0.entityId == exBefore.id.uuidString })
        #expect(app.tombstones.contains { $0.entityType == "exception" && $0.entityId == exOn.id.uuidString })
        #expect(app.tombstones.contains { $0.entityType == "exception" && $0.entityId == exAfter.id.uuidString })

        let ops = try await recordedOperations(from: app)
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "exception" && $0.entityId == fullEx.id })
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "exception" && $0.entityId == exOn.id })
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "exception" && $0.entityId == exAfter.id })
        #expect(!ops.contains { $0.action == "DELETE" && $0.entityType == "exception" && $0.entityId == exBefore.id })
    }

    @Test("updateCalendarEvent removing excludedDates rotates UUID and records UPDATE exception ops")
    @MainActor
    func updateCalendarEventRotationMigratesExceptionsAndRecordsUpdateOp() async throws {
        let sem = Semester(name: "2026 秋季", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)
        let original = CalendarEvent(
            semesterId: sem.id,
            title: "晨跑",
            startTime: "2026-10-19T07:00:00",
            endTime: "2026-10-19T07:30:00",
            frequency: "daily",
            startDate: "2026-10-19",
            excludedDates: ["2026-10-20"]
        )
        let linkedEx = ScheduleException(scheduleId: original.id, originalDate: "2026-10-21", exceptionType: .cancel, reason: "下雨")
        let fixture = try Fixture(semesters: [sem], exceptions: [linkedEx], calendarEvents: [original])
        defer { fixture.cleanup() }
        let app = fixture.app

        var edited = original
        edited.excludedDates = []
        app.updateCalendarEvent(edited, preserveExclusions: false)

        let replacement = try #require(app.calendarEvents.first)
        #expect(replacement.id != original.id)
        #expect(replacement.excludedDates.isEmpty)
        #expect(app.tombstones.contains { $0.entityType == "calendarEvent" && $0.entityId == original.id.uuidString })
        #expect(!app.tombstones.contains { $0.entityType == "calendarEvent" && $0.entityId == replacement.id.uuidString })

        let migrated = try #require(app.exceptions.first { $0.id == linkedEx.id })
        #expect(migrated.scheduleId == replacement.id)

        let ops = try await recordedOperations(from: app)
        let updateExOp = try #require(ops.first { $0.action == "UPDATE" && $0.entityType == "exception" && $0.entityId == linkedEx.id })
        let decodedPayload = try JSONDecoder().decode(ScheduleException.self, from: try #require(updateExOp.payload))
        #expect(decodedPayload.scheduleId == replacement.id)
        #expect(ops.contains { $0.action == "DELETE" && $0.entityType == "calendarEvent" && $0.entityId == original.id })
        #expect(ops.contains { $0.action == "INSERT" && $0.entityType == "calendarEvent" && $0.entityId == replacement.id })
    }

    @Test("MCP editTask clears target_minutes with null or 0 while rejecting invalid values")
    func mcpEditTaskClearsTargetMinutes() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("classflow-mcp-task-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let sem = Semester(name: "Test", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)
        let task = PomodoroTask(semesterId: sem.id, title: "整理笔记", targetMinutes: 45)
        try db.save(LocalDatabase.DatabasePayload(semesters: [sem], pomodoroTasks: [task]))

        let handlers = MCPToolHandlers(database: db, enablesAppIntegration: false)
        try MCPServer(handlers: handlers).validateEditingArguments(
            name: "update_task",
            arguments: ["task_id": task.id.uuidString, "target_minutes": NSNull()]
        )

        _ = try handlers.editTask(arguments: ["task_id": task.id.uuidString, "target_minutes": NSNull()])
        let afterNull = try #require(db.load().pomodoroTasks.first)
        #expect(afterNull.targetMinutes == nil)
        #expect(afterNull.estimatedPomodoros == 2)

        _ = try handlers.editTask(arguments: ["task_id": task.id.uuidString, "target_minutes": 75])
        let afterPositive = try #require(db.load().pomodoroTasks.first)
        #expect(afterPositive.targetMinutes == 75)
        #expect(afterPositive.estimatedPomodoros == 3)

        _ = try handlers.editTask(arguments: ["task_id": task.id.uuidString, "target_minutes": 0])
        let afterZero = try #require(db.load().pomodoroTasks.first)
        #expect(afterZero.targetMinutes == nil)
        #expect(afterZero.estimatedPomodoros == 3)

        #expect(throws: Error.self) {
            try handlers.editTask(arguments: ["task_id": task.id.uuidString, "target_minutes": -5])
        }
        #expect(throws: Error.self) {
            try handlers.editTask(arguments: ["task_id": task.id.uuidString, "target_minutes": "abc"])
        }
        #expect(throws: Error.self) {
            try handlers.editTask(arguments: ["task_id": task.id.uuidString, "target_minutes": false])
        }
    }

    @Test("CloudSettings providerType == \"none\" safely disables storage provider resolution")
    @MainActor
    func cloudProviderNoneDisablesSync() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanup() }

        let defaults = CloudSettings.defaults
        let key = "sync_provider_type"
        let previousValue = defaults.object(forKey: key)
        defaults.set("none", forKey: key)
        defer {
            if let previousValue {
                defaults.set(previousValue, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }

        let resolved = await fixture.app.resolveConfiguredStorageProvider()
        #expect(resolved == nil)

        let handlers = MCPToolHandlers(database: fixture.database, enablesAppIntegration: false)
        var threwDisabledError = false
        do {
            _ = try await handlers.triggerCloudSync()
        } catch {
            threwDisabledError = error.localizedDescription.contains("云同步已关闭")
        }
        #expect(threwDisabledError)
    }

    @Test("Widget deep link resolves occurrences across weeks and clears stale selection on miss")
    @MainActor
    func widgetDeepLinkResolvesAcrossWeeksAndClearsStaleSelection() throws {
        let sem = Semester(
            name: "2026 秋季",
            startDate: "2026-10-19",
            endDate: "2027-02-07",
            totalWeeks: 16,
            isCurrent: true
        )
        let sched = CourseSchedule(
            dayOfWeek: 2,
            startSection: 3,
            endSection: 4,
            classroom: "一教 302",
            weekPattern: .range(start: 1, end: 16)
        )
        let course = Course(semesterId: sem.id, name: "编译原理", schedules: [sched])
        let fixture = try Fixture(semesters: [sem], courses: [course])
        defer { fixture.cleanup() }
        let app = fixture.app

        // App is currently viewing week 1 while widget links to week 3 Tuesday (2026-11-03).
        app.selectedWeek = 1
        let week3Id = "course_occ_\(sched.id.uuidString)_2026-11-03"
        let week3URL = try #require(URL(string: "classflow://occurrence?id=\(week3Id)"))
        app.handleDeepLink(week3URL)

        #expect(app.selectedWeek == 3)
        #expect(app.selectedDayOfWeek == 2)
        #expect(app.selectedOccurrence?.id == week3Id)

        // UUID fallback with embedded week 4 date (e.g. stale day suffix in week 4) resolves week 4, not week 1.
        app.selectedWeek = 1
        let staleWeek4Id = "course_occ_\(sched.id.uuidString)_2026-11-11"
        let staleWeek4URL = try #require(URL(string: "classflow://occurrence?id=\(staleWeek4Id)"))
        app.handleDeepLink(staleWeek4URL)

        #expect(app.selectedWeek == 4)
        #expect(app.selectedOccurrence?.date == "2026-11-10")

        // Unmatched deep link clears stale selectedOccurrence so no unrelated popover remains open.
        let missingURL = try #require(URL(string: "classflow://occurrence?id=course_occ_\(UUID().uuidString)_2026-11-10"))
        app.handleDeepLink(missingURL)

        #expect(app.selectedOccurrence == nil)
        #expect(app.settings.selectedTab == "timetable")
    }

    @Test("MCP list_calendar_events and CalendarAlertPlan safely handle pre-semester dates")
    func preSemesterCalendarEventsAndAlerts() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("classflow-presem-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let sem = Semester(name: "Fall", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)
        var ev = CalendarEvent(
            semesterId: sem.id,
            title: "开学前例会",
            startTime: "2026-10-10 14:00",
            endTime: "2026-10-10 15:00",
            alertMinutesBefore: 15,
            startDate: "2026-10-10"
        )
        ev.reminderConfigured = true
        try db.save(LocalDatabase.DatabasePayload(semesters: [sem], calendarEvents: [ev]))

        let handlers = MCPToolHandlers(database: db, enablesAppIntegration: false)
        let listed = handlers.listCalendarEvents(date: "2026-10-10")
        #expect(listed.count == 1)
        #expect(listed.first?["title"] as? String == "开学前例会")

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let now = try #require(FastISODate.parseDate("2026-10-10 10:00", format: "yyyy-MM-dd HH:mm", timeZone: cal.timeZone))
        let planned = CalendarAlertPlan.make(
            events: [ev],
            semesters: [sem],
            exceptions: [],
            now: now,
            defaultAlertMinutes: 15,
            allDayAlertHour: 8,
            allDayAlertMinute: 0,
            calendar: cal
        )
        #expect(planned.count == 1)
        #expect(planned.first?.title.contains("开学前例会") == true)
    }
}
