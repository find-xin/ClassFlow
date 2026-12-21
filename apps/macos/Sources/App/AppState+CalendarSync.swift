import Foundation
import ClassFlowCore

extension AppState {
    // MARK: - Calendar Synchronization (EventKit)

    nonisolated static func computeAllSemesterOccurrences(
        semester: Semester,
        courses: [Course],
        exceptions: [ScheduleException],
        activeWeek: Int,
        timeZoneId: String
    ) -> [TimelineItem] {
        let engine = TimelineEngine(timeZoneId: timeZoneId)
        let semesterCourses = courses.filter { $0.semesterId == semester.id }
        var allItems: [TimelineItem] = []
        for week in 1...max(1, semester.totalWeeks) {
            let weekItems = engine.generateOccurrences(
                semester: semester,
                courses: semesterCourses,
                exceptions: exceptions,
                forWeek: week,
                activeWeek: activeWeek,
                showNonCurrentWeekCourses: false
            )
            allItems.append(contentsOf: weekItems)
        }
        return allItems
    }

    public func allSemesterOccurrences(for semester: Semester) -> [TimelineItem] {
        Self.computeAllSemesterOccurrences(
            semester: semester,
            courses: courses,
            exceptions: exceptions,
            activeWeek: calculatedCurrentWeek,
            timeZoneId: timelineEngine.weekCalculator.timeZone.identifier
        )
    }

    public func syncToSystemCalendar() async throws -> CalendarSyncExecutionResult {
        guard !calendarSyncInProgress else {
            throw NSError(domain: "ClassFlow", code: 409, userInfo: [NSLocalizedDescriptionKey: "系统日历同步正在进行，请稍后重试。"])
        }
        guard let current = currentSemester else {
            throw NSError(domain: "ClassFlow", code: 400, userInfo: [NSLocalizedDescriptionKey: "未选择当前学期"])
        }

        calendarSyncInProgress = true
        defer { calendarSyncInProgress = false }

        let coursesSnapshot = courses
        let exceptionsSnapshot = exceptions
        let mappingsSnapshot = calendarMappings
        let activeWeekSnapshot = calculatedCurrentWeek
        let timeZoneId = timelineEngine.weekCalculator.timeZone.identifier
        let calendarName = settings.calendarName
        let options = CalendarSyncOptions(
            calendarName: calendarName,
            reminderMinutes: settings.calendarReminderMinutes,
            includeTeacherAndNotes: settings.calendarIncludeNotes
        )
        let planner = calendarPlanner

        let plan: CalendarSyncPlan = try await Task.detached(priority: .userInitiated) {
            let allOccurrences = AppState.computeAllSemesterOccurrences(
                semester: current,
                courses: coursesSnapshot,
                exceptions: exceptionsSnapshot,
                activeWeek: activeWeekSnapshot,
                timeZoneId: timeZoneId
            )
            try Task.checkCancellation()
            return planner.generatePlan(
                occurrences: allOccurrences,
                semester: current,
                existingMappings: mappingsSnapshot,
                options: options
            )
        }.value

        let result = try await calendarService.executePlan(plan, inCalendarNamed: calendarName)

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

        settings.lastCalendarSyncTime = SharedFormatters.iso8601String(from: Date())
        save()
        return result
    }

    public func clearSystemCalendar() async throws -> Int {
        guard !calendarSyncInProgress else {
            throw NSError(domain: "ClassFlow", code: 409, userInfo: [NSLocalizedDescriptionKey: "系统日历同步正在进行，请稍后重试。"])
        }

        calendarSyncInProgress = true
        defer { calendarSyncInProgress = false }

        let mappingsToClear = calendarMappings
        let calendarName = settings.calendarName
        let count = try await calendarService.clearMappedEventsAsync(mappingsToClear, inCalendarNamed: calendarName)
        let clearedKeys = Set(mappingsToClear.map(\.logicalKey))
        calendarMappings.removeAll(where: { clearedKeys.contains($0.logicalKey) })
        if calendarMappings.isEmpty {
            settings.lastCalendarSyncTime = nil
        }
        save()
        return count
    }
}
