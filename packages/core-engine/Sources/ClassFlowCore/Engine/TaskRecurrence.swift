import Foundation
import CryptoKit

/// Generate one successor on completion; stable IDs make completing/restoring/recompleting replay safe.
public enum TaskRecurrence {
    public static func next(after task: PomodoroTask, semester: Semester, timeZone: TimeZone = .current) -> PomodoroTask? {
        let normalizedFrequency = CalendarEventProjector.normalizedFrequency(task.frequency)
        let normalizedEndType = CalendarEventProjector.normalizedEndRepeatType(task.endRepeatType)
        guard normalizedFrequency != "none",
              normalizedEndType != "count" || (task.endRepeatCount ?? 0) > 1 else { return nil }
        let trimmedStart = task.startDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDue = task.dueDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        let anchor: String
        if let trimmedStart, !trimmedStart.isEmpty {
            anchor = trimmedStart
        } else if let trimmedDue, !trimmedDue.isEmpty {
            anchor = trimmedDue
        } else {
            anchor = FastISODate.formatDate(task.createdAt, timeZone: timeZone)
        }
        guard let originDay = FastISODate.parsePrefixDayNumber(anchor),
              let semesterStartDay = FastISODate.parseDayNumber(semester.startDate) else { return nil }
        let anchorDate = FastISODate.formatDayNumber(originDay)
        let horizonDay = originDay + 1827 // 5-year bound in integer days
        let firstMondayDay = semesterStartDay - (FastISODate.weekdayISO(dayNumber: semesterStartDay) - 1)

        let event = CalendarEvent(semesterId: semester.id, title: task.title, startTime: anchorDate + "T09:00:00", endTime: anchorDate + "T10:00:00",
            frequency: normalizedFrequency, customWeeks: task.customWeeks, customDaysOfWeek: task.customDaysOfWeek, startDate: anchorDate,
            endRepeatType: normalizedEndType == "count" ? "never" : normalizedEndType, endRepeatUntil: task.endRepeatUntil)

        guard let nextDay = CalendarEventProjector(timeZone: timeZone).occurrenceDayNumbers(
            event,
            firstMondayDay: firstMondayDay,
            throughDay: horizonDay,
            fromDay: originDay + 1,
            maxResults: 1
        ).first, nextDay > originDay else { return nil }

        let next = FastISODate.formatDayNumber(nextDay)
        let hash = SHA256.hash(data: Data((task.id.uuidString.lowercased() + ":" + next).utf8)).map { String(format: "%02x", $0) }.joined()
        let hex = String(hash.prefix(32))
        let uuidString = "\(hex.prefix(8))-\(hex.dropFirst(8).prefix(4))-\(hex.dropFirst(12).prefix(4))-\(hex.dropFirst(16).prefix(4))-\(hex.dropFirst(20))"
        guard let id = UUID(uuidString: uuidString) else { return nil }
        let shift = nextDay - originDay
        var due: String?
        if let old = trimmedDue, !old.isEmpty, let dueDay = FastISODate.parsePrefixDayNumber(old) {
            due = FastISODate.formatDayNumber(dueDay + shift) + String(old.dropFirst(10))
        }
        return PomodoroTask(id: id, semesterId: task.semesterId, title: task.title, courseId: task.courseId, courseName: task.courseName,
            estimatedPomodoros: task.estimatedPomodoros, targetMinutes: task.targetMinutes, priority: task.priority, notes: task.notes,
            startDate: next, dueDate: due, frequency: task.frequency, customDaysOfWeek: task.customDaysOfWeek, customWeeks: task.customWeeks,
            endRepeatType: task.endRepeatType, endRepeatUntil: task.endRepeatUntil,
            endRepeatCount: task.endRepeatCount.map { max(1, $0 - 1) })
    }
}
