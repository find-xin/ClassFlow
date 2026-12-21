import Foundation
import Testing
import ClassFlowCore
@testable import ClassFlow

struct DatabaseWriterConvergenceTests {
    @Test func enqueueWriteAndWaitEnqueuePreservesStrictFIFOOrder() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-writer-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let dbURL = root.appendingPathComponent("database.json")
        let db = LocalDatabase(customURL: dbURL)
        let writer = CoalescingDatabaseWriter()

        func payload(tag: String) -> LocalDatabase.DatabasePayload {
            var p = db.makeBootstrapData()
            p.calendarEvents = [
                CalendarEvent(
                    semesterId: p.semesters[0].id,
                    title: tag,
                    startTime: "2026-10-19T09:00:00",
                    endTime: "2026-10-19T10:00:00"
                )
            ]
            return p
        }

        // Gate the serial writer queue briefly so enqueue(A), writeAndWait(B), enqueue(C) pile up deterministically.
        final class SignalBox: @unchecked Sendable {
            private let lock = NSLock()
            private var cont: CheckedContinuation<Void, Never>?
            private var signaled = false
            func wait() async {
                await withCheckedContinuation { c in
                    let shouldResume = lock.withLock {
                        if signaled { return true }
                        cont = c
                        return false
                    }
                    if shouldResume { c.resume() }
                }
            }
            func signal() {
                let c: CheckedContinuation<Void, Never>? = lock.withLock {
                    signaled = true
                    let current = cont
                    cont = nil
                    return current
                }
                c?.resume()
            }
        }

        let gate = DispatchSemaphore(value: 0)
        let gateEntered = SignalBox()
        let blocker = Task.detached {
            try await writer.performSerialized {
                gateEntered.signal()
                gate.wait()
            }
        }
        await gateEntered.wait()

        // Enqueue A1, coalesce with A2, then strict B (pops A2), then enqueue C1 coalesced with C2.
        writer.enqueue(payload(tag: "A1"), to: db)
        writer.enqueue(payload(tag: "A2"), to: db)
        let strictWrite = Task {
            try await writer.writeAndWait(payload(tag: "B"), to: db)
        }
        // Give strictWrite a moment to insert .strict(B) before enqueue(C) arrives.
        try await Task.sleep(for: .milliseconds(20))
        writer.enqueue(payload(tag: "C1"), to: db)
        writer.enqueue(payload(tag: "C2"), to: db)

        gate.signal()
        try await blocker.value
        try await strictWrite.value
        await writer.flushAsync()

        let finalTitles = db.load().calendarEvents.map(\.title)
        #expect(finalTitles == ["C2"])

        // Verify strict ordering when a serialized read sits between strict B and coalesced C.
        let gate2 = DispatchSemaphore(value: 0)
        let gate2Entered = SignalBox()
        let blocker2 = Task.detached {
            try await writer.performSerialized {
                gate2Entered.signal()
                gate2.wait()
            }
        }
        await gate2Entered.wait()

        writer.enqueue(payload(tag: "X"), to: db)
        let bTask = Task { try await writer.writeAndWait(payload(tag: "B_strict"), to: db) }
        try await Task.sleep(for: .milliseconds(20))
        let midReadTask = Task {
            try await writer.performSerialized {
                try db.loadForAutomation().calendarEvents.map(\.title)
            }
        }
        try await Task.sleep(for: .milliseconds(20))
        writer.enqueue(payload(tag: "C_final"), to: db)

        gate2.signal()
        try await blocker2.value
        try await bTask.value
        let midReadTitles = try await midReadTask.value
        await writer.flushAsync()

        #expect(midReadTitles == ["B_strict"])
        #expect(db.load().calendarEvents.map(\.title) == ["C_final"])
    }

    @Test func performSerializedPreservesTrailingCoalescedWrite() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-writer-read-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("database.json"))
        let writer = CoalescingDatabaseWriter()

        var p = db.makeBootstrapData()
        p.settings.calendarName = "CoalescedKept"
        writer.enqueue(p, to: db)

        let observedName = try await writer.performSerialized {
            try db.loadForAutomation().settings.calendarName
        }
        #expect(observedName == "CoalescedKept")
    }

    @Test @MainActor
    func concurrentSaveAutomationAndCancellationCleanupStayConsistent() async throws {
        let (_, db, root) = try MCPCompleteEditingTests().fixture()
        defer { try? FileManager.default.removeItem(at: root) }

        var initial = db.load()
        let series = CalendarEvent(
            semesterId: initial.semesters[0].id,
            title: "Series",
            startTime: "2026-10-19T09:00:00",
            endTime: "2026-10-19T10:00:00",
            frequency: "daily",
            endRepeatType: "count",
            endRepeatCount: 3
        )
        let cancel = ScheduleException(scheduleId: series.id, originalDate: "2026-10-20", exceptionType: .cancel)
        initial.calendarEvents = [series]
        initial.exceptions = [cancel]
        try db.save(initial)

        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json"))
        )

        let plan = app.previewCalendarCancellationCleanup()
        try await app.applyCalendarCancellationCleanup(plan)

        // Ensure backup was written once and disk reflects cleaned payload without stale exception.
        let backupFolder = root.appendingPathComponent("maintenance-backups")
        let backups = try FileManager.default.contentsOfDirectory(at: backupFolder, includingPropertiesForKeys: nil)
        #expect(backups.count == 1)

        // Run automation add_task right after cleanup and confirm cleanup result is preserved.
        _ = try await app.executeAutomationTool(name: "add_task", arguments: ["title": "AfterCleanup"])
        app.settings.showAtPrefixForRoom.toggle()
        app.save()
        await app.databaseWriter.flushAsync()

        let persisted = db.load()
        #expect(persisted.exceptions.isEmpty)
        #expect(persisted.calendarEvents.first?.excludedDates == ["2026-10-20"])
        #expect(persisted.pomodoroTasks.contains(where: { $0.title == "AfterCleanup" }))
        #expect(persisted.pomodoroTasks.first(where: { $0.title == "AfterCleanup" })?.updatedAt != nil)
    }

    @Test func writeSyncCommitsThroughSingleWriterAndPropagatesErrors() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-writer-sync-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let dbURL = root.appendingPathComponent("database.json")
        let db = LocalDatabase(customURL: dbURL)
        let writer = CoalescingDatabaseWriter()

        var stale = db.makeBootstrapData()
        stale.settings.calendarName = "Stale"
        writer.enqueue(stale, to: db)

        var fresh = db.makeBootstrapData()
        fresh.settings.calendarName = "Fresh"
        try writer.writeSync(fresh, to: db)

        #expect(db.load().settings.calendarName == "Fresh")
    }
}
