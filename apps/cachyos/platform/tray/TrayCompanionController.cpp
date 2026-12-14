#include "platform/tray/TrayCompanionController.h"

#include <KStatusNotifierItem>
#include <QAction>
#include <QDBusConnection>
#include <QMenu>
#include <QTimer>

namespace classflow {

TrayCompanionController::TrayCompanionController(QObject* parent) : QObject(parent) {}

TrayCompanionController::~TrayCompanionController() {
    // KStatusNotifierItem takes ownership of the menu and deletes it on
    // destruction. Deleting it here would double-free when sni_ is finalized.
    if (!sni_ && menu_) {
        delete menu_;
    }
    menu_ = nullptr;
}

void TrayCompanionController::shutdown() {
    if (sni_) {
        delete sni_;
        sni_ = nullptr;
    }
    menu_ = nullptr;
}

void TrayCompanionController::initializeIfAvailable() {
    if (sni_) return;
    if (!QDBusConnection::sessionBus().isConnected()) {
        return;
    }

    sni_ = new KStatusNotifierItem(QStringLiteral("org.classflow.ClassFlow"), this);
    sni_->setCategory(KStatusNotifierItem::ApplicationStatus);
    sni_->setStatus(KStatusNotifierItem::Active);
    sni_->setIconByName(QStringLiteral("org.classflow.ClassFlow"));
    sni_->setToolTipIconByName(QStringLiteral("org.classflow.ClassFlow"));
    sni_->setTitle(QStringLiteral("ClassFlow"));
    sni_->setToolTipTitle(QStringLiteral("ClassFlow 课表伴侣"));
    sni_->setToolTipSubTitle(QStringLiteral("点击托盘图标切换右上角课表伴侣；右键打开菜单"));
    sni_->setStandardActionsEnabled(false);

    menu_ = new QMenu();
    auto* toggleAction = menu_->addAction(QStringLiteral("显示/隐藏课表伴侣"));
    connect(toggleAction, &QAction::triggered, this, [this]() {
        // Defer past Plasma DBusMenu teardown so Wayland focus handoff does
        // not immediately dismiss the newly opened companion popup.
        QTimer::singleShot(80, this, [this]() { emit toggleCompanionRequested(QPoint()); });
    });
    auto* showMainAction = menu_->addAction(QStringLiteral("打开主课表"));
    connect(showMainAction, &QAction::triggered, this, &TrayCompanionController::showMainWindowRequested);
    auto* settingsAction = menu_->addAction(QStringLiteral("偏好设置"));
    connect(settingsAction, &QAction::triggered, this, &TrayCompanionController::openSettingsRequested);
    menu_->addSeparator();
    auto* quitAction = menu_->addAction(QStringLiteral("退出 ClassFlow"));
    connect(quitAction, &QAction::triggered, this, &TrayCompanionController::quitRequested);

    sni_->setContextMenu(menu_);

    connect(sni_, &KStatusNotifierItem::activateRequested, this,
            [this](bool /*active*/, const QPoint& pos) { emit toggleCompanionRequested(pos); });
    connect(sni_, &KStatusNotifierItem::secondaryActivateRequested, this,
            [this](const QPoint&) { emit showMainWindowRequested(); });
    connect(sni_, &KStatusNotifierItem::quitRequested, this, &TrayCompanionController::quitRequested);
}

void TrayCompanionController::updateStatusSummary(const QString& title, const QString& subtitle) {
    if (!sni_) return;
    sni_->setToolTipTitle(title.isEmpty() ? QStringLiteral("ClassFlow 课表伴侣") : title);
    sni_->setToolTipSubTitle(subtitle);
}

} // namespace classflow
