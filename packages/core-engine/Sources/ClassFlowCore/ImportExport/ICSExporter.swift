import Foundation

/// Generates RFC 5545 compliant iCalendar (.ics) files from timetable occurrences.
public struct ICSExporter: Sendable {
    public let timelineEngine: TimelineEngine

    public init(timeZoneId: String = "Asia/Shanghai") {
        self.timelineEngine = TimelineEngine(timeZoneId: timeZoneId)
    }

    /// Exports an entire semester's course occurrences into an RFC 5545 iCalendar string.
    public func exportToICS(
        semester: Semester,
        courses: [Course],
        exceptions: [ScheduleException],
        calendarEvents: [CalendarEvent] = []
    ) throws -> String {
        var lines: [String] = []

        lines.append("BEGIN:VCALENDAR")
        lines.append("VERSION:2.0")
        lines.append("PRODID:-//ClassFlow//ClassFlow Timetable 1.0//CN")
        lines.append("CALSCALE:GREGORIAN")
        lines.append("METHOD:PUBLISH")
        lines.append("X-WR-CALNAME:\(escapeICS(semester.name))")
        let cleanedTimeZoneId = semester.timeZone
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
        let resolvedTimeZone = TimeZone(identifier: cleanedTimeZoneId)
        let safeTimeZoneId = resolvedTimeZone?.identifier ?? "Asia/Shanghai"
        lines.append("X-WR-TIMEZONE:\(safeTimeZoneId)")
        // CalendarEvent is fully Encodable; no optional field is dropped during native round trips.
        lines += try CalendarEventICSMetadata.lines(events: calendarEvents)

        // RFC 5545 VTIMEZONE covering the semester window, including daylight-saving transitions.
        let timeZone = resolvedTimeZone ?? TimeZone(secondsFromGMT: 8 * 3600) ?? .current
        lines += vtimezoneLines(
            timeZone: timeZone,
            tzid: safeTimeZoneId,
            startDate: semester.startDate,
            endDate: semester.endDate
        )

        let dtstamp = formatICSDate(Date())

        let eventByID = Dictionary(calendarEvents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let projector = CalendarEventProjector(timeZone: timeZone)
        // Iterate through all teaching weeks; skip ghost occurrences outside a schedule's active weeks.
        for weekNum in 1...max(1, semester.totalWeeks) {
            var occurrences = timelineEngine.generateOccurrences(
                semester: semester,
                courses: courses,
                exceptions: exceptions,
                forWeek: weekNum,
                showNonCurrentWeekCourses: false
            )

            occurrences += projector.project(events: calendarEvents, semester: semester, week: weekNum, exceptions: exceptions)
            for occ in occurrences {
                // Skip cancelled occurrences or output CANCELLED status
                guard occ.status != .cancelled else { continue }
                guard let startTime = occ.startTime, let endTime = occ.endTime else { continue }

                lines.append("BEGIN:VEVENT")
                lines.append("UID:\(occ.id)@classflow.org")
                if occ.sourceType == .calendarEvent { lines.append("X-CLASSFLOW-SOURCE:CALENDAR_EVENT") }
                lines.append("DTSTAMP:\(dtstamp)")

                let dtStart = formatDateTime(date: occ.date, time: startTime)
                let dtEnd = formatDateTime(date: occ.date, time: endTime)
                lines.append("DTSTART;TZID=\(safeTimeZoneId):\(dtStart)")
                lines.append("DTEND;TZID=\(safeTimeZoneId):\(dtEnd)")

                lines.append("SUMMARY:\(escapeICS(occ.title))")

                if let loc = occ.location, !loc.isEmpty {
                    lines.append("LOCATION:\(escapeICS(loc))")
                }

                var descriptionParts: [String] = []
                if let teacher = occ.teacher, !teacher.isEmpty {
                    descriptionParts.append("教师: \(teacher)")
                }
                if let credit = occ.credit, credit > 0 {
                    let creditText = credit.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(credit)) 学分" : "\(credit) 学分"
                    descriptionParts.append("学分: \(creditText)")
                }
                descriptionParts.append("周次: 第 \(occ.weekNumber) 周 (第 \(occ.startSection)-\(occ.endSection) 节)")
                if let notes = occ.notes, !notes.isEmpty {
                    descriptionParts.append("备注: \(notes)")
                }
                lines.append("DESCRIPTION:\(escapeICS(descriptionParts.joined(separator: "\n")))")

                lines.append("STATUS:CONFIRMED")
                let reminder = occ.calendarEventId.flatMap { eventByID[$0]?.alertMinutesBefore } ?? (occ.sourceType == .course ? 15 : nil)
                if let reminder {
                    lines.append("BEGIN:VALARM")
                    lines.append("ACTION:DISPLAY")
                    lines.append("DESCRIPTION:提醒: \(escapeICS(occ.title))")
                    lines.append("TRIGGER:-PT\(reminder)M")
                    lines.append("END:VALARM")
                }
                lines.append("END:VEVENT")
            }
        }

        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    private func vtimezoneLines(
        timeZone: TimeZone,
        tzid: String,
        startDate: String,
        endDate: String
    ) -> [String] {
        var lines = ["BEGIN:VTIMEZONE", "TZID:\(tzid)", "X-LIC-LOCATION:\(tzid)"]
        let calculator = WeekCalculator(timeZoneId: timeZone.identifier)
        let start = (calculator.parseDate(startDate) ?? Date(timeIntervalSince1970: 0))
            .addingTimeInterval(12 * 3600)
        let rawEnd = calculator.parseDate(endDate) ?? start
        let end = rawEnd.addingTimeInterval(36 * 3600)

        var transitions: [Date] = []
        var cursor = start.addingTimeInterval(-86400)
        for _ in 0..<8 {
            guard let next = timeZone.nextDaylightSavingTimeTransition(after: cursor) else { break }
            if next > start.addingTimeInterval(-86400) && next < end {
                transitions.append(next)
            }
            cursor = next.addingTimeInterval(1)
            if cursor > end { break }
        }

        func offsetText(_ seconds: Int) -> String {
            let sign = seconds >= 0 ? "+" : "-"
            let absValue = abs(seconds)
            return String(format: "%@%02d%02d", sign, absValue / 3600, (absValue % 3600) / 60)
        }
        func appendComponent(kind: String, from: Int, to: Int, name: String, dtstart: String) {
            lines.append("BEGIN:\(kind)")
            lines.append("TZOFFSETFROM:\(offsetText(from))")
            lines.append("TZOFFSETTO:\(offsetText(to))")
            lines.append("TZNAME:\(name)")
            lines.append("DTSTART:\(dtstart)")
            lines.append("END:\(kind)")
        }

        let initialOffset = timeZone.secondsFromGMT(for: start)
        let initialKind = timeZone.isDaylightSavingTime(for: start) ? "DAYLIGHT" : "STANDARD"
        let initialName = timeZone.abbreviation(for: start) ?? initialKind
        appendComponent(
            kind: initialKind,
            from: initialOffset,
            to: initialOffset,
            name: initialName,
            dtstart: "19700101T000000"
        )

        var previousOffset = initialOffset
        for transition in transitions {
            let nextOffset = timeZone.secondsFromGMT(for: transition.addingTimeInterval(120))
            guard nextOffset != previousOffset else { continue }
            let after = transition.addingTimeInterval(120)
            let kind = timeZone.isDaylightSavingTime(for: after) ? "DAYLIGHT" : "STANDARD"
            let name = timeZone.abbreviation(for: after) ?? kind
            // DTSTART uses the local wall time at the transition (computed from the old offset).
            let localTransition = Date(timeIntervalSince1970: transition.timeIntervalSince1970 + Double(previousOffset))
            let dtstart = FastISODate.formatDate(
                localTransition,
                format: "yyyyMMdd'T'HHmmss",
                timeZone: TimeZone(secondsFromGMT: 0) ?? .current
            )
            appendComponent(
                kind: kind,
                from: previousOffset,
                to: nextOffset,
                name: name,
                dtstart: dtstart
            )
            previousOffset = nextOffset
        }
        lines.append("END:VTIMEZONE")
        return lines
    }

    private func formatDateTime(date: String, time: String) -> String {
        // "2026-10-19" + "08:00" -> "20261019T080000"
        let d = date.replacingOccurrences(of: "-", with: "")
        let t = time.replacingOccurrences(of: ":", with: "")
        return "\(d)T\(t)00"
    }

    private func formatICSDate(_ date: Date) -> String {
        FastISODate.formatDate(date, format: "yyyyMMdd'T'HHmmss'Z'", timeZone: TimeZone(secondsFromGMT: 0)!)
    }

    private func escapeICS(_ string: String) -> String {
        var str = string.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        str = str.replacingOccurrences(of: "\\", with: "\\\\")
        str = str.replacingOccurrences(of: ";", with: "\\;")
        str = str.replacingOccurrences(of: ",", with: "\\,")
        str = str.replacingOccurrences(of: "\n", with: "\\n")
        return str
    }
}
