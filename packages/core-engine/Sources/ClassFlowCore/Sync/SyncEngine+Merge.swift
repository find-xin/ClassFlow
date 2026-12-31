import Foundation

extension SyncEngine {
    // MARK: - Snapshot & 3-Way Merge Rules (Indexed O(N + M))

    func applyPeerSnapshot(
        _ snapshot: DeviceSnapshot,
        courses: inout [Course],
        exceptions: inout [ScheduleException],
        semesters: inout [Semester],
        calendarEvents: inout [CalendarEvent],
        pomodoroTasks: inout [PomodoroTask],
        pomodoroRecords: inout [PomodoroRecord],
        timetableProfiles: inout [TimetableProfile],
        tombstones: inout [SyncTombstone]
    ) {
        // 1. Ingest & merge peer tombstones with GC filtering
        let validPeerTombstones = Self.garbageCollectTombstones(snapshot.tombstones)
        var tombstoneIndexByEntity: [String: Int] = [:]
        tombstoneIndexByEntity.reserveCapacity(tombstones.count)
        for (idx, t) in tombstones.enumerated() {
            tombstoneIndexByEntity[t.entityId.lowercased()] = idx
        }
        for pt in validPeerTombstones {
            let key = pt.entityId.lowercased()
            if let idx = tombstoneIndexByEntity[key] {
                if pt.deletedAt > tombstones[idx].deletedAt {
                    tombstones[idx] = pt
                }
            } else {
                tombstoneIndexByEntity[key] = tombstones.count
                tombstones.append(pt)
            }
        }
        tombstones = Self.garbageCollectTombstones(tombstones)
        let tombstoneIds = Self.tombstoneIdSet(from: tombstones)

        // 2. Purge local entities marked by tombstones
        courses.removeAll(where: { tombstoneIds.contains($0.id.uuidString) })
        for i in courses.indices {
            courses[i].schedules.removeAll(where: { tombstoneIds.contains($0.id.uuidString) })
        }
        exceptions.removeAll(where: { tombstoneIds.contains($0.id.uuidString) || tombstoneIds.contains($0.scheduleId.uuidString) })
        calendarEvents.removeAll(where: { tombstoneIds.contains($0.id.uuidString) })
        pomodoroTasks.removeAll(where: { tombstoneIds.contains($0.id.uuidString) })
        pomodoroRecords.removeAll(where: { tombstoneIds.contains($0.id.uuidString) })
        timetableProfiles.removeAll(where: { tombstoneIds.contains($0.id.uuidString) })

        // 3. Merge Semesters first to establish peer-to-local semesterId mapping (by id or trimmed name)
        let standardSections = Semester.standardDefaultSections
        var semesterIndexById: [UUID: Int] = [:]
        var semesterIndexByName: [String: Int] = [:]
        for (idx, s) in semesters.enumerated() {
            semesterIndexById[s.id] = idx
            semesterIndexByName[s.name.trimmingCharacters(in: .whitespacesAndNewlines)] = idx
        }

        var semesterIdMap: [UUID: UUID] = [:]
        for ps in snapshot.semesters {
            guard !tombstoneIds.contains(ps.id.uuidString) else { continue }
            let psName = ps.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if let idx = semesterIndexById[ps.id] {
                semesterIdMap[ps.id] = ps.id
                semesters[idx] = mergeSemester(semesters[idx], peer: ps, standardSections: standardSections)
            } else if let idx = semesterIndexByName[psName] {
                semesterIdMap[ps.id] = semesters[idx].id
                semesters[idx] = mergeSemester(semesters[idx], peer: ps, standardSections: standardSections)
            } else {
                var newSem = ps
                if newSem.sections.isEmpty {
                    newSem.sections = standardSections
                }
                let newIdx = semesters.count
                semesters.append(newSem)
                semesterIndexById[ps.id] = newIdx
                semesterIndexByName[psName] = newIdx
                semesterIdMap[ps.id] = ps.id
            }
        }

        // 4. Ingest peer courses mapped to resolved semester ID
        struct SemesterNameKey: Hashable {
            let semesterId: UUID
            let name: String
        }
        var courseIndexById: [UUID: Int] = [:]
        var courseIndexByName: [SemesterNameKey: Int] = [:]
        for (idx, c) in courses.enumerated() {
            courseIndexById[c.id] = idx
            courseIndexByName[SemesterNameKey(semesterId: c.semesterId, name: c.name.trimmingCharacters(in: .whitespacesAndNewlines))] = idx
        }

        for pc in snapshot.courses {
            guard !tombstoneIds.contains(pc.id.uuidString) else { continue }
            var resolvedSemId = pc.semesterId
            if let mapped = semesterIdMap[pc.semesterId] {
                resolvedSemId = mapped
            } else if semesterIndexById[resolvedSemId] == nil, let defaultSem = semesters.first {
                resolvedSemId = defaultSem.id
            }
            let pcName = pc.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let nameKey = SemesterNameKey(semesterId: resolvedSemId, name: pcName)

            if let idx = courseIndexById[pc.id] {
                var merged = courses[idx]
                merged.semesterId = resolvedSemId
                merged.name = pc.name
                if let pt = pc.teacher { merged.teacher = pt }
                if let pcr = pc.credit { merged.credit = pcr }
                merged.color = pc.color
                if let pn = pc.notes { merged.notes = pn }
                mergeSchedules(into: &merged, from: pc.schedules, tombstoneIds: tombstoneIds)
                courses[idx] = merged
            } else if let idx = courseIndexByName[nameKey] {
                var merged = courses[idx]
                if let pt = pc.teacher, (merged.teacher == nil || merged.teacher!.isEmpty) { merged.teacher = pt }
                if let pcr = pc.credit, merged.credit == nil { merged.credit = pcr }
                if let pn = pc.notes, (merged.notes == nil || merged.notes!.isEmpty) { merged.notes = pn }
                mergeSchedules(into: &merged, from: pc.schedules, tombstoneIds: tombstoneIds)
                courses[idx] = merged
            } else {
                var newC = pc
                newC.semesterId = resolvedSemId
                newC.schedules.removeAll(where: { tombstoneIds.contains($0.id.uuidString) })
                let newIdx = courses.count
                courses.append(newC)
                courseIndexById[newC.id] = newIdx
                courseIndexByName[nameKey] = newIdx
            }
        }

        // 5. Ingest peer exceptions
        var exceptionIds = Set(exceptions.map(\.id))
        for pe in snapshot.exceptions {
            guard !tombstoneIds.contains(pe.id.uuidString) && !tombstoneIds.contains(pe.scheduleId.uuidString) else { continue }
            if exceptionIds.insert(pe.id).inserted {
                exceptions.append(pe)
            }
        }

        // 6. Ingest peer calendar events
        var eventIndexById: [UUID: Int] = [:]
        for (idx, ev) in calendarEvents.enumerated() {
            eventIndexById[ev.id] = idx
        }
        for pev in snapshot.calendarEvents {
            guard !tombstoneIds.contains(pev.id.uuidString) else { continue }
            var resolvedSemId = pev.semesterId
            if let pid = pev.semesterId, let mapped = semesterIdMap[pid] {
                resolvedSemId = mapped
            } else if let pid = pev.semesterId, semesterIndexById[pid] == nil, let defaultSem = semesters.first {
                resolvedSemId = defaultSem.id
            }

            if let idx = eventIndexById[pev.id] {
                var merged = pev.preservingLegacyReminder(from: calendarEvents[idx]).preservingExclusions(from: calendarEvents[idx])
                merged.semesterId = resolvedSemId
                calendarEvents[idx] = merged
            } else {
                var newEv = pev
                newEv.semesterId = resolvedSemId
                eventIndexById[newEv.id] = calendarEvents.count
                calendarEvents.append(newEv)
            }
        }

        // 7. Ingest peer pomodoro tasks
        struct OptionalSemesterTitleKey: Hashable {
            let semesterId: UUID?
            let title: String
        }
        var taskIndexById: [UUID: Int] = [:]
        var taskIndexByTitle: [OptionalSemesterTitleKey: Int] = [:]
        for (idx, t) in pomodoroTasks.enumerated() {
            taskIndexById[t.id] = idx
            taskIndexByTitle[OptionalSemesterTitleKey(semesterId: t.semesterId, title: t.title.trimmingCharacters(in: .whitespacesAndNewlines))] = idx
        }

        for pt in snapshot.pomodoroTasks {
            guard !tombstoneIds.contains(pt.id.uuidString) else { continue }
            var resolvedSemId = pt.semesterId
            if let pid = pt.semesterId, let mapped = semesterIdMap[pid] {
                resolvedSemId = mapped
            } else if let pid = pt.semesterId, semesterIndexById[pid] == nil, let defaultSem = semesters.first {
                resolvedSemId = defaultSem.id
            }
            let ptTitle = pt.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let titleKey = OptionalSemesterTitleKey(semesterId: resolvedSemId, title: ptTitle)

            if let idx = taskIndexById[pt.id] {
                pomodoroTasks[idx] = Self.mergeTask(
                    pomodoroTasks[idx],
                    peer: pt,
                    resolvedSemesterId: resolvedSemId,
                    context: .snapshotById
                )
            } else if let idx = taskIndexByTitle[titleKey] {
                pomodoroTasks[idx] = Self.mergeTask(
                    pomodoroTasks[idx],
                    peer: pt,
                    resolvedSemesterId: resolvedSemId,
                    context: .snapshotByTitle
                )
            } else {
                var newT = pt
                newT.semesterId = resolvedSemId
                let newIdx = pomodoroTasks.count
                pomodoroTasks.append(newT)
                taskIndexById[newT.id] = newIdx
                taskIndexByTitle[titleKey] = newIdx
            }
        }

        // 8. Ingest pomodoro records
        var recordIds = Set(pomodoroRecords.map(\.id))
        for pr in snapshot.pomodoroRecords {
            guard !tombstoneIds.contains(pr.id.uuidString) else { continue }
            if recordIds.insert(pr.id).inserted {
                pomodoroRecords.append(pr)
            }
        }

        // 9. Ingest timetable profiles
        var profileIndexById: [UUID: Int] = [:]
        for (idx, pp) in timetableProfiles.enumerated() {
            profileIndexById[pp.id] = idx
        }
        for pp in snapshot.timetableProfiles {
            guard !tombstoneIds.contains(pp.id.uuidString) else { continue }
            if let idx = profileIndexById[pp.id] {
                timetableProfiles[idx] = pp
            } else {
                profileIndexById[pp.id] = timetableProfiles.count
                timetableProfiles.append(pp)
            }
        }
    }

    private func mergeSemester(_ local: Semester, peer: Semester, standardSections: [SectionTime]) -> Semester {
        var merged = local
        merged.totalWeeks = max(merged.totalWeeks, peer.totalWeeks)
        let isCurDefault = merged.sections.isEmpty || merged.sections == standardSections
        let isPeerDefault = peer.sections == standardSections
        if !peer.sections.isEmpty && (isCurDefault || (!isPeerDefault && peer.sections != merged.sections)) {
            merged.sections = peer.sections
        }
        if merged.sections.isEmpty {
            merged.sections = peer.sections.isEmpty ? standardSections : peer.sections
        }
        return merged
    }

    private func mergeSchedules(into course: inout Course, from peerSchedules: [CourseSchedule], tombstoneIds: Set<String>) {
        var existingIds = Set(course.schedules.map(\.id))
        for s in peerSchedules {
            guard !tombstoneIds.contains(s.id.uuidString) else { continue }
            // Same schedule UUID means the same logical session even if its day/sections were edited
            // elsewhere; update it in place instead of letting the overlap heuristic drop the change.
            if let idIdx = course.schedules.firstIndex(where: { $0.id == s.id }) {
                var updated = s
                let local = course.schedules[idIdx]
                if (updated.classroom ?? "").isEmpty { updated.classroom = local.classroom }
                if (updated.teacher ?? "").isEmpty { updated.teacher = local.teacher }
                if updated.weekPattern.type == .custom && updated.weekPattern.customWeeks == nil {
                    updated.weekPattern = local.weekPattern
                }
                course.schedules[idIdx] = updated
                continue
            }
            if let existingSchedIdx = course.schedules.firstIndex(where: {
                Self.canMergeOverlappingSchedules($0, s)
            }) {
                course.schedules[existingSchedIdx] = Self.mergedOverlappingSchedule(
                    keeping: course.schedules[existingSchedIdx],
                    with: s
                )
            } else if existingIds.insert(s.id).inserted {
                course.schedules.append(s)
            }
        }
    }

    enum TaskMergeContext: Equatable {
        case snapshotById
        case snapshotByTitle
        case operationUpdate(opTimestamp: Date?)
    }

    static func normalizedScheduleMeta(_ value: String?) -> String {
        (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func canMergeOverlappingSchedules(_ a: CourseSchedule, _ b: CourseSchedule) -> Bool {
        guard a.dayOfWeek == b.dayOfWeek else { return false }
        let sectionsOverlap = max(a.startSection, b.startSection) <= min(a.endSection, b.endSection)
        guard sectionsOverlap else { return false }

        let roomA = normalizedScheduleMeta(a.classroom)
        let roomB = normalizedScheduleMeta(b.classroom)
        if !roomA.isEmpty && !roomB.isEmpty && roomA != roomB {
            return false
        }

        let teacherA = normalizedScheduleMeta(a.teacher)
        let teacherB = normalizedScheduleMeta(b.teacher)
        if !teacherA.isEmpty && !teacherB.isEmpty && teacherA != teacherB {
            return false
        }

        guard normalizedScheduleMeta(a.customStartTime) == normalizedScheduleMeta(b.customStartTime),
              normalizedScheduleMeta(a.customEndTime) == normalizedScheduleMeta(b.customEndTime) else {
            return false
        }

        let horizon = max(
            60,
            a.weekPattern.endWeek,
            b.weekPattern.endWeek,
            a.weekPattern.customWeeks?.max() ?? 0,
            b.weekPattern.customWeeks?.max() ?? 0
        )
        let wA = a.weekPattern.expandedWeeks(maxHorizon: horizon)
        let wB = b.weekPattern.expandedWeeks(maxHorizon: horizon)
        guard !wA.isEmpty, !wB.isEmpty, !wA.isDisjoint(with: wB) else {
            return false
        }

        let sameSectionRange = (a.startSection == b.startSection && a.endSection == b.endSection)
        let sameWeekSet = (wA == wB)
        return sameSectionRange || sameWeekSet
    }

    static func mergedOverlappingSchedule(keeping base: CourseSchedule, with other: CourseSchedule) -> CourseSchedule {
        var merged = base
        merged.startSection = min(base.startSection, other.startSection)
        merged.endSection = max(base.endSection, other.endSection)
        if normalizedScheduleMeta(merged.classroom).isEmpty,
           !normalizedScheduleMeta(other.classroom).isEmpty {
            merged.classroom = other.classroom
        }
        if normalizedScheduleMeta(merged.teacher).isEmpty,
           !normalizedScheduleMeta(other.teacher).isEmpty {
            merged.teacher = other.teacher
        }
        let horizon = max(
            60,
            base.weekPattern.endWeek,
            other.weekPattern.endWeek,
            base.weekPattern.customWeeks?.max() ?? 0,
            other.weekPattern.customWeeks?.max() ?? 0
        )
        let wBase = base.weekPattern.expandedWeeks(maxHorizon: horizon)
        let wOther = other.weekPattern.expandedWeeks(maxHorizon: horizon)
        merged.weekPattern = WeekPattern.canonicalized(from: wBase.union(wOther))
        return merged
    }

    static func mergeTask(
        _ local: PomodoroTask,
        peer: PomodoroTask,
        resolvedSemesterId: UUID?,
        context: TaskMergeContext
    ) -> PomodoroTask {
        let localTS = local.updatedAt
        let peerTS: Date?
        switch context {
        case .operationUpdate(let opTS):
            peerTS = peer.updatedAt ?? opTS
        case .snapshotById, .snapshotByTitle:
            peerTS = peer.updatedAt
        }

        let peerIsPrimary: Bool
        let strictTimestampWinner: Bool
        if let l = localTS, let p = peerTS, l != p {
            peerIsPrimary = p > l
            strictTimestampWinner = true
        } else if (localTS != nil) != (peerTS != nil) {
            peerIsPrimary = (peerTS != nil)
            strictTimestampWinner = false
        } else {
            strictTimestampWinner = false
            switch context {
            case .operationUpdate:
                peerIsPrimary = true
            case .snapshotById:
                if localTS == nil && peerTS == nil {
                    peerIsPrimary = true
                } else {
                    let localKey = (local.title, local.notes ?? "", local.dueDate ?? "", local.priority.rawValue, local.frequency ?? "")
                    let peerKey = (peer.title, peer.notes ?? "", peer.dueDate ?? "", peer.priority.rawValue, peer.frequency ?? "")
                    peerIsPrimary = localKey == peerKey ? true : (peerKey > localKey)
                }
            case .snapshotByTitle:
                peerIsPrimary = false
            }
        }

        let primary = peerIsPrimary ? peer : local
        let secondary = peerIsPrimary ? local : peer

        var merged = local
        if let resolvedSemesterId {
            merged.semesterId = resolvedSemesterId
        }

        // Monotonic progress protection (independent of timestamps)
        merged.completedPomodoros = max(local.completedPomodoros, peer.completedPomodoros)
        merged.totalFocusMinutes = max(local.totalFocusMinutes, peer.totalFocusMinutes)
        merged.isCompleted = local.isCompleted || peer.isCompleted
        if !merged.isCompleted {
            merged.completedAt = nil
        } else if let a = local.completedAt, let b = peer.completedAt {
            merged.completedAt = min(a, b)
        } else {
            merged.completedAt = local.completedAt ?? peer.completedAt
        }
        merged.createdAt = min(local.createdAt, peer.createdAt)
        if let a = localTS, let b = peerTS {
            merged.updatedAt = max(a, b)
        } else {
            merged.updatedAt = localTS ?? peerTS
        }

        // Metadata merge
        let primaryTitle = primary.title.trimmingCharacters(in: .whitespacesAndNewlines)
        merged.title = primaryTitle.isEmpty ? secondary.title : primary.title

        func mergeOptionalString(_ p: String?, _ s: String?) -> String? {
            if strictTimestampWinner { return p }
            if let p, !p.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return p }
            return s
        }
        merged.notes = mergeOptionalString(primary.notes, secondary.notes)
        merged.startDate = mergeOptionalString(primary.startDate, secondary.startDate)
        merged.dueDate = mergeOptionalString(primary.dueDate, secondary.dueDate)

        // Paired courseId + courseName merge
        func hasCourseBinding(_ task: PomodoroTask) -> Bool {
            if task.courseId != nil { return true }
            if let name = task.courseName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
            return false
        }
        if strictTimestampWinner {
            merged.courseId = primary.courseId
            merged.courseName = primary.courseName
        } else {
            let chosen = hasCourseBinding(primary) ? primary : (hasCourseBinding(secondary) ? secondary : primary)
            let other = hasCourseBinding(primary) ? secondary : (hasCourseBinding(secondary) ? primary : secondary)
            merged.courseId = chosen.courseId
            merged.courseName = chosen.courseName
            let chosenName = chosen.courseName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let otherName = other.courseName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if merged.courseId == nil,
               !chosenName.isEmpty,
               let otherId = other.courseId,
               !otherName.isEmpty,
               otherName.caseInsensitiveCompare(chosenName) == .orderedSame {
                merged.courseId = otherId
            } else if chosenName.isEmpty,
                      let chosenId = chosen.courseId,
                      other.courseId == chosenId,
                      !otherName.isEmpty {
                merged.courseName = other.courseName
            }
        }

        // Priority merge
        if strictTimestampWinner {
            merged.priority = primary.priority
        } else if primary.priority != .medium {
            merged.priority = primary.priority
        } else if secondary.priority != .medium {
            merged.priority = secondary.priority
        } else {
            merged.priority = .medium
        }

        // Linked targetMinutes + estimatedPomodoros merge
        if strictTimestampWinner {
            merged.targetMinutes = primary.targetMinutes
            merged.estimatedPomodoros = max(1, primary.estimatedPomodoros)
        } else if let m = primary.targetMinutes {
            merged.targetMinutes = m
            merged.estimatedPomodoros = m > 0 ? max(1, (m + 24) / 25) : max(1, primary.estimatedPomodoros)
        } else if let m = secondary.targetMinutes {
            merged.targetMinutes = m
            merged.estimatedPomodoros = m > 0 ? max(1, (m + 24) / 25) : max(1, secondary.estimatedPomodoros)
        } else {
            merged.targetMinutes = nil
            if primary.estimatedPomodoros != 2 {
                merged.estimatedPomodoros = max(1, primary.estimatedPomodoros)
            } else if secondary.estimatedPomodoros != 2 {
                merged.estimatedPomodoros = max(1, secondary.estimatedPomodoros)
            } else {
                merged.estimatedPomodoros = max(1, primary.estimatedPomodoros)
            }
        }

        // Atomic recurrence rule group merge
        let recSource: PomodoroTask
        if strictTimestampWinner {
            recSource = primary
        } else {
            let primaryHasRec = CalendarEventProjector.normalizedFrequency(primary.frequency) != "none"
            let secondaryHasRec = CalendarEventProjector.normalizedFrequency(secondary.frequency) != "none"
            if primaryHasRec {
                recSource = primary
            } else if secondaryHasRec {
                recSource = secondary
            } else {
                recSource = primary
            }
        }
        merged.frequency = recSource.frequency ?? "none"
        merged.customDaysOfWeek = recSource.customDaysOfWeek.flatMap { $0.isEmpty ? nil : $0 }
        merged.customWeeks = recSource.customWeeks.flatMap { $0.isEmpty ? nil : $0 }
        merged.endRepeatType = recSource.endRepeatType
        merged.endRepeatUntil = recSource.endRepeatUntil
        merged.endRepeatCount = recSource.endRepeatCount

        return merged
    }

    func applyPeerOperation(
        _ op: SyncOperation,
        courses: inout [Course],
        exceptions: inout [ScheduleException],
        semesters: inout [Semester],
        calendarEvents: inout [CalendarEvent],
        pomodoroTasks: inout [PomodoroTask],
        pomodoroRecords: inout [PomodoroRecord],
        timetableProfiles: inout [TimetableProfile],
        tombstones: inout [SyncTombstone],
        decoder: JSONDecoder
    ) {
        let tombstoneIds = Self.tombstoneIdSet(from: tombstones)
        func appendTombstoneIfNeeded(entityId: UUID, entityType: String) {
            let key = entityId.uuidString.lowercased()
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            if let idx = tombstones.firstIndex(where: { $0.entityType == entityType && $0.entityId.lowercased() == key }) {
                if nowMs > tombstones[idx].deletedAt {
                    tombstones[idx] = SyncTombstone(entityId: entityId.uuidString, entityType: entityType, deletedAt: nowMs)
                }
            } else {
                tombstones.append(SyncTombstone(entityId: entityId.uuidString, entityType: entityType, deletedAt: nowMs))
            }
        }
        if op.entityType == "course" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerCourse = try? decoder.decode(Course.self, from: payload) {
                    if !tombstoneIds.contains(peerCourse.id.uuidString) && !courses.contains(where: { $0.id == peerCourse.id }) {
                        courses.append(peerCourse)
                    }
                }
            case "UPDATE":
                if let payload = op.payload,
                   let peerCourse = try? decoder.decode(Course.self, from: payload) {
                    let deletedScheduleIds = Self.tombstoneIdSet(from: tombstones.filter { $0.entityType == "schedule" })
                    let activePeerSchedules = peerCourse.schedules.filter { !deletedScheduleIds.contains($0.id.uuidString) }
                    if let idx = courses.firstIndex(where: { $0.id == peerCourse.id }) {
                        var merged = courses[idx]
                        merged.name = peerCourse.name
                        if let peerTeacher = peerCourse.teacher { merged.teacher = peerTeacher }
                        if let peerCredit = peerCourse.credit { merged.credit = peerCredit }
                        merged.color = peerCourse.color
                        if let peerNotes = peerCourse.notes { merged.notes = peerNotes }
                        mergeSchedules(into: &merged, from: activePeerSchedules, tombstoneIds: deletedScheduleIds)
                        courses[idx] = merged
                    } else {
                        // Delete vs Modify conflict: Modify wins! Restore entity
                        var restored = peerCourse
                        restored.schedules = activePeerSchedules
                        courses.append(restored)
                    }
                }
            case "DELETE":
                courses.removeAll(where: { $0.id == op.entityId })
                appendTombstoneIfNeeded(entityId: op.entityId, entityType: "course")
            default:
                break
            }
        } else if op.entityType == "schedule" {
            if op.action == "DELETE" {
                for i in courses.indices {
                    courses[i].schedules.removeAll(where: { $0.id == op.entityId })
                }
                exceptions.removeAll(where: { $0.scheduleId == op.entityId })
                appendTombstoneIfNeeded(entityId: op.entityId, entityType: "schedule")
            }
        } else if op.entityType == "exception" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerEx = try? decoder.decode(ScheduleException.self, from: payload) {
                    if !tombstoneIds.contains(peerEx.id.uuidString)
                        && !tombstoneIds.contains(peerEx.scheduleId.uuidString)
                        && !exceptions.contains(where: { $0.id == peerEx.id }) {
                        exceptions.append(peerEx)
                    }
                }
            case "DELETE":
                exceptions.removeAll(where: { $0.id == op.entityId })
                appendTombstoneIfNeeded(entityId: op.entityId, entityType: "exception")
            default:
                break
            }
        } else if op.entityType == "semester" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerSem = try? decoder.decode(Semester.self, from: payload) {
                    if !tombstoneIds.contains(peerSem.id.uuidString) && !semesters.contains(where: { $0.id == peerSem.id }) {
                        semesters.append(peerSem)
                    }
                }
            case "UPDATE":
                if let payload = op.payload,
                   let peerSem = try? decoder.decode(Semester.self, from: payload) {
                    if let idx = semesters.firstIndex(where: { $0.id == peerSem.id }) {
                        semesters[idx] = peerSem
                    } else {
                        semesters.append(peerSem)
                    }
                }
            case "DELETE":
                semesters.removeAll(where: { $0.id == op.entityId })
                appendTombstoneIfNeeded(entityId: op.entityId, entityType: "semester")
            default:
                break
            }
        } else if op.entityType == "calendarEvent" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerEvent = try? decoder.decode(CalendarEvent.self, from: payload) {
                    if !tombstoneIds.contains(peerEvent.id.uuidString) && !calendarEvents.contains(where: { $0.id == peerEvent.id }) {
                        calendarEvents.append(peerEvent)
                    }
                }
            case "UPDATE":
                if let payload = op.payload,
                   let peerEvent = try? decoder.decode(CalendarEvent.self, from: payload) {
                    if let idx = calendarEvents.firstIndex(where: { $0.id == peerEvent.id }) {
                        calendarEvents[idx] = peerEvent.preservingLegacyReminder(from: calendarEvents[idx]).preservingExclusions(from: calendarEvents[idx])
                    } else {
                        calendarEvents.append(peerEvent)
                    }
                }
            case "DELETE":
                calendarEvents.removeAll(where: { $0.id == op.entityId })
                appendTombstoneIfNeeded(entityId: op.entityId, entityType: "calendarEvent")
            default:
                break
            }
        } else if op.entityType == "pomodoroTask" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerTask = try? decoder.decode(PomodoroTask.self, from: payload) {
                    if !tombstoneIds.contains(peerTask.id.uuidString) && !pomodoroTasks.contains(where: { $0.id == peerTask.id }) {
                        pomodoroTasks.append(peerTask)
                    }
                }
            case "UPDATE":
                if let payload = op.payload,
                   let peerTask = try? decoder.decode(PomodoroTask.self, from: payload) {
                    if let idx = pomodoroTasks.firstIndex(where: { $0.id == peerTask.id }) {
                        let opTimestamp = FastISODate.parseISO8601(op.timestamp)
                        pomodoroTasks[idx] = Self.mergeTask(
                            pomodoroTasks[idx],
                            peer: peerTask,
                            resolvedSemesterId: pomodoroTasks[idx].semesterId ?? peerTask.semesterId,
                            context: .operationUpdate(opTimestamp: opTimestamp)
                        )
                    } else {
                        pomodoroTasks.append(peerTask)
                    }
                }
            case "DELETE":
                pomodoroTasks.removeAll(where: { $0.id == op.entityId })
                appendTombstoneIfNeeded(entityId: op.entityId, entityType: "pomodoroTask")
            default:
                break
            }
        } else if op.entityType == "pomodoroRecord" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerRecord = try? decoder.decode(PomodoroRecord.self, from: payload) {
                    if !tombstoneIds.contains(peerRecord.id.uuidString) && !pomodoroRecords.contains(where: { $0.id == peerRecord.id }) {
                        pomodoroRecords.append(peerRecord)
                    }
                }
            case "DELETE":
                pomodoroRecords.removeAll(where: { $0.id == op.entityId })
                appendTombstoneIfNeeded(entityId: op.entityId, entityType: "pomodoroRecord")
            default:
                break
            }
        } else if op.entityType == "timetableProfile" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerProfile = try? decoder.decode(TimetableProfile.self, from: payload) {
                    if !tombstoneIds.contains(peerProfile.id.uuidString) && !timetableProfiles.contains(where: { $0.id == peerProfile.id }) {
                        timetableProfiles.append(peerProfile)
                    }
                }
            case "UPDATE":
                if let payload = op.payload,
                   let peerProfile = try? decoder.decode(TimetableProfile.self, from: payload) {
                    if let idx = timetableProfiles.firstIndex(where: { $0.id == peerProfile.id }) {
                        timetableProfiles[idx] = peerProfile
                    } else {
                        timetableProfiles.append(peerProfile)
                    }
                }
            case "DELETE":
                timetableProfiles.removeAll(where: { $0.id == op.entityId })
                appendTombstoneIfNeeded(entityId: op.entityId, entityType: "timetableProfile")
            default:
                break
            }
        }
    }
}
