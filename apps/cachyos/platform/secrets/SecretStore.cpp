#include "platform/secrets/SecretStore.h"

#include <QEventLoop>
#include <QTimer>
#include <memory>
#include <qt6keychain/keychain.h>

namespace classflow {

namespace {

constexpr int kKeychainTimeoutMs = 10000;

bool runKeychainJob(QKeychain::Job* job, QString* errorOut) {
    job->setAutoDelete(false);
    job->setInsecureFallback(false);

    QEventLoop loop;
    auto timedOut = std::make_shared<bool>(false);
    QTimer timer;
    timer.setSingleShot(true);

    QObject::connect(job, &QKeychain::Job::finished, &loop, &QEventLoop::quit);
    QObject::connect(job, &QKeychain::Job::finished, job, [job, timedOut]() {
        if (*timedOut) job->deleteLater();
    });
    QObject::connect(&timer, &QTimer::timeout, &loop, [&loop, timedOut]() {
        *timedOut = true;
        loop.quit();
    });

    timer.start(kKeychainTimeoutMs);
    job->start();
    loop.exec();
    timer.stop();

    if (*timedOut) {
        if (errorOut) *errorOut = QStringLiteral("Secret Service timed out");
        return false;
    }
    const bool ok = (job->error() == QKeychain::NoError);
    if (!ok && errorOut) *errorOut = job->errorString();
    job->deleteLater();
    return ok;
}

} // namespace

SecretStore::SecretStore(QString serviceName)
    : serviceName_(std::move(serviceName)) {}

bool SecretStore::saveSecret(const QString& account, const QString& secret, QString* errorOut) const {
    auto* job = new QKeychain::WritePasswordJob(serviceName_);
    job->setKey(account);
    job->setTextData(secret);
    return runKeychainJob(job, errorOut);
}

std::optional<QString> SecretStore::readSecret(const QString& account, QString* errorOut) const {
    auto* job = new QKeychain::ReadPasswordJob(serviceName_);
    job->setKey(account);
    job->setAutoDelete(false);
    job->setInsecureFallback(false);

    QEventLoop loop;
    auto timedOut = std::make_shared<bool>(false);
    QTimer timer;
    timer.setSingleShot(true);
    QObject::connect(job, &QKeychain::Job::finished, &loop, &QEventLoop::quit);
    QObject::connect(job, &QKeychain::Job::finished, job, [job, timedOut]() {
        if (*timedOut) job->deleteLater();
    });
    QObject::connect(&timer, &QTimer::timeout, &loop, [&loop, timedOut]() {
        *timedOut = true;
        loop.quit();
    });
    timer.start(kKeychainTimeoutMs);
    job->start();
    loop.exec();
    timer.stop();

    if (*timedOut) {
        if (errorOut) *errorOut = QStringLiteral("Secret Service timed out");
        return std::nullopt;
    }
    if (job->error() == QKeychain::EntryNotFound) {
        job->deleteLater();
        return std::nullopt;
    }
    if (job->error() != QKeychain::NoError) {
        if (errorOut) *errorOut = job->errorString();
        job->deleteLater();
        return std::nullopt;
    }
    QString data = job->textData();
    job->deleteLater();
    return data;
}

void SecretStore::readSecretAsync(const QString& account,
                                  QObject* context,
                                  std::function<void(std::optional<QString>, QString)> callback) const {
    if (!context) {
        if (callback) callback(std::nullopt, QStringLiteral("SecretStore: null context"));
        return;
    }
    auto* job = new QKeychain::ReadPasswordJob(serviceName_, context);
    job->setKey(account);
    job->setAutoDelete(false);
    job->setInsecureFallback(false);
    auto completed = std::make_shared<bool>(false);
    auto sharedCallback = std::make_shared<std::function<void(std::optional<QString>, QString)>>(std::move(callback));

    QTimer::singleShot(kKeychainTimeoutMs, context, [completed, sharedCallback]() {
        if (*completed) return;
        *completed = true;
        if (*sharedCallback) (*sharedCallback)(std::nullopt, QStringLiteral("Secret Service timed out"));
    });

    QObject::connect(job, &QKeychain::Job::finished, context,
                     [job, completed, sharedCallback]() {
        if (*completed) {
            job->deleteLater();
            return;
        }
        *completed = true;
        std::optional<QString> value;
        QString error;
        if (job->error() == QKeychain::NoError) {
            value = job->textData();
        } else if (job->error() != QKeychain::EntryNotFound) {
            error = job->errorString();
        }
        if (*sharedCallback) (*sharedCallback)(value, error);
        job->deleteLater();
    });
    job->start();
}

bool SecretStore::deleteSecret(const QString& account, QString* errorOut) const {
    auto* job = new QKeychain::DeletePasswordJob(serviceName_);
    job->setKey(account);
    job->setAutoDelete(false);
    job->setInsecureFallback(false);

    QEventLoop loop;
    auto timedOut = std::make_shared<bool>(false);
    QTimer timer;
    timer.setSingleShot(true);
    QObject::connect(job, &QKeychain::Job::finished, &loop, &QEventLoop::quit);
    QObject::connect(job, &QKeychain::Job::finished, job, [job, timedOut]() {
        if (*timedOut) job->deleteLater();
    });
    QObject::connect(&timer, &QTimer::timeout, &loop, [&loop, timedOut]() {
        *timedOut = true;
        loop.quit();
    });
    timer.start(kKeychainTimeoutMs);
    job->start();
    loop.exec();
    timer.stop();

    if (*timedOut) {
        if (errorOut) *errorOut = QStringLiteral("Secret Service timed out");
        return false;
    }
    if (job->error() == QKeychain::NoError || job->error() == QKeychain::EntryNotFound) {
        job->deleteLater();
        return true;
    }
    if (errorOut) *errorOut = job->errorString();
    job->deleteLater();
    return false;
}

bool SecretStore::saveSecretUtf8(const std::string& account, const std::string& secret, std::string* errorOut) const {
    QString qErr;
    bool ok = saveSecret(QString::fromUtf8(account.data(), static_cast<qsizetype>(account.size())),
                         QString::fromUtf8(secret.data(), static_cast<qsizetype>(secret.size())),
                         errorOut ? &qErr : nullptr);
    if (!ok && errorOut) *errorOut = qErr.toStdString();
    return ok;
}

std::optional<std::string> SecretStore::readSecretUtf8(const std::string& account, std::string* errorOut) const {
    QString qErr;
    auto res = readSecret(QString::fromUtf8(account.data(), static_cast<qsizetype>(account.size())),
                          errorOut ? &qErr : nullptr);
    if (!res) {
        if (errorOut && !qErr.isEmpty()) *errorOut = qErr.toStdString();
        return std::nullopt;
    }
    return res->toStdString();
}

bool SecretStore::deleteSecretUtf8(const std::string& account, std::string* errorOut) const {
    QString qErr;
    bool ok = deleteSecret(QString::fromUtf8(account.data(), static_cast<qsizetype>(account.size())),
                           errorOut ? &qErr : nullptr);
    if (!ok && errorOut) *errorOut = qErr.toStdString();
    return ok;
}

} // namespace classflow
