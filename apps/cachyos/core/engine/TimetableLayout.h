#pragma once

#include "core/models/SectionTime.h"
#include "core/models/TimelineItem.h"
#include <vector>

namespace classflow {

struct CardLayoutInfo {
    std::string id;
    TimelineItem item;
    double topOffset = 0.0;
    double cardHeight = 0.0;
    double cardWidth = 0.0;
    double xOffset = 0.0;

    bool operator==(const CardLayoutInfo&) const = default;
};

class TimetableLayout {
public:
    static bool itemsOverlap(
        const TimelineItem& a,
        const TimelineItem& b,
        const std::vector<SectionTime>& sections = {});

    static double yOffsetForMinutes(
        int minutes,
        const std::vector<SectionTime>& sections,
        double periodHeight,
        double periodSpacing);

    /// Mirrors macOS TimetableGridView.expandedSections: injects an early
    /// section when an occurrence starts before the first base section, expands
    /// synthetic sections for out-of-range endSection values, and appends a late
    /// section when an occurrence ends after the base timetable.
    static std::vector<SectionTime> expandSections(
        const std::vector<SectionTime>& base,
        const std::vector<TimelineItem>& occurrences);

    static std::vector<CardLayoutInfo> computeDayLayout(
        const std::vector<TimelineItem>& items,
        const std::vector<SectionTime>& sections,
        double columnWidth,
        double periodHeight,
        double periodSpacing = 4.0,
        const std::string& selectedOccurrenceId = {});
};

} // namespace classflow
