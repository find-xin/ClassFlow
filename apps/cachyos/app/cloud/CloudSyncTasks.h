#pragma once

#include "core/models/DatabasePayload.h"
#include "core/sync/StorageProvider.h"

#include <QString>
#include <QVariantMap>
#include <map>
#include <memory>
#include <string>

namespace classflow {

/// Result of a background cloud operation. Network and keychain access never
/// touch AppState on the worker thread; the caller applies this result on the
/// UI thread.
struct CloudSyncTaskResult {
    bool success = false;
    DatabasePayload payload;
    int localSequence = 0;
    std::map<std::string, int> peerSequences;
    std::string stateFingerprint;
    QString message;
};

struct CloudConnectionTaskResult {
    bool reachable = false;
    QString message;
};

/// Builds the configured provider. Reads the system keychain synchronously,
/// so call this from a worker thread only.
std::unique_ptr<StorageProvider> makeConfiguredStorageProvider(const QVariantMap& config,
                                                               QString* errorOut);

CloudSyncTaskResult runCloudSyncTask(const QVariantMap& config,
                                     DatabasePayload payload,
                                     const QString& deviceId,
                                     int localSequence,
                                     const std::map<std::string, int>& peerSequences,
                                     const std::string& lastPublishedStateFingerprint = {});

/// Provider-injected overload used by tests and by the config overload above.
CloudSyncTaskResult runCloudSyncTask(StorageProvider& provider,
                                     DatabasePayload payload,
                                     const QString& deviceId,
                                     int localSequence,
                                     const std::map<std::string, int>& peerSequences,
                                     const std::string& lastPublishedStateFingerprint = {});

CloudSyncTaskResult runCloudForcePullTask(const QVariantMap& config,
                                          DatabasePayload payload,
                                          const QString& deviceId,
                                          int localSequence);

CloudSyncTaskResult runCloudForcePullTask(StorageProvider& provider,
                                          DatabasePayload payload,
                                          const QString& deviceId,
                                          int localSequence);

CloudConnectionTaskResult runCloudConnectionTask(const QVariantMap& config);

CloudConnectionTaskResult runCloudConnectionTask(StorageProvider& provider);

} // namespace classflow
