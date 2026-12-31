import Foundation
import AppKit
import ClassFlowCore

extension AppState {
    func executeAutomationTool(name: String, arguments: [String: Any]) async throws -> String {
        await waitForInitialLoadIfNeeded()
        let db = self.database
        let before = try await databaseWriter.performSerialized { try db.loadForAutomation() }
        if name == "preview_calendar_cancellation_cleanup" || name == "apply_calendar_cancellation_cleanup" {
            let handlers = MCPToolHandlers(database: database, enablesAppIntegration: false)
            try MCPServer(handlers: handlers).validateEditingArguments(name: name, arguments: arguments)
            let clock = ContinuousClock()
            if name == "preview_calendar_cancellation_cleanup" {
                let remove = arguments["remove_redundant"] as? Bool ?? true
                let plan = CalendarCancellationCleanup.preview(
                    events: before.calendarEvents,
                    exceptions: before.exceptions,
                    courseScheduleIDs: Set(before.courses.flatMap { $0.schedules.map(\.id) }),
                    removeRedundant: remove
                )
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
            if let pending = cancellationPreview, clock.now >= pending.deadline {
                cancellationPreview = nil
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
            guard let provider = await resolveConfiguredStorageProvider() else {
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
        let prevFocusId = focusSession?.id
        try await databaseWriter.writeAndWait(after, to: database)
        load(preloadedPayload: after)
        if name == "switch_semester_or_week", let week = arguments["week"] as? Int { selectedWeek = week }
        let focusTools: Set<String> = ["start_focus_timer", "pause_focus_timer", "resume_focus_timer", "stop_focus_timer", "reset_focus_timer"]
        let alertChanges: Set<String> = [
            "add_course", "update_course", "delete_course", "manage_course_schedule",
            "add_calendar_event", "update_calendar_event", "delete_calendar_event",
            "import_calendar_events", "batch_edit_items", "switch_semester_or_week",
            "add_task", "update_task", "complete_task", "delete_task"
        ]
        if alertChanges.contains(name) {
            await scheduleNotifications()
        } else if focusTools.contains(name) {
            syncFocusCompletionNotification(previousSessionId: prevFocusId)
        }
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

    func recordAutomationChanges(before: LocalDatabase.DatabasePayload, after: LocalDatabase.DatabasePayload) {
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
        let afterCourseById = Dictionary(after.courses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for oldCourse in before.courses {
            guard let newCourse = afterCourseById[oldCourse.id] else { continue }
            let newSchedIds = Set(newCourse.schedules.map(\.id))
            for oldSched in oldCourse.schedules where !newSchedIds.contains(oldSched.id) {
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "schedule", entityId: oldSched.id)
            }
        }
        record(before.semesters, after.semesters, type: "semester")
        record(before.exceptions, after.exceptions, type: "exception")
        record(before.calendarEvents, after.calendarEvents, type: "calendarEvent")
        record(before.pomodoroTasks, after.pomodoroTasks, type: "pomodoroTask")
        record(before.pomodoroRecords, after.pomodoroRecords, type: "pomodoroRecord")
    }

    func setupDistributedObservers() {
        let dbObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("org.classflow.databaseDidChange"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.reloadFromDisk()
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
}
