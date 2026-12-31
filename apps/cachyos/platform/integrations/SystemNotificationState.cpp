#include "SystemNotificationState.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <QVariant>

namespace {
QString notificationConfigPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
           + QStringLiteral("/plasmanotifyrc");
}
} // namespace

SystemNotificationState::SystemNotificationState(QObject* parent)
    : QObject(parent)
{
    configWatcher_ = new QFileSystemWatcher(this);
    debounceTimer_ = new QTimer(this);
    debounceTimer_->setSingleShot(true);
    debounceTimer_->setInterval(250);
    connect(debounceTimer_, &QTimer::timeout, this, [this]() {
        const QString cfgPath = notificationConfigPath();
        const QFileInfo info(cfgPath);
        if (info.exists() && !configWatcher_->files().contains(cfgPath)) {
            configWatcher_->addPath(cfgPath);
            const QString dir = info.absolutePath();
            if (configWatcher_->directories().contains(dir)) {
                configWatcher_->removePath(dir);
            }
        }
        if (info.exists() && info.lastModified() == lastConfigModified_ && info.size() == lastConfigSize_) {
            return;
        }
        refresh();
    });
    const QString cfgPath = notificationConfigPath();
    const QFileInfo cfgInfo(cfgPath);
    if (cfgInfo.exists()) {
        configWatcher_->addPath(cfgPath);
    } else {
        const QString configDir = cfgInfo.absolutePath();
        if (!configDir.isEmpty() && QFileInfo::exists(configDir)) {
            configWatcher_->addPath(configDir);
        }
    }
    connect(configWatcher_, &QFileSystemWatcher::fileChanged, this,
            [this](const QString& path) {
                if (QFileInfo::exists(path) && !configWatcher_->files().contains(path)) {
                    configWatcher_->addPath(path);
                } else if (!QFileInfo::exists(path)) {
                    const QString dir = QFileInfo(path).absolutePath();
                    if (!dir.isEmpty() && QFileInfo::exists(dir) && !configWatcher_->directories().contains(dir)) {
                        configWatcher_->addPath(dir);
                    }
                }
                debounceTimer_->start();
            });
    connect(configWatcher_, &QFileSystemWatcher::directoryChanged, this,
            [this](const QString&) { debounceTimer_->start(); });

    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.isConnected()) {
        // The notification daemon emits PropertiesChanged with the new
        // Inhibited value; refresh() re-reads both daemon and KDE config.
        bus.connect(QStringLiteral("org.freedesktop.Notifications"),
                    QStringLiteral("/org/freedesktop/Notifications"),
                    QStringLiteral("org.freedesktop.DBus.Properties"),
                    QStringLiteral("PropertiesChanged"),
                    this, SLOT(refresh()));
    }

    refresh();
}

bool SystemNotificationState::popupsMuted() const
{
    return daemonInhibited_ || configNotificationsMuted_;
}

bool SystemNotificationState::soundsMuted() const
{
    return configSoundsMuted_;
}

SystemNotificationState::MutedState
SystemNotificationState::readMutedState(const QString& configPath)
{
    QSettings settings(configPath, QSettings::IniFormat);
    settings.beginGroup(QStringLiteral("DoNotDisturb"));
    MutedState state;
    state.notificationsMuted =
        settings.value(QStringLiteral("NotificationsMuted"), false).toBool();
    state.soundsMuted =
        settings.value(QStringLiteral("NotificationSoundsMuted"), false).toBool();
    return state;
}

void SystemNotificationState::refresh()
{
    const bool oldPopups = popupsMuted();
    const bool oldSounds = soundsMuted();

    readPlasmaNotificationConfig();
    if (oldPopups != popupsMuted() || oldSounds != soundsMuted()) {
        emit changed();
    }
    queryNotificationDaemonAsync();
}

void SystemNotificationState::readPlasmaNotificationConfig()
{
    const QString cfgPath = notificationConfigPath();
    const QFileInfo info(cfgPath);
    lastConfigModified_ = info.exists() ? info.lastModified() : QDateTime();
    lastConfigSize_ = info.exists() ? info.size() : -1;
    const MutedState state = readMutedState(cfgPath);
    configNotificationsMuted_ = state.notificationsMuted;
    configSoundsMuted_ = state.soundsMuted;
}

void SystemNotificationState::queryNotificationDaemonAsync()
{
    if (daemonQueryInFlight_) {
        daemonQueryPending_ = true;
        return;
    }

    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        updateDaemonInhibited(false);
        return;
    }

    // Async property read: a hung notification daemon must never freeze the
    // settings window while its "弹窗样式" row is populated.
    QDBusMessage msg = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"),
        QStringLiteral("org.freedesktop.DBus.Properties"),
        QStringLiteral("Get"));
    msg << QStringLiteral("org.freedesktop.Notifications")
        << QStringLiteral("Inhibited");

    daemonQueryInFlight_ = true;
    auto* watcher = new QDBusPendingCallWatcher(bus.asyncCall(msg), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this,
            [this](QDBusPendingCallWatcher* w) {
        daemonQueryInFlight_ = false;
        QDBusPendingReply<QDBusVariant> reply = *w;
        bool inhibited = false;
        if (!reply.isError()) {
            inhibited = reply.value().variant().toBool();
        }
        w->deleteLater();
        updateDaemonInhibited(inhibited);
        if (daemonQueryPending_) {
            daemonQueryPending_ = false;
            queryNotificationDaemonAsync();
        }
    });
}

void SystemNotificationState::updateDaemonInhibited(bool inhibited)
{
    const bool oldPopups = popupsMuted();
    daemonInhibited_ = inhibited;
    if (oldPopups != popupsMuted()) {
        emit changed();
    }
}
