import Foundation
import WidgetKit
import ClassFlowCore

extension AppState {
    // MARK: - Desktop Widgets

    /// Builds the widget timeline payload from the live in-memory schedule state. Both the
    /// background snapshot writer and the in-app settings preview use this single source so
    /// changing display preferences can never fall back to a stale/shared JSON snapshot.
    public func makeWidgetTimelinePayload(now: Date = Date()) -> WidgetTimelinePayload? {
        guard let current = currentSemester else { return nil }
        let todayStr = timelineEngine.weekCalculator.formatDate(now)
        let weekNum = calculatedCurrentWeek(at: now)
        let semesterCourses = courses.filter { $0.semesterId == current.id }
        let defaultSemId = semesters.first?.id
        let currentEvents = calendarEvents.filter {
            $0.semesterId == current.id || ($0.semesterId == nil && current.id == defaultSemId)
        }

        let weekOccurrences: [TimelineItem]
        if selectedWeek == weekNum {
            weekOccurrences = currentWeekOccurrences.filter { $0.isCurrentWeek || $0.sourceType == .calendarEvent }
        } else {
            var occs = timelineEngine.generateOccurrences(
                semester: current,
                courses: semesterCourses,
                exceptions: exceptions,
                forWeek: weekNum,
                activeWeek: weekNum,
                showNonCurrentWeekCourses: false
            )
            occs.append(contentsOf: CalendarEventProjector().project(
                events: currentEvents, semester: current, week: weekNum, exceptions: exceptions))
            weekOccurrences = occs
        }

        let cal = Calendar.current
        let nowMinutes = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let currentTimeStr = SharedFormatters.formatClock(nowMinutes)

        let todayItems = weekOccurrences.filter { $0.date == todayStr && $0.status != .cancelled }.sorted {
            ($0.startTime ?? "00:00") < ($1.startTime ?? "00:00")
        }

        let todayWidgetItems: [WidgetCourseItem] = todayItems.map { item in
            let start = item.startTime ?? "00:00"
            let end = item.endTime ?? "23:59"
            let isOngoing = currentTimeStr >= start && currentTimeStr <= end

            var minutesUntil: Int? = nil
            if let startMins = SharedFormatters.parseClockMinutes(start) {
                let diff = startMins - nowMinutes
                if diff > 0 {
                    minutesUntil = diff
                }
            }

            return WidgetCourseItem(
                id: item.id,
                title: item.title,
                location: item.location,
                teacher: item.teacher,
                startTime: start,
                endTime: end,
                startSection: item.startSection,
                endSection: item.endSection,
                colorHex: item.color,
                isOngoing: isOngoing,
                minutesUntilStart: minutesUntil,
                isCourse: item.sourceType == .course
            )
        }

        let nextItem = todayWidgetItems.first(where: { $0.isOngoing || ($0.minutesUntilStart != nil && $0.minutesUntilStart! >= 0) })
        let weekSchedules = buildWidgetWeekSchedule(forWeek: weekNum, semester: current, occurrences: weekOccurrences)

        let nextWeekNum: Int?
        let nextWeekScheds: [WidgetDaySchedule]?
        if weekNum < current.totalWeeks {
            let nWeek = weekNum + 1
            var nextOccs = timelineEngine.generateOccurrences(
                semester: current,
                courses: semesterCourses,
                exceptions: exceptions,
                forWeek: nWeek,
                activeWeek: nWeek,
                showNonCurrentWeekCourses: false
            )
            nextOccs.append(contentsOf: CalendarEventProjector().project(
                events: currentEvents, semester: current, week: nWeek, exceptions: exceptions))
            nextWeekNum = nWeek
            nextWeekScheds = buildWidgetWeekSchedule(forWeek: nWeek, semester: current, occurrences: nextOccs)
        } else {
            nextWeekNum = nil
            nextWeekScheds = nil
        }

        return WidgetTimelinePayload(
            semesterName: current.name,
            currentWeek: weekNum,
            todayDateString: todayStr,
            nextClass: nextItem,
            todayClasses: todayWidgetItems,
            weekSchedule: weekSchedules,
            nextWeekNumber: nextWeekNum,
            nextWeekSchedule: nextWeekScheds,
            weekDisplayMode: settings.widgetWeekDisplayMode,
            weekTimeRangeMode: settings.widgetWeekTimeRangeMode,
            extraLargeDisplayMode: settings.widgetExtraLargeDisplayMode,
            extraLargeTimeRangeMode: settings.widgetExtraLargeTimeRangeMode,
            headerColorHex: settings.headerColorHex,
            cardOpacity: settings.cardOpacity,
            cardCornerRadius: settings.cardCornerRadius,
            showAtPrefixForRoom: settings.showAtPrefixForRoom
        )
    }

    @discardableResult
    public func updateWidgetData(force: Bool = false, now: Date = Date()) -> WidgetTimelinePayload? {
        guard let payload = makeWidgetTimelinePayload(now: now) else { return nil }
        let normalized = canonicalWidgetContent(payload)
        if !force && normalized == lastWidgetContentPayload {
            return payload
        }
        lastWidgetContentPayload = normalized

        if Bundle.main.bundleIdentifier != nil && !database.isInMemoryWorkspace {
            widgetDataStore.saveAsync(payload, reloadTimelines: true)
        } else {
            try? widgetDataStore.save(payload)
        }
        return payload
    }

    private func canonicalWidgetContent(_ payload: WidgetTimelinePayload) -> WidgetTimelinePayload {
        var normalized = payload
        normalized.lastUpdated = ""
        normalized.nextClass = nil
        normalized.todayClasses = normalized.todayClasses.map { item in
            var copy = item
            copy.isOngoing = false
            copy.minutesUntilStart = nil
            return copy
        }
        return normalized
    }

    private func buildWidgetWeekSchedule(
        forWeek weekNum: Int,
        semester: Semester,
        occurrences: [TimelineItem]
    ) -> [WidgetDaySchedule] {
        let weekDates = timelineEngine.weekCalculator.dateStringsInWeek(
            weekNumber: weekNum,
            semesterStartDate: semester.startDate
        )
        let dayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        let activeByDay = Dictionary(grouping: occurrences.filter { $0.status != .cancelled }, by: \.dayOfWeek)
        var weekSchedules: [WidgetDaySchedule] = []
        weekSchedules.reserveCapacity(7)
        for dayIdx in 1...7 {
            let dateStr = (dayIdx <= weekDates.count) ? weekDates[dayIdx - 1] : ""
            let sortedDayItems = (activeByDay[dayIdx] ?? []).sorted { lhs, rhs in
                let lStart = lhs.startTime ?? "00:00"
                let rStart = rhs.startTime ?? "00:00"
                if lStart != rStart { return lStart < rStart }
                if lhs.startSection != rhs.startSection { return lhs.startSection < rhs.startSection }
                if lhs.sourceType != rhs.sourceType { return lhs.sourceType == .course && rhs.sourceType != .course }
                return lhs.title < rhs.title
            }
            let dayCourses = sortedDayItems.map { item in
                WidgetCourseItem(
                    id: item.id,
                    title: item.title,
                    location: item.location,
                    teacher: item.teacher,
                    startTime: item.startTime ?? "",
                    endTime: item.endTime ?? "",
                    startSection: item.startSection,
                    endSection: item.endSection,
                    colorHex: item.color,
                    isCourse: item.sourceType == .course
                )
            }
            weekSchedules.append(
                WidgetDaySchedule(
                    id: dayIdx,
                    dayName: dayNames[dayIdx - 1],
                    dateString: dateStr,
                    courses: dayCourses
                )
            )
        }
        return weekSchedules
    }

    // MARK: - Deep Link Routing

    static func occurrenceDateSuffix(from id: String) -> String? {
        guard id.count >= 10 else { return nil }
        let suffix = String(id.suffix(10))
        let chars = Array(suffix)
        guard chars.count == 10, chars[4] == "-", chars[7] == "-",
              chars.enumerated().allSatisfy({ index, char in
                  (index == 4 || index == 7) || char.isNumber
              }),
              FastISODate.parseDayNumber(suffix) != nil else {
            return nil
        }
        return suffix
    }

    public func handleDeepLink(_ url: URL) {
        guard url.scheme == "classflow" else { return }
        guard isInitialLoadComplete else {
            pendingDeepLinks.append(url)
            return
        }
        let host = url.host ?? ""
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var queryParams: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            queryParams[item.name] = item.value
        }
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let targetId = queryParams["id"] ?? (!path.isEmpty ? path : "")

        if host == "occurrence", !targetId.isEmpty {
            let decodedId = targetId.removingPercentEncoding ?? targetId
            let todayStr = timelineEngine.weekCalculator.formatDate(Date())

            if let occ = currentWeekOccurrences.first(where: { $0.id == decodedId }) {
                openOccurrenceInTimetable(occ)
                return
            }
            let embeddedDate = Self.occurrenceDateSuffix(from: decodedId)
            var targetWeekOccurrences: [TimelineItem]?
            if let semester = currentSemester {
                let currentCourses = courses.filter { $0.semesterId == semester.id }
                let defaultSemId = semesters.first?.id
                let currentEvents = calendarEvents.filter {
                    $0.semesterId == semester.id || ($0.semesterId == nil && semester.id == defaultSemId)
                }
                // Occurrence IDs embed the occurrence date; resolve only that teaching week first
                // instead of regenerating every week's occurrences on the main actor.
                let targetWeek = embeddedDate.flatMap {
                    timelineEngine.weekCalculator.weekIndex(for: $0, semesterStartDate: semester.startDate)
                }
                let weeksToTry: [Int]
                if let targetWeek {
                    weeksToTry = [targetWeek]
                } else {
                    let currentWeek = calculatedCurrentWeek
                    weeksToTry = [currentWeek] + (1...max(1, semester.totalWeeks)).filter { $0 != currentWeek }
                }
                let activeWeek = calculatedCurrentWeek
                for w in weeksToTry where w >= 1 && w <= semester.totalWeeks {
                    var occs = timelineEngine.generateOccurrences(
                        semester: semester,
                        courses: currentCourses,
                        exceptions: exceptions,
                        forWeek: w,
                        activeWeek: activeWeek,
                        showNonCurrentWeekCourses: true
                    )
                    occs.append(contentsOf: CalendarEventProjector().project(
                        events: currentEvents, semester: semester, week: w, exceptions: exceptions))
                    if targetWeek == w {
                        targetWeekOccurrences = occs
                    }
                    if let occ = occs.first(where: { $0.id == decodedId }) {
                        openOccurrenceInTimetable(occ)
                        return
                    }
                }
            }

            // Fallback when a widget snapshot predates a schedule refresh: prefer the embedded date's week first.
            let rawUUIDString: String
            if decodedId.hasPrefix("event_occ_") {
                rawUUIDString = String(decodedId.dropFirst("event_occ_".count))
            } else if decodedId.hasPrefix("event_") {
                rawUUIDString = String(decodedId.dropFirst("event_".count))
            } else if decodedId.hasPrefix("course_occ_") {
                rawUUIDString = String(decodedId.dropFirst("course_occ_".count))
            } else {
                rawUUIDString = decodedId
            }
            let uuidToken = String(rawUUIDString.prefix(36))
            if let targetUUID = UUID(uuidString: uuidToken) {
                let preferredDate = embeddedDate ?? todayStr
                let searchPool = targetWeekOccurrences ?? currentWeekOccurrences
                let candidates = searchPool.filter {
                    $0.courseId == targetUUID || $0.calendarEventId == targetUUID || $0.scheduleId == targetUUID
                }
                if let fallback = candidates.first(where: { $0.date == preferredDate }) ?? candidates.first {
                    openOccurrenceInTimetable(fallback)
                    return
                }
                if targetWeekOccurrences != nil {
                    let currentCandidates = currentWeekOccurrences.filter {
                        $0.courseId == targetUUID || $0.calendarEventId == targetUUID || $0.scheduleId == targetUUID
                    }
                    if let fallback = currentCandidates.first(where: { $0.date == todayStr }) ?? currentCandidates.first {
                        openOccurrenceInTimetable(fallback)
                        return
                    }
                }
            }

            clearPendingOccurrenceNavigation()
            selectedOccurrence = nil
            settings.selectedTab = "timetable"
            bringMainWindowToFront()
            return
        } else if host == "timetable" {
            settings.selectedTab = "timetable"
            bringMainWindowToFront()
        } else if host == "add" {
            startAddingCourse()
            bringMainWindowToFront()
        } else if host == "today" || host == "schedule" {
            settings.selectedTab = "schedule"
            jumpToCurrentWeek()
            bringMainWindowToFront()
        } else if host == "tab" {
            let tabName = queryParams["name"] ?? queryParams["tab"] ?? "timetable"
            switch tabName {
            case "study":
                settings.enableStudyModule = true
                settings.selectedTab = "study"
                save()
                bringMainWindowToFront()
            case "schedule":
                settings.selectedTab = "schedule"
                save()
                bringMainWindowToFront()
            case "timetable", "courses":
                settings.selectedTab = "timetable"
                save()
                bringMainWindowToFront()
            case "settings":
                openSettingsWindow()
            default:
                settings.selectedTab = "timetable"
                save()
                bringMainWindowToFront()
            }
        } else if host == "week" {
            if let weekStr = queryParams["number"] ?? queryParams["week"], let w = Int(weekStr) {
                selectedWeek = max(1, min(w, currentSemester?.totalWeeks ?? 30))
            }
            bringMainWindowToFront()
        } else if host == "focus" {
            let action = queryParams["action"] ?? "start"
            if action == "start" {
                settings.enableStudyModule = true
                settings.selectedTab = "study"
                let minutes = max(1, min(360, Int(queryParams["minutes"] ?? "25") ?? 25))
                if focusSession == nil {
                    let activeTask = pomodoroTasks.first(where: { $0.id == activePomodoroTaskId })
                    startFocusSession(
                        taskId: activeTask?.id,
                        title: activeTask?.title ?? "专注学习",
                        mode: .pomodoro,
                        durationMinutes: minutes,
                        courseId: activeTask?.courseId,
                        courseName: activeTask?.courseName
                    )
                }
                bringMainWindowToFront()
            } else if action == "stop" {
                if focusSession != nil {
                    completeActiveFocusSessionAndNotify()
                }
                bringMainWindowToFront()
            }
        } else if host == "sync" {
            Task { [weak self] in
                guard let self, let provider = await self.resolveConfiguredStorageProvider() else { return }
                _ = try? await self.executeCloudSync(storage: provider)
            }
        } else if host == "reload" {
            Task { @MainActor [weak self] in
                await self?.reloadFromDisk()
            }
        }

        if let tab = queryParams["tab"], host != "tab" {
            if tab == "study" {
                settings.enableStudyModule = true
                settings.selectedTab = "study"
            } else if tab == "schedule" {
                settings.selectedTab = "schedule"
            } else if tab == "courses" || tab == "timetable" {
                settings.selectedTab = "timetable"
            }
        }
        if let weekStr = queryParams["week"], host != "week", let w = Int(weekStr) {
            selectedWeek = max(1, min(w, currentSemester?.totalWeeks ?? 30))
        }
    }

    // MARK: - Import & Export Operations

    public func exportClassFlowBackup() throws -> Data {
        try backupService.exportBackup(
            semesters: semesters,
            courses: courses,
            exceptions: exceptions,
            settings: [
                "showWeekends": String(settings.showWeekends),
                "themeMode": settings.themeMode
            ],
            calendarEvents: calendarEvents
        )
    }

    public func exportCurrentSemesterICS() -> String? {
        guard let current = currentSemester else { return nil }
        let currentCourses = courses.filter { $0.semesterId == current.id }
        do {
            return try icsExporter.exportToICS(
                semester: current,
                courses: currentCourses,
                exceptions: exceptions,
                calendarEvents: calendarEvents.filter { $0.semesterId == current.id || ($0.semesterId == nil && current.id == semesters.first?.id) }
            )
        } catch { importErrorMessage = "日历导出失败：\(error.localizedDescription)"; return nil }
    }

    public func stageClassFlowImport(from data: Data) {
        do {
            let package = try backupService.importBackup(from: data)
            let preview = backupService.generateImportPreview(package: package, existingCourses: courses)
            self.stagedImportPackage = package
            self.stagedImportPreview = preview
            self.isShowingImportPreview = true
        } catch {
            self.importErrorMessage = error.localizedDescription
        }
    }

    public func commitClassFlowImport(mode: ImportPreviewSheet.ImportMode) {
        guard let package = stagedImportPackage else { return }
        let encoder = JSONEncoder()

        switch mode {
        case .merge:
            for s in package.semesters {
                if !semesters.contains(where: { $0.id == s.id }) {
                    semesters.append(s)
                    if let data = try? encoder.encode(s) {
                        _ = syncEngine.recordOperation(action: "INSERT", entityType: "semester", entityId: s.id, payload: data)
                    }
                }
            }
            for c in package.courses {
                if !courses.contains(where: { $0.id == c.id }) {
                    courses.append(c)
                    if let data = try? encoder.encode(c) {
                        _ = syncEngine.recordOperation(action: "INSERT", entityType: "course", entityId: c.id, payload: data)
                    }
                }
            }
            for event in package.calendarEvents {
                if let index = calendarEvents.firstIndex(where: { $0.id == event.id }) {
                    let merged = calendarEvents[index].preservingExclusions(from: event)
                    if merged != calendarEvents[index] {
                        calendarEvents[index] = merged
                        if let data = try? encoder.encode(merged) {
                            _ = syncEngine.recordOperation(action: "UPDATE", entityType: "calendarEvent", entityId: merged.id, payload: data)
                        }
                    }
                } else {
                    calendarEvents.append(event)
                    if let data = try? encoder.encode(event) {
                        _ = syncEngine.recordOperation(action: "INSERT", entityType: "calendarEvent", entityId: event.id, payload: data)
                    }
                }
            }
            let existingExceptionIDs = Set(exceptions.map(\.id))
            for ex in package.exceptions where !existingExceptionIDs.contains(ex.id) {
                exceptions.append(ex)
                if let data = try? encoder.encode(ex) {
                    _ = syncEngine.recordOperation(action: "INSERT", entityType: "exception", entityId: ex.id, payload: data)
                }
            }

        case .replace:
            let oldSemesters = self.semesters
            let oldCourses = self.courses
            let oldExceptions = self.exceptions
            let oldEvents = self.calendarEvents

            self.semesters = package.semesters
            self.courses = package.courses
            self.exceptions = package.exceptions
            if package.manifest.formatVersion >= 2 { self.calendarEvents = package.calendarEvents }

            let newSemesterIds = Set(self.semesters.map(\.id))
            let newScheduleIdsByCourse = Dictionary(
                self.courses.map { ($0.id, Set($0.schedules.map(\.id))) },
                uniquingKeysWith: { $0.union($1) }
            )
            let newExceptionIds = Set(self.exceptions.map(\.id))
            let newEventIds = Set(self.calendarEvents.map(\.id))

            for oldSem in oldSemesters where !newSemesterIds.contains(oldSem.id) {
                tombstones.append(SyncTombstone(entityId: oldSem.id.uuidString, entityType: "semester"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "semester", entityId: oldSem.id)
            }
            for s in self.semesters {
                let existed = oldSemesters.contains(where: { $0.id == s.id })
                if let data = try? encoder.encode(s) {
                    _ = syncEngine.recordOperation(action: existed ? "UPDATE" : "INSERT", entityType: "semester", entityId: s.id, payload: data)
                }
            }
            for oldCourse in oldCourses {
                if let newScheduleIds = newScheduleIdsByCourse[oldCourse.id] {
                    for sched in oldCourse.schedules where !newScheduleIds.contains(sched.id) {
                        tombstones.append(SyncTombstone(entityId: sched.id.uuidString, entityType: "schedule"))
                        _ = syncEngine.recordOperation(action: "DELETE", entityType: "schedule", entityId: sched.id)
                    }
                } else {
                    for sched in oldCourse.schedules {
                        tombstones.append(SyncTombstone(entityId: sched.id.uuidString, entityType: "schedule"))
                        _ = syncEngine.recordOperation(action: "DELETE", entityType: "schedule", entityId: sched.id)
                    }
                    tombstones.append(SyncTombstone(entityId: oldCourse.id.uuidString, entityType: "course"))
                    _ = syncEngine.recordOperation(action: "DELETE", entityType: "course", entityId: oldCourse.id)
                }
            }
            for c in self.courses {
                let existed = oldCourses.contains(where: { $0.id == c.id })
                if let data = try? encoder.encode(c) {
                    _ = syncEngine.recordOperation(action: existed ? "UPDATE" : "INSERT", entityType: "course", entityId: c.id, payload: data)
                }
            }
            for oldEx in oldExceptions where !newExceptionIds.contains(oldEx.id) {
                tombstones.append(SyncTombstone(entityId: oldEx.id.uuidString, entityType: "exception"))
                _ = syncEngine.recordOperation(action: "DELETE", entityType: "exception", entityId: oldEx.id)
            }
            for ex in self.exceptions where !oldExceptions.contains(where: { $0.id == ex.id }) {
                if let data = try? encoder.encode(ex) {
                    _ = syncEngine.recordOperation(action: "INSERT", entityType: "exception", entityId: ex.id, payload: data)
                }
            }
            if package.manifest.formatVersion >= 2 {
                for oldEv in oldEvents where !newEventIds.contains(oldEv.id) {
                    tombstones.append(SyncTombstone(entityId: oldEv.id.uuidString, entityType: "calendarEvent"))
                    _ = syncEngine.recordOperation(action: "DELETE", entityType: "calendarEvent", entityId: oldEv.id)
                }
                for ev in self.calendarEvents {
                    let existed = oldEvents.contains(where: { $0.id == ev.id })
                    if let data = try? encoder.encode(ev) {
                        _ = syncEngine.recordOperation(action: existed ? "UPDATE" : "INSERT", entityType: "calendarEvent", entityId: ev.id, payload: data)
                    }
                }
            }

            if let firstSem = semesters.first {
                self.currentSemesterId = firstSem.id
                self.selectedWeek = calculateCurrentWeek(for: firstSem)
            }
        }

        save()
        self.stagedImportPackage = nil
        self.stagedImportPreview = nil
        self.isShowingImportPreview = false
    }

    public func importICS(content: String) {
        guard let current = currentSemester else { return }
        let encoder = JSONEncoder()
        do {
            for event in try CalendarEventICSMetadata.events(content: content) {
                if let index = calendarEvents.firstIndex(where: { $0.id == event.id }) {
                    let updated = calendarEvents[index].preservingExclusions(from: event)
                    calendarEvents[index] = updated
                    if let data = try? encoder.encode(updated) {
                        _ = syncEngine.recordOperation(action: "UPDATE", entityType: "calendarEvent", entityId: updated.id, payload: data)
                    }
                } else {
                    var imported = event
                    imported.semesterId = current.id
                    calendarEvents.append(imported)
                    if let data = try? encoder.encode(imported) {
                        _ = syncEngine.recordOperation(action: "INSERT", entityType: "calendarEvent", entityId: imported.id, payload: data)
                    }
                }
            }
        } catch {
            self.importErrorMessage = "日程系列元数据无效，未导入：\(error.localizedDescription)"
            return
        }
        let events = icsImporter.parseICS(content: content)
        let candidateCourses = icsImporter.convertToCourses(events: events, semester: current)
        for c in candidateCourses {
            courses.append(c)
            if let data = try? encoder.encode(c) {
                _ = syncEngine.recordOperation(action: "INSERT", entityType: "course", entityId: c.id, payload: data)
            }
        }
        save()
    }

    public func importOpenFormatJSON(content: String) {
        guard let current = currentSemester else {
            self.importErrorMessage = "请先创建或选择一个学期后再导入课程"
            return
        }
        let importer = OpenFormatCourseImporter()
        do {
            let result = try importer.parse(jsonString: content, semesterId: current.id)
            let encoder = JSONEncoder()
            for c in result.courses {
                courses.append(c)
                if let data = try? encoder.encode(c) {
                    _ = syncEngine.recordOperation(action: "INSERT", entityType: "course", entityId: c.id, payload: data)
                }
            }
            if let parsedSections = result.parsedSections, !parsedSections.isEmpty,
               let idx = semesters.firstIndex(where: { $0.id == current.id }) {
                var updated = semesters[idx]
                updated.sections = parsedSections.sorted(by: { $0.section < $1.section })
                let safeWeeks = max(1, updated.totalWeeks)
                updated.totalWeeks = safeWeeks
                if let startD = SharedFormatters.parseYYYYMMDD(updated.startDate),
                   let endD = Calendar.current.date(byAdding: .weekOfYear, value: safeWeeks, to: startD) {
                    updated.endDate = SharedFormatters.formatYYYYMMDD(endD)
                }
                semesters[idx] = updated
                if let data = try? encoder.encode(updated) {
                    _ = syncEngine.recordOperation(action: "UPDATE", entityType: "semester", entityId: updated.id, payload: data)
                }
            }
            save()
        } catch {
            self.importErrorMessage = "解析失败: \(error.localizedDescription)"
        }
    }

    public func previewCalendarCancellationCleanup(removeRedundant: Bool = true) -> CalendarCancellationCleanup.Plan {
        CalendarCancellationCleanup.preview(
            events: calendarEvents,
            exceptions: exceptions,
            courseScheduleIDs: Set(courses.flatMap { $0.schedules.map(\.id) }),
            removeRedundant: removeRedundant
        )
    }

    public func applyCalendarCancellationCleanup(_ plan: CalendarCancellationCleanup.Plan) async throws {
        let db = self.database
        let before = try await databaseWriter.performSerialized {
            try db.loadForAutomation()
        }
        let prepared = try db.prepareCalendarCancellationCleanup(plan: plan, currentPayload: before)
        recordAutomationChanges(before: before, after: prepared.after)
        var persisted = prepared.after
        persisted.syncDeviceId = syncEngine.deviceId
        persisted.syncSequence = syncEngine.latestSequence
        persisted.syncPeerSequences = syncEngine.peerSequenceSnapshot
        let snapshotToPersist = persisted
        try await databaseWriter.performSerialized {
            try db.writeMaintenanceBackup(before)
            try db.save(snapshotToPersist)
        }
        load(preloadedPayload: snapshotToPersist)
        await scheduleNotifications()
    }
}
