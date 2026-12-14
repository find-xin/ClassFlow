#pragma once

#include <QString>
#include <functional>
#include <optional>
#include <string>

class QObject;

namespace classflow {

class SecretStore {
public:
    explicit SecretStore(QString serviceName = QStringLiteral("org.classflow.credentials"));

    const QString& serviceName() const { return serviceName_; }

    bool saveSecret(const QString& account, const QString& secret, QString* errorOut = nullptr) const;
    std::optional<QString> readSecret(const QString& account, QString* errorOut = nullptr) const;

    /// Non-blocking Secret Service read. The job lives in the caller's thread
    /// (the GUI thread); the callback is invoked from that thread's event loop.
    /// Never use the blocking readSecret() on a worker thread: QtKeychain's
    /// global job executor is main-thread affine.
    void readSecretAsync(const QString& account,
                         QObject* context,
                         std::function<void(std::optional<QString>, QString)> callback) const;
    bool deleteSecret(const QString& account, QString* errorOut = nullptr) const;

    bool saveSecretUtf8(const std::string& account, const std::string& secret, std::string* errorOut = nullptr) const;
    std::optional<std::string> readSecretUtf8(const std::string& account, std::string* errorOut = nullptr) const;
    bool deleteSecretUtf8(const std::string& account, std::string* errorOut = nullptr) const;

private:
    QString serviceName_;
};

} // namespace classflow
