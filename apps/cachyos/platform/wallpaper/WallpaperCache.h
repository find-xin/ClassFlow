#pragma once

#include <QImage>
#include <QMutex>
#include <QObject>
#include <QQuickImageProvider>
#include <QSize>
#include <QString>
#include <list>
#include <memory>
#include <unordered_map>

namespace classflow {

class WallpaperCache : public QObject {
    Q_OBJECT
public:
    static constexpr int kDefaultMaxEdge = 2048;
    static constexpr size_t kMaxEntries = 2;

    explicit WallpaperCache(QObject* parent = nullptr);
    ~WallpaperCache() override;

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
    struct SharedState {
        mutable QMutex mutex;
        std::list<QString> lruOrder;
        std::unordered_map<QString, QImage> cache;
        std::unordered_map<QString, double> luminanceCache;
        QString activePath;
        quint64 generation = 0;
        bool destroyed = false;

        void insertLocked(const QString& key, const QImage& img);
    };

    std::shared_ptr<SharedState> state_;
};

class WallpaperImageProvider : public QQuickImageProvider {
public:
    explicit WallpaperImageProvider(WallpaperCache* cache);
    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override;

private:
    WallpaperCache* cache_;
};


} // namespace classflow
