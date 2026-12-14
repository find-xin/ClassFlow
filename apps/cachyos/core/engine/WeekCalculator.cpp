#include "core/engine/WeekCalculator.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include <stdexcept>

namespace classflow {

WeekCalculator::WeekCalculator(std::string timeZoneId)
    : timeZoneId_(std::move(timeZoneId)) {}

std::optional<std::chrono::sys_days> WeekCalculator::parseDate(const std::string& dateString) const {
    std::string normalized = trimAscii(dateString);
    std::replace(normalized.begin(), normalized.end(), '/', '-');
    return parseIsoDate(normalized);
}

std::string WeekCalculator::formatDate(std::chrono::sys_days day) const {
    return formatIsoDate(day);
}

std::chrono::sys_days WeekCalculator::mondayOfFirstWeek(const std::string& semesterStartDate) const {
    auto startOpt = parseDate(semesterStartDate);
    if (!startOpt) {
        // macOS semantics: malformed persisted dates must never crash; fall
        // back to today so the rest of the timetable remains usable.
        auto [today, _] = localDateAndMinutes(std::chrono::system_clock::now(),
                                              timeZoneId_.empty() ? "Asia/Shanghai" : timeZoneId_);
        startOpt = parseIsoDate(today);
    }
    if (!startOpt) {
        startOpt = std::chrono::floor<std::chrono::days>(std::chrono::system_clock::now());
    }
    int wd = dayOfWeek(*startOpt);
    return addDays(*startOpt, -(wd - 1));
}

int WeekCalculator::dayOfWeek(std::chrono::sys_days day) const {
    return isoDayOfWeek(day);
}

int WeekCalculator::weekIndex(std::chrono::sys_days targetDate, const std::string& semesterStartDate) const {
    try {
        auto firstMonday = mondayOfFirstWeek(semesterStartDate);
        int targetWd = dayOfWeek(targetDate);
        auto targetMonday = addDays(targetDate, -(targetWd - 1));
        int daysDiff = static_cast<int>((targetMonday - firstMonday).count());
        return (daysDiff / 7) + 1;
    } catch (const std::exception&) {
        // Invalid semester start dates must not crash timeline/notification code.
        return 0;
    }
}

std::optional<int> WeekCalculator::weekIndex(const std::string& targetDateString,
                                             const std::string& semesterStartDate) const {
    auto d = parseDate(targetDateString);
    if (!d) return std::nullopt;
    const int week = weekIndex(*d, semesterStartDate);
    if (week <= 0) return std::nullopt;
    return week;
}

std::chrono::sys_days WeekCalculator::dateForWeek(int weekNumber,
                                                  int dayOfWeekVal,
                                                  const std::string& semesterStartDate) const {
    if (weekNumber < 1) throw std::invalid_argument("weekNumber must be >= 1");
    if (dayOfWeekVal < 1 || dayOfWeekVal > 7) throw std::invalid_argument("dayOfWeek must be 1..7");
    auto firstMonday = mondayOfFirstWeek(semesterStartDate);
    int totalDays = (weekNumber - 1) * 7 + (dayOfWeekVal - 1);
    return addDays(firstMonday, totalDays);
}

std::string WeekCalculator::dateString(int weekNumber,
                                       int dayOfWeekVal,
                                       const std::string& semesterStartDate) const {
    try {
        return formatDate(dateForWeek(weekNumber, dayOfWeekVal, semesterStartDate));
    } catch (const std::exception&) {
        return {};
    }
}

std::vector<std::string> WeekCalculator::dateStringsInWeek(int weekNumber,
                                                           const std::string& semesterStartDate) const {
    std::vector<std::string> out;
    out.reserve(7);
    try {
        auto firstMonday = mondayOfFirstWeek(semesterStartDate);
        auto weekMon = addDays(firstMonday, (weekNumber - 1) * 7);
        for (int i = 0; i < 7; ++i) {
            out.push_back(formatDate(addDays(weekMon, i)));
        }
    } catch (const std::exception&) {
        out.clear();
    }
    return out;
}

} // namespace classflow
