import Foundation
import ClassFlowCore

/// Local runtime state shared by the desktop UI and MCP. Never uses a timetable profile ID.
public struct FocusSession: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID = UUID()
    public var taskId: UUID?
    public var title: String
    public var mode: FocusMode = .pomodoro
    public var durationMinutes: Int
    public var startedAt: Date
    public var accumulatedSeconds: Int = 0
    public var pausedAt: Date?
    public var courseId: UUID?
    public var courseName: String?
    public var location: String?

    public func elapsedSeconds(at now: Date) -> Int {
        let elapsed = accumulatedSeconds + max(0, Int((pausedAt ?? now).timeIntervalSince(startedAt)))
        return mode == .countUp ? elapsed : min(durationMinutes * 60, elapsed)
    }

    public func remainingSeconds(at now: Date) -> Int {
        guard mode != .countUp else { return 0 }
        return max(0, durationMinutes * 60 - elapsedSeconds(at: now))
    }

    public func progress(at now: Date) -> Double {
        guard mode != .countUp else { return 1.0 }
        let total = max(1, durationMinutes * 60)
        return min(1.0, max(0.0, Double(elapsedSeconds(at: now)) / Double(total)))
    }

    public func isCompleted(at now: Date) -> Bool {
        mode != .countUp && pausedAt == nil && remainingSeconds(at: now) <= 0
    }

    public func expectedCompletionDate() -> Date? {
        guard mode != .countUp, pausedAt == nil else { return nil }
        let remainingFromStart = max(0, durationMinutes * 60 - accumulatedSeconds)
        return startedAt.addingTimeInterval(Double(remainingFromStart))
    }

    /// Concise live status string rendered in the macOS menu bar while focusing.
    public func menuBarStatusText(at now: Date) -> String {
        let displaySecs = mode == .countUp ? elapsedSeconds(at: now) : remainingSeconds(at: now)
        let clock = Self.formatClock(displaySecs)
        if pausedAt != nil {
            return "⏸ \(clock)"
        }
        return mode == .countUp ? "⏱ \(clock)" : "🍅 \(clock)"
    }

    /// Human-readable dual metric showing both elapsed and remaining duration.
    public func detailedProgressText(at now: Date, targetMinutes: Int? = nil) -> String {
        let elapsed = elapsedSeconds(at: now)
        let elapsedText = Self.formatCompactDuration(elapsed)
        if mode == .countUp {
            if let target = targetMinutes, target > 0 {
                let targetSecs = target * 60
                if elapsed < targetSecs {
                    return "已专注 \(elapsedText) · 距目标还差 \(Self.formatCompactDuration(targetSecs - elapsed))"
                }
                return "已专注 \(elapsedText) · 已达成 \(target) 分钟目标"
            }
            return "已专注 \(elapsedText)"
        }
        let remaining = remainingSeconds(at: now)
        return "已专注 \(elapsedText) · 还剩 \(Self.formatCompactDuration(remaining))"
    }

    public static func formatClock(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let hours = clamped / 3600
        let mins = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }

    public static func formatCompactDuration(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let hours = clamped / 3600
        let mins = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return mins > 0 ? "\(hours)小时\(mins)分" : "\(hours)小时"
        }
        if mins > 0 {
            return secs > 0 && mins < 10 ? "\(mins)分\(secs)秒" : "\(mins)分钟"
        }
        return "\(secs)秒"
    }
}
