#include "mcp/handlers/MCPHandlers.h"
#include "mcp/handlers/MCPHandlerHelpers.h"

namespace classflow::mcp {

std::string MCPHandlers::batchEditItems(const nlohmann::json& arguments) {
    if (!arguments.contains("batch_id") || !arguments.at("batch_id").is_string() ||
        trimAscii(arguments.at("batch_id").get<std::string>()).empty() ||
        arguments.at("batch_id").get<std::string>().size() > 200) {
        throw MCPError("需提供非空 batch_id（最多200字节）。");
    }
    std::string batchId = arguments.at("batch_id").get<std::string>();
    bool hasSelection = arguments.contains("selection") && arguments.at("selection").is_object();
    bool hasOperations = arguments.contains("operations") && arguments.at("operations").is_array();
    if (hasSelection == hasOperations) {
        throw MCPError("operations 与 selection 必须且只能提供一项。");
    }
    if (hasOperations) {
        const auto& ops = arguments.at("operations");
        if (ops.empty() || ops.size() > 1000) throw MCPError("operations 每批支持 1–1000 项。");
        if (arguments.contains("action") || arguments.contains("changes")) {
            throw MCPError("action/changes 仅用于 selection 模式。");
        }
    }

    nlohmann::json canonical = nlohmann::json::object();
    for (auto& [k, v] : arguments.items()) {
        if (k != "batch_id" && k != "dry_run" && k != "result_mode") {
            canonical[k] = v;
        }
    }
    std::string canonicalDump = canonical.dump();
    if (canonicalDump.size() > 8 * 1024 * 1024) {
        throw MCPError("请求超过8 MiB，请缩小批次。");
    }
    std::string digest = sha256Hex(canonicalDump);

    auto payload = database_.loadForAutomation();
    std::string receiptKey = "editing:" + batchId;
    if (payload.calendarImportReceipts) {
        auto it = payload.calendarImportReceipts->find(receiptKey);
        if (it != payload.calendarImportReceipts->end()) {
            std::string legacyDigest = hasOperations ? sha256Hex(arguments.at("operations").dump()) : "";
            if (it->second.digest != digest && (legacyDigest.empty() || it->second.digest != legacyDigest)) {
                throw MCPError("batch_id 已用于不同内容。");
            }
            return it->second.result;
        }
    }

    auto staging = LocalDatabase::makeInMemoryWorkspace(payload);
    MCPHandlers stagingHandlers(staging, false);
    bool dryRun = arguments.contains("dry_run") && arguments.at("dry_run").is_boolean() && arguments.at("dry_run").get<bool>();
    size_t opCount = hasOperations ? arguments.at("operations").size() : 0;
    bool full = (arguments.contains("result_mode") && arguments.at("result_mode").is_string() &&
                 arguments.at("result_mode").get<std::string>() == "full") ||
                (!arguments.contains("result_mode") && !hasSelection && opCount <= 100);

    size_t count = 0;
    std::vector<std::string> results;
    std::vector<std::string> sampleIds;

    if (hasSelection) {
        const auto& selection = arguments.at("selection");
        auto ids = selectedIds(selection, payload);
        count = ids.size();
        for (size_t i = 0; i < std::min<size_t>(20, ids.size()); ++i) sampleIds.push_back(ids[i]);
        std::string kind = selection.at("kind").get<std::string>();

        if (!arguments.contains("action") || !arguments.at("action").is_string()) {
            throw MCPError("selection 模式须指定 action=delete/update/complete。");
        }
        std::string action = arguments.at("action").get<std::string>();
        if (action != "delete" && action != "update" && action != "complete") {
            throw MCPError("selection 模式须指定 action=delete/update/complete。");
        }
        nlohmann::json changes = (arguments.contains("changes") && arguments.at("changes").is_object())
                                     ? arguments.at("changes")
                                     : nlohmann::json::object();

        static const std::set<std::string> kForbidden = {
            "event_id", "task_id", "title", "name", "scope", "occurrence_date", "schedule_id", "id"
        };
        for (auto& [k, _] : changes.items()) {
            if (kForbidden.count(k) > 0 || (kind != "tasks" && k == "course_id")) {
                throw MCPError("changes 不得修改定位字段或范围；重命名请用 new_title/new_name。");
            }
        }

        if (action == "delete") {
            if (!changes.empty()) throw MCPError("删除不能提供 changes。");
            std::set<std::string> targets;
            for (const auto& id : ids) targets.insert(toLowerAscii(id));

            std::set<std::string> linked = (kind == "events") ? targets : std::set<std::string>{};
            if (kind == "courses") {
                for (const auto& c : payload.courses) {
                    if (targets.count(toLowerAscii(c.id)) > 0) {
                        for (const auto& s : c.schedules) linked.insert(toLowerAscii(s.id));
                    }
                }
            }
            for (const auto& ex : payload.exceptions) {
                if (linked.count(toLowerAscii(ex.scheduleId)) > 0) {
                    payload.tombstones.push_back({ex.id, "exception"});
                }
            }
            payload.exceptions.erase(
                std::remove_if(payload.exceptions.begin(), payload.exceptions.end(),
                               [&](const ScheduleException& ex) {
                                   return linked.count(toLowerAscii(ex.scheduleId)) > 0;
                               }),
                payload.exceptions.end());

            if (kind == "events") {
                payload.calendarEvents.erase(
                    std::remove_if(payload.calendarEvents.begin(), payload.calendarEvents.end(),
                                   [&](const CalendarEvent& e) { return targets.count(toLowerAscii(e.id)) > 0; }),
                    payload.calendarEvents.end());
            } else if (kind == "tasks") {
                payload.pomodoroTasks.erase(
                    std::remove_if(payload.pomodoroTasks.begin(), payload.pomodoroTasks.end(),
                                   [&](const PomodoroTask& t) { return targets.count(toLowerAscii(t.id)) > 0; }),
                    payload.pomodoroTasks.end());
            } else {
                for (const auto& sid : linked) payload.tombstones.push_back({sid, "schedule"});
                payload.courses.erase(
                    std::remove_if(payload.courses.begin(), payload.courses.end(),
                                   [&](const Course& c) { return targets.count(toLowerAscii(c.id)) > 0; }),
                    payload.courses.end());
            }
            std::string tType = (kind == "events") ? "calendarEvent" : (kind == "tasks" ? "pomodoroTask" : "course");
            for (const auto& id : ids) payload.tombstones.push_back({id, tType});
            staging.save(payload);
            if (full) {
                for (const auto& id : ids) {
                    results.push_back(nlohmann::json({{"id", id}, {"deleted", true}}).dump());
                }
            }
        } else {
            if (action == "complete" && kind != "tasks") throw MCPError("complete 仅适用于待办。");
            if (action == "update" && changes.empty()) throw MCPError("update 必须提供非空 changes。");
            if (action == "complete") {
                for (auto& [k, _] : changes.items()) {
                    if (k != "is_completed") throw MCPError("complete 只接受 is_completed。");
                }
            }
            std::string tool = (action == "complete")
                                   ? "complete_task"
                                   : (kind == "events" ? "update_calendar_event"
                                                       : (kind == "courses" ? "update_course" : "update_task"));
            std::string idKey = (kind == "events") ? "event_id" : (kind == "courses" ? "course_id" : "task_id");
            for (const auto& id : ids) {
                nlohmann::json args = changes;
                args[idKey] = id;
                if (action == "complete" && args.contains("is_completed") && !args.at("is_completed").is_boolean()) {
                    throw MCPError("is_completed 必须是布尔值。");
                }
                std::string res = stagingHandlers.invoke(tool, args);
                if (full) results.push_back(std::move(res));
            }
        }
    } else {
        static const std::set<std::string> kAllowedBatchTools = {
            "add_course", "update_course", "delete_course", "manage_course_schedule",
            "add_calendar_event", "update_calendar_event", "delete_calendar_event",
            "add_task", "update_task", "complete_task", "delete_task",
        };
        const auto& ops = arguments.at("operations");
        for (size_t i = 0; i < ops.size(); ++i) {
            const auto& op = ops[i];
            std::string name = op.at("tool").get<std::string>();
            if (kAllowedBatchTools.count(name) == 0) {
                throw MCPError("第 " + std::to_string(i + 1) + " 项操作无效或不支持批量执行。");
            }
            try {
                std::string res = stagingHandlers.invoke(name, op.at("arguments"));
                if (full) results.push_back(std::move(res));
            } catch (const std::exception& e) {
                throw MCPError("第 " + std::to_string(i + 1) + " 项失败，整批未写入：" + e.what());
            }
        }
        count = ops.size();
    }

    nlohmann::json response{
        {"batch_id", batchId},
        {"dry_run", dryRun},
        {"count", count},
        {"sample_ids", sampleIds},
    };
    if (hasSelection) {
        response["matched"] = count;
        response["action"] = arguments.at("action");
    }
    if (full) {
        response["results"] = results;
    }
    std::string resultStr = response.dump();
    if (!dryRun) {
        auto finalPayload = staging.loadForAutomation();
        if (!finalPayload.calendarImportReceipts) finalPayload.calendarImportReceipts.emplace();
        (*finalPayload.calendarImportReceipts)[receiptKey] = CalendarImportReceipt{digest, resultStr};
        saveAndNotify(finalPayload);
    }
    return resultStr;
}

std::string MCPHandlers::triggerCloudSync() {
    if (hooks_.onTriggerCloudSync) {
        return hooks_.onTriggerCloudSync();
    }
    throw MCPError("请先在 ClassFlow 桌面端设置中配置云同步凭据并启动桌面端，或通过桌面端执行器触发同步。");
}

std::string MCPHandlers::switchSemesterOrWeek(const nlohmann::json& arguments) {
    auto payload = database_.loadForAutomation();
    std::vector<std::string> changes;
    std::optional<std::string> targetSemId;
    std::optional<int> targetWeek;

    if (arguments.contains("semester_name") && arguments.at("semester_name").is_string() &&
        !arguments.at("semester_name").get<std::string>().empty()) {
        size_t idx = uniqueIndex(payload.semesters, arguments.at("semester_name").get<std::string>(),
                                 [](const Semester& s) { return s.id; },
                                 [](const Semester& s) { return s.name; });
        targetSemId = payload.semesters[idx].id;
        for (size_t i = 0; i < payload.semesters.size(); ++i) {
            payload.semesters[i].isCurrent = (i == idx);
        }
        changes.push_back("切换当前学期为「" + payload.semesters[idx].name + "」");
    }

    if (arguments.contains("week") && arguments.at("week").is_number_integer()) {
        int week = arguments.at("week").get<int>();
        const Semester& curSem = resolveSemester(targetSemId, payload);
        if (week < 1 || week > curSem.totalWeeks) throw MCPError("周次超出学期范围。");
        targetWeek = week;
        changes.push_back("查看第 " + std::to_string(week) + " 周课表");
    }

    saveAndNotify(payload);
    if (hooks_.onSwitchSemesterOrWeek) {
        hooks_.onSwitchSemesterOrWeek(targetSemId, targetWeek);
    }

    std::string summary;
    for (size_t i = 0; i < changes.size(); ++i) {
        if (i > 0) summary += "，";
        summary += changes[i];
    }
    return "已更新学期/周次设置：" + summary + "。";
}

std::string MCPHandlers::openApp(const nlohmann::json& arguments) {
    std::optional<std::string> tab;
    if (arguments.contains("tab") && arguments.at("tab").is_string()) {
        tab = arguments.at("tab").get<std::string>();
    }
    if (hooks_.onOpenApp) {
        return hooks_.onOpenApp(tab);
    }
    return "已打开 ClassFlow。";
}

} // namespace classflow::mcp
