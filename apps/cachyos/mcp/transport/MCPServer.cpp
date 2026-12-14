#include "mcp/transport/MCPServer.h"
#include "core/CoreVersion.h"
#include "mcp/transport/MCPMailbox.h"
#include "mcp/schemas/MCPSchemas.h"
#include "mcp/handlers/MCPValidation.h"

#include <iostream>

namespace classflow::mcp {

MCPServer::MCPServer(MCPHandlers handlers, std::optional<std::filesystem::path> mailboxDir)
    : handlers_(std::move(handlers)), mailboxDir_(std::move(mailboxDir)) {}

nlohmann::json MCPServer::makeResult(const nlohmann::json& id, const nlohmann::json& result) {
    return {{"jsonrpc", "2.0"}, {"id", id}, {"result", result}};
}

nlohmann::json MCPServer::makeError(const nlohmann::json& id, int code, const std::string& message) {
    return {
        {"jsonrpc", "2.0"},
        {"id", id.is_null() ? nlohmann::json(nullptr) : id},
        {"error", {{"code", code}, {"message", message}}},
    };
}

std::string MCPServer::invokeTool(const std::string& name, const nlohmann::json& arguments) {
    validateToolArguments(name, arguments);
    if (handlers_.enablesAppIntegration()) {
        auto dir = mailboxDir_.value_or(MCPMailbox::defaultMailboxDir());
        if (MCPMailbox::hasLiveExecutor(dir)) {
            return MCPMailbox::call(dir, name, arguments);
        }
    }
    return handlers_.invoke(name, arguments);
}

std::optional<nlohmann::json> MCPServer::handleJsonRpcLine(const std::string& line) {
    nlohmann::json req;
    try {
        req = nlohmann::json::parse(line);
    } catch (...) {
        return makeError(nullptr, -32700, "Parse error: Invalid JSON");
    }
    if (!req.is_object()) {
        return makeError(nullptr, -32600, "Invalid Request");
    }

    nlohmann::json id = req.contains("id") ? req.at("id") : nlohmann::json(nullptr);
    bool hasId = req.contains("id") && !req.at("id").is_null();
    std::string method = (req.contains("method") && req.at("method").is_string())
                             ? req.at("method").get<std::string>()
                             : "";
    nlohmann::json params = (req.contains("params") && req.at("params").is_object())
                                ? req.at("params")
                                : nlohmann::json::object();

    if (method == "initialize") {
        std::string reqVer = (params.contains("protocolVersion") && params.at("protocolVersion").is_string())
                                 ? params.at("protocolVersion").get<std::string>()
                                 : "";
        std::string proto = (reqVer == "2024-11-05" || reqVer == "2025-03-26" || reqVer == "2025-06-18")
                                ? reqVer
                                : std::string(kProtocolVersion);
        return makeResult(id, {
            {"protocolVersion", proto},
            {"capabilities", {{"tools", {{"listChanged", false}}}}},
            {"serverInfo", {{"name", "classflow-mcp"}, {"version", std::string(kAppVersion)}}},
        });
    }
    if (method == "notifications/initialized") {
        return std::nullopt;
    }
    if (method == "ping") {
        return makeResult(id, nlohmann::json::object());
    }
    if (method == "tools/list") {
        return makeResult(id, {{"tools", allToolDefinitions()}});
    }
    if (method == "tools/call") {
        if (!params.contains("name") || !params.at("name").is_string()) {
            return makeError(id, -32602, "Invalid params: Missing tool name");
        }
        std::string toolName = params.at("name").get<std::string>();
        nlohmann::json args = (params.contains("arguments") && params.at("arguments").is_object())
                                  ? params.at("arguments")
                                  : nlohmann::json::object();
        try {
            std::string output = invokeTool(toolName, args);
            return makeResult(id, {
                {"content", nlohmann::json::array({{{"type", "text"}, {"text", output}}})},
                {"isError", false},
            });
        } catch (const std::exception& e) {
            return makeResult(id, {
                {"content", nlohmann::json::array({{{"type", "text"}, {"text", std::string("操作失败：") + e.what()}}})},
                {"isError", true},
            });
        }
    }
    if (method == "resources/list") return makeResult(id, {{"resources", nlohmann::json::array()}});
    if (method == "resources/templates/list") return makeResult(id, {{"resourceTemplates", nlohmann::json::array()}});
    if (method == "prompts/list") return makeResult(id, {{"prompts", nlohmann::json::array()}});
    if (method == "logging/setLevel") return makeResult(id, nlohmann::json::object());

    if (hasId) {
        return makeError(id, -32601, "Method not found: " + method);
    }
    return std::nullopt;
}

void MCPServer::runStdioLoop(std::istream& in, std::ostream& out, std::ostream& err) {
    err << "[ClassFlow-MCP] Server initialized and listening on stdio...\n";
    err.flush();

    std::string line;
    while (std::getline(in, line)) {
        if (!line.empty() && line.back() == '\r') line.pop_back();
        if (trimAscii(line).empty()) continue;
        if (auto resp = handleJsonRpcLine(line)) {
            out << resp->dump() << '\n';
            out.flush();
        }
    }
}

int MCPServer::runCli(const std::vector<std::string>& rawArgs, std::istream& in, std::ostream& out, std::ostream& err) {
    std::vector<std::string> args;
    for (const auto& a : rawArgs) {
        if (a != "--mcp" && a != "-mcp") args.push_back(a);
    }

    for (const auto& a : args) {
        if (a == "--help" || a == "-h") {
            out << "ClassFlow MCP Server (" << kAppVersion << ")\n"
                << "Usage:\n"
                << "  classflow-mcp                   Run JSON-RPC 2.0 stdio server\n"
                << "  classflow-mcp tools             List 30 MCP tools\n"
                << "  classflow-mcp status            Print status JSON\n"
                << "  classflow-mcp call <tool> [json] Invoke one tool\n";
            return 0;
        }
    }

    if (args.size() > 1 && args[1] == "tools") {
        auto tools = allToolDefinitions();
        out << "ClassFlow MCP Available Tools (" << tools.size() << "):\n";
        for (const auto& t : tools) {
            out << "  - " << t.at("name").get<std::string>() << ": " << t.at("description").get<std::string>() << "\n";
        }
        return 0;
    }

    auto runOne = [&](const std::string& tool, const nlohmann::json& arguments) -> int {
        try {
            out << invokeTool(tool, arguments) << "\n";
            return 0;
        } catch (const std::exception& e) {
            err << "Error executing " << tool << ": " << e.what() << "\n";
            return 1;
        }
    };

    if (args.size() > 1 && args[1] == "status") return runOne("get_status", nlohmann::json::object());
    if (args.size() > 1 && args[1] == "sync") return runOne("trigger_cloud_sync", nlohmann::json::object());
    if (args.size() > 1 && args[1] == "courses") return runOne("list_courses", nlohmann::json::object());
    if (args.size() > 1 && args[1] == "tasks") {
        nlohmann::json a = nlohmann::json::object();
        if (args.size() > 2) a["filter"] = args[2];
        return runOne("list_tasks", a);
    }
    if (args.size() > 1 && args[1] == "events") {
        nlohmann::json a = nlohmann::json::object();
        if (args.size() > 2) a["date"] = args[2];
        return runOne("list_calendar_events", a);
    }
    if (args.size() > 1 && (args[1] == "query" || args[1] == "query_timetable")) {
        nlohmann::json a = nlohmann::json::object();
        if (args.size() > 2) { try { a["week"] = std::stoi(args[2]); } catch (...) {} }
        if (args.size() > 3) { try { a["day_of_week"] = std::stoi(args[3]); } catch (...) {} }
        return runOne("query_timetable", a);
    }
    if (args.size() > 1 && args[1] == "call") {
        if (args.size() <= 2) {
            err << "Usage: classflow-mcp call <tool_name> [json_arguments]\n";
            return 1;
        }
        nlohmann::json a = nlohmann::json::object();
        if (args.size() > 3) {
            try {
                a = nlohmann::json::parse(args[3]);
                if (!a.is_object()) throw std::runtime_error("not object");
            } catch (...) {
                err << "Arguments must be a JSON object.\n";
                return 1;
            }
        }
        return runOne(args[2], a);
    }

    runStdioLoop(in, out, err);
    return 0;
}

} // namespace classflow::mcp
