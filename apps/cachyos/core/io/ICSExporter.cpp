#include "core/io/ICSExporter.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/io/CalendarEventICSMetadata.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <map>
#include <sstream>

namespace classflow {

namespace {

std::string replaceAll(std::string s, std::string_view from, std::string_view to) {
    size_t pos = 0;
    while ((pos = s.find(from, pos)) != std::string::npos) {
        s.replace(pos, from.size(), to);
        pos += to.size();
    }
    return s;
}

std::string escapeICS(const std::string& s) {
    std::string out = replaceAll(s, "\\", "\\\\");
    out = replaceAll(out, ";", "\\;");
    out = replaceAll(out, ",", "\\,");
    out = replaceAll(out, "\n", "\\n");
    return out;
}

std::string formatICSDateTime(const std::string& date, const std::string& time) {
    std::string d = replaceAll(date, "-", "");
    std::string t = replaceAll(time, ":", "");
    return d + "T" + t + "00";
}

std::string formatICSStampNow() {
    auto secs = std::chrono::floor<std::chrono::seconds>(std::chrono::system_clock::now());
    auto dp = std::chrono::floor<std::chrono::days>(secs);
    std::chrono::year_month_day ymd{dp};
    std::chrono::hh_mm_ss<std::chrono::seconds> hms{secs - dp};
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%04d%02u%02uT%02lld%02lld%02lldZ",
                  static_cast<int>(ymd.year()),
                  static_cast<unsigned>(ymd.month()),
                  static_cast<unsigned>(ymd.day()),
                  static_cast<long long>(hms.hours().count()),
                  static_cast<long long>(hms.minutes().count()),
                  static_cast<long long>(hms.seconds().count()));
    return std::string(buf);
}

} // namespace

ICSExporter::ICSExporter(std::string timeZoneId)
    : timelineEngine_(std::move(timeZoneId)) {}

std::string ICSExporter::exportToICS(
    const Semester& semester,
    const std::vector<Course>& courses,
    const std::vector<ScheduleException>& exceptions,
    const std::vector<CalendarEvent>& calendarEvents) const {
    std::vector<std::string> lines;
    lines.push_back("BEGIN:VCALENDAR");
    lines.push_back("VERSION:2.0");
    lines.push_back("PRODID:-//ClassFlow//ClassFlow Timetable 1.0//CN");
    lines.push_back("CALSCALE:GREGORIAN");
    lines.push_back("METHOD:PUBLISH");
    lines.push_back("X-WR-CALNAME:" + escapeICS(semester.name));
    lines.push_back("X-WR-TIMEZONE:" + semester.timeZone);

    auto metaLines = CalendarEventICSMetadata::lines(calendarEvents);
    lines.insert(lines.end(), metaLines.begin(), metaLines.end());

    int tzOffsetSeconds = 8 * 3600;
    std::string tzName = "CST";
    try {
        const auto* zone = std::chrono::locate_zone(semester.timeZone);
        const auto info = zone->get_info(std::chrono::sys_seconds{std::chrono::seconds{0}});
        tzOffsetSeconds = static_cast<int>(info.offset.count());
        if (!info.abbrev.empty()) tzName = info.abbrev;
    } catch (const std::exception&) {
    }
    const char offsetSign = tzOffsetSeconds >= 0 ? '+' : '-';
    const int absoluteOffset = std::abs(tzOffsetSeconds);
    char offsetBuf[16];
    std::snprintf(offsetBuf, sizeof(offsetBuf), "%c%02d%02d",
                  offsetSign, absoluteOffset / 3600, (absoluteOffset % 3600) / 60);
    const std::string offsetText(offsetBuf);
    lines.push_back("BEGIN:VTIMEZONE");
    lines.push_back("TZID:" + semester.timeZone);
    lines.push_back("X-LIC-LOCATION:" + semester.timeZone);
    lines.push_back("BEGIN:STANDARD");
    lines.push_back("TZOFFSETFROM:" + offsetText);
    lines.push_back("TZOFFSETTO:" + offsetText);
    lines.push_back("TZNAME:" + tzName);
    lines.push_back("DTSTART:19700101T000000");
    lines.push_back("END:STANDARD");
    lines.push_back("END:VTIMEZONE");

    std::string dtstamp = formatICSStampNow();
    std::map<std::string, const CalendarEvent*> eventById;
    for (const auto& ev : calendarEvents) {
        std::string key = toLowerAscii(ev.id);
        if (eventById.find(key) == eventById.end()) {
            eventById[key] = &ev;
        }
    }

    CalendarEventProjector projector(semester.timeZone);
    for (int weekNum = 1; weekNum <= std::max(1, semester.totalWeeks); ++weekNum) {
        auto occurrences = timelineEngine_.generateOccurrences(
            semester, courses, exceptions, weekNum, std::nullopt, false);
        auto eventOccs = projector.project(calendarEvents, semester, weekNum, exceptions);
        occurrences.insert(occurrences.end(),
                           std::make_move_iterator(eventOccs.begin()),
                           std::make_move_iterator(eventOccs.end()));

        for (const auto& occ : occurrences) {
            if (occ.status == TimelineItem::OccurrenceStatus::Cancelled) continue;
            if (!occ.startTime || !occ.endTime) continue;

            lines.push_back("BEGIN:VEVENT");
            lines.push_back("UID:" + occ.id + "@classflow.org");
            if (occ.sourceType == TimelineItem::SourceType::CalendarEvent) {
                lines.push_back("X-CLASSFLOW-SOURCE:CALENDAR_EVENT");
            }
            lines.push_back("DTSTAMP:" + dtstamp);
            lines.push_back("DTSTART;TZID=" + semester.timeZone + ":" + formatICSDateTime(occ.date, *occ.startTime));
            lines.push_back("DTEND;TZID=" + semester.timeZone + ":" + formatICSDateTime(occ.date, *occ.endTime));
            lines.push_back("SUMMARY:" + escapeICS(occ.title));
            if (occ.location && !occ.location->empty()) {
                lines.push_back("LOCATION:" + escapeICS(*occ.location));
            }

            std::vector<std::string> descParts;
            if (occ.teacher && !occ.teacher->empty()) {
                descParts.push_back("教师: " + *occ.teacher);
            }
            if (occ.credit && *occ.credit > 0.0) {
                double c = *occ.credit;
                std::string creditText;
                if (std::abs(c - std::round(c)) < 1e-9) {
                    creditText = std::to_string(static_cast<int>(std::round(c))) + " 学分";
                } else {
                    std::ostringstream oss;
                    oss << c << " 学分";
                    creditText = oss.str();
                }
                descParts.push_back("学分: " + creditText);
            }
            descParts.push_back("周次: 第 " + std::to_string(occ.weekNumber) + " 周 (第 " +
                                std::to_string(occ.startSection) + "-" + std::to_string(occ.endSection) + " 节)");
            if (occ.notes && !occ.notes->empty()) {
                descParts.push_back("备注: " + *occ.notes);
            }
            std::string descJoined;
            for (size_t i = 0; i < descParts.size(); ++i) {
                if (i > 0) descJoined += "\\n";
                descJoined += descParts[i];
            }
            lines.push_back("DESCRIPTION:" + escapeICS(descJoined));
            lines.push_back("STATUS:CONFIRMED");

            std::optional<int> reminder;
            if (occ.calendarEventId) {
                auto it = eventById.find(toLowerAscii(*occ.calendarEventId));
                if (it != eventById.end()) {
                    reminder = it->second->alertMinutesBefore;
                }
            } else if (occ.sourceType == TimelineItem::SourceType::Course) {
                reminder = 15;
            }
            if (reminder) {
                lines.push_back("BEGIN:VALARM");
                lines.push_back("ACTION:DISPLAY");
                lines.push_back("DESCRIPTION:提醒: " + escapeICS(occ.title));
                lines.push_back("TRIGGER:-PT" + std::to_string(*reminder) + "M");
                lines.push_back("END:VALARM");
            }
            lines.push_back("END:VEVENT");
        }
    }

    lines.push_back("END:VCALENDAR");
    std::ostringstream out;
    for (const auto& l : lines) {
        out << l << "\r\n";
    }
    return out.str();
}

} // namespace classflow
