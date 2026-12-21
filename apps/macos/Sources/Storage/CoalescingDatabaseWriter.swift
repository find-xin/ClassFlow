import Foundation
import ClassFlowCore

/// Single-writer serial queue that coalesces consecutive trailing fire-and-forget saves while
/// preserving strict FIFO ordering across strict writes, reads, and maintenance tasks.
internal final class CoalescingDatabaseWriter: @unchecked Sendable {
    private enum Op {
        case coalesced(LocalDatabase.DatabasePayload, LocalDatabase)
        case strict(LocalDatabase.DatabasePayload, LocalDatabase, CheckedContinuation<Void, Error>)
        case task(@Sendable () -> Void)
    }

    private final class ErrorBox: @unchecked Sendable {
        var error: Error?
    }

    private let queue = DispatchQueue(label: "org.classflow.database.writer", qos: .utility)
    private let queueKey = DispatchSpecificKey<Void>()
    private let lock = NSLock()
    private var pendingOps: [Op] = []
    private var isScheduled = false

    init() {
        queue.setSpecific(key: queueKey, value: ())
    }

    /// Enqueues a fire-and-forget save. Only merges into a trailing `.coalesced` snapshot so
    /// operations like `enqueue(A) -> writeAndWait(B) -> enqueue(C)` never reorder `C` before `B`.
    func enqueue(_ payload: LocalDatabase.DatabasePayload, to database: LocalDatabase) {
        let shouldSchedule: Bool = lock.withLock {
            if case .coalesced = pendingOps.last {
                pendingOps[pendingOps.count - 1] = .coalesced(payload, database)
            } else {
                pendingOps.append(.coalesced(payload, database))
            }
            if isScheduled { return false }
            isScheduled = true
            return true
        }
        guard shouldSchedule else { return }
        queue.async {
            self.drainPending()
        }
    }

    /// Pops a superseded trailing `.coalesced` snapshot, appends a strict write, and awaits durability.
    func writeAndWait(_ payload: LocalDatabase.DatabasePayload, to database: LocalDatabase) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let shouldSchedule: Bool = lock.withLock {
                if case .coalesced = pendingOps.last {
                    pendingOps.removeLast()
                }
                pendingOps.append(.strict(payload, database, continuation))
                if isScheduled { return false }
                isScheduled = true
                return true
            }
            guard shouldSchedule else { return }
            queue.async {
                self.drainPending()
            }
        }
    }

    /// Pops a superseded trailing `.coalesced` snapshot and drains synchronously on the single writer queue.
    func writeSync(_ payload: LocalDatabase.DatabasePayload, to database: LocalDatabase) throws {
        let errorBox = ErrorBox()
        lock.withLock {
            if case .coalesced = pendingOps.last {
                pendingOps.removeLast()
            }
            pendingOps.append(.task {
                do {
                    try database.save(payload)
                } catch {
                    errorBox.error = error
                }
            })
            isScheduled = true
        }
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            drainPending()
        } else {
            queue.sync { [weak self] in
                self?.drainPending()
            }
        }
        if let error = errorBox.error {
            throw error
        }
    }

    /// Runs a read or maintenance closure strictly in FIFO order after all prior queued writes,
    /// without dropping any trailing `.coalesced` write.
    func performSerialized<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
            let shouldSchedule: Bool = lock.withLock {
                pendingOps.append(.task {
                    do {
                        continuation.resume(returning: try body())
                    } catch {
                        continuation.resume(throwing: error)
                    }
                })
                if isScheduled { return false }
                isScheduled = true
                return true
            }
            guard shouldSchedule else { return }
            queue.async {
                self.drainPending()
            }
        }
    }

    func flushSync() {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            drainPending()
        } else {
            queue.sync { [weak self] in
                self?.drainPending()
            }
        }
    }

    func flushAsync() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let shouldSchedule: Bool = lock.withLock {
                pendingOps.append(.task {
                    continuation.resume()
                })
                if isScheduled { return false }
                isScheduled = true
                return true
            }
            guard shouldSchedule else { return }
            queue.async {
                self.drainPending()
            }
        }
    }

    private func drainPending() {
        while true {
            let nextOp: Op? = lock.withLock {
                guard !pendingOps.isEmpty else {
                    isScheduled = false
                    return nil
                }
                return pendingOps.removeFirst()
            }
            guard let nextOp else { break }
            switch nextOp {
            case .coalesced(let payload, let database):
                do {
                    try database.save(payload)
                } catch {
                    print("[AppState] Error saving database: \(error)")
                }
            case .strict(let payload, let database, let continuation):
                do {
                    try database.save(payload)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            case .task(let body):
                body()
            }
        }
    }
}
