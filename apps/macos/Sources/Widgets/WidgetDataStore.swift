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
        if isCustomURL {
            return [fileURL]
        }
        var urls = [fileURL]
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        let containerDir = homeDir.appendingPathComponent(
            "Library/Containers/org.classflow.ClassFlow.ClassFlowWidgets/Data/Library/Application Support/ClassFlow",
            isDirectory: true
        )
        urls.append(containerDir.appendingPathComponent("widget_data.json"))
        urls.append(URL(fileURLWithPath: "/tmp/classflow_widget_data.json"))
        return urls
    }

    public func save(_ payload: WidgetTimelinePayload) throws {
        // Use a local encoder so concurrent callers cannot race a shared JSONEncoder instance.
        let encoder = JSONEncoder()
        let data = try encoder.encode(payload)

        for url in candidateURLs {
            let folder = url.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Enqueues widget payload encoding and atomic writes off the main actor via a shared coalescing writer.
    public func saveAsync(_ payload: WidgetTimelinePayload, reloadTimelines: Bool = true) {
        CoalescingWidgetWriter.shared.enqueue(payload, store: self, reloadTimelines: reloadTimelines)
    }

    public func load() -> WidgetTimelinePayload {
        for url in candidateURLs {
            if FileManager.default.fileExists(atPath: url.path),
               let data = try? Data(contentsOf: url),
               let payload = try? JSONDecoder().decode(WidgetTimelinePayload.self, from: data) {
                return payload
            }
        }
        return WidgetTimelinePayload()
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
