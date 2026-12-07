#pragma once

#include <chrono>
#include <optional>
#include <string>
#include <vector>

namespace classflow {

class WeekCalculator {
public:
    explicit WeekCalculator(std::string timeZoneId = "Asia/Shanghai");

    const std::string& timeZoneId() const { return timeZoneId_; }

    std::optional<std::chrono::sys_days> parseDate(const std::string& dateString) const;
    std::string formatDate(std::chrono::sys_days day) const;

    std::chrono::sys_days mondayOfFirstWeek(const std::string& semesterStartDate) const;
    int dayOfWeek(std::chrono::sys_days day) const; // 1 = Mon .. 7 = Sun

    int weekIndex(std::chrono::sys_days targetDate, const std::string& semesterStartDate) const;
    std::optional<int> weekIndex(const std::string& targetDateString, const std::string& semesterStartDate) const;

    std::chrono::sys_days dateForWeek(int weekNumber, int dayOfWeek, const std::string& semesterStartDate) const;
    std::string dateString(int weekNumber, int dayOfWeek, const std::string& semesterStartDate) const;
    std::vector<std::string> dateStringsInWeek(int weekNumber, const std::string& semesterStartDate) const;

private:
    std::string timeZoneId_;
};

} // namespace classflow
