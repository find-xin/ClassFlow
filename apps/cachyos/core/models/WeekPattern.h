#pragma once

#include "core/models/JsonHelpers.h"
#include "core/utils/Uuid.h"
#include <algorithm>
#include <nlohmann/json.hpp>
#include <optional>
#include <set>
#include <sstream>
#include <string>
#include <vector>

namespace classflow {

struct WeekPattern {
    enum class Type { All, Odd, Even, Custom };

    Type type = Type::All;
    int startWeek = 1;
    int endWeek = 30;
    std::optional<std::vector<int>> customWeeks;

    bool operator==(const WeekPattern&) const = default;

    static std::string typeToString(Type t) {
        switch (t) {
        case Type::All: return "all";
        case Type::Odd: return "odd";
        case Type::Even: return "even";
        case Type::Custom: return "custom";
        }
        return "all";
    }

    static Type typeFromString(std::string_view s) {
        auto lower = toLowerAscii(s);
        if (lower == "odd") return Type::Odd;
        if (lower == "even") return Type::Even;
        if (lower == "custom") return Type::Custom;
        return Type::All;
    }

    static WeekPattern all() { return {Type::All, 1, 30, std::nullopt}; }
    static WeekPattern odd() { return {Type::Odd, 1, 30, std::nullopt}; }
    static WeekPattern even() { return {Type::Even, 1, 30, std::nullopt}; }
    static WeekPattern range(int start, int end, Type t = Type::All) {
        int s = std::max(1, start);
        int e = std::max(s, end);
        return {t, s, e, std::nullopt};
    }
    static WeekPattern custom(std::vector<int> weeks) {
        std::set<int> uniqueWeeks;
        for (int week : weeks) {
            if (week >= 1) uniqueWeeks.insert(week);
        }
        std::vector<int> sorted(uniqueWeeks.begin(), uniqueWeeks.end());
        int s = sorted.empty() ? 1 : sorted.front();
        int e = sorted.empty() ? 30 : sorted.back();
        return {Type::Custom, std::max(1, s), std::max(std::max(1, s), e), std::move(sorted)};
    }

    /// Expands this pattern into an explicit set of active 1-indexed week numbers.
    std::set<int> expandedWeeks(int maxHorizon = 60) const {
        std::set<int> out;
        if (maxHorizon < 1) return out;
        if (type == Type::Custom && customWeeks.has_value()) {
            for (int week : *customWeeks) {
                if (week >= 1 && week <= maxHorizon) out.insert(week);
            }
            return out;
        }
        const int upper = std::min(endWeek, maxHorizon);
        if (startWeek > upper) return out;
        for (int week = std::max(1, startWeek); week <= upper; ++week) {
            switch (type) {
            case Type::All:
            case Type::Custom: out.insert(week); break;
            case Type::Odd: if (week % 2 == 1) out.insert(week); break;
            case Type::Even: if (week % 2 == 0) out.insert(week); break;
            }
        }
        return out;
    }

    /// Returns the most compact canonical representation for explicit teaching weeks.
    static WeekPattern canonicalized(const std::set<int>& weeks) {
        std::vector<int> sorted;
        for (int week : weeks) {
            if (week >= 1) sorted.push_back(week);
        }
        if (sorted.empty()) return custom({});
        const int first = sorted.front();
        const int last = sorted.back();
        if (sorted.size() >= 2) {
            const int count = static_cast<int>(sorted.size());
            if (last - first == count - 1) {
                return {Type::All, first, last, std::nullopt};
            }
            bool allOdd = true;
            bool allEven = true;
            for (int week : sorted) {
                if (week % 2 == 0) allOdd = false;
                else allEven = false;
            }
            if (allOdd && last - first == (count - 1) * 2) {
                return {Type::Odd, first, last, std::nullopt};
            }
            if (allEven && last - first == (count - 1) * 2) {
                return {Type::Even, first, last, std::nullopt};
            }
        }
        return custom(sorted);
    }

    bool isActive(int weekNumber, int totalWeeks = 30) const {
        if (type == Type::Custom && customWeeks.has_value()) {
            return weekNumber <= totalWeeks &&
                   std::find(customWeeks->begin(), customWeeks->end(), weekNumber) != customWeeks->end();
        }
        if (weekNumber < startWeek || weekNumber > std::min(endWeek, totalWeeks)) {
            return false;
        }
        switch (type) {
        case Type::All: return true;
        case Type::Odd: return weekNumber % 2 == 1;
        case Type::Even: return weekNumber % 2 == 0;
        case Type::Custom: return true;
        }
        return false;
    }

    std::string summary() const {
        switch (type) {
        case Type::All:
            return std::to_string(startWeek) + "-" + std::to_string(endWeek) + "周";
        case Type::Odd:
            return std::to_string(startWeek) + "-" + std::to_string(endWeek) + "周 (单周)";
        case Type::Even:
            return std::to_string(startWeek) + "-" + std::to_string(endWeek) + "周 (双周)";
        case Type::Custom:
            if (customWeeks.has_value() && !customWeeks->empty()) {
                std::set<int> uniq(customWeeks->begin(), customWeeks->end());
                std::vector<int> sorted(uniq.begin(), uniq.end());
                std::vector<std::string> ranges;
                int start = sorted[0];
                int prev = sorted[0];
                for (size_t i = 1; i < sorted.size(); ++i) {
                    int curr = sorted[i];
                    if (curr == prev + 1) {
                        prev = curr;
                    } else {
                        ranges.push_back(start == prev ? std::to_string(start) + "周"
                                                       : std::to_string(start) + "-" + std::to_string(prev) + "周");
                        start = curr;
                        prev = curr;
                    }
                }
                ranges.push_back(start == prev ? std::to_string(start) + "周"
                                               : std::to_string(start) + "-" + std::to_string(prev) + "周");
                std::ostringstream oss;
                for (size_t i = 0; i < ranges.size(); ++i) {
                    if (i > 0) oss << ", ";
                    oss << ranges[i];
                }
                return oss.str();
            }
            return std::to_string(startWeek) + "-" + std::to_string(endWeek) + "周";
        }
        return "";
    }
};

inline void to_json(nlohmann::json& j, const WeekPattern& w) {
    j = nlohmann::json{
        {"type", WeekPattern::typeToString(w.type)},
        {"startWeek", w.startWeek},
        {"endWeek", w.endWeek},
    };
    json_util::putOpt(j, "customWeeks", w.customWeeks);
}

inline void from_json(const nlohmann::json& j, WeekPattern& w) {
    if (j.is_string()) {
        w.type = WeekPattern::typeFromString(j.get<std::string>());
        w.startWeek = 1;
        w.endWeek = 30;
        w.customWeeks = std::nullopt;
        return;
    }
    if (!j.is_object()) {
        w = WeekPattern::all();
        return;
    }
    w.type = WeekPattern::typeFromString(json_util::getString(j, "type", "all"));
    w.startWeek = std::max(1, json_util::getInt(j, "startWeek", 1));
    w.endWeek = std::max(w.startWeek, json_util::getInt(j, "endWeek", 30));
    w.customWeeks = json_util::optIntVec(j, "customWeeks");
    if (w.customWeeks.has_value()) {
        std::set<int> uniqueWeeks;
        for (int week : *w.customWeeks) {
            if (week >= 1) uniqueWeeks.insert(week);
        }
        w.customWeeks = std::vector<int>(uniqueWeeks.begin(), uniqueWeeks.end());
    }
}

} // namespace classflow
