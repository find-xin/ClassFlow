import Foundation

/// Centralized, thread-safe cached date/time formatters and pure clock parsing utilities
/// replacing repeated per-call `DateFormatter` / `ISO8601DateFormatter` allocations on hot paths.
public enum SharedFormatters {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var dateOnlyCache: [String: DateFormatter] = [:]
    nonisolated(unsafe) private static var dateTimeCache: [String: DateFormatter] = [:]
    nonisolated(unsafe) private static var shortDateTimeCache: [String: DateFormatter] = [:]
    nonisolated(unsafe) private static var chineseDateCache: [String: DateFormatter] = [:]
    nonisolated(unsafe) private static var hhmmCache: [String: DateFormatter] = [:]

    nonisolated(unsafe) private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        return formatter
    }()

    public static func iso8601String(from date: Date) -> String {
        lock.withLock {
            iso8601Formatter.string(from: date)
        }
    }

    public static func date(fromISO8601 string: String) -> Date? {
        lock.withLock {
            iso8601Formatter.date(from: string)
        }
    }

    public static func formatYYYYMMDD(_ date: Date, timeZone: TimeZone = .current) -> String {
        let key = timeZone.identifier
        return lock.withLock {
            let formatter = dateOnlyCache[key] ?? {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.calendar = Calendar(identifier: .gregorian)
                df.timeZone = timeZone
                df.dateFormat = "yyyy-MM-dd"
                dateOnlyCache[key] = df
                return df
            }()
            return formatter.string(from: date)
        }
    }

    public static func parseYYYYMMDD(_ value: String, timeZone: TimeZone = .current) -> Date? {
        let key = timeZone.identifier
        return lock.withLock {
            let formatter = dateOnlyCache[key] ?? {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.calendar = Calendar(identifier: .gregorian)
                df.timeZone = timeZone
                df.dateFormat = "yyyy-MM-dd"
                dateOnlyCache[key] = df
                return df
            }()
            return formatter.date(from: value)
        }
    }

    public static func formatDateTime(_ date: Date, timeZone: TimeZone = .current) -> String {
        let key = timeZone.identifier
        return lock.withLock {
            let formatter = dateTimeCache[key] ?? {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.calendar = Calendar(identifier: .gregorian)
                df.timeZone = timeZone
                df.dateFormat = "yyyy-MM-dd HH:mm"
                dateTimeCache[key] = df
                return df
            }()
            return formatter.string(from: date)
        }
    }

    public static func parseDateTime(_ value: String, timeZone: TimeZone = .current) -> Date? {
        let key = timeZone.identifier
        return lock.withLock {
            let formatter = dateTimeCache[key] ?? {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.calendar = Calendar(identifier: .gregorian)
                df.timeZone = timeZone
                df.dateFormat = "yyyy-MM-dd HH:mm"
                dateTimeCache[key] = df
                return df
            }()
            return formatter.date(from: value)
        }
    }

    public static func formatMonthDayClock(_ date: Date, timeZone: TimeZone = .current) -> String {
        let key = timeZone.identifier
        return lock.withLock {
            let formatter = shortDateTimeCache[key] ?? {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.timeZone = timeZone
                df.dateFormat = "MM-dd HH:mm"
                shortDateTimeCache[key] = df
                return df
            }()
            return formatter.string(from: date)
        }
    }

    public static func formatChineseMonthDay(_ date: Date, timeZone: TimeZone = .current) -> String {
        let key = timeZone.identifier
        return lock.withLock {
            let formatter = chineseDateCache[key] ?? {
                let df = DateFormatter()
                df.locale = Locale(identifier: "zh_CN")
                df.timeZone = timeZone
                df.dateFormat = "M月d日"
                chineseDateCache[key] = df
                return df
            }()
            return formatter.string(from: date)
        }
    }

    public static func parseClockMinutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":")
        guard parts.count >= 2,
              let h = Int(parts[0]),
              let m = Int(parts[1]) else { return nil }
        if h == 24 && m == 0 { return 24 * 60 }
        guard (0...23).contains(h), (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    public static func formatClock(_ minutes: Int) -> String {
        let clamped = max(0, min(23 * 60 + 59, minutes))
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    public static func formatHHMM(_ date: Date, timeZone: TimeZone = .current) -> String {
        let key = timeZone.identifier
        return lock.withLock {
            let formatter = hhmmCache[key] ?? {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.calendar = Calendar(identifier: .gregorian)
                df.timeZone = timeZone
                df.dateFormat = "HH:mm"
                hhmmCache[key] = df
                return df
            }()
            return formatter.string(from: date)
        }
    }
}
