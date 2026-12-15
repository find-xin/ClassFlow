#include "WindowEffects.h"

#include <KWindowEffects>
#include <QGuiApplication>
#include <QQuickWindow>
#include <QWindow>

WindowEffects::WindowEffects(QObject* parent)
    : QObject(parent)
{
}

namespace {
bool hasCompositorBlurSupport()
{
    // The offscreen QPA (used by the QML smoke tests) has no platform plugin
    // for KWindowEffects and would just log a warning.
    const QString platform = QGuiApplication::platformName();
    return !platform.contains(QStringLiteral("offscreen"), Qt::CaseInsensitive)
           && !platform.contains(QStringLiteral("minimal"), Qt::CaseInsensitive);
}
} // namespace

bool WindowEffects::blurBehindAvailable() const
{
    if (!hasCompositorBlurSupport()) return false;

    // KF6's Wayland backend reports BlurBehind as unavailable even though
    // KWin honors the org_kde_kwin_blur request (verified at runtime). Trust a
    // KDE Wayland session here; other compositors fall back to an opaque
    // surface instead of relying on a false negative.
    if (QGuiApplication::platformName().contains(QStringLiteral("wayland"), Qt::CaseInsensitive)
        && qEnvironmentVariable("XDG_CURRENT_DESKTOP").contains(QStringLiteral("KDE"), Qt::CaseInsensitive))
        return true;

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
    if (!qwindow || !hasCompositorBlurSupport()) return;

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
    if (!qwindow || !hasCompositorBlurSupport()) return;
    KWindowEffects::enableBackgroundContrast(qwindow, enabled, 1.0, 1.0, 1.0);
}
