#include "core/io/ICSImporter.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <array>
#include <chrono>
#include <cstdio>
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
    std::map<std::string, std::string> params;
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
    if (semicolon != std::string::npos) {
        size_t pos = semicolon + 1;
        while (pos <= head.size()) {
            size_t next = head.find(';', pos);
            std::string part = next == std::string::npos ? head.substr(pos) : head.substr(pos, next - pos);
            const size_t eq = part.find('=');
            if (eq != std::string::npos) {
                std::string key = toUpperAscii(trimAscii(part.substr(0, eq)));
                std::string value = trimAscii(part.substr(eq + 1));
                if (value.size() >= 2 && value.front() == '"' && value.back() == '"') {
                    value = value.substr(1, value.size() - 2);
                }
                if (!key.empty()) prop.params[key] = value;
            }
            if (next == std::string::npos) break;
            pos = next + 1;
        }
    }
    if (prop.name.empty()) return std::nullopt;
    return prop;
}

struct ParsedIcsDateTime {
    int year = 0;
    int month = 0;
    int day = 0;
    int hour = 0;
    int minute = 0;
    int second = 0;
    bool isDateOnly = false;
    bool isUtc = false;
};

std::optional<ParsedIcsDateTime> parseIcsDateTimeValue(const std::string& raw) {
    std::string value = trimAscii(raw);
    ParsedIcsDateTime out;
    if (!value.empty() && (value.back() == 'Z' || value.back() == 'z')) {
        out.isUtc = true;
        value.pop_back();
    }
    std::string digits;
    for (char ch : value) {
        if (ch >= '0' && ch <= '9') digits.push_back(ch);
    }
    if (digits.size() < 8) return std::nullopt;
    auto num = [&](size_t pos, size_t len) {
        return std::stoi(digits.substr(pos, len));
    };
    try {
        out.year = num(0, 4);
        out.month = num(4, 2);
        out.day = num(6, 2);
        if (digits.size() >= 12) {
            out.hour = num(8, 2);
            out.minute = num(10, 2);
        }
        if (digits.size() >= 14) out.second = num(12, 2);
    } catch (...) {
        return std::nullopt;
    }
    out.isDateOnly = digits.size() == 8;
    return out;
}

std::optional<std::tuple<std::string, std::string>> convertIcsTimeToZone(
    const ParsedIcsDateTime& p,
    const std::string& tzid,
    const std::string& targetZoneId) {
    std::string dateString;
    std::string timeString;
    char dateBuf[32];
    char timeBuf[24];
    auto ymd = std::chrono::year{p.year} / std::chrono::month{static_cast<unsigned>(p.month)} /
               std::chrono::day{static_cast<unsigned>(p.day)};
    if (!ymd.ok()) return std::nullopt;
    try {
        std::chrono::sys_days day{ymd};
        if (p.isUtc || !tzid.empty()) {
            const std::string sourceId = p.isUtc ? std::string("UTC") : tzid;
            const auto* sourceZone = std::chrono::locate_zone(sourceId);
            const auto* targetZone = std::chrono::locate_zone(targetZoneId);
            const std::chrono::local_days localBase{day.time_since_epoch()};
            auto localTp = localBase + std::chrono::hours{p.hour} +
                           std::chrono::minutes{p.minute} + std::chrono::seconds{p.second};
            auto sysTp = std::chrono::zoned_time{sourceZone, localTp, std::chrono::choose::earliest}.get_sys_time();
            auto converted = std::chrono::zoned_time{targetZone, sysTp}.get_local_time();
            auto localDay = std::chrono::floor<std::chrono::days>(converted);
            auto hms = std::chrono::hh_mm_ss{converted - localDay};
            std::chrono::year_month_day localYmd{std::chrono::sys_days{localDay.time_since_epoch()}};
            std::snprintf(dateBuf, sizeof(dateBuf), "%04d-%02d-%02d",
                          static_cast<int>(localYmd.year()),
                          static_cast<int>(static_cast<unsigned>(localYmd.month())),
                          static_cast<int>(static_cast<unsigned>(localYmd.day())));
            std::snprintf(timeBuf, sizeof(timeBuf), "%02d:%02d",
                          static_cast<int>(hms.hours().count()),
                          static_cast<int>(hms.minutes().count()));
            dateString = dateBuf;
            timeString = timeBuf;
            return std::make_tuple(dateString, timeString);
        }
        std::snprintf(dateBuf, sizeof(dateBuf), "%04d-%02d-%02d",
                      p.year, p.month, p.day);
        std::snprintf(timeBuf, sizeof(timeBuf), "%02d:%02d", p.hour, p.minute);
        return std::make_tuple(std::string(dateBuf), std::string(timeBuf));
    } catch (...) {
        return std::nullopt;
    }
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
    std::string currentDTStartTzid;
    std::string currentDTEndTzid;
    bool currentDTStartDateOnly = false;
    bool currentDTEndDateOnly = false;
    std::optional<std::string> currentRRule;
    bool nativeCalendarEvent = false;

    auto parseDateTimes = [&](const std::string& dtStart, const std::string& dtEnd,
                              const std::string& startTzid, const std::string& endTzid,
                              bool startDateOnly, bool endDateOnly)
        -> std::optional<std::tuple<std::string, std::string, std::string, int>> {
        auto parsedStart = parseIcsDateTimeValue(dtStart);
        if (!parsedStart) return std::nullopt;
        if (startDateOnly) parsedStart->isDateOnly = true;
        auto startConverted = convertIcsTimeToZone(*parsedStart, startTzid, weekCalculator_.timeZoneId());
        if (!startConverted) return std::nullopt;
        const std::string& dateString = std::get<0>(*startConverted);
        const std::string& startTime = std::get<1>(*startConverted);
        std::string endTime = startTime;
        if (auto parsedEnd = parseIcsDateTimeValue(dtEnd)) {
            if (endDateOnly) parsedEnd->isDateOnly = true;
            if (auto endConverted = convertIcsTimeToZone(*parsedEnd, endTzid, weekCalculator_.timeZoneId())) {
                endTime = std::get<1>(*endConverted);
            }
        }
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
            currentDTStartTzid.clear();
            currentDTEndTzid.clear();
            currentDTStartDateOnly = false;
            currentDTEndDateOnly = false;
            currentRRule.reset();
            nativeCalendarEvent = false;
        } else if (trimmed == "END:VEVENT") {
            if (inEvent && !nativeCalendarEvent && !currentSummary.empty() && !currentDTStart.empty()) {
                if (auto parsed = parseDateTimes(currentDTStart, currentDTEnd,
                                                 currentDTStartTzid, currentDTEndTzid,
                                                 currentDTStartDateOnly, currentDTEndDateOnly)) {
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
                    currentDTStartTzid = prop->params.count("TZID") ? prop->params.at("TZID") : std::string();
                    currentDTStartDateOnly = prop->params.count("VALUE") &&
                                             toUpperAscii(prop->params.at("VALUE")) == "DATE";
                } else if (prop->name == "DTEND") {
                    currentDTEnd = prop->value;
                    currentDTEndTzid = prop->params.count("TZID") ? prop->params.at("TZID") : std::string();
                    currentDTEndDateOnly = prop->params.count("VALUE") &&
                                           toUpperAscii(prop->params.at("VALUE")) == "DATE";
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
