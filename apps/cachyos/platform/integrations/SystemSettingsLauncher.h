#pragma once

#include <QObject>
#include <QtQml/qqmlregistration.h>

/// Opens the desktop's own settings UI for notification permissions.
///
/// The macOS client exposes the equivalent action in its Notifications
/// settings. On CachyOS the native target is KDE System Settings'
/// notifications KCM; failing that, the KCM shell is an equivalent fallback.
class SystemSettingsLauncher final : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit SystemSettingsLauncher(QObject* parent = nullptr);

    Q_INVOKABLE bool canOpenNotificationSettings() const;
    Q_INVOKABLE bool openNotificationSettings() const;
};
