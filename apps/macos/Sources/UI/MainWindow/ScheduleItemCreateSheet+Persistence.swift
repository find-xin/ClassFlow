import SwiftUI
import ClassFlowCore

extension ScheduleItemCreateSheet {
    // MARK: - Save Handling

    func handleSave() {
        if mode == .event {
            saveCalendarEvent()
        } else {
            saveTask()
        }
        onDismiss()
    }

    func saveCalendarEvent() {
        let datePart = SharedFormatters.formatYYYYMMDD(eventDate)

        let resolvedStart: String
        let resolvedEnd: String
        var resolvedStartSec = startSection
        var resolvedEndSec = max(startSection, endSection)

        if isAllDay {
            resolvedStart = "\(datePart) 00:00"
            resolvedEnd = "\(datePart) 23:59"
            resolvedStartSec = 1
            resolvedEndSec = max(1, availableSections.count)
        } else if timeMode == .bySection {
            let sTime = availableSections.first(where: { $0.section == resolvedStartSec })?.startTime ?? "08:00"
            let eTime = availableSections.first(where: { $0.section == resolvedEndSec })?.endTime ?? "09:35"
            resolvedStart = "\(datePart) \(sTime)"
            resolvedEnd = "\(datePart) \(eTime)"
        } else {
            let normStart = SharedFormatters.parseClockMinutes(startTimeStr.trimmingCharacters(in: .whitespacesAndNewlines)).map(SharedFormatters.formatClock) ?? "09:00"
            let normEnd = SharedFormatters.parseClockMinutes(endTimeStr.trimmingCharacters(in: .whitespacesAndNewlines)).map(SharedFormatters.formatClock) ?? "10:30"
            resolvedStart = "\(datePart) \(normStart)"
            resolvedEnd = "\(datePart) \(normEnd)"
            let startMatch = availableSections.first(where: { $0.endTime >= normStart })?.section ?? 1
            let endMatch = availableSections.last(where: { $0.startTime <= normEnd })?.section ?? startMatch
            resolvedStartSec = min(startMatch, endMatch)
            resolvedEndSec = max(startMatch, endMatch)
        }

        let safeEndDate = max(eventDate, eventEndDate)
        let startDateOnly = Calendar.current.startOfDay(for: eventDate)
        let endDateOnly = Calendar.current.startOfDay(for: safeEndDate)
        let resolvedEndDate = (frequency == .none && (isAllDay || endDateOnly > startDateOnly))
            ? SharedFormatters.formatYYYYMMDD(safeEndDate)
            : nil
        let trimmedLoc = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = eventNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedEndRepeatType = (frequency != .none) ? endRepeatType : "never"
        let resolvedEndRepeatUntil = (frequency != .none && endRepeatType == "untilDate") ? SharedFormatters.formatYYYYMMDD(max(eventDate, endRepeatUntil)) : nil
        let resolvedEndRepeatCount = (frequency != .none && endRepeatType == "count") ? max(1, endRepeatCount) : nil

        if let existing = editingEvent {
            var updated = existing
            updated.title = eventTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.startTime = resolvedStart
            updated.endTime = resolvedEnd
            updated.isAllDay = isAllDay
            updated.timeMode = timeMode == .bySection ? "sections" : "time"
            updated.location = trimmedLoc.isEmpty ? nil : trimmedLoc
            updated.description = trimmedNotes.isEmpty ? nil : trimmedNotes
            updated.color = eventColor
            updated.startSection = resolvedStartSec
            updated.endSection = resolvedEndSec
            updated.alertMinutesBefore = alertOption.resolvedMinutes(preserving: editingEvent?.alertMinutesBefore)
            updated.frequency = frequency.internalCode
            updated.customWeeks = (frequency == .customWeeks) ? customWeeks : nil
            updated.customDaysOfWeek = (frequency == .customDays) ? customDaysOfWeek : nil
            updated.startDate = datePart
            updated.endDate = resolvedEndDate
            updated.endRepeatType = resolvedEndRepeatType
            updated.endRepeatUntil = resolvedEndRepeatUntil
            updated.endRepeatCount = resolvedEndRepeatCount
            updated.excludedDates = excludedDates
            appState.updateCalendarEvent(
                CalendarEditorPreservation.apply(original: existing, draft: updated, preserveExclusions: false),
                preserveExclusions: false
            )
        } else {
            let newEvent = CalendarEvent(
                id: UUID(),
                calendarId: UUID(),
                semesterId: appState.currentSemester?.id,
                title: eventTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                startTime: resolvedStart,
                endTime: resolvedEnd,
                isAllDay: isAllDay,
                timeMode: timeMode == .bySection ? "sections" : "time",
                location: trimmedLoc.isEmpty ? nil : trimmedLoc,
                description: trimmedNotes.isEmpty ? nil : trimmedNotes,
                recurrenceRule: nil,
                color: eventColor,
                startSection: resolvedStartSec,
                endSection: resolvedEndSec,
                alertMinutesBefore: alertOption.resolvedMinutes(preserving: editingEvent?.alertMinutesBefore),
                frequency: frequency.internalCode,
                customWeeks: (frequency == .customWeeks) ? customWeeks : nil,
                customDaysOfWeek: (frequency == .customDays) ? customDaysOfWeek : nil,
                startDate: datePart,
                endDate: resolvedEndDate,
                intervalWeeks: nil,
                endRepeatType: resolvedEndRepeatType,
                endRepeatUntil: resolvedEndRepeatUntil,
                endRepeatCount: resolvedEndRepeatCount
            )
            appState.addCalendarEvent(newEvent)
        }
    }

    func saveTask() {
        let clampedMinutes = max(5, min(480, targetMinutes))
        let startStr = hasStartDate ? SharedFormatters.formatYYYYMMDD(taskStartDate) : nil
        let effectiveDueDate = hasStartDate ? max(taskStartDate, taskDueDate) : taskDueDate
        let dueStr = hasDueDate ? SharedFormatters.formatDateTime(effectiveDueDate) : nil

        let matchedCourse = appState.courses.first(where: { $0.id == selectedCourseId })
        let trimmedNotes = taskNotes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let existing = editingTask {
            var updated = existing
            updated.title = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.courseId = selectedCourseId
            updated.courseName = matchedCourse?.name
            updated.estimatedPomodoros = max(1, (clampedMinutes + 24) / 25)
            updated.targetMinutes = clampedMinutes
            updated.priority = taskPriority
            updated.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
            updated.startDate = startStr
            updated.dueDate = dueStr
            updated.frequency = taskFrequency.internalCode
            updated.customDaysOfWeek = (taskFrequency == .customDays) ? customDaysOfWeek : nil
            updated.customWeeks = (taskFrequency == .customWeeks) ? customWeeks : nil
            updated.endRepeatType = (taskFrequency != .none) ? endRepeatType : "never"
            updated.endRepeatUntil = (taskFrequency != .none && endRepeatType == "untilDate") ? SharedFormatters.formatYYYYMMDD(endRepeatUntil) : nil
            updated.endRepeatCount = (taskFrequency != .none && endRepeatType == "count") ? max(1, endRepeatCount) : nil
            appState.updatePomodoroTask(updated)
        } else {
            let newTask = PomodoroTask(
                id: UUID(),
                semesterId: appState.currentSemester?.id,
                title: taskTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                courseId: selectedCourseId,
                courseName: matchedCourse?.name,
                estimatedPomodoros: max(1, (clampedMinutes + 24) / 25),
                targetMinutes: clampedMinutes,
                completedPomodoros: 0,
                totalFocusMinutes: 0,
                isCompleted: false,
                priority: taskPriority,
                notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                startDate: startStr,
                dueDate: dueStr,
                frequency: taskFrequency.internalCode,
                customDaysOfWeek: (taskFrequency == .customDays) ? customDaysOfWeek : nil,
                customWeeks: (taskFrequency == .customWeeks) ? customWeeks : nil,
                endRepeatType: (taskFrequency != .none) ? endRepeatType : "never",
                endRepeatUntil: (taskFrequency != .none && endRepeatType == "untilDate") ? SharedFormatters.formatYYYYMMDD(endRepeatUntil) : nil,
                endRepeatCount: (taskFrequency != .none && endRepeatType == "count") ? endRepeatCount : nil
            )
            appState.addPomodoroTask(newTask)
        }
    }
}
