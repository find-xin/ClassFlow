import Foundation

/// Parsed calendar event representation extracted from an RFC 5545 iCalendar stream.
public struct ICSEvent: Sendable, Identifiable, Equatable {
    public var id: String { uid }
    public var uid: String
    public var summary: String
    public var location: String?
    public var description: String?
    public var dateString: String // "YYYY-MM-DD"
    public var startTime: String  // "HH:mm"
    public var endTime: String    // "HH:mm"
    public var dayOfWeek: Int     // 1..7
    public var recurrenceRule: String?

    public init(
        uid: String,
        summary: String,
        location: String? = nil,
        description: String? = nil,
        dateString: String,
        startTime: String,
        endTime: String,
        dayOfWeek: Int,
        recurrenceRule: String? = nil
    ) {
        self.uid = uid
        self.summary = summary
        self.location = location
        self.description = description
        self.dateString = dateString
        self.startTime = startTime
        self.endTime = endTime
        self.dayOfWeek = dayOfWeek
        self.recurrenceRule = recurrenceRule
    }
}

/// Parses iCalendar (.ics) files and converts them into timetable course candidates or calendar events.
public struct ICSImporter: Sendable {
    public let weekCalculator: WeekCalculator

    public init(timeZoneId: String = "Asia/Shanghai") {
        self.weekCalculator = WeekCalculator(timeZoneId: timeZoneId)
    }

    /// Parses an RFC 5545 iCalendar string into structured ICSEvent records.
    public func parseICS(content: String) -> [ICSEvent] {
        let unfoldedLines = unfoldLines(content)
        var events: [ICSEvent] = []

        var inEvent = false
        var inAlarm = false
        var currentUid = ""
        var currentSummary = ""
        var currentLocation: String? = nil
        var currentDescription: String? = nil
        var currentDTStartLine = ""
        var currentDTEndLine = ""
        var currentRRule: String? = nil
        var nativeCalendarEvent = false

        for line in unfoldedLines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == "BEGIN:VEVENT" {
                inEvent = true
                inAlarm = false
                currentUid = UUID().uuidString
                currentSummary = ""
                currentLocation = nil
                currentDescription = nil
                currentDTStartLine = ""
                currentDTEndLine = ""
                currentRRule = nil
                nativeCalendarEvent = false
                continue
            }
            if trimmed == "END:VEVENT" {
                if inEvent && !nativeCalendarEvent && !currentSummary.isEmpty && !currentDTStartLine.isEmpty {
                    if let (dStr, sTime, eTime, dOfWeek) = parseDateTimes(
                        dtStartLine: currentDTStartLine,
                        dtEndLine: currentDTEndLine
                    ) {
                        events.append(ICSEvent(
                            uid: currentUid,
                            summary: currentSummary,
                            location: currentLocation,
                            description: currentDescription,
                            dateString: dStr,
                            startTime: sTime,
                            endTime: eTime,
                            dayOfWeek: dOfWeek,
                            recurrenceRule: currentRRule
                        ))
                    }
                }
                inEvent = false
                inAlarm = false
                continue
            }
            guard inEvent else { continue }
            if trimmed == "BEGIN:VALARM" {
                inAlarm = true
                continue
            }
            if trimmed == "END:VALARM" {
                inAlarm = false
                continue
            }
            // VALARM has its own DESCRIPTION/TRIGGER lines; never let them overwrite VEVENT metadata.
            if inAlarm { continue }

            if trimmed == "X-CLASSFLOW-SOURCE:CALENDAR_EVENT" {
                nativeCalendarEvent = true
            } else if let prop = splitICSProperty(trimmed) {
                switch prop.name {
                case "UID":
                    currentUid = prop.value
                case "SUMMARY":
                    currentSummary = unescapeICS(prop.value)
                case "LOCATION":
                    currentLocation = unescapeICS(prop.value)
                case "DESCRIPTION":
                    currentDescription = unescapeICS(prop.value)
                case "DTSTART":
                    currentDTStartLine = trimmed
                case "DTEND":
                    currentDTEndLine = trimmed
                case "RRULE":
                    currentRRule = prop.value
                default:
                    break
                }
            }
        }

        return events
    }

    /// Converts parsed ICS events into Course candidates for a given target semester.
    public func convertToCourses(
        events: [ICSEvent],
        semester: Semester
    ) -> [Course] {
        // Group events by normalized (summary, dayOfWeek, startTime, endTime)
        let grouped = Dictionary(grouping: events) { ev in
            "\(ev.summary.trimmingCharacters(in: .whitespacesAndNewlines))_\(ev.dayOfWeek)_\(ev.startTime)_\(ev.endTime)"
        }

        var candidateCourses: [Course] = []
        let colors = ["#4F46E5", "#0D9488", "#0284C7", "#E11D48", "#D97706", "#059669", "#7C3AED"]
        var colorIdx = 0

        for (_, cluster) in grouped {
            guard let first = cluster.first else { continue }
            let courseId = UUID()

            // Derive active weeks from dates in this cluster
            let activeWeeks = cluster.compactMap { ev -> Int? in
                weekCalculator.weekIndex(for: ev.dateString, semesterStartDate: semester.startDate)
            }.filter { $0 >= 1 && $0 <= semester.totalWeeks }

            let uniqueWeeks = Array(Set(activeWeeks)).sorted()
            guard !uniqueWeeks.isEmpty else { continue }
            let pattern: WeekPattern
            if uniqueWeeks == Array(1...max(1, semester.totalWeeks)) {
                pattern = .all
            } else {
                pattern = .custom(uniqueWeeks)
            }

            // Approximate section numbers from section times
            let startSec = semester.sections.first(where: { $0.startTime == first.startTime })?.section ?? 1
            let endSec = semester.sections.first(where: { $0.endTime == first.endTime })?.section ?? startSec

            let schedule = CourseSchedule(
                id: UUID(),
                courseId: courseId,
                dayOfWeek: first.dayOfWeek,
                startSection: startSec,
                endSection: max(startSec, endSec),
                classroom: first.location,
                weekPattern: pattern
            )

            let course = Course(
                id: courseId,
                semesterId: semester.id,
                name: first.summary,
                teacher: extractTeacher(from: first.description),
                color: colors[colorIdx % colors.count],
                notes: first.description,
                schedules: [schedule]
            )
            candidateCourses.append(course)
            colorIdx += 1
        }

        return candidateCourses
    }

    // MARK: - Internal Helpers

    private func unfoldLines(_ content: String) -> [String] {
        var result: [String] = []
        let rawLines = content.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")

        for line in rawLines {
            if line.hasPrefix(" ") || line.hasPrefix("\t") {
                if !result.isEmpty {
                    result[result.count - 1].append(String(line.dropFirst()))
                }
            } else {
                result.append(line)
            }
        }
        return result
    }

    private struct ICSProperty {
        let name: String
        let params: [String: String]
        let value: String
    }

    private func splitICSProperty(_ line: String) -> ICSProperty? {
        guard let colonIdx = line.firstIndex(of: ":") else { return nil }
        let head = String(line[..<colonIdx])
        let value = String(line[line.index(after: colonIdx)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = head.split(separator: ";").map(String.init)
        guard let name = parts.first?.uppercased() else { return nil }
        var params: [String: String] = [:]
        for part in parts.dropFirst() {
            guard let eq = part.firstIndex(of: "=") else { continue }
            let key = String(part[..<eq]).uppercased()
            let raw = String(part[part.index(after: eq)...])
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            params[key] = raw
        }
        return ICSProperty(name: name, params: params, value: value)
    }

    private func parseDateTimeValue(_ value: String, tzid: String?, defaultZone: TimeZone) -> Date? {
        var raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let isUTC = raw.hasSuffix("Z") || raw.hasSuffix("z")
        if isUTC { raw.removeLast() }
        let digits = raw.filter { $0.isNumber }
        guard digits.count >= 8 else { return nil }
        let chars = Array(digits)
        func int(_ range: Range<Int>) -> Int? {
            Int(String(chars[range]))
        }
        guard let year = int(0..<4), let month = int(4..<6), let day = int(6..<8) else { return nil }
        let hour = digits.count >= 10 ? int(8..<10) ?? 0 : 0
        let minute = digits.count >= 12 ? int(10..<12) ?? 0 : 0
        let second = digits.count >= 14 ? int(12..<14) ?? 0 : 0

        let zone: TimeZone
        if isUTC {
            zone = TimeZone(secondsFromGMT: 0) ?? defaultZone
        } else if let tzid, !tzid.isEmpty, let resolved = TimeZone(identifier: tzid) {
            zone = resolved
        } else {
            zone = defaultZone
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))
    }

    private func parseDateTimes(dtStartLine: String, dtEndLine: String) -> (String, String, String, Int)? {
        guard let startProp = splitICSProperty(dtStartLine),
              let startDate = parseDateTimeValue(
                startProp.value,
                tzid: startProp.params["TZID"],
                defaultZone: weekCalculator.timeZone
              ) else { return nil }
        var endDate = startDate
        if let endProp = splitICSProperty(dtEndLine),
           let parsedEnd = parseDateTimeValue(
               endProp.value,
               tzid: endProp.params["TZID"],
               defaultZone: weekCalculator.timeZone
           ) {
            endDate = parsedEnd
        }

        var targetCalendar = Calendar(identifier: .gregorian)
        targetCalendar.timeZone = weekCalculator.timeZone
        let startComps = targetCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: startDate)
        let endComps = targetCalendar.dateComponents([.hour, .minute], from: endDate)
        let dateString = String(format: "%04d-%02d-%02d", startComps.year ?? 1970, startComps.month ?? 1, startComps.day ?? 1)
        let startTime = String(format: "%02d:%02d", startComps.hour ?? 0, startComps.minute ?? 0)
        let endTime = String(format: "%02d:%02d", endComps.hour ?? 0, endComps.minute ?? 0)
        let weekday = targetCalendar.component(.weekday, from: startDate)
        let dayOfWeek = weekday == 1 ? 7 : weekday - 1
        return (dateString, startTime, endTime, dayOfWeek)
    }

    private func extractTeacher(from description: String?) -> String? {
        guard let description else { return nil }
        let lines = description.components(separatedBy: "\n")
        for line in lines {
            if line.hasPrefix("教师:") || line.hasPrefix("任课教师:") {
                let parts = line.split(separator: ":")
                if parts.count >= 2 {
                    return String(parts[1]).trimmingCharacters(in: .whitespaces)
                }
            }
        }
        return nil
    }

    private func unescapeICS(_ string: String) -> String {
        var result = ""
        result.reserveCapacity(string.count)
        var escaped = false
        for ch in string {
            if escaped {
                switch ch {
                case "n", "N":
                    result.append("\n")
                case ",":
                    result.append(",")
                case ";":
                    result.append(";")
                case "\\":
                    result.append("\\")
                default:
                    result.append("\\")
                    result.append(ch)
                }
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else {
                result.append(ch)
            }
        }
        if escaped {
            result.append("\\")
        }
        return result
    }
}
