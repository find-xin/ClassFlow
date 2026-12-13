import Foundation
import ClassFlowCore

/// Notification eligibility is stricter than the timetable's optional ghost-course display.
enum CourseNotificationPlan {
    static func eligible(_ items: [TimelineItem]) -> [TimelineItem] {
        items.filter { $0.sourceType == .course && $0.isCurrentWeek && $0.status != .cancelled }
            .sorted { ($0.date, $0.startTime ?? "99:99", $0.id) < ($1.date, $1.startTime ?? "99:99", $1.id) }
    }

    struct Briefing {
        let id: String
        let date: Date
        let items: [TimelineItem]
    }

    /// Generates course pre-class and optional start-time reminders with locale-safe POSIX parsing.
    static func alerts(
        occurrences: [TimelineItem],
        offsetMinutes: Int,
        includeStartAlert: Bool = false,
        now: Date = Date(),
        calendar: Calendar = .current,
        limit: Int = 36
    ) -> [ScheduledReminder] {
        guard limit > 0, offsetMinutes > 0 || includeStartAlert else { return [] }
        let df = posixDateTimeFormatter(calendar: calendar)
        var plans: [ScheduledReminder] = []

        for item in eligible(occurrences) {
            let startTimeStr = normalizedClock(item.startTime) ?? "08:00"
            guard let startDate = df.date(from: "\(item.date) \(startTimeStr)") else { continue }
            let sectionLabel = item.startSection == item.endSection
                ? "第 \(item.startSection) 节"
                : "第 \(item.startSection)-\(item.endSection) 节"
            let cleanRoom = item.location?.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanTeacher = item.teacher?.trimmingCharacters(in: .whitespacesAndNewlines)

            if offsetMinutes > 0 {
                let fireDate = startDate.addingTimeInterval(-Double(offsetMinutes * 60))
                if fireDate > now {
                    var subtitleParts = ["还有 \(offsetMinutes) 分钟"]
                    if let room = cleanRoom, !room.isEmpty {
                        subtitleParts.append("教室：\(room)")
                    }
                    var bodyParts = ["\(startTimeStr) 上课（\(sectionLabel)）"]
                    if let teacher = cleanTeacher, !teacher.isEmpty {
                        bodyParts.append("教师：\(teacher)")
                    }
                    plans.append(ScheduledReminder(
                        id: "classflow_alert_\(item.id)",
                        category: .course,
                        title: "即将上课：\(item.title)",
                        subtitle: subtitleParts.joined(separator: " · "),
                        body: bodyParts.joined(separator: " | "),
                        fireDate: fireDate,
                        eventStartDate: startDate,
                        startTimeText: startTimeStr,
                        location: cleanRoom,
                        colorHex: item.color,
                        targetTab: "timetable",
                        sourceId: item.courseId?.uuidString ?? item.id,
                        isStartAlert: false,
                        allowsSnooze: true
                    ))
                }
            }

            if includeStartAlert && startDate > now {
                var subtitleParts = [sectionLabel]
                if let room = cleanRoom, !room.isEmpty {
                    subtitleParts.append("教室：\(room)")
                }
                var bodyParts = ["现在开始（\(startTimeStr)）"]
                if let teacher = cleanTeacher, !teacher.isEmpty {
                    bodyParts.append("教师：\(teacher)")
                }
                plans.append(ScheduledReminder(
                    id: "classflow_alert_start_\(item.id)",
                    category: .course,
                    title: "开始上课：\(item.title)",
                    subtitle: subtitleParts.joined(separator: " · "),
                    body: bodyParts.joined(separator: " | "),
                    fireDate: startDate,
                    eventStartDate: startDate,
                    startTimeText: startTimeStr,
                    location: cleanRoom,
                    colorHex: item.color,
                    targetTab: "timetable",
                    sourceId: item.courseId?.uuidString ?? item.id,
                    isStartAlert: true,
                    allowsSnooze: true
                ))
            }
        }

        return Array(
            plans.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
                .prefix(limit)
        )
    }

    /// Legacy course-only briefing helper preserved for existing callers and unit tests.
    static func briefings(_ items: [TimelineItem], hour: Int, minute: Int, now: Date = Date(), calendar: Calendar = .current) -> [Briefing] {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return [] }
        let formatter = posixDateFormatter(calendar: calendar)
        let active = eligible(items)
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), fire > now else { return nil }
            let key = formatter.string(from: day)
            return Briefing(id: "classflow_daily_briefing_" + key, date: fire, items: active.filter { $0.date == key })
        }
    }

    /// Builds 7-day morning briefings summarizing courses, calendar events, and due tasks together.
    static func unifiedBriefings(
        courseOccurrences: [TimelineItem],
        events: [CalendarEvent],
        tasks: [PomodoroTask],
        semesters: [Semester],
        exceptions: [ScheduleException],
        hour: Int,
        minute: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [ScheduledReminder] {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return [] }
        let formatter = posixDateFormatter(calendar: calendar)
        let activeCourses = eligible(courseOccurrences)
        let projectedEvents = projectEventsForBriefing(
            events: events,
            semesters: semesters,
            exceptions: exceptions,
            now: now,
            calendar: calendar
        )
        let pendingTasks = tasks.filter { !$0.isCompleted }

        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fire > now else { return nil }
            let key = formatter.string(from: day)
            let dayCourses = activeCourses.filter { $0.date == key }
            let dayEvents = projectedEvents.filter { $0.date == key }
            let dayTasks = pendingTasks.filter { task in
                guard let due = task.dueDate, due.count >= 10 else { return false }
                return String(due.prefix(10)) == key
            }

            let summary = formatBriefingText(courses: dayCourses, events: dayEvents, tasks: dayTasks)
            return ScheduledReminder(
                id: "classflow_daily_briefing_\(key)",
                category: .dailyBriefing,
                title: summary.title,
                subtitle: summary.subtitle,
                body: summary.body,
                fireDate: fire,
                eventStartDate: fire,
                startTimeText: String(format: "%02d:%02d", hour, minute),
                location: nil,
                colorHex: ReminderCategory.dailyBriefing.defaultAccentHex,
                targetTab: dayCourses.isEmpty && !dayEvents.isEmpty ? "schedule" : "timetable",
                sourceId: key,
                isStartAlert: false,
                allowsSnooze: false
            )
        }
    }

    private static func formatBriefingText(
        courses: [TimelineItem],
        events: [TimelineItem],
        tasks: [PomodoroTask]
    ) -> (title: String, subtitle: String?, body: String) {
        var countParts: [String] = []
        if !courses.isEmpty { countParts.append("\(courses.count) 节课") }
        if !events.isEmpty { countParts.append("\(events.count) 个日程") }
        if !tasks.isEmpty { countParts.append("\(tasks.count) 项待办到期") }

        guard !countParts.isEmpty else {
            return (
                title: "今日行程概览",
                subtitle: "全天无排期",
                body: "今天暂无课程、日程与到期待办，享受轻松的一天！"
            )
        }

        let subtitle = "今日共 " + countParts.joined(separator: " · ")

        let timedItems = (courses + events)
            .filter { !$0.isAllDay }
            .sorted { ($0.startTime ?? "99:99", $0.id) < ($1.startTime ?? "99:99", $1.id) }
        let allDayEvents = events.filter(\.isAllDay)

        var details: [String] = []
        if let first = timedItems.first {
            let timePrefix = normalizedClock(first.startTime).map { "\($0) " } ?? ""
            let roomSuffix = first.location.flatMap { loc -> String? in
                let trimmed = loc.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : "（\(trimmed)）"
            } ?? ""
            let kindLabel = first.sourceType == .course ? "首节课" : "首个日程"
            details.append("\(kindLabel)：\(timePrefix)《\(first.title)》\(roomSuffix)")
        } else if let firstAllDay = allDayEvents.first {
            details.append("全天日程：《\(firstAllDay.title)》")
        }

        if let firstTask = tasks.first {
            details.append("待办截止：《\(firstTask.title)》")
        }

        return (
            title: "今日行程概览",
            subtitle: subtitle,
            body: details.joined(separator: "；")
        )
    }

    private static func projectEventsForBriefing(
        events: [CalendarEvent],
        semesters: [Semester],
        exceptions: [ScheduleException],
        now: Date,
        calendar: Calendar
    ) -> [TimelineItem] {
        guard !events.isEmpty else { return [] }
        let calculator = WeekCalculator(timeZoneId: calendar.timeZone.identifier)
        let horizon = calendar.date(byAdding: .day, value: 8, to: now) ?? now
        let todayStr = calculator.formatDate(now)
        let horizonStr = calculator.formatDate(horizon)
        let projector = CalendarEventProjector(timeZone: calendar.timeZone)
        var groupedBySemester: [UUID: (semester: Semester, firstWeek: Int, lastWeek: Int, events: [CalendarEvent])] = [:]
        for event in events {
            guard let semester = semesters.first(where: { $0.id == event.semesterId })
                ?? semesters.first(where: { $0.isCurrent })
                ?? semesters.first else { continue }
            let rawFirstWeek = calculator.weekIndex(for: todayStr, semesterStartDate: semester.startDate) ?? 1
            let rawLastWeek = calculator.weekIndex(for: horizonStr, semesterStartDate: semester.startDate) ?? rawFirstWeek
            guard rawLastWeek >= 1 else { continue }
            let firstWeek = max(1, rawFirstWeek)
            let lastWeek = max(firstWeek, rawLastWeek)
            if var existing = groupedBySemester[semester.id] {
                existing.firstWeek = min(existing.firstWeek, firstWeek)
                existing.lastWeek = max(existing.lastWeek, lastWeek)
                existing.events.append(event)
                groupedBySemester[semester.id] = existing
            } else {
                groupedBySemester[semester.id] = (semester, firstWeek, lastWeek, [event])
            }
        }

        var results: [TimelineItem] = []
        for group in groupedBySemester.values {
            var seenByEvent: [UUID: Set<String>] = [:]
            for week in group.firstWeek...group.lastWeek {
                for item in projector.project(events: group.events, semester: group.semester, week: week, exceptions: exceptions) where item.status != .cancelled {
                    guard item.date >= todayStr && item.date <= horizonStr,
                          let eventId = item.calendarEventId,
                          seenByEvent[eventId, default: []].insert(item.date).inserted else { continue }
                    results.append(item)
                }
            }
        }
        return results
    }

    private static let formatterLock = NSLock()
    nonisolated(unsafe) private static var dateOnlyFormatters: [String: DateFormatter] = [:]
    nonisolated(unsafe) private static var dateTimeFormatters: [String: DateFormatter] = [:]

    private static func posixDateFormatter(calendar: Calendar) -> DateFormatter {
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

    private static func posixDateTimeFormatter(calendar: Calendar) -> DateFormatter {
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

    private static func normalizedClock(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 5 else { return nil }
        return String(trimmed.prefix(5))
    }
}
