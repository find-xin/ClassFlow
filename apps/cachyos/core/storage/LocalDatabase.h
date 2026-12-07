#pragma once

#include "core/models/DatabasePayload.h"
#include <filesystem>
#include <memory>
#include <mutex>
#include <optional>
#include <string>

namespace classflow {

struct CalendarCancellationCleanupPlan;

class LocalDatabase {
public:
    explicit LocalDatabase(std::optional<std::filesystem::path> customPath = std::nullopt);

    static LocalDatabase makeInMemoryWorkspace(DatabasePayload initialPayload);
    static std::filesystem::path defaultDatabasePath();

    const std::filesystem::path& filePath() const { return filePath_; }
    bool isInMemoryWorkspace() const { return workspace_ != nullptr; }

    DatabasePayload load() const;
    DatabasePayload loadForAutomation() const;
    void validateForAutomation() const;
    void save(const DatabasePayload& payload) const;

    std::filesystem::path applyCalendarCancellationCleanup(const CalendarCancellationCleanupPlan& plan) const;

    static DatabasePayload makeBootstrapData();
    static void atomicWriteFile(const std::filesystem::path& targetPath,
                                const std::string& bytes,
                                bool restrictMode0600 = false);

private:
    struct Workspace {
        std::mutex mu;
        DatabasePayload payload;
    };

    std::shared_ptr<Workspace> workspace_;
    std::filesystem::path filePath_;

    LocalDatabase(std::shared_ptr<Workspace> workspace, std::filesystem::path path);
};

} // namespace classflow
