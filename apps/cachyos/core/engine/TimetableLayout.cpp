#include "core/engine/TimetableLayout.h"
#include "core/engine/MenuBarTimelinePolicy.h"
#include "core/utils/DateUtils.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <limits>
#include <map>

namespace classflow {

bool TimetableLayout::itemsOverlap(
    const TimelineItem& a,
    const TimelineItem& b,
    const std::vector<SectionTime>& sections) {
    return MenuBarTimelinePolicy::intervalsOverlap(a, b, sections);
}

static double yOffsetFromRanges(
    int minutes,
    const std::vector<std::pair<int, int>>& secTimes,
    double periodHeight,
    double periodSpacing) {
    if (secTimes.empty()) return 0.0;
    int firstStart = secTimes.front().first;
    int lastEnd = secTimes.back().second;
    int totalSections = static_cast<int>(secTimes.size());

    if (minutes <= firstStart) return 0.0;
    if (minutes >= lastEnd) {
        return static_cast<double>(totalSections - 1) * (periodHeight + periodSpacing) + periodHeight;
    }

    for (int idx = 0; idx < totalSections; ++idx) {
        double yTop = static_cast<double>(idx) * (periodHeight + periodSpacing);
        double yBottom = yTop + periodHeight;
        const auto& st = secTimes[static_cast<size_t>(idx)];
        if (minutes >= st.first && minutes <= st.second) {
            double span = static_cast<double>(std::max(1, st.second - st.first));
            double frac = static_cast<double>(minutes - st.first) / span;
            return yTop + frac * periodHeight;
        }
        if (idx + 1 < totalSections) {
            const auto& nextSt = secTimes[static_cast<size_t>(idx + 1)];
            if (minutes > st.second && minutes < nextSt.first) {
                double breakSpan = static_cast<double>(std::max(1, nextSt.first - st.second));
                double frac = static_cast<double>(minutes - st.second) / breakSpan;
                return yBottom + frac * periodSpacing;
            }
        }
    }
    return 0.0;
}

double TimetableLayout::yOffsetForMinutes(
    int minutes,
    const std::vector<SectionTime>& sections,
    double periodHeight,
    double periodSpacing) {
    std::vector<std::pair<int, int>> secTimes;
    secTimes.reserve(sections.size());
    for (const auto& s : sections) {
        auto sm = parseClockMinutes(s.startTime);
        auto em = parseClockMinutes(s.endTime);
        if (sm && em) secTimes.emplace_back(*sm, *em);
    }
    return yOffsetFromRanges(minutes, secTimes, periodHeight, periodSpacing);
}

std::vector<SectionTime> TimetableLayout::expandSections(
    const std::vector<SectionTime>& base,
    const std::vector<TimelineItem>& occurrences) {
    std::vector<SectionTime> result = base;
    int baseFirstStart = base.empty() ? 8 * 60 : (parseClockMinutes(base.front().startTime).value_or(8 * 60));
    int baseLastEnd = base.empty() ? 21 * 60 + 30 : (parseClockMinutes(base.back().endTime).value_or(21 * 60 + 30));

    int earliestStart = baseFirstStart;
    int latestEnd = baseLastEnd;
    int maxOccurrenceSection = 0;

    for (const auto& item : occurrences) {
        if (item.isAllDay) continue;
        maxOccurrenceSection = std::max(maxOccurrenceSection, item.endSection);
        if (item.startTime && !item.startTime->empty()) {
            if (auto sm = parseClockMinutes(*item.startTime); sm && *sm < earliestStart) {
                earliestStart = *sm;
            }
        }
        if (item.endTime && !item.endTime->empty()) {
            if (auto em = parseClockMinutes(*item.endTime); em && *em > latestEnd) {
                latestEnd = *em;
            }
        }
    }

    auto clockString = [](int minutes) {
        minutes = ((minutes % (24 * 60)) + 24 * 60) % (24 * 60);
        char buffer[8];
        std::snprintf(buffer, sizeof(buffer), "%02d:%02d", minutes / 60, minutes % 60);
        return std::string(buffer);
    };

    if (!base.empty() && earliestStart < baseFirstStart) {
        result.insert(result.begin(), SectionTime{0, clockString(earliestStart), base.front().startTime});
    }

    const SectionTime* lastReal = nullptr;
    for (const auto& s : result) {
        if (s.section < 90) lastReal = &s;
    }
    if (lastReal && maxOccurrenceSection > lastReal->section) {
        int currentSec = lastReal->section;
        int currentEnd = parseClockMinutes(lastReal->endTime).value_or(baseLastEnd);
        while (currentSec < maxOccurrenceSection) {
            ++currentSec;
            int nextStart = currentEnd + 10;
            int nextEnd = nextStart + 45;
            result.push_back(SectionTime{currentSec, clockString(nextStart), clockString(nextEnd)});
            currentEnd = nextEnd;
        }
    }

    int updatedLastEnd = result.empty() ? baseLastEnd
                                        : parseClockMinutes(result.back().endTime).value_or(baseLastEnd);
    if (latestEnd > updatedLastEnd && !result.empty()) {
        result.push_back(SectionTime{99, result.back().endTime, clockString(latestEnd)});
    }

    return result;
}

std::vector<CardLayoutInfo> TimetableLayout::computeDayLayout(
    const std::vector<TimelineItem>& items,
    const std::vector<SectionTime>& sections,
    double columnWidth,
    double periodHeight,
    double periodSpacing,
    const std::string& selectedOccurrenceId) {
    if (items.empty()) return {};

    // Precompute section time ranges and index map once for both overlap checks and layout geometry.
    struct SectionMetric {
        int section;
        int startMin;
        int endMin;
    };
    std::vector<SectionMetric> sectionMetrics;
    sectionMetrics.reserve(sections.size());
    std::vector<std::pair<int, int>> sectionRanges;
    sectionRanges.reserve(sections.size());
    std::map<int, int> sectionIndexByNumber;
    for (int idx = 0; idx < static_cast<int>(sections.size()); ++idx) {
        const auto& s = sections[static_cast<size_t>(idx)];
        sectionIndexByNumber[s.section] = idx;
        auto sm = parseClockMinutes(s.startTime);
        auto em = parseClockMinutes(s.endTime);
        if (sm && em) {
            sectionRanges.emplace_back(*sm, *em);
            sectionMetrics.push_back({s.section, *sm, *em});
        }
    }

    struct ResolvedItem {
        const TimelineItem* item = nullptr;
        int startMin = 0;
        int endMin = 0;
        bool hasMinutes = false;
        int lowSection = 0;
        int highSection = 0;
        bool hasCustomTimes = false;
    };

    auto resolveItem = [&](const TimelineItem& item) -> ResolvedItem {
        ResolvedItem r;
        r.item = &item;
        r.lowSection = std::min(item.startSection, item.endSection);
        r.highSection = std::max(item.startSection, item.endSection);
        std::optional<int> sm = item.startTime ? parseClockMinutes(*item.startTime) : std::nullopt;
        std::optional<int> em = item.endTime ? parseClockMinutes(*item.endTime) : std::nullopt;
        if (sm && em && *em > *sm) {
            r.hasMinutes = true;
            r.startMin = *sm;
            r.endMin = *em;
            r.hasCustomTimes = true;
            return r;
        }
        int minSec = std::numeric_limits<int>::max();
        int maxSec = std::numeric_limits<int>::min();
        int secStart = 0;
        int secEnd = 0;
        for (const auto& m : sectionMetrics) {
            if (m.section >= r.lowSection && m.section <= r.highSection) {
                if (m.section < minSec) {
                    minSec = m.section;
                    secStart = m.startMin;
                }
                if (m.section > maxSec) {
                    maxSec = m.section;
                    secEnd = m.endMin;
                }
            }
        }
        if (minSec <= maxSec && secEnd > secStart) {
            r.hasMinutes = true;
            r.startMin = secStart;
            r.endMin = secEnd;
            return r;
        }
        if (sm) {
            r.hasMinutes = true;
            r.startMin = *sm;
            r.endMin = *sm + 45;
        }
        return r;
    };

    auto resolvedOverlap = [](const ResolvedItem& a, const ResolvedItem& b) -> bool {
        if (a.hasMinutes && b.hasMinutes) {
            return a.startMin < b.endMin && b.startMin < a.endMin;
        }
        return a.lowSection <= b.highSection && b.lowSection <= a.highSection;
    };

    std::vector<ResolvedItem> resolved;
    resolved.reserve(items.size());
    for (const auto& item : items) {
        resolved.push_back(resolveItem(item));
    }

    // 1. Active courses (current-week, non-cancelled) suppress overlapping calendar events.
    std::vector<ResolvedItem> activeCourses;
    for (const auto& r : resolved) {
        if (r.item->sourceType == TimelineItem::SourceType::Course &&
            r.item->isCurrentWeek &&
            r.item->status != TimelineItem::OccurrenceStatus::Cancelled) {
            activeCourses.push_back(r);
        }
    }

    std::vector<ResolvedItem> displayItems;
    displayItems.reserve(resolved.size());
    std::vector<ResolvedItem> nonCurrentItems;
    for (const auto& r : resolved) {
        if (!r.item->isCurrentWeek) {
            nonCurrentItems.push_back(r);
            continue;
        }
        if (r.item->sourceType == TimelineItem::SourceType::CalendarEvent) {
            bool overlapsActiveCourse = false;
            for (const auto& course : activeCourses) {
                if (resolvedOverlap(r, course)) {
                    overlapsActiveCourse = true;
                    break;
                }
            }
            if (overlapsActiveCourse && r.item->id != selectedOccurrenceId) continue;
        }
        displayItems.push_back(r);
    }

    // 2. Active items take absolute precedence over non-current week courses
    for (const auto& nonCurr : nonCurrentItems) {
        bool overlapsActive = false;
        for (const auto& act : displayItems) {
            if (act.item->isCurrentWeek && resolvedOverlap(nonCurr, act)) {
                overlapsActive = true;
                break;
            }
        }
        if (!overlapsActive) {
            bool overlapsExistingNonCurr = false;
            for (const auto& disp : displayItems) {
                if (!disp.item->isCurrentWeek && resolvedOverlap(disp, nonCurr)) {
                    overlapsExistingNonCurr = true;
                    break;
                }
            }
            if (!overlapsExistingNonCurr) {
                displayItems.push_back(nonCurr);
            }
        }
    }

    struct ItemMetric {
        TimelineItem item;
        double yTop;
        double yBottom;
        double actualBottom;
        double height;
    };

    std::vector<ItemMetric> metrics;
    metrics.reserve(displayItems.size());
    int secCount = static_cast<int>(sections.size());
    for (const auto& r : displayItems) {
        const auto& item = *r.item;
        double yTop = 0.0;
        double yBottom = 0.0;
        if (r.hasCustomTimes) {
            yTop = yOffsetFromRanges(r.startMin, sectionRanges, periodHeight, periodSpacing);
            yBottom = yOffsetFromRanges(r.endMin, sectionRanges, periodHeight, periodSpacing);
        } else {
            int sIdx = 0;
            if (auto it = sectionIndexByNumber.find(item.startSection); it != sectionIndexByNumber.end()) {
                sIdx = it->second;
            } else if (secCount > 0) {
                sIdx = std::max(0, std::min(secCount - 1, item.startSection - 1));
            }
            int eIdx = sIdx;
            if (auto it = sectionIndexByNumber.find(item.endSection); it != sectionIndexByNumber.end()) {
                eIdx = it->second;
            } else if (secCount > 0) {
                eIdx = std::max(sIdx, std::min(secCount - 1, item.endSection - 1));
            }
            yTop = static_cast<double>(sIdx) * (periodHeight + periodSpacing);
            double span = static_cast<double>(std::max(1, eIdx - sIdx + 1));
            yBottom = yTop + span * periodHeight + (span - 1.0) * periodSpacing;
        }
        // Keep the true time bottom for overlap/lane decisions; the visual
        // bottom may be expanded to a minimum height for compact cards.
        const double actualBottom = yBottom;
        if (yBottom - yTop < 28.0) {
            yBottom = yTop + 28.0;
        }
        metrics.push_back({item, yTop, yBottom, actualBottom, std::max(24.0, yBottom - yTop)});
    }

    std::stable_sort(metrics.begin(), metrics.end(), [](const ItemMetric& a, const ItemMetric& b) {
        if (std::abs(a.yTop - b.yTop) > 1.0) return a.yTop < b.yTop;
        return a.height > b.height;
    });

    // 4. Connected overlapping clusters
    std::vector<std::vector<ItemMetric>> clusters;
    std::vector<ItemMetric> currentCluster;
    double currentClusterBottom = -1.0;

    for (auto& m : metrics) {
        if (currentCluster.empty()) {
            currentClusterBottom = m.actualBottom;
            currentCluster.push_back(std::move(m));
        } else if (m.yTop < currentClusterBottom - 1.0) {
            currentClusterBottom = std::max(currentClusterBottom, m.actualBottom);
            currentCluster.push_back(std::move(m));
        } else {
            clusters.push_back(std::move(currentCluster));
            currentCluster.clear();
            currentClusterBottom = m.actualBottom;
            currentCluster.push_back(std::move(m));
        }
    }
    if (!currentCluster.empty()) {
        clusters.push_back(std::move(currentCluster));
    }

    // 5. Greedy column lane assignment
    std::vector<CardLayoutInfo> result;
    for (const auto& cluster : clusters) {
        std::vector<double> colEnds;
        std::map<std::string, int> assignedCols;
        for (const auto& m : cluster) {
            int placedCol = -1;
            for (int c = 0; c < static_cast<int>(colEnds.size()); ++c) {
                if (m.yTop >= colEnds[static_cast<size_t>(c)] - 1.0) {
                    placedCol = c;
                    colEnds[static_cast<size_t>(c)] = m.actualBottom;
                    break;
                }
            }
            if (placedCol >= 0) {
                assignedCols[m.item.id] = placedCol;
            } else {
                int newCol = static_cast<int>(colEnds.size());
                colEnds.push_back(m.actualBottom);
                assignedCols[m.item.id] = newCol;
            }
        }

        int clusterColCount = std::max(1, static_cast<int>(colEnds.size()));
        double spacing = 2.0;
        double totalSpacing = static_cast<double>(clusterColCount - 1) * spacing;
        double cardWidth = std::max(20.0, (columnWidth - totalSpacing) / static_cast<double>(clusterColCount));

        for (const auto& m : cluster) {
            int col = assignedCols[m.item.id];
            double xOffset = static_cast<double>(col) * (cardWidth + spacing);
            result.push_back(CardLayoutInfo{
                m.item.id,
                m.item,
                m.yTop,
                m.height,
                cardWidth,
                xOffset,
            });
        }
    }
    return result;
}

} // namespace classflow
