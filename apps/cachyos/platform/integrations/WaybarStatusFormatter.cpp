#include "platform/integrations/WaybarStatusFormatter.h"
#include "core/engine/MenuBarTimelinePolicy.h"

#include <algorithm>
#include <cmath>
#include <sstream>

namespace classflow {

namespace {

std::string formatEntryDetail(const MenuBarScheduleSnapshot::Entry& entry) {
    std::string out = entry.item.title + " (" + entry.timeRangeText;
    if (entry.item.location && !entry.item.location->empty()) {
        out += " · " + *entry.item.location;
    }
    out += ")";
    return out;
}

} // namespace

nlohmann::json WaybarStatusFormatter::formatStatus(
    const DatabasePayload& payload,
    std::chrono::system_clock::time_point now) {
    std::optional<Semester> currentSem;
    for (const auto& s : payload.semesters) {
        if (s.isCurrent) { currentSem = s; break; }
    }
    if (!currentSem && !payload.semesters.empty()) currentSem = payload.semesters.front();

    auto snap = MenuBarTimelinePolicy::build(
        currentSem, payload.courses, payload.calendarEvents,
        payload.exceptions, payload.semesters, now);

    if (snap.ongoing) {
        int rem = snap.ongoing->remainingMinutes(snap.nowMinutes);
        int pct = static_cast<int>(std::round(snap.ongoing->progress(snap.nowMinutes) * 100.0));
        pct = std::max(0, std::min(100, pct));

        std::string text = snap.ongoing->item.title + " · 剩" + std::to_string(rem) + "分";
        std::string tooltip = "进行中：" + formatEntryDetail(*snap.ongoing);
        if (snap.next) {
            tooltip += "\n下一项：" + formatEntryDetail(*snap.next);
        }
        return {
            {"text", text},
            {"alt", "ongoing"},
            {"tooltip", tooltip},
            {"class", "ongoing"},
            {"percentage", pct},
        };
    }

    if (snap.next) {
        int startsIn = snap.next->startsInMinutes(snap.nowMinutes);
        std::string dur = MenuBarTimelinePolicy::formatDuration(startsIn);
        std::string text = snap.next->item.title + " · " + dur + "后";
        std::string tooltip = "下一项：" + formatEntryDetail(*snap.next);
        if (!snap.later.empty()) {
            tooltip += "\n稍后还有 " + std::to_string(snap.later.size()) + " 项";
        }
        return {
            {"text", text},
            {"alt", "next"},
            {"tooltip", tooltip},
            {"class", "next"},
            {"percentage", 0},
        };
    }

    bool hadItems = !snap.completed.empty() || !snap.allDayItems.empty();
    return {
        {"text", hadItems ? "今日日程已结束" : "今日无安排"},
        {"alt", "idle"},
        {"tooltip", hadItems ? ("今日已完成 " + std::to_string(snap.completed.size()) + " 项安排")
                             : "今日暂无课程或日程安排"},
        {"class", "idle"},
        {"percentage", hadItems ? 100 : 0},
    };
}

std::string WaybarStatusFormatter::formatJsonLine(
    const DatabasePayload& payload,
    std::chrono::system_clock::time_point now) {
    return formatStatus(payload, now).dump();
}

} // namespace classflow
