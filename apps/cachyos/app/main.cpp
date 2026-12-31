#include "app/state/AppState.h"
#include "core/CoreVersion.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/storage/LocalDatabase.h"
#include "core/utils/DateUtils.h"
#include "mcp/handlers/MCPHandlers.h"
#include "mcp/transport/MCPServer.h"
#include "platform/notifications/NotificationService.h"
#include "platform/integrations/TintedIconProvider.h"
#include "platform/tray/TrayCompanionController.h"
#include "platform/wallpaper/WallpaperCache.h"
#include "platform/integrations/WaybarStatusFormatter.h"
#include "platform/integrations/WidgetDataFormatter.h"

#include <QApplication>
#include <QCoreApplication>
#include <QFontDatabase>
#include <QIcon>
#include <QMetaObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QLockFile>
#include <QLocalServer>
#include <QLocalSocket>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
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

            // Skip daemon notifications when the live GUI process is already running to avoid duplicates.
            const QString runtimeDir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
            if (!runtimeDir.isEmpty()) {
                QLocalSocket probe;
                probe.connectToServer(runtimeDir + QStringLiteral("/classflow-gui.sock"));
                if (probe.waitForConnected(80)) {
                    probe.disconnectFromServer();
                    return;
                }
            }

            classflow::WeekCalculator calc(sem->timeZone);
            auto [today, _] = classflow::localDateAndMinutes(std::chrono::system_clock::now(), sem->timeZone);
            int wk = calc.weekIndex(today, sem->startDate).value_or(1);
            int endWk = std::min(std::max(1, sem->totalWeeks), wk + 1);
            classflow::TimelineEngine engine(sem->timeZone);
            auto occs = engine.generateOccurrences(*sem, payload.courses, payload.exceptions, wk, endWk, true);
            classflow::CalendarEventProjector projector(sem->timeZone);
            auto evs = projector.project(payload.calendarEvents, *sem, wk, payload.exceptions);
            occs.insert(occs.end(), evs.begin(), evs.end());
            if (endWk != wk) {
                auto nextEvs = projector.project(payload.calendarEvents, *sem, endWk, payload.exceptions);
                occs.insert(occs.end(), nextEvs.begin(), nextEvs.end());
            }
            // Headless daemon has no GUI window for floating HUD cards; always deliver via D-Bus notifications.
            auto daemonSettings = payload.settings;
            daemonSettings.enableFloatingReminderHUD = false;
            notifications.rebuildSchedule(
                daemonSettings, occs, payload.calendarEvents,
                payload.pomodoroTasks, payload.semesters, payload.exceptions, sem->timeZone);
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
    bool hasSetWidgetDisplayModeFlag = false;
    bool hasSetWidgetTimeRangeFlag = false;
    bool hasSetWidgetExtraLargeDisplayModeFlag = false;
    bool hasSetWidgetExtraLargeTimeRangeFlag = false;
    for (int i = 0; i < argc; ++i) {
        std::string a = argv[i] ? argv[i] : "";
        if (a == "--mcp" || a == "-mcp") hasMcpFlag = true;
        if (a == "--waybar-status") hasWaybarFlag = true;
        if (a == "--widget-data") hasWidgetDataFlag = true;
        if (a == "--notify-daemon") hasNotifyDaemonFlag = true;
        if (a == "--version" || a == "-v") hasVersionFlag = true;
        if (a == "--help" || a == "-h") hasHelpFlag = true;
        if (a == "--set-widget-display-mode") hasSetWidgetDisplayModeFlag = true;
        if (a == "--set-widget-time-range") hasSetWidgetTimeRangeFlag = true;
        if (a == "--set-widget-extra-large-display-mode") hasSetWidgetExtraLargeDisplayModeFlag = true;
        if (a == "--set-widget-extra-large-time-range") hasSetWidgetExtraLargeTimeRangeFlag = true;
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
                  << "  --set-widget-display-mode <smart|coursesOnly|focusedGrid>\n"
                  << "                    Update the Large (L) widget display mode\n"
                  << "  --set-widget-time-range <auto|fullDay>\n"
                  << "                    Update the Large (L) widget timeline range\n"
                  << "  --set-widget-extra-large-display-mode <smart|coursesOnly|focusedGrid>\n"
                  << "                    Update the ExtraLarge (XL) widget display mode\n"
                  << "  --set-widget-extra-large-time-range <auto|fullDay>\n"
                  << "                    Update the ExtraLarge (XL) widget timeline range\n"
                  << "  --notify-daemon   Run background D-Bus notification scheduler\n"
                  << "  -v, --version     Show version and exit\n"
                  << "  -h, --help        Show this help and exit\n";
        return 0;
    }

    if (hasSetWidgetDisplayModeFlag || hasSetWidgetTimeRangeFlag ||
        hasSetWidgetExtraLargeDisplayModeFlag || hasSetWidgetExtraLargeTimeRangeFlag) {
        QCoreApplication core(argc, argv);
        core.setApplicationName(QStringLiteral("ClassFlow"));
        QJsonObject patch;
        for (int i = 1; i < argc; ++i) {
            const QString arg = QString::fromLocal8Bit(argv[i]);
            QString key;
            bool isDisplayMode = false;
            if (arg == QStringLiteral("--set-widget-display-mode")) {
                key = QStringLiteral("widgetWeekDisplayMode");
                isDisplayMode = true;
            } else if (arg == QStringLiteral("--set-widget-time-range")) {
                key = QStringLiteral("widgetWeekTimeRangeMode");
            } else if (arg == QStringLiteral("--set-widget-extra-large-display-mode")) {
                key = QStringLiteral("widgetExtraLargeDisplayMode");
                isDisplayMode = true;
            } else if (arg == QStringLiteral("--set-widget-extra-large-time-range")) {
                key = QStringLiteral("widgetExtraLargeTimeRangeMode");
            } else {
                continue;
            }
            if (i + 1 >= argc) {
                std::cerr << "Missing value for " << arg.toStdString() << "\n";
                return 2;
            }
            const QString value = QString::fromLocal8Bit(argv[++i]);
            if (isDisplayMode) {
                if (value != QStringLiteral("smart") && value != QStringLiteral("coursesOnly") &&
                    value != QStringLiteral("focusedGrid")) {
                    std::cerr << "Invalid widget display mode: " << value.toStdString() << "\n";
                    return 2;
                }
            } else {
                if (value != QStringLiteral("auto") && value != QStringLiteral("fullDay")) {
                    std::cerr << "Invalid widget time range: " << value.toStdString() << "\n";
                    return 2;
                }
            }
            patch.insert(key, value);
        }
        if (patch.isEmpty()) {
            std::cerr << "No widget setting values supplied\n";
            return 2;
        }

        // Dedicated settings socket (v2) so older running instances that only
        // know the legacy grade/tab keys or the v1 settings socket are never
        // sent unknown requests; fall back to a direct database update.
        const QString ipcPath = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation)
            + QStringLiteral("/classflow-widget-settings-v2.sock");
        QLocalSocket probe;
        probe.connectToServer(ipcPath);
        if (probe.waitForConnected(200)) {
            const QJsonObject request{{QStringLiteral("settingsPatch"), patch}};
            probe.write(QJsonDocument(request).toJson(QJsonDocument::Compact) + "\n");
            probe.flush();
            if (probe.waitForReadyRead(2000) && probe.readAll().contains("ok")) {
                probe.disconnectFromServer();
                return 0;
            }
            std::cerr << "ClassFlow IPC settings update failed\n";
            return 1;
        }

        try {
            classflow::LocalDatabase db;
            std::error_code ec;
            if (!std::filesystem::exists(db.filePath(), ec)) {
                std::cerr << "ClassFlow database not found\n";
                return 1;
            }
            auto payload = db.load();
            if (patch.contains(QStringLiteral("widgetWeekDisplayMode"))) {
                payload.settings.widgetWeekDisplayMode = patch.value(QStringLiteral("widgetWeekDisplayMode")).toString().toStdString();
            }
            if (patch.contains(QStringLiteral("widgetWeekTimeRangeMode"))) {
                payload.settings.widgetWeekTimeRangeMode = patch.value(QStringLiteral("widgetWeekTimeRangeMode")).toString().toStdString();
            }
            if (patch.contains(QStringLiteral("widgetExtraLargeDisplayMode"))) {
                payload.settings.widgetExtraLargeDisplayMode = patch.value(QStringLiteral("widgetExtraLargeDisplayMode")).toString().toStdString();
            }
            if (patch.contains(QStringLiteral("widgetExtraLargeTimeRangeMode"))) {
                payload.settings.widgetExtraLargeTimeRangeMode = patch.value(QStringLiteral("widgetExtraLargeTimeRangeMode")).toString().toStdString();
            }
            db.save(payload);
            return 0;
        } catch (const std::exception& e) {
            std::cerr << "Failed to update widget settings: " << e.what() << "\n";
            return 1;
        }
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

    const QString runtimeDir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const QString ipcPath = runtimeDir + QStringLiteral("/classflow-gui.sock");

    QString startupOpenItem;
    QString startupOpenTab;
    const QStringList startupArgs = app.arguments();
    for (int i = 1; i < startupArgs.size(); ++i) {
        if (startupArgs[i] == QStringLiteral("--open-item") && i + 1 < startupArgs.size()) {
            startupOpenItem = startupArgs[++i];
        } else if (startupArgs[i] == QStringLiteral("--open-tab") && i + 1 < startupArgs.size()) {
            startupOpenTab = startupArgs[++i];
        }
    }

    // A second launch forwards its deep link to the running instance instead of
    // dying silently behind the QLockFile.
    {
        QLocalSocket probe;
        probe.connectToServer(ipcPath);
        if (probe.waitForConnected(180)) {
            QJsonObject request;
            if (!startupOpenItem.isEmpty()) request["item"] = startupOpenItem;
            if (!startupOpenTab.isEmpty()) request["tab"] = startupOpenTab;
            probe.write(QJsonDocument(request).toJson(QJsonDocument::Compact) + "\n");
            probe.flush();
            probe.waitForBytesWritten(300);
            probe.disconnectFromServer();
            return 0;
        }
    }

    QLockFile instanceLock(runtimeDir + QStringLiteral("/classflow-gui.lock"));
    instanceLock.setStaleLockTime(0);
    if (!instanceLock.tryLock(100)) {
        std::cerr << "ClassFlow is already running.\n";
        return 0;
    }

    QLocalServer ipcServer;
    ipcServer.setSocketOptions(QLocalServer::UserAccessOption);
    QLocalServer::removeServer(ipcPath);
    if (!ipcServer.listen(ipcPath)) {
        std::cerr << "ClassFlow IPC unavailable: "
                  << ipcServer.errorString().toStdString() << "\n";
    }

    const QString settingsIpcPath = runtimeDir + QStringLiteral("/classflow-widget-settings-v2.sock");
    QLocalServer settingsIpcServer;
    settingsIpcServer.setSocketOptions(QLocalServer::UserAccessOption);
    QLocalServer::removeServer(settingsIpcPath);
    if (!settingsIpcServer.listen(settingsIpcPath)) {
        std::cerr << "ClassFlow settings IPC unavailable: "
                  << settingsIpcServer.errorString().toStdString() << "\n";
    }

    classflow::WallpaperCache wallpaperCache;
    classflow::NotificationService notifications;
    classflow::TrayCompanionController tray;
    classflow::AppState appState(nullptr, std::nullopt, &notifications, &tray, &wallpaperCache, true);

    if (appState.payload().settings.enableMenuBarExtra) {
        tray.initializeIfAvailable();
        appState.refreshLiveSnapshots();
    }
    // Keep the app alive in the tray so focus completion and reminder HUDs
    // continue to work after the main window is closed.
    if (tray.isTrayActive()) {
        app.setQuitOnLastWindowClosed(false);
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

    QObject::connect(&appState, &classflow::AppState::showMainWindowRequested, mainWin,
                     [mainWin, &appState](const QString& tab) {
                         if (!tab.isEmpty()) appState.updateSettings({{"selectedTab", tab}});
                         if (mainWin) {
                             mainWin->show();
                             mainWin->raise();
                             mainWin->requestActivate();
                         }
                     });
    QObject::connect(&appState, &classflow::AppState::openReminderRequested, rootObj,
                     [rootObj](const QVariantMap& plan) {
                         QMetaObject::invokeMethod(rootObj, "openOccurrenceFromCompanion",
                                                   Q_ARG(QVariant, QVariant::fromValue(plan)));
                     });
    QObject::connect(&settingsIpcServer, &QLocalServer::newConnection, &appState,
                     [&appState, &settingsIpcServer]() {
        while (auto* socket = settingsIpcServer.nextPendingConnection()) {
            QObject::connect(socket, &QLocalSocket::readyRead, socket, [&appState, socket]() {
                while (socket->canReadLine()) {
                    const QByteArray rawLine = socket->readLine(8192).trimmed();
                    if (rawLine.isEmpty()) continue;
                    const auto doc = QJsonDocument::fromJson(rawLine);
                    if (!doc.isObject()) continue;
                    const QJsonObject rawPatch = doc.object().value(QStringLiteral("settingsPatch")).toObject();
                    if (rawPatch.isEmpty()) continue;
                    QVariantMap allowedPatch;
                    static const QStringList kWidgetKeys = {
                        QStringLiteral("widgetWeekDisplayMode"),
                        QStringLiteral("widgetWeekTimeRangeMode"),
                        QStringLiteral("widgetExtraLargeDisplayMode"),
                        QStringLiteral("widgetExtraLargeTimeRangeMode"),
                    };
                    for (const QString& key : kWidgetKeys) {
                        if (rawPatch.contains(key)) {
                            allowedPatch.insert(key, rawPatch.value(key).toVariant());
                        }
                    }
                    if (allowedPatch.isEmpty()) continue;
                    appState.updateSettings(allowedPatch);
                    appState.flushPendingWrites();
                    socket->write("ok\n");
                    socket->flush();
                }
            });
            QObject::connect(socket, &QLocalSocket::disconnected, socket, &QLocalSocket::deleteLater);
        }
    });

    QObject::connect(&ipcServer, &QLocalServer::newConnection, &appState, [&appState, &ipcServer]() {
        while (auto* socket = ipcServer.nextPendingConnection()) {
            QObject::connect(socket, &QLocalSocket::readyRead, socket, [&appState, socket]() {
                while (socket->canReadLine()) {
                    const QByteArray line = socket->readLine(8192).trimmed();
                    if (line.isEmpty()) continue;
                    const auto doc = QJsonDocument::fromJson(line);
                    if (!doc.isObject()) continue;
                    const auto obj = doc.object();
                    const QString item = obj.value(QStringLiteral("item")).toString();
                    const QString tab = obj.value(QStringLiteral("tab")).toString();
                    if (!item.isEmpty()) {
                        QMetaObject::invokeMethod(&appState, "openOccurrenceById",
                                                  Q_ARG(QString, item));
                    } else {
                        if (!tab.isEmpty()) appState.updateSettings({{"selectedTab", tab}});
                        emit appState.showMainWindowRequested(tab.isEmpty() ? QStringLiteral("timetable") : tab);
                    }
                }
            });
            QObject::connect(socket, &QLocalSocket::disconnected, socket, &QLocalSocket::deleteLater);
        }
    });

    if (!startupOpenItem.isEmpty()) {
        QMetaObject::invokeMethod(&appState, "openOccurrenceById", Q_ARG(QString, startupOpenItem));
    } else if (!startupOpenTab.isEmpty()) {
        appState.updateSettings({{"selectedTab", startupOpenTab}});
        emit appState.showMainWindowRequested(startupOpenTab);
    }

    auto* companionWin = rootObj->findChild<QWindow*>(QStringLiteral("companionWindow"));
    if (companionWin) {
        if (QGuiApplication::platformName().contains(QStringLiteral("wayland"))) {
            if (auto* layer = LayerShellQt::Window::get(companionWin)) {
                layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop)
                                   | LayerShellQt::Window::AnchorRight);
                layer->setLayer(LayerShellQt::Window::LayerOverlay);
                layer->setMargins(QMargins(0, 36, 12, 0));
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

    if (auto* pillWin = rootObj->findChild<QWindow*>(QStringLiteral("focusPillWindow"))) {
        if (QGuiApplication::platformName().contains(QStringLiteral("wayland"))) {
            if (auto* layer = LayerShellQt::Window::get(pillWin)) {
                layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop)
                                   | LayerShellQt::Window::AnchorRight);
                layer->setLayer(LayerShellQt::Window::LayerOverlay);
                layer->setMargins(QMargins(0, 52, 18, 0));
                layer->setExclusiveZone(-1);
                layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
                layer->setScope(QStringLiteral("classflow-focus-pill"));
            }
        }
    }

    if (auto* reminderWin = rootObj->findChild<QWindow*>(QStringLiteral("reminderHudWindow"))) {
        if (QGuiApplication::platformName().contains(QStringLiteral("wayland"))) {
            if (auto* layer = LayerShellQt::Window::get(reminderWin)) {
                layer->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop)
                                   | LayerShellQt::Window::AnchorRight);
                layer->setLayer(LayerShellQt::Window::LayerOverlay);
                layer->setExclusiveZone(-1);
                layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
                layer->setScope(QStringLiteral("classflow-reminder-hud"));
                auto updateHudMargin = [&appState, layer]() {
                    static int lastTop = -1;
                    const int top = appState.focusPillVisible() ? 118 : 52;
                    if (top == lastTop) return;
                    lastTop = top;
                    layer->setMargins(QMargins(0, top, 16, 0));
                };
                QObject::connect(&appState, &classflow::AppState::focusTick,
                                 reminderWin, updateHudMargin);
                QObject::connect(&appState, &classflow::AppState::settingsChanged,
                                 reminderWin, updateHudMargin);
                updateHudMargin();
            }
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
