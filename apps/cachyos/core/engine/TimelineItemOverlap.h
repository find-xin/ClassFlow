#pragma once

#include "core/models/SectionTime.h"
#include "core/models/TimelineItem.h"

#include <algorithm>
#include <cstdlib>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace classflow {

/// Shared "course suppresses overlapping calendar event" overlap rule.
/// Mirrors the macOS `TimelineItemOverlap` utility so the canvas, widgets and
/// notification planner cannot drift apart.
namespace TimelineItemOverlap {

inline std::optional<int> parseClockMinutes(const std::string& value) {
    if (value.size() < 5) return std::nullopt;
    const int hour = std::atoi(value.substr(0, 2).c_str());
    const int minute = std::atoi(value.substr(3, 2).c_str());
    if (hour < 0 || hour > 24 || minute < 0 || minute > 59) return std::nullopt;
    return hour * 60 + minute;
}

inline std::optional<std::pair<int, int>> minutesRange(
    const TimelineItem& item,
    const std::vector<SectionTime>& sections) {
    if (item.startTime.has_value() && item.endTime.has_value()) {
        const auto start = parseClockMinutes(*item.startTime);
        const auto end = parseClockMinutes(*item.endTime);
        if (start.has_value() && end.has_value() && *end > *start) {
            return std::make_pair(*start, *end);
        }
    }

    const SectionTime* first = nullptr;
    const SectionTime* last = nullptr;
    const int low = std::min(item.startSection, item.endSection);
    const int high = std::max(item.startSection, item.endSection);
    for (const auto& section : sections) {
        if (section.section < low || section.section > high) continue;
        if (!first || section.section < first->section) first = &section;
        if (!last || section.section > last->section) last = &section;
    }
    if (first && last) {
        const auto start = parseClockMinutes(first->startTime);
        const auto end = parseClockMinutes(last->endTime);
        if (start.has_value() && end.has_value() && *end > *start) {
            return std::make_pair(*start, *end);
        }
    }

    if (item.startTime.has_value()) {
        const auto start = parseClockMinutes(*item.startTime);
        if (start.has_value()) return std::make_pair(*start, *start + 45);
    }
    return std::nullopt;
}

inline bool itemsOverlap(
    const TimelineItem& lhs,
    const TimelineItem& rhs,
    const std::vector<SectionTime>& sections = {}) {
    const auto lhsRange = minutesRange(lhs, sections);
    const auto rhsRange = minutesRange(rhs, sections);
    if (lhsRange.has_value() && rhsRange.has_value()) {
        return lhsRange->first < rhsRange->second && rhsRange->first < lhsRange->second;
    }

    const int lhsLow = std::min(lhs.startSection, lhs.endSection);
    const int lhsHigh = std::max(lhs.startSection, lhs.endSection);
    const int rhsLow = std::min(rhs.startSection, rhs.endSection);
    const int rhsHigh = std::max(rhs.startSection, rhs.endSection);
    return lhsLow <= rhsHigh && rhsLow <= lhsHigh;
}

} // namespace TimelineItemOverlap

} // namespace classflow
