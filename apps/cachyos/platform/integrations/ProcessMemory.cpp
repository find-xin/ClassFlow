#include "ProcessMemory.h"

#include <QCoreApplication>
#include <QEvent>
#include <QQmlEngine>
#include <QTimer>

#if defined(__GLIBC__)
#include <malloc.h>
#endif

ProcessMemory::ProcessMemory(QObject* parent)
    : QObject(parent)
{
}

bool ProcessMemory::trim()
{
#if defined(__GLIBC__)
    return malloc_trim(0) != 0;
#else
    return false;
#endif
}

void ProcessMemory::scheduleCleanup()
{
    // Run from the event loop, after the Loader's queued destroy events have
    // actually executed. Collecting while a page's tree is still pending
    // leaves its JS wrappers and heap allocations alive until a later cycle.
    QTimer::singleShot(0, this, [this]() {
        if (QCoreApplication::closingDown()) return;
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
        if (auto* engine = qmlEngine(this)) {
            engine->collectGarbage();
        }
        QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
        trim();
    });
}
