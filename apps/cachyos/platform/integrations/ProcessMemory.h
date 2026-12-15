#pragma once

#include <QObject>
#include <QtQml/qqmlregistration.h>

/// Process-level memory housekeeping for the long-lived Qt client.
///
/// QML page/dialog unloading destroys the heavy object trees, but glibc keeps
/// freed arena pages resident. Calling trim() after those unloads returns the
/// free heap pages to the kernel without changing application behaviour.
class ProcessMemory final : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit ProcessMemory(QObject* parent = nullptr);

    Q_INVOKABLE bool trim();
};
