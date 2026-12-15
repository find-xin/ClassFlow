#pragma once

#include <QObject>
#include <QtQml/qqmlregistration.h>

class QFileSystemWatcher;

/// Read-only state of the desktop notification service.
///
/// The macOS client shows the system notification popup style and sound
/// status alongside the authorization row. On KDE these are exposed by the
/// notification daemon's Inhibited property and the public plasmanotifyrc
/// configuration. This class surfaces those real values; it never changes
/// user settings.
class SystemNotificationState final : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool popupsMuted READ popupsMuted NOTIFY changed)
    Q_PROPERTY(bool soundsMuted READ soundsMuted NOTIFY changed)

public:
    explicit SystemNotificationState(QObject* parent = nullptr);

    bool popupsMuted() const;
    bool soundsMuted() const;

public slots:
    void refresh();

signals:
    void changed();

private:
    void readPlasmaNotificationConfig();
    void readNotificationDaemonInhibited();

    QFileSystemWatcher* configWatcher_ = nullptr;
    bool daemonInhibited_ = false;
    bool configNotificationsMuted_ = false;
    bool configSoundsMuted_ = false;
};
