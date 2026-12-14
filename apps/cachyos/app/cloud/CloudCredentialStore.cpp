#include "app/cloud/CloudCredentialStore.h"

#include "platform/secrets/SecretStore.h"

namespace classflow {

CloudCredentialStore::CloudCredentialStore(QObject* parent) : QObject(parent) {}

QString CloudCredentialStore::accountFor(const QString& provider) {
    if (provider == QStringLiteral("webdav")) return QStringLiteral("webdav_password");
    if (provider == QStringLiteral("s3")) return QStringLiteral("s3_secret_key");
    return {};
}

bool CloudCredentialStore::hasSecretFor(const QString& provider) const {
    if (provider == QStringLiteral("webdav")) return !webDavPassword_.isEmpty();
    if (provider == QStringLiteral("s3")) return !s3SecretKey_.isEmpty();
    return false;
}

QString CloudCredentialStore::secretFor(const QString& provider) const {
    if (provider == QStringLiteral("webdav")) return webDavPassword_;
    if (provider == QStringLiteral("s3")) return s3SecretKey_;
    return {};
}

void CloudCredentialStore::storeFor(const QString& provider, const QString& secret) {
    if (provider == QStringLiteral("webdav")) {
        webDavPassword_ = secret;
    } else if (provider == QStringLiteral("s3")) {
        s3SecretKey_ = secret;
    }
}

void CloudCredentialStore::load(const QString& provider) {
    const QString account = accountFor(provider);
    if (account.isEmpty() || hasSecretFor(provider) || loading_) return;

    loading_ = true;
    loadingProvider_ = provider;
    const int requestId = ++requestId_;
    SecretStore store;
    store.readSecretAsync(account, this,
                          [this, provider, requestId](std::optional<QString> value, QString error) {
        if (requestId != requestId_) return;
        loading_ = false;
        const bool ok = value.has_value() && !value->isEmpty();
        if (ok) storeFor(provider, *value);
        emit loadFinished(provider, ok, ok ? QString() : (error.isEmpty()
                                                          ? QStringLiteral("系统钥匙串中未找到凭据")
                                                          : error));
    });
}

void CloudCredentialStore::cacheSecret(const QString& provider, const QString& secret) {
    if (!secret.isEmpty()) storeFor(provider, secret);
}

void CloudCredentialStore::cancelLoad() {
    ++requestId_;
    loading_ = false;
    loadingProvider_.clear();
}

void CloudCredentialStore::clear() {
    cancelLoad();
    webDavPassword_.clear();
    s3SecretKey_.clear();
}

} // namespace classflow
