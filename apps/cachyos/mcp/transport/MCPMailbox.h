#pragma once

#include <chrono>
#include <filesystem>
#include <functional>
#include <nlohmann/json.hpp>
#include <optional>
#include <set>
#include <string>

namespace classflow::mcp {

class MCPMailbox {
public:
    static std::filesystem::path defaultMailboxDir();
    static bool hasLiveExecutor(const std::filesystem::path& dir);

    /// Sends a request into the 0700 mailbox and waits for response via Linux inotify (non-polling).
    static std::string call(
        const std::filesystem::path& dir,
        const std::string& tool,
        const nlohmann::json& arguments,
        std::chrono::milliseconds timeout = std::chrono::seconds(90));
};

class MCPMailboxReceiver {
public:
    using ExecutorFn = std::function<std::string(const std::string& tool, const nlohmann::json& arguments)>;

    MCPMailboxReceiver(std::filesystem::path dir, ExecutorFn executor);
    ~MCPMailboxReceiver();

    MCPMailboxReceiver(const MCPMailboxReceiver&) = delete;
    MCPMailboxReceiver& operator=(const MCPMailboxReceiver&) = delete;

    const std::filesystem::path& directory() const { return dir_; }
    int inotifyFd() const { return inotifyFd_; }

    /// Drains pending non-expired requests once. Called automatically on startup and on inotify events.
    void drain();
    void stop();

private:
    std::filesystem::path dir_;
    ExecutorFn executor_;
    int inotifyFd_ = -1;
    int watchWd_ = -1;
    bool stopped_ = false;
    std::set<std::string> unacknowledgedRequests_;
};

} // namespace classflow::mcp
