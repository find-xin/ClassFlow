#pragma once

#include "core/models/JsonHelpers.h"
#include "core/utils/Uuid.h"
#include <nlohmann/json.hpp>
#include <optional>
#include <string>

namespace classflow {

struct ScheduleException {
    enum class ExceptionType {
        Cancel,
        Reschedule,
        Makeup,
        RoomChange
    };

    std::string id = generateUuid();
    std::string scheduleId;
    std::string originalDate;
    ExceptionType exceptionType = ExceptionType::Cancel;
    std::optional<std::string> targetDate;
    std::optional<int> targetDayOfWeek;
    std::optional<int> targetStartSection;
    std::optional<int> targetEndSection;
    std::optional<std::string> targetClassroom;
    std::optional<std::string> unrecognizedType;
    std::optional<std::string> reason;

    bool operator==(const ScheduleException&) const = default;

    static std::string typeToString(ExceptionType t) {
        switch (t) {
        case ExceptionType::Cancel: return "cancel";
        case ExceptionType::Reschedule: return "reschedule";
        case ExceptionType::Makeup: return "makeup";
        case ExceptionType::RoomChange: return "room_change";
        }
        return "cancel";
    }

    static std::optional<ExceptionType> tryTypeFromString(std::string_view s) {
        auto lower = toLowerAscii(s);
        if (lower == "cancel") return ExceptionType::Cancel;
        if (lower == "reschedule") return ExceptionType::Reschedule;
        if (lower == "makeup") return ExceptionType::Makeup;
        if (lower == "room_change") return ExceptionType::RoomChange;
        return std::nullopt;
    }
};

inline void to_json(nlohmann::json& j, const ScheduleException& ex) {
    std::string lowerType = ex.unrecognizedType.value_or(ScheduleException::typeToString(ex.exceptionType));
    std::string upperType = ex.unrecognizedType.value_or(toUpperAscii(ScheduleException::typeToString(ex.exceptionType)));
    j = nlohmann::json{
        {"id", ex.id},
        {"scheduleId", ex.scheduleId},
        {"originalDate", ex.originalDate},
        {"exceptionType", lowerType},
        {"type", upperType},
    };
    json_util::putOpt(j, "targetDate", ex.targetDate);
    json_util::putOpt(j, "targetDayOfWeek", ex.targetDayOfWeek);
    json_util::putOpt(j, "targetStartSection", ex.targetStartSection);
    json_util::putOpt(j, "targetEndSection", ex.targetEndSection);
    json_util::putOpt(j, "targetClassroom", ex.targetClassroom);
    json_util::putOpt(j, "reason", ex.reason);
}

inline void from_json(const nlohmann::json& j, ScheduleException& ex) {
    auto idStr = json_util::optString(j, "id");
    ex.id = (idStr && isValidUuid(*idStr)) ? *idStr : generateUuid();
    auto schedStr = json_util::optString(j, "scheduleId");
    ex.scheduleId = (schedStr && isValidUuid(*schedStr)) ? *schedStr : generateUuid();
    ex.originalDate = j.at("originalDate").get<std::string>();

    std::string rawType = json_util::optString(j, "exceptionType")
                              .value_or(json_util::getString(j, "type"));
    if (auto parsed = ScheduleException::tryTypeFromString(rawType)) {
        ex.exceptionType = *parsed;
        ex.unrecognizedType = std::nullopt;
    } else {
        ex.exceptionType = ScheduleException::ExceptionType::Cancel;
        ex.unrecognizedType = rawType;
    }

    ex.targetDate = json_util::optString(j, "targetDate");
    ex.targetDayOfWeek = json_util::optInt(j, "targetDayOfWeek");
    ex.targetStartSection = json_util::optInt(j, "targetStartSection");
    ex.targetEndSection = json_util::optInt(j, "targetEndSection");
    ex.targetClassroom = json_util::optString(j, "targetClassroom");
    ex.reason = json_util::optString(j, "reason");
}

} // namespace classflow
