#include "platform/WallpaperCache.h"

#include <QFileInfo>
#include <QImageReader>
#include <QMetaObject>
#include <QMutexLocker>
#include <QThreadPool>
#include <QUrl>
#include <algorithm>

namespace classflow {

WallpaperCache::WallpaperCache(QObject* parent) : QObject(parent) {}

QSize WallpaperCache::computeScaledSize(const QSize& original, int maxEdge) {
    if (!original.isValid() || original.width() <= 0 || original.height() <= 0 || maxEdge <= 0) {
        return original;
    }
    int longest = std::max(original.width(), original.height());
    if (longest <= maxEdge) {
        return original;
    }
    double scale = static_cast<double>(maxEdge) / static_cast<double>(longest);
    int w = std::max(1, static_cast<int>(std::lround(original.width() * scale)));
    int h = std::max(1, static_cast<int>(std::lround(original.height() * scale)));
    return QSize(w, h);
}

QImage WallpaperCache::loadDownsampledImage(const QString& filePath, int maxEdge) {
    if (filePath.isEmpty()) return {};

    QString localPath = filePath;
    if (localPath.startsWith(QStringLiteral("file://"))) {
        localPath = QUrl(localPath).toLocalFile();
    }
    if (!QFileInfo::exists(localPath)) return {};

    QImageReader reader(localPath);
    reader.setAutoTransform(true);
    const QSize srcSize = reader.size();
    if (srcSize.isValid()) {
        const QSize target = computeScaledSize(srcSize, maxEdge);
        if (target != srcSize) {
            reader.setScaledSize(target);
        }
    }
    QImage img = reader.read();
    if (img.isNull()) return {};

    const QSize clamped = computeScaledSize(img.size(), maxEdge);
    if (clamped.isValid() && clamped != img.size()) {
        img = img.scaled(clamped, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    return img;
}

QImage WallpaperCache::image(const QString& filePath, int maxEdge) {
    if (filePath.isEmpty()) return {};
    {
        QMutexLocker locker(&mutex_);
        auto it = cache_.find(filePath);
        if (it != cache_.end()) {
            lruOrder_.remove(filePath);
            lruOrder_.push_front(filePath);
            return it->second;
        }
    }
    QImage img = loadDownsampledImage(filePath, maxEdge);
    if (!img.isNull()) {
        QMutexLocker locker(&mutex_);
        insertLocked(filePath, img);
    }
    return img;
}

void WallpaperCache::requestAsync(const QString& filePath, int maxEdge) {
    if (filePath.isEmpty()) return;
    {
        QMutexLocker locker(&mutex_);
        if (cache_.find(filePath) != cache_.end()) {
            emit imageReady(filePath);
            return;
        }
    }
    QThreadPool::globalInstance()->start([this, filePath, maxEdge]() {
        QImage img = loadDownsampledImage(filePath, maxEdge);
        if (img.isNull()) return;
        {
            QMutexLocker locker(&mutex_);
            insertLocked(filePath, img);
        }
        QMetaObject::invokeMethod(
            this,
            [this, filePath]() { emit imageReady(filePath); },
            Qt::QueuedConnection);
    });
}

void WallpaperCache::clear() {
    QMutexLocker locker(&mutex_);
    cache_.clear();
    lruOrder_.clear();
}

void WallpaperCache::insertLocked(const QString& key, const QImage& img) {
    auto it = cache_.find(key);
    if (it != cache_.end()) {
        it->second = img;
        lruOrder_.remove(key);
        lruOrder_.push_front(key);
        return;
    }
    while (cache_.size() >= kMaxEntries && !lruOrder_.empty()) {
        QString oldest = lruOrder_.back();
        lruOrder_.pop_back();
        cache_.erase(oldest);
    }
    cache_.emplace(key, img);
    lruOrder_.push_front(key);
}

WallpaperImageProvider::WallpaperImageProvider(WallpaperCache* cache)
    : QQuickImageProvider(QQuickImageProvider::Image), cache_(cache) {}

QImage WallpaperImageProvider::requestImage(const QString& id, QSize* size, const QSize& requestedSize) {
    if (!cache_) return {};
    QString decodedPath = QUrl::fromPercentEncoding(id.toUtf8());
    QImage img = cache_->image(decodedPath, WallpaperCache::kDefaultMaxEdge);
    if (img.isNull()) return {};
    if (requestedSize.isValid() && (requestedSize.width() > 0 || requestedSize.height() > 0)) {
        img = img.scaled(requestedSize, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    }
    if (size) *size = img.size();
    return img;
}

} // namespace classflow
