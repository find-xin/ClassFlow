#include "WindowEffects.h"

#include <KWindowEffects>
#include <QQuickWindow>
#include <QWindow>

WindowEffects::WindowEffects(QObject* parent)
    : QObject(parent)
{
}

bool WindowEffects::blurBehindAvailable() const
{
    return KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind);
}

void WindowEffects::setBlurBehind(QObject* window, bool enabled)
{
    auto* qwindow = qobject_cast<QWindow*>(window);
    if (!qwindow) {
        if (auto* quickWindow = qobject_cast<QQuickWindow*>(window)) {
            qwindow = quickWindow;
        }
    }
    if (!qwindow) return;

    KWindowEffects::enableBlurBehind(qwindow, enabled);
    if (!enabled) {
        KWindowEffects::enableBackgroundContrast(qwindow, false);
    }
}

void WindowEffects::setBackgroundContrast(QObject* window, bool enabled)
{
    auto* qwindow = qobject_cast<QWindow*>(window);
    if (!qwindow) {
        if (auto* quickWindow = qobject_cast<QQuickWindow*>(window)) {
            qwindow = quickWindow;
        }
    }
    if (!qwindow) return;
    KWindowEffects::enableBackgroundContrast(qwindow, enabled, 1.0, 1.0, 1.0);
}
