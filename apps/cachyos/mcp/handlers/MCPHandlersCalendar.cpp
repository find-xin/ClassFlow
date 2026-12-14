#include "mcp/handlers/MCPHandlers.h"
#include "mcp/handlers/MCPHandlerHelpers.h"

namespace classflow::mcp {

std::string MCPHandlers::addCalendarEvent(const nlohmann::json& arguments) {
    return editCalendar(arguments, true, false);
}

std::string MCPHandlers::updateCalendarEvent(const nlohmann::json& arguments) {
    return editCalendar(arguments, false, false);
}

std::string MCPHandlers::deleteCalendarEvent(const nlohmann::json& arguments) {
    return editCalendar(arguments, false, true);
}

std::string MCPHandlers::editCalendar(const nlohmann::json& arguments, bool creating, bool deleting) {
    auto payload = database_.loadForAutomation();
    if (creating) {
        auto ev = buildCalendarDraft(std::nullopt, arguments, payload);
        payload.calendarEvents.push_back(ev);
        saveAndNotify(payload);
        return nlohmann::json({{"event_id", ev.id}, {"title", ev.title}, {"created", true}}).dump();
    }

    std::string query = (arguments.contains("event_id") && arguments.at("event_id").is_string())
                            ? arguments.at("event_id").get<std::string>()
                            : ((arguments.contains("title") && arguments.at("title").is_string())
                                   ? arguments.at("title").get<std::string>()
                                   : "");
    size_t idx = uniqueIndex(payload.calendarEvents, query,
                             [](const CalendarEvent& e) { return e.id; },
                             [](const CalendarEvent& e) { return e.title; });
    CalendarEvent original = payload.calendarEvents[idx];
    EditingScope scope = parseEditingScope(arguments);
    const Semester& semester = resolveSemester(original.semesterId, payload);

    if (scope == EditingScope::All || original.frequency.value_or("none") == "none") {
        if (deleting) {
            payload.calendarEvents.erase(payload.calendarEvents.begin() + static_cast<ptrdiff_t>(idx));
            removeEventExceptions(original.id, payload);
            payload.tombstones.push_back({original.id, "calendarEvent"});
        } else {
            payload.calendarEvents[idx] = buildCalendarDraft(original, arguments, payload);
        }
        saveAndNotify(payload);
        return nlohmann::json({
            {"event_id", original.id},
            {"scope", "all"},
            {"deleted", deleting},
            {"message", deleting ? "已删除日程" : "已更新日程"},
        }).dump();
    }

    if (!arguments.contains("occurrence_date") || !arguments.at("occurrence_date").is_string()) {
        throw MCPError("单次或后续范围必须提供 occurrence_date。");
    }
    std::string occDate = arguments.at("occurrence_date").get<std::string>();
    validateDateIso(occDate);

    CalendarEventProjector projector(semester.timeZone);
    auto dates = projector.occurrenceDates(original, semester, occDate, true);
    if (dates.empty() || dates.back() != occDate) {
        throw MCPError("该日期不是此日程的有效发生日期。");
    }

    std::string newId;
    if (scope == EditingScope::ThisOnly) {
        payload.calendarEvents[idx].excludedDates.push_back(occDate);
        payload.calendarEvents[idx].normalizeExcludedDates();
    } else {
        if (occDate == dates.front()) {
            payload.calendarEvents.erase(payload.calendarEvents.begin() + static_cast<ptrdiff_t>(idx));
            removeEventExceptions(original.id, payload);
            payload.tombstones.push_back({original.id, "calendarEvent"});
        } else {
            auto occDays = parseIsoDate(occDate);
            std::string prev = occDays ? formatIsoDate(addDays(*occDays, -1)) : occDate;
            payload.calendarEvents[idx].endDate = prev;
            payload.calendarEvents[idx].endRepeatType = "untilDate";
            payload.calendarEvents[idx].endRepeatUntil = prev;
            for (const auto& ex : payload.exceptions) {
                if (equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate >= occDate) {
                    payload.tombstones.push_back({ex.id, "exception"});
                }
            }
            payload.exceptions.erase(
                std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                               [&](const ScheduleException& ex) {
                                   return equalsIgnoreCase(ex.scheduleId, original.id) && ex.originalDate >= occDate;
                               }),
                payload.exceptions.end());
        }
    }

    if (!deleting) {
        CalendarEvent successor = original;
        successor.id = generateUuid();
        successor.startDate = occDate;
        successor.startTime = occDate + "T" + clockFromIsoOrHHMM(original.startTime, "09:00") + ":00";
        successor.endTime = occDate + "T" + clockFromIsoOrHHMM(original.endTime, "10:00") + ":00";
        if (scope == EditingScope::ThisOnly) {
            successor.excludedDates.clear();
            successor.frequency = "none";
            successor.endDate = occDate;
            successor.customDaysOfWeek = std::nullopt;
            successor.customWeeks = std::nullopt;
            successor.endRepeatType = "never";
        } else if (original.endRepeatType.value_or("never") == "count") {
            successor.endRepeatCount = std::max(1, original.endRepeatCount.value_or(1) - static_cast<int>(dates.size()) + 1);
        }
        successor = buildCalendarDraft(successor, arguments, payload);
        newId = successor.id;
        payload.calendarEvents.push_back(std::move(successor));
    }

    saveAndNotify(payload);
    std::string scopeStr = scope == EditingScope::ThisOnly ? "thisOnly" : "thisAndFuture";
    return nlohmann::json({
        {"event_id", original.id},
        {"new_event_id", newId},
        {"scope", scopeStr},
        {"deleted", deleting},
    }).dump();
}

std::string MCPHandlers::importCalendarEvents(const nlohmann::json& arguments) {
    if (!arguments.is_object() ||
        !arguments.contains("batch_id") || !arguments.at("batch_id").is_string() ||
        trimAscii(arguments.at("batch_id").get<std::string>()).empty() ||
        arguments.at("batch_id").get<std::string>().size() > 200 ||
        !arguments.contains("events") || !arguments.at("events").is_array() ||
        arguments.at("events").empty() || arguments.at("events").size() > 2000) {
        throw MCPError("请提供 batch_id 和 1–2000 条 events；重试时保持批次 ID 和内容不变。");
    }
    for (auto& [k, _] : arguments.items()) {
        if (k != "batch_id" && k != "events" && k != "dry_run") {
            throw MCPError("未知参数，或 dry_run 不是布尔值。");
        }
    }
    if (arguments.contains("dry_run") && !arguments.at("dry_run").is_boolean()) {
        throw MCPError("未知参数，或 dry_run 不是布尔值。");
    }

    std::string batchId = arguments.at("batch_id").get<std::string>();
    const auto& rows = arguments.at("events");
    bool dryRun = arguments.contains("dry_run") ? arguments.at("dry_run").get<bool>() : false;

    std::string canonical = rows.dump();
    if (canonical.size() > 4 * 1024 * 1024) {
        throw MCPError("批次超过 4 MiB，请拆分后导入。");
    }
    std::string digest = sha256Hex(canonical);

    auto payload = database_.loadForAutomation();
    if (payload.calendarImportReceipts) {
        auto it = payload.calendarImportReceipts->find(batchId);
        if (it != payload.calendarImportReceipts->end()) {
            if (it->second.digest != digest) {
                throw MCPError("该 batch_id 已用于不同内容，请为新内容使用新的批次 ID。");
            }
            auto res = nlohmann::json::parse(it->second.result);
            res["replayed"] = true;
            res["dry_run"] = dryRun;
            return res.dump();
        }
    }

    std::optional<std::string> semId;
    for (const auto& s : payload.semesters) {
        if (s.isCurrent) { semId = s.id; break; }
    }
    if (!semId && !payload.semesters.empty()) semId = payload.semesters.front().id;
    std::string calendarId = generateUuid();

    static const std::set<std::string> kStrFields = {
        "title", "date", "start_time", "end_time", "end_date", "location", "notes", "color", "frequency"
    };

    std::vector<CalendarEvent> candidates;
    candidates.reserve(rows.size());
    for (size_t i = 0; i < rows.size(); ++i) {
        const auto& row = rows[i];
        try {
            if (!row.is_object()) throw MCPError("未知字段或字段类型不正确。");
            for (auto& [k, v] : row.items()) {
                if (k == "is_all_day") {
                    if (!v.is_boolean()) throw MCPError("未知字段或字段类型不正确。");
                } else if (kStrFields.count(k) > 0) {
                    if (!v.is_string()) throw MCPError("未知字段或字段类型不正确。");
                } else {
                    throw MCPError("未知字段或字段类型不正确。");
                }
            }
            if (!row.contains("title") || !row.contains("date") ||
                !row.contains("start_time") || !row.contains("end_time")) {
                throw MCPError("必须提供 title、date、start_time 和 end_time。");
            }
            std::string rawTitle = trimAscii(row.at("title").get<std::string>());
            if (rawTitle.empty()) throw MCPError("必须提供 title、date、start_time 和 end_time。");
            std::string date = row.at("date").get<std::string>();
            std::string start = row.at("start_time").get<std::string>();
            std::string end = row.at("end_time").get<std::string>();
            std::string endDate = row.contains("end_date") ? row.at("end_date").get<std::string>() : date;

            validateDateIso(date);
            validateDateIso(endDate);
            validateTimeHHMM(start);
            validateTimeHHMM(end);

            bool allDay = row.contains("is_all_day") ? row.at("is_all_day").get<bool>() : false;
            std::string startStamp = date + "T" + start + ":00";
            std::string endStamp = endDate + "T" + end + ":00";
            if (endDate < date || (!allDay && endStamp <= startStamp)) {
                throw MCPError("结束时间必须晚于开始时间。");
            }
            if (row.contains("frequency") && row.at("frequency").get<std::string>() != "none") {
                throw MCPError("请先将重复日程展开为独立日期，不能静默丢弃重复规则。");
            }
            std::string color = "#FF5A5F";
            if (row.contains("color")) {
                color = row.at("color").get<std::string>();
                if (color.size() != 7 || color[0] != '#' ||
                    !std::all_of(color.begin() + 1, color.end(), [](unsigned char c) { return std::isxdigit(c) != 0; })) {
                    throw MCPError("颜色必须为 #RRGGBB。");
                }
            }

            CalendarEvent ev;
            ev.calendarId = calendarId;
            ev.semesterId = semId;
            ev.title = rawTitle;
            ev.startTime = startStamp;
            ev.endTime = endStamp;
            ev.isAllDay = allDay;
            if (row.contains("location")) ev.location = row.at("location").get<std::string>();
            if (row.contains("notes")) ev.description = row.at("notes").get<std::string>();
            ev.color = color;
            ev.frequency = "none";
            ev.startDate = date;
            ev.endDate = endDate;
            candidates.push_back(std::move(ev));
        } catch (const std::exception& e) {
            throw MCPError("第 " + std::to_string(i + 1) + " 条日程无效：" + e.what() + " 整批尚未写入。");
        }
    }

    auto identity = [](const CalendarEvent& ev) -> std::string {
        return nlohmann::json({
            trimAscii(ev.title),
            ev.startTime,
            ev.endTime,
            ev.isAllDay ? "all-day" : "timed",
            ev.location.value_or(""),
            ev.frequency.value_or("none"),
            ev.recurrenceRule.value_or(""),
        }).dump();
    };

    std::set<std::string> seen;
    for (const auto& existing : payload.calendarEvents) {
        seen.insert(identity(existing));
    }
    std::vector<CalendarEvent> inserted;
    for (const auto& cand : candidates) {
        if (seen.insert(identity(cand)).second) {
            inserted.push_back(cand);
        }
    }

    std::string resultStr = nlohmann::json({
        {"batch_id", batchId},
        {"requested", rows.size()},
        {"inserted", inserted.size()},
        {"skipped_duplicates", rows.size() - inserted.size()},
        {"total_after", payload.calendarEvents.size() + inserted.size()},
        {"dry_run", dryRun},
        {"replayed", false},
    }).dump();

    if (!dryRun) {
        payload.calendarEvents.insert(payload.calendarEvents.end(),
                                      std::make_move_iterator(inserted.begin()),
                                      std::make_move_iterator(inserted.end()));
        if (!payload.calendarImportReceipts) payload.calendarImportReceipts.emplace();
        (*payload.calendarImportReceipts)[batchId] = CalendarImportReceipt{digest, resultStr};
        saveAndNotify(payload);
    }
    return resultStr;
}

std::string MCPHandlers::previewCalendarCancellationCleanup(const nlohmann::json& arguments) {
    auto before = database_.loadForAutomation();
    bool remove = arguments.contains("remove_redundant") ? arguments.at("remove_redundant").get<bool>() : true;

    std::set<std::string> courseSchedIds;
    for (const auto& c : before.courses) {
        for (const auto& s : c.schedules) courseSchedIds.insert(s.id);
    }

    auto plan = CalendarCancellationCleanup::preview(
        before.calendarEvents, before.exceptions, courseSchedIds, std::nullopt, remove);

    std::string token = generateUuid();
    {
        std::lock_guard<std::mutex> lock(*previewMu_);
        *pendingPreview_ = PendingPreview{
            token,
            std::chrono::steady_clock::now() + std::chrono::seconds(600),
            plan,
        };
    }

    std::map<std::string, std::set<std::string>> prevExclusions;
    for (const auto& ev : before.calendarEvents) {
        prevExclusions[toLowerAscii(ev.id)] = std::set<std::string>(ev.excludedDates.begin(), ev.excludedDates.end());
    }
    std::map<std::string, std::vector<std::string>> removedDatesByEvent;
    for (const auto& r : plan.removed) {
        removedDatesByEvent[toLowerAscii(r.scheduleId)].push_back(r.originalDate);
    }

    nlohmann::json seriesJson = nlohmann::json::array();
    for (const auto& ev : plan.affectedSeries()) {
        std::string lowerId = toLowerAscii(ev.id);
        std::set<std::string> dates;
        const auto& prev = prevExclusions[lowerId];
        for (const auto& d : ev.excludedDates) {
            if (prev.count(d) == 0) dates.insert(d);
        }
        for (const auto& d : removedDatesByEvent[lowerId]) {
            dates.insert(d);
        }
        seriesJson.push_back({
            {"event_id", ev.id},
            {"title", ev.title},
            {"dates", std::vector<std::string>(dates.begin(), dates.end())},
        });
    }

    return nlohmann::json({
        {"preview_token", token},
        {"expires_in_seconds", 600},
        {"series", seriesJson},
        {"migrated_dates", plan.migratedDates},
        {"removed_records", plan.removed.size()},
        {"duplicate_records", plan.duplicateRecords},
        {"skipped_records", plan.skippedRecords},
        {"skip_policy", "保留课程、非重复或无归属、日期无效及存在冲突的取消记录。"},
    }).dump();
}

std::string MCPHandlers::applyCalendarCancellationCleanup(const nlohmann::json& arguments) {
    bool confirmed = arguments.contains("confirmed") && arguments.at("confirmed").is_boolean() &&
                     arguments.at("confirmed").get<bool>();
    std::string token = (arguments.contains("preview_token") && arguments.at("preview_token").is_string())
                            ? arguments.at("preview_token").get<std::string>()
                            : "";

    std::optional<PendingPreview> pending;
    {
        std::lock_guard<std::mutex> lock(*previewMu_);
        if (!confirmed || !pendingPreview_->has_value() ||
            (*pendingPreview_)->token != token ||
            std::chrono::steady_clock::now() >= (*pendingPreview_)->deadline) {
            throw MCPError("需要用户确认及有效预览；请重新预览。");
        }
        pending = std::move(*pendingPreview_);
        pendingPreview_->reset();
    }

    if (pending->plan.migratedDates > 0 || !pending->plan.removed.empty()) {
        if (database_.isInMemoryWorkspace()) {
            auto p = database_.loadForAutomation();
            p.calendarEvents = pending->plan.events;
            p.exceptions = pending->plan.exceptions;
            for (const auto& r : pending->plan.removed) {
                p.tombstones.push_back({r.id, "exception"});
            }
            saveAndNotify(p);
        } else {
            (void)database_.applyCalendarCancellationCleanup(pending->plan);
            if (hooks_.onDatabaseChanged) {
                hooks_.onDatabaseChanged(database_.loadForAutomation());
            }
        }
    }

    return nlohmann::json({
        {"applied", true},
        {"migrated_dates", pending->plan.migratedDates},
        {"removed_records", pending->plan.removed.size()},
    }).dump();
}

} // namespace classflow::mcp
