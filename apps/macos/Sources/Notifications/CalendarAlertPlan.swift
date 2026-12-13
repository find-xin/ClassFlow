import Foundation
import ClassFlowCore

/// Pure reminder plan for calendar events, independently testable without requesting OS notification permission.
struct CalendarAlertPlan: Equatable {
    var id: String
    var title: String
    var location: String?
    var fireDate: Date
    var eventStartDate: Date
    var startTimeText: String
    var offsetMinutes: Int
    var isAllDay: Bool
    var notes: String?
    var colorHex: String
    var eventId: UUID
    var date: String
    var isStartAlert: Bool

    static func make(
        events: [CalendarEvent],
        semesters: [Semester],
        exceptions: [ScheduleException],
        now: Date = Date(),
        limit: Int = 30,
        defaultAlertMinutes: Int? = nil,
        allDayAlertHour: Int = 8,
        allDayAlertMinute: Int = 30,
        calendar: Calendar = .current
    ) -> [CalendarAlertPlan] {
        let formatter = Self.posixDateTimeFormatter(calendar: calendar)
        let dateOnlyFormatter = Self.posixDateFormatter(calendar: calendar)

        let safeAllDayHour = max(0, min(23, allDayAlertHour))
        let safeAllDayMinute = max(0, min(59, allDayAlertMinute))
        let calculator = WeekCalculator(timeZoneId: calendar.timeZone.identifier)
        let projector = CalendarEventProjector(timeZone: calendar.timeZone)
        let nowDateStr = calculator.formatDate(now)

        struct EligibleEvent {
            let event: CalendarEvent
            let offset: Int
            let horizonStr: String
            let baseDate: String
            let isRecurring: Bool
        }
        var groupedBySemester: [UUID: (semester: Semester, firstWeek: Int, lastWeek: Int, items: [EligibleEvent])] = [:]

        for event in events {
            let resolvedOffset: Int?
            if let explicit = event.alertMinutesBefore {
                resolvedOffset = explicit
            } else if event.reminderConfigured != true {
                resolvedOffset = defaultAlertMinutes
            } else {
                resolvedOffset = nil
            }
            guard let offset = resolvedOffset, offset >= 0,
                  let semester = semesters.first(where: { $0.id == event.semesterId })
                    ?? semesters.first(where: { $0.isCurrent })
                    ?? semesters.first,
                  let horizon = calendar.date(byAdding: .day, value: max(8, offset / 1440 + 8), to: now) else { continue }

            let horizonStr = calculator.formatDate(horizon)
            let rawFirstWeek = calculator.weekIndex(for: nowDateStr, semesterStartDate: semester.startDate) ?? 1
            let rawLastWeek = calculator.weekIndex(for: horizonStr, semesterStartDate: semester.startDate) ?? rawFirstWeek
            guard rawLastWeek >= 1 else { continue }
            let firstWeek = max(1, rawFirstWeek)
            let lastWeek = max(firstWeek, rawLastWeek)

            let eligible = EligibleEvent(
                event: event,
                offset: offset,
                horizonStr: horizonStr,
                baseDate: event.startDate ?? String(event.startTime.prefix(10)),
                isRecurring: CalendarEventProjector.normalizedFrequency(event.frequency) != "none"
            )
            if var existing = groupedBySemester[semester.id] {
                existing.firstWeek = min(existing.firstWeek, firstWeek)
                existing.lastWeek = max(existing.lastWeek, lastWeek)
                existing.items.append(eligible)
                groupedBySemester[semester.id] = existing
            } else {
                groupedBySemester[semester.id] = (semester, firstWeek, lastWeek, [eligible])
            }
        }

        var plans: [CalendarAlertPlan] = []
        for group in groupedBySemester.values {
            let byEventId = Dictionary(uniqueKeysWithValues: group.items.map { ($0.event.id, $0) })
            let batchEvents = group.items.map(\.event)
            var seenByEvent: [UUID: Set<String>] = [:]

            for week in group.firstWeek...group.lastWeek {
                for item in projector.project(events: batchEvents, semester: group.semester, week: week, exceptions: exceptions) where item.status != .cancelled {
                    guard let eventId = item.calendarEventId,
                          let meta = byEventId[eventId],
                          item.date <= meta.horizonStr,
                          // Only the first day of a multi-day occurrence receives its reminder.
                          item.recurrenceOriginDate == nil || item.date == item.recurrenceOriginDate,
                          meta.isRecurring || item.date == meta.baseDate else { continue }
                    guard seenByEvent[eventId, default: []].insert(item.date).inserted else { continue }

                    let event = meta.event
                    let offset = meta.offset
                    let fire: Date
                    let start: Date
                    let startClockText: String

                    if event.isAllDay || item.isAllDay {
                        guard let dayStart = dateOnlyFormatter.date(from: item.date),
                              let morningAnchor = calendar.date(bySettingHour: safeAllDayHour, minute: safeAllDayMinute, second: 0, of: dayStart) else { continue }
                        let daysBefore = offset >= 1440 ? (offset / 1440) : 0
                        guard let scheduledDay = calendar.date(byAdding: .day, value: -daysBefore, to: morningAnchor) else { continue }
                        start = morningAnchor
                        fire = scheduledDay
                        startClockText = "全天"
                    } else {
                        let clock = String((item.startTime ?? "00:00").prefix(5))
                        guard let parsedStart = formatter.date(from: "\(item.date) \(clock)") else { continue }
                        start = parsedStart
                        fire = parsedStart.addingTimeInterval(-Double(offset * 60))
                        startClockText = clock
                    }

                    guard fire > now else { continue }
                    plans.append(CalendarAlertPlan(
                        id: "classflow_event_\(event.id)_\(item.date)",
                        title: event.title,
                        location: event.location,
                        fireDate: fire,
                        eventStartDate: start,
                        startTimeText: startClockText,
                        offsetMinutes: offset,
                        isAllDay: event.isAllDay || item.isAllDay,
                        notes: event.description,
                        colorHex: event.color,
                        eventId: event.id,
                        date: item.date,
                        isStartAlert: !event.isAllDay && offset == 0
                    ))
                }
            }
        }
        return Array(plans.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(max(0, limit)))
    }

    func toScheduledReminder() -> ScheduledReminder {
        let cleanLocation = location?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)

        let titleText: String
        let subtitleText: String?
        var bodyParts: [String] = []

        if isAllDay {
            titleText = "今日日程：\(title)"
            subtitleText = (cleanLocation?.isEmpty == false) ? "全天 · \(cleanLocation!)" : "全天日程"
            bodyParts.append(offsetMinutes >= 1440 ? "提前 \(offsetMinutes / 1440) 天提醒（\(date)）" : "今日全天日程")
        } else if offsetMinutes == 0 || isStartAlert {
            titleText = "日程开始：\(title)"
            subtitleText = (cleanLocation?.isEmpty == false) ? "\(startTimeText) · \(cleanLocation!)" : "\(startTimeText) 开始"
            bodyParts.append("日程现在开始（\(startTimeText)）")
        } else {
            titleText = "日程提醒：\(title)"
            let leadText = Self.formatOffset(offsetMinutes)
            subtitleText = (cleanLocation?.isEmpty == false) ? "还有 \(leadText) · \(cleanLocation!)" : "还有 \(leadText)开始"
            bodyParts.append("开始时间：\(startTimeText)")
        }

        if let loc = cleanLocation, !loc.isEmpty {
            bodyParts.append("地点：\(loc)")
        }
        if let note = cleanNotes, !note.isEmpty {
            let snippet = note.count > 48 ? String(note.prefix(48)) + "…" : note
            bodyParts.append(snippet)
        }

        return ScheduledReminder(
            id: id,
            category: .calendarEvent,
            title: titleText,
            subtitle: subtitleText,
            body: bodyParts.joined(separator: " | "),
            fireDate: fireDate,
            eventStartDate: eventStartDate,
            startTimeText: startTimeText,
            location: cleanLocation,
            colorHex: colorHex,
            targetTab: "timetable",
            sourceId: eventId.uuidString,
            isStartAlert: isStartAlert,
            allowsSnooze: true
        )
    }

    private static func formatOffset(_ minutes: Int) -> String {
        if minutes >= 1440 && minutes % 1440 == 0 {
            return "\(minutes / 1440) 天"
        }
        if minutes >= 60 && minutes % 60 == 0 {
            return "\(minutes / 60) 小时"
        }
        return "\(minutes) 分钟"
    }

    private static let formatterLock = NSLock()
    nonisolated(unsafe) private static var dateOnlyFormatters: [String: DateFormatter] = [:]
    nonisolated(unsafe) private static var dateTimeFormatters: [String: DateFormatter] = [:]

    fileprivate static func posixDateFormatter(calendar: Calendar) -> DateFormatter {
        let key = calendar.timeZone.identifier
        return formatterLock.withLock {
            if let cached = dateOnlyFormatters[key] { return cached }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = "yyyy-MM-dd"
            dateOnlyFormatters[key] = formatter
            return formatter
        }
    }

    fileprivate static func posixDateTimeFormatter(calendar: Calendar) -> DateFormatter {
        let key = calendar.timeZone.identifier
        return formatterLock.withLock {
            if let cached = dateTimeFormatters[key] { return cached }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
            dateTimeFormatters[key] = formatter
            return formatter
        }
    }
}

/// Pure reminder plan for Pomodoro/ToDo tasks with due dates.
enum TaskAlertPlan {
    static func make(
        tasks: [PomodoroTask],
        offsetMinutes: Int,
        allDayAlertHour: Int = 8,
        allDayAlertMinute: Int = 30,
        now: Date = Date(),
        limit: Int = 12,
        calendar: Calendar = .current
    ) -> [ScheduledReminder] {
        guard limit > 0, offsetMinutes >= 0 else { return [] }
        let dtFormatter = CalendarAlertPlan.posixDateTimeFormatter(calendar: calendar)
        let dFormatter = CalendarAlertPlan.posixDateFormatter(calendar: calendar)

        let horizon = calendar.date(byAdding: .day, value: 8, to: now) ?? now
        let safeHour = max(0, min(23, allDayAlertHour))
        let safeMinute = max(0, min(59, allDayAlertMinute))

        var plans: [ScheduledReminder] = []
        for task in tasks where !task.isCompleted {
            guard let rawDue = task.dueDate?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawDue.isEmpty else { continue }
            let normalizedDue = rawDue.replacingOccurrences(of: "T", with: " ")

            let dueDate: Date
            let fireDate: Date
            let timeText: String

            if normalizedDue.count >= 16, let parsed = dtFormatter.date(from: String(normalizedDue.prefix(16))) {
                dueDate = parsed
                fireDate = parsed.addingTimeInterval(-Double(offsetMinutes * 60))
                timeText = String(normalizedDue.dropFirst(11).prefix(5))
            } else if normalizedDue.count >= 10,
                      let day = dFormatter.date(from: String(normalizedDue.prefix(10))),
                      let morning = calendar.date(bySettingHour: safeHour, minute: safeMinute, second: 0, of: day) {
                dueDate = morning
                fireDate = morning
                timeText = "今日截止"
            } else {
                continue
            }

            guard fireDate > now, fireDate <= horizon else { continue }

            let subtitle = timeText == "今日截止"
                ? "今日待办截止提醒"
                : (offsetMinutes == 0 ? "截止时间 \(timeText)" : "距截止还有 \(offsetMinutes) 分钟（\(timeText)）")
            let body = task.notes?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                ? "截止：\(timeText) | \(task.notes!.prefix(60))"
                : "待办事项即将截止，请及时处理。"

            plans.append(ScheduledReminder(
                id: "classflow_task_\(task.id.uuidString)",
                category: .task,
                title: "待办提醒：\(task.title)",
                subtitle: subtitle,
                body: body,
                fireDate: fireDate,
                eventStartDate: dueDate,
                startTimeText: timeText,
                location: nil,
                colorHex: ReminderCategory.task.defaultAccentHex,
                targetTab: "study",
                sourceId: task.id.uuidString,
                isStartAlert: offsetMinutes == 0,
                allowsSnooze: true
            ))
        }

        return Array(plans.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(limit))
    }
}
