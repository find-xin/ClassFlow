#include "app/AppState.h"
#include "core/CoreVersion.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/storage/LocalDatabase.h"
#include "core/utils/DateUtils.h"
#include "mcp/MCPHandlers.h"
#include "mcp/MCPServer.h"
#include "platform/NotificationService.h"
#include "platform/TintedIconProvider.h"
#include "platform/TrayCompanionController.h"
#include "platform/WallpaperCache.h"
#include "platform/WaybarStatusFormatter.h"
#include "platform/WidgetDataFormatter.h"

#include <QApplication>
#include <QCoreApplication>
#include <QFontDatabase>
#include <QIcon>
#include <QMetaObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <LayerShellQt/window.h>
#include <QQuickWindow>
#include <QTimer>
#include <filesystem>
#include <iostream>
#include <nlohmann/json.hpp>
#include <string>
#include <vector>

namespace {

int runNotifyDaemon(int argc, char* argv[]) {
    QCoreApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("ClassFlow"));

    classflow::LocalDatabase db;
    classflow::NotificationService notifications;
    auto reload = [&]() {
        std::error_code ec;
        if (!std::filesystem::exists(db.filePath(), ec)) return;
        try {
            auto payload = db.loadForAutomation();
            std::optional<classflow::Semester> sem;
            for (const auto& s : payload.semesters) {
                if (s.isCurrent) { sem = s; break; }
            }
            if (!sem && !payload.semesters.empty()) sem = payload.semesters.front();
            if (!sem) return;

            classflow::WeekCalculator calc(sem->timeZone);
            auto [today, _] = classflow::localDateAndMinutes(std::chrono::system_clock::now(), sem->timeZone);
            int wk = calc.weekIndex(today, sem->startDate).value_or(1);
            classflow::TimelineEngine engine(sem->timeZone);
            auto occs = engine.generateOccurrences(*sem, payload.courses, payload.exceptions, wk, wk, true);
            classflow::CalendarEventProjector projector(sem->timeZone);
            auto evs = projector.project(payload.calendarEvents, *sem, wk, payload.exceptions);
            occs.insert(occs.end(), evs.begin(), evs.end());
            notifications.rebuildSchedule(
                payload.settings, occs, payload.calendarEvents,
                payload.semesters, payload.exceptions, sem->timeZone);
        } catch (...) {
        }
    };

    reload();
    QTimer refreshTimer;
    refreshTimer.setInterval(5 * 60 * 1000);
    QObject::connect(&refreshTimer, &QTimer::timeout, &app, reload);
    refreshTimer.start();
    return app.exec();
}

} // namespace

int main(int argc, char* argv[]) {
    std::vector<std::string> args;
    args.reserve(static_cast<size_t>(argc));
    bool hasMcpFlag = false;
    bool hasWaybarFlag = false;
    bool hasWidgetDataFlag = false;
    bool hasNotifyDaemonFlag = false;
    bool hasVersionFlag = false;
    bool hasHelpFlag = false;
    for (int i = 0; i < argc; ++i) {
        std::string a = argv[i] ? argv[i] : "";
        if (a == "--mcp" || a == "-mcp") hasMcpFlag = true;
        if (a == "--waybar-status") hasWaybarFlag = true;
        if (a == "--widget-data") hasWidgetDataFlag = true;
        if (a == "--notify-daemon") hasNotifyDaemonFlag = true;
        if (a == "--version" || a == "-v") hasVersionFlag = true;
        if (a == "--help" || a == "-h") hasHelpFlag = true;
        args.push_back(std::move(a));
    }

    if (hasVersionFlag) {
        std::cout << "ClassFlow " << classflow::kAppVersion << "\n";
        return 0;
    }

    if (hasHelpFlag) {
        std::cout << "ClassFlow " << classflow::kAppVersion << "\n"
                  << "Usage: classflow [OPTION]\n"
                  << "  --mcp             Run stdio MCP JSON-RPC 2.0 server\n"
                  << "  --waybar-status   Print single-line Waybar JSON status\n"
                  << "  --widget-data     Print Plasma widget JSON snapshot\n"
                  << "  --notify-daemon   Run background D-Bus notification scheduler\n"
                  << "  -v, --version     Show version and exit\n"
                  << "  -h, --help        Show this help and exit\n";
        return 0;
    }

    if (hasMcpFlag) {
        classflow::LocalDatabase db;
        classflow::mcp::MCPHandlers handlers(db, true);
        classflow::mcp::MCPServer server(std::move(handlers));
        return server.runCli(args, std::cin, std::cout, std::cerr);
    }

    if (hasWaybarFlag) {
        classflow::LocalDatabase db;
        std::error_code ec;
        if (!std::filesystem::exists(db.filePath(), ec)) {
            nlohmann::json idle = {
                {"text", "今日无安排"},
                {"alt", "idle"},
                {"tooltip", "ClassFlow 本地数据库尚未初始化"},
                {"class", "idle"},
                {"percentage", 0},
            };
            std::cout << idle.dump() << "\n";
            return 0;
        }
        try {
            auto payload = db.loadForAutomation();
            std::cout << classflow::WaybarStatusFormatter::formatJsonLine(payload) << "\n";
            return 0;
        } catch (const std::exception& e) {
            nlohmann::json err = {
                {"text", "ClassFlow 状态异常"},
                {"alt", "idle"},
                {"tooltip", e.what()},
                {"class", "error"},
                {"percentage", 0},
            };
            std::cout << err.dump() << "\n";
            return 1;
        }
    }

    if (hasWidgetDataFlag) {
        classflow::LocalDatabase db;
        std::error_code ec;
        if (!std::filesystem::exists(db.filePath(), ec)) {
            std::cout << nlohmann::json{{"date", ""}, {"week", 0}, {"ongoing", nullptr},
                                        {"next", nullptr}, {"later", nlohmann::json::array()},
                                        {"completed", nlohmann::json::array()},
                                        {"allDay", nlohmann::json::array()},
                                        {"completedCount", 0}, {"laterCount", 0}}.dump() << "\n";
            return 0;
        }
        try {
            auto payload = db.loadForAutomation();
            std::cout << classflow::WidgetDataFormatter::formatJsonLine(payload) << "\n";
            return 0;
        } catch (const std::exception& e) {
            std::cout << nlohmann::json{{"error", e.what()}}.dump() << "\n";
            return 1;
        }
    }

    if (hasNotifyDaemonFlag) {
        return runNotifyDaemon(argc, argv);
    }

    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("ClassFlow"));
    app.setOrganizationName(QStringLiteral("ClassFlow"));
    app.setDesktopFileName(QStringLiteral("org.classflow.ClassFlow"));
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral("org.classflow.ClassFlow")));
    app.setApplicationVersion(QString::fromUtf8(classflow::kAppVersion.data(),
                                                static_cast<qsizetype>(classflow::kAppVersion.size())));

    // Inter is bundled as the closest native substitute for SF Pro. Chinese
    // glyphs continue to fall back to the system CJK font.
    for (const char* font : {":/fonts/Inter-Regular.ttf", ":/fonts/Inter-Medium.ttf",
                             ":/fonts/Inter-SemiBold.ttf", ":/fonts/Inter-Bold.ttf"}) {
        QFontDatabase::addApplicationFont(QString::fromLatin1(font));
    }

    QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));

    classflow::WallpaperCache wallpaperCache;
    classflow::NotificationService notifications;
    classflow::TrayCompanionController tray;
    classflow::AppState appState(nullptr, std::nullopt, &notifications, &tray, &wallpaperCache, true);

    if (appState.payload().settings.enableMenuBarExtra) {
        tray.initializeIfAvailable();
        appState.refreshLiveSnapshots();
    }

    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("wallpaper"), new classflow::WallpaperImageProvider(&wallpaperCache));
    engine.addImageProvider(QStringLiteral("icon"), new classflow::TintedIconProvider());
    engine.rootContext()->setContextProperty(QStringLiteral("appState"), &appState);
    engine.loadFromModule(QStringLiteral("ClassFlow"), QStringLiteral("MainWindow"));

    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    QObject* rootObj = engine.rootObjects().first();
    auto* mainWin = qobject_cast<QQuickWindow*>(rootObj);

    auto* companionWin = rootObj->findChild<QWindow*>(QStringLiteral("companionWindow"));
    if (companionWin) {
        if (QGuiApplication::platformName().contains(QStringLiteral("wayland"))) {
            if (auto* layer = LayerShellQt::Window::get(companionWin)) {
                layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop)
                                   | LayerShellQt::Window::AnchorRight);
                layer->setLayer(LayerShellQt::Window::LayerOverlay);
                layer->setMargins(QMargins(0, 28, 12, 0));
                layer->setExclusiveZone(-1);
                layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
                layer->setScope(QStringLiteral("classflow-companion"));
            }
            if (auto* dismissWin = rootObj->findChild<QWindow*>(QStringLiteral("companionDismissLayer"))) {
                if (auto* layer = LayerShellQt::Window::get(dismissWin)) {
                    layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop)
                                       | LayerShellQt::Window::AnchorBottom
                                       | LayerShellQt::Window::AnchorLeft
                                       | LayerShellQt::Window::AnchorRight);
                    layer->setLayer(LayerShellQt::Window::LayerTop);
                    layer->setExclusiveZone(-1);
                    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
                    layer->setScope(QStringLiteral("classflow-companion-dismiss"));
                }
            }
        } else {
            companionWin->setFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint);
        }
    }

    QObject::connect(&tray, &classflow::TrayCompanionController::toggleCompanionRequested, rootObj,
                     [rootObj](const QPoint& pos) {
                         QMetaObject::invokeMethod(rootObj, "toggleCompanionWindow", Q_ARG(QVariant, QVariant::fromValue(pos)));
                     });
    QObject::connect(&tray, &classflow::TrayCompanionController::showMainWindowRequested, &appState,
                     [mainWin, companionWin]() {
                         if (companionWin) companionWin->setVisible(false);
                         if (mainWin) {
                             mainWin->show();
                             mainWin->raise();
                             mainWin->requestActivate();
                         }
                     });
    QObject::connect(&tray, &classflow::TrayCompanionController::openSettingsRequested, &appState,
                     [&appState, companionWin]() {
                         if (companionWin) companionWin->setVisible(false);
                         emit appState.openSettingsRequested();
                     });
    QObject::connect(&tray, &classflow::TrayCompanionController::quitRequested, &app, &QCoreApplication::quit);

    return app.exec();
}
