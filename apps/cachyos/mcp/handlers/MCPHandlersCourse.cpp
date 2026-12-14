#include "mcp/handlers/MCPHandlers.h"
#include "mcp/handlers/MCPHandlerHelpers.h"

namespace classflow::mcp {

std::string MCPHandlers::addCourse(const nlohmann::json& arguments) {
    return editCourse(arguments, true);
}

std::string MCPHandlers::updateCourse(const nlohmann::json& arguments) {
    return editCourse(arguments, false);
}

std::string MCPHandlers::editCourse(const nlohmann::json& arguments, bool creating) {
    auto payload = database_.loadForAutomation();

    std::optional<size_t> index;
    if (creating) {
        std::string curSemId = resolveSemester(std::nullopt, payload).id;
        std::string reqName = (arguments.contains("name") && arguments.at("name").is_string())
                                  ? arguments.at("name").get<std::string>()
                                  : "";
        std::vector<size_t> matches;
        for (size_t i = 0; i < payload.courses.size(); ++i) {
            if (payload.courses[i].name == reqName && equalsIgnoreCase(payload.courses[i].semesterId, curSemId)) {
                matches.push_back(i);
            }
        }
        if (matches.size() > 1) throw MCPError("同名课程不唯一，请使用 update_course 和 course_id。");
        if (!matches.empty()) index = matches.front();
    } else {
        std::string query = (arguments.contains("course_id") && arguments.at("course_id").is_string())
                                ? arguments.at("course_id").get<std::string>()
                                : ((arguments.contains("name") && arguments.at("name").is_string())
                                       ? arguments.at("name").get<std::string>()
                                       : "");
        index = uniqueIndex(payload.courses, query,
                            [](const Course& c) { return c.id; },
                            [](const Course& c) { return c.name; });
    }

    const Semester& semester = resolveSemester(
        index ? std::optional<std::string>(payload.courses[*index].semesterId) : std::nullopt, payload);

    Course course;
    if (index) {
        course = payload.courses[*index];
    } else {
        course.semesterId = semester.id;
    }

    const char* nameKey = creating ? "name" : "new_name";
    if (arguments.contains(nameKey) && arguments.at(nameKey).is_string()) {
        course.name = trimAscii(arguments.at(nameKey).get<std::string>());
    }
    if (course.name.empty()) throw MCPError("课程名称不能为空。");

    course.notes = nullableStringField("notes", arguments, course.notes);
    if (arguments.contains("credit")) {
        const auto& cred = arguments.at("credit");
        if (cred.is_null()) {
            course.credit = std::nullopt;
        } else if (!cred.is_boolean() && cred.is_number() && cred.get<double>() >= 0.0) {
            course.credit = cred.get<double>();
        } else {
            throw MCPError("学分必须是非负数字或 null。");
        }
    }
    if (arguments.contains("color") && arguments.at("color").is_string()) {
        course.color = resolveColorHex(arguments.at("color").get<std::string>());
    }

    if (arguments.contains("schedules") && arguments.at("schedules").is_array()) {
        const auto& rows = arguments.at("schedules");
        if (rows.size() > 100) throw MCPError("一门课最多提交 100 个时段。");
        std::vector<CourseSchedule> schedules;
        std::set<std::string> ids;
        for (const auto& row : rows) {
            std::optional<CourseSchedule> prior;
            if (row.contains("schedule_id") && row.at("schedule_id").is_string()) {
                std::string sid = row.at("schedule_id").get<std::string>();
                for (const auto& existing : course.schedules) {
                    if (equalsIgnoreCase(existing.id, sid)) { prior = existing; break; }
                }
                if (!prior) throw MCPError("时段 UUID 不属于这门课。");
            }
            auto sched = buildCourseScheduleDraft(prior, row, course.id, semester);
            std::string lowerId = toLowerAscii(sched.id);
            if (!ids.insert(lowerId).second) throw MCPError("不能重复提交同一时段 UUID。");
            schedules.push_back(std::move(sched));
        }

        if (creating && index) {
            for (const auto& existing : course.schedules) {
                if (ids.count(toLowerAscii(existing.id)) > 0) {
                    throw MCPError("追加时段不能重复现有 schedule_id；请使用 update_course。");
                }
            }
            course.schedules.insert(course.schedules.end(),
                                    std::make_move_iterator(schedules.begin()),
                                    std::make_move_iterator(schedules.end()));
        } else {
            for (const auto& existing : course.schedules) {
                if (ids.count(toLowerAscii(existing.id)) == 0) {
                    removeScheduleData(existing.id, payload);
                }
            }
            course.schedules = std::move(schedules);
        }
    } else if (creating) {
        course.schedules.push_back(buildCourseScheduleDraft(std::nullopt, arguments, course.id, semester));
    } else {
        static const std::vector<const char*> kSchedFields = {
            "day_of_week", "start_section", "end_section", "time_mode",
            "custom_start_time", "custom_end_time", "start_week", "end_week",
            "week_pattern", "custom_weeks", "teacher", "classroom"
        };
        bool anySchedField = std::any_of(kSchedFields.begin(), kSchedFields.end(),
                                         [&](const char* f) { return arguments.contains(f); });
        if (anySchedField) {
            if (arguments.contains("schedule_id") && arguments.at("schedule_id").is_string()) {
                std::string sid = arguments.at("schedule_id").get<std::string>();
                bool found = false;
                for (auto& sched : course.schedules) {
                    if (equalsIgnoreCase(sched.id, sid)) {
                        sched = buildCourseScheduleDraft(sched, arguments, course.id, semester);
                        found = true;
                        break;
                    }
                }
                if (!found) throw MCPError("未找到此课程的时段 UUID。");
            } else {
                bool hasTemporal = std::any_of(kSchedFields.begin(), kSchedFields.end(), [&](const char* f) {
                    return std::string(f) != "teacher" && std::string(f) != "classroom" && arguments.contains(f);
                });
                if (course.schedules.size() != 1 && hasTemporal) {
                    throw MCPError("多个时段时，必须指定 schedule_id 或完整 schedules。");
                }
                for (auto& sched : course.schedules) {
                    sched = buildCourseScheduleDraft(sched, arguments, course.id, semester);
                }
            }
        }
    }

    if (arguments.contains("teacher") && !arguments.contains("schedule_id")) {
        course.teacher = nullableStringField("teacher", arguments, course.teacher);
    }

    if (index) {
        payload.courses[*index] = course;
    } else {
        payload.courses.push_back(course);
    }
    saveAndNotify(payload);

    std::vector<std::string> schedIds;
    for (const auto& s : course.schedules) schedIds.push_back(s.id);

    return nlohmann::json({
        {"course_id", course.id},
        {"name", course.name},
        {"message", "已成功更新课程"},
        {"schedule_ids", schedIds},
        {"updated", true},
    }).dump();
}

std::string MCPHandlers::deleteCourse(const nlohmann::json& arguments) {
    auto payload = database_.loadForAutomation();
    std::string query;
    for (const char* k : {"course_id", "name", "id"}) {
        if (arguments.contains(k) && arguments.at(k).is_string()) {
            query = arguments.at(k).get<std::string>();
            break;
        }
    }
    size_t idx = uniqueIndex(payload.courses, query,
                             [](const Course& c) { return c.id; },
                             [](const Course& c) { return c.name; });
    Course course = payload.courses[idx];
    EditingScope scope = parseEditingScope(arguments);

    if (scope == EditingScope::All && arguments.contains("schedule_id") && arguments.at("schedule_id").is_string()) {
        std::string sid = arguments.at("schedule_id").get<std::string>();
        auto it = std::find_if(course.schedules.begin(), course.schedules.end(),
                               [&](const CourseSchedule& s) { return equalsIgnoreCase(s.id, sid); });
        if (it == course.schedules.end()) throw MCPError("时段不属于此课程。");
        std::string removedId = it->id;
        course.schedules.erase(it);
        removeScheduleData(removedId, payload);
        payload.courses[idx] = course;
    } else if (scope == EditingScope::All) {
        for (const auto& slot : course.schedules) removeScheduleData(slot.id, payload);
        payload.courses.erase(payload.courses.begin() + static_cast<ptrdiff_t>(idx));
        payload.tombstones.push_back({course.id, "course"});
    } else {
        const Semester& semester = resolveSemester(course.semesterId, payload);
        WeekCalculator calc(semester.timeZone);
        std::string date;
        if (arguments.contains("occurrence_date") && arguments.at("occurrence_date").is_string()) {
            date = arguments.at("occurrence_date").get<std::string>();
        } else if (arguments.contains("date") && arguments.at("date").is_string()) {
            date = arguments.at("date").get<std::string>();
        } else {
            date = localDateString(std::chrono::system_clock::now(), semester.timeZone);
        }
        validateDateIso(date);

        int week = (arguments.contains("week") && arguments.at("week").is_number_integer())
                       ? arguments.at("week").get<int>()
                       : calc.weekIndex(date, semester.startDate).value_or(0);
        if (week < 1 || week > semester.totalWeeks) throw MCPError("周次超出学期。");

        std::optional<std::string> requested;
        if (arguments.contains("schedule_id") && arguments.at("schedule_id").is_string()) {
            requested = arguments.at("schedule_id").get<std::string>();
            bool belongs = std::any_of(course.schedules.begin(), course.schedules.end(),
                                       [&](const CourseSchedule& s) { return equalsIgnoreCase(s.id, *requested); });
            if (!belongs) throw MCPError("时段不属于此课程。");
        }

        std::vector<CourseSchedule> remaining;
        int affected = 0;
        for (auto slot : course.schedules) {
            bool matches = !requested || equalsIgnoreCase(slot.id, *requested);
            if (scope == EditingScope::ThisOnly) {
                if (matches &&
                    calc.dateString(week, slot.dayOfWeek, semester.startDate) == date &&
                    slot.weekPattern.isActive(week, semester.totalWeeks)) {
                    ++affected;
                    for (const auto& ex : payload.exceptions) {
                        if (equalsIgnoreCase(ex.scheduleId, slot.id) && ex.originalDate == date) {
                            payload.tombstones.push_back({ex.id, "exception"});
                        }
                    }
                    payload.exceptions.erase(
                        std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                                       [&](const ScheduleException& ex) {
                                           return equalsIgnoreCase(ex.scheduleId, slot.id) && ex.originalDate == date;
                                       }),
                        payload.exceptions.end());
                    ScheduleException ex;
                    ex.scheduleId = slot.id;
                    ex.originalDate = date;
                    ex.exceptionType = ScheduleException::ExceptionType::Cancel;
                    ex.reason = "单次删除";
                    payload.exceptions.push_back(std::move(ex));
                }
                remaining.push_back(std::move(slot));
            } else if (matches) {
                ++affected;
                std::vector<int> prior;
                for (int w = 1; w < week; ++w) {
                    if (slot.weekPattern.isActive(w, semester.totalWeeks)) prior.push_back(w);
                }
                if (prior.empty()) {
                    removeScheduleData(slot.id, payload);
                } else {
                    slot.weekPattern = WeekPattern::custom(prior);
                    remaining.push_back(slot);
                    std::string cutoff = calc.dateString(week, slot.dayOfWeek, semester.startDate);
                    for (const auto& ex : payload.exceptions) {
                        if (equalsIgnoreCase(ex.scheduleId, slot.id) && ex.originalDate >= cutoff) {
                            payload.tombstones.push_back({ex.id, "exception"});
                        }
                    }
                    payload.exceptions.erase(
                        std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                                       [&](const ScheduleException& ex) {
                                           return equalsIgnoreCase(ex.scheduleId, slot.id) && ex.originalDate >= cutoff;
                                       }),
                        payload.exceptions.end());
                }
            } else {
                remaining.push_back(std::move(slot));
            }
        }
        if (affected == 0) throw MCPError("所选日期没有匹配的有效课时。");
        course.schedules = std::move(remaining);
        payload.courses[idx] = course;
    }

    saveAndNotify(payload);
    std::string scopeStr = scope == EditingScope::ThisOnly
                               ? "thisOnly"
                               : (scope == EditingScope::ThisAndFuture ? "thisAndFuture" : "all");
    return nlohmann::json({
        {"course_id", course.id},
        {"scope", scopeStr},
        {"deleted", true},
        {"message", "已删除课程安排"},
    }).dump();
}

std::string MCPHandlers::manageCourseSchedule(const nlohmann::json& arguments) {
    auto payload = database_.loadForAutomation();
    std::string query = (arguments.contains("course_id") && arguments.at("course_id").is_string())
                            ? arguments.at("course_id").get<std::string>()
                            : ((arguments.contains("name") && arguments.at("name").is_string())
                                   ? arguments.at("name").get<std::string>()
                                   : "");
    size_t index = uniqueIndex(payload.courses, query,
                               [](const Course& c) { return c.id; },
                               [](const Course& c) { return c.name; });
    Course course = payload.courses[index];
    const Semester& semester = resolveSemester(course.semesterId, payload);
    if (!arguments.contains("action") || !arguments.at("action").is_string()) throw MCPError("缺少 action。");
    std::string action = arguments.at("action").get<std::string>();

    if (action == "add") {
        auto added = buildCourseScheduleDraft(std::nullopt, arguments, course.id, semester);
        course.schedules.push_back(added);
        payload.courses[index] = course;
        saveAndNotify(payload);
        return nlohmann::json({{"course_id", course.id}, {"schedule_id", added.id}}).dump();
    }

    if (!arguments.contains("schedule_id") || !arguments.at("schedule_id").is_string()) {
        throw MCPError("必须提供此课程的 schedule_id。");
    }
    std::string sid = arguments.at("schedule_id").get<std::string>();
    int slotIdx = -1;
    for (int i = 0; i < static_cast<int>(course.schedules.size()); ++i) {
        if (equalsIgnoreCase(course.schedules[static_cast<size_t>(i)].id, sid)) {
            slotIdx = i;
            break;
        }
    }
    if (slotIdx < 0) throw MCPError("必须提供此课程的 schedule_id。");
    CourseSchedule original = course.schedules[static_cast<size_t>(slotIdx)];

    if (action == "update") {
        course.schedules[static_cast<size_t>(slotIdx)] = buildCourseScheduleDraft(original, arguments, course.id, semester);
    } else if (action == "delete") {
        course.schedules.erase(course.schedules.begin() + slotIdx);
        removeScheduleData(original.id, payload);
    } else if (action == "restore" || action == "cancel" || action == "reschedule") {
        EditingScope scope = parseEditingScope(arguments, EditingScope::ThisOnly);
        std::string occurrence = semester.startDate;
        int week = 1;
        if (scope != EditingScope::All || action == "restore") {
            occurrence = (arguments.contains("occurrence_date") && arguments.at("occurrence_date").is_string())
                             ? arguments.at("occurrence_date").get<std::string>()
                             : "";
            validateDateIso(occurrence);
            WeekCalculator calc(semester.timeZone);
            week = calc.weekIndex(occurrence, semester.startDate).value_or(0);
            if (week < 1 || week > semester.totalWeeks ||
                calc.dateString(week, original.dayOfWeek, semester.startDate) != occurrence ||
                !original.weekPattern.isActive(week, semester.totalWeeks)) {
                throw MCPError("该日期不是所选时段的有效课时。");
            }
        }

        if (action == "restore") {
            for (const auto& ex : payload.exceptions) {
                if (equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate == occurrence) {
                    payload.tombstones.push_back({ex.id, "exception"});
                }
            }
            payload.exceptions.erase(
                std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                               [&](const ScheduleException& ex) {
                                   return equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate == occurrence;
                               }),
                payload.exceptions.end());
        } else if (scope == EditingScope::ThisOnly) {
            for (const auto& ex : payload.exceptions) {
                if (equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate == occurrence) {
                    payload.tombstones.push_back({ex.id, "exception"});
                }
            }
            payload.exceptions.erase(
                std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                               [&](const ScheduleException& ex) {
                                   return equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate == occurrence;
                               }),
                payload.exceptions.end());
            if (action == "cancel") {
                ScheduleException ex;
                ex.scheduleId = original.id;
                ex.originalDate = occurrence;
                ex.exceptionType = ScheduleException::ExceptionType::Cancel;
                ex.reason = (arguments.contains("reason") && arguments.at("reason").is_string())
                                ? arguments.at("reason").get<std::string>()
                                : "单次停课";
                payload.exceptions.push_back(std::move(ex));
            } else {
                if (arguments.contains("custom_start_time") || arguments.contains("custom_end_time") || arguments.contains("time_mode")) {
                    throw MCPError("单次调课使用节次；自定义时间请修改时段或拆分后续规则。");
                }
                auto draft = buildCourseScheduleDraft(original, arguments, course.id, semester);
                WeekCalculator calc(semester.timeZone);
                std::string target = (arguments.contains("target_date") && arguments.at("target_date").is_string())
                                         ? arguments.at("target_date").get<std::string>()
                                         : calc.dateString(week, draft.dayOfWeek, semester.startDate);
                validateDateIso(target);
                auto targetDays = parseIsoDate(target);
                int day = targetDays ? isoDayOfWeek(*targetDays) : draft.dayOfWeek;
                bool isRoomOnly = (target == occurrence &&
                                   draft.startSection == original.startSection &&
                                   draft.endSection == original.endSection);

                ScheduleException ex;
                ex.scheduleId = original.id;
                ex.originalDate = occurrence;
                ex.exceptionType = isRoomOnly ? ScheduleException::ExceptionType::RoomChange
                                              : ScheduleException::ExceptionType::Reschedule;
                if (!isRoomOnly) ex.targetDate = target;
                ex.targetDayOfWeek = day;
                ex.targetStartSection = draft.startSection;
                ex.targetEndSection = draft.endSection;
                ex.targetClassroom = arguments.contains("classroom")
                                         ? std::optional<std::string>(draft.classroom.value_or(""))
                                         : draft.classroom;
                ex.reason = (arguments.contains("reason") && arguments.at("reason").is_string())
                                ? arguments.at("reason").get<std::string>()
                                : "单次调课";
                payload.exceptions.push_back(std::move(ex));
            }
        } else {
            std::vector<int> prior;
            std::vector<int> future;
            for (int w = 1; w <= semester.totalWeeks; ++w) {
                if (!original.weekPattern.isActive(w, semester.totalWeeks)) continue;
                if (scope == EditingScope::All || w >= week) future.push_back(w);
                else prior.push_back(w);
            }
            if (future.empty()) throw MCPError("所选范围没有有效课时。");

            if (prior.empty()) {
                course.schedules.erase(course.schedules.begin() + slotIdx);
                removeScheduleData(original.id, payload);
            } else {
                course.schedules[static_cast<size_t>(slotIdx)].weekPattern = WeekPattern::custom(prior);
                for (const auto& ex : payload.exceptions) {
                    if (equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate >= occurrence) {
                        payload.tombstones.push_back({ex.id, "exception"});
                    }
                }
                payload.exceptions.erase(
                    std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                                   [&](const ScheduleException& ex) {
                                       return equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate >= occurrence;
                                   }),
                    payload.exceptions.end());
            }

            if (action == "reschedule") {
                auto draft = buildCourseScheduleDraft(original, arguments, course.id, semester);
                draft.id = prior.empty() ? original.id : generateUuid();
                draft.weekPattern = WeekPattern::custom(future);
                course.schedules.push_back(draft);
                payload.tombstones.erase(
                    std::remove_if(payload.tombstones.begin(), payload.tombstones.end(),
                                   [&](const SyncTombstone& t) {
                                       return equalsIgnoreCase(t.entityId, draft.id) &&
                                              (t.entityType == "schedule" || t.entityType == "courseSchedule");
                                   }),
                    payload.tombstones.end());
            }
        }
    } else {
        throw MCPError("action 必须为 add/update/delete/reschedule/cancel/restore。");
    }

    payload.courses[index] = course;
    saveAndNotify(payload);

    std::vector<std::string> schedIds;
    for (const auto& s : course.schedules) schedIds.push_back(s.id);
    return nlohmann::json({{"course_id", course.id}, {"schedule_ids", schedIds}, {"action", action}}).dump();
}

} // namespace classflow::mcp
