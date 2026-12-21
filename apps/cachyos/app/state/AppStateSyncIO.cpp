#include "app/state/AppState.h"
#include "app/cloud/CloudCredentialStore.h"
#include "app/cloud/CloudSyncTasks.h"
#include "app/state/VariantHelpers.h"

#include "core/io/CalendarEventICSMetadata.h"
#include "core/io/ICSExporter.h"
#include "core/io/ICSImporter.h"
#include "core/io/OpenFormatCourseImporter.h"
#include "core/utils/Uuid.h"
#include "platform/notifications/NotificationService.h"
#include "platform/secrets/SecretStore.h"
#include "platform/wallpaper/WallpaperCache.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMetaObject>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QUrl>
#include <algorithm>
#include <chrono>
#include <exception>
#include <fstream>
#include <set>
#include <thread>

namespace classflow {

namespace {

using detail::boolVal;
using detail::strVal;

template <typename Fn>
void invokeCloudCallback(const std::shared_ptr<CloudTaskLifetime>& lifetime, QObject* target, Fn&& fn) {
    std::lock_guard<std::mutex> lock(lifetime->mu);
    if (!lifetime->alive) return;
    QMetaObject::invokeMethod(target, std::forward<Fn>(fn), Qt::QueuedConnection);
}

QString remoteIdentity(const QVariantMap& config) {
    if (strVal(config, "provider", "none") == QStringLiteral("none")) return {};
    return strVal(config, "provider", "none")
           + QStringLiteral("|") + strVal(config, "endpoint")
           + QStringLiteral("|") + strVal(config, "bucket")
           + QStringLiteral("|") + strVal(config, "pathPrefix");
}

} // namespace

QString AppState::toLocalPath(const QString& localPathOrUrl) {
    if (localPathOrUrl.startsWith(QStringLiteral("file://"))) {
        return QUrl(localPathOrUrl).toLocalFile();
    }
    return localPathOrUrl;
}

double AppState::customWallpaperLuminance(bool topOnly) const {
    if (!wallpaperCache_ || !payload_.settings.customBackgroundPath.has_value()
        || payload_.settings.customBackgroundPath->empty()) {
        return 1.0;
    }
    return wallpaperCache_->luminance(QString::fromStdString(*payload_.settings.customBackgroundPath), topOnly);
}

bool AppState::stageImportText(const QString& text) {
    if (text.trimmed().isEmpty()) {
        cachedImportPreview_ = {{"valid", false}, {"error", QStringLiteral("粘贴内容为空")}};
        stagedImport_.reset();
        emit importPreviewChanged();
        return false;
    }
    QTemporaryFile file(QDir::temp().filePath(QStringLiteral("classflow-import-XXXXXX.json")));
    if (!file.open()) {
        cachedImportPreview_ = {{"valid", false}, {"error", QStringLiteral("无法创建临时导入文件")}};
        stagedImport_.reset();
        emit importPreviewChanged();
        return false;
    }
    file.write(text.toUtf8());
    file.flush();
    file.close();
    const bool ok = stageImportFile(file.fileName());
    file.remove();
    return ok;
}

bool AppState::stageImportFile(const QString& localPathOrUrl) {
    QString path = toLocalPath(localPathOrUrl);
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        cachedImportPreview_ = {{"valid", false}, {"error", QStringLiteral("无法读取文件：%1").arg(path)}};
        stagedImport_.reset();
        emit importPreviewChanged();
        return false;
    }
    QByteArray raw = file.readAll();
    QFileInfo fi(path);
    QString ext = fi.suffix().toLower();

    try {
        StagedImport staged;
        if (ext == QStringLiteral("classflow") || ext == QStringLiteral("zip")) {
            ClassFlowBackupService svc;
            std::vector<uint8_t> bytes(raw.begin(), raw.end());
            auto pkg = svc.importBackup(bytes);
            auto preview = svc.generateImportPreview(pkg, payload_.courses);
            staged.fileType = "backup";
            staged.backupPackage = pkg;
            stagedImport_ = std::move(staged);
            cachedImportPreview_ = {
                {"valid", true},
                {"fileType", QStringLiteral(".classflow 备份包 (v%1)").arg(pkg.manifest.formatVersion)},
                {"semestersCount", preview.semestersCount},
                {"coursesCount", preview.totalCoursesCount},
                {"newCoursesCount", preview.newCoursesCount},
                {"conflictingCoursesCount", preview.conflictingCoursesCount},
                {"eventsCount", preview.calendarEventsCount},
                {"error", QString()},
            };
        } else if (ext == QStringLiteral("ics")) {
            if (!cachedSemester_) throw std::runtime_error("请先创建学期后再导入 ICS");
            std::string content(raw.constData(), static_cast<size_t>(raw.size()));
            ICSImporter importer(cachedSemester_->timeZone);
            auto rawEvents = importer.parseICS(content);
            auto courses = importer.convertToCourses(rawEvents, *cachedSemester_);
            auto calEvents = CalendarEventICSMetadata::events(content);
            staged.fileType = "ics";
            staged.importedCourses = courses;
            staged.importedEvents = calEvents;
            stagedImport_ = std::move(staged);
            cachedImportPreview_ = {
                {"valid", true},
                {"fileType", QStringLiteral(".ics 日历文件")},
                {"semestersCount", 0},
                {"coursesCount", static_cast<int>(courses.size())},
                {"newCoursesCount", static_cast<int>(courses.size())},
                {"conflictingCoursesCount", 0},
                {"eventsCount", static_cast<int>(calEvents.size())},
                {"error", QString()},
            };
        } else {
            if (!cachedSemester_) throw std::runtime_error("请先创建学期后再导入 JSON");
            std::string content(raw.constData(), static_cast<size_t>(raw.size()));
            OpenFormatCourseImporter importer;
            auto res = importer.parse(content, cachedSemester_->id);
            staged.fileType = "open_json";
            staged.importedCourses = res.courses;
            staged.importedSections = res.parsedSections;
            stagedImport_ = std::move(staged);
            cachedImportPreview_ = {
                {"valid", true},
                {"fileType", QString::fromStdString(res.detectedFormat)},
                {"semestersCount", 0},
                {"coursesCount", static_cast<int>(res.courses.size())},
                {"newCoursesCount", static_cast<int>(res.courses.size())},
                {"conflictingCoursesCount", 0},
                {"eventsCount", 0},
                {"error", QString()},
            };
        }
        emit importPreviewChanged();
        return true;
    } catch (const std::exception& e) {
        stagedImport_.reset();
        cachedImportPreview_ = {
            {"valid", false},
            {"error", QString::fromUtf8(e.what())},
        };
        emit importPreviewChanged();
        setToast(QString::fromUtf8(e.what()), true);
        return false;
    }
}

bool AppState::confirmStagedImport() {
    if (!stagedImport_) return false;
    if (stagedImport_->fileType == "backup" && stagedImport_->backupPackage) {
        const auto& pkg = *stagedImport_->backupPackage;
        for (const auto& sem : pkg.semesters) {
            auto it = std::find_if(payload_.semesters.begin(), payload_.semesters.end(),
                                   [&](const Semester& s) { return s.id == sem.id; });
            if (it == payload_.semesters.end()) payload_.semesters.push_back(sem);
            else *it = sem;
        }
        for (const auto& c : pkg.courses) {
            auto it = std::find_if(payload_.courses.begin(), payload_.courses.end(),
                                   [&](const Course& x) { return x.id == c.id; });
            if (it == payload_.courses.end()) payload_.courses.push_back(c);
            else *it = c;
        }
        for (const auto& ex : pkg.exceptions) {
            auto it = std::find_if(payload_.exceptions.begin(), payload_.exceptions.end(),
                                   [&](const ScheduleException& x) { return x.id == ex.id; });
            if (it == payload_.exceptions.end()) payload_.exceptions.push_back(ex);
            else *it = ex;
        }
        for (const auto& ev : pkg.calendarEvents) {
            auto it = std::find_if(payload_.calendarEvents.begin(), payload_.calendarEvents.end(),
                                   [&](const CalendarEvent& x) { return x.id == ev.id; });
            if (it == payload_.calendarEvents.end()) payload_.calendarEvents.push_back(ev);
            else *it = ev;
        }
    } else {
        for (const auto& c : stagedImport_->importedCourses) {
            payload_.courses.push_back(c);
        }
        for (const auto& ev : stagedImport_->importedEvents) {
            auto it = std::find_if(payload_.calendarEvents.begin(), payload_.calendarEvents.end(),
                                   [&](const CalendarEvent& x) { return equalsIgnoreCase(x.id, ev.id); });
            if (it == payload_.calendarEvents.end()) payload_.calendarEvents.push_back(ev);
            else *it = ev;
        }
        if (stagedImport_->importedSections && cachedSemester_) {
            for (auto& s : payload_.semesters) {
                if (s.id == cachedSemester_->id) {
                    s.sections = *stagedImport_->importedSections;
                    break;
                }
            }
        }
    }
    stagedImport_.reset();
    cachedImportPreview_.clear();
    emit importPreviewChanged();
    saveAndRefresh(true, true);
    setToast(QStringLiteral("导入成功"));
    return true;
}

void AppState::cancelStagedImport() {
    stagedImport_.reset();
    cachedImportPreview_.clear();
    emit importPreviewChanged();
}

bool AppState::exportIcsFile(const QString& localPathOrUrl) {
    if (!cachedSemester_) return false;
    flushPendingSettingsSave();
    QString path = toLocalPath(localPathOrUrl);
    Semester exportSemester = *cachedSemester_;
    if (!payload_.settings.calendarName.empty()) {
        exportSemester.name = payload_.settings.calendarName;
    }
    std::vector<Course> semCourses;
    std::set<std::string> semScheduleIds;
    for (const auto& course : payload_.courses) {
        if (!equalsIgnoreCase(course.semesterId, exportSemester.id)) continue;
        semCourses.push_back(course);
        for (const auto& schedule : course.schedules) {
            semScheduleIds.insert(toLowerAscii(schedule.id));
        }
    }
    std::vector<ScheduleException> semExceptions;
    for (const auto& ex : payload_.exceptions) {
        if (semScheduleIds.count(toLowerAscii(ex.scheduleId)) > 0) {
            semExceptions.push_back(ex);
        }
    }
    const std::optional<std::string> defaultSemesterId =
        payload_.semesters.empty() ? std::nullopt
                                   : std::optional<std::string>(payload_.semesters.front().id);
    std::vector<CalendarEvent> semEvents;
    for (const auto& ev : payload_.calendarEvents) {
        const bool matches = ev.semesterId.has_value()
                                 ? equalsIgnoreCase(*ev.semesterId, exportSemester.id)
                                 : (defaultSemesterId.has_value() &&
                                    equalsIgnoreCase(*defaultSemesterId, exportSemester.id));
        if (matches) semEvents.push_back(ev);
    }
    ICSExporter exporter(exportSemester.timeZone);
    std::string ics = exporter.exportToICS(exportSemester, semCourses, semExceptions, semEvents);
    try {
        LocalDatabase::atomicWriteFile(std::filesystem::path(path.toStdString()), ics, false);
        setToast(QStringLiteral("已导出 ICS 至 %1").arg(path));
        return true;
    } catch (const std::exception& e) {
        setToast(QString::fromUtf8(e.what()), true);
        return false;
    }
}

bool AppState::exportBackupFile(const QString& localPathOrUrl) {
    flushPendingSettingsSave();
    QString path = toLocalPath(localPathOrUrl);
    try {
        ClassFlowBackupService svc;
        auto bytes = svc.exportBackup(
            payload_.semesters, payload_.courses, payload_.exceptions, {}, payload_.calendarEvents);
        std::string raw(reinterpret_cast<const char*>(bytes.data()), bytes.size());
        LocalDatabase::atomicWriteFile(std::filesystem::path(path.toStdString()), raw, false);
        setToast(QStringLiteral("已导出完整 .classflow 备份至 %1").arg(path));
        return true;
    } catch (const std::exception& e) {
        setToast(QString::fromUtf8(e.what()), true);
        return false;
    }
}

void AppState::previewCancellationCleanup() {
    std::set<std::string> courseSchedIds;
    for (const auto& c : payload_.courses) {
        for (const auto& s : c.schedules) courseSchedIds.insert(s.id);
    }
    auto plan = CalendarCancellationCleanup::preview(
        payload_.calendarEvents, payload_.exceptions, courseSchedIds, std::nullopt, true);
    stagedCleanupPlan_ = plan;
    cleanupPreviewExpiresAt_ = std::chrono::system_clock::now() + std::chrono::minutes(10);

    QVariantList affectedList;
    for (const auto& ev : plan.affectedSeries()) {
        affectedList.push_back(QVariantMap{
            {"id", QString::fromStdString(ev.id)},
            {"title", QString::fromStdString(ev.title)},
            {"excludedCount", static_cast<int>(ev.excludedDates.size())},
        });
    }
    cachedCleanupPreview_ = {
        {"valid", true},
        {"migratedDates", plan.migratedDates},
        {"duplicateRecords", plan.duplicateRecords},
        {"skippedRecords", plan.skippedRecords},
        {"removedCount", static_cast<int>(plan.removed.size())},
        {"changedSeries", plan.changedSeries()},
        {"affectedSeries", affectedList},
    };
    emit maintenanceChanged();
}

bool AppState::applyCancellationCleanup() {
    if (!stagedCleanupPlan_ || std::chrono::system_clock::now() > cleanupPreviewExpiresAt_) {
        setToast(QStringLiteral("维护预览已过期或未生成，请先点击预览"), true);
        return false;
    }
    flushPendingWrites();
    std::set<std::string> currentSchedIds;
    for (const auto& c : payload_.courses) {
        for (const auto& s : c.schedules) currentSchedIds.insert(s.id);
    }
    if (stagedCleanupPlan_->sourceEvents != payload_.calendarEvents ||
        stagedCleanupPlan_->sourceExceptions != payload_.exceptions ||
        stagedCleanupPlan_->courseScheduleIds != currentSchedIds) {
        setToast(QStringLiteral("数据已发生变化，请重新生成预览后再应用"), true);
        return false;
    }
    try {
        auto backupPath = db_.applyCalendarCancellationCleanup(*stagedCleanupPlan_);
        payload_ = db_.load();
        stagedCleanupPlan_.reset();
        cachedCleanupPreview_["valid"] = false;
        cachedCleanupPreview_["backupPath"] = QString::fromStdString(backupPath.string());
        emit maintenanceChanged();
        ++revision_;
        ++payloadGeneration_;
        recomputeAllCaches();
        recomputeLiveClockCaches(true);
        rebuildNotificationsIfAttached();
        updateTraySummary();
        emit dataChanged();
        emit liveClockChanged();
        setToast(QStringLiteral("清理完成，恢复备份已存至 %1").arg(QString::fromStdString(backupPath.filename().string())));
        return true;
    } catch (const std::exception& e) {
        setToast(QString::fromUtf8(e.what()), true);
        return false;
    }
}

std::filesystem::path AppState::cloudSyncConfigPath() const {
    if (db_.isInMemoryWorkspace()) {
        return db_.filePath().parent_path() / "cloud_sync.json";
    }
    QString cfgDir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    if (cfgDir.isEmpty()) cfgDir = QString::fromStdString(db_.filePath().parent_path().string());
    return std::filesystem::path(cfgDir.toStdString()) / "cloud_sync.json";
}

void AppState::loadCloudSyncConfig() {
    QVariantMap cfg = {
        {"provider", QStringLiteral("none")},
        {"endpoint", QStringLiteral("https://s3.cn-east-1.qiniucs.com")},
        {"region", QStringLiteral("cn-east-1")},
        {"bucket", QString()},
        {"pathPrefix", QStringLiteral("classflow-sync/")},
        {"usePathStyle", true},
        {"allowInsecureTls", false},
        {"username", QString()},
        {"accessKey", QString()},
        {"deviceId", QString::fromStdString(generateUuid())},
    };
    std::error_code ec;
    auto p = cloudSyncConfigPath();
    if (std::filesystem::exists(p, ec)) {
        try {
            std::ifstream ifs(p);
            nlohmann::json j = nlohmann::json::parse(ifs);
            auto str = [&](const char* k, const QString& def) {
                return (j.contains(k) && j.at(k).is_string()) ? QString::fromStdString(j.at(k).get<std::string>()) : def;
            };
            cfg["provider"] = str("provider", "none");
            cfg["endpoint"] = str("endpoint", cfg.value("endpoint").toString());
            cfg["region"] = str("region", "cn-east-1");
            cfg["bucket"] = str("bucket", "");
            cfg["pathPrefix"] = str("pathPrefix", "classflow-sync/");
            cfg["username"] = str("username", "");
            cfg["accessKey"] = str("accessKey", "");
            cfg["deviceId"] = str("deviceId", cfg.value("deviceId").toString());
            if (j.contains("usePathStyle") && j.at("usePathStyle").is_boolean()) cfg["usePathStyle"] = j.at("usePathStyle").get<bool>();
            if (j.contains("allowInsecureTls") && j.at("allowInsecureTls").is_boolean()) cfg["allowInsecureTls"] = j.at("allowInsecureTls").get<bool>();
            if (j.contains("localSequence") && j.at("localSequence").is_number_integer()) syncLocalSequence_ = j.at("localSequence").get<int>();
            if (j.contains("stateFingerprint") && j.at("stateFingerprint").is_string()) {
                syncLastPublishedFingerprint_ = j.at("stateFingerprint").get<std::string>();
            }
            if (j.contains("peerSequences") && j.at("peerSequences").is_object()) {
                for (auto& [k, v] : j.at("peerSequences").items()) {
                    if (v.is_number_integer()) syncPeerSequences_[k] = v.get<int>();
                }
            }
        } catch (...) {
        }
    }
    cachedSyncConfig_ = cfg;
    keychainAvailable_ = cfg.value("provider").toString() != QStringLiteral("none");
    if (cfg.value("provider").toString() == QStringLiteral("webdav")) {
        syncStateKey_ = QStringLiteral("configured");
        syncStatusText_ = QStringLiteral("WebDAV 已配置");
    } else if (cfg.value("provider").toString() == QStringLiteral("s3")) {
        syncStateKey_ = QStringLiteral("configured");
        syncStatusText_ = QStringLiteral("S3 对象存储已配置");
    } else {
        syncStateKey_ = QStringLiteral("unconfigured");
        syncStatusText_ = QStringLiteral("未配置云同步");
    }
}

void AppState::saveCloudSyncMetadataLocked() const {
    nlohmann::json peerJson = nlohmann::json::object();
    for (const auto& [k, v] : syncPeerSequences_) peerJson[k] = v;

    nlohmann::json j = {
        {"provider", strVal(cachedSyncConfig_, "provider", "none").toStdString()},
        {"endpoint", strVal(cachedSyncConfig_, "endpoint").toStdString()},
        {"region", strVal(cachedSyncConfig_, "region", "cn-east-1").toStdString()},
        {"bucket", strVal(cachedSyncConfig_, "bucket").toStdString()},
        {"pathPrefix", strVal(cachedSyncConfig_, "pathPrefix", "classflow-sync/").toStdString()},
        {"usePathStyle", boolVal(cachedSyncConfig_, "usePathStyle", true)},
        {"allowInsecureTls", boolVal(cachedSyncConfig_, "allowInsecureTls", false)},
        {"username", strVal(cachedSyncConfig_, "username").toStdString()},
        {"accessKey", strVal(cachedSyncConfig_, "accessKey").toStdString()},
        {"deviceId", strVal(cachedSyncConfig_, "deviceId").toStdString()},
        {"localSequence", syncLocalSequence_},
        {"stateFingerprint", syncLastPublishedFingerprint_},
        {"peerSequences", peerJson},
    };
    LocalDatabase::atomicWriteFile(cloudSyncConfigPath(), j.dump(2), true);
}

bool AppState::saveCloudSyncConfig(const QVariantMap& config, const QString& secret) {
    if (syncInProgress_) {
        ++syncGeneration_;
        syncWatchdogTimer_.stop();
        syncInProgress_ = false;
        pendingCloudAction_ = CloudAction::None;
        if (cloudCredentials_) cloudCredentials_->cancelLoad();
    }

    QVariantMap merged = cachedSyncConfig_;
    for (auto it = config.begin(); it != config.end(); ++it) {
        merged[it.key()] = it.value();
    }
    const QString oldRemote = remoteIdentity(cachedSyncConfig_);
    cachedSyncConfig_ = merged;
    const QString newRemote = remoteIdentity(cachedSyncConfig_);
    if (!oldRemote.isEmpty() && oldRemote != newRemote) {
        // A different endpoint/bucket/prefix is a fresh remote; force one
        // bootstrap publish instead of trusting the previous remote's
        // sequence/fingerprint/peer state.
        syncLastPublishedFingerprint_.clear();
        syncPeerSequences_.clear();
    }
    saveCloudSyncMetadataLocked();

    const QString provider = strVal(cachedSyncConfig_, "provider", "none");
    if (!secret.isEmpty() && (provider == QStringLiteral("webdav") || provider == QStringLiteral("s3"))) {
        SecretStore store;
        QString err;
        QString key = (provider == QStringLiteral("webdav")) ? QStringLiteral("webdav_password")
                                                            : QStringLiteral("s3_secret_key");
        if (!store.saveSecret(key, secret, &err)) {
            syncStateKey_ = QStringLiteral("error");
            syncStatusText_ = QStringLiteral("钥匙串保存失败: %1").arg(err);
            emit syncChanged();
            setToast(syncStatusText_, true);
            return false;
        }
        keychainAvailable_ = true;
        if (cloudCredentials_) cloudCredentials_->cacheSecret(provider, secret);
    } else if (provider == QStringLiteral("none")) {
        keychainAvailable_ = false;
        if (cloudCredentials_) cloudCredentials_->clear();
    }

    syncStateKey_ = (provider == QStringLiteral("none")) ? QStringLiteral("unconfigured") : QStringLiteral("configured");
    syncStatusText_ = (provider == QStringLiteral("none")) ? QStringLiteral("未配置云同步")
                                                           : QStringLiteral("已保存配置（凭据安全存放在系统钥匙串）");
    rescheduleAutoSyncTimer();
    emit syncChanged();
    setToast(syncStatusText_);
    return true;
}

bool AppState::ensureCloudConfigured() {
    const QString provider = strVal(cachedSyncConfig_, "provider", "none");
    if (!provider.isEmpty() && provider != QStringLiteral("none")) return true;
    syncStateKey_ = QStringLiteral("unconfigured");
    syncStatusText_ = QStringLiteral("请先选择并配置 WebDAV 或 S3 云存储");
    emit syncChanged();
    setToast(syncStatusText_, true);
    return false;
}

bool AppState::beginCloudAction(CloudAction action) {
    if (syncInProgress_) return false;
    if (!ensureCloudConfigured()) return false;

    const QString provider = strVal(cachedSyncConfig_, "provider", "none");
    const int generation = ++syncGeneration_;
    pendingCloudAction_ = action;
    syncInProgress_ = true;
    syncStateKey_ = QStringLiteral("syncing");

    if (cloudCredentials_ && cloudCredentials_->hasSecretFor(provider)) {
        startCloudAction(action, generation);
        return true;
    }

    syncStatusText_ = QStringLiteral("正在读取系统钥匙串…");
    emit syncChanged();
    syncWatchdogTimer_.start(30000);
    if (cloudCredentials_) cloudCredentials_->load(provider);
    return true;
}

void AppState::startCloudAction(CloudAction action, int generation) {
    if (generation != syncGeneration_) return;

    pendingCloudAction_ = CloudAction::None;
    const QString provider = strVal(cachedSyncConfig_, "provider", "none");
    const QString secret = cloudCredentials_ ? cloudCredentials_->secretFor(provider) : QString();
    if (secret.isEmpty()) {
        finishCloudSyncFailure(QStringLiteral("云同步凭据尚未加载"), generation);
        return;
    }

    QVariantMap config = cachedSyncConfig_;
    config[QStringLiteral("_secret")] = secret;

    if (action == CloudAction::TestConnection) {
        syncStatusText_ = QStringLiteral("正在测试云连接…");
        emit syncChanged();
        syncWatchdogTimer_.start(45000);
        try {
            auto lifetime = cloudLifetime_;
            std::thread([this, lifetime, config, generation]() {
                try {
                    const auto result = runCloudConnectionTask(config);
                    invokeCloudCallback(lifetime, this, [this, result, generation]() {
                        finishCloudConnectionTest(result.reachable, result.message, generation);
                    });
                } catch (const std::exception& e) {
                    const QString message = QStringLiteral("连接测试失败：%1").arg(QString::fromUtf8(e.what()));
                    invokeCloudCallback(lifetime, this, [this, message, generation]() {
                        finishCloudConnectionTest(false, message, generation);
                    });
                } catch (...) {
                    invokeCloudCallback(lifetime, this, [this, generation]() {
                        finishCloudConnectionTest(false, QStringLiteral("连接测试发生未知错误"), generation);
                    });
                }
            }).detach();
        } catch (const std::exception& e) {
            finishCloudSyncFailure(QStringLiteral("无法启动后台连接测试：%1").arg(QString::fromUtf8(e.what())),
                                   generation);
        }
        return;
    }

    flushPendingWrites();
    const bool forcePull = action == CloudAction::ForcePull;
    syncStatusText_ = forcePull ? QStringLiteral("正在从云端恢复完整数据…")
                                : QStringLiteral("正在同步云端数据…");
    emit syncChanged();
    syncWatchdogTimer_.start(120000);

    DatabasePayload snapshot = payload_;
    const QString deviceId = strVal(cachedSyncConfig_, "deviceId");
    const int localSequence = syncLocalSequence_;
    const auto peerSequences = syncPeerSequences_;
    const std::string lastPublishedFingerprint = syncLastPublishedFingerprint_;
    const int snapshotRevision = revision_;
    const int snapshotGeneration = payloadGeneration_;
    auto lifetime = cloudLifetime_;

    try {
        std::thread([this, lifetime, config, snapshot, deviceId, localSequence, peerSequences,
                     lastPublishedFingerprint, snapshotRevision, snapshotGeneration, generation,
                     forcePull]() mutable {
            try {
                auto result = forcePull
                                  ? runCloudForcePullTask(config, std::move(snapshot),
                                                          deviceId, localSequence)
                                  : runCloudSyncTask(config, std::move(snapshot),
                                                     deviceId, localSequence, peerSequences,
                                                     lastPublishedFingerprint);
                invokeCloudCallback(lifetime, this,
                    [this, result = std::move(result), snapshotRevision, snapshotGeneration,
                     generation]() mutable {
                        if (result.success) {
                            finishCloudSyncSuccess(result.payload, result.localSequence,
                                                   result.peerSequences, result.stateFingerprint,
                                                   result.message, snapshotRevision,
                                                   snapshotGeneration, generation);
                        } else {
                            finishCloudSyncFailure(result.message, generation);
                        }
                    });
            } catch (const std::exception& e) {
                const QString message = QStringLiteral("云同步失败：%1")
                                            .arg(QString::fromUtf8(e.what()));
                invokeCloudCallback(lifetime, this, [this, message, generation]() {
                    finishCloudSyncFailure(message, generation);
                });
            } catch (...) {
                invokeCloudCallback(lifetime, this, [this, generation]() {
                    finishCloudSyncFailure(QStringLiteral("云同步发生未知错误"), generation);
                });
            }
        }).detach();
    } catch (const std::exception& e) {
        finishCloudSyncFailure(QStringLiteral("无法启动后台同步：%1").arg(QString::fromUtf8(e.what())),
                               generation);
    }
}

void AppState::handleCloudCredentialLoaded(const QString& provider, bool ok, const QString& error) {
    if (!syncInProgress_) return;
    if (strVal(cachedSyncConfig_, "provider", "none") != provider) {
        finishCloudSyncFailure(QStringLiteral("云同步配置已变更，请重新操作"), syncGeneration_);
        return;
    }
    if (!ok) {
        keychainAvailable_ = false;
        finishCloudSyncFailure(QStringLiteral("无法读取云同步凭据：%1").arg(error), syncGeneration_);
        return;
    }

    keychainAvailable_ = true;
    const CloudAction action = pendingCloudAction_;
    if (action == CloudAction::None) {
        syncInProgress_ = false;
        syncWatchdogTimer_.stop();
        syncStateKey_ = QStringLiteral("configured");
        syncStatusText_ = QStringLiteral("云同步凭据已加载");
        emit syncChanged();
        return;
    }
    startCloudAction(action, syncGeneration_);
}

void AppState::handleCloudSyncTimeout() {
    if (!syncInProgress_) return;
    ++syncGeneration_;
    syncInProgress_ = false;
    pendingCloudAction_ = CloudAction::None;
    if (cloudCredentials_) cloudCredentials_->cancelLoad();
    syncStateKey_ = QStringLiteral("error");
    syncStatusText_ = QStringLiteral("云同步等待超时，请检查网络或系统钥匙串后重试");
    emit syncChanged();
    setToast(syncStatusText_, true);
}

void AppState::finishCloudSyncSuccess(const DatabasePayload& syncedPayload,
                                      int localSequence,
                                      const std::map<std::string, int>& peerSequences,
                                      const std::string& stateFingerprint,
                                      const QString& message,
                                      int expectedRevision,
                                      int expectedGeneration,
                                      int generation) {
    if (generation != syncGeneration_) return;
    syncWatchdogTimer_.stop();
    syncInProgress_ = false;
    if (revision_ != expectedRevision || payloadGeneration_ != expectedGeneration) {
        // The user edited data while the network task was running. Keep the
        // newer local payload instead of replacing it with the stale snapshot.
        syncStateKey_ = QStringLiteral("error");
        syncStatusText_ = QStringLiteral("同步期间本地有修改，已保留当前数据，请再次同步");
        emit syncChanged();
        setToast(syncStatusText_, true);
        return;
    }
    // Sync only covers shareable entities; retain device-local state.
    DatabasePayload merged = syncedPayload;
    merged.settings = payload_.settings;
    merged.calendarMappings = payload_.calendarMappings;
    merged.activeProfileId = payload_.activeProfileId;
    merged.syncDeviceId = payload_.syncDeviceId;
    merged.syncSequence = payload_.syncSequence;
    merged.syncPeerSequences = payload_.syncPeerSequences;
    merged.focusSession = payload_.focusSession;
    merged.calendarImportReceipts = payload_.calendarImportReceipts;
    payload_ = std::move(merged);
    syncLocalSequence_ = localSequence;
    syncPeerSequences_ = peerSequences;
    syncLastPublishedFingerprint_ = stateFingerprint;
    saveCloudSyncMetadataLocked();
    saveAndRefresh(true, true);
    syncStateKey_ = QStringLiteral("synced");
    syncStatusText_ = message;
    emit syncChanged();
    setToast(message);
}

void AppState::finishCloudSyncFailure(const QString& message, int generation) {
    if (generation != syncGeneration_) return;
    syncWatchdogTimer_.stop();
    syncInProgress_ = false;
    pendingCloudAction_ = CloudAction::None;
    syncStateKey_ = QStringLiteral("error");
    syncStatusText_ = message;
    emit syncChanged();
    setToast(message, true);
}

void AppState::finishCloudConnectionTest(bool reachable, const QString& message, int generation) {
    if (generation != syncGeneration_) return;
    syncWatchdogTimer_.stop();
    syncInProgress_ = false;
    pendingCloudAction_ = CloudAction::None;
    syncStateKey_ = reachable ? QStringLiteral("synced") : QStringLiteral("error");
    syncStatusText_ = message;
    emit syncChanged();
    setToast(message, !reachable);
}

bool AppState::testCloudSyncConnection() {
    return beginCloudAction(CloudAction::TestConnection);
}

bool AppState::triggerCloudSync() {
    return beginCloudAction(CloudAction::Sync);
}

bool AppState::forcePullCloudSync() {
    return beginCloudAction(CloudAction::ForcePull);
}

bool AppState::clearCloudCredentials() {
    ++syncGeneration_;
    syncWatchdogTimer_.stop();
    syncInProgress_ = false;
    pendingCloudAction_ = CloudAction::None;
    if (cloudCredentials_) cloudCredentials_->clear();

    SecretStore store;
    store.deleteSecret(QStringLiteral("webdav_password"));
    store.deleteSecret(QStringLiteral("s3_secret_key"));
    keychainAvailable_ = false;
    const QString provider = strVal(cachedSyncConfig_, "provider", "none");
    syncStateKey_ = (provider == QStringLiteral("none")) ? QStringLiteral("unconfigured")
                                                         : QStringLiteral("error");
    syncStatusText_ = QStringLiteral("已清除系统钥匙串中的云端凭据");
    rescheduleAutoSyncTimer();
    emit syncChanged();
    setToast(syncStatusText_);
    return true;
}

bool AppState::sendDiagnosticNotification() {
    if (!notifications_) return false;
    bool ok = notifications_->sendDiagnosticAlert();
    setToast(ok ? QStringLiteral("已向 D-Bus 发送验收通知") : QStringLiteral("D-Bus 通知服务不可用"), !ok);
    return ok;
}

void AppState::refreshNotificationPlan() {
    if (!notifications_) return;
    rebuildNotificationsIfAttached();
    setToast(QStringLiteral("已重新载入待发送通知计划"));
}

void AppState::cancelAllScheduledNotifications() {
    if (!notifications_) return;
    notifications_->cancelAll();
    setToast(QStringLiteral("已取消全部待发送提醒"));
}

bool AppState::notificationsAvailable() const {
    return notifications_ && notifications_->isDBusDaemonAvailable();
}

void AppState::refreshNotificationsAvailability() {
    if (notifications_) {
        notifications_->refreshDBusDaemonAvailabilityAsync();
    }
}

QString AppState::mcpBinaryPath() const {
    if (!cachedMcpBinaryPath_.isEmpty()) return cachedMcpBinaryPath_;
    QString appDir = QCoreApplication::applicationDirPath();
    if (!appDir.isEmpty() && QFileInfo::exists(appDir + QStringLiteral("/classflow-mcp"))) {
        cachedMcpBinaryPath_ = appDir + QStringLiteral("/classflow-mcp");
    } else {
        cachedMcpBinaryPath_ = QStringLiteral("/usr/bin/classflow-mcp");
    }
    return cachedMcpBinaryPath_;
}

QString AppState::generateAntigravityMcpJson() const {
    nlohmann::json j = {
        {"mcpServers", {
            {"classflow", {
                {"command", mcpBinaryPath().toStdString()},
                {"args", nlohmann::json::array()},
            }}
        }}
    };
    return QString::fromStdString(j.dump(2));
}

QString AppState::generateWaybarConfigSnippet() const {
    return QStringLiteral(
        "\"custom/classflow\": {\n"
        "  \"exec\": \"classflow --waybar-status\",\n"
        "  \"return-type\": \"json\",\n"
        "  \"interval\": 30,\n"
        "  \"format\": \"{text}\",\n"
        "  \"on-click\": \"classflow\"\n"
        "}");
}

void AppState::copyToClipboard(const QString& text) {
    if (auto* cb = QGuiApplication::clipboard()) {
        cb->setText(text);
        setToast(QStringLiteral("已复制到剪贴板"));
    }
}

void AppState::chooseWallpaperAsync(const QString& localPathOrUrl) {
    QString path = toLocalPath(localPathOrUrl);
    if (wallpaperCache_ && !path.isEmpty()) {
        wallpaperCache_->setActivePath(path);
        wallpaperCache_->requestAsync(path);
    }
    updateSettings({
        {"usePureColorBackground", false},
        {"customBackgroundPath", path},
    });
}

} // namespace classflow
