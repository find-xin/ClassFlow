#include "platform/wallpaper/WallpaperCache.h"

#include <QFileInfo>
#include <QImageReader>
#include <QMetaObject>
#include <QMutexLocker>
#include <QThreadPool>
#include <QUrl>
#include <algorithm>

namespace classflow {

WallpaperCache::WallpaperCache(QObject* parent)
    : QObject(parent), state_(std::make_shared<SharedState>()) {}

WallpaperCache::~WallpaperCache() {
    QMutexLocker locker(&state_->mutex);
    state_->destroyed = true;
}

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
        QMutexLocker locker(&state_->mutex);
        auto it = state_->luminanceCache.find(key);
        if (it != state_->luminanceCache.end()) return it->second;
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
    QMutexLocker locker(&state_->mutex);
    state_->luminanceCache[key] = value;
    return value;
}

QImage WallpaperCache::image(const QString& filePath, int maxEdge) {
    if (filePath.isEmpty()) return {};
    {
        QMutexLocker locker(&state_->mutex);
        auto it = state_->cache.find(filePath);
        if (it != state_->cache.end()) {
            state_->lruOrder.remove(filePath);
            state_->lruOrder.push_front(filePath);
            return it->second;
        }
    }
    QImage img = loadDownsampledImage(filePath, maxEdge);
    if (!img.isNull()) {
        QMutexLocker locker(&state_->mutex);
        state_->insertLocked(filePath, img);
    }
    return img;
}

void WallpaperCache::requestAsync(const QString& filePath, int maxEdge) {
    if (filePath.isEmpty()) return;
    quint64 generation = 0;
    {
        QMutexLocker locker(&state_->mutex);
        if (state_->cache.find(filePath) != state_->cache.end()) {
            emit imageReady(filePath);
            return;
        }
        generation = state_->generation;
    }
    auto state = state_;
    WallpaperCache* owner = this;
    QThreadPool::globalInstance()->start([owner, state, filePath, maxEdge, generation]() {
        QImage img = loadDownsampledImage(filePath, maxEdge);
        if (img.isNull()) return;
        QMutexLocker locker(&state->mutex);
        if (state->destroyed || generation != state->generation) return;
        if (!state->activePath.isEmpty() && filePath != state->activePath) return;
        state->insertLocked(filePath, img);
        QMetaObject::invokeMethod(
            owner,
            [owner, state, filePath]() {
                QMutexLocker cbLocker(&state->mutex);
                if (!state->destroyed) {
                    emit owner->imageReady(filePath);
                }
            },
            Qt::QueuedConnection);
    });
}

void WallpaperCache::setActivePath(const QString& filePath) {
    QMutexLocker locker(&state_->mutex);
    if (state_->activePath == filePath) return;
    state_->activePath = filePath;
    ++state_->generation;
    state_->luminanceCache.clear();
    if (filePath.isEmpty()) {
        state_->cache.clear();
        state_->lruOrder.clear();
    }
}

void WallpaperCache::clear() {
    QMutexLocker locker(&state_->mutex);
    ++state_->generation;
    state_->activePath.clear();
    state_->cache.clear();
    state_->lruOrder.clear();
    state_->luminanceCache.clear();
}

void WallpaperCache::SharedState::insertLocked(const QString& key, const QImage& img) {
    auto it = cache.find(key);
    if (it != cache.end()) {
        it->second = img;
        lruOrder.remove(key);
        lruOrder.push_front(key);
        return;
    }
    while (cache.size() >= kMaxEntries && !lruOrder.empty()) {
        QString oldest = lruOrder.back();
        lruOrder.pop_back();
        cache.erase(oldest);
    }
    cache.emplace(key, img);
    lruOrder.push_front(key);
}

WallpaperImageProvider::WallpaperImageProvider(WallpaperCache* cache)
    : QQuickImageProvider(QQuickImageProvider::Image), cache_(cache) {}

QImage WallpaperImageProvider::requestImage(const QString& id, QSize* size, const QSize& requestedSize) {
    if (!cache_) return {};
    QString decodedPath = QUrl::fromPercentEncoding(id.toUtf8());
    QImage img = cache_->image(decodedPath, WallpaperCache::kDefaultMaxEdge);
    if (img.isNull()) return {};
    if (requestedSize.isValid() && (requestedSize.width() > 0 && requestedSize.height() > 0) &&
        (requestedSize.width() < img.width() || requestedSize.height() < img.height())) {
        img = img.scaled(requestedSize, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    }
    if (size) *size = img.size();
    return img;
}

} // namespace classflow
