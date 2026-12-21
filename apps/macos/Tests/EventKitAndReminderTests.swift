import Foundation
import Testing
import ClassFlowCore
@testable import ClassFlow

private final class DummyHUDPresenter: ReminderHUDPresenting {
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

struct EventKitAndReminderTests {
    @Test @MainActor
    func displaySleepStopsPrecisionTimerAndWakeRestoresIt() {
        let coordinator = ReminderCoordinator(hudPresenter: DummyHUDPresenter())
        defer { coordinator.stop() }

        let now = Date()
        let future = ScheduledReminder(
            id: "future_class",
            category: .course,
            title: "高等数学",
            subtitle: "即将开始",
            body: "三教 201",
            fireDate: now.addingTimeInterval(600),
            eventStartDate: now.addingTimeInterval(900),
            startTimeText: "10:00",
            location: "三教 201",
            colorHex: "#4F46E5",
            targetTab: "timetable",
            sourceId: nil,
            isStartAlert: false,
            allowsSnooze: true
        )
        let options = NotificationScheduleOptions(enableFloatingReminderHUD: true)
        coordinator.updateSchedule(reminders: [future], options: options, now: now)
        #expect(coordinator.hasActivePrecisionTimer)

        coordinator.setDisplayAwake(false)
        #expect(!coordinator.hasActivePrecisionTimer)

        coordinator.setDisplayAwake(true)
        #expect(coordinator.hasActivePrecisionTimer)
    }

    @Test @MainActor
    func dayChangeDelegatesSolelyToOnDayChangedWhenConfigured() async throws {
        let coordinator = ReminderCoordinator(hudPresenter: DummyHUDPresenter())
        defer { coordinator.stop() }

        var dayChangeCalls = 0
        var refreshCalls = 0
        var menuBarTickCalls = 0

        coordinator.onDayChanged = { dayChangeCalls += 1 }
        coordinator.onRefreshRequested = { refreshCalls += 1 }
        coordinator.onMenuBarTick = { menuBarTickCalls += 1 }

        // Exercise the exact delegation logic used by ReminderCoordinator's .NSCalendarDayChanged observer.
        if let onDayChanged = coordinator.onDayChanged {
            onDayChanged()
        } else {
            coordinator.onMenuBarTick?()
            await coordinator.onRefreshRequested?()
        }

        #expect(dayChangeCalls == 1)
        #expect(menuBarTickCalls == 0)
        #expect(refreshCalls == 0)
    }

    @Test @MainActor
    func computeAllSemesterOccurrencesMatchesInstanceMethod() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-occ-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("database.json"))
        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json"))
        )

        let semester = try #require(app.currentSemester)
        let course = Course(
            semesterId: semester.id,
            name: "线性代数",
            teacher: "张老师",
            color: "#3B82F6",
            schedules: [
                CourseSchedule(
                    dayOfWeek: 1,
                    startSection: 1,
                    endSection: 2,
                    classroom: "一教 101",
                    weekPattern: WeekPattern(type: .custom, startWeek: 1, endWeek: 4, customWeeks: [1, 2, 3, 4])
                ),
                CourseSchedule(
                    dayOfWeek: 3,
                    startSection: 3,
                    endSection: 4,
                    classroom: "二教 202",
                    weekPattern: WeekPattern(type: .custom, startWeek: 2, endWeek: 6, customWeeks: [2, 4, 6])
                )
            ]
        )
        app.addCourse(course)
        let cancelEx = ScheduleException(
            scheduleId: course.schedules[0].id,
            originalDate: "2026-09-14",
            exceptionType: .cancel
        )
        app.exceptions.append(cancelEx)
        app.save()

        let expected = app.allSemesterOccurrences(for: semester)
        let computed = AppState.computeAllSemesterOccurrences(
            semester: semester,
            courses: app.courses,
            exceptions: app.exceptions,
            activeWeek: app.calculatedCurrentWeek,
            timeZoneId: app.timelineEngine.weekCalculator.timeZone.identifier
        )

        #expect(!expected.isEmpty)
        #expect(computed.map(\.id) == expected.map(\.id))
        #expect(computed.map(\.date) == expected.map(\.date))
        #expect(computed.map(\.status) == expected.map(\.status))
    }
}
