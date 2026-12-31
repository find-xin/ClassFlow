#include "mcp/handlers/MCPValidation.h"
#include "mcp/schemas/MCPSchemas.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <cmath>
#include <set>

namespace classflow::mcp {

namespace {

bool matchesSchemaType(const nlohmann::json& value, const std::string& type) {
    if (type == "null") return value.is_null();
    if (type == "string") return value.is_string();
    if (type == "object") return value.is_object();
    if (type == "array") return value.is_array();
    if (type == "boolean") return value.is_boolean();
    if (type == "integer") {
        if (value.is_boolean()) return false;
        if (value.is_number_integer()) return true;
        if (value.is_number_float()) {
            double d = value.get<double>();
            return std::isfinite(d) && std::floor(d) == d;
        }
        return false;
    }
    if (type == "number") {
        return !value.is_boolean() && value.is_number() && std::isfinite(value.get<double>());
    }
    return true;
}

void validateAgainstSchema(const nlohmann::json& value, const nlohmann::json& schema, const std::string& path) {
    std::vector<std::string> types;
    if (auto it = schema.find("type"); it != schema.end()) {
        if (it->is_string()) types.push_back(it->get<std::string>());
        else if (it->is_array()) {
            for (const auto& t : *it) {
                if (t.is_string()) types.push_back(t.get<std::string>());
            }
        }
    }
    if (!types.empty()) {
        bool ok = std::any_of(types.begin(), types.end(), [&](const std::string& t) {
            return matchesSchemaType(value, t);
        });
        if (!ok) throw MCPError(path + "：参数类型错误");
    }
    if (value.is_null()) return;

    if (auto it = schema.find("enum"); it != schema.end() && it->is_array() && value.is_string()) {
        std::string s = value.get<std::string>();
        bool found = false;
        for (const auto& opt : *it) {
            if (opt.is_string() && opt.get<std::string>() == s) {
                found = true;
                break;
            }
        }
        if (!found) throw MCPError(path + "：参数选项无效");
    }

    if (value.is_number() && !value.is_boolean()) {
        double d = value.get<double>();
        if (auto it = schema.find("minimum"); it != schema.end() && it->is_number()) {
            if (d < it->get<double>()) throw MCPError(path + "：小于最小值");
        }
        if (auto it = schema.find("maximum"); it != schema.end() && it->is_number()) {
            if (d > it->get<double>()) throw MCPError(path + "：大于最大值");
        }
    }

    if (value.is_object() && schema.contains("properties")) {
        const auto& props = schema.at("properties");
        if (schema.contains("required") && schema.at("required").is_array()) {
            for (const auto& req : schema.at("required")) {
                std::string rKey = req.get<std::string>();
                if (!value.contains(rKey)) {
                    throw MCPError(path + "：缺少 " + rKey);
                }
            }
        }
        bool disallowAdditional = schema.contains("additionalProperties") &&
                                  schema.at("additionalProperties").is_boolean() &&
                                  !schema.at("additionalProperties").get<bool>();
        for (auto& [k, item] : value.items()) {
            if (props.contains(k)) {
                validateAgainstSchema(item, props.at(k), path + "." + k);
            } else if (disallowAdditional) {
                throw MCPError(path + "：未知字段 " + k);
            }
        }
    }

    if (value.is_array() && schema.contains("items")) {
        if (auto it = schema.find("maxItems"); it != schema.end() && it->is_number_integer()) {
            if (static_cast<int>(value.size()) > it->get<int>()) throw MCPError(path + "：条目过多");
        }
        if (auto it = schema.find("minItems"); it != schema.end() && it->is_number_integer()) {
            if (static_cast<int>(value.size()) < it->get<int>()) throw MCPError(path + "：条目过少");
        }
        const auto& itemSchema = schema.at("items");
        for (size_t i = 0; i < value.size(); ++i) {
            validateAgainstSchema(value[i], itemSchema, path + "[" + std::to_string(i) + "]");
        }
    }
}

} // namespace

void validateToolArguments(const std::string& toolName, const nlohmann::json& arguments) {
    static const std::set<std::string> kStrictValidatedTools = {
        "preview_calendar_cancellation_cleanup", "apply_calendar_cancellation_cleanup",
        "get_editing_context", "add_course", "update_course", "delete_course",
        "manage_course_schedule", "add_calendar_event", "update_calendar_event",
        "delete_calendar_event", "add_task", "update_task", "start_focus_timer",
        "reset_focus_timer", "batch_edit_items",
    };
    if (kStrictValidatedTools.count(toolName) == 0) return;
    auto def = findToolSchema(toolName);
    if (!def || !def->contains("inputSchema")) return;
    validateAgainstSchema(arguments, def->at("inputSchema"), toolName);
}

void validateDateIso(const std::string& value) {
    auto parsed = parseIsoDate(value);
    if (!parsed || value.size() != 10 || formatIsoDate(*parsed) != value) {
        throw MCPError("日期必须是有效的 YYYY-MM-DD。");
    }
}

void validateTimeHHMM(const std::string& value) {
    if (value.size() != 5 || value[2] != ':' || !parseClockMinutes(value).has_value()) {
        throw MCPError("时间必须是有效的 HH:mm。");
    }
}

void validateDateTimeFlex(const std::string& value) {
    if (value.size() == 10) {
        validateDateIso(value);
        return;
    }
    if (value.size() != 16 || (value[10] != ' ' && value[10] != 'T')) {
        throw MCPError("日期时间格式为 YYYY-MM-DD HH:mm。");
    }
    validateDateIso(value.substr(0, 10));
    validateTimeHHMM(value.substr(11, 5));
}

EditingScope parseEditingScope(const nlohmann::json& arguments, EditingScope defaultValue) {
    if (!arguments.contains("scope") || arguments.at("scope").is_null()) return defaultValue;
    if (!arguments.at("scope").is_string()) throw MCPError("scope 必须为 this_only、this_and_future 或 all。");
    std::string raw = arguments.at("scope").get<std::string>();
    if (raw == "thisOnly" || raw == "this_only") return EditingScope::ThisOnly;
    if (raw == "thisAndFuture" || raw == "this_and_future") return EditingScope::ThisAndFuture;
    if (raw == "all") return EditingScope::All;
    throw MCPError("scope 必须为 this_only、this_and_future 或 all。");
}

std::optional<std::string> nullableStringField(const char* key,
                                               const nlohmann::json& arguments,
                                               const std::optional<std::string>& oldVal) {
    if (!arguments.contains(key)) return oldVal;
    const auto& val = arguments.at(key);
    if (val.is_null()) return std::nullopt;
    if (!val.is_string()) throw MCPError(std::string(key) + " 必须是文本或 null。");
    std::string s = val.get<std::string>();
    return s.empty() ? std::nullopt : std::optional<std::string>(s);
}

int intFieldInRange(const char* key, const nlohmann::json& arguments, int oldVal, int minVal, int maxVal) {
    if (!arguments.contains(key) || arguments.at(key).is_null()) return oldVal;
    const auto& val = arguments.at(key);
    if (val.is_boolean() || !val.is_number_integer()) {
        throw MCPError(std::string(key) + " 必须在 " + std::to_string(minVal) + "–" + std::to_string(maxVal) + " 之间。");
    }
    int n = val.get<int>();
    if (n < minVal || n > maxVal) {
        throw MCPError(std::string(key) + " 必须在 " + std::to_string(minVal) + "–" + std::to_string(maxVal) + " 之间。");
    }
    return n;
}

std::optional<std::set<int>> intSetField(const char* key,
                                         const nlohmann::json& arguments,
                                         const std::optional<std::set<int>>& oldVal,
                                         int minVal,
                                         int maxVal) {
    if (!arguments.contains(key)) return oldVal;
    const auto& val = arguments.at(key);
    if (val.is_null()) return std::nullopt;
    if (!val.is_array()) throw MCPError(std::string(key) + " 含无效数字。");
    std::set<int> out;
    for (const auto& elem : val) {
        if (elem.is_boolean() || !elem.is_number_integer()) throw MCPError(std::string(key) + " 含无效数字。");
        int n = elem.get<int>();
        if (n < minVal || n > maxVal) throw MCPError(std::string(key) + " 含无效数字。");
        out.insert(n);
    }
    return out;
}

void applyRecurrenceFields(const nlohmann::json& arguments,
                           std::optional<std::string>& frequency,
                           std::optional<std::set<int>>& days,
                           std::optional<std::set<int>>& weeks,
                           std::optional<std::string>& endType,
                           std::optional<std::string>& until,
                           std::optional<int>& count,
                           const std::string& start,
                           const Semester& semester) {
    static const std::set<std::string> kAllowedFreq = {
        "none", "daily", "workdays", "weekends", "weekly", "biweekly", "monthly", "customDays", "customWeeks"
    };
    if (arguments.contains("frequency") && arguments.at("frequency").is_string()) {
        std::string raw = arguments.at("frequency").get<std::string>();
        if (kAllowedFreq.count(raw) == 0) throw MCPError("重复频次无效。");
        frequency = raw;
        if (raw != "customDays" && raw != "weekly" && !arguments.contains("custom_days_of_week")) {
            days = std::nullopt;
        }
        if (raw != "customWeeks" && !arguments.contains("custom_weeks")) {
            weeks = std::nullopt;
        }
    }
    days = intSetField("custom_days_of_week", arguments, days, 1, 7);
    weeks = intSetField("custom_weeks", arguments, weeks, 1, semester.totalWeeks);
    if (frequency.value_or("none") == "customDays" && (!days || days->empty())) {
        throw MCPError("自定义星期不能为空。");
    }
    if (frequency.value_or("none") == "customWeeks" && (!weeks || weeks->empty())) {
        throw MCPError("自定义周次不能为空。");
    }
    if (arguments.contains("end_repeat_type") && arguments.at("end_repeat_type").is_string()) {
        std::string type = arguments.at("end_repeat_type").get<std::string>();
        if (type != "never" && type != "untilDate" && type != "count") {
            throw MCPError("结束条件无效。");
        }
        endType = type;
    }
    until = nullableStringField("end_repeat_until", arguments, until);
    if (arguments.contains("end_repeat_count")) {
        if (arguments.at("end_repeat_count").is_null()) {
            count = std::nullopt;
        } else {
            count = intFieldInRange("end_repeat_count", arguments, count.value_or(10), 1, 10000);
        }
    }
    if (endType.value_or("never") == "untilDate") {
        if (!until) throw MCPError("请指定重复结束日期。");
        validateDateIso(*until);
        if (*until < start) throw MCPError("重复结束日期不能早于开始日期。");
    }
    if (endType.value_or("never") == "count" && count.value_or(0) < 1) {
        throw MCPError("请指定有效重复次数。");
    }
}

std::string resolveColorHex(const std::optional<std::string>& color) {
    if (!color) return "#4F46E5";
    std::string c = toLowerAscii(trimAscii(*color));
    if (c.empty()) return "#4F46E5";
    if (c[0] == '#' && (c.size() == 7 || c.size() == 9)) {
        bool allHex = true;
        for (size_t i = 1; i < c.size(); ++i) {
            unsigned char ch = static_cast<unsigned char>(c[i]);
            if (!((ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f'))) {
                allHex = false;
                break;
            }
        }
        if (allHex) return c;
        throw MCPError("颜色十六进制格式无效。");
    }
    static const std::map<std::string, std::string> kPresets{
        {"blue", "#3B82F6"}, {"蓝", "#3B82F6"}, {"蓝色", "#3B82F6"},
        {"purple", "#8B5CF6"}, {"紫", "#8B5CF6"}, {"紫色", "#8B5CF6"},
        {"green", "#10B981"}, {"绿", "#10B981"}, {"绿色", "#10B981"},
        {"emerald", "#059669"}, {"翡翠绿", "#059669"},
        {"amber", "#D97706"}, {"黄", "#D97706"}, {"黄色", "#D97706"}, {"琥珀色", "#D97706"},
        {"orange", "#F97316"}, {"橙", "#F97316"}, {"橙色", "#F97316"},
        {"red", "#EF4444"}, {"红", "#EF4444"}, {"红色", "#EF4444"},
        {"rose", "#F43F5E"}, {"玫瑰红", "#F43F5E"},
        {"pink", "#EC4899"}, {"粉", "#EC4899"}, {"粉色", "#EC4899"},
        {"cyan", "#06B6D4"}, {"青", "#06B6D4"}, {"青色", "#06B6D4"},
        {"indigo", "#4F46E5"}, {"靛蓝", "#4F46E5"},
        {"gray", "#6B7280"}, {"灰", "#6B7280"}, {"灰色", "#6B7280"},
    };
    auto it = kPresets.find(c);
    return it != kPresets.end() ? it->second : "#4F46E5";
}

} // namespace classflow::mcp
