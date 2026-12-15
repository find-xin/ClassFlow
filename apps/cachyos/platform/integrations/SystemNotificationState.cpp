#include "SystemNotificationState.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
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

void SystemNotificationState::refresh()
{
    const bool oldPopups = popupsMuted();
    const bool oldSounds = soundsMuted();

    readPlasmaNotificationConfig();
    readNotificationDaemonInhibited();

    if (oldPopups != popupsMuted() || oldSounds != soundsMuted()) {
        emit changed();
    }
}

void SystemNotificationState::readPlasmaNotificationConfig()
{
    QSettings settings(notificationConfigPath(), QSettings::IniFormat);
    settings.beginGroup(QStringLiteral("DoNotDisturb"));
    configNotificationsMuted_ =
        settings.value(QStringLiteral("NotificationsMuted"), false).toBool();
    configSoundsMuted_ =
        settings.value(QStringLiteral("NotificationSoundsMuted"), false).toBool();
}

void SystemNotificationState::readNotificationDaemonInhibited()
{
    daemonInhibited_ = false;

    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.interface()) return;
    if (!bus.interface()->isServiceRegistered(
            QStringLiteral("org.freedesktop.Notifications"))) {
        return;
    }

    QDBusInterface notifications(
        QStringLiteral("org.freedesktop.Notifications"),
        QStringLiteral("/org/freedesktop/Notifications"),
        QStringLiteral("org.freedesktop.Notifications"), bus);
    if (!notifications.isValid()) return;

    const QVariant inhibited = notifications.property("Inhibited");
    daemonInhibited_ = inhibited.isValid() && inhibited.toBool();
}
