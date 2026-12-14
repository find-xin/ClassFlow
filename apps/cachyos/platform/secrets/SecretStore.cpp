#include "platform/secrets/SecretStore.h"

#include <QEventLoop>
#include <QTimer>
#include <qt6keychain/keychain.h>

namespace classflow {

namespace {

constexpr int kKeychainTimeoutMs = 10000;

bool runKeychainJob(QKeychain::Job* job, QString* errorOut) {
    job->setAutoDelete(false);
    job->setInsecureFallback(false);

    QEventLoop loop;
    bool timedOut = false;
    QTimer timer;
    timer.setSingleShot(true);

    QObject::connect(job, &QKeychain::Job::finished, &loop, &QEventLoop::quit);
    QObject::connect(&timer, &QTimer::timeout, &loop, [&]() {
        timedOut = true;
        loop.quit();
    });

    timer.start(kKeychainTimeoutMs);
    job->start();
    loop.exec();
    timer.stop();

    if (timedOut) {
        if (errorOut) *errorOut = QStringLiteral("Secret Service timed out");
        return false;
    }
    if (job->error() != QKeychain::NoError) {
        if (errorOut) *errorOut = job->errorString();
        return false;
    }
    return true;
}

} // namespace

SecretStore::SecretStore(QString serviceName)
    : serviceName_(std::move(serviceName)) {}

bool SecretStore::saveSecret(const QString& account, const QString& secret, QString* errorOut) const {
    QKeychain::WritePasswordJob job(serviceName_);
    job.setKey(account);
    job.setTextData(secret);
    return runKeychainJob(&job, errorOut);
}

std::optional<QString> SecretStore::readSecret(const QString& account, QString* errorOut) const {
    QKeychain::ReadPasswordJob job(serviceName_);
    job.setKey(account);
    job.setAutoDelete(false);
    job.setInsecureFallback(false);

    QEventLoop loop;
    bool timedOut = false;
    QTimer timer;
    timer.setSingleShot(true);
    QObject::connect(&job, &QKeychain::Job::finished, &loop, &QEventLoop::quit);
    QObject::connect(&timer, &QTimer::timeout, &loop, [&]() {
        timedOut = true;
        loop.quit();
    });
    timer.start(kKeychainTimeoutMs);
    job.start();
    loop.exec();
    timer.stop();

    if (timedOut) {
        if (errorOut) *errorOut = QStringLiteral("Secret Service timed out");
        return std::nullopt;
    }
    if (job.error() == QKeychain::EntryNotFound) {
        return std::nullopt;
    }
    if (job.error() != QKeychain::NoError) {
        if (errorOut) *errorOut = job.errorString();
        return std::nullopt;
    }
    return job.textData();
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
    QObject::connect(job, &QKeychain::Job::finished, context,
                     [job, callback = std::move(callback)]() {
        std::optional<QString> value;
        QString error;
        if (job->error() == QKeychain::NoError) {
            value = job->textData();
        } else if (job->error() != QKeychain::EntryNotFound) {
            error = job->errorString();
        }
        if (callback) callback(value, error);
        job->deleteLater();
    });
    job->start();
}

bool SecretStore::deleteSecret(const QString& account, QString* errorOut) const {
    QKeychain::DeletePasswordJob job(serviceName_);
    job.setKey(account);
    job.setAutoDelete(false);
    job.setInsecureFallback(false);

    QEventLoop loop;
    bool timedOut = false;
    QTimer timer;
    timer.setSingleShot(true);
    QObject::connect(&job, &QKeychain::Job::finished, &loop, &QEventLoop::quit);
    QObject::connect(&timer, &QTimer::timeout, &loop, [&]() {
        timedOut = true;
        loop.quit();
    });
    timer.start(kKeychainTimeoutMs);
    job.start();
    loop.exec();
    timer.stop();

    if (timedOut) {
        if (errorOut) *errorOut = QStringLiteral("Secret Service timed out");
        return false;
    }
    if (job.error() == QKeychain::NoError || job.error() == QKeychain::EntryNotFound) {
        return true;
    }
    if (errorOut) *errorOut = job.errorString();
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
