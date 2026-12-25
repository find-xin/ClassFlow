import Foundation
import ClassFlowCore

extension AppState {
    // MARK: - Timetable Profile Management

    public func selectTimetableProfile(id: UUID) {
        guard let profile = timetableProfiles.first(where: { $0.id == id }) else { return }
        self.activeProfileId = id
        if let currentSem = currentSemester,
           let idx = semesters.firstIndex(where: { $0.id == currentSem.id }) {
            semesters[idx].sections = profile.sections.sorted(by: { $0.section < $1.section })
            if let data = try? JSONEncoder().encode(semesters[idx]) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "semester", entityId: semesters[idx].id, payload: data)
            }
        }
        save()
    }

    public func saveTimetableProfile(_ profile: TimetableProfile) {
        let isInsert: Bool
        if let idx = timetableProfiles.firstIndex(where: { $0.id == profile.id }) {
            timetableProfiles[idx] = profile
            isInsert = false
        } else {
            timetableProfiles.append(profile)
            isInsert = true
        }
        if let data = try? JSONEncoder().encode(profile) {
            _ = syncEngine.recordOperation(action: isInsert ? "INSERT" : "UPDATE", entityType: "timetableProfile", entityId: profile.id, payload: data)
        }
        if activeProfileId == profile.id || activeProfileId == nil {
            activeProfileId = profile.id
            if let currentSem = currentSemester,
               let idx = semesters.firstIndex(where: { $0.id == currentSem.id }) {
                semesters[idx].sections = profile.sections.sorted(by: { $0.section < $1.section })
                if let data = try? JSONEncoder().encode(semesters[idx]) {
                    _ = syncEngine.recordOperation(action: "UPDATE", entityType: "semester", entityId: semesters[idx].id, payload: data)
                }
            }
        }
        save()
    }

    public func deleteTimetableProfile(id: UUID) {
        guard timetableProfiles.count > 1 else { return }
        timetableProfiles.removeAll(where: { $0.id == id })
        tombstones.append(SyncTombstone(entityId: id.uuidString, entityType: "timetableProfile"))
        _ = syncEngine.recordOperation(action: "DELETE", entityType: "timetableProfile", entityId: id)
        if activeProfileId == id {
            activeProfileId = timetableProfiles.first?.id
            if let first = timetableProfiles.first, let currentSem = currentSemester,
               let idx = semesters.firstIndex(where: { $0.id == currentSem.id }) {
                semesters[idx].sections = first.sections.sorted(by: { $0.section < $1.section })
                if let data = try? JSONEncoder().encode(semesters[idx]) {
                    _ = syncEngine.recordOperation(action: "UPDATE", entityType: "semester", entityId: semesters[idx].id, payload: data)
                }
            }
        }
        save()
    }

    // MARK: - Computed Properties & Cached Projections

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
        calculatedCurrentWeek(at: Date())
    }

    public func calculatedCurrentWeek(at now: Date) -> Int {
        guard let current = currentSemester else { return 1 }
        return calculateCurrentWeek(for: current, at: now)
    }

    public var isViewingCurrentWeek: Bool {
        selectedWeek == calculatedCurrentWeek
    }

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
        _cachedDaySchedule = nil
        _cachedMenuBarSnapshot = nil
    }

    /// Returns today's menu bar timeline snapshot using a day-level materialized cache + O(N) minute partitioning.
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

        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: now)
        let dayNumber = FastISODate.daysFromCivil(
            year: comps.year ?? 1970,
            month: comps.month ?? 1,
            day: comps.day ?? 1
        )
        let daySchedule: MenuBarTimelinePolicy.DayMaterializedSchedule
        if let cachedDay = _cachedDaySchedule,
           _cachedDayDataVersion == dataVersion,
           _cachedDaySemesterId == semId,
           _cachedDayNumber == dayNumber,
           _cachedDayTimeZoneId == tzId {
            daySchedule = cachedDay
        } else {
            daySchedule = MenuBarTimelinePolicy.materializeDay(
                semester: currentSemester,
                courses: courses,
                events: calendarEvents,
                exceptions: exceptions,
                allSemesters: semesters,
                date: now,
                calendar: cal
            )
            _cachedDaySchedule = daySchedule
            _cachedDayDataVersion = dataVersion
            _cachedDaySemesterId = semId
            _cachedDayNumber = dayNumber
            _cachedDayTimeZoneId = tzId
        }

        let snapshot = MenuBarTimelinePolicy.partition(daySchedule, at: now, calendar: cal)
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
                let encoder = JSONEncoder()
                calendarEvents.remove(at: idx)
                var migratedExceptions: [ScheduleException] = []
                exceptions = exceptions.map { ex in
                    guard ex.scheduleId == previous.id else { return ex }
                    var migrated = ex
                    migrated.scheduleId = replacement.id
                    migratedExceptions.append(migrated)
                    return migrated
                }
                for migrated in migratedExceptions {
                    if let data = try? encoder.encode(migrated) {
                        _ = syncEngine.recordOperation(action: "UPDATE", entityType: "exception", entityId: migrated.id, payload: data)
                    }
                }
                tombstones.removeAll {
                    $0.entityType == "calendarEvent" && $0.entityId.caseInsensitiveCompare(replacement.id.uuidString) == .orderedSame
                }
                tombstones.append(SyncTombstone(entityId: previous.id.uuidString, entityType: "calendarEvent"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "calendarEvent", entityId: previous.id)
                calendarEvents.append(replacement)
                if let data = try? encoder.encode(replacement) {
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
        let removedExceptions = exceptions.filter { $0.scheduleId == id }
        for ex in removedExceptions {
            tombstones.append(SyncTombstone(entityId: ex.id.uuidString, entityType: "exception"))
            _ = syncEngine.recordOperation(action: "DELETE", entityType: "exception", entityId: ex.id)
        }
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
            let startDStr = event.startDate ?? event.startTime.split(separator: "T").first.map(String.init) ?? event.startTime.split(separator: " ").first.map(String.init) ?? occurrenceDate
            if occurrenceDate <= startDStr {
                deleteCalendarEvent(id: id)
            } else {
                guard let curDate = SharedFormatters.parseYYYYMMDD(occurrenceDate),
                      let prevDate = Calendar.current.date(byAdding: .day, value: -1, to: curDate) else {
                    deleteCalendarEvent(id: id)
                    return
                }
                var updated = event
                let prevDateStr = SharedFormatters.formatYYYYMMDD(prevDate)
                updated.endRepeatType = "untilDate"
                updated.endRepeatUntil = prevDateStr
                updated.endDate = prevDateStr
                if let weeks = updated.customWeeks {
                    let curWeek = currentSemester.flatMap {
                        timelineEngine.weekCalculator.weekIndex(for: occurrenceDate, semesterStartDate: $0.startDate)
                    } ?? selectedWeek
                    let filtered = weeks.filter { $0 < curWeek }
                    if filtered.isEmpty {
                        deleteCalendarEvent(id: id)
                        return
                    }
                    updated.customWeeks = filtered
                }
                let removedFutureExceptions = exceptions.filter { $0.scheduleId == id && $0.originalDate >= occurrenceDate }
                if !removedFutureExceptions.isEmpty {
                    let removedIds = Set(removedFutureExceptions.map(\.id))
                    for ex in removedFutureExceptions {
                        tombstones.append(SyncTombstone(entityId: ex.id.uuidString, entityType: "exception"))
                        _ = syncEngine.recordOperation(action: "DELETE", entityType: "exception", entityId: ex.id)
                    }
                    exceptions.removeAll { removedIds.contains($0.id) }
                }
                updateCalendarEvent(updated)
            }
        case .all:
            deleteCalendarEvent(id: id)
        }
    }

    private struct ExceptionSlotKey: Hashable {
        let scheduleId: UUID
        let originalDate: String
    }

    /// Removes existing exceptions sharing `(scheduleId, originalDate)` with incoming replacements,
    /// recording tombstones and DELETE sync operations before appending the new exceptions.
    private func replaceExceptionsForSameSlot(_ incoming: [ScheduleException]) {
        guard !incoming.isEmpty else { return }
        let slots = Set(incoming.map { ExceptionSlotKey(scheduleId: $0.scheduleId, originalDate: $0.originalDate) })
        let incomingIds = Set(incoming.map(\.id))
        let overwritten = exceptions.filter {
            slots.contains(ExceptionSlotKey(scheduleId: $0.scheduleId, originalDate: $0.originalDate))
                && !incomingIds.contains($0.id)
        }
        if !overwritten.isEmpty {
            let overwrittenIds = Set(overwritten.map(\.id))
            for old in overwritten {
                tombstones.append(SyncTombstone(entityId: old.id.uuidString, entityType: "exception"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "exception", entityId: old.id)
            }
            exceptions.removeAll { overwrittenIds.contains($0.id) }
        }
        exceptions.append(contentsOf: incoming)
    }

    public func cancelCalendarEvent(id: UUID, occurrenceDate: String) {
        let ex = ScheduleException(
            id: UUID(),
            scheduleId: id,
            originalDate: occurrenceDate,
            exceptionType: .cancel,
            reason: "停课"
        )
        replaceExceptionsForSameSlot([ex])
        if let data = try? JSONEncoder().encode(ex) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "exception", entityId: ex.id, payload: data)
        }
        save()
    }

    public func calculateCurrentWeek(for semester: Semester, at now: Date = Date()) -> Int {
        let todayStr = timelineEngine.weekCalculator.formatDate(now)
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

    /// Jumps both the selected week and weekday back to today so Agenda and new-item sheets stay in sync.
    public func selectToday(now: Date = Date()) {
        selectedWeek = calculatedCurrentWeek(at: now)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let weekday = calendar.component(.weekday, from: now)
        selectedDayOfWeek = (weekday == 1) ? 7 : (weekday - 1)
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
        let startD = SharedFormatters.parseYYYYMMDD(startDate) ?? Date()
        let endD = cal.date(byAdding: .weekOfYear, value: totalWeeks, to: startD) ?? startD
        let endDateStr = SharedFormatters.formatYYYYMMDD(endD)

        let newSemester = Semester(
            id: UUID(),
            name: name,
            startDate: startDate,
            endDate: endDateStr,
            totalWeeks: totalWeeks,
            isCurrent: true,
            sections: defaultSections
        )

        let encoder = JSONEncoder()
        for i in 0..<semesters.count where semesters[i].isCurrent {
            semesters[i].isCurrent = false
            if let data = try? encoder.encode(semesters[i]) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "semester", entityId: semesters[i].id, payload: data)
            }
        }
        semesters.append(newSemester)
        if let data = try? encoder.encode(newSemester) {
            _ = syncEngine.recordOperation(action: "INSERT", entityType: "semester", entityId: newSemester.id, payload: data)
        }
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
            if let startD = SharedFormatters.parseYYYYMMDD(updated.startDate),
               let endD = Calendar.current.date(byAdding: .weekOfYear, value: safeWeeks, to: startD) {
                updated.endDate = SharedFormatters.formatYYYYMMDD(endD)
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
            if let data = try? JSONEncoder().encode(semesters[idx]) {
                _ = syncEngine.recordOperation(action: "UPDATE", entityType: "semester", entityId: semesters[idx].id, payload: data)
            }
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
        updateCourse(course, saveImmediately: true)
    }

    private func updateCourse(_ course: Course, saveImmediately: Bool) {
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
            if saveImmediately {
                save()
            }
        }
    }

    public func deleteCourse(id: UUID) {
        deleteCourse(id: id, saveImmediately: true)
    }

    private func deleteCourse(id: UUID, saveImmediately: Bool) {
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
        if saveImmediately {
            save()
        }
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

        let effectiveWeek = timelineEngine.weekCalculator.weekIndex(for: occurrenceDate, semesterStartDate: semester.startDate) ?? selectedWeek
        let result = mutationCoordinator.applyScheduleMutation(
            course: course,
            scheduleId: scheduleId,
            scope: scope,
            currentWeek: max(1, effectiveWeek),
            totalWeeks: semester.totalWeeks,
            occurrenceDate: occurrenceDate,
            updatedDayOfWeek: updatedDayOfWeek,
            updatedStartSection: updatedStartSection,
            updatedEndSection: updatedEndSection,
            updatedClassroom: updatedClassroom
        )

        updateCourse(result.updatedCourse, saveImmediately: false)
        replaceExceptionsForSameSlot(result.newExceptions)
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
            deleteCourse(id: courseId, saveImmediately: false)
        } else {
            updateCourse(result.updatedCourse, saveImmediately: false)
        }
        replaceExceptionsForSameSlot(newExceptions)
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
}
