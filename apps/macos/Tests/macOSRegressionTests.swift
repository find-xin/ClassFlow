import AppKit
import Foundation
import SwiftUI
import Testing
import ClassFlowCore
@testable import ClassFlow

@MainActor
private final class QuietHUDPresenter: ReminderHUDPresenting {
    func present(
        reminder: ScheduledReminder,
        soundOption: ReminderSoundOption,
        onOpen: @escaping () -> Void,
        onSnooze: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void
    ) {}
    func dismiss(id: String) {}
    func dismissAll() {}
}

private actor GatedFocusNotificationService: NotificationServiceProtocol {
    private(set) var events: [String] = []
    private var holdUpsert = false
    private var waiter: CheckedContinuation<Void, Never>?

    func setHoldUpsert(_ hold: Bool) {
        holdUpsert = hold
    }

    func releaseUpsert() {
        let pending = waiter
        waiter = nil
        pending?.resume()
    }

    func snapshot() -> [String] { events }

    func checkAccess() async -> Bool { true }
    func requestAccess() async throws -> Bool { true }
    func schedulePreClassAlerts(occurrences: [TimelineItem], offsetMinutes: Int) async {}
    func scheduleDailyBriefing(todayOccurrences: [TimelineItem], hour: Int, minute: Int) async {}
    func scheduleCalendarAlerts(events: [CalendarEvent], semesters: [Semester], exceptions: [ScheduleException]) async {}
    func cancelClassAlerts() async {}
    func cancelAll() async {}

    func cancelNotifications(withIdentifiers ids: [String]) async {
        events.append("cancel:\(ids.joined(separator: ","))")
    }

    func upsertFocusCompletionNotification(
        _ reminder: ScheduledReminder,
        soundName: String,
        timeSensitive: Bool
    ) async {
        events.append("upsert-start:\(reminder.id)")
        if holdUpsert {
            await withCheckedContinuation { continuation in
                waiter = continuation
            }
        }
        events.append("upsert-end:\(reminder.id)")
    }
}

@Suite("macOSRegressionTests")
struct macOSRegressionTests {
    private func makeTempRoot(_ name: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("classflow-\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    @Test("Focus cancellation is serialized behind an in-flight completion upsert")
    @MainActor
    func focusCancelRunsAfterPendingUpsert() async throws {
        let root = try makeTempRoot("focus-race")
        defer { try? FileManager.default.removeItem(at: root) }

        let service = GatedFocusNotificationService()
        await service.setHoldUpsert(true)
        let coordinator = ReminderCoordinator(hudPresenter: QuietHUDPresenter())
        let app = AppState(
            database: LocalDatabase(customURL: root.appendingPathComponent("db.json")),
            notificationService: service,
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: coordinator
        )

        app.startFocusSession(
            taskId: nil,
            title: "算法训练",
            mode: .pomodoro,
            durationMinutes: 25,
            courseId: nil,
            courseName: nil
        )
        for _ in 0..<200 {
            if await service.snapshot().contains(where: { $0.hasPrefix("upsert-start:") }) { break }
            try? await Task.sleep(for: .milliseconds(5))
        }
        let sessionId = try #require(app.focusSession?.id)
        let focusID = AppState.focusCompletionNotificationId(for: sessionId)

        app.cancelActiveFocusSession()
        try? await Task.sleep(for: .milliseconds(30))
        let beforeRelease = await service.snapshot()
        #expect(beforeRelease.contains(where: { $0.hasPrefix("upsert-start:") }))
        #expect(!beforeRelease.contains(where: { $0.hasPrefix("cancel:") }))

        await service.setHoldUpsert(false)
        await service.releaseUpsert()
        await app.focusNotificationTask?.value

        let after = await service.snapshot()
        let endIndex = try #require(after.firstIndex(where: { $0.hasPrefix("upsert-end:") }))
        let cancelIndex = try #require(after.lastIndex(where: { $0 == "cancel:\(focusID)" }))
        #expect(endIndex < cancelIndex)
    }

    @Test("selectToday updates both week and weekday state")
    @MainActor
    func selectTodaySyncsAgendaState() throws {
        let root = try makeTempRoot("select-today")
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppState(
            database: LocalDatabase(customURL: root.appendingPathComponent("db.json")),
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: ReminderCoordinator(hudPresenter: QuietHUDPresenter())
        )
        app.selectedWeek = 1
        app.selectedDayOfWeek = 1

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let wednesday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 23, minute: 36)))
        app.selectToday(now: wednesday)
        #expect(app.selectedDayOfWeek == 3)
        #expect(app.selectedWeek == app.calculatedCurrentWeek(at: wednesday))
    }

    @Test("Section time validator rejects malformed, inverted and overlapping ranges")
    func sectionTimeValidation() {
        func message(_ ranges: [(start: String, end: String)]) -> String? {
            SectionTimeValidator.errorMessage(sections: ranges)
        }
        #expect(message([]) != nil)
        #expect(message([(start: "08:00", end: "08:45")]) == nil)
        #expect(message([(start: "8:00", end: "08:45")]) != nil)
        #expect(message([(start: "25:00", end: "25:45")]) != nil)
        #expect(message([(start: "09:00", end: "08:00")]) != nil)
        #expect(message([(start: "08:00", end: "08:45"), (start: "08:30", end: "09:15")]) != nil)
        #expect(message([(start: "08:00", end: "08:45"), (start: "08:50", end: "09:35")]) == nil)
    }

    @Test("Reminder and course preset colors meet WCAG contrast for preferred foreground")
    @MainActor
    func preferredForegroundContrast() {
        let presets = [
            "#FF5A5F", "#4F46E5", "#0EA5E9", "#10B981", "#8B5CF6", "#F59E0B", "#EC4899", "#64748B",
            "#5B7FB5", "#56A3A6", "#E37B75", "#8E7DBE", "#E8A87C", "#7BB38E", "#C38D9E", "#457B9D", "#E86C62"
        ]
        func linear(_ c: CGFloat) -> CGFloat {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        func luminance(_ color: NSColor) -> CGFloat {
            0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
        }
        func contrast(_ foreground: Color, backgroundHex: String) -> CGFloat {
            let background = NSColor(Color(hex: backgroundHex)).usingColorSpace(.sRGB)!
            let rawForeground = NSColor(foreground).usingColorSpace(.sRGB)!
            let alpha = rawForeground.alphaComponent
            let red = rawForeground.redComponent * alpha + background.redComponent * (1 - alpha)
            let green = rawForeground.greenComponent * alpha + background.greenComponent * (1 - alpha)
            let blue = rawForeground.blueComponent * alpha + background.blueComponent * (1 - alpha)
            let l1 = luminance(background)
            let l2 = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
            return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
        }
        for hex in presets {
            let preferred = contrast(Color.preferredForeground(onHex: hex), backgroundHex: hex)
            #expect(preferred >= 4.5, "Low preferred foreground contrast for \(hex): \(preferred)")
            let resolved = contrast(Color.resolvedAppearance(hex: hex).foreground, backgroundHex: hex)
            #expect(resolved >= 4.5, "Low resolved foreground contrast for \(hex): \(resolved)")
        }
    }

    @Test("Immediate focus completion request ID cannot collide with the fallback cancel ID")
    func immediateFocusNotificationIdentifierIsDistinct() {
        let base = "classflow_focus_complete_ABC"
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let immediate = NotificationService.immediateDeliveryIdentifier(for: base, now: now)
        #expect(immediate != base)
        #expect(immediate.hasPrefix(base))
        #expect(NotificationService.immediateDeliveryIdentifier(for: base, now: now.addingTimeInterval(0.01)) != immediate)
    }

    @Test("MCP date validation accepts strict ISO dates and rejects malformed ones")
    func mcpDateValidation() throws {
        let root = try makeTempRoot("mcp-date")
        defer { try? FileManager.default.removeItem(at: root) }
        let handlers = MCPToolHandlers(
            database: LocalDatabase(customURL: root.appendingPathComponent("db.json")),
            enablesAppIntegration: false
        )
        try handlers.validateDate("2026-12-16")
        #expect(throws: Error.self) { try handlers.validateDate("2026-02-30") }
        #expect(throws: Error.self) { try handlers.validateDate("2026-2-03") }
        #expect(throws: Error.self) { try handlers.validateDate("20261216") }
    }
}
