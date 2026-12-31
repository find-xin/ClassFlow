import Foundation

/// Zero-allocation, strict Gregorian ISO-8601 date arithmetic (`YYYY-MM-DD`).
/// Eliminates ICU `NSDateFormatter` cloning overhead in hot recurrence and timeline projection loops
/// while preserving exact `isLenient = false` Gregorian leap-year validation.
public enum FastISODate {
    /// Parses a strict `"YYYY-MM-DD"` ASCII string into a proleptic Gregorian day number
    /// where `1970-01-01 == 0`. Returns `nil` for malformed or impossible dates (e.g. `2026-02-29`).
    @inline(__always)
    public static func parseDayNumber(_ string: String) -> Int? {
        let utf8 = string.utf8
        guard utf8.count == 10 else { return nil }
        var iter = utf8.makeIterator()
        guard let y0 = iter.next(), let y1 = iter.next(), let y2 = iter.next(), let y3 = iter.next(),
              let dash1 = iter.next(), dash1 == 0x2D,
              let m0 = iter.next(), let m1 = iter.next(),
              let dash2 = iter.next(), dash2 == 0x2D,
              let d0 = iter.next(), let d1 = iter.next() else {
            return nil
        }
        guard isDigit(y0), isDigit(y1), isDigit(y2), isDigit(y3),
              isDigit(m0), isDigit(m1),
              isDigit(d0), isDigit(d1) else {
            return nil
        }
        let year = Int(y0 - 48) * 1000 + Int(y1 - 48) * 100 + Int(y2 - 48) * 10 + Int(y3 - 48)
        let month = Int(m0 - 48) * 10 + Int(m1 - 48)
        let day = Int(d0 - 48) * 10 + Int(d1 - 48)
        guard (1...12).contains(month), day >= 1, day <= daysInMonth(year: year, month: month) else {
            return nil
        }
        return daysFromCivil(year: year, month: month, day: day)
    }

    /// Parses the leading 10-character `"YYYY-MM-DD"` prefix of a date or date-time string.
    @inline(__always)
    public static func parsePrefixDayNumber(_ string: String) -> Int? {
        let utf8 = string.utf8
        guard utf8.count >= 10 else { return nil }
        if utf8.count == 10 { return parseDayNumber(string) }
        return parseDayNumber(String(string.prefix(10)))
    }

    /// Formats a day number (`1970-01-01 == 0`) into `"YYYY-MM-DD"` without ICU overhead.
    @inline(__always)
    public static func formatDayNumber(_ dayNumber: Int) -> String {
        let (y, m, d) = civilFromDays(dayNumber)
        var bytes = [UInt8](repeating: 0x30, count: 10)
        let safeY = max(0, min(9999, y))
        bytes[0] = UInt8(48 + (safeY / 1000) % 10)
        bytes[1] = UInt8(48 + (safeY / 100) % 10)
        bytes[2] = UInt8(48 + (safeY / 10) % 10)
        bytes[3] = UInt8(48 + safeY % 10)
        bytes[4] = 0x2D
        bytes[5] = UInt8(48 + (m / 10) % 10)
        bytes[6] = UInt8(48 + m % 10)
        bytes[7] = 0x2D
        bytes[8] = UInt8(48 + (d / 10) % 10)
        bytes[9] = UInt8(48 + d % 10)
        return String(decoding: bytes, as: UTF8.self)
    }

    /// ISO weekday: `1 = Monday, ..., 7 = Sunday` (`1970-01-01` was Thursday = 4).
    @inline(__always)
    public static func weekdayISO(dayNumber: Int) -> Int {
        (((dayNumber + 3) % 7) + 7) % 7 + 1
    }

    /// Howard Hinnant's exact O(1) Gregorian civil-to-days conversion (`1970-01-01 == 0`).
    @inline(__always)
    public static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    /// Howard Hinnant's exact O(1) days-to-Gregorian-civil conversion (`1970-01-01 == 0`).
    @inline(__always)
    public static func civilFromDays(_ z: Int) -> (year: Int, month: Int, day: Int) {
        let zShift = z + 719468
        let era = (zShift >= 0 ? zShift : zShift - 146096) / 146097
        let doe = zShift - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp + (mp < 10 ? 3 : -9)
        return (y + (m <= 2 ? 1 : 0), m, d)
    }

    @inline(__always)
    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
            return isLeap ? 29 : 28
        default: return 0
        }
    }

    @inline(__always)
    private static func isDigit(_ byte: UInt8) -> Bool {
        byte >= 0x30 && byte <= 0x39
    }

    // MARK: - Thread-Safe Shared Formatters

    private static let formatterLock = NSLock()
    nonisolated(unsafe) private static let sharedISO8601 = ISO8601DateFormatter()
    nonisolated(unsafe) private static let sharedISO8601Fractional: ISO8601DateFormatter = {
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return df
    }()
    nonisolated(unsafe) private static var dateFormatterCache: [String: DateFormatter] = [:]

    private static func cachedDateFormatter(format: String, timeZone: TimeZone, localeId: String = "en_US_POSIX") -> DateFormatter {
        let key = "\(format)|\(timeZone.identifier)|\(localeId)"
        if let existing = dateFormatterCache[key] {
            return existing
        }
        let df = DateFormatter()
        df.locale = Locale(identifier: localeId)
        df.timeZone = timeZone
        df.dateFormat = format
        dateFormatterCache[key] = df
        return df
    }

    public static func iso8601String(from date: Date = Date()) -> String {
        formatterLock.withLock {
            sharedISO8601.string(from: date)
        }
    }

    public static func parseISO8601(_ string: String) -> Date? {
        formatterLock.withLock {
            sharedISO8601.date(from: string) ?? sharedISO8601Fractional.date(from: string)
        }
    }

    public static func formatDate(_ date: Date, format: String = "yyyy-MM-dd", timeZone: TimeZone = .current) -> String {
        formatterLock.withLock {
            cachedDateFormatter(format: format, timeZone: timeZone).string(from: date)
        }
    }

    public static func parseDate(_ string: String, format: String = "yyyy-MM-dd", timeZone: TimeZone = .current) -> Date? {
        formatterLock.withLock {
            cachedDateFormatter(format: format, timeZone: timeZone).date(from: string)
        }
    }
}
