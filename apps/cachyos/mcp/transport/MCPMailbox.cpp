#include "mcp/transport/MCPMailbox.h"
#include "core/storage/LocalDatabase.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <cerrno>
#include <csignal>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <fstream>
#include <poll.h>
#include <sstream>
#include <stdexcept>
#include <sys/file.h>
#include <sys/inotify.h>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

namespace classflow::mcp {

namespace {

void ensureDir0700(const std::filesystem::path& dir) {
    std::filesystem::create_directories(dir);
    if (::chmod(dir.c_str(), 0700) != 0) {
        throw std::runtime_error("Failed to chmod 0700 on mailbox directory: " + dir.string());
    }
}

std::string readTextFile(const std::filesystem::path& p) {
    std::ifstream ifs(p, std::ios::binary);
    if (!ifs) throw std::runtime_error("Cannot open " + p.string());
    std::ostringstream oss;
    oss << ifs.rdbuf();
    return oss.str();
}

} // namespace

std::filesystem::path MCPMailbox::defaultMailboxDir() {
    const char* xdgRuntime = std::getenv("XDG_RUNTIME_DIR");
    std::filesystem::path base;
    if (xdgRuntime && *xdgRuntime != '\0') {
        base = std::filesystem::path(xdgRuntime);
    } else {
        base = std::filesystem::temp_directory_path() / ("classflow-runtime-" + std::to_string(static_cast<long>(::getuid())));
    }
    return base / "classflow-mcp";
}

bool MCPMailbox::hasLiveExecutor(const std::filesystem::path& dir) {
    auto pidPath = dir / "executor.pid";
    if (!std::filesystem::exists(pidPath)) return false;
    try {
        std::string txt = trimAscii(readTextFile(pidPath));
        if (txt.empty()) return false;
        long pidLong = std::stol(txt);
        if (pidLong <= 0) return false;
        pid_t pid = static_cast<pid_t>(pidLong);
        if (::kill(pid, 0) != 0) {
            return false;
        }
        return true;
    } catch (...) {
        return false;
    }
}

std::string MCPMailbox::call(
    const std::filesystem::path& dir,
    const std::string& tool,
    const nlohmann::json& arguments,
    std::chrono::milliseconds timeout) {
    ensureDir0700(dir);

    std::string id = generateUuid();
    auto requestPath = dir / (id + ".request.json");
    auto responsePath = dir / (id + ".response.json");
    std::string expectedRespName = responsePath.filename().string();

    struct Cleanup {
        std::filesystem::path req;
        std::filesystem::path resp;
        ~Cleanup() {
            std::error_code ec;
            std::filesystem::remove(req, ec);
            std::filesystem::remove(resp, ec);
        }
    } cleanup{requestPath, responsePath};

    // Arm inotify watch BEFORE writing request to avoid missing fast responses
    int inotifyFd = ::inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (inotifyFd < 0) {
        throw std::runtime_error("inotify_init1 failed: " + std::string(std::strerror(errno)));
    }
    struct FdGuard {
        int fd;
        ~FdGuard() { if (fd >= 0) ::close(fd); }
    } fdGuard{inotifyFd};

    int wd = ::inotify_add_watch(inotifyFd, dir.c_str(), IN_CLOSE_WRITE | IN_MOVED_TO | IN_CREATE);
    if (wd < 0) {
        throw std::runtime_error("inotify_add_watch failed: " + std::string(std::strerror(errno)));
    }

    auto now = std::chrono::system_clock::now();
    auto expiresAt = now + timeout;
    nlohmann::json reqJson{
        {"id", id},
        {"tool", tool},
        {"arguments", arguments},
        {"expiresAtMs", std::chrono::duration_cast<std::chrono::milliseconds>(expiresAt.time_since_epoch()).count()},
    };

    {
        auto lockPath = dir / "mailbox.lock";
        int lockFd = ::open(lockPath.c_str(), O_CREAT | O_RDWR, 0600);
        if (lockFd >= 0) {
            ::flock(lockFd, LOCK_EX);
            LocalDatabase::atomicWriteFile(requestPath, reqJson.dump(), true);
            ::flock(lockFd, LOCK_UN);
            ::close(lockFd);
        } else {
            LocalDatabase::atomicWriteFile(requestPath, reqJson.dump(), true);
        }
    }

    auto deadline = std::chrono::steady_clock::now() + timeout;
    std::vector<char> eventBuf(4096);

    auto tryReadResponse = [&]() -> std::optional<std::string> {
        if (!std::filesystem::exists(responsePath)) return std::nullopt;
        auto raw = readTextFile(responsePath);
        auto resp = nlohmann::json::parse(raw);
        if (resp.contains("error") && resp.at("error").is_string() && !resp.at("error").get<std::string>().empty()) {
            throw std::runtime_error(resp.at("error").get<std::string>());
        }
        if (resp.contains("result") && resp.at("result").is_string()) {
            return resp.at("result").get<std::string>();
        }
        return std::string("");
    };

    if (auto immediate = tryReadResponse()) return *immediate;

    while (std::chrono::steady_clock::now() < deadline) {
        auto remainingMs = std::chrono::duration_cast<std::chrono::milliseconds>(
            deadline - std::chrono::steady_clock::now()).count();
        if (remainingMs <= 0) break;

        struct pollfd pfd{};
        pfd.fd = inotifyFd;
        pfd.events = POLLIN;
        int rc = ::poll(&pfd, 1, static_cast<int>(std::min<int64_t>(remainingMs, 5000)));
        if (rc < 0) {
            if (errno == EINTR) continue;
            throw std::runtime_error("poll(inotify) failed: " + std::string(std::strerror(errno)));
        }
        if (rc > 0 && (pfd.revents & POLLIN)) {
            while (true) {
                ssize_t len = ::read(inotifyFd, eventBuf.data(), eventBuf.size());
                if (len <= 0) break;
                size_t offset = 0;
                while (offset < static_cast<size_t>(len)) {
                    const auto* ev = reinterpret_cast<const struct inotify_event*>(eventBuf.data() + offset);
                    if (ev->len > 0 && expectedRespName == ev->name) {
                        if (auto res = tryReadResponse()) return *res;
                    }
                    offset += sizeof(struct inotify_event) + ev->len;
                }
            }
        }
        if (auto res = tryReadResponse()) return *res;
    }

    throw std::runtime_error("ClassFlow 未在时限内确认执行结果。请检查运行状态，不要自动重试写操作。");
}

MCPMailboxReceiver::MCPMailboxReceiver(std::filesystem::path dir, ExecutorFn executor)
    : dir_(std::move(dir)), executor_(std::move(executor)) {
    ensureDir0700(dir_);

    inotifyFd_ = ::inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (inotifyFd_ >= 0) {
        watchWd_ = ::inotify_add_watch(inotifyFd_, dir_.c_str(), IN_CLOSE_WRITE | IN_MOVED_TO | IN_CREATE);
    }

    LocalDatabase::atomicWriteFile(dir_ / "executor.pid", std::to_string(static_cast<long>(::getpid())), true);
    drain();
}

MCPMailboxReceiver::~MCPMailboxReceiver() {
    stop();
}

void MCPMailboxReceiver::stop() {
    if (stopped_) return;
    stopped_ = true;
    if (inotifyFd_ >= 0) {
        if (watchWd_ >= 0) {
            ::inotify_rm_watch(inotifyFd_, watchWd_);
            watchWd_ = -1;
        }
        ::close(inotifyFd_);
        inotifyFd_ = -1;
    }
    std::error_code ec;
    auto pidPath = dir_ / "executor.pid";
    if (std::filesystem::exists(pidPath, ec)) {
        try {
            if (trimAscii(readTextFile(pidPath)) == std::to_string(static_cast<long>(::getpid()))) {
                std::filesystem::remove(pidPath, ec);
            }
        } catch (...) {
        }
    }
}

void MCPMailboxReceiver::drain() {
    if (stopped_) return;

    // Drain any buffered inotify events
    if (inotifyFd_ >= 0) {
        char buf[4096];
        while (::read(inotifyFd_, buf, sizeof(buf)) > 0) {}
    }

    std::error_code ec;
    std::vector<std::filesystem::path> reqFiles;
    for (const auto& entry : std::filesystem::directory_iterator(dir_, ec)) {
        if (!entry.is_regular_file(ec)) continue;
        std::string name = entry.path().filename().string();
        if (name.size() > 13 && name.rfind(".request.json") == name.size() - 13) {
            reqFiles.push_back(entry.path());
        }
    }
    std::sort(reqFiles.begin(), reqFiles.end());

    auto nowMs = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::system_clock::now().time_since_epoch()).count();

    for (const auto& reqPath : reqFiles) {
        std::string fname = reqPath.filename().string();
        if (unacknowledgedRequests_.count(fname) > 0) continue;

        nlohmann::json req;
        try {
            req = nlohmann::json::parse(readTextFile(reqPath));
        } catch (...) {
            continue;
        }
        if (!req.contains("id") || !req.at("id").is_string() ||
            !req.contains("tool") || !req.at("tool").is_string()) {
            continue;
        }
        std::string id = req.at("id").get<std::string>();
        if (fname != id + ".request.json") continue;

        if (req.contains("expiresAtMs") && req.at("expiresAtMs").is_number_integer() &&
            req.at("expiresAtMs").get<int64_t>() < nowMs) {
            std::filesystem::remove(reqPath, ec);
            unacknowledgedRequests_.erase(fname);
            continue;
        }

        auto respPath = dir_ / (id + ".response.json");
        if (std::filesystem::exists(respPath, ec)) continue;

        nlohmann::json args = req.contains("arguments") && req.at("arguments").is_object()
                                  ? req.at("arguments")
                                  : nlohmann::json::object();
        nlohmann::json respJson;
        try {
            std::string out = executor_(req.at("tool").get<std::string>(), args);
            respJson = {{"result", out}, {"error", nullptr}};
        } catch (const std::exception& e) {
            respJson = {{"result", nullptr}, {"error", e.what()}};
        }

        try {
            LocalDatabase::atomicWriteFile(respPath, respJson.dump(), true);
            unacknowledgedRequests_.erase(fname);
        } catch (...) {
            unacknowledgedRequests_.insert(fname);
        }
    }
    // Garbage-collect orphaned .response.json files older than 5 minutes.
    const auto staleCutoff = std::filesystem::file_time_type::clock::now() - std::chrono::minutes(5);
    for (const auto& entry : std::filesystem::directory_iterator(dir_, ec)) {
        if (ec) break;
        const std::string name = entry.path().filename().string();
        if (name.size() > 14 && name.compare(name.size() - 14, 14, ".response.json") == 0) {
            std::error_code mtimeEc;
            auto mtime = std::filesystem::last_write_time(entry.path(), mtimeEc);
            if (!mtimeEc && mtime < staleCutoff) {
                std::filesystem::remove(entry.path(), mtimeEc);
            }
        }
    }
}

} // namespace classflow::mcp
