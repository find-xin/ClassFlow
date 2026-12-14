import Foundation
import ClassFlowCore

extension AppState {
    // MARK: - BYOC Cloud Synchronization

    private func requeueLocalSyncEdits<T: Codable & Equatable & Identifiable>(
        baseline: [T],
        local: [T],
        merged: [T],
        type: String
    ) where T.ID == UUID {
        let before = Dictionary(baseline.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let currentIDs = Set(local.map(\.id))
        for item in local where before[item.id] != item {
            if let final = merged.first(where: { $0.id == item.id }), let data = try? JSONEncoder().encode(final) {
                _ = syncEngine.recordOperation(action: before[item.id] == nil ? "INSERT" : "UPDATE", entityType: type, entityId: item.id, payload: data)
            }
        }
        for old in baseline where !currentIDs.contains(old.id) {
            _ = syncEngine.recordOperation(action: "DELETE", entityType: type, entityId: old.id)
        }
    }

    public func flushPendingSaves() {
        databaseWriter.flushSync()
    }

    public func executeCloudSync(storage: StorageProvider) async throws -> SyncEngine.SyncSummary {
        guard !cloudSyncInProgress else {
            throw NSError(domain: "ClassFlowSync", code: 409, userInfo: [NSLocalizedDescriptionKey: "云同步正在进行，请稍后重试。"])
        }
        cloudSyncInProgress = true
        defer { cloudSyncInProgress = false }
        syncEngine.queueInitialDataIfNeeded(
            courses: courses,
            exceptions: exceptions,
            semesters: semesters,
            calendarEvents: calendarEvents,
            pomodoroTasks: pomodoroTasks,
            pomodoroRecords: pomodoroRecords,
            timetableProfiles: timetableProfiles
        )
        let baselineCourses = courses
        let baselineExceptions = exceptions
        let baselineSemesters = semesters
        let baselineCalendarEvents = calendarEvents
        let baselinePomodoroTasks = pomodoroTasks
        let baselinePomodoroRecords = pomodoroRecords
        let baselineProfiles = timetableProfiles
        var localCourses = courses
        var localExceptions = exceptions
        var localSemesters = semesters
        var localCalendarEvents = calendarEvents
        var localPomodoroTasks = pomodoroTasks
        var localPomodoroRecords = pomodoroRecords
        var localProfiles = timetableProfiles
        var localTombstones = tombstones

        let summary = try await syncEngine.executeSync(
            storage: storage,
            courses: &localCourses,
            exceptions: &localExceptions,
            semesters: &localSemesters,
            calendarEvents: &localCalendarEvents,
            pomodoroTasks: &localPomodoroTasks,
            pomodoroRecords: &localPomodoroRecords,
            timetableProfiles: &localProfiles,
            tombstones: &localTombstones
        )
        // Network awaits allow UI/MCP edits on the main actor. Rebase those edits before saving.
        localCourses = try LocalSyncRebase.merge(baseline: baselineCourses, local: courses, remote: localCourses)
        localExceptions = try LocalSyncRebase.merge(baseline: baselineExceptions, local: exceptions, remote: localExceptions)
        localSemesters = try LocalSyncRebase.merge(baseline: baselineSemesters, local: semesters, remote: localSemesters)
        localCalendarEvents = try LocalSyncRebase.merge(baseline: baselineCalendarEvents, local: calendarEvents, remote: localCalendarEvents)
        let exclusionSources = Dictionary(calendarEvents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        localCalendarEvents = localCalendarEvents.map { event in exclusionSources[event.id].map { event.preservingExclusions(from: $0) } ?? event }
        localPomodoroTasks = try LocalSyncRebase.merge(baseline: baselinePomodoroTasks, local: pomodoroTasks, remote: localPomodoroTasks)
        localPomodoroRecords = try LocalSyncRebase.merge(baseline: baselinePomodoroRecords, local: pomodoroRecords, remote: localPomodoroRecords)
        localProfiles = try LocalSyncRebase.merge(baseline: baselineProfiles, local: timetableProfiles, remote: localProfiles)
        // Requeue only concurrent local edits, carrying the merged record so peer fields survive.
        requeueLocalSyncEdits(baseline: baselineCourses, local: courses, merged: localCourses, type: "course")
        requeueLocalSyncEdits(baseline: baselineExceptions, local: exceptions, merged: localExceptions, type: "exception")
        requeueLocalSyncEdits(baseline: baselineSemesters, local: semesters, merged: localSemesters, type: "semester")
        requeueLocalSyncEdits(baseline: baselineCalendarEvents, local: calendarEvents, merged: localCalendarEvents, type: "calendarEvent")
        requeueLocalSyncEdits(baseline: baselinePomodoroTasks, local: pomodoroTasks, merged: localPomodoroTasks, type: "pomodoroTask")
        requeueLocalSyncEdits(baseline: baselinePomodoroRecords, local: pomodoroRecords, merged: localPomodoroRecords, type: "pomodoroRecord")
        requeueLocalSyncEdits(baseline: baselineProfiles, local: timetableProfiles, merged: localProfiles, type: "timetableProfile")
        localTombstones += tombstones.filter { local in !localTombstones.contains(where: { $0.entityId == local.entityId && $0.deletedAt == local.deletedAt }) }
        self.courses = localCourses
        self.exceptions = localExceptions
        self.semesters = localSemesters
        self.calendarEvents = localCalendarEvents
        self.pomodoroTasks = localPomodoroTasks
        self.pomodoroRecords = localPomodoroRecords
        self.timetableProfiles = localProfiles
        self.tombstones = localTombstones
        if let current = semesters.first(where: { $0.id == currentSemesterId })
            ?? semesters.first(where: { $0.isCurrent })
            ?? semesters.first {
            self.currentSemesterId = current.id
            self.selectedWeek = min(max(1, selectedWeek), max(1, current.totalWeeks))
        }
        save()
        return summary
    }

    public func executeForceCloudPull(storage: StorageProvider) async throws -> SyncEngine.SyncSummary {
        guard !cloudSyncInProgress else {
            throw NSError(domain: "ClassFlowSync", code: 409, userInfo: [NSLocalizedDescriptionKey: "云同步正在进行，请稍后重试。"])
        }
        cloudSyncInProgress = true
        defer { cloudSyncInProgress = false }
        var localCourses = courses
        var localExceptions = exceptions
        var localSemesters = semesters
        var localCalendarEvents = calendarEvents
        var localPomodoroTasks = pomodoroTasks
        var localPomodoroRecords = pomodoroRecords
        var localProfiles = timetableProfiles
        var localTombstones = tombstones

        let summary = try await syncEngine.executeForcePull(
            storage: storage,
            courses: &localCourses,
            exceptions: &localExceptions,
            semesters: &localSemesters,
            calendarEvents: &localCalendarEvents,
            pomodoroTasks: &localPomodoroTasks,
            pomodoroRecords: &localPomodoroRecords,
            timetableProfiles: &localProfiles,
            tombstones: &localTombstones
        )
        self.courses = SyncEngine.consolidateCourses(localCourses)
        self.exceptions = localExceptions
        self.semesters = localSemesters
        self.calendarEvents = localCalendarEvents
        self.pomodoroTasks = localPomodoroTasks
        self.pomodoroRecords = localPomodoroRecords
        self.timetableProfiles = localProfiles
        self.tombstones = localTombstones
        if let current = semesters.first(where: { $0.id == currentSemesterId })
            ?? semesters.first(where: { $0.isCurrent })
            ?? semesters.first {
            self.currentSemesterId = current.id
            self.selectedWeek = min(max(1, selectedWeek), max(1, current.totalWeeks))
        }
        save()
        return summary
    }

    /// Resolves configured WebDAV/S3 credentials off the main actor so Keychain lookups never hitch UI startup or ticks.
    public func resolveConfiguredStorageProvider() async -> (any StorageProvider)? {
        let providerType = CloudSettings.defaults.string(forKey: "sync_provider_type") ?? "webdav"
        if providerType == "webdav" {
            guard let url = CloudSettings.defaults.string(forKey: "webdav_url"), !url.isEmpty,
                  let user = CloudSettings.defaults.string(forKey: "webdav_user"), !user.isEmpty else {
                return nil
            }
            let prefix = CloudSettings.defaults.string(forKey: "webdav_path_prefix") ?? "ClassFlow/"
            let pwd = await Task.detached(priority: .utility) {
                CloudSettings.secret("webdav_pwd")
            }.value
            guard let pwd, !pwd.isEmpty else { return nil }
            let config = WebDAVStorageProvider.Configuration(
                serverURL: url,
                username: user,
                password: pwd,
                pathPrefix: prefix.isEmpty ? "ClassFlow/" : prefix
            )
            return WebDAVStorageProvider(config: config)
        } else {
            guard let endpoint = CloudSettings.defaults.string(forKey: "s3_endpoint"), !endpoint.isEmpty,
                  let bucket = CloudSettings.defaults.string(forKey: "s3_bucket"), !bucket.isEmpty else {
                return nil
            }
            let region = CloudSettings.defaults.string(forKey: "s3_region") ?? ""
            let prefix = CloudSettings.defaults.string(forKey: "s3_path_prefix") ?? "classflow-sync/"
            let secrets = await Task.detached(priority: .utility) {
                (CloudSettings.secret("s3_access_key"), CloudSettings.secret("s3_secret_key"))
            }.value
            guard let ak = secrets.0, !ak.isEmpty,
                  let sk = secrets.1, !sk.isEmpty else {
                return nil
            }
            let config = S3StorageProvider.Configuration(
                endpoint: endpoint,
                region: region,
                bucket: bucket,
                accessKey: ak,
                secretKey: sk,
                pathPrefix: prefix.isEmpty ? "classflow-sync/" : prefix
            )
            return S3StorageProvider(config: config)
        }
    }

    public func createConfiguredStorageProvider() -> (any StorageProvider)? {
        let providerType = CloudSettings.defaults.string(forKey: "sync_provider_type") ?? "webdav"
        if providerType == "webdav" {
            guard let url = CloudSettings.defaults.string(forKey: "webdav_url"), !url.isEmpty,
                  let user = CloudSettings.defaults.string(forKey: "webdav_user"), !user.isEmpty,
                  let pwd = CloudSettings.secret("webdav_pwd"), !pwd.isEmpty else {
                return nil
            }
            let prefix = CloudSettings.defaults.string(forKey: "webdav_path_prefix") ?? "ClassFlow/"
            let config = WebDAVStorageProvider.Configuration(
                serverURL: url,
                username: user,
                password: pwd,
                pathPrefix: prefix.isEmpty ? "ClassFlow/" : prefix
            )
            return WebDAVStorageProvider(config: config)
        } else {
            guard let ak = CloudSettings.secret("s3_access_key"), !ak.isEmpty,
                  let sk = CloudSettings.secret("s3_secret_key"), !sk.isEmpty,
                  let endpoint = CloudSettings.defaults.string(forKey: "s3_endpoint"), !endpoint.isEmpty,
                  let bucket = CloudSettings.defaults.string(forKey: "s3_bucket"), !bucket.isEmpty else {
                return nil
            }
            let region = CloudSettings.defaults.string(forKey: "s3_region") ?? ""
            let prefix = CloudSettings.defaults.string(forKey: "s3_path_prefix") ?? "classflow-sync/"
            let config = S3StorageProvider.Configuration(
                endpoint: endpoint,
                region: region,
                bucket: bucket,
                accessKey: ak,
                secretKey: sk,
                pathPrefix: prefix.isEmpty ? "classflow-sync/" : prefix
            )
            return S3StorageProvider(config: config)
        }
    }

    public func restartAutoSyncTimer() {
        autoSyncTask?.cancel()
        autoSyncTask = nil

        let intervalStr = settings.autoSyncInterval
        let seconds: Double
        switch intervalStr {
        case "15m": seconds = 15 * 60
        case "30m": seconds = 30 * 60
        case "1h": seconds = 60 * 60
        case "2h": seconds = 120 * 60
        case "6h": seconds = 360 * 60
        default: return
        }

        autoSyncTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(min(60.0, seconds * 0.05)))
                guard !Task.isCancelled, let self = self else { break }
                if !ProcessInfo.processInfo.isLowPowerModeEnabled,
                   let provider = await self.resolveConfiguredStorageProvider() {
                    _ = try? await self.executeCloudSync(storage: provider)
                }
            }
        }
    }
}
