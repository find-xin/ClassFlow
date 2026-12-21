#include "core/io/ICSImporter.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <array>
#include <map>
#include <set>
#include <tuple>

namespace classflow {

namespace {

std::vector<std::string> unfoldICSLines(const std::string& content) {
    std::vector<std::string> result;
    size_t pos = 0;
    while (pos <= content.size()) {
        size_t nl = content.find('\n', pos);
        std::string raw;
        if (nl == std::string::npos) {
            raw = content.substr(pos);
            pos = content.size() + 1;
        } else {
            raw = content.substr(pos, nl - pos);
            pos = nl + 1;
        }
        if (!raw.empty() && raw.back() == '\r') {
            raw.pop_back();
        }
        size_t crPos = 0;
        do {
            size_t nextCr = raw.find('\r', crPos);
            std::string line = (nextCr == std::string::npos)
                                   ? raw.substr(crPos)
                                   : raw.substr(crPos, nextCr - crPos);
            crPos = (nextCr == std::string::npos) ? raw.size() + 1 : nextCr + 1;
            if (!line.empty() && (line[0] == ' ' || line[0] == '\t') && !result.empty()) {
                result.back().append(line.substr(1));
            } else {
                result.push_back(std::move(line));
            }
        } while (crPos <= raw.size());
    }
    return result;
}

std::string replaceAllStr(std::string s, std::string_view from, std::string_view to) {
    size_t pos = 0;
    while ((pos = s.find(from, pos)) != std::string::npos) {
        s.replace(pos, from.size(), to);
        pos += to.size();
    }
    return s;
}

std::string unescapeICS(const std::string& s) {
    std::string out;
    out.reserve(s.size());
    bool escaped = false;
    for (char ch : s) {
        if (escaped) {
            switch (ch) {
            case 'n':
            case 'N': out.push_back('\n'); break;
            case ',': out.push_back(','); break;
            case ';': out.push_back(';'); break;
            case '\\': out.push_back('\\'); break;
            default:
                out.push_back('\\');
                out.push_back(ch);
                break;
            }
            escaped = false;
        } else if (ch == '\\') {
            escaped = true;
        } else {
            out.push_back(ch);
        }
    }
    if (escaped) out.push_back('\\');
    return out;
}

struct ICSPropertyLine {
    std::string name;
    std::string value;
};

std::optional<ICSPropertyLine> splitICSProperty(const std::string& line) {
    const size_t colon = line.find(':');
    if (colon == std::string::npos) return std::nullopt;
    const std::string head = line.substr(0, colon);
    const size_t semicolon = head.find(';');
    const std::string namePart = semicolon == std::string::npos ? head : head.substr(0, semicolon);
    ICSPropertyLine prop;
    prop.name = toUpperAscii(trimAscii(namePart));
    prop.value = trimAscii(line.substr(colon + 1));
    if (prop.name.empty()) return std::nullopt;
    return prop;
}

std::optional<std::string> extractTeacher(const std::optional<std::string>& desc) {
    if (!desc) return std::nullopt;
    size_t pos = 0;
    while (pos <= desc->size()) {
        size_t nl = desc->find('\n', pos);
        std::string line = (nl == std::string::npos) ? desc->substr(pos) : desc->substr(pos, nl - pos);
        pos = (nl == std::string::npos) ? desc->size() + 1 : nl + 1;
        if (line.rfind("教师:", 0) == 0 || line.rfind("任课教师:", 0) == 0) {
            auto colon = line.find(':');
            if (colon != std::string::npos) {
                return trimAscii(line.substr(colon + 1));
            }
        }
    }
    return std::nullopt;
}

} // namespace

ICSImporter::ICSImporter(std::string timeZoneId)
    : weekCalculator_(std::move(timeZoneId)) {}

std::vector<ICSEvent> ICSImporter::parseICS(const std::string& content) const {
    auto unfolded = unfoldICSLines(content);
    std::vector<ICSEvent> events;

    bool inEvent = false;
    std::string currentUid;
    std::string currentSummary;
    std::optional<std::string> currentLocation;
    std::optional<std::string> currentDescription;
    std::string currentDTStart;
    std::string currentDTEnd;
    std::optional<std::string> currentRRule;
    bool nativeCalendarEvent = false;

    auto parseDateTimes = [&](const std::string& dtStart, const std::string& dtEnd)
        -> std::optional<std::tuple<std::string, std::string, std::string, int>> {
        std::string cleanStart = replaceAllStr(dtStart, "Z", "");
        std::string cleanEnd = replaceAllStr(dtEnd, "Z", "");
        if (cleanStart.size() < 15) return std::nullopt;

        std::string dateString = cleanStart.substr(0, 4) + "-" + cleanStart.substr(4, 2) + "-" + cleanStart.substr(6, 2);
        std::string startTime = cleanStart.substr(9, 2) + ":" + cleanStart.substr(11, 2);
        std::string endTime = (cleanEnd.size() >= 15)
                                  ? (cleanEnd.substr(9, 2) + ":" + cleanEnd.substr(11, 2))
                                  : startTime;

        auto parsed = weekCalculator_.parseDate(dateString);
        if (!parsed) return std::nullopt;
        int dow = weekCalculator_.dayOfWeek(*parsed);
        return std::make_tuple(dateString, startTime, endTime, dow);
    };

    for (const auto& line : unfolded) {
        std::string trimmed = trimAscii(line);
        if (trimmed == "BEGIN:VEVENT") {
            inEvent = true;
            currentUid = generateUuid();
            currentSummary.clear();
            currentLocation.reset();
            currentDescription.reset();
            currentDTStart.clear();
            currentDTEnd.clear();
            currentRRule.reset();
            nativeCalendarEvent = false;
        } else if (trimmed == "END:VEVENT") {
            if (inEvent && !nativeCalendarEvent && !currentSummary.empty() && !currentDTStart.empty()) {
                if (auto parsed = parseDateTimes(currentDTStart, currentDTEnd)) {
                    ICSEvent ev;
                    ev.uid = currentUid;
                    ev.summary = currentSummary;
                    ev.location = currentLocation;
                    ev.description = currentDescription;
                    ev.dateString = std::get<0>(*parsed);
                    ev.startTime = std::get<1>(*parsed);
                    ev.endTime = std::get<2>(*parsed);
                    ev.dayOfWeek = std::get<3>(*parsed);
                    ev.recurrenceRule = currentRRule;
                    events.push_back(std::move(ev));
                }
            }
            inEvent = false;
        } else if (inEvent) {
            if (trimmed == "X-CLASSFLOW-SOURCE:CALENDAR_EVENT") {
                nativeCalendarEvent = true;
            } else if (auto prop = splitICSProperty(trimmed)) {
                if (prop->name == "UID") {
                    currentUid = prop->value;
                } else if (prop->name == "SUMMARY") {
                    currentSummary = unescapeICS(prop->value);
                } else if (prop->name == "LOCATION") {
                    currentLocation = unescapeICS(prop->value);
                } else if (prop->name == "DESCRIPTION") {
                    currentDescription = unescapeICS(prop->value);
                } else if (prop->name == "DTSTART") {
                    currentDTStart = prop->value;
                } else if (prop->name == "DTEND") {
                    currentDTEnd = prop->value;
                } else if (prop->name == "RRULE") {
                    currentRRule = prop->value;
                }
            }
        }
    }

    return events;
}

std::vector<Course> ICSImporter::convertToCourses(
    const std::vector<ICSEvent>& events,
    const Semester& semester) const {
    std::map<std::string, std::vector<const ICSEvent*>> grouped;
    std::vector<std::string> groupOrder;
    for (const auto& ev : events) {
        std::string key = trimAscii(ev.summary) + "_" + std::to_string(ev.dayOfWeek) + "_" +
                          ev.startTime + "_" + ev.endTime;
        if (grouped.find(key) == grouped.end()) {
            groupOrder.push_back(key);
        }
        grouped[key].push_back(&ev);
    }

    static const std::array<const char*, 7> kColors = {
        "#4F46E5", "#0D9488", "#0284C7", "#E11D48", "#D97706", "#059669", "#7C3AED"
    };

    std::vector<Course> candidateCourses;
    size_t colorIdx = 0;

    for (const auto& key : groupOrder) {
        const auto& cluster = grouped[key];
        if (cluster.empty()) continue;
        const auto* first = cluster.front();
        std::string courseId = generateUuid();

        std::set<int> activeWeeks;
        for (const auto* ev : cluster) {
            if (auto w = weekCalculator_.weekIndex(ev->dateString, semester.startDate)) {
                if (*w >= 1 && *w <= semester.totalWeeks) {
                    activeWeeks.insert(*w);
                }
            }
        }
        std::vector<int> uniqueWeeks(activeWeeks.begin(), activeWeeks.end());
        if (uniqueWeeks.empty()) continue;

        std::vector<int> allWeeks;
        int totalW = std::max(1, semester.totalWeeks);
        allWeeks.reserve(static_cast<size_t>(totalW));
        for (int w = 1; w <= totalW; ++w) allWeeks.push_back(w);

        WeekPattern pattern = (uniqueWeeks == allWeeks) ? WeekPattern::all() : WeekPattern::custom(uniqueWeeks);

        int startSec = 1;
        for (const auto& s : semester.sections) {
            if (s.startTime == first->startTime) {
                startSec = s.section;
                break;
            }
        }
        int endSec = startSec;
        for (const auto& s : semester.sections) {
            if (s.endTime == first->endTime) {
                endSec = s.section;
                break;
            }
        }

        CourseSchedule sched;
        sched.id = generateUuid();
        sched.courseId = courseId;
        sched.dayOfWeek = first->dayOfWeek;
        sched.startSection = startSec;
        sched.endSection = std::max(startSec, endSec);
        sched.classroom = first->location;
        sched.weekPattern = pattern;

        Course course;
        course.id = courseId;
        course.semesterId = semester.id;
        course.name = first->summary;
        course.teacher = extractTeacher(first->description);
        course.color = kColors[colorIdx % kColors.size()];
        course.notes = first->description;
        course.schedules = {std::move(sched)};

        candidateCourses.push_back(std::move(course));
        ++colorIdx;
    }

    return candidateCourses;
}

} // namespace classflow
