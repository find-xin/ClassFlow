#include "core/io/CalendarEventICSMetadata.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/Uuid.h"

#include <nlohmann/json.hpp>
#include <stdexcept>

namespace classflow {

namespace {
constexpr std::string_view kPrefix = "X-CLASSFLOW-CALENDAR-EVENT:";
} // namespace

std::vector<std::string> CalendarEventICSMetadata::lines(const std::vector<CalendarEvent>& events) {
    std::vector<std::string> out;
    for (const auto& ev : events) {
        std::string jsonStr = nlohmann::json(ev).dump();
        std::string line = std::string(kPrefix) + base64Encode(jsonStr);
        for (size_t offset = 0; offset < line.size(); offset += 72) {
            std::string chunk = line.substr(offset, 72);
            if (offset == 0) {
                out.push_back(std::move(chunk));
            } else {
                out.push_back(" " + chunk);
            }
        }
    }
    return out;
}

std::vector<CalendarEvent> CalendarEventICSMetadata::events(const std::string& content) {
    // Normalize CRLF and CR to LF, then unfold RFC 5545 lines
    std::vector<std::string> unfolded;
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
        // Handle bare CR splitting if any
        size_t crPos = 0;
        do {
            size_t nextCr = raw.find('\r', crPos);
            std::string line = (nextCr == std::string::npos)
                                   ? raw.substr(crPos)
                                   : raw.substr(crPos, nextCr - crPos);
            crPos = (nextCr == std::string::npos) ? raw.size() + 1 : nextCr + 1;

            if (!line.empty() && (line[0] == ' ' || line[0] == '\t') && !unfolded.empty()) {
                unfolded.back().append(line.substr(1));
            } else {
                unfolded.push_back(std::move(line));
            }
        } while (crPos <= raw.size());
    }

    std::vector<CalendarEvent> result;
    bool sawCalendarEventSource = false;
    for (const auto& line : unfolded) {
        if (line == "X-CLASSFLOW-SOURCE:CALENDAR_EVENT") {
            sawCalendarEventSource = true;
        }
        if (line.rfind(kPrefix, 0) == 0) {
            std::string b64 = line.substr(kPrefix.size());
            auto decoded = base64Decode(b64);
            if (!decoded) {
                throw std::runtime_error("Corrupt Base64 in X-CLASSFLOW-CALENDAR-EVENT");
            }
            std::string jsonStr(decoded->begin(), decoded->end());
            auto ev = nlohmann::json::parse(jsonStr).get<CalendarEvent>();
            bool merged = false;
            for (auto& existing : result) {
                if (equalsIgnoreCase(existing.id, ev.id)) {
                    existing = existing.preservingExclusions(ev);
                    merged = true;
                    break;
                }
            }
            if (!merged) {
                result.push_back(std::move(ev));
            }
        }
    }

    if (result.empty() && sawCalendarEventSource) {
        throw std::runtime_error("Found X-CLASSFLOW-SOURCE:CALENDAR_EVENT without valid metadata");
    }
    return result;
}

} // namespace classflow
