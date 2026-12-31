import Foundation

/// Synchronization engine implementing the Device-Isolated Append-Only Log protocol.
public final class SyncEngine: @unchecked Sendable {
    public let deviceId: String
    public let deviceName: String
    private var localSequence: Int
    private var pendingOperations: [SyncOperation] = []
    private var peerSequences: [String: Int] = [:] // [peerDeviceId: lastSeenSeq]
    private var hasPublishedToStorage: Bool = false
    private var lastPublishedStateFingerprint: Int? = nil

    public struct SyncSummary: Sendable, Equatable {
        public var uploadedOperationsCount: Int
        public var downloadedPeerOperationsCount: Int
        public var conflictedOperationsCount: Int
        public var activeCoursesCount: Int
        public var snapshotPublished: Bool

        public init(
            uploadedOperationsCount: Int = 0,
            downloadedPeerOperationsCount: Int = 0,
            conflictedOperationsCount: Int = 0,
            activeCoursesCount: Int = 0,
            snapshotPublished: Bool = false
        ) {
            self.uploadedOperationsCount = uploadedOperationsCount
            self.downloadedPeerOperationsCount = downloadedPeerOperationsCount
            self.conflictedOperationsCount = conflictedOperationsCount
            self.activeCoursesCount = activeCoursesCount
            self.snapshotPublished = snapshotPublished
        }
    }

    public init(
        deviceId: String = "dev_" + UUID().uuidString.prefix(8).lowercased(),
        deviceName: String = "Apple Silicon Mac",
        initialSequence: Int = 0,
        initialPeerSequences: [String: Int] = [:]
    ) {
        self.deviceId = deviceId
        self.deviceName = deviceName
        self.localSequence = initialSequence
        self.peerSequences = initialPeerSequences
    }

    public static let tombstoneRetentionDays: Int = 90
    public static let maxTombstonesCount: Int = 1000

    public static func garbageCollectTombstones(_ tombstones: [SyncTombstone], referenceDate: Date = Date()) -> [SyncTombstone] {
        let cutoff = Int64((referenceDate.timeIntervalSince1970 - Double(tombstoneRetentionDays * 86400)) * 1000)
        var active = tombstones.filter { $0.deletedAt >= cutoff }
        if active.count > maxTombstonesCount {
            active = Array(active.sorted(by: { $0.deletedAt > $1.deletedAt }).prefix(maxTombstonesCount))
        }
        return active
    }

    public var peerSequenceSnapshot: [String: Int] { peerSequences }

    public var latestSequence: Int {
        localSequence
    }

    public var pendingCount: Int {
        pendingOperations.count
    }

    // MARK: - Local Operation Recording

    /// Queues initial snapshot data as INSERT operations if this client device has zero prior sequence history.
    public func queueInitialDataIfNeeded(
        courses: [Course],
        exceptions: [ScheduleException] = [],
        semesters: [Semester] = [],
        calendarEvents: [CalendarEvent] = [],
        pomodoroTasks: [PomodoroTask] = [],
        pomodoroRecords: [PomodoroRecord] = [],
        timetableProfiles: [TimetableProfile] = []
    ) {
        guard localSequence == 0 && pendingOperations.isEmpty else { return }
        let encoder = JSONEncoder()

        for s in semesters {
            if let data = try? encoder.encode(s) {
                _ = recordOperation(action: "INSERT", entityType: "semester", entityId: s.id, payload: data)
            }
        }
        for c in courses {
            if let data = try? encoder.encode(c) {
                _ = recordOperation(action: "INSERT", entityType: "course", entityId: c.id, payload: data)
            }
        }
        for e in exceptions {
            if let data = try? encoder.encode(e) {
                _ = recordOperation(action: "INSERT", entityType: "exception", entityId: e.id, payload: data)
            }
        }
        for ev in calendarEvents {
            if let data = try? encoder.encode(ev) {
                _ = recordOperation(action: "INSERT", entityType: "calendarEvent", entityId: ev.id, payload: data)
            }
        }
        for pt in pomodoroTasks {
            if let data = try? encoder.encode(pt) {
                _ = recordOperation(action: "INSERT", entityType: "pomodoroTask", entityId: pt.id, payload: data)
            }
        }
        for pr in pomodoroRecords {
            if let data = try? encoder.encode(pr) {
                _ = recordOperation(action: "INSERT", entityType: "pomodoroRecord", entityId: pr.id, payload: data)
            }
        }
        for pp in timetableProfiles {
            if let data = try? encoder.encode(pp) {
                _ = recordOperation(action: "INSERT", entityType: "timetableProfile", entityId: pp.id, payload: data)
            }
        }
    }

    /// Records a database mutation as an immutable append-only change operation.
    public func recordOperation(
        action: String,
        entityType: String,
        entityId: UUID,
        payload: Data? = nil
    ) -> SyncOperation {
        localSequence += 1
        var vectorClock = peerSequences
        vectorClock[deviceId] = localSequence

        let op = SyncOperation(
            opId: UUID(),
            deviceId: deviceId,
            sequence: localSequence,
            timestamp: FastISODate.iso8601String(),
            entityType: entityType,
            entityId: entityId,
            action: action,
            payload: payload,
            clientVectorClock: vectorClock
        )
        if let existingIdx = pendingOperations.lastIndex(where: { $0.entityType == entityType && $0.entityId == entityId }) {
            pendingOperations[existingIdx] = op
        } else {
            pendingOperations.append(op)
        }
        return op
    }

    // MARK: - Sync Orchestration

    /// Executes decentralized synchronization for courses and exceptions (backward-compatible overload).
    public func executeSync(
        storage: StorageProvider,
        courses: inout [Course],
        exceptions: inout [ScheduleException]
    ) async throws -> SyncSummary {
        var dummySemesters: [Semester] = []
        var dummyEvents: [CalendarEvent] = []
        var dummyTasks: [PomodoroTask] = []
        var dummyRecords: [PomodoroRecord] = []
        var dummyProfiles: [TimetableProfile] = []
        return try await executeSync(
            storage: storage,
            courses: &courses,
            exceptions: &exceptions,
            semesters: &dummySemesters,
            calendarEvents: &dummyEvents,
            pomodoroTasks: &dummyTasks,
            pomodoroRecords: &dummyRecords,
            timetableProfiles: &dummyProfiles
        )
    }

    /// Executes decentralized synchronization for courses, exceptions, semesters, and calendar events (backward-compatible overload).
    public func executeSync(
        storage: StorageProvider,
        courses: inout [Course],
        exceptions: inout [ScheduleException],
        semesters: inout [Semester],
        calendarEvents: inout [CalendarEvent]
    ) async throws -> SyncSummary {
        var dummyTasks: [PomodoroTask] = []
        var dummyRecords: [PomodoroRecord] = []
        var dummyProfiles: [TimetableProfile] = []
        return try await executeSync(
            storage: storage,
            courses: &courses,
            exceptions: &exceptions,
            semesters: &semesters,
            calendarEvents: &calendarEvents,
            pomodoroTasks: &dummyTasks,
            pomodoroRecords: &dummyRecords,
            timetableProfiles: &dummyProfiles
        )
    }

    /// Executes the full decentralized synchronization cycle against a StorageProvider for all domain entities.
    public func executeSync(
        storage: StorageProvider,
        courses: inout [Course],
        exceptions: inout [ScheduleException],
        semesters: inout [Semester],
        calendarEvents: inout [CalendarEvent],
        pomodoroTasks: inout [PomodoroTask],
        pomodoroRecords: inout [PomodoroRecord],
        timetableProfiles: inout [TimetableProfile],
        tombstones: inout [SyncTombstone]
    ) async throws -> SyncSummary {
        var summary = SyncSummary()
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        // 1. Register self in global device registry
        let registryPath = "global/device_registry.json"
        var registry = DeviceRegistry()
        if let existingRegistryData = try? await storage.readObject(path: registryPath) {
            registry = (try? decoder.decode(DeviceRegistry.self, from: existingRegistryData)) ?? DeviceRegistry()
        }
        if registry.devices[deviceId] != deviceName {
            registry.devices[deviceId] = deviceName
            let regData = try encoder.encode(registry)
            try await storage.writeObject(path: registryPath, data: regData, metadata: nil)
        }

        // 2. Upload pending local operations to own device path
        var latestRevFile = "revisions/latest.json"
        // Snapshot the batch before awaiting network writes: operations recorded while the
        // upload is in flight must stay queued and must never become the advertised revision.
        let uploadedOperations = Array(pendingOperations)
        let uploadedPendingCount = uploadedOperations.count
        let hasLocalOpsToUpload = uploadedPendingCount > 0
        if hasLocalOpsToUpload {
            for op in uploadedOperations {
                let revFileName = String(format: "%06d_%@.json", op.sequence, op.opId.uuidString)
                let revPath = "devices/\(deviceId)/revisions/\(revFileName)"
                let opData = try encoder.encode(op)
                try await storage.writeObject(path: revPath, data: opData, metadata: nil)
                summary.uploadedOperationsCount += 1
            }
            if let latestOp = uploadedOperations.last {
                latestRevFile = String(format: "revisions/%06d_%@.json", latestOp.sequence, latestOp.opId.uuidString)
            }
        }

        let preSyncFingerprint = Self.computeStateFingerprint(
            courses: courses,
            exceptions: exceptions,
            semesters: semesters,
            calendarEvents: calendarEvents,
            pomodoroTasks: pomodoroTasks,
            pomodoroRecords: pomodoroRecords,
            timetableProfiles: timetableProfiles,
            tombstones: tombstones
        )

        var needsBootstrapPublish = false
        var restoredLocalSequenceAhead = false
        if !hasLocalOpsToUpload && !hasPublishedToStorage {
            let ownManifestPath = "devices/\(deviceId)/device_manifest.json"
            if let ownManifestData = try? await storage.readObject(path: ownManifestPath) {
                hasPublishedToStorage = true
                if let ownManifest = try? decoder.decode(DeviceSyncManifest.self, from: ownManifestData),
                   localSequence > ownManifest.latestSequence {
                    // Pending operation journal is process-memory only; a persisted sequence ahead
                    // of our own manifest means offline edits survived a restart and must be
                    // published as a fresh snapshot instead of being overwritten by peers.
                    restoredLocalSequenceAhead = true
                }
            } else {
                needsBootstrapPublish = true
                if localSequence == 0 {
                    localSequence = 1
                }
            }
        }

        // Detect direct array/tombstone mutations made without calling recordOperation(...),
        // without triggering uploads during idle multi-device syncs.
        var hasUnqueuedLocalMutations = restoredLocalSequenceAhead
        if !hasLocalOpsToUpload && !needsBootstrapPublish && hasPublishedToStorage && !hasUnqueuedLocalMutations,
           let lastPublishedStateFingerprint,
           preSyncFingerprint != lastPublishedStateFingerprint {
            hasUnqueuedLocalMutations = true
            localSequence += 1
        }

        tombstones = Self.garbageCollectTombstones(tombstones)

        // 3. Scan and ingest peer device revisions & snapshots
        for (peerId, _) in registry.devices where peerId != deviceId {
            guard peerId.range(of: #"^[A-Za-z0-9._-]{1,128}$"#, options: .regularExpression) != nil else { continue }
            let peerManifestPath = "devices/\(peerId)/device_manifest.json"
            var peerManifest: DeviceSyncManifest? = nil
            if let peerManifestData = try? await storage.readObject(path: peerManifestPath) {
                peerManifest = try? decoder.decode(DeviceSyncManifest.self, from: peerManifestData)
            }

            let hasNeverSyncedWithPeer = (peerSequences[peerId] == nil)
            let previousSeenSeq = peerSequences[peerId] ?? 0
            let peerSeq = peerManifest?.latestSequence ?? (hasNeverSyncedWithPeer ? 1 : 0)

            if peerSeq > previousSeenSeq || hasNeverSyncedWithPeer {
                var appliedSeq = previousSeenSeq
                let rawSnapRel = peerManifest?.snapshotFile ?? "snapshots/snapshot.json"
                let snapRelPath: String
                if !rawSnapRel.isEmpty
                    && !rawSnapRel.hasPrefix("/")
                    && !rawSnapRel.contains("\\")
                    && !rawSnapRel.split(separator: "/").contains("..") {
                    snapRelPath = rawSnapRel
                } else {
                    snapRelPath = "snapshots/snapshot.json"
                }
                let snapFullPath = "devices/\(peerId)/\(snapRelPath)"
                if let snapData = try? await storage.readObject(path: snapFullPath),
                   let peerSnapshot = try? decoder.decode(DeviceSnapshot.self, from: snapData) {
                    applyPeerSnapshot(
                        peerSnapshot,
                        courses: &courses,
                        exceptions: &exceptions,
                        semesters: &semesters,
                        calendarEvents: &calendarEvents,
                        pomodoroTasks: &pomodoroTasks,
                        pomodoroRecords: &pomodoroRecords,
                        timetableProfiles: &timetableProfiles,
                        tombstones: &tombstones
                    )
                    summary.downloadedPeerOperationsCount += 1
                    appliedSeq = max(appliedSeq, peerSnapshot.sequence)
                }

                // Skip already-consumed revision files by prefix sequence before issuing HTTPS reads.
                let snapshotCaughtUp = (peerManifest?.latestSequence).map { appliedSeq >= $0 } ?? false
                let prefix = "devices/\(peerId)/revisions/"
                if !snapshotCaughtUp, let revObjects = try? await storage.listObjects(prefix: prefix) {
                    for obj in revObjects.sorted(by: { $0.key < $1.key }) {
                        if let filenameSeq = Self.revisionSequence(fromObjectKey: obj.key),
                           filenameSeq <= appliedSeq {
                            continue
                        }
                        let revData: Data
                        do {
                            revData = try await storage.readObject(path: obj.key)
                        } catch {
                            // Preserve appliedSeq at the last successfully processed revision so the next sync retries.
                            break
                        }
                        guard let peerOp = try? decoder.decode(SyncOperation.self, from: revData) else { continue }
                        guard peerOp.sequence > appliedSeq else { continue }

                        applyPeerOperation(
                            peerOp,
                            courses: &courses,
                            exceptions: &exceptions,
                            semesters: &semesters,
                            calendarEvents: &calendarEvents,
                            pomodoroTasks: &pomodoroTasks,
                            pomodoroRecords: &pomodoroRecords,
                            timetableProfiles: &timetableProfiles,
                            tombstones: &tombstones,
                            decoder: decoder
                        )
                        summary.downloadedPeerOperationsCount += 1
                        appliedSeq = max(appliedSeq, peerOp.sequence)
                    }
                }

                // Only advance the peer cursor through data actually applied. Transient snapshot/list
                // failures must leave the cursor behind so the next sync retries instead of skipping
                // the peer's updates forever.
                let targetSeq = peerManifest?.latestSequence ?? max(appliedSeq, 1)
                if appliedSeq >= targetSeq {
                    peerSequences[peerId] = max(previousSeenSeq, targetSeq)
                } else if appliedSeq > previousSeenSeq {
                    peerSequences[peerId] = appliedSeq
                } else if peerManifest == nil && appliedSeq > 0 {
                    peerSequences[peerId] = appliedSeq
                }
            }
        }

        // 4. Publish authoritative local snapshot/manifest once only when needed (no idle multi-device ping-pong)
        if hasLocalOpsToUpload || needsBootstrapPublish || hasUnqueuedLocalMutations {
            let publishedSequence: Int
            if hasLocalOpsToUpload, let lastUploaded = uploadedOperations.last {
                publishedSequence = lastUploaded.sequence
            } else {
                publishedSequence = localSequence
            }
            try await publishLocalSnapshotAndManifest(
                storage: storage,
                encoder: encoder,
                publishedSequence: publishedSequence,
                latestRevisionFile: latestRevFile,
                courses: courses,
                exceptions: exceptions,
                semesters: semesters,
                calendarEvents: calendarEvents,
                pomodoroTasks: pomodoroTasks,
                pomodoroRecords: pomodoroRecords,
                timetableProfiles: timetableProfiles,
                tombstones: tombstones
            )
            hasPublishedToStorage = true
            summary.snapshotPublished = true
            if uploadedPendingCount > 0 && pendingOperations.count >= uploadedPendingCount {
                pendingOperations.removeFirst(uploadedPendingCount)
            }
        }
        if hasPublishedToStorage {
            lastPublishedStateFingerprint = Self.computeStateFingerprint(
                courses: courses,
                exceptions: exceptions,
                semesters: semesters,
                calendarEvents: calendarEvents,
                pomodoroTasks: pomodoroTasks,
                pomodoroRecords: pomodoroRecords,
                timetableProfiles: timetableProfiles,
                tombstones: tombstones
            )
        }

        summary.activeCoursesCount = courses.count
        return summary
    }

    /// Forces complete local state replacement from the most comprehensive cloud/peer snapshot.
    /// Bypasses all local tombstones.
    public func executeForcePull(
        storage: StorageProvider,
        courses: inout [Course],
        exceptions: inout [ScheduleException],
        semesters: inout [Semester],
        calendarEvents: inout [CalendarEvent],
        pomodoroTasks: inout [PomodoroTask],
        pomodoroRecords: inout [PomodoroRecord],
        timetableProfiles: inout [TimetableProfile],
        tombstones: inout [SyncTombstone]
    ) async throws -> SyncSummary {
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()

        let registryPath = "global/device_registry.json"
        guard let existingRegistryData = try? await storage.readObject(path: registryPath),
              let registry = try? decoder.decode(DeviceRegistry.self, from: existingRegistryData) else {
            throw NSError(domain: "SyncEngine", code: 404, userInfo: [NSLocalizedDescriptionKey: "无法读取云端设备注册表"])
        }

        var bestSnapshot: DeviceSnapshot? = nil
        var bestPeerId: String? = nil
        var bestPeerSeq = 0
        var bestHasCourses = false
        var bestUpdatedAt: Date = .distantPast
        var bestCourseCount = -1

        for (peerId, _) in registry.devices where peerId != deviceId {
            var peerManifest: DeviceSyncManifest? = nil
            if let manifestData = try? await storage.readObject(path: "devices/\(peerId)/device_manifest.json") {
                peerManifest = try? decoder.decode(DeviceSyncManifest.self, from: manifestData)
            }
            let snapPath = "devices/\(peerId)/\(peerManifest?.snapshotFile ?? "snapshots/snapshot.json")"
            guard let snapData = try? await storage.readObject(path: snapPath),
                  let snap = try? decoder.decode(DeviceSnapshot.self, from: snapData) else { continue }

            let hasCourses = !snap.courses.isEmpty
            let updatedAt = (peerManifest.flatMap { FastISODate.parseISO8601($0.lastUpdated) }) ?? Date.distantPast
            let peerSeq = max(peerManifest?.latestSequence ?? 0, snap.sequence)
            let isBetter: Bool
            if bestSnapshot == nil {
                isBetter = true
            } else if hasCourses != bestHasCourses {
                isBetter = hasCourses
            } else if updatedAt != bestUpdatedAt {
                isBetter = updatedAt > bestUpdatedAt
            } else if peerSeq != bestPeerSeq {
                isBetter = peerSeq > bestPeerSeq
            } else {
                isBetter = snap.courses.count > bestCourseCount
            }
            if isBetter {
                bestSnapshot = snap
                bestPeerId = peerId
                bestPeerSeq = peerSeq
                bestHasCourses = hasCourses
                bestUpdatedAt = updatedAt
                bestCourseCount = snap.courses.count
            }
        }

        guard let targetSnapshot = bestSnapshot else {
            throw NSError(domain: "SyncEngine", code: 404, userInfo: [NSLocalizedDescriptionKey: "未在云端找到其他设备的有效快照"])
        }

        tombstones = Self.garbageCollectTombstones(targetSnapshot.tombstones)
        let tombstoneIds = Self.tombstoneIdSet(from: tombstones)

        courses = targetSnapshot.courses
            .filter { !tombstoneIds.contains($0.id.uuidString) }
            .map { course in
                var filtered = course
                filtered.schedules.removeAll(where: { tombstoneIds.contains($0.id.uuidString) })
                return filtered
            }
        exceptions = targetSnapshot.exceptions.filter {
            !tombstoneIds.contains($0.id.uuidString) && !tombstoneIds.contains($0.scheduleId.uuidString)
        }
        if !targetSnapshot.semesters.isEmpty {
            semesters = targetSnapshot.semesters
        }
        let exclusionSources = Dictionary(calendarEvents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        calendarEvents = targetSnapshot.calendarEvents
            .filter { !tombstoneIds.contains($0.id.uuidString) }
            .map { event in
                exclusionSources[event.id].map { event.preservingExclusions(from: $0) } ?? event
            }
        pomodoroTasks = targetSnapshot.pomodoroTasks.filter { !tombstoneIds.contains($0.id.uuidString) }
        pomodoroRecords = targetSnapshot.pomodoroRecords.filter { !tombstoneIds.contains($0.id.uuidString) }
        if !targetSnapshot.timetableProfiles.isEmpty {
            timetableProfiles = targetSnapshot.timetableProfiles.filter { !tombstoneIds.contains($0.id.uuidString) }
        }

        pendingOperations.removeAll()
        if let bestPeerId {
            peerSequences[bestPeerId] = max(peerSequences[bestPeerId] ?? 0, bestPeerSeq)
        }
        localSequence += 1
        try await publishLocalSnapshotAndManifest(
            storage: storage,
            encoder: encoder,
            publishedSequence: localSequence,
            latestRevisionFile: "revisions/latest.json",
            courses: courses,
            exceptions: exceptions,
            semesters: semesters,
            calendarEvents: calendarEvents,
            pomodoroTasks: pomodoroTasks,
            pomodoroRecords: pomodoroRecords,
            timetableProfiles: timetableProfiles,
            tombstones: tombstones
        )
        hasPublishedToStorage = true
        lastPublishedStateFingerprint = Self.computeStateFingerprint(
            courses: courses,
            exceptions: exceptions,
            semesters: semesters,
            calendarEvents: calendarEvents,
            pomodoroTasks: pomodoroTasks,
            pomodoroRecords: pomodoroRecords,
            timetableProfiles: timetableProfiles,
            tombstones: tombstones
        )

        var summary = SyncSummary()
        summary.uploadedOperationsCount = 1
        summary.downloadedPeerOperationsCount = courses.count
        summary.activeCoursesCount = courses.count
        summary.snapshotPublished = true
        return summary
    }

    /// Backward-compatible overload for executeSync without tombstones.
    public func executeSync(
        storage: StorageProvider,
        courses: inout [Course],
        exceptions: inout [ScheduleException],
        semesters: inout [Semester],
        calendarEvents: inout [CalendarEvent],
        pomodoroTasks: inout [PomodoroTask],
        pomodoroRecords: inout [PomodoroRecord],
        timetableProfiles: inout [TimetableProfile]
    ) async throws -> SyncSummary {
        var dummyTombstones: [SyncTombstone] = []
        return try await executeSync(
            storage: storage,
            courses: &courses,
            exceptions: &exceptions,
            semesters: &semesters,
            calendarEvents: &calendarEvents,
            pomodoroTasks: &pomodoroTasks,
            pomodoroRecords: &pomodoroRecords,
            timetableProfiles: &timetableProfiles,
            tombstones: &dummyTombstones
        )
    }

    // MARK: - Helpers

    private static func computeStateFingerprint(
        courses: [Course],
        exceptions: [ScheduleException],
        semesters: [Semester],
        calendarEvents: [CalendarEvent],
        pomodoroTasks: [PomodoroTask],
        pomodoroRecords: [PomodoroRecord],
        timetableProfiles: [TimetableProfile],
        tombstones: [SyncTombstone]
    ) -> Int {
        var hasher = Hasher()
        hasher.combine(courses)
        hasher.combine(exceptions)
        hasher.combine(semesters)
        hasher.combine(calendarEvents)
        hasher.combine(timetableProfiles)
        hasher.combine(tombstones)
        hasher.combine(pomodoroTasks.count)
        for task in pomodoroTasks {
            hasher.combine(task.id)
            hasher.combine(task.semesterId)
            hasher.combine(task.title)
            hasher.combine(task.courseId)
            hasher.combine(task.courseName)
            hasher.combine(task.estimatedPomodoros)
            hasher.combine(task.targetMinutes)
            hasher.combine(task.isCompleted)
            hasher.combine(task.completedPomodoros)
            hasher.combine(task.totalFocusMinutes)
            hasher.combine(task.priority)
            hasher.combine(task.notes)
            hasher.combine(task.startDate)
            hasher.combine(task.dueDate)
            hasher.combine(task.frequency)
            hasher.combine(task.customDaysOfWeek)
            hasher.combine(task.customWeeks)
            hasher.combine(task.endRepeatType)
            hasher.combine(task.endRepeatUntil)
            hasher.combine(task.endRepeatCount)
            hasher.combine(task.completedAt)
            hasher.combine(task.updatedAt)
        }
        hasher.combine(pomodoroRecords.count)
        for record in pomodoroRecords {
            hasher.combine(record.id)
            hasher.combine(record.durationMinutes)
            hasher.combine(record.completedAt)
            hasher.combine(record.taskTitle)
        }
        return hasher.finalize()
    }

    private static func revisionSequence(fromObjectKey key: String) -> Int? {
        let filename = (key as NSString).lastPathComponent
        guard let underscoreIdx = filename.firstIndex(of: "_"),
              let seq = Int(filename[..<underscoreIdx]) else {
            return nil
        }
        return seq
    }

    static func tombstoneIdSet(from tombstones: [SyncTombstone]) -> Set<String> {
        var ids = Set<String>()
        ids.reserveCapacity(tombstones.count * 2)
        for tombstone in tombstones {
            if let uuid = UUID(uuidString: tombstone.entityId) {
                ids.insert(uuid.uuidString)
                ids.insert(uuid.uuidString.lowercased())
            } else {
                ids.insert(tombstone.entityId)
            }
        }
        return ids
    }

    private func publishLocalSnapshotAndManifest(
        storage: StorageProvider,
        encoder: JSONEncoder,
        publishedSequence: Int,
        latestRevisionFile: String,
        courses: [Course],
        exceptions: [ScheduleException],
        semesters: [Semester],
        calendarEvents: [CalendarEvent],
        pomodoroTasks: [PomodoroTask],
        pomodoroRecords: [PomodoroRecord],
        timetableProfiles: [TimetableProfile],
        tombstones: [SyncTombstone]
    ) async throws {
        let snapshotFile = "snapshots/snapshot.json"
        let snapshot = DeviceSnapshot(
            deviceId: deviceId,
            sequence: publishedSequence,
            courses: courses,
            exceptions: exceptions,
            semesters: semesters,
            calendarEvents: calendarEvents,
            pomodoroTasks: pomodoroTasks,
            pomodoroRecords: pomodoroRecords,
            timetableProfiles: timetableProfiles,
            tombstones: tombstones
        )
        let snapData = try encoder.encode(snapshot)
        try await storage.writeObject(path: "devices/\(deviceId)/\(snapshotFile)", data: snapData, metadata: nil)

        let manifest = DeviceSyncManifest(
            schemaVersion: 1,
            deviceId: deviceId,
            deviceName: deviceName,
            latestSequence: publishedSequence,
            latestRevisionFile: latestRevisionFile,
            snapshotFile: snapshotFile
        )
        let manifestData = try encoder.encode(manifest)
        try await storage.writeObject(path: "devices/\(deviceId)/device_manifest.json", data: manifestData, metadata: nil)
    }
}
