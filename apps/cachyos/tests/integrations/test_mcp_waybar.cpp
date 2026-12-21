#include "core/storage/LocalDatabase.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include "mcp/handlers/MCPHandlers.h"
#include "mcp/transport/MCPMailbox.h"
#include "mcp/schemas/MCPSchemas.h"
#include "mcp/transport/MCPServer.h"
#include "platform/integrations/WaybarStatusFormatter.h"
#include "platform/integrations/WidgetDataFormatter.h"

#include <filesystem>
#include <gtest/gtest.h>
#include <poll.h>
#include <set>
#include <thread>

namespace {

struct TempSandbox {
    std::filesystem::path dir;
    explicit TempSandbox(const std::string& tag) {
        dir = std::filesystem::temp_directory_path() / ("classflow_m3_" + tag + "_" + classflow::generateUuid());
        std::filesystem::create_directories(dir);
    }
    ~TempSandbox() {
        std::error_code ec;
        std::filesystem::remove_all(dir, ec);
    }
};

} // namespace

TEST(M3MCPTest, ExposesExactly30ValidSchemasAndAnnotations) {
    auto tools = classflow::mcp::allToolDefinitions();
    ASSERT_EQ(tools.size(), 30u);
    std::set<std::string> names;
    for (const auto& t : tools) {
        names.insert(t.at("name").get<std::string>());
        EXPECT_EQ(t.at("inputSchema").at("type"), "object");
        EXPECT_TRUE(t.at("annotations").at("readOnlyHint").is_boolean());
    }
    EXPECT_EQ(names.size(), 30u);
}

TEST(M3MCPTest, ExercisesAll30ToolsOnIsolatedDatabase) {
    TempSandbox sb("all30");
    classflow::LocalDatabase db(sb.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());

    bool syncCalled = false;
    bool openCalled = false;
    classflow::mcp::MCPHandlers::Hooks hooks;
    hooks.onTriggerCloudSync = [&]() {
        syncCalled = true;
        return std::string("sync ok");
    };
    hooks.onOpenApp = [&](const std::optional<std::string>& tab) {
        openCalled = true;
        return std::string("opened:") + tab.value_or("");
    };

    classflow::mcp::MCPHandlers handlers(db, false, hooks);
    classflow::mcp::MCPServer server(handlers);

    auto call = [&](const std::string& name, const nlohmann::json& args = nlohmann::json::object()) {
        auto resp = server.handleJsonRpcLine(nlohmann::json({
            {"jsonrpc", "2.0"},
            {"id", 1},
            {"method", "tools/call"},
            {"params", {{"name", name}, {"arguments", args}}},
        }).dump());
        EXPECT_TRUE(resp.has_value());
        EXPECT_FALSE(resp->at("result").at("isError").get<bool>())
            << name << " failed: " << resp->at("result").at("content")[0].at("text").get<std::string>();
        return resp->at("result").at("content")[0].at("text").get<std::string>();
    };

    // 1. get_status
    auto statusJson = nlohmann::json::parse(call("get_status"));
    EXPECT_TRUE(statusJson.contains("current_semester"));

    // 2. add_course
    auto addCourseRes = nlohmann::json::parse(call("add_course", {
        {"name", "操作系统"},
        {"day_of_week", 1},
        {"start_section", 1},
        {"end_section", 2},
        {"classroom", "东九 D102"},
        {"teacher", "王教授"},
        {"credit", 3.5},
    }));
    std::string courseId = addCourseRes.at("course_id");
    std::string schedId = addCourseRes.at("schedule_ids")[0];

    // 3. update_course
    call("update_course", {{"course_id", courseId}, {"new_name", "操作系统原理"}});

    // 4. manage_course_schedule (add + cancel + restore + update + delete)
    auto addSchedRes = nlohmann::json::parse(call("manage_course_schedule", {
        {"course_id", courseId}, {"action", "add"},
        {"day_of_week", 3}, {"start_section", 3}, {"end_section", 4}, {"classroom", "A201"},
    }));
    std::string sched2Id = addSchedRes.at("schedule_id");
    call("manage_course_schedule", {
        {"course_id", courseId}, {"schedule_id", schedId},
        {"action", "cancel"}, {"scope", "this_only"}, {"occurrence_date", "2026-09-07"},
    });
    call("manage_course_schedule", {
        {"course_id", courseId}, {"schedule_id", schedId},
        {"action", "restore"}, {"occurrence_date", "2026-09-07"},
    });
    call("manage_course_schedule", {
        {"course_id", courseId}, {"schedule_id", sched2Id},
        {"action", "update"}, {"classroom", "B302"},
    });
    call("manage_course_schedule", {
        {"course_id", courseId}, {"schedule_id", sched2Id}, {"action", "delete"},
    });

    // 5. list_courses & 6. query_timetable
    auto coursesArr = nlohmann::json::parse(call("list_courses"));
    ASSERT_EQ(coursesArr.size(), 1u);
    auto tt = nlohmann::json::parse(call("query_timetable", {{"week", 1}, {"day_of_week", 1}}));
    EXPECT_EQ(tt.at("total_items"), 1);

    // 7. add_calendar_event & 8. update_calendar_event & 9. list_calendar_events & 10. delete_calendar_event
    auto addEv = nlohmann::json::parse(call("add_calendar_event", {
        {"title", "每日晨会"}, {"date", "2026-09-07"}, {"start_time", "09:00"}, {"end_time", "09:30"},
        {"frequency", "daily"}, {"end_repeat_type", "count"}, {"end_repeat_count", 3},
    }));
    std::string evId = addEv.at("event_id");
    call("update_calendar_event", {{"event_id", evId}, {"location", "线上"}});
    auto evList = nlohmann::json::parse(call("list_calendar_events", {{"date", "2026-09-08"}}));
    EXPECT_EQ(evList.size(), 1u);
    call("delete_calendar_event", {{"event_id", evId}, {"scope", "this_only"}, {"occurrence_date", "2026-09-08"}});

    // 11. import_calendar_events (dry_run + commit + idempotent replay)
    nlohmann::json importArgs{
        {"batch_id", "imp-1"},
        {"events", {{{"title", "讲座"}, {"date", "2026-09-10"}, {"start_time", "14:00"}, {"end_time", "15:00"}}}},
    };
    auto imp1 = nlohmann::json::parse(call("import_calendar_events", importArgs));
    EXPECT_EQ(imp1.at("inserted"), 1);
    EXPECT_FALSE(imp1.at("replayed").get<bool>());
    auto impReplay = nlohmann::json::parse(call("import_calendar_events", importArgs));
    EXPECT_TRUE(impReplay.at("replayed").get<bool>());

    // 12. preview_calendar_cancellation_cleanup & 13. apply_calendar_cancellation_cleanup
    {
        auto p = db.loadForAutomation();
        classflow::ScheduleException legacyCancel;
        legacyCancel.scheduleId = evId;
        legacyCancel.originalDate = "2026-09-09";
        legacyCancel.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;
        p.exceptions.push_back(legacyCancel);
        db.save(p);
    }
    auto previewRes = nlohmann::json::parse(call("preview_calendar_cancellation_cleanup", {{"remove_redundant", true}}));
    std::string token = previewRes.at("preview_token");
    EXPECT_EQ(previewRes.at("migrated_dates"), 1);
    auto applyRes = nlohmann::json::parse(call("apply_calendar_cancellation_cleanup", {
        {"preview_token", token}, {"confirmed", true},
    }));
    EXPECT_TRUE(applyRes.at("applied").get<bool>());
    // Single-use token rejected on second apply
    auto secondApply = server.handleJsonRpcLine(nlohmann::json({
        {"jsonrpc", "2.0"}, {"id", 99}, {"method", "tools/call"},
        {"params", {{"name", "apply_calendar_cancellation_cleanup"}, {"arguments", {{"preview_token", token}, {"confirmed", true}}}}},
    }).dump());
    EXPECT_TRUE(secondApply->at("result").at("isError").get<bool>());

    // 14. add_task, 15. update_task, 16. list_tasks, 17. complete_task, 18. delete_task
    auto addTaskRes = nlohmann::json::parse(call("add_task", {
        {"title", "预习OS"}, {"course_id", courseId}, {"priority", "high"},
        {"start_date", "2026-09-07"}, {"frequency", "daily"}, {"end_repeat_type", "count"}, {"end_repeat_count", 2},
    }));
    std::string taskId = addTaskRes.at("task_id");
    call("update_task", {{"task_id", taskId}, {"target_minutes", 45}});
    EXPECT_EQ(nlohmann::json::parse(call("list_tasks", {{"filter", "in_progress"}})).size(), 1u);
    call("complete_task", {{"task_id", taskId}, {"is_completed", true}});
    // TaskRecurrence generated 1 successor -> still 1 in_progress!
    EXPECT_EQ(nlohmann::json::parse(call("list_tasks", {{"filter", "in_progress"}})).size(), 1u);

    // 19..24 Focus tools + stats
    call("start_focus_timer", {{"course_id", courseId}, {"mode", "pomodoro"}, {"duration_minutes", 25}});
    call("pause_focus_timer");
    call("resume_focus_timer");
    call("stop_focus_timer");
    call("start_focus_timer", {{"mode", "count_up"}, {"duration_minutes", 30}});
    call("reset_focus_timer");
    auto stats = nlohmann::json::parse(call("get_focus_statistics"));
    EXPECT_TRUE(stats.contains("today_focus_minutes"));

    // 25. get_editing_context (excludes settings/credentials)
    auto ctx = nlohmann::json::parse(call("get_editing_context", {{"kind", "all"}, {"offset", 0}, {"limit", 50}}));
    EXPECT_FALSE(ctx.contains("settings"));
    EXPECT_EQ(ctx.at("totals").at("courses"), 1);

    // 26. batch_edit_items (operations + rollback on error + selection delete)
    auto batchFail = server.handleJsonRpcLine(nlohmann::json({
        {"jsonrpc", "2.0"}, {"id", 200}, {"method", "tools/call"},
        {"params", {{"name", "batch_edit_items"}, {"arguments", {
            {"batch_id", "b-fail"},
            {"operations", {
                {{"tool", "add_task"}, {"arguments", {{"title", "ShouldRollback"}}}},
                {{"tool", "delete_task"}, {"arguments", {{"task_id", "00000000-0000-4000-8000-000000000000"}}}},
            }},
        }}}},
    }).dump());
    EXPECT_TRUE(batchFail->at("result").at("isError").get<bool>());
    for (const auto& t : db.loadForAutomation().pomodoroTasks) {
        EXPECT_NE(t.title, "ShouldRollback");
    }

    auto batchOk = nlohmann::json::parse(call("batch_edit_items", {
        {"batch_id", "b-del-ev"},
        {"selection", {{"kind", "events"}, {"all", true}}},
        {"action", "delete"},
    }));
    EXPECT_EQ(batchOk.at("matched"), 2);
    EXPECT_TRUE(db.loadForAutomation().calendarEvents.empty());

    // 27. delete_task & 28. delete_course
    call("delete_task", {{"task_id", taskId}});
    call("delete_course", {{"course_id", courseId}, {"scope", "all"}});
    EXPECT_TRUE(db.loadForAutomation().courses.empty());

    // 29. trigger_cloud_sync & 30. switch_semester_or_week & 31(30 total). open_app
    EXPECT_EQ(call("trigger_cloud_sync"), "sync ok");
    EXPECT_TRUE(syncCalled);
    call("switch_semester_or_week", {{"week", 2}});
    EXPECT_EQ(call("open_app", {{"tab", "study"}}), "opened:study");
    EXPECT_TRUE(openCalled);
}

TEST(M3MailboxInotifyTest, CrossThreadInotifyMailboxRoundtripWithoutPolling) {
    TempSandbox sb("mailbox");
    auto mailboxDir = sb.dir / "mbox";

    classflow::mcp::MCPMailboxReceiver receiver(
        mailboxDir,
        [](const std::string& tool, const nlohmann::json& args) -> std::string {
            return tool + ":" + args.value("k", "");
        });

    std::atomic<bool> stopWatch{false};
    std::thread watcher([&]() {
        struct pollfd pfd{receiver.inotifyFd(), POLLIN, 0};
        while (!stopWatch.load()) {
            int rc = ::poll(&pfd, 1, 50);
            if (rc > 0 && (pfd.revents & POLLIN)) {
                receiver.drain();
            }
        }
    });

    EXPECT_TRUE(classflow::mcp::MCPMailbox::hasLiveExecutor(mailboxDir));
    std::string reply = classflow::mcp::MCPMailbox::call(
        mailboxDir, "ping_tool", {{"k", "hello"}}, std::chrono::seconds(5));
    EXPECT_EQ(reply, "ping_tool:hello");

    stopWatch.store(true);
    watcher.join();
    receiver.stop();
}

TEST(M3WaybarTest, FormatsOngoingNextAndIdleStates) {
    auto payload = classflow::LocalDatabase::makeBootstrapData();
    classflow::Course c;
    c.semesterId = payload.semesters[0].id;
    c.name = "高等数学";
    classflow::CourseSchedule s1;
    s1.courseId = c.id;
    s1.dayOfWeek = 1; // 2026-09-07 is Monday
    s1.startSection = 1; // 08:00 - 09:35
    s1.endSection = 2;
    s1.classroom = "东九楼 D102";
    classflow::CourseSchedule s2;
    s2.courseId = c.id;
    s2.dayOfWeek = 1;
    s2.startSection = 3; // 10:05 - 11:40
    s2.endSection = 4;
    s2.classroom = "A201";
    c.schedules = {s1, s2};
    payload.courses.push_back(c);

    // Ongoing at 09:10 (25 min left of 95 min -> ~74%)
    auto tOngoing = classflow::localDateTimeToTimePoint("2026-09-07", 9 * 60 + 10, "Asia/Shanghai");
    auto jOngoing = classflow::WaybarStatusFormatter::formatStatus(payload, tOngoing);
    EXPECT_EQ(jOngoing.at("alt"), "ongoing");
    EXPECT_EQ(jOngoing.at("class"), "ongoing");
    EXPECT_NE(jOngoing.at("text").get<std::string>().find("剩25分"), std::string::npos);
    EXPECT_GT(jOngoing.at("percentage").get<int>(), 70);

    // Next before first class at 07:30
    auto tNext = classflow::localDateTimeToTimePoint("2026-09-07", 7 * 60 + 30, "Asia/Shanghai");
    auto jNext = classflow::WaybarStatusFormatter::formatStatus(payload, tNext);
    EXPECT_EQ(jNext.at("alt"), "next");
    EXPECT_EQ(jNext.at("class"), "next");

    // Idle after last class at 18:00
    auto tIdle = classflow::localDateTimeToTimePoint("2026-09-07", 18 * 60, "Asia/Shanghai");
    auto jIdle = classflow::WaybarStatusFormatter::formatStatus(payload, tIdle);
    EXPECT_EQ(jIdle.at("alt"), "idle");

    auto widget = classflow::WidgetDataFormatter::format(payload, tOngoing);
    EXPECT_EQ(widget.at("date"), "2026-09-07");
    EXPECT_EQ(widget.at("week"), 1);
    ASSERT_TRUE(widget.at("ongoing").is_object());
    EXPECT_EQ(widget.at("ongoing").at("title"), "高等数学");
    EXPECT_GT(widget.at("ongoing").at("remainingMinutes").get<int>(), 0);
    ASSERT_TRUE(widget.at("next").is_object());
    EXPECT_EQ(widget.at("next").at("title"), "高等数学");
    EXPECT_FALSE(widget.at("allDay").is_null());
    ASSERT_TRUE(widget.at("weekSchedule").is_array());
    EXPECT_EQ(widget.at("weekSchedule").size(), 7u);
    EXPECT_TRUE(widget.at("weekSchedule")[0].contains("courses"));
    EXPECT_TRUE(widget.contains("today"));
    EXPECT_EQ(jIdle.at("class"), "idle");
    EXPECT_EQ(jIdle.at("percentage"), 100);
}

TEST(M3WaybarTest, WidgetPayloadPreloadsNextWeekForLocalMidnightRollover) {
    auto payload = classflow::LocalDatabase::makeBootstrapData();
    auto& sem = payload.semesters.front();
    sem.startDate = "2026-09-07";
    sem.totalWeeks = 20;

    classflow::Course current;
    current.semesterId = sem.id;
    current.name = "高等数学";
    classflow::CourseSchedule schedule;
    schedule.courseId = current.id;
    schedule.dayOfWeek = 1; // Monday
    schedule.startSection = 1;
    schedule.endSection = 2;
    schedule.classroom = "D102";
    current.schedules = {schedule};
    payload.courses.push_back(current);

    classflow::Course otherSemester = current;
    otherSemester.id = classflow::generateUuid();
    otherSemester.semesterId = "another-semester";
    otherSemester.name = "不应出现的课程";
    otherSemester.schedules[0].courseId = otherSemester.id;
    payload.courses.push_back(otherSemester);

    auto monday = classflow::localDateTimeToTimePoint("2026-09-07", 7 * 60 + 30, "Asia/Shanghai");
    auto widget = classflow::WidgetDataFormatter::format(payload, monday);

    ASSERT_EQ(widget.at("week"), 1);
    ASSERT_EQ(widget.at("date"), "2026-09-07");
    ASSERT_TRUE(widget.at("nextWeekNumber").is_number_integer());
    EXPECT_EQ(widget.at("nextWeekNumber").get<int>(), 2);
    ASSERT_TRUE(widget.at("nextWeekSchedule").is_array());
    ASSERT_EQ(widget.at("nextWeekSchedule").size(), 7u);
    EXPECT_EQ(widget.at("nextWeekSchedule")[0].at("date"), "2026-09-14");
    ASSERT_EQ(widget.at("nextWeekSchedule")[0].at("courses").size(), 1u);
    EXPECT_EQ(widget.at("nextWeekSchedule")[0].at("courses")[0].at("title"), "高等数学");
    ASSERT_EQ(widget.at("weekSchedule")[0].at("courses").size(), 1u);
    EXPECT_EQ(widget.at("weekSchedule")[0].at("courses")[0].at("title"), "高等数学");

    // The final semester week has no following week to bundle.
    payload.semesters.front().totalWeeks = 1;
    auto finalWeek = classflow::WidgetDataFormatter::format(payload, monday);
    EXPECT_TRUE(finalWeek.at("nextWeekNumber").is_null());
    EXPECT_TRUE(finalWeek.at("nextWeekSchedule").is_null());
}

TEST(M3WaybarTest, WidgetPayloadCarriesIndependentLargeAndExtraLargeDisplaySettings) {
    auto payload = classflow::LocalDatabase::makeBootstrapData();
    payload.settings.widgetWeekDisplayMode = "focusedGrid";
    payload.settings.widgetWeekTimeRangeMode = "fullDay";
    payload.settings.widgetExtraLargeDisplayMode = "coursesOnly";
    payload.settings.widgetExtraLargeTimeRangeMode = "auto";
    auto monday = classflow::localDateTimeToTimePoint("2026-09-07", 7 * 60 + 30, "Asia/Shanghai");
    auto widget = classflow::WidgetDataFormatter::format(payload, monday);
    EXPECT_EQ(widget.at("weekDisplayMode"), "focusedGrid");
    EXPECT_EQ(widget.at("weekTimeRangeMode"), "fullDay");
    EXPECT_EQ(widget.at("extraLargeDisplayMode"), "coursesOnly");
    EXPECT_EQ(widget.at("extraLargeTimeRangeMode"), "auto");
}
