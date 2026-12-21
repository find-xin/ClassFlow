import Foundation
import WidgetKit

/// Shared data manager handling disk synchronization between main app and widget extensions.
public struct WidgetDataStore: Sendable {
    public let fileURL: URL
    private let isCustomURL: Bool

    public init(customURL: URL? = nil) {
        if let customURL {
            self.fileURL = customURL
            self.isCustomURL = true
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("ClassFlow", isDirectory: true)
            self.fileURL = dir.appendingPathComponent("widget_data.json")
            self.isCustomURL = false
        }
    }

    private var candidateURLs: [URL] {
        Self.resolvedCandidateURLs(
            fileURL: fileURL,
            isCustomURL: isCustomURL,
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser
        )
    }

    /// Shared App Support + WidgetKit container locations (deduplicated, no world-readable /tmp copy).
    static func resolvedCandidateURLs(
        fileURL: URL,
        isCustomURL: Bool,
        homeDirectory: URL
    ) -> [URL] {
        if isCustomURL {
            return [fileURL]
        }
        let containerDir = homeDirectory.appendingPathComponent(
            "Library/Containers/org.classflow.ClassFlow.ClassFlowWidgets/Data/Library/Application Support/ClassFlow",
            isDirectory: true
        )
        let candidates = [
            fileURL,
            containerDir.appendingPathComponent("widget_data.json")
        ]
        var seen = Set<String>()
        return candidates.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    public func save(_ payload: WidgetTimelinePayload) throws {
        // Use a local encoder so concurrent callers cannot race a shared JSONEncoder instance.
        let encoder = JSONEncoder()
        let data = try encoder.encode(payload)

        var savedAny = false
        var lastError: Error?
        for url in candidateURLs {
            do {
                let folder = url.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                savedAny = true
            } catch {
                lastError = error
            }
        }
        if !savedAny, let lastError { throw lastError }
    }

    /// Enqueues widget payload encoding and atomic writes off the main actor via a shared coalescing writer.
    public func saveAsync(_ payload: WidgetTimelinePayload, reloadTimelines: Bool = true) {
        CoalescingWidgetWriter.shared.enqueue(payload, store: self, reloadTimelines: reloadTimelines)
    }

    public func load() -> WidgetTimelinePayload {
        let fileManager = FileManager.default
        var candidates: [(payload: WidgetTimelinePayload, modified: Date, order: Int)] = []
        for (order, url) in candidateURLs.enumerated() {
            guard let attrs = try? fileManager.attributesOfItem(atPath: url.path),
                  let data = try? Data(contentsOf: url),
                  let payload = try? JSONDecoder().decode(WidgetTimelinePayload.self, from: data) else {
                continue
            }
            let modified = (attrs[.modificationDate] as? Date) ?? .distantPast
            candidates.append((payload, modified, order))
        }
        candidates.sort { lhs, rhs in
            if lhs.modified != rhs.modified { return lhs.modified > rhs.modified }
            return lhs.order < rhs.order
        }
        return candidates.first?.payload ?? WidgetTimelinePayload()
    }
}

private final class CoalescingWidgetWriter: @unchecked Sendable {
    static let shared = CoalescingWidgetWriter()
    private let queue = DispatchQueue(label: "org.classflow.widget.writer", qos: .utility)
    private let lock = NSLock()
    private var pending: (payload: WidgetTimelinePayload, store: WidgetDataStore, reloadTimelines: Bool)?
    private var isScheduled = false

    func enqueue(_ payload: WidgetTimelinePayload, store: WidgetDataStore, reloadTimelines: Bool) {
        let shouldSchedule: Bool = lock.withLock {
            let shouldReload = reloadTimelines || (pending?.reloadTimelines ?? false)
            pending = (payload, store, shouldReload)
            if isScheduled { return false }
            isScheduled = true
            return true
        }
        guard shouldSchedule else { return }
        queue.async { [weak self] in
            self?.drain()
        }
    }

    private func drain() {
        while true {
            let work: (payload: WidgetTimelinePayload, store: WidgetDataStore, reloadTimelines: Bool)? = lock.withLock {
                guard let next = pending else {
                    isScheduled = false
                    return nil
                }
                pending = nil
                return next
            }
            guard let work else { break }
            try? work.store.save(work.payload)
            if work.reloadTimelines && Bundle.main.bundleIdentifier != nil {
                DispatchQueue.main.async {
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
        }
    }
}
