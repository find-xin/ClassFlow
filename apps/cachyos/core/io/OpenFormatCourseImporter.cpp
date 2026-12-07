#include "core/io/OpenFormatCourseImporter.h"
#include "core/models/JsonHelpers.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <array>
#include <map>
#include <nlohmann/json.hpp>
#include <stdexcept>

namespace classflow {

namespace {

static const std::array<const char*, 8> kPastelColors = {
    "#5B7FB5", "#56A3A6", "#E37B75", "#8E7DBE",
    "#E8A87C", "#7BB38E", "#C38D9E", "#457B9D"
};

struct ParsedEntry {
    CourseSchedule schedule;
    std::optional<std::string> teacher;
    std::optional<std::string> color;
    std::optional<double> credit;
};

std::optional<std::vector<SectionTime>> parseAIScheduleSectionTimes(const nlohmann::json& obj) {
    if (!obj.is_array() || obj.empty()) return std::nullopt;
    std::vector<SectionTime> result;
    for (size_t i = 0; i < obj.size(); ++i) {
        const auto& item = obj[i];
        if (!item.is_object()) continue;
        int sec = json_util::getInt(item, "section", static_cast<int>(i + 1));
        std::string start = json_util::optString(item, "startTime")
                                .value_or(json_util::getString(item, "start"));
        std::string end = json_util::optString(item, "endTime")
                              .value_or(json_util::getString(item, "end"));
        if (!start.empty() && !end.empty()) {
            result.push_back({sec, start, end});
        }
    }
    if (result.empty()) return std::nullopt;
    std::sort(result.begin(), result.end(), [](const SectionTime& a, const SectionTime& b) {
        return a.section < b.section;
    });
    return result;
}

std::vector<Course> buildGroupedCourses(
    const std::vector<std::string>& nameOrder,
    const std::map<std::string, std::vector<ParsedEntry>>& grouped,
    const std::string& semesterId,
    const std::string& fallbackColor) {
    std::vector<Course> out;
    out.reserve(nameOrder.size());
    for (const auto& name : nameOrder) {
        const auto& items = grouped.at(name);
        std::string courseId = generateUuid();
        Course course;
        course.id = courseId;
        course.semesterId = semesterId;
        course.name = name;
        course.color = fallbackColor;

        for (const auto& entry : items) {
            CourseSchedule s = entry.schedule;
            s.id = generateUuid();
            s.courseId = courseId;
            course.schedules.push_back(std::move(s));
            if (!course.teacher && entry.teacher) course.teacher = entry.teacher;
            if (!course.credit && entry.credit) course.credit = entry.credit;
            if (course.color == fallbackColor && entry.color) course.color = *entry.color;
        }
        out.push_back(std::move(course));
    }
    return out;
}

std::vector<Course> parseAIScheduleCourseInfos(const nlohmann::json& list, const std::string& semesterId) {
    std::map<std::string, std::vector<ParsedEntry>> grouped;
    std::vector<std::string> order;

    for (size_t idx = 0; idx < list.size(); ++idx) {
        const auto& item = list[idx];
        if (!item.is_object()) continue;
        auto rawName = json_util::optString(item, "name");
        if (!rawName) continue;
        std::string trimmedName = trimAscii(*rawName);
        if (trimmedName.empty()) continue;

        auto teacher = json_util::optString(item, "teacher");
        if (teacher) {
            std::string t = trimAscii(*teacher);
            teacher = t.empty() ? std::nullopt : std::optional<std::string>(t);
        }
        auto room = json_util::optString(item, "position");
        if (!room) room = json_util::optString(item, "room");
        if (room) {
            std::string r = trimAscii(*room);
            room = r.empty() ? std::nullopt : std::optional<std::string>(r);
        }

        int day = json_util::optInt(item, "day").value_or(json_util::getInt(item, "dayOfWeek", 1));
        auto credit = json_util::optDouble(item, "credit");

        int startSec = 1;
        int endSec = 2;
        if (auto it = item.find("sections"); it != item.end() && it->is_array() && !it->empty()) {
            if (it->front().is_number_integer()) {
                startSec = it->front().get<int>();
                endSec = it->back().is_number_integer() ? it->back().get<int>() : startSec;
            } else if (it->front().is_object()) {
                startSec = json_util::getInt(it->front(), "section", 1);
                endSec = json_util::getInt(it->back(), "section", startSec);
            }
        } else if (auto s = json_util::optInt(item, "startSection")) {
            startSec = *s;
            endSec = json_util::getInt(item, "endSection", startSec);
        }

        WeekPattern wp = WeekPattern::all();
        if (auto weeks = json_util::optIntVec(item, "weeks"); weeks && !weeks->empty()) {
            wp = WeekPattern::custom(*weeks);
        }

        CourseSchedule sched;
        sched.dayOfWeek = std::min(7, std::max(1, day));
        sched.startSection = std::max(1, startSec);
        sched.endSection = std::max(sched.startSection, endSec);
        sched.classroom = room;
        sched.teacher = teacher;
        sched.weekPattern = wp;

        if (grouped.find(trimmedName) == grouped.end()) {
            order.push_back(trimmedName);
        }
        grouped[trimmedName].push_back({
            std::move(sched),
            teacher,
            std::string(kPastelColors[idx % kPastelColors.size()]),
            credit,
        });
    }

    return buildGroupedCourses(order, grouped, semesterId, "#5B7FB5");
}

std::vector<Course> parseWakeUpCourses(const nlohmann::json& list, const std::string& semesterId) {
    std::map<std::string, std::vector<ParsedEntry>> grouped;
    std::vector<std::string> order;

    for (size_t idx = 0; idx < list.size(); ++idx) {
        const auto& item = list[idx];
        if (!item.is_object()) continue;
        auto rawName = json_util::optString(item, "name");
        if (!rawName) continue;
        std::string trimmedName = trimAscii(*rawName);
        if (trimmedName.empty()) continue;

        auto teacher = json_util::optString(item, "teacher");
        if (teacher) {
            std::string t = trimAscii(*teacher);
            teacher = t.empty() ? std::nullopt : std::optional<std::string>(t);
        }
        auto room = json_util::optString(item, "room");
        if (!room) room = json_util::optString(item, "position");
        if (room) {
            std::string r = trimAscii(*room);
            room = r.empty() ? std::nullopt : std::optional<std::string>(r);
        }

        int day = json_util::getInt(item, "day", 1);
        int start = json_util::getInt(item, "start", 1);
        int step = json_util::getInt(item, "step", 1);
        int endSec = start + std::max(1, step) - 1;
        auto credit = json_util::optDouble(item, "credit");

        WeekPattern wp = WeekPattern::all();
        if (auto weeks = json_util::optIntVec(item, "weeks"); weeks && !weeks->empty()) {
            wp = WeekPattern::custom(*weeks);
        }

        std::string color = json_util::optString(item, "color")
                                .value_or(std::string(kPastelColors[idx % kPastelColors.size()]));

        CourseSchedule sched;
        sched.dayOfWeek = std::min(7, std::max(1, day));
        sched.startSection = std::max(1, start);
        sched.endSection = std::max(sched.startSection, endSec);
        sched.classroom = room;
        sched.teacher = teacher;
        sched.weekPattern = wp;

        if (grouped.find(trimmedName) == grouped.end()) {
            order.push_back(trimmedName);
        }
        grouped[trimmedName].push_back({std::move(sched), teacher, color, credit});
    }

    return buildGroupedCourses(order, grouped, semesterId, "#5B7FB5");
}

} // namespace

OpenFormatCourseImporter::ImportResult OpenFormatCourseImporter::parse(
    const std::string& jsonString,
    const std::string& semesterId) const {
    auto jsonObj = nlohmann::json::parse(jsonString);

    if (jsonObj.is_object()) {
        if (auto it = jsonObj.find("courseInfos"); it != jsonObj.end() && it->is_array()) {
            std::optional<std::vector<SectionTime>> sections;
            if (auto sit = jsonObj.find("sectionTimes"); sit != jsonObj.end()) {
                sections = parseAIScheduleSectionTimes(*sit);
            }
            return {parseAIScheduleCourseInfos(*it, semesterId), sections, "AISchedule (小爱课程表规范)"};
        }
        if (auto it = jsonObj.find("courses"); it != jsonObj.end() && it->is_array()) {
            return {parseWakeUpCourses(*it, semesterId), std::nullopt, "WakeUp 课程表规范"};
        }
    } else if (jsonObj.is_array()) {
        if (!jsonObj.empty() && jsonObj.front().is_object() &&
            (jsonObj.front().contains("position") || jsonObj.front().contains("sections"))) {
            return {parseAIScheduleCourseInfos(jsonObj, semesterId), std::nullopt, "AISchedule 课程列表"};
        }
        return {parseWakeUpCourses(jsonObj, semesterId), std::nullopt, "WakeUp 课程列表"};
    }

    throw std::runtime_error("未识别出兼容的 AISchedule 或 WakeUp 课程表数据结构");
}

} // namespace classflow
