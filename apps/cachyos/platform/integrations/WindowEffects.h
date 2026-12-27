#pragma once

#include <QObject>
#include <QtQml/qqmlregistration.h>

/// Exposes KWin window material effects to QML windows.
///
/// KDE Plasma implements the `org_kde_kwin_blur`/background-contrast protocols
/// for regular toplevels and layer-shell surfaces. Calling these from QML keeps
/// the visual material logic next to the window it belongs to, mirrored after
/// the macOS NSVisualEffectView materials.
class WindowEffects final : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit WindowEffects(QObject* parent = nullptr);

    Q_INVOKABLE bool blurBehindAvailable() const;
    Q_INVOKABLE void setBlurBehind(QObject* window, bool enabled = true);
    Q_INVOKABLE void setBlurRegion(QObject* window, const QVariantList& rects, qreal radius = 0.0);
    Q_INVOKABLE void setBackgroundContrast(QObject* window, bool enabled = true);
};
