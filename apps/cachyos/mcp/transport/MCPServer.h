#pragma once

#include "mcp/handlers/MCPHandlers.h"
#include <filesystem>
#include <istream>
#include <nlohmann/json.hpp>
#include <optional>
#include <ostream>
#include <string>
#include <vector>

namespace classflow::mcp {

class MCPServer {
public:
    explicit MCPServer(MCPHandlers handlers = MCPHandlers(),
                       std::optional<std::filesystem::path> mailboxDir = std::nullopt);

    int runCli(const std::vector<std::string>& args, std::istream& in, std::ostream& out, std::ostream& err);
    void runStdioLoop(std::istream& in, std::ostream& out, std::ostream& err);
    std::optional<nlohmann::json> handleJsonRpcLine(const std::string& line);
    std::string invokeTool(const std::string& name, const nlohmann::json& arguments);

private:
    MCPHandlers handlers_;
    std::optional<std::filesystem::path> mailboxDir_;

    static nlohmann::json makeResult(const nlohmann::json& id, const nlohmann::json& result);
    static nlohmann::json makeError(const nlohmann::json& id, int code, const std::string& message);
};

} // namespace classflow::mcp
