#include "core/storage/LocalDatabase.h"
#include "core/engine/CalendarCancellationCleanup.h"
#include "core/utils/Uuid.h"

#include <cerrno>
#include <chrono>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <fcntl.h>
#include <fstream>
#include <iostream>
#include <set>
#include <sstream>
#include <stdexcept>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

namespace classflow {

namespace {

class FileLockGuard {
public:
    explicit FileLockGuard(const std::filesystem::path& lockPath) {
        std::error_code ec;
        std::filesystem::create_directories(lockPath.parent_path(), ec);
        fd_ = ::open(lockPath.c_str(), O_CREAT | O_RDWR, 0600);
        if (fd_ >= 0) {
            ::flock(fd_, LOCK_EX);
        }
    }
    ~FileLockGuard() {
        if (fd_ >= 0) {
            ::flock(fd_, LOCK_UN);
            ::close(fd_);
        }
    }
    FileLockGuard(const FileLockGuard&) = delete;
    FileLockGuard& operator=(const FileLockGuard&) = delete;

private:
    int fd_ = -1;
};

std::string readWholeFile(const std::filesystem::path& p) {
    std::ifstream ifs(p, std::ios::binary | std::ios::ate);
    if (!ifs) {
        throw std::runtime_error("Unable to open file for reading: " + p.string());
    }
    const auto endPos = ifs.tellg();
    if (endPos > 0) {
        std::string out(static_cast<size_t>(endPos), '\0');
        ifs.seekg(0, std::ios::beg);
        if (ifs.read(out.data(), endPos)) {
            return out;
        }
        ifs.clear();
    }
    ifs.seekg(0, std::ios::beg);
    std::ostringstream oss;
    oss << ifs.rdbuf();
    return oss.str();
}

} // namespace

std::filesystem::path LocalDatabase::defaultDatabasePath() {
    const char* xdgDataHome = std::getenv("XDG_DATA_HOME");
    std::filesystem::path base;
    if (xdgDataHome && *xdgDataHome != '\0') {
        base = std::filesystem::path(xdgDataHome);
    } else {
        const char* home = std::getenv("HOME");
        if (home && *home != '\0') {
            base = std::filesystem::path(home) / ".local" / "share";
        } else {
            base = std::filesystem::temp_directory_path();
        }
    }
    return base / "classflow" / "database.json";
}

LocalDatabase::LocalDatabase(std::optional<std::filesystem::path> customPath)
    : filePath_(customPath.value_or(defaultDatabasePath())) {}

LocalDatabase::LocalDatabase(std::shared_ptr<Workspace> workspace, std::filesystem::path path)
    : workspace_(std::move(workspace)), filePath_(std::move(path)) {}

LocalDatabase LocalDatabase::makeInMemoryWorkspace(DatabasePayload initialPayload) {
    auto ws = std::make_shared<Workspace>();
    ws->payload = std::move(initialPayload);
    return LocalDatabase(std::move(ws), std::filesystem::path("/__classflow_memory_transaction__/" + generateUuid()));
}

DatabasePayload LocalDatabase::makeBootstrapData() {
    DatabasePayload payload;
    Semester sem;
    sem.id = "e6740bfa-8935-4cb2-8e14-d035f2990a41";
    sem.name = "2026-2027 秋季学期";
    sem.startDate = "2026-09-07";
    sem.endDate = "2027-01-24";
    sem.totalWeeks = 20;
    sem.isCurrent = true;
    sem.timeZone = "Asia/Shanghai";
    sem.sections = Semester::standardDefaultSections();
    payload.semesters = {sem};
    payload.timetableProfiles = {
        TimetableProfile::standardDefault(),
        TimetableProfile::earlyDefault(),
    };
    return payload;
}

void LocalDatabase::atomicWriteFile(const std::filesystem::path& targetPath,
                                    const std::string& bytes,
                                    bool restrictMode0600) {
    auto folder = targetPath.parent_path();
    if (!folder.empty()) {
        std::filesystem::create_directories(folder);
    }
    std::string tmpName = "." + targetPath.filename().string() + ".tmp." +
                          std::to_string(static_cast<long>(::getpid())) + "." + generateUuid();
    auto tmpPath = folder / tmpName;

    mode_t mode = restrictMode0600 ? 0600 : 0644;
    int fd = ::open(tmpPath.c_str(), O_WRONLY | O_CREAT | O_TRUNC, mode);
    if (fd < 0) {
        throw std::runtime_error("Failed to open temp file for atomic write: " + std::string(std::strerror(errno)));
    }
    if (restrictMode0600) {
        ::fchmod(fd, 0600);
    }

    size_t writtenTotal = 0;
    while (writtenTotal < bytes.size()) {
        ssize_t n = ::write(fd, bytes.data() + writtenTotal, bytes.size() - writtenTotal);
        if (n < 0) {
            if (errno == EINTR) continue;
            int err = errno;
            ::close(fd);
            std::error_code ec;
            std::filesystem::remove(tmpPath, ec);
            throw std::runtime_error("Failed writing temp file: " + std::string(std::strerror(err)));
        }
        writtenTotal += static_cast<size_t>(n);
    }

    if (::fsync(fd) != 0) {
        int err = errno;
        ::close(fd);
        std::error_code ec;
        std::filesystem::remove(tmpPath, ec);
        throw std::runtime_error("Failed fsync temp file: " + std::string(std::strerror(err)));
    }
    ::close(fd);

    if (::rename(tmpPath.c_str(), targetPath.c_str()) != 0) {
        int err = errno;
        std::error_code ec;
        std::filesystem::remove(tmpPath, ec);
        throw std::runtime_error("Failed atomic rename: " + std::string(std::strerror(err)));
    }

    // Fsync parent directory so directory entry durability is guaranteed
    if (!folder.empty()) {
        int dirFd = ::open(folder.c_str(), O_RDONLY | O_DIRECTORY);
        if (dirFd >= 0) {
            ::fsync(dirFd);
            ::close(dirFd);
        }
    }
}

DatabasePayload LocalDatabase::load() const {
    if (workspace_) {
        std::lock_guard<std::mutex> lock(workspace_->mu);
        return workspace_->payload;
    }
    if (!std::filesystem::exists(filePath_)) {
        return makeBootstrapData();
    }
    try {
        FileLockGuard flockGuard(filePath_.parent_path() / ".database.lock");
        auto raw = readWholeFile(filePath_);
        auto j = nlohmann::json::parse(raw);
        return j.get<DatabasePayload>();
    } catch (const std::exception& e) {
        std::cerr << "[LocalDatabase] Failed to decode existing database: " << e.what() << "\n";
        try {
            auto now = std::chrono::system_clock::to_time_t(std::chrono::system_clock::now());
            std::tm tm{};
            gmtime_r(&now, &tm);
            char stamp[32];
            std::strftime(stamp, sizeof(stamp), "%Y%m%dT%H%M%SZ", &tm);
            auto backup = filePath_.parent_path() /
                          ("database.corrupted." + std::string(stamp) + ".json");
            std::error_code ec;
            int suffix = 1;
            while (std::filesystem::exists(backup, ec)) {
                backup = filePath_.parent_path() /
                         ("database.corrupted." + std::string(stamp) + "-" +
                          std::to_string(suffix++) + ".json");
            }
            std::filesystem::copy_file(filePath_, backup, std::filesystem::copy_options::none, ec);
            if (!ec) {
                std::cerr << "[LocalDatabase] Preserved corrupted database at " << backup.string() << "\n";
            } else {
                std::cerr << "[LocalDatabase] Could not preserve corrupted database: " << ec.message() << "\n";
            }
        } catch (...) {
        }
        return makeBootstrapData();
    }
}

DatabasePayload LocalDatabase::loadForAutomation() const {
    if (workspace_) {
        std::lock_guard<std::mutex> lock(workspace_->mu);
        return workspace_->payload;
    }
    if (!std::filesystem::exists(filePath_)) {
        return makeBootstrapData();
    }
    FileLockGuard flockGuard(filePath_.parent_path() / ".database.lock");
    auto raw = readWholeFile(filePath_);
    auto j = nlohmann::json::parse(raw);
    return j.get<DatabasePayload>();
}

void LocalDatabase::validateForAutomation() const {
    if (workspace_) return;
    if (std::filesystem::exists(filePath_)) {
        (void)loadForAutomation();
    }
}

void LocalDatabase::save(const DatabasePayload& payload) const {
    if (workspace_) {
        std::lock_guard<std::mutex> lock(workspace_->mu);
        workspace_->payload = payload;
        return;
    }
    FileLockGuard flockGuard(filePath_.parent_path() / ".database.lock");
    nlohmann::json j = payload;
    atomicWriteFile(filePath_, j.dump(), true);
}

std::filesystem::path LocalDatabase::applyCalendarCancellationCleanup(
    const CalendarCancellationCleanupPlan& plan) const {
    if (workspace_) {
        throw std::runtime_error("Cannot run maintenance backup inside an in-memory workspace");
    }
    FileLockGuard flockGuard(filePath_.parent_path() / ".database.lock");
    DatabasePayload payload;
    if (!std::filesystem::exists(filePath_)) {
        payload = makeBootstrapData();
    } else {
        auto raw = readWholeFile(filePath_);
        payload = nlohmann::json::parse(raw).get<DatabasePayload>();
    }
    std::set<std::string> scheduleIds;
    for (const auto& c : payload.courses) {
        for (const auto& s : c.schedules) {
            scheduleIds.insert(s.id);
        }
    }
    if (payload.calendarEvents != plan.sourceEvents ||
        payload.exceptions != plan.sourceExceptions ||
        scheduleIds != plan.courseScheduleIds) {
        throw std::runtime_error("数据已变化，请重新预览后再清理。");
    }

    auto backupDir = filePath_.parent_path() / "maintenance-backups";
    std::filesystem::create_directories(backupDir);
    if (::chmod(backupDir.c_str(), 0700) != 0) {
        throw std::runtime_error("Failed to set 0700 permissions on maintenance-backups directory");
    }
    auto backupPath = backupDir / ("calendar-cancellations-" + generateUuid() + ".json");
    nlohmann::json backupJson = payload;
    atomicWriteFile(backupPath, backupJson.dump(), true);

    payload.calendarEvents = plan.events;
    payload.exceptions = plan.exceptions;
    std::set<std::string> removedIds;
    for (const auto& rem : plan.removed) {
        removedIds.insert(rem.id);
    }
    for (const auto& id : removedIds) {
        SyncTombstone t;
        t.entityId = id;
        t.entityType = "exception";
        payload.tombstones.push_back(std::move(t));
    }
    nlohmann::json updatedJson = payload;
    atomicWriteFile(filePath_, updatedJson.dump(), true);
    return backupPath;
}

} // namespace classflow
