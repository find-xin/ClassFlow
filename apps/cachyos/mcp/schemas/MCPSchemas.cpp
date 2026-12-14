#include "mcp/schemas/MCPSchemas.h"

#include <set>

namespace classflow::mcp {

namespace {

nlohmann::json makeTool(const std::string& name,
                        const std::string& description,
                        const nlohmann::json& properties,
                        const std::vector<std::string>& required = {},
                        std::optional<bool> additionalProperties = std::nullopt) {
    nlohmann::json schema{
        {"type", "object"},
        {"properties", properties},
    };
    if (!required.empty()) {
        schema["required"] = required;
    }
    if (additionalProperties.has_value()) {
        schema["additionalProperties"] = *additionalProperties;
    }
    return nlohmann::json{
        {"name", name},
        {"description", description},
        {"inputSchema", schema},
    };
}

nlohmann::json mergeObjects(nlohmann::json base, const nlohmann::json& extra) {
    for (auto& [k, v] : extra.items()) {
        base[k] = v;
    }
    return base;
}

} // namespace

std::vector<nlohmann::json> allToolDefinitions() {
    const nlohmann::json text = {{"type", "string"}};
    const nlohmann::json nullable = {{"type", nlohmann::json::array({"string", "null"})}};
    const nlohmann::json integer = {{"type", "integer"}};
    const nlohmann::json ints = {{"type", "array"}, {"items", integer}};
    const nlohmann::json boolean = {{"type", "boolean"}};
    const nlohmann::json scope = {{"type", "string"}, {"enum", {"all", "this_only", "this_and_future", "thisOnly", "thisAndFuture"}}};
    const nlohmann::json mode = {{"type", "string"}, {"enum", {"sections", "time"}}};

    const nlohmann::json recurrence{
        {"frequency", {{"type", "string"}, {"enum", {"none", "daily", "workdays", "weekends", "weekly", "biweekly", "monthly", "customDays", "customWeeks"}}}},
        {"custom_days_of_week", ints},
        {"custom_weeks", ints},
        {"end_repeat_type", {{"type", "string"}, {"enum", {"never", "untilDate", "count"}}}},
        {"end_repeat_until", nullable},
        {"end_repeat_count", {{"type", nlohmann::json::array({"integer", "null"})}}},
    };

    const nlohmann::json slot{
        {"schedule_id", text},
        {"day_of_week", integer},
        {"start_section", integer},
        {"end_section", integer},
        {"classroom", nullable},
        {"teacher", nullable},
        {"time_mode", mode},
        {"custom_start_time", nullable},
        {"custom_end_time", nullable},
        {"start_week", integer},
        {"end_week", integer},
        {"week_pattern", {{"type", "string"}, {"enum", {"all", "odd", "even", "custom"}}}},
        {"custom_weeks", ints},
    };

    nlohmann::json courseProps = mergeObjects(slot, {
        {"course_id", text},
        {"name", text},
        {"new_name", text},
        {"credit", {{"type", nlohmann::json::array({"number", "null"})}}},
        {"notes", nullable},
        {"color", text},
        {"schedules", {
            {"type", "array"},
            {"maxItems", 100},
            {"items", {
                {"type", "object"},
                {"properties", slot},
                {"additionalProperties", false},
            }},
        }},
    });

    nlohmann::json manageProps = mergeObjects(slot, {
        {"course_id", text},
        {"name", text},
        {"action", {{"type", "string"}, {"enum", {"add", "update", "delete", "reschedule", "cancel", "restore"}}}},
        {"scope", scope},
        {"occurrence_date", text},
        {"target_date", text},
        {"reason", text},
    });

    nlohmann::json eventProps = mergeObjects(recurrence, {
        {"event_id", text},
        {"title", text},
        {"new_title", text},
        {"date", text},
        {"end_date", nullable},
        {"start_time", text},
        {"end_time", text},
        {"is_all_day", boolean},
        {"time_mode", mode},
        {"start_section", integer},
        {"end_section", integer},
        {"location", nullable},
        {"notes", nullable},
        {"color", text},
        {"alert_minutes_before", {{"type", nlohmann::json::array({"integer", "null"})}, {"minimum", 0}, {"maximum", 10080}}},
        {"interval_weeks", integer},
        {"scope", scope},
        {"occurrence_date", text},
    });

    nlohmann::json taskProps = mergeObjects(recurrence, {
        {"task_id", text},
        {"title", text},
        {"new_title", text},
        {"notes", nullable},
        {"course_id", nullable},
        {"priority", {{"type", nlohmann::json::array({"string", "integer"})}}},
        {"start_date", nullable},
        {"due_date", nullable},
        {"target_minutes", integer},
        {"estimated_pomodoros", integer},
    });

    std::vector<nlohmann::json> tools = {
        makeTool("get_status",
                 "获取 ClassFlow 当前运行状态、激活学期、当前周次、今日日期、进行中待办数量与当前专注状态。",
                 nlohmann::json::object()),
        makeTool("query_timetable",
                 "查询指定周次或某一天的课程和日程列表，支持获取课程名、节次、时间、地点、教师、学分、颜色、备注、是否本周等完整信息。",
                 {
                     {"week", {{"type", "integer"}, {"description", "查询周次（1..30），默认当前周。"}}},
                     {"day_of_week", {{"type", "integer"}, {"description", "星期几（1=周一 .. 7=周日）。不填则返回整周所有课程日程。"}}},
                 }),
        makeTool("list_courses",
                 "获取当前学期的全部课程列表（汇总查看每门课程的名称、教师、学分、时段数量、总学时与周次分布）。",
                 nlohmann::json::object()),
        makeTool("list_calendar_events",
                 "查询通用日程。省略date返回系列；指定date按共享重复规则、截止条件及取消例外筛选当日有效实例，id保持系列UUID。",
                 {
                     {"date", {{"type", "string"}, {"description", "可选：查询指定日期的日程 ('YYYY-MM-DD')"}}},
                 }),
        makeTool("list_tasks",
                 "查询番茄钟待办事项列表（支持按进行中、已完成、全部筛选）。",
                 {
                     {"filter", {{"type", "string"}, {"description", "任务筛选：'in_progress'=进行中, 'completed'=已完成, 'all'=全部。默认 'in_progress'"}}},
                 }),
        makeTool("complete_task",
                 "将待办任务标记为已完成（或重新标记为未完成）。",
                 {
                     {"task_id", {{"type", "string"}, {"description", "项目 UUID；重名时使用 UUID。"}}},
                     {"title", {{"type", "string"}, {"description", "任务标题"}}},
                     {"is_completed", {{"type", "boolean"}, {"description", "是否已完成，默认 true"}}},
                 }),
        makeTool("delete_task",
                 "删除待办任务。",
                 {
                     {"task_id", {{"type", "string"}, {"description", "项目 UUID；重名时使用 UUID。"}}},
                     {"title", {{"type", "string"}, {"description", "任务标题"}}},
                 }),
        makeTool("pause_focus_timer", "暂停当前专注会话，暂停时间不计入统计。", nlohmann::json::object()),
        makeTool("resume_focus_timer", "继续已暂停的专注会话。", nlohmann::json::object()),
        makeTool("stop_focus_timer",
                 "结束当前专注会话，按真实计时时长保存记录。没有会话时返回错误；重复停止不会重复记账。",
                 nlohmann::json::object()),
        makeTool("get_focus_statistics",
                 "获取专注统计数据，包含今日专注总时长、累计完成番茄钟数、历史专注分布。",
                 nlohmann::json::object()),
        makeTool("trigger_cloud_sync",
                 "立即执行多端云同步（支持已配置的 WebDAV、AWS S3 或七牛云 Kodo），拉取其他设备变更并推送本地最新修改。",
                 nlohmann::json::object()),
        makeTool("switch_semester_or_week",
                 "切换当前查看的学期或周次。",
                 {
                     {"semester_name", {{"type", "string"}, {"description", "目标学期名称"}}},
                     {"week", {{"type", "integer"}, {"description", "目标周次（1..30）"}}},
                 }),
        makeTool("open_app",
                 "呼出或唤醒 ClassFlow 桌面端窗口，可导航到指定标签页（课表、日程、专注学习、设置）。",
                 {
                     {"tab", {{"type", "string"}, {"description", "目标标签页：'timetable'=课表, 'schedule'=日程, 'study'=专注学习, 'settings'=设置"}}},
                 }),
        makeTool("import_calendar_events",
                 "批量迁移日程，一次 1–2000 条。整批校验后原子保存，按标题/起止时间/全天/地点/重复规则去重。重试必须保留 batch_id 及原内容；不会覆盖已有日程。dry_run=true 仅预览。",
                 {
                     {"batch_id", {{"type", "string"}, {"maxLength", 200}}},
                     {"dry_run", {{"type", "boolean"}, {"default", false}}},
                     {"events", {
                         {"type", "array"},
                         {"minItems", 1},
                         {"maxItems", 2000},
                         {"items", {
                             {"type", "object"},
                             {"properties", {
                                 {"title", text},
                                 {"date", {{"type", "string"}, {"description", "YYYY-MM-DD，本机时区"}}},
                                 {"end_date", {{"type", "string"}, {"description", "可选结束日期；全天为含最后一天的日期"}}},
                                 {"start_time", {{"type", "string"}, {"description", "HH:mm；全天传 00:00"}}},
                                 {"end_time", {{"type", "string"}, {"description", "HH:mm；全天传 23:59"}}},
                                 {"is_all_day", boolean},
                                 {"location", text},
                                 {"notes", text},
                                 {"color", {{"type", "string"}, {"pattern", "^#[0-9a-fA-F]{6}$"}}},
                                 {"frequency", {{"type", "string"}, {"enum", {"none"}}}},
                             }},
                             {"required", {"title", "date", "start_time", "end_time"}},
                             {"additionalProperties", false},
                         }},
                     }},
                 },
                 {"batch_id", "events"},
                 false),
        makeTool("preview_calendar_cancellation_cleanup",
                 "只读预览历史重复日程取消记录迁移。向用户展示日期、数量及保留规则；得到明确确认后才提交。",
                 {{"remove_redundant", boolean}},
                 {}, false),
        makeTool("apply_calendar_cancellation_cleanup",
                 "仅在用户确认预览后提交。验证预览未过期，自动备份并原子保存；不执行云同步。",
                 {{"preview_token", text}, {"confirmed", boolean}},
                 {"preview_token", "confirmed"}, false),
        makeTool("get_editing_context",
                 "读取完整学期、作息节次、课程及每个时段 UUID、日程重复与提醒规则、待办全部可编辑字段、异常与当前专注。不含密钥。kind/offset/limit分页（最大1000）；selection过滤，matching_totals为过滤后总数。",
                 {
                     {"kind", {{"type", "string"}, {"enum", {"all", "semesters", "courses", "events", "tasks", "exceptions"}}}},
                     {"offset", integer},
                     {"limit", {{"type", "integer"}, {"minimum", 1}, {"maximum", 1000}}},
                     {"selection", {{"type", "object"}, {"description", "可选，与批量工具相同的筛选条件；kind必须与查询kind一致。仅支持events/courses/tasks。"}}},
                 },
                 {}, false),
        makeTool("add_course",
                 "新建课程（同名课程追加时段）。支持学分、备注、颜色、每时段教师地点、具体时间或节次、周次矩阵；schedules 创建多个时段。",
                 courseProps, {"name"}, false),
        makeTool("update_course",
                 "完整编辑课程。course_id 或原 name 定位，new_name 改名。schedules 为完整替换，已有时段须保留 schedule_id；空数组清空时段。单时段修改用 schedule_id。null 清除选填字段。",
                 courseProps, {}, false),
        makeTool("delete_course",
                 "删除课程：all 彻底删除；this_only 按 occurrence_date 取消当天有效课时；this_and_future 按 week/occurrence_date 截断未来并保留历史。schedule_id 可限定时段。",
                 {
                     {"course_id", text}, {"name", text}, {"id", text}, {"scope", scope},
                     {"date", text}, {"occurrence_date", text}, {"week", integer}, {"schedule_id", text},
                 },
                 {}, false),
        makeTool("manage_course_schedule",
                 "管理独立课程时段：add/update/delete；reschedule/cancel 支持 this_only/this_and_future/all，默认 this_only；restore 撤销 occurrence_date 的单次停课或调课。",
                 manageProps, {"action"}, false),
        makeTool("add_calendar_event",
                 "创建完整日程：日期/跨天 end_date、全天、具体时间或 time_mode=sections、颜色地点备注、重复规则及结束条件、提醒（null 无提醒，0 开始时）。",
                 eventProps, {"title", "date"}, false),
        makeTool("update_calendar_event",
                 "编辑日程全部字段。event_id 或原 title 定位，new_title 改名。scope 默认 all；this_only/this_and_future 必须 occurrence_date，分别拆出单次或未来系列。",
                 eventProps, {}, false),
        makeTool("delete_calendar_event",
                 "删除独立或循环日程，scope=all/this_only/this_and_future；后两项须 occurrence_date，保留其他发生日期。",
                 {{"event_id", text}, {"title", text}, {"scope", scope}, {"occurrence_date", text}},
                 {}, false),
        makeTool("add_task",
                 "创建待办：关联 course_id、备注、三级优先级 high/medium/low（兼容0/1/2）、开始日期、截止日期时间 YYYY-MM-DD HH:mm、精确 target_minutes 或番茄数、重复与结束规则。",
                 taskProps, {"title"}, false),
        makeTool("update_task",
                 "修改待办所有可编辑字段，task_id 或原 title 定位，new_title 改名。null 清除关联课程/备注/起止日期。target_minutes 保留精确分钟，不修改已完成统计。",
                 taskProps, {}, false),
        makeTool("start_focus_timer",
                 "开始真实专注，mode=pomodoro/count_up/countdown。可指定 task_id 或 task_title，或 course_id 直接开启课程专注；schedule_id 可绑定教室。",
                 {
                     {"task_id", text}, {"task_title", text}, {"course_id", text}, {"schedule_id", text},
                     {"mode", {{"type", "string"}, {"enum", {"pomodoro", "count_up", "countdown", "番茄钟", "正向计时", "定目标"}}}},
                     {"duration_minutes", integer},
                 },
                 {}, false),
        makeTool("reset_focus_timer", "重置并丢弃当前专注会话，不产生专注记录。", nlohmann::json::object(), {}, false),
        makeTool("batch_edit_items",
                 "优先用于所有多项新增/修改/删除/完成。operations 一次1–1000项；或 selection 按条件一次处理最多5000个实体。原子保存，任一失败整批回滚。",
                 {
                     {"batch_id", text},
                     {"dry_run", boolean},
                     {"result_mode", {{"type", "string"}, {"enum", {"summary", "full"}}}},
                     {"selection", {
                         {"type", "object"},
                         {"properties", {
                             {"kind", {{"type", "string"}, {"enum", {"events", "courses", "tasks"}}}},
                             {"all", boolean},
                             {"ids", {{"type", "array"}, {"minItems", 1}, {"maxItems", 5000}, {"items", text}}},
                             {"title_contains", text},
                             {"date_from", text},
                             {"date_to", text},
                             {"semester_id", text},
                             {"course_id", text},
                             {"is_completed", boolean},
                         }},
                         {"required", {"kind"}},
                         {"additionalProperties", false},
                     }},
                     {"action", {{"type", "string"}, {"enum", {"delete", "update", "complete"}}}},
                     {"changes", {{"type", "object"}}},
                     {"operations", {
                         {"type", "array"},
                         {"minItems", 1},
                         {"maxItems", 1000},
                         {"items", {
                             {"type", "object"},
                             {"properties", {
                                 {"tool", text},
                                 {"arguments", {{"type", "object"}}},
                             }},
                             {"required", {"tool", "arguments"}},
                             {"additionalProperties", false},
                         }},
                     }},
                 },
                 {"batch_id"}, false),
    };

    const std::set<std::string> readOnlySet = {
        "get_status", "query_timetable", "list_courses", "list_calendar_events",
        "list_tasks", "get_focus_statistics", "get_editing_context",
        "preview_calendar_cancellation_cleanup",
    };
    const std::set<std::string> destructiveSet = {
        "delete_course", "delete_calendar_event", "delete_task", "manage_course_schedule",
        "update_course", "update_calendar_event", "reset_focus_timer",
        "batch_edit_items", "apply_calendar_cancellation_cleanup",
    };
    const std::set<std::string> idempotentSet = {
        "get_status", "query_timetable", "list_courses", "list_calendar_events",
        "list_tasks", "get_focus_statistics", "get_editing_context",
        "preview_calendar_cancellation_cleanup", "update_course",
        "update_calendar_event", "update_task", "complete_task",
        "import_calendar_events", "reset_focus_timer", "batch_edit_items",
    };

    for (auto& tool : tools) {
        std::string name = tool.at("name").get<std::string>();
        tool["annotations"] = {
            {"readOnlyHint", readOnlySet.count(name) > 0},
            {"destructiveHint", destructiveSet.count(name) > 0},
            {"idempotentHint", idempotentSet.count(name) > 0},
            {"openWorldHint", name == "trigger_cloud_sync"},
        };
    }

    return tools;
}

std::optional<nlohmann::json> findToolSchema(const std::string& name) {
    for (const auto& t : allToolDefinitions()) {
        if (t.at("name").get<std::string>() == name) {
            return std::optional<nlohmann::json>(t);
        }
    }
    return std::nullopt;
}

} // namespace classflow::mcp
