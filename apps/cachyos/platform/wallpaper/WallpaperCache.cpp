#include "platform/wallpaper/WallpaperCache.h"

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

double WallpaperCache::luminance(const QString& filePath, bool topOnly) {
    if (filePath.isEmpty()) return 0.5;
    const QString key = filePath + (topOnly ? QStringLiteral("#top") : QStringLiteral("#all"));
    {
        QMutexLocker locker(&mutex_);
        auto it = luminanceCache_.find(key);
        if (it != luminanceCache_.end()) return it->second;
    }
    const QImage img = image(filePath, kDefaultMaxEdge);
    if (img.isNull()) return 0.5;
    const int sampleHeight = topOnly ? std::max(1, img.height() / 3) : img.height();
    const int stepX = std::max(1, img.width() / 64);
    const int stepY = std::max(1, sampleHeight / 48);
    double sum = 0.0;
    int count = 0;
    for (int y = stepY / 2; y < sampleHeight; y += stepY) {
        for (int x = stepX / 2; x < img.width(); x += stepX) {
            const QRgb p = img.pixel(x, y);
            sum += 0.2126 * (qRed(p) / 255.0)
                 + 0.7152 * (qGreen(p) / 255.0)
                 + 0.0722 * (qBlue(p) / 255.0);
            ++count;
        }
    }
    const double value = count > 0 ? sum / count : 0.5;
    QMutexLocker locker(&mutex_);
    luminanceCache_[key] = value;
    return value;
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
    const quint64 generation = generation_;
    QThreadPool::globalInstance()->start([this, filePath, maxEdge, generation]() {
        QImage img = loadDownsampledImage(filePath, maxEdge);
        if (img.isNull()) return;
        {
            QMutexLocker locker(&mutex_);
            if (generation != generation_) return;
            if (!activePath_.isEmpty() && filePath != activePath_) return;
            insertLocked(filePath, img);
        }
        QMetaObject::invokeMethod(
            this,
            [this, filePath]() { emit imageReady(filePath); },
            Qt::QueuedConnection);
    });
}

void WallpaperCache::setActivePath(const QString& filePath) {
    QMutexLocker locker(&mutex_);
    if (activePath_ == filePath) return;
    activePath_ = filePath;
    ++generation_;
    luminanceCache_.clear();
    if (filePath.isEmpty()) {
        cache_.clear();
        lruOrder_.clear();
    }
}

void WallpaperCache::clear() {
    QMutexLocker locker(&mutex_);
    ++generation_;
    activePath_.clear();
    cache_.clear();
    lruOrder_.clear();
    luminanceCache_.clear();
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
    if (requestedSize.isValid() && (requestedSize.width() > 0 || requestedSize.height() > 0) &&
        (requestedSize.width() < img.width() || requestedSize.height() < img.height())) {
        img = img.scaled(requestedSize, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    }
    if (size) *size = img.size();
    return img;
}

} // namespace classflow
