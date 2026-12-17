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
            tombstoneIndexByEntity[t.entityId] = idx
        }
        for pt in validPeerTombstones {
            if let idx = tombstoneIndexByEntity[pt.entityId] {
                if pt.deletedAt > tombstones[idx].deletedAt {
                    tombstones[idx] = pt
                }
            } else {
                tombstoneIndexByEntity[pt.entityId] = tombstones.count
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
                var merged = mergeTaskProgress(pomodoroTasks[idx], peer: pt)
                merged.semesterId = resolvedSemId
                pomodoroTasks[idx] = merged
            } else if let idx = taskIndexByTitle[titleKey] {
                pomodoroTasks[idx] = mergeTaskProgress(pomodoroTasks[idx], peer: pt)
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
        if !peer.sections.isEmpty && (isCurDefault || peer.sections != merged.sections) {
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
                $0.dayOfWeek == s.dayOfWeek && max($0.startSection, s.startSection) <= min($0.endSection, s.endSection)
            }) {
                var existingSched = course.schedules[existingSchedIdx]
                existingSched.startSection = min(existingSched.startSection, s.startSection)
                existingSched.endSection = max(existingSched.endSection, s.endSection)
                if existingSched.classroom == nil || existingSched.classroom!.isEmpty {
                    existingSched.classroom = s.classroom
                }
                if let w1 = existingSched.weekPattern.customWeeks, let w2 = s.weekPattern.customWeeks {
                    existingSched.weekPattern.customWeeks = Array(Set(w1 + w2)).sorted()
                } else if s.weekPattern.customWeeks != nil {
                    existingSched.weekPattern.customWeeks = s.weekPattern.customWeeks
                }
                course.schedules[existingSchedIdx] = existingSched
            } else if existingIds.insert(s.id).inserted {
                course.schedules.append(s)
            }
        }
    }

    private func mergeTaskProgress(_ local: PomodoroTask, peer: PomodoroTask) -> PomodoroTask {
        var merged = local
        if peer.isCompleted {
            merged.isCompleted = true
            merged.completedAt = peer.completedAt
        }
        merged.completedPomodoros = max(merged.completedPomodoros, peer.completedPomodoros)
        merged.totalFocusMinutes = max(merged.totalFocusMinutes, peer.totalFocusMinutes)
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
        if op.entityType == "course" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerCourse = try? decoder.decode(Course.self, from: payload) {
                    if !courses.contains(where: { $0.id == peerCourse.id }) {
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
                        merged.color = peerCourse.color
                        if !activePeerSchedules.isEmpty || peerCourse.schedules.isEmpty {
                            merged.schedules = activePeerSchedules
                        }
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
                tombstones.append(SyncTombstone(entityId: op.entityId.uuidString, entityType: "course"))
            default:
                break
            }
        } else if op.entityType == "schedule" {
            if op.action == "DELETE" {
                for i in courses.indices {
                    courses[i].schedules.removeAll(where: { $0.id == op.entityId })
                }
                exceptions.removeAll(where: { $0.scheduleId == op.entityId })
                tombstones.append(SyncTombstone(entityId: op.entityId.uuidString, entityType: "schedule"))
            }
        } else if op.entityType == "exception" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerEx = try? decoder.decode(ScheduleException.self, from: payload) {
                    if !exceptions.contains(where: { $0.id == peerEx.id }) {
                        exceptions.append(peerEx)
                    }
                }
            case "DELETE":
                exceptions.removeAll(where: { $0.id == op.entityId })
                tombstones.append(SyncTombstone(entityId: op.entityId.uuidString, entityType: "exception"))
            default:
                break
            }
        } else if op.entityType == "semester" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerSem = try? decoder.decode(Semester.self, from: payload) {
                    if !semesters.contains(where: { $0.id == peerSem.id }) {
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
                tombstones.append(SyncTombstone(entityId: op.entityId.uuidString, entityType: "semester"))
            default:
                break
            }
        } else if op.entityType == "calendarEvent" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerEvent = try? decoder.decode(CalendarEvent.self, from: payload) {
                    if !calendarEvents.contains(where: { $0.id == peerEvent.id }) {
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
                tombstones.append(SyncTombstone(entityId: op.entityId.uuidString, entityType: "calendarEvent"))
            default:
                break
            }
        } else if op.entityType == "pomodoroTask" {
            switch op.action {
            case "INSERT":
                if let payload = op.payload,
                   let peerTask = try? decoder.decode(PomodoroTask.self, from: payload) {
                    if !pomodoroTasks.contains(where: { $0.id == peerTask.id }) {
                        pomodoroTasks.append(peerTask)
                    }
                }
            case "UPDATE":
                if let payload = op.payload,
                   let peerTask = try? decoder.decode(PomodoroTask.self, from: payload) {
                    if let idx = pomodoroTasks.firstIndex(where: { $0.id == peerTask.id }) {
                        pomodoroTasks[idx] = mergeTaskProgress(pomodoroTasks[idx], peer: peerTask)
                    } else {
                        pomodoroTasks.append(peerTask)
                    }
                }
            case "DELETE":
                pomodoroTasks.removeAll(where: { $0.id == op.entityId })
                tombstones.append(SyncTombstone(entityId: op.entityId.uuidString, entityType: "pomodoroTask"))
            default:
                break
            }
        } else if op.entityType == "pomodoroRecord" {
            if op.action == "INSERT", let payload = op.payload,
               let peerRecord = try? decoder.decode(PomodoroRecord.self, from: payload) {
                if !pomodoroRecords.contains(where: { $0.id == peerRecord.id }) {
                    pomodoroRecords.append(peerRecord)
                }
            }
        } else if op.entityType == "timetableProfile" {
            switch op.action {
            case "INSERT", "UPDATE":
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
                tombstones.append(SyncTombstone(entityId: op.entityId.uuidString, entityType: "timetableProfile"))
            default:
                break
            }
        }
    }
}
