#pragma once

#include <QCache>
#include <QImage>
#include <QQuickImageProvider>
#include <QString>
#include <mutex>

namespace classflow {

/// Renders bundled monochrome Lucide SVGs on demand with an arbitrary tint.
/// QML uses URLs such as `image://icon/FF5A5F/plus.svg`.
class TintedIconProvider : public QQuickImageProvider {
public:
    TintedIconProvider();

    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override;

private:
    QImage renderIcon(const QString& iconFile, const QColor& color, const QSize& pixelSize);

    std::mutex mutex_;
    QCache<QString, QImage> maskCache_;
    QCache<QString, QImage> cache_;
};

} // namespace classflow
