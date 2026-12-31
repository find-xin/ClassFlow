import Foundation
import os
import Testing
import ClassFlowCore
@testable import ClassFlow

@MainActor
private final class SpyReminderHUDPresenter: ReminderHUDPresenting {
    var presented: [(reminder: ScheduledReminder, sound: ReminderSoundOption)] = []
    var dismissedAllCount = 0

    func present(
        reminder: ScheduledReminder,
        soundOption: ReminderSoundOption,
        onOpen: @escaping () -> Void,
        onSnooze: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        presented.append((reminder, soundOption))
    }

    func dismiss(id: String) {}

    func dismissAll() {
        dismissedAllCount += 1
    }
}

@Suite("NotificationExperienceTests", .serialized)
struct NotificationExperienceTests {
    private func makeFormatter() -> DateFormatter {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df
    }

    @Test("Course alerts support both pre-class offset and start-time secondary alert")
    func coursePreAndStartAlerts() throws {
        let df = makeFormatter()
        let now = try #require(df.date(from: "2026-10-19 07:30"))
        let item = TimelineItem(
            id: "course_1",
            title: "高等数学",
            location: "三教 201",
            date: "2026-10-19",
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2,
            startTime: "08:00",
            endTime: "09:35",
            weekNumber: 1,
            isCurrentWeek: true,
            status: .normal,
            teacher: "张教授"
        )

        let alerts = CourseNotificationPlan.alerts(
            occurrences: [item],
            offsetMinutes: 15,
            includeStartAlert: true,
            now: now
        )
        #expect(alerts.count == 2)
        #expect(df.string(from: alerts[0].fireDate) == "2026-10-19 07:45")
        #expect(alerts[0].title == "即将上课：高等数学")
        #expect(alerts[0].isStartAlert == false)
        #expect(df.string(from: alerts[1].fireDate) == "2026-10-19 08:00")
        #expect(alerts[1].title == "开始上课：高等数学")
        #expect(alerts[1].isStartAlert == true)
    }

    @Test("All-day calendar events trigger in the morning instead of 23:45 the previous night")
    func allDayEventFiresInMorning() throws {
        let df = makeFormatter()
        let now = try #require(df.date(from: "2026-10-19 07:00"))
        let semester = Semester(name: "Fall", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)

        let allDay = CalendarEvent(
            semesterId: semester.id,
            title: "期中论文截止",
            startTime: "2026-10-20 00:00",
            endTime: "2026-10-20 23:59",
            isAllDay: true,
            location: "教务系统",
            alertMinutesBefore: 15,
            frequency: "none",
            startDate: "2026-10-20"
        )

        let plans = CalendarAlertPlan.make(
            events: [allDay],
            semesters: [semester],
            exceptions: [],
            now: now,
            allDayAlertHour: 8,
            allDayAlertMinute: 30
        )
        #expect(plans.count == 1)
        #expect(df.string(from: plans[0].fireDate) == "2026-10-20 08:30")
        let reminder = plans[0].toScheduledReminder()
        #expect(reminder.title == "今日日程：期中论文截止")
        #expect(reminder.subtitle?.contains("全天") == true)
    }

    @Test("Calendar alerts respect explicit no-reminder while falling back for legacy unconfigured events")
    func calendarLegacyFallbackVsExplicitNone() throws {
        let df = makeFormatter()
        let now = try #require(df.date(from: "2026-10-19 07:00"))
        let semester = Semester(name: "Fall", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)

        var legacyEvent = CalendarEvent(
            semesterId: semester.id,
            title: "旧版同步日程",
            startTime: "2026-10-19 14:00",
            endTime: "2026-10-19 15:00",
            location: "会议室 A",
            alertMinutesBefore: nil,
            frequency: "none",
            startDate: "2026-10-19"
        )
        legacyEvent.reminderConfigured = nil

        var explicitNone = CalendarEvent(
            semesterId: semester.id,
            title: "明确免打扰日程",
            startTime: "2026-10-19 16:00",
            endTime: "2026-10-19 17:00",
            alertMinutesBefore: nil,
            frequency: "none",
            startDate: "2026-10-19"
        )
        explicitNone.alertMinutesBefore = nil // sets reminderConfigured = true

        let plans = CalendarAlertPlan.make(
            events: [legacyEvent, explicitNone],
            semesters: [semester],
            exceptions: [],
            now: now,
            defaultAlertMinutes: 15
        )
        #expect(plans.count == 1)
        #expect(plans[0].title == "旧版同步日程")
        #expect(df.string(from: plans[0].fireDate) == "2026-10-19 13:45")
        let reminder = plans[0].toScheduledReminder()
        #expect(reminder.body.contains("14:00"))
        #expect(reminder.body.contains("会议室 A"))
    }

    @Test("Task due alerts schedule timed and date-only incomplete tasks")
    func taskDueAlerts() throws {
        let df = makeFormatter()
        let now = try #require(df.date(from: "2026-10-19 07:00"))
        let tasks = [
            PomodoroTask(title: "提交实验报告", dueDate: "2026-10-19 18:00"),
            PomodoroTask(title: "整理复习提纲", dueDate: "2026-10-20"),
            PomodoroTask(title: "已完成任务", isCompleted: true, dueDate: "2026-10-19 12:00")
        ]

        let alerts = TaskAlertPlan.make(
            tasks: tasks,
            offsetMinutes: 30,
            allDayAlertHour: 9,
            allDayAlertMinute: 0,
            now: now
        )
        #expect(alerts.count == 2)
        #expect(alerts[0].title == "待办提醒：提交实验报告")
        #expect(df.string(from: alerts[0].fireDate) == "2026-10-19 17:30")
        #expect(alerts[1].title == "待办提醒：整理复习提纲")
        #expect(df.string(from: alerts[1].fireDate) == "2026-10-20 09:00")
    }

    @Test("Unified morning briefing summarizes calendar events and tasks even on days with zero courses")
    func unifiedMorningBriefingIncludesEventsAndTasks() throws {
        let df = makeFormatter()
        let now = try #require(df.date(from: "2026-10-19 06:30"))
        let semester = Semester(name: "Fall", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)

        let event = CalendarEvent(
            semesterId: semester.id,
            title: "实验室组会",
            startTime: "2026-10-19 14:00",
            endTime: "2026-10-19 15:30",
            location: "科研楼 402",
            alertMinutesBefore: 15,
            frequency: "none",
            startDate: "2026-10-19"
        )
        let task = PomodoroTask(title: "写周报", dueDate: "2026-10-19 20:00")

        let briefings = CourseNotificationPlan.unifiedBriefings(
            courseOccurrences: [],
            events: [event],
            tasks: [task],
            semesters: [semester],
            exceptions: [],
            hour: 7,
            minute: 30,
            now: now
        )
        let todayBriefing = try #require(briefings.first)
        #expect(todayBriefing.subtitle?.contains("1 个日程") == true)
        #expect(todayBriefing.subtitle?.contains("1 项待办到期") == true)
        #expect(todayBriefing.body.contains("实验室组会"))
        #expect(todayBriefing.body.contains("写周报"))
        #expect(!todayBriefing.body.contains("好好休息"))
    }

    @Test("MCP add and batch import default to settings.defaultCalendarAlertMinutes unless null is explicitly passed")
    func mcpDefaultCalendarReminders() throws {
        let (server, db, root) = try MCPCompleteEditingTests().fixture()
        defer { try? FileManager.default.removeItem(at: root) }

        _ = try server.invokeTool(name: "add_calendar_event", arguments: [
            "title": "默认提醒组会", "date": "2026-10-25", "start_time": "14:00", "end_time": "15:00"
        ])
        _ = try server.invokeTool(name: "add_calendar_event", arguments: [
            "title": "静音组会", "date": "2026-10-25", "start_time": "16:00", "end_time": "17:00", "alert_minutes_before": NSNull()
        ])
        let handler = MCPToolHandlers(database: db, enablesAppIntegration: false)
        _ = try handler.importCalendarEvents(arguments: [
            "batch_id": "reminder-defaults",
            "events": [
                ["title": "批量默认提醒", "date": "2026-10-26", "start_time": "09:00", "end_time": "10:00"],
                ["title": "批量静音", "date": "2026-10-26", "start_time": "11:00", "end_time": "12:00", "alert_minutes_before": NSNull()]
            ]
        ])

        let events = db.load().calendarEvents
        #expect(events.first(where: { $0.title == "默认提醒组会" })?.alertMinutesBefore == 15)
        #expect(events.first(where: { $0.title == "静音组会" })?.alertMinutesBefore == nil)
        #expect(events.first(where: { $0.title == "批量默认提醒" })?.alertMinutesBefore == 15)
        #expect(events.first(where: { $0.title == "批量静音" })?.alertMinutesBefore == nil)
    }

    @Test @MainActor
    func coordinatorFiresOnceRespectsGraceWindowAndSupportsSnooze() async throws {
        let df = makeFormatter()
        let base = try #require(df.date(from: "2026-10-19 07:45"))
        let spy = SpyReminderHUDPresenter()
        let coordinator = ReminderCoordinator(hudPresenter: spy)
        let options = NotificationScheduleOptions(soundName: "Hero", enableFloatingReminderHUD: true)

        let dueItem = ScheduledReminder(
            id: "due_1",
            category: .course,
            title: "即将上课：操作系统",
            body: "08:00 上课",
            fireDate: base
        )
        let staleItem = ScheduledReminder(
            id: "stale_1",
            category: .calendarEvent,
            title: "过期日程",
            body: "很久以前",
            fireDate: base.addingTimeInterval(-600) // 10 minutes old > 5m grace window
        )

        coordinator.updateSchedule(reminders: [dueItem, staleItem], options: options, now: base)
        let firstFire = coordinator.pollDue(now: base.addingTimeInterval(30))
        #expect(firstFire.map(\.id) == ["due_1"])
        #expect(spy.presented.count == 1)
        #expect(spy.presented[0].sound == .hero)

        // Second poll must not duplicate already-fired reminders.
        let secondFire = coordinator.pollDue(now: base.addingTimeInterval(60))
        #expect(secondFire.isEmpty)
        #expect(spy.presented.count == 1)

        // Snoozing schedules a new reminder 5 minutes later.
        let snoozed = dueItem.snoozed(byMinutes: 5, from: base.addingTimeInterval(60))
        coordinator.enqueueSnooze(snoozed, options: options, now: base.addingTimeInterval(60))
        #expect(coordinator.pollDue(now: base.addingTimeInterval(200)).isEmpty)
        let snoozeFired = coordinator.pollDue(now: base.addingTimeInterval(365))
        #expect(snoozeFired.count == 1)
        #expect(spy.presented.count == 2)
    }

    @Test @MainActor
    func appStateSnoozeAndSettingsPersistenceRoundTrip() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let mockService = MockNotificationService()
        let spyHUD = SpyReminderHUDPresenter()
        let coordinator = ReminderCoordinator(hudPresenter: spyHUD)

        let app = AppState(
            database: db,
            notificationService: mockService,
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: coordinator
        )
        #expect(mockService.delegateConfigured == true)

        app.settings.notificationSoundName = "Ping"
        app.settings.enableClassStartAlert = false
        app.settings.enableFloatingReminderHUD = true
        app.settings.allDayAlertHour = 9
        app.settings.allDayAlertMinute = 15
        app.save()

        await app.scheduleNotifications()
        #expect(mockService.lastScheduleOptions?.soundName == "Ping")
        #expect(mockService.lastScheduleOptions?.enableClassStartAlert == false)
        #expect(mockService.lastScheduleOptions?.allDayAlertHour == 9)

        let reopened = AppState(
            database: LocalDatabase(customURL: db.fileURL),
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget2.json"))
        )
        #expect(reopened.settings.notificationSoundName == "Ping")
        #expect(reopened.settings.enableClassStartAlert == false)
        #expect(reopened.settings.allDayAlertHour == 9)
        #expect(reopened.settings.allDayAlertMinute == 15)

        let sample = ScheduledReminder(id: "ev_1", category: .calendarEvent, title: "组会", body: "14:00", fireDate: Date())
        await app.snoozeReminder(sample, minutes: 5)
        #expect(mockService.snoozedReminders.count == 1)
        #expect(coordinator.pendingHUDReminders.contains { $0.id.contains("_snooze_5m_") })
    }

    @Test("Menu bar countdown shows upcoming within 60m and ongoing remaining time")
    func menuBarCountdownLabel() throws {
        let df = makeFormatter()
        let semester = Semester(name: "Fall", startDate: "2026-10-19", endDate: "2027-02-07", totalWeeks: 16, isCurrent: true)
        let course = Course(
            semesterId: semester.id,
            name: "计算机网络",
            schedules: [CourseSchedule(dayOfWeek: 1, startSection: 1, endSection: 2, weekPattern: .all)]
        )

        // 15 minutes before 08:00 -> shows countdown
        let before = try #require(df.date(from: "2026-10-19 07:45"))
        let snapBefore = MenuBarTimelinePolicy.build(semester: semester, courses: [course], events: [], exceptions: [], allSemesters: [semester], now: before)
        #expect(MenuBarTimelinePolicy.statusBarCountdownText(snapshot: snapBefore, now: before) == "15m · 计算机网络")

        // During class (08:30, ends 09:35 -> 65m remaining)
        let during = try #require(df.date(from: "2026-10-19 08:30"))
        let snapDuring = MenuBarTimelinePolicy.build(semester: semester, courses: [course], events: [], exceptions: [], allSemesters: [semester], now: during)
        let duringLabel = MenuBarTimelinePolicy.statusBarCountdownText(snapshot: snapDuring, now: during)
        #expect(duringLabel?.hasPrefix("计算机网络 · 余") == true)

        // Far before class (> 60m) -> nil (clean icon only)
        let early = try #require(df.date(from: "2026-10-19 06:00"))
        let snapEarly = MenuBarTimelinePolicy.build(semester: semester, courses: [course], events: [], exceptions: [], allSemesters: [semester], now: early)
        #expect(MenuBarTimelinePolicy.statusBarCountdownText(snapshot: snapEarly, now: early) == nil)
    }

    @Test("Reading menuBarSnapshot does not mutate tracked @Observable properties")
    @MainActor
    func menuBarSnapshotReadDoesNotTriggerObservationInvalidation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json"))
        )

        let invalidated = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = app.menuBarSnapshot(at: Date())
            _ = app.menuBarSnapshot(at: Date().addingTimeInterval(120))
        } onChange: {
            invalidated.withLock { $0 = true }
        }
        #expect(invalidated.withLock { $0 } == false)
    }

    @Test("Adaptive reminder timer sleeps coarsely when far away and tightens near fire time")
    @MainActor
    func adaptiveSleepIntervalMinimizesWakeups() {
        let far = ReminderCoordinator.adaptiveSleepInterval(forDelaySeconds: 8 * 3600)
        #expect(far.duration == 1800.0)
        #expect(far.tolerance >= 10.0)

        let medium = ReminderCoordinator.adaptiveSleepInterval(forDelaySeconds: 300)
        #expect(medium.duration == 240.0)

        let near = ReminderCoordinator.adaptiveSleepInterval(forDelaySeconds: 20)
        #expect(near.duration >= 20.0 && near.duration <= 21.0)
        #expect(near.tolerance <= 0.5)
    }

    @Test("Visual-only saves skip redundant notification rescheduling; About version matches Core")
    @MainActor
    func visualOnlySaveSkipsNotificationIPCAndAboutMatchesVersion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let mockService = MockNotificationService()
        let app = AppState(
            database: db,
            notificationService: mockService,
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json"))
        )

        // Establish baseline schedule deterministically
        await app.scheduleNotifications()
        let baselineCalls = mockService.scheduleRemindersCallCount
        #expect(baselineCalls == 1)

        // A wake/periodic refresh producing the exact same plan skips redundant remove+re-add IPC.
        await app.scheduleNotifications()
        #expect(mockService.scheduleRemindersCallCount == baselineCalls)

        // Pure visual toggle must not reschedule notifications
        app.settings.themeMode = "dark"
        app.settings.cardOpacity = 0.75
        app.save()
        try? await Task.sleep(for: .milliseconds(350))
        #expect(mockService.scheduleRemindersCallCount == baselineCalls)

        // Notification setting change MUST reschedule
        app.settings.notificationSoundName = "Hero"
        app.save()
        for _ in 0..<40 where mockService.scheduleRemindersCallCount == baselineCalls {
            try? await Task.sleep(for: .milliseconds(50))
        }
        #expect(mockService.scheduleRemindersCallCount == baselineCalls + 1)
        #expect(mockService.lastScheduleOptions?.soundName == "Hero")

        // About version never regresses to stale hardcoded 1.0.0
        #expect(SettingsView.displayVersionString.contains(ClassFlowVersion.version))
        #expect(!SettingsView.displayVersionString.contains("Build"))
    }

    @Test("SettingsView uses compact CachyOS-aligned dimensions and six canonical categories")
    @MainActor
    func settingsViewCompactSizingAndCategories() {
        #expect(SettingsView.preferredWidth == 530)
        #expect(SettingsView.preferredHeight == 530)
        #expect(SettingsView.categories.map(\.id) == ["general", "ai", "calendar", "notifications", "sync", "about"])
    }

    @Test("FocusSession formats elapsed, remaining, menu bar clock, and count-up targets cleanly")
    func focusSessionDualMetricsAndMenuBarText() throws {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var pomodoro = FocusSession(title: "算法刷题", mode: .pomodoro, durationMinutes: 25, startedAt: start)
        let after10m = start.addingTimeInterval(600)
        #expect(pomodoro.elapsedSeconds(at: after10m) == 600)
        #expect(pomodoro.remainingSeconds(at: after10m) == 900)
        #expect(pomodoro.menuBarStatusText(at: after10m) == "🍅 15:00")
        #expect(pomodoro.detailedProgressText(at: after10m) == "已专注 10分钟 · 还剩 15分钟")
        #expect(pomodoro.isCompleted(at: after10m) == false)
        #expect(pomodoro.isCompleted(at: start.addingTimeInterval(1500)) == true)

        pomodoro.pausedAt = after10m
        #expect(pomodoro.menuBarStatusText(at: start.addingTimeInterval(1200)) == "⏸ 15:00")
        #expect(pomodoro.expectedCompletionDate() == nil)

        let countUp = FocusSession(title: "论文写作", mode: .countUp, durationMinutes: 45, startedAt: start)
        let after12m35s = start.addingTimeInterval(755)
        #expect(countUp.menuBarStatusText(at: after12m35s) == "⏱ 12:35")
        #expect(countUp.detailedProgressText(at: after12m35s, targetMinutes: 45).contains("已专注 12分钟"))
        #expect(countUp.detailedProgressText(at: after12m35s, targetMinutes: 45).contains("距目标还差"))
    }

    @Test("App-level focus engine updates menu bar clock, schedules system alert, and auto-completes in background")
    @MainActor
    func appLevelFocusTimerCompletesAndNotifiesInBackground() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let mockService = MockNotificationService()
        let spyHUD = SpyReminderHUDPresenter()
        let coordinator = ReminderCoordinator(hudPresenter: spyHUD)

        let app = AppState(
            database: db,
            notificationService: mockService,
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: coordinator
        )

        let now = Date()
        let started10mAgo = now.addingTimeInterval(-600)
        app.focusSession = FocusSession(title: "阅读论文", mode: .pomodoro, durationMinutes: 25, startedAt: started10mAgo)
        app.save()

        app.refreshMenuBarCountdown(now: now)
        #expect(app.menuBarCountdownText == "🍅 15:00")

        await app.scheduleNotifications()
        #expect(mockService.scheduledReminders.contains { $0.category == .focusComplete })

        // Pause & resume round trip
        app.toggleFocusPause(now: now)
        #expect(app.focusSession?.pausedAt == now)
        #expect(app.menuBarCountdownText == "⏸ 15:00")

        let resumedAt = now.addingTimeInterval(120)
        app.toggleFocusPause(now: resumedAt)
        #expect(app.focusSession?.pausedAt == nil)

        // Simulate time advancing past completion while Study view is NOT open
        let completedAt = resumedAt.addingTimeInterval(905)
        app.refreshMenuBarCountdown(now: completedAt)
        #expect(app.focusSession == nil)
        #expect(app.pomodoroRecords.count == 1)
        #expect(spyHUD.presented.contains { $0.reminder.category == .focusComplete })
    }

    @Test("Floating focus pill enforces fixed dimensions and clamps off-screen right/height drift")
    @MainActor
    func focusFloatingPillGeometryAndClamping() {
        let screen = NSRect(x: 0, y: 25, width: 1512, height: 920)
        let defaultRect = FocusFloatingHUDController.defaultFrame(in: screen)
        #expect(defaultRect.width == FocusFloatingHUDController.pillWidth)
        #expect(defaultRect.height == FocusFloatingHUDController.pillHeight)
        #expect(defaultRect.maxX <= screen.maxX - 8)
        #expect(defaultRect.maxY <= screen.maxY - 8)
        #expect(defaultRect.minX >= screen.minX + 8)
        #expect(defaultRect.minY >= screen.minY + 8)

        // Simulate a drifted frame pushed off the right edge with inflated height
        let drifted = NSRect(x: 1420, y: 1200, width: 140, height: 112)
        let clamped = FocusFloatingHUDController.clampedFrame(drifted, in: screen)
        #expect(clamped.width == FocusFloatingHUDController.pillWidth)
        #expect(clamped.height == FocusFloatingHUDController.pillHeight)
        #expect(clamped.maxX == screen.maxX - 8)
        #expect(clamped.maxY == screen.maxY - 8)
    }

    @Test("Pre-semester date with calendar event never crashes alert or briefing planners")
    func preSemesterDateDoesNotCrashPlanners() throws {
        let semId = UUID()
        let semester = Semester(
            id: semId,
            name: "2026 秋季学期",
            startDate: "2026-09-07",
            endDate: "2027-01-24",
            totalWeeks: 20,
            sections: Semester.standardDefaultSections
        )
        let event = CalendarEvent(
            semesterId: semId,
            title: "暑期夏令营",
            startTime: "2026-08-20 09:00",
            endTime: "2026-08-20 11:00",
            timeMode: "time",
            alertMinutesBefore: 15,
            frequency: "none",
            startDate: "2026-08-20"
        )
        let df = makeFormatter()
        let beforeSemester = try #require(df.date(from: "2026-08-18 08:00"))
        let alerts = CalendarAlertPlan.make(
            events: [event],
            semesters: [semester],
            exceptions: [],
            now: beforeSemester
        )
        let briefings = CourseNotificationPlan.unifiedBriefings(
            courseOccurrences: [],
            events: [event],
            tasks: [],
            semesters: [semester],
            exceptions: [],
            hour: 7,
            minute: 30,
            now: beforeSemester
        )
        #expect(alerts.count == 1)
        #expect(alerts.first?.title == "暑期夏令营")
        #expect(briefings.count == 6)
    }

    @Test("AppSettings persists explicit nil calendarReminderMinutes and normalizes legacy courses tab")
    func appSettingsPersistsNilReminderAndNormalizesTab() throws {
        var settings = AppSettings()
        settings.calendarReminderMinutes = nil
        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: encoded)
        #expect(decoded.calendarReminderMinutes == nil)

        // Legacy JSON omitting calendarReminderMinutes still defaults to 15 and maps "courses" -> "timetable"
        let legacyJSON = #"{"selectedTab":"courses"}"#.data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        #expect(legacyDecoded.calendarReminderMinutes == 15)
        #expect(legacyDecoded.selectedTab == "timetable")
    }

    @Test("SyncEngine preserves disjoint odd/even schedules in different rooms")
    func consolidateSchedulesPreservesDisjointOddEvenSlots() {
        let courseId = UUID()
        let oddSlot = CourseSchedule(
            courseId: courseId,
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2,
            classroom: "A101",
            teacher: "张老师",
            weekPattern: .odd
        )
        let evenSlot = CourseSchedule(
            courseId: courseId,
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2,
            classroom: "B202",
            teacher: "李老师",
            weekPattern: .even
        )
        let consolidated = SyncEngine.consolidateSchedules([oddSlot, evenSlot])
        #expect(consolidated.count == 2)
    }

    @Test("Day boundary navigation does not wrap across week 1 Monday or final week Sunday, and focus finish prepends newest record")
    @MainActor
    func dayBoundaryAndNativeFocusFinishRegression() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-audit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        )

        app.selectedWeek = 1
        app.selectedDayOfWeek = 1
        app.selectPreviousDay()
        #expect(app.selectedWeek == 1)
        #expect(app.selectedDayOfWeek == 1)

        let totalW = app.currentSemester?.totalWeeks ?? 20
        app.selectedWeek = totalW
        app.selectedDayOfWeek = 7
        app.selectNextDay()
        #expect(app.selectedWeek == totalW)
        #expect(app.selectedDayOfWeek == 7)

        // Seed an older record, then finish a 15-minute pomodoro natively and verify it prepends at index 0
        app.recordCompletedPomodoro(taskId: nil, taskTitle: "旧记录", courseName: nil, focusMode: .pomodoro, durationMinutes: 25)
        let now = Date()
        app.focusSession = FocusSession(title: "15分钟冲刺", mode: .pomodoro, durationMinutes: 15, startedAt: now.addingTimeInterval(-900))
        try app.finishFocusSession(now: now)
        #expect(app.focusSession == nil)
        #expect(app.pomodoroRecords.count == 2)
        #expect(app.pomodoroRecords.first?.taskTitle == "15分钟冲刺")
        #expect(app.pomodoroRecords.first?.durationMinutes == 15)

        // Clearing history records tombstones so cloud sync won't resurrect them
        app.clearPomodoroRecords()
        #expect(app.pomodoroRecords.isEmpty)
        #expect(app.tombstones.filter { $0.entityType == "pomodoroRecord" }.count == 2)
    }

    @Test("FastISODate strictly validates leap years, round-trips accurately, and visual-only AppState saves keep dataVersion stable")
    @MainActor
    func fastISODateAndVisualOnlySaveAvoidsCacheInvalidation() throws {
        // Strict leap year & weekday validation
        #expect(FastISODate.parseDayNumber("2026-02-29") == nil)
        #expect(FastISODate.parseDayNumber("2024-02-29") != nil)
        #expect(FastISODate.parseDayNumber("2026-13-01") == nil)
        #expect(FastISODate.parseDayNumber("1970-01-01") == 0)
        #expect(FastISODate.weekdayISO(dayNumber: 0) == 4) // Thursday
        if let leapDay = FastISODate.parseDayNumber("2024-02-29") {
            #expect(FastISODate.formatDayNumber(leapDay) == "2024-02-29")
            #expect(FastISODate.weekdayISO(dayNumber: leapDay) == 4) // Thursday
        }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-perf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let app = AppState(
            database: LocalDatabase(customURL: root.appendingPathComponent("db.json")),
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        )

        let baselineVersion = app.dataVersion
        app.settings.themeMode = "dark"
        app.settings.cardOpacity = 0.75
        app.save()
        // Pure visual settings save must not invalidate occurrences cache or bump dataVersion
        #expect(app.dataVersion == baselineVersion)

        // Domain mutation must bump dataVersion immediately
        app.settings.showNonCurrentWeekCourses.toggle()
        app.save()
        #expect(app.dataVersion == baselineVersion + 1)
    }

    @Test("Focus completion never fires duplicate HUD cards or duplicate system alerts")
    @MainActor
    func focusCompletionFiresExactlyOnceAndCancelsFallback() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-focus-dedup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let mockService = MockNotificationService()
        let spyHUD = SpyReminderHUDPresenter()
        let coordinator = ReminderCoordinator(hudPresenter: spyHUD)

        let app = AppState(
            database: db,
            notificationService: mockService,
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: coordinator
        )

        let now = Date()
        let session = FocusSession(title: "英语听力", mode: .pomodoro, durationMinutes: 25, startedAt: now.addingTimeInterval(-600))
        app.focusSession = session
        app.save()

        await app.scheduleNotifications()
        // OS fallback notification is scheduled, but ReminderCoordinator HUD queue excludes .focusComplete
        #expect(mockService.scheduledReminders.contains { $0.category == .focusComplete })
        #expect(!coordinator.pendingHUDReminders.contains { $0.category == .focusComplete })

        // Even if pollDue + refreshMenuBarCountdown + direct completion all run on completion, only 1 HUD fires
        let completedAt = now.addingTimeInterval(905)
        _ = coordinator.pollDue(now: completedAt)
        app.refreshMenuBarCountdown(now: completedAt)
        app.completeActiveFocusSessionAndNotify(now: completedAt)

        // Allow async cancellation Task to settle
        try? await Task.sleep(for: .milliseconds(50))

        #expect(spyHUD.presented.filter { $0.reminder.category == .focusComplete }.count == 1)
        #expect(app.pomodoroRecords.count == 1)
        #expect(mockService.cancelledNotificationIds.contains(AppState.focusCompletionNotificationId(for: session.id)))
    }

    @Test("Floating focus pill preference and preferred focus mode/duration persist across reloads")
    @MainActor
    func focusPreferencesAndTemporaryPillHidePersistCleanly() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-focus-prefs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let dbURL = root.appendingPathComponent("db.json")
        let widgetURL = root.appendingPathComponent("widget.json")
        let app = AppState(
            database: LocalDatabase(customURL: dbURL),
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: widgetURL),
            reminderCoordinator: ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        )

        // 1. Turning pill off explicitly persists
        app.setFloatingFocusPillVisible(false)
        app.settings.preferredFocusMode = "countUp"
        app.settings.preferredFocusMinutes = 45
        app.save()

        let reloaded = AppState(
            database: LocalDatabase(customURL: dbURL),
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: widgetURL),
            reminderCoordinator: ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        )
        #expect(reloaded.settings.enableFloatingFocusPill == false)
        #expect(reloaded.settings.preferredFocusMode == "countUp")
        #expect(reloaded.settings.preferredFocusMinutes == 45)

        // 2. Enabling pill persists, and temporarily hiding via pill close button preserves saved preference
        reloaded.setFloatingFocusPillVisible(true)
        reloaded.startFocusSession(taskId: nil, title: "算法", mode: .countUp, durationMinutes: 45, courseId: nil, courseName: nil)
        #expect(reloaded.isFloatingPillHiddenForSession == false)
        reloaded.hideFloatingFocusPillForCurrentSession()
        #expect(reloaded.isFloatingPillHiddenForSession == true)
        #expect(reloaded.settings.enableFloatingFocusPill == true)

        // Starting a new focus session clears temporary per-session hide and honors the remembered preference
        try reloaded.finishFocusSession()
        reloaded.startFocusSession(taskId: nil, title: "写作", mode: .pomodoro, durationMinutes: 45, courseId: nil, courseName: nil)
        #expect(reloaded.isFloatingPillHiddenForSession == false)
        #expect(reloaded.settings.enableFloatingFocusPill == true)

        // 3. Backward-compatibility defaults when keys are omitted in legacy JSON
        let legacyDecoded = try JSONDecoder().decode(AppSettings.self, from: #"{}"#.data(using: .utf8)!)
        #expect(legacyDecoded.preferredFocusMode == "pomodoro")
        #expect(legacyDecoded.preferredFocusMinutes == 25)
    }

    @Test("Calendar event and course notification 查看 routes to timetable tab and opens matching detail popover")
    @MainActor
    func reminderOpenRoutesToTimetableAndSelectsOccurrence() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-open-rem-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let app = AppState(
            database: LocalDatabase(customURL: root.appendingPathComponent("db.json")),
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        )
        let semester = try #require(app.currentSemester)
        let week3Dates = app.timelineEngine.weekCalculator.dateStringsInWeek(weekNumber: 3, semesterStartDate: semester.startDate)
        let targetDate = try #require(week3Dates.dropFirst(1).first) // Week 3 Tuesday

        let event = CalendarEvent(
            semesterId: semester.id,
            title: "项目周会",
            startTime: "\(targetDate) 14:00",
            endTime: "\(targetDate) 15:30",
            timeMode: "time",
            location: "创新楼 B302",
            alertMinutesBefore: 15,
            frequency: "none",
            startDate: targetDate
        )
        app.addCalendarEvent(event)

        let df = makeFormatter()
        let beforeEvent = try #require(df.date(from: "\(targetDate) 13:00"))
        let eventPlans = CalendarAlertPlan.make(events: [event], semesters: app.semesters, exceptions: app.exceptions, now: beforeEvent)
        let eventReminder = try #require(eventPlans.first?.toScheduledReminder())
        #expect(eventReminder.targetTab == "timetable")

        app.settings.selectedTab = "schedule"
        app.selectedWeek = 1
        app.openFromReminder(eventReminder)
        #expect(app.settings.selectedTab == "timetable")
        #expect(app.selectedWeek == 3)
        #expect(app.selectedDayOfWeek == 2)
        #expect(app.selectedOccurrence?.calendarEventId == event.id)
        #expect(app.selectedOccurrence?.date == targetDate)

        // Course notification also routes to timetable and selects the exact course occurrence
        let course = Course(
            semesterId: semester.id,
            name: "编译原理",
            schedules: [CourseSchedule(dayOfWeek: 4, startSection: 3, endSection: 4, classroom: "教三 101", weekPattern: .all)]
        )
        app.addCourse(course)
        app.selectedWeek = 4
        let week4Occs = app.timelineEngine.generateOccurrences(semester: semester, courses: [course], exceptions: [], forWeek: 4, activeWeek: 4)
        let courseAlerts = CourseNotificationPlan.alerts(occurrences: week4Occs, offsetMinutes: 15, includeStartAlert: false, now: beforeEvent)
        let courseReminder = try #require(courseAlerts.first)
        app.settings.selectedTab = "study"
        app.selectedWeek = 1
        app.selectedOccurrence = nil
        app.openFromReminder(courseReminder)
        #expect(app.settings.selectedTab == "timetable")
        #expect(app.selectedWeek == 4)
        #expect(app.selectedOccurrence?.courseId == course.id)
    }

    @Test("Explicitly selected calendar event remains visible in TimetableGridView even when overlapping a course")
    @MainActor
    func selectedOverlappingCalendarEventRemainsVisibleForPopover() {
        let course = TimelineItem(
            id: "course_slot",
            sourceType: .course,
            title: "操作系统",
            date: "2026-10-19",
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2,
            startTime: "08:00",
            endTime: "09:35",
            weekNumber: 1,
            isCurrentWeek: true,
            status: .normal
        )
        let overlappingEvent = TimelineItem(
            id: "event_slot",
            sourceType: .calendarEvent,
            title: "晨会提醒",
            date: "2026-10-19",
            dayOfWeek: 1,
            startSection: 1,
            endSection: 2,
            startTime: "08:15",
            endTime: "09:00",
            weekNumber: 1,
            isCurrentWeek: true,
            status: .normal
        )

        let defaultLayout = TimetableGridView.computeDayLayout(
            items: [course, overlappingEvent],
            sections: Semester.standardDefaultSections,
            columnWidth: 160,
            periodHeight: 64,
            periodSpacing: 4
        )
        #expect(defaultLayout.map(\.id) == ["course_slot"])

        let selectedLayout = TimetableGridView.computeDayLayout(
            items: [course, overlappingEvent],
            sections: Semester.standardDefaultSections,
            columnWidth: 160,
            periodHeight: 64,
            periodSpacing: 4,
            selectedOccurrenceId: overlappingEvent.id
        )
        #expect(Set(selectedLayout.map(\.id)) == Set(["course_slot", "event_slot"]))
    }

    @Test("Coalescing database writer persists latest rapid payload cleanly on flushSync")
    func coalescingDatabaseWriterPersistsLatestPayload() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-coalesce-db-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let dbURL = root.appendingPathComponent("database.json")
        let db = LocalDatabase(customURL: dbURL)
        let writer = CoalescingDatabaseWriter()

        for step in 1...12 {
            var settings = AppSettings()
            settings.classAlertMinutes = step
            let payload = LocalDatabase.DatabasePayload(settings: settings)
            writer.enqueue(payload, to: db)
        }
        writer.flushSync()

        let loaded = db.load()
        #expect(loaded.settings.classAlertMinutes == 12)
    }

    @Test("Coalescing database writer flushAsync guarantees fresh disk state before async reads")
    func coalescingDatabaseWriterFlushAsyncGuaranteesFreshDiskRead() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-coalesce-async-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let dbURL = root.appendingPathComponent("database.json")
        let db = LocalDatabase(customURL: dbURL)
        let writer = CoalescingDatabaseWriter()

        for step in 1...8 {
            var settings = AppSettings()
            settings.classAlertMinutes = step * 5
            writer.enqueue(LocalDatabase.DatabasePayload(settings: settings), to: db)
        }
        await writer.flushAsync()

        let loaded = db.load()
        #expect(loaded.settings.classAlertMinutes == 40)
    }

    @Test("Menu bar countdown ticker stops when disabled and sleeps long when idle")
    @MainActor
    func menuBarSleepIntervalDropsToZeroWhenDisabledAndSleepsLongWhenIdle() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let now = cal.date(from: DateComponents(year: 2026, month: 10, day: 19, hour: 10, minute: 0, second: 10))!

        #expect(AppState.computeMenuBarSleepSeconds(
            hasActiveUnpausedFocus: true,
            enableMenuBarExtra: true,
            showMenuBarCountdown: false,
            snapshot: nil,
            now: now,
            calendar: cal
        ) == 1.0)

        #expect(AppState.computeMenuBarSleepSeconds(
            hasActiveUnpausedFocus: false,
            enableMenuBarExtra: false,
            showMenuBarCountdown: true,
            snapshot: nil,
            now: now,
            calendar: cal
        ) == nil)

        #expect(AppState.computeMenuBarSleepSeconds(
            hasActiveUnpausedFocus: false,
            enableMenuBarExtra: true,
            showMenuBarCountdown: false,
            snapshot: nil,
            now: now,
            calendar: cal
        ) == nil)

        let emptySnapshot = MenuBarScheduleSnapshot(
            todayDateString: "2026-10-19",
            currentWeek: 1,
            allDayItems: [],
            completed: [],
            ongoing: nil,
            concurrentOngoing: [],
            next: nil,
            later: []
        )
        let idleSleep = try #require(AppState.computeMenuBarSleepSeconds(
            hasActiveUnpausedFocus: false,
            enableMenuBarExtra: true,
            showMenuBarCountdown: true,
            snapshot: emptySnapshot,
            now: now,
            calendar: cal
        ))
        #expect(idleSleep >= 3600.0 && idleSleep <= 21600.0)
    }

    @Test("Background cache trim releases transient week caches without mutating dataVersion or breaking queries")
    @MainActor
    func backgroundCacheTrimReleasesTransientWeekCachesWithoutBreakingQueries() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-bg-trim-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        )
        let semester = try #require(app.currentSemester)
        let course = Course(
            semesterId: semester.id,
            name: "编译原理",
            schedules: [CourseSchedule(courseId: UUID(), dayOfWeek: 1, startSection: 1, endSection: 2, classroom: "主楼", weekPattern: .all)]
        )
        app.addCourse(course)

        let beforeDates = app.currentWeekDates
        let beforeItems = app.currentWeekOccurrences
        let versionBefore = app.dataVersion

        app.trimTransientCachesOnBackground()
        #expect(app.dataVersion == versionBefore)

        #expect(app.currentWeekDates == beforeDates)
        #expect(app.currentWeekOccurrences.map(\.id) == beforeItems.map(\.id))
    }

    @Test("MainWindowSelectionPolicy excludes closed zombie windows, panels, and settings while identifying duplicates")
    func mainWindowSelectionPolicyExcludesZombiePanelSettingsAndFindsDuplicates() {
        let zombieClosed = MainWindowCandidate(
            id: "main",
            title: "ClassFlow",
            canBecomeMain: true,
            isPanel: false,
            isSettings: false,
            isVisible: false,
            isMiniaturized: false,
            isKeyWindow: false
        )
        let floatingPanel = MainWindowCandidate(
            id: nil,
            title: "",
            canBecomeMain: false,
            isPanel: true,
            isSettings: false,
            isVisible: true,
            isMiniaturized: false,
            isKeyWindow: false
        )
        let settingsWin = MainWindowCandidate(
            id: "com_apple_SwiftUI_Settings_window",
            title: "偏好设置",
            canBecomeMain: true,
            isPanel: false,
            isSettings: true,
            isVisible: true,
            isMiniaturized: false,
            isKeyWindow: false
        )
        let liveFirst = MainWindowCandidate(
            id: "main-1",
            title: "ClassFlow",
            canBecomeMain: true,
            isPanel: false,
            isSettings: false,
            isVisible: true,
            isMiniaturized: false,
            isKeyWindow: false
        )
        let liveKey = MainWindowCandidate(
            id: "main-2",
            title: "ClassFlow",
            canBecomeMain: true,
            isPanel: false,
            isSettings: false,
            isVisible: true,
            isMiniaturized: false,
            isKeyWindow: true
        )
        let minimized = MainWindowCandidate(
            id: "main-mini",
            title: "ClassFlow",
            canBecomeMain: true,
            isPanel: false,
            isSettings: false,
            isVisible: false,
            isMiniaturized: true,
            isKeyWindow: false
        )

        #expect(!MainWindowSelectionPolicy.isLiveMainWindow(zombieClosed))
        #expect(!MainWindowSelectionPolicy.isLiveMainWindow(floatingPanel))
        #expect(!MainWindowSelectionPolicy.isLiveMainWindow(settingsWin))
        #expect(MainWindowSelectionPolicy.isLiveMainWindow(minimized))

        let onlyNonLive = [zombieClosed, floatingPanel, settingsWin]
        #expect(MainWindowSelectionPolicy.primaryIndex(in: onlyNonLive) == nil)
        #expect(MainWindowSelectionPolicy.duplicateIndices(in: onlyNonLive).isEmpty)

        let mixed = [zombieClosed, floatingPanel, settingsWin, liveFirst, liveKey, minimized]
        #expect(MainWindowSelectionPolicy.primaryIndex(in: mixed) == 4)
        #expect(MainWindowSelectionPolicy.duplicateIndices(in: mixed) == [3, 5])

        let onlyMini = [zombieClosed, minimized]
        #expect(MainWindowSelectionPolicy.primaryIndex(in: onlyMini) == 1)
        #expect(MainWindowSelectionPolicy.duplicateIndices(in: onlyMini).isEmpty)
    }

    @Test("TimetableGridView.slotIndex maps top, middle, inter-slot gaps, and out-of-bounds Y coordinates accurately")
    func timetableGridSlotIndexMapping() {
        let h: CGFloat = 56
        let gap: CGFloat = 4
        let count = 12

        #expect(TimetableGridView.slotIndex(forY: -1, periodHeight: h, periodSpacing: gap, sectionCount: count) == nil)
        #expect(TimetableGridView.slotIndex(forY: 0, periodHeight: h, periodSpacing: gap, sectionCount: count) == 0)
        #expect(TimetableGridView.slotIndex(forY: 28, periodHeight: h, periodSpacing: gap, sectionCount: count) == 0)
        // Gap between slot 0 [0,56) and slot 1 [60,116)
        #expect(TimetableGridView.slotIndex(forY: 58, periodHeight: h, periodSpacing: gap, sectionCount: count) == 0)
        #expect(TimetableGridView.slotIndex(forY: 60, periodHeight: h, periodSpacing: gap, sectionCount: count) == 1)
        // Last slot starts at 11 * 60 = 660, ends at 716
        #expect(TimetableGridView.slotIndex(forY: 715.5, periodHeight: h, periodSpacing: gap, sectionCount: count) == 11)
        #expect(TimetableGridView.slotIndex(forY: 716, periodHeight: h, periodSpacing: gap, sectionCount: count) == nil)
        #expect(TimetableGridView.slotIndex(forY: 10, periodHeight: h, periodSpacing: gap, sectionCount: 0) == nil)
    }

    @Test("Closing/hiding the main window and trimming caches preserves active focus session and scheduled HUD reminders")
    @MainActor
    func backgroundServicesSurviveMainWindowCloseAndCacheTrim() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-bg-persist-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let coordinator = ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        let app = AppState(
            database: LocalDatabase(customURL: root.appendingPathComponent("db.json")),
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: coordinator
        )

        let future = Date().addingTimeInterval(900)
        let upcomingReminder = ScheduledReminder(
            id: "persist-reminder-1",
            category: .course,
            title: "编译原理",
            body: "15 分钟后开始",
            fireDate: future,
            eventStartDate: future
        )
        coordinator.updateSchedule(reminders: [upcomingReminder], options: NotificationScheduleOptions())
        app.startFocusSession(taskId: nil, title: "背景专注", mode: .pomodoro, durationMinutes: 25, courseId: nil, courseName: nil)

        app.isMainWindowVisible = false
        app.trimTransientCachesOnBackground()

        #expect(app.focusSession != nil)
        #expect(app.focusSession?.title == "背景专注")
        #expect(coordinator.pendingHUDReminders.map(\.id).contains("persist-reminder-1"))
    }

    @Test("Focus sleep skips 1Hz polling when MenuBarExtra is disabled and stops for count-up mode")
    @MainActor
    func focusSleepSkipsOneSecondPollingWhenMenuBarExtraDisabled() {
        let now = Date()

        // Menu bar visible + active focus -> 1s live clock tick
        let visibleTick = AppState.computeMenuBarSleepSeconds(
            hasActiveUnpausedFocus: true,
            enableMenuBarExtra: true,
            showMenuBarCountdown: true,
            snapshot: nil,
            now: now,
            focusRemainingSeconds: 600
        )
        #expect(visibleTick == 1.0)

        // Menu bar disabled + timed focus -> sleeps straight to completion (zero 1Hz polling)
        let timedHiddenSleep = AppState.computeMenuBarSleepSeconds(
            hasActiveUnpausedFocus: true,
            enableMenuBarExtra: false,
            showMenuBarCountdown: false,
            snapshot: nil,
            now: now,
            focusRemainingSeconds: 742
        )
        #expect(timedHiddenSleep == 742.0)

        // Menu bar disabled + count-up focus -> nil (0 wakeups)
        let countUpHiddenSleep = AppState.computeMenuBarSleepSeconds(
            hasActiveUnpausedFocus: true,
            enableMenuBarExtra: false,
            showMenuBarCountdown: false,
            snapshot: nil,
            now: now,
            focusRemainingSeconds: nil
        )
        #expect(countUpHiddenSleep == nil)
    }

    @Test("AppSettings persists enableStudyModule toggle and AppState focus fast-path updates completion notification")
    @MainActor
    func studyModuleTogglePersistenceAndFocusFastPath() async throws {
        var settings = AppSettings()
        #expect(settings.enableStudyModule == true)
        settings.enableStudyModule = false
        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: encoded)
        #expect(decoded.enableStudyModule == false)

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-fastpath-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let mockService = MockNotificationService()
        let coordinator = ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        let app = AppState(
            database: LocalDatabase(customURL: root.appendingPathComponent("db.json")),
            notificationService: mockService,
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: coordinator
        )

        app.startFocusSession(taskId: nil, title: "算法训练", mode: .pomodoro, durationMinutes: 25, courseId: nil, courseName: nil)
        #expect(await waitForFocusCompletionState(mockService, present: true))

        app.toggleFocusPause()
        #expect(await waitForFocusCompletionState(mockService, present: false))

        app.toggleFocusPause()
        #expect(await waitForFocusCompletionState(mockService, present: true))

        app.cancelActiveFocusSession()
        #expect(await waitForFocusCompletionState(mockService, present: false))
    }

    @Test("Widget deep link switches to timetable, sets scroll request nonce, and handles hidden weekend day")
    @MainActor
    func widgetDeepLinkRoutesToTimetableWithScrollRequest() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-deeplink-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        let semStart = try #require(df.date(from: "2026-10-19"))
        let semEnd = try #require(df.date(from: "2027-02-07"))

        let db = LocalDatabase(customURL: root.appendingPathComponent("db.json"))
        let app = AppState(
            database: db,
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        )
        let semester = Semester(
            name: "2026 秋",
            startDate: df.string(from: semStart),
            endDate: df.string(from: semEnd),
            totalWeeks: 16,
            isCurrent: true,
            sections: Semester.standardDefaultSections
        )
        app.semesters = [semester]
        app.currentSemesterId = semester.id

        // Sunday evening course in week 3
        let lateCourse = Course(
            semesterId: semester.id,
            name: "深度学习研讨",
            schedules: [
                CourseSchedule(
                    dayOfWeek: 7,
                    startSection: 11,
                    endSection: 12,
                    classroom: "科研楼 501",
                    weekPattern: .all
                )
            ]
        )
        app.addCourse(lateCourse)

        let week3Occs = app.timelineEngine.generateOccurrences(
            semester: semester,
            courses: [lateCourse],
            exceptions: [],
            forWeek: 3,
            activeWeek: 3
        )
        let targetOcc = try #require(week3Occs.first)
        let encodedId = try #require(targetOcc.id.addingPercentEncoding(withAllowedCharacters: CharacterSet.urlPathAllowed))
        let deepLinkURL = try #require(URL(string: "classflow://occurrence/\(encodedId)"))

        // Start on a different tab, wrong week/day, and weekends hidden
        app.settings.selectedTab = "schedule"
        app.settings.showWeekends = false
        app.timetableDisplayMode = .week
        app.selectedWeek = 1
        app.selectedDayOfWeek = 1

        app.handleDeepLink(deepLinkURL)

        #expect(app.settings.selectedTab == "timetable")
        #expect(app.selectedWeek == 3)
        #expect(app.selectedDayOfWeek == 7)
        #expect(app.timetableDisplayMode == .day)
        #expect(app.selectedOccurrence?.id == targetOcc.id)
        let firstNonce = try #require(app.pendingTimetableScrollRequest?.nonce)
        #expect(app.pendingTimetableScrollRequest?.occurrence.id == targetOcc.id)

        // Repeated deep link to the same item emits a fresh nonce so ScrollView scrolls again if user scrolled away
        app.handleDeepLink(deepLinkURL)
        let secondNonce = try #require(app.pendingTimetableScrollRequest?.nonce)
        #expect(secondNonce != firstNonce)
    }

    @Test("Day rollover advances selectedWeek and selectedDayOfWeek across Sunday to Monday boundary")
    @MainActor
    func dayRolloverAdvancesWeekAndWeekday() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("classflow-rollover-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let app = AppState(
            database: LocalDatabase(customURL: root.appendingPathComponent("db.json")),
            notificationService: MockNotificationService(),
            widgetDataStore: WidgetDataStore(customURL: root.appendingPathComponent("widget.json")),
            reminderCoordinator: ReminderCoordinator(hudPresenter: SpyReminderHUDPresenter())
        )
        var semester = try #require(app.currentSemester)
        let cal = Calendar.current
        let now = Date()
        let comps = cal.dateComponents([.year, .month, .day], from: now)
        let todayDayNum = FastISODate.daysFromCivil(
            year: comps.year ?? 1970,
            month: comps.month ?? 1,
            day: comps.day ?? 1
        )
        let todayWeekday = FastISODate.weekdayISO(dayNumber: todayDayNum)
        // Configure semester startDate so `now` falls in Week 2 (7 days after last Monday minus todayWeekday offset).
        let week1MondayDayNum = todayDayNum - (todayWeekday - 1) - 7
        semester.startDate = FastISODate.formatDayNumber(week1MondayDayNum)
        app.updateSemester(semester)

        // Simulate state still sitting at yesterday (Week 1) before midnight rollover
        app.lastKnownCalendarDay = FastISODate.formatDayNumber(todayDayNum - 1)
        app.lastKnownCurrentWeek = 1
        app.selectedWeek = 1
        app.selectedDayOfWeek = 7

        app.handlePotentialDayRollover(now: now)

        #expect(app.lastKnownCalendarDay == FastISODate.formatDayNumber(todayDayNum))
        #expect(app.lastKnownCurrentWeek == 2)
        #expect(app.selectedWeek == 2)
        #expect(app.selectedDayOfWeek == todayWeekday)
    }
}

/// Polls the mock service instead of relying on a fixed sleep, keeping focus fast-path tests
/// deterministic when the full suite runs in parallel on a loaded machine.
@MainActor
private func waitForFocusCompletionState(
    _ service: MockNotificationService,
    present: Bool,
    timeout: TimeInterval = 1.0
) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if service.scheduledReminders.contains(where: { $0.category == .focusComplete }) == present {
            return true
        }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return service.scheduledReminders.contains(where: { $0.category == .focusComplete }) == present
}
