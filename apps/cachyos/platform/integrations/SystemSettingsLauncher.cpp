#include "SystemSettingsLauncher.h"

#include <QProcess>
#include <QStandardPaths>

namespace {
QString findFirstExecutable(const QStringList& candidates, QString* resolved)
{
    for (const QString& candidate : candidates) {
        const QString path = QStandardPaths::findExecutable(candidate);
        if (!path.isEmpty()) {
            if (resolved) *resolved = candidate;
            return path;
        }
    }
    return {};
}
} // namespace

SystemSettingsLauncher::SystemSettingsLauncher(QObject* parent)
    : QObject(parent)
{
}

bool SystemSettingsLauncher::canOpenNotificationSettings() const
{
    QString executable;
    return !findFirstExecutable({QStringLiteral("systemsettings"),
                                 QStringLiteral("kcmshell6")}, &executable).isEmpty();
}

bool SystemSettingsLauncher::openNotificationSettings() const
{
    QString executable;
    const QString path = findFirstExecutable({QStringLiteral("systemsettings"),
                                              QStringLiteral("kcmshell6")}, &executable);
    if (path.isEmpty()) return false;

    // Both Plasma 6 entry points accept the KCM identifier as the module.
    return QProcess::startDetached(path, {QStringLiteral("kcm_notifications")});
}
