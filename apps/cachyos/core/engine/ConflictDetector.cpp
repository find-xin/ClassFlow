#include "core/engine/ConflictDetector.h"

#include <algorithm>
#include <map>
#include <set>

namespace classflow {

std::vector<ConflictWarning> ConflictDetector::detectConflicts(const std::vector<TimelineItem>& items) const {
    std::vector<const TimelineItem*> activeItems;
    activeItems.reserve(items.size());
    for (const auto& item : items) {
        if (item.status != TimelineItem::OccurrenceStatus::Cancelled && item.isCurrentWeek) {
            activeItems.push_back(&item);
        }
    }
    if (activeItems.size() < 2) return {};

    std::map<std::string, std::vector<const TimelineItem*>> itemsByDate;
    for (const auto* item : activeItems) {
        itemsByDate[item->date].push_back(item);
    }

    std::vector<ConflictWarning> warnings;
    for (const auto& [date, dayItems] : itemsByDate) {
        if (dayItems.size() < 2) continue;
        for (size_t i = 0; i < dayItems.size(); ++i) {
            for (size_t j = i + 1; j < dayItems.size(); ++j) {
                const auto* a = dayItems[i];
                const auto* b = dayItems[j];
                int startOverlap = std::max(a->startSection, b->startSection);
                int endOverlap = std::min(a->endSection, b->endSection);
                if (startOverlap <= endOverlap) {
                    std::vector<int> secs;
                    for (int s = startOverlap; s <= endOverlap; ++s) {
                        secs.push_back(s);
                    }
                    ConflictWarning w;
                    w.itemAId = a->id;
                    w.itemBId = b->id;
                    w.itemATitle = a->title;
                    w.itemBTitle = b->title;
                    w.date = date;
                    w.overlappingSections = std::move(secs);
                    w.message = ConflictWarning::buildDefaultMessage(a->title, b->title, date, w.overlappingSections);
                    warnings.push_back(std::move(w));
                }
            }
        }
    }
    return warnings;
}

void ConflictDetector::annotateConflicts(std::vector<TimelineItem>& items) const {
    auto conflicts = detectConflicts(items);
    if (conflicts.empty()) return;

    std::map<std::string, std::set<std::string>> conflictMap;
    for (const auto& c : conflicts) {
        conflictMap[c.itemAId].insert(c.itemBId);
        conflictMap[c.itemBId].insert(c.itemAId);
    }

    for (auto& item : items) {
        auto it = conflictMap.find(item.id);
        if (it != conflictMap.end() && !it->second.empty()) {
            item.hasConflict = true;
            item.conflictingItemIds.assign(it->second.begin(), it->second.end());
        }
    }
}

} // namespace classflow
