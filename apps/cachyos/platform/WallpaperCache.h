#pragma once

#include <QImage>
#include <QMutex>
#include <QObject>
#include <QQuickImageProvider>
#include <QSize>
#include <QString>
#include <list>
#include <unordered_map>

namespace classflow {

class WallpaperCache : public QObject {
    Q_OBJECT
public:
    static constexpr int kDefaultMaxEdge = 4096;
    static constexpr size_t kMaxEntries = 4;

    explicit WallpaperCache(QObject* parent = nullptr);

    static QSize computeScaledSize(const QSize& original, int maxEdge = kDefaultMaxEdge);
    static QImage loadDownsampledImage(const QString& filePath, int maxEdge = kDefaultMaxEdge);

    QImage image(const QString& filePath, int maxEdge = kDefaultMaxEdge);
    void requestAsync(const QString& filePath, int maxEdge = kDefaultMaxEdge);
    void clear();

signals:
    void imageReady(const QString& filePath);

private:
    mutable QMutex mutex_;
    std::list<QString> lruOrder_;
    std::unordered_map<QString, QImage> cache_;

    void insertLocked(const QString& key, const QImage& img);
};

class WallpaperImageProvider : public QQuickImageProvider {
public:
    explicit WallpaperImageProvider(WallpaperCache* cache);
    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override;

private:
    WallpaperCache* cache_;
};

} // namespace classflow
