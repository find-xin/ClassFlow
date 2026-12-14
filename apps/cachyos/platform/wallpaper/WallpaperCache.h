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
    static constexpr int kDefaultMaxEdge = 2048;
    static constexpr size_t kMaxEntries = 2;

    explicit WallpaperCache(QObject* parent = nullptr);

    static QSize computeScaledSize(const QSize& original, int maxEdge = kDefaultMaxEdge);
    static QImage loadDownsampledImage(const QString& filePath, int maxEdge = kDefaultMaxEdge);

    QImage image(const QString& filePath, int maxEdge = kDefaultMaxEdge);
    /// Average perceived luminance (0..1) of the wallpaper. `topOnly` samples
    /// the top third, which is what the translucent toolbar/header sits over.
    double luminance(const QString& filePath, bool topOnly = false);
    void requestAsync(const QString& filePath, int maxEdge = kDefaultMaxEdge);
    void setActivePath(const QString& filePath);
    void clear();

signals:
    void imageReady(const QString& filePath);

private:
    mutable QMutex mutex_;
    std::list<QString> lruOrder_;
    std::unordered_map<QString, QImage> cache_;
    std::unordered_map<QString, double> luminanceCache_;
    QString activePath_;
    quint64 generation_ = 0;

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
