#pragma once

#include <QObject>
#include <QString>

namespace classflow {

/// In-memory cache for cloud credentials. Secrets are read from the system
/// keychain asynchronously on the GUI thread and are never written to the
/// database or cloud sync metadata. Worker threads receive a short-lived copy
/// when a sync task is launched.
class CloudCredentialStore : public QObject {
    Q_OBJECT

public:
    explicit CloudCredentialStore(QObject* parent = nullptr);

    bool hasSecretFor(const QString& provider) const;
    QString secretFor(const QString& provider) const;

    /// Starts a non-blocking keychain read when the provider is configured and
    /// no secret is cached yet. Emits loadFinished() exactly once per request.
    void load(const QString& provider);

    /// Call after the user successfully saves a new secret.
    void cacheSecret(const QString& provider, const QString& secret);

    /// Abandons the current asynchronous read. Its callback is ignored; a new
    /// load() may start immediately.
    void cancelLoad();

    void clear();

signals:
    void loadFinished(const QString& provider, bool ok, const QString& error);

private:
    static QString accountFor(const QString& provider);
    void storeFor(const QString& provider, const QString& secret);

    QString webDavPassword_;
    QString s3SecretKey_;
    bool loading_ = false;
    QString loadingProvider_;
    int requestId_ = 0;
};

} // namespace classflow
