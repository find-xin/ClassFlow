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
    const QString configDir = QFileInfo(notificationConfigPath()).absolutePath();
    if (!configDir.isEmpty() && QFileInfo::exists(configDir)) {
        configWatcher_->addPath(configDir);
    }
    connect(configWatcher_, &QFileSystemWatcher::directoryChanged, this,
            [this](const QString&) { refresh(); });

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
    const MutedState state = readMutedState(notificationConfigPath());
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
