#pragma once

#include "core/engine/TimelineItemOverlap.h"
#include "core/models/SectionTime.h"
#include "core/models/TimelineItem.h"

#include <vector>

namespace classflow {

/// Reminder-side mirror of the timetable precedence rule: a current-week
/// course hides a timed calendar event occupying the same slot. All-day
/// events are preserved because they use the separate all-day row.
struct CourseEventConflictResolver {
    static bool isSuppressed(
        const TimelineItem& event,
        const std::vector<TimelineItem>& courseOccurrences,
        const std::vector<SectionTime>& sections = {}) {
        if (event.sourceType != TimelineItem::SourceType::CalendarEvent || event.isAllDay) {
            return false;
        }
        for (const auto& course : courseOccurrences) {
            if (course.sourceType != TimelineItem::SourceType::Course ||
                !course.isCurrentWeek ||
                course.status == TimelineItem::OccurrenceStatus::Cancelled) {
                continue;
            }
            if (course.date != event.date) continue;
            if (TimelineItemOverlap::itemsOverlap(event, course, sections)) return true;
        }
        return false;
    }

    static std::vector<TimelineItem> suppressingEventOccurrences(
        const std::vector<TimelineItem>& events,
        const std::vector<TimelineItem>& courseOccurrences,
        const std::vector<SectionTime>& sections = {}) {
        std::vector<TimelineItem> filtered;
        filtered.reserve(events.size());
        for (const auto& event : events) {
            if (!isSuppressed(event, courseOccurrences, sections)) filtered.push_back(event);
        }
        return filtered;
    }
};

} // namespace classflow
