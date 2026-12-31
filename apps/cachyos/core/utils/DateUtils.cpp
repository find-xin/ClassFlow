#include "core/utils/DateUtils.h"

#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>

namespace classflow {

static bool parseDigits(std::string_view s, int& out) {
    if (s.empty()) return false;
    int val = 0;
    for (char c : s) {
        if (!std::isdigit(static_cast<unsigned char>(c))) return false;
        val = val * 10 + (c - '0');
    }
    out = val;
    return true;
}

std::optional<std::chrono::sys_days> parseIsoDate(std::string_view s) {
    if (s.size() < 10) return std::nullopt;
    std::string_view datePart = s.substr(0, 10);
    if (datePart[4] != '-' || datePart[7] != '-') return std::nullopt;
    int y = 0, m = 0, d = 0;
    if (!parseDigits(datePart.substr(0, 4), y) ||
        !parseDigits(datePart.substr(5, 2), m) ||
        !parseDigits(datePart.substr(8, 2), d)) {
        return std::nullopt;
    }
    std::chrono::year_month_day ymd{
        std::chrono::year{y},
        std::chrono::month{static_cast<unsigned>(m)},
        std::chrono::day{static_cast<unsigned>(d)}
    };
    if (!ymd.ok()) return std::nullopt;
    return std::chrono::sys_days{ymd};
}

std::string formatIsoDate(std::chrono::sys_days day) {
    std::chrono::year_month_day ymd{day};
    char buf[16];
    std::snprintf(buf, sizeof(buf), "%04d-%02u-%02u",
                  static_cast<int>(ymd.year()),
                  static_cast<unsigned>(ymd.month()),
                  static_cast<unsigned>(ymd.day()));
    return std::string(buf);
}

int isoDayOfWeek(std::chrono::sys_days day) {
    std::chrono::weekday wd{day};
    return static_cast<int>(wd.iso_encoding()); // 1=Mon..7=Sun
}

std::chrono::sys_days addDays(std::chrono::sys_days day, int delta) {
    return day + std::chrono::days{delta};
}

std::chrono::sys_days addYears(std::chrono::sys_days day, int years) {
    std::chrono::year_month_day ymd{day};
    auto targetYear = ymd.year() + std::chrono::years{years};
    std::chrono::year_month_day next{targetYear, ymd.month(), ymd.day()};
    if (!next.ok()) {
        // Feb 29 -> Feb 28 on non-leap year
        next = std::chrono::year_month_day{targetYear / ymd.month() / std::chrono::last};
    }
    return std::chrono::sys_days{next};
}

std::optional<int> parseClockMinutes(std::string_view s) {
    // Handles "HH:mm" or "HH:mm:ss" or "H:mm"
    auto colon = s.find(':');
    if (colon == std::string_view::npos || colon == 0) return std::nullopt;
    int h = 0, m = 0;
    if (!parseDigits(s.substr(0, colon), h)) return std::nullopt;
    auto rest = s.substr(colon + 1);
    if (rest.size() < 2) return std::nullopt;
    if (!parseDigits(rest.substr(0, 2), m)) return std::nullopt;
    if (h < 0 || h > 23 || m < 0 || m > 59) return std::nullopt;
    return h * 60 + m;
}

std::string formatClockMinutes(int minutes) {
    int clamped = minutes < 0 ? 0 : (minutes > 23 * 60 + 59 ? 23 * 60 + 59 : minutes);
    char buf[8];
    std::snprintf(buf, sizeof(buf), "%02d:%02d", clamped / 60, clamped % 60);
    return std::string(buf);
}

std::optional<std::chrono::system_clock::time_point> parseIsoTimestamp(std::string_view s) {
    if (s.size() < 10) return std::nullopt;
    auto dayOpt = parseIsoDate(s.substr(0, 10));
    if (!dayOpt) return std::nullopt;
    if (s.size() == 10) {
        return std::chrono::time_point_cast<std::chrono::system_clock::duration>(*dayOpt);
    }
    if (s[10] != 'T' && s[10] != 't' && s[10] != ' ') return std::nullopt;
    auto rest = s.substr(11);
    if (rest.size() < 5) return std::nullopt;
    int hh = 0, mm = 0, ss = 0;
    if (!parseDigits(rest.substr(0, 2), hh) || rest[2] != ':' || !parseDigits(rest.substr(3, 2), mm)) {
        return std::nullopt;
    }
    size_t pos = 5;
    if (pos < rest.size() && rest[pos] == ':') {
        if (rest.size() < pos + 3 || !parseDigits(rest.substr(pos + 1, 2), ss)) return std::nullopt;
        pos += 3;
    }
    if (hh > 23 || mm > 59 || ss > 59) return std::nullopt;
    // Skip fractional seconds
    if (pos < rest.size() && rest[pos] == '.') {
        ++pos;
        while (pos < rest.size() && std::isdigit(static_cast<unsigned char>(rest[pos]))) {
            ++pos;
        }
    }
    int offsetSeconds = 0;
    bool hasOffset = false;
    if (pos < rest.size()) {
        if (rest[pos] == 'Z' || rest[pos] == 'z') {
            hasOffset = true;
            offsetSeconds = 0;
        } else if (rest[pos] == '+' || rest[pos] == '-') {
            int sign = rest[pos] == '-' ? -1 : 1;
            auto off = rest.substr(pos + 1);
            int oh = 0, om = 0;
            if (off.size() >= 5 && off[2] == ':') {
                if (!parseDigits(off.substr(0, 2), oh) || !parseDigits(off.substr(3, 2), om)) return std::nullopt;
            } else if (off.size() >= 4) {
                if (!parseDigits(off.substr(0, 2), oh) || !parseDigits(off.substr(2, 2), om)) return std::nullopt;
            } else if (off.size() >= 2) {
                if (!parseDigits(off.substr(0, 2), oh)) return std::nullopt;
            } else {
                return std::nullopt;
            }
            offsetSeconds = sign * (oh * 3600 + om * 60);
            hasOffset = true;
        }
    }

    auto sysSecs = std::chrono::sys_days{*dayOpt} + std::chrono::hours{hh} +
                   std::chrono::minutes{mm} + std::chrono::seconds{ss};
    if (hasOffset) {
        sysSecs -= std::chrono::seconds{offsetSeconds};
        return std::chrono::time_point_cast<std::chrono::system_clock::duration>(sysSecs);
    }
    // No explicit timezone suffix: interpret in local zone
    try {
        auto localTp = std::chrono::local_days{std::chrono::year_month_day{*dayOpt}} +
                       std::chrono::hours{hh} + std::chrono::minutes{mm} + std::chrono::seconds{ss};
        const auto* tz = std::chrono::current_zone();
        auto zt = std::chrono::zoned_time{tz, localTp, std::chrono::choose::earliest};
        return std::chrono::time_point_cast<std::chrono::system_clock::duration>(zt.get_sys_time());
    } catch (...) {
        return std::chrono::time_point_cast<std::chrono::system_clock::duration>(sysSecs);
    }
}

std::optional<std::chrono::system_clock::time_point> parseJsonTimestamp(const nlohmann::json& j) {
    if (j.is_number()) {
        double refSec = j.get<double>();
        if (!std::isfinite(refSec)) return std::nullopt;
        double unixSec = refSec + kAppleReferenceEpochOffsetSeconds;
        if (!std::isfinite(unixSec) || unixSec < -62135596800.0 || unixSec > 253402300799.0) {
            return std::nullopt;
        }
        auto dur = std::chrono::duration_cast<std::chrono::system_clock::duration>(
            std::chrono::duration<double>(unixSec));
        return std::chrono::system_clock::time_point{dur};
    }
    if (j.is_string()) {
        return parseIsoTimestamp(j.get<std::string>());
    }
    return std::nullopt;
}

std::string formatIsoTimestampUtc(std::chrono::system_clock::time_point tp) {
    auto secs = std::chrono::floor<std::chrono::seconds>(tp);
    auto dp = std::chrono::floor<std::chrono::days>(secs);
    std::chrono::year_month_day ymd{dp};
    std::chrono::hh_mm_ss<std::chrono::seconds> hms{secs - dp};
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%04d-%02u-%02uT%02lld:%02lld:%02lldZ",
                  static_cast<int>(ymd.year()),
                  static_cast<unsigned>(ymd.month()),
                  static_cast<unsigned>(ymd.day()),
                  static_cast<long long>(hms.hours().count()),
                  static_cast<long long>(hms.minutes().count()),
                  static_cast<long long>(hms.seconds().count()));
    return std::string(buf);
}

static const std::chrono::time_zone* resolveTimeZone(std::string_view timeZoneId) {
    thread_local std::string cachedId;
    thread_local const std::chrono::time_zone* cachedZone = nullptr;
    if (cachedZone && !timeZoneId.empty() && cachedId == timeZoneId) {
        return cachedZone;
    }

    const std::chrono::time_zone* zone = nullptr;
    if (!timeZoneId.empty()) {
        try {
            zone = std::chrono::locate_zone(timeZoneId);
            cachedId.assign(timeZoneId);
            cachedZone = zone;
            return zone;
        } catch (...) {
        }
    }
    try {
        return std::chrono::locate_zone("Asia/Shanghai");
    } catch (...) {
        return std::chrono::current_zone();
    }
}

std::pair<std::string, int> localDateAndMinutes(std::chrono::system_clock::time_point tp,
                                                std::string_view timeZoneId) {
    const auto* tz = resolveTimeZone(timeZoneId);
    auto secs = std::chrono::floor<std::chrono::seconds>(tp);
    std::chrono::zoned_time zt{tz, secs};
    auto localTp = zt.get_local_time();
    auto localDay = std::chrono::floor<std::chrono::days>(localTp);
    std::chrono::year_month_day ymd{localDay};
    std::chrono::hh_mm_ss<std::chrono::seconds> hms{localTp - localDay};
    char buf[16];
    std::snprintf(buf, sizeof(buf), "%04d-%02u-%02u",
                  static_cast<int>(ymd.year()),
                  static_cast<unsigned>(ymd.month()),
                  static_cast<unsigned>(ymd.day()));
    int mins = static_cast<int>(hms.hours().count() * 60 + hms.minutes().count());
    return {std::string(buf), mins};
}

std::string localDateString(std::chrono::system_clock::time_point tp,
                            std::string_view timeZoneId) {
    return localDateAndMinutes(tp, timeZoneId).first;
}

std::chrono::system_clock::time_point localDateTimeToTimePoint(std::string_view dateIso,
                                                               int minutes,
                                                               std::string_view timeZoneId) {
    auto dayOpt = parseIsoDate(dateIso);
    if (!dayOpt) return std::chrono::system_clock::time_point{};
    std::chrono::year_month_day ymd{*dayOpt};
    auto localTp = std::chrono::local_days{ymd} + std::chrono::minutes{minutes};
    const auto* tz = resolveTimeZone(timeZoneId);
    try {
        std::chrono::zoned_time zt{tz, localTp, std::chrono::choose::earliest};
        return std::chrono::time_point_cast<std::chrono::system_clock::duration>(zt.get_sys_time());
    } catch (...) {
        return std::chrono::time_point_cast<std::chrono::system_clock::duration>(
            *dayOpt + std::chrono::minutes{minutes} - std::chrono::hours{8});
    }
}

} // namespace classflow
