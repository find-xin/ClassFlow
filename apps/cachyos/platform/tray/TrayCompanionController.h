#pragma once

#include <QObject>
#include <QPoint>
#include <QString>

class KStatusNotifierItem;
class QMenu;

namespace classflow {

class TrayCompanionController : public QObject {
    Q_OBJECT
public:
    explicit TrayCompanionController(QObject* parent = nullptr);
    ~TrayCompanionController() override;

    void initializeIfAvailable();
    void shutdown();
    void updateStatusSummary(const QString& title, const QString& subtitle);
    bool isTrayActive() const { return sni_ != nullptr; }

signals:
    void toggleCompanionRequested(const QPoint& globalPos);
    void showMainWindowRequested();
    void openSettingsRequested();
    void quitRequested();

private:
    KStatusNotifierItem* sni_ = nullptr;
    QMenu* menu_ = nullptr;
};

} // namespace classflow
