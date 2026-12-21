import Foundation
import ClassFlowCore

extension LocalDatabase {
    /// Validates a cancellation cleanup plan against `currentPayload` and returns the mutated payload
    /// without touching disk so callers on a single-writer queue can coordinate backup and persistence.
    public func prepareCalendarCancellationCleanup(
        plan: CalendarCancellationCleanup.Plan,
        currentPayload: DatabasePayload
    ) throws -> (after: DatabasePayload, removedCount: Int, addedTombstones: [SyncTombstone]) {
        let scheduleIDs = Set(currentPayload.courses.flatMap { $0.schedules.map(\.id) })
        guard currentPayload.calendarEvents == plan.sourceEvents,
              currentPayload.exceptions == plan.sourceExceptions,
              scheduleIDs == plan.courseScheduleIDs else {
            throw NSError(
                domain: "ClassFlowMaintenance",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "数据已变化，请重新预览后再清理。"]
            )
        }

        var updated = currentPayload
        updated.calendarEvents = plan.events
        updated.exceptions = plan.exceptions
        let addedTombstones = Set(plan.removed.map(\.id)).map {
            SyncTombstone(entityId: $0.uuidString, entityType: "exception")
        }
        updated.tombstones.append(contentsOf: addedTombstones)
        return (after: updated, removedCount: plan.removed.count, addedTombstones: addedTombstones)
    }

    /// Writes a 0o600 atomic local recovery snapshot (without cloud credentials) inside `maintenance-backups`.
    @discardableResult
    public func writeMaintenanceBackup(_ payload: DatabasePayload) throws -> URL {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let backup = fileURL.deletingLastPathComponent().appendingPathComponent("maintenance-backups", isDirectory: true)
        try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let path = backup.appendingPathComponent("calendar-cancellations-\(UUID().uuidString).json")
        try encoder.encode(payload).write(to: path, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
        return path
    }

    /// Fails closed on stale previews. The backup and atomic replacement contain no cloud credentials.
    func applyCalendarCancellationCleanup(_ plan: CalendarCancellationCleanup.Plan) throws {
        let payload = try loadForAutomation()
        let prepared = try prepareCalendarCancellationCleanup(plan: plan, currentPayload: payload)
        // Keep a complete local recovery point before any destructive maintenance.
        try writeMaintenanceBackup(payload)
        try save(prepared.after)
    }
}
