#include "platform/integrations/TintedIconProvider.h"

#include <QColor>
#include <QFileInfo>
#include <QPainter>
#include <QSvgRenderer>
#include <algorithm>

namespace classflow {

namespace {
constexpr int kMaskCacheMaxBytes = 1024 * 1024;
constexpr int kTintedCacheMaxBytes = 2 * 1024 * 1024;
} // namespace

TintedIconProvider::TintedIconProvider()
    : QQuickImageProvider(QQuickImageProvider::Image),
      maskCache_(kMaskCacheMaxBytes),
      cache_(kTintedCacheMaxBytes) {}

QImage TintedIconProvider::renderIcon(const QString& iconFile,
                                      const QColor& color,
                                      const QSize& pixelSize) {
    const QString cacheKey = iconFile + QLatin1Char('|') + color.name(QColor::HexArgb) +
                             QLatin1Char('|') + QString::number(pixelSize.width()) +
                             QLatin1Char('x') + QString::number(pixelSize.height());
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (auto* cached = cache_.object(cacheKey)) {
            return *cached;
        }
    }

    const QString maskKey = iconFile + QLatin1Char('|') + QString::number(pixelSize.width()) +
                            QLatin1Char('x') + QString::number(pixelSize.height());
    QImage mask;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (auto* cachedMask = maskCache_.object(maskKey)) {
            mask = *cachedMask;
        }
    }

    if (mask.isNull()) {
        QSvgRenderer renderer(QStringLiteral(":/icons/") + iconFile);
        if (!renderer.isValid()) {
            return {};
        }
        mask = QImage(pixelSize, QImage::Format_ARGB32_Premultiplied);
        mask.fill(Qt::transparent);
        QPainter painter(&mask);
        painter.setRenderHint(QPainter::Antialiasing, true);
        painter.setRenderHint(QPainter::SmoothPixmapTransform, true);
        renderer.render(&painter, QRectF(QPointF(0, 0), QSizeF(pixelSize)));
        painter.end();

        std::lock_guard<std::mutex> lock(mutex_);
        maskCache_.insert(maskKey, new QImage(mask), std::max<qsizetype>(1, mask.sizeInBytes()));
    }

    QImage tinted = mask.copy();
    {
        QPainter painter(&tinted);
        painter.setCompositionMode(QPainter::CompositionMode_SourceIn);
        painter.fillRect(tinted.rect(), color);
    }

    {
        std::lock_guard<std::mutex> lock(mutex_);
        cache_.insert(cacheKey, new QImage(tinted), std::max<qsizetype>(1, tinted.sizeInBytes()));
    }
    return tinted;
}

QImage TintedIconProvider::requestImage(const QString& id, QSize* size, const QSize& requestedSize) {
    const int slash = id.indexOf(QLatin1Char('/'));
    if (slash <= 0) {
        return {};
    }

    const QString colorText = id.left(slash);
    const QString iconFile = QFileInfo(id.mid(slash + 1)).fileName();
    if (iconFile.isEmpty() || iconFile.contains(QStringLiteral(".."))) {
        return {};
    }

    QColor color(QLatin1Char('#') + colorText);
    if (!color.isValid()) {
        color = QColor(QStringLiteral("#1C1C1E"));
    }

    const QSize pixelSize = requestedSize.isValid() && requestedSize.width() > 0 &&
                                    requestedSize.height() > 0
                                ? requestedSize
                                : QSize(24, 24);
    const QImage image = renderIcon(iconFile, color, pixelSize);
    if (size) {
        *size = image.size();
    }
    return image;
}

} // namespace classflow
