#include "app/cloud/CloudSyncTasks.h"
#include "app/state/VariantHelpers.h"

#include "core/sync/S3StorageProvider.h"
#include "core/sync/SyncEngine.h"
#include "core/sync/WebDAVStorageProvider.h"

#include <curl/curl.h>
#include <exception>
#include <mutex>

namespace classflow {

namespace {

using detail::boolVal;
using detail::strVal;

void ensureCurlRuntime() {
    static std::once_flag once;
    std::call_once(once, []() { curl_global_init(CURL_GLOBAL_DEFAULT); });
}

} // namespace

std::unique_ptr<StorageProvider> makeConfiguredStorageProvider(const QVariantMap& config,
                                                               QString* errorOut) {
    ensureCurlRuntime();
    const QString provider = strVal(config, "provider", "none");
    if (provider != QStringLiteral("webdav") && provider != QStringLiteral("s3")) {
        if (errorOut) *errorOut = QStringLiteral("请先选择并配置 WebDAV 或 S3 云存储");
        return nullptr;
    }

    const QString secret = strVal(config, "_secret");
    if (secret.isEmpty()) {
        if (errorOut) *errorOut = QStringLiteral("云同步凭据尚未加载");
        return nullptr;
    }

    if (provider == QStringLiteral("webdav")) {
        WebDAVStorageProvider::Configuration cfg;
        cfg.serverURL = strVal(config, "endpoint").toStdString();
        cfg.username = strVal(config, "username").toStdString();
        cfg.password = secret.toStdString();
        cfg.pathPrefix = strVal(config, "pathPrefix", "ClassFlow/").toStdString();
        cfg.allowInsecureTls = boolVal(config, "allowInsecureTls", false);
        return std::make_unique<WebDAVStorageProvider>(cfg);
    }

    if (provider == QStringLiteral("s3")) {
        S3StorageProvider::Configuration cfg;
        cfg.endpoint = strVal(config, "endpoint").toStdString();
        cfg.region = strVal(config, "region", "cn-east-1").toStdString();
        cfg.bucket = strVal(config, "bucket").toStdString();
        cfg.accessKey = strVal(config, "accessKey").toStdString();
        cfg.secretKey = secret.toStdString();
        cfg.pathPrefix = strVal(config, "pathPrefix", "classflow-sync/").toStdString();
        cfg.usePathStyle = boolVal(config, "usePathStyle", true);
        cfg.allowInsecureTls = boolVal(config, "allowInsecureTls", false);
        return std::make_unique<S3StorageProvider>(cfg);
    }

    return nullptr;
}

CloudSyncTaskResult runCloudSyncTask(const QVariantMap& config,
                                     DatabasePayload payload,
                                     const QString& deviceId,
                                     int localSequence,
                                     const std::map<std::string, int>& peerSequences,
                                     const std::string& lastPublishedStateFingerprint) {
    QString configError;
    auto provider = makeConfiguredStorageProvider(config, &configError);
    if (!provider) {
        CloudSyncTaskResult result;
        result.payload = std::move(payload);
        result.localSequence = localSequence;
        result.peerSequences = peerSequences;
        result.stateFingerprint = lastPublishedStateFingerprint;
        result.message = configError;
        return result;
    }
    return runCloudSyncTask(*provider, std::move(payload), deviceId,
                            localSequence, peerSequences, lastPublishedStateFingerprint);
}

CloudSyncTaskResult runCloudSyncTask(StorageProvider& provider,
                                     DatabasePayload payload,
                                     const QString& deviceId,
                                     int localSequence,
                                     const std::map<std::string, int>& peerSequences,
                                     const std::string& lastPublishedStateFingerprint) {
    CloudSyncTaskResult result;
    result.payload = std::move(payload);
    result.localSequence = localSequence;
    result.peerSequences = peerSequences;

    try {
        SyncEngine engine(deviceId.toStdString(), "CachyOS Desktop",
                          localSequence, peerSequences, lastPublishedStateFingerprint);
        engine.queueInitialDataIfNeeded(
            result.payload.courses, result.payload.exceptions, result.payload.semesters,
            result.payload.calendarEvents, result.payload.pomodoroTasks,
            result.payload.pomodoroRecords, result.payload.timetableProfiles);
        auto summary = engine.executeSync(
            provider,
            result.payload.courses, result.payload.exceptions, result.payload.semesters,
            result.payload.calendarEvents, result.payload.pomodoroTasks,
            result.payload.pomodoroRecords, result.payload.timetableProfiles,
            result.payload.tombstones);
        result.localSequence = engine.latestSequence();
        result.peerSequences = engine.peerSequenceSnapshot();
        result.stateFingerprint = engine.lastPublishedStateFingerprint();
        result.success = true;
        result.message = QStringLiteral("同步成功：上传 %1，拉取 %2")
                             .arg(summary.uploadedOperationsCount)
                             .arg(summary.downloadedPeerOperationsCount);
    } catch (const std::exception& e) {
        result.success = false;
        result.message = QStringLiteral("同步失败：%1").arg(QString::fromUtf8(e.what()));
    }
    return result;
}

CloudSyncTaskResult runCloudForcePullTask(const QVariantMap& config,
                                          DatabasePayload payload,
                                          const QString& deviceId,
                                          int localSequence) {
    QString configError;
    auto provider = makeConfiguredStorageProvider(config, &configError);
    if (!provider) {
        CloudSyncTaskResult result;
        result.payload = std::move(payload);
        result.localSequence = localSequence;
        result.message = configError;
        return result;
    }
    return runCloudForcePullTask(*provider, std::move(payload), deviceId, localSequence);
}

CloudSyncTaskResult runCloudForcePullTask(StorageProvider& provider,
                                          DatabasePayload payload,
                                          const QString& deviceId,
                                          int localSequence) {
    CloudSyncTaskResult result;
    result.payload = std::move(payload);
    result.localSequence = localSequence;

    try {
        SyncEngine engine(deviceId.toStdString(), "CachyOS Desktop", localSequence, {});
        engine.executeForcePull(
            provider,
            result.payload.courses, result.payload.exceptions, result.payload.semesters,
            result.payload.calendarEvents, result.payload.pomodoroTasks,
            result.payload.pomodoroRecords, result.payload.timetableProfiles,
            result.payload.tombstones);
        result.localSequence = engine.latestSequence();
        result.peerSequences = engine.peerSequenceSnapshot();
        result.stateFingerprint = engine.lastPublishedStateFingerprint();
        result.success = true;
        result.message = QStringLiteral("已从云端全量恢复最新数据");
    } catch (const std::exception& e) {
        result.success = false;
        result.message = QStringLiteral("云端恢复失败：%1").arg(QString::fromUtf8(e.what()));
    }
    return result;
}

CloudConnectionTaskResult runCloudConnectionTask(const QVariantMap& config) {
    QString configError;
    auto provider = makeConfiguredStorageProvider(config, &configError);
    if (!provider) {
        CloudConnectionTaskResult result;
        result.message = configError;
        return result;
    }
    return runCloudConnectionTask(*provider);
}

CloudConnectionTaskResult runCloudConnectionTask(StorageProvider& provider) {
    CloudConnectionTaskResult result;
    try {
        auto health = provider.testConnection();
        result.reachable = health.isReachable;
        result.message = QString::fromStdString(health.message);
    } catch (const std::exception& e) {
        result.reachable = false;
        result.message = QStringLiteral("连接测试失败：%1").arg(QString::fromUtf8(e.what()));
    }
    return result;
}

} // namespace classflow
