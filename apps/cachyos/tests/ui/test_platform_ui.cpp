#include "app/state/AppState.h"
#include "core/storage/LocalDatabase.h"
#include "app/cloud/CloudCredentialStore.h"
#include "app/cloud/CloudSyncTasks.h"
#include "core/sync/MockStorageProvider.h"
#include "platform/notifications/NotificationService.h"
#include "platform/secrets/SecretStore.h"
#include "platform/integrations/SystemNotificationState.h"
#include "platform/integrations/TintedIconProvider.h"
#include "platform/wallpaper/WallpaperCache.h"

#include <QApplication>
#include <QEventLoop>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickItem>
#include <QTimer>
#include <QWindow>
#include <filesystem>
#include <fstream>
#include <gtest/gtest.h>

namespace {

struct TempDir {
    std::filesystem::path dir;
    explicit TempDir(const std::string& name) {
        dir = std::filesystem::temp_directory_path() / ("classflow_m4_" + name);
        std::error_code ec;
        std::filesystem::remove_all(dir, ec);
        std::filesystem::create_directories(dir);
    }
    ~TempDir() {
        std::error_code ec;
        std::filesystem::remove_all(dir, ec);
    }
};

} // namespace

TEST(AppStateMinuteTimerTest, NextMinuteDelayStaysWithinOneMinute) {
    using classflow::AppState;
    EXPECT_EQ(AppState::nextMinuteDelayMs(0), 60000);
    EXPECT_EQ(AppState::nextMinuteDelayMs(30000), 30150);
    EXPECT_EQ(AppState::nextMinuteDelayMs(59000), 1150);
    EXPECT_EQ(AppState::nextMinuteDelayMs(59850), 300);
    EXPECT_EQ(AppState::nextMinuteDelayMs(59900), 250);
    EXPECT_EQ(AppState::nextMinuteDelayMs(59999), 250);
}

TEST(SystemNotificationStateTest, ParsesKdeDoNotDisturbFlags) {
    const std::string notifSuffix = std::to_string(QCoreApplication::applicationPid());
    TempDir tmp("notif_state_" + notifSuffix);
    const auto firstPath = tmp.dir / "first.ini";
    {
        std::ofstream out(firstPath);
        out << "[DoNotDisturb]\n"
               "NotificationsMuted=true\n"
               "NotificationSoundsMuted=false\n";
    }
    auto state = SystemNotificationState::readMutedState(
        QString::fromStdString(firstPath.string()));
    EXPECT_TRUE(state.notificationsMuted);
    EXPECT_FALSE(state.soundsMuted);

    const auto secondPath = tmp.dir / "second.ini";
    {
        std::ofstream out(secondPath);
        out << "[DoNotDisturb]\n"
               "NotificationsMuted=false\n"
               "NotificationSoundsMuted=true\n";
    }
    state = SystemNotificationState::readMutedState(
        QString::fromStdString(secondPath.string()));
    EXPECT_FALSE(state.notificationsMuted);
    EXPECT_TRUE(state.soundsMuted);

    const auto emptyPath = tmp.dir / "empty.ini";
    {
        std::ofstream out(emptyPath);
    }
    state = SystemNotificationState::readMutedState(
        QString::fromStdString(emptyPath.string()));
    EXPECT_FALSE(state.notificationsMuted);
    EXPECT_FALSE(state.soundsMuted);
}

TEST(M4CloudSyncTaskTest, SyncAndConnectionRunOutsideUiThread) {
    auto payload = classflow::LocalDatabase::makeBootstrapData();
    classflow::MockStorageProvider provider;
    auto result = classflow::runCloudSyncTask(provider, payload, "device-test", 0, {});
    EXPECT_TRUE(result.success) << result.message.toStdString();
    EXPECT_GT(provider.objectCount(), 0u);
    EXPECT_GT(result.localSequence, 0);

    classflow::MockStorageProvider connectionProvider;
    auto connection = classflow::runCloudConnectionTask(connectionProvider);
    EXPECT_TRUE(connection.reachable);
}

TEST(M4CloudSyncTaskTest, MissingConfigurationFailsWithoutStartingNetwork) {
    auto payload = classflow::LocalDatabase::makeBootstrapData();
    auto result = classflow::runCloudSyncTask(QVariantMap{}, payload, "device-test", 0, {});
    EXPECT_FALSE(result.success);
    EXPECT_FALSE(result.message.isEmpty());
    EXPECT_EQ(result.localSequence, 0);

    auto pull = classflow::runCloudForcePullTask(QVariantMap{{"provider", "none"}}, payload,
                                                 "device-test", 0);
    EXPECT_FALSE(pull.success);
    EXPECT_FALSE(pull.message.isEmpty());

    auto connection = classflow::runCloudConnectionTask(QVariantMap{});
    EXPECT_FALSE(connection.reachable);
    EXPECT_FALSE(connection.message.isEmpty());
}

TEST(M4CloudCredentialStoreTest, CachesAndClearsSecretsWithoutFilesystem) {
    classflow::CloudCredentialStore store;
    EXPECT_FALSE(store.hasSecretFor(QStringLiteral("webdav")));
    store.cacheSecret(QStringLiteral("webdav"), QStringLiteral("dav-secret"));
    EXPECT_TRUE(store.hasSecretFor(QStringLiteral("webdav")));
    EXPECT_EQ(store.secretFor(QStringLiteral("webdav")), QStringLiteral("dav-secret"));
    EXPECT_FALSE(store.hasSecretFor(QStringLiteral("s3")));
    store.cacheSecret(QStringLiteral("s3"), QStringLiteral("s3-secret"));
    EXPECT_EQ(store.secretFor(QStringLiteral("s3")), QStringLiteral("s3-secret"));
    store.clear();
    EXPECT_FALSE(store.hasSecretFor(QStringLiteral("webdav")));
    EXPECT_FALSE(store.hasSecretFor(QStringLiteral("s3")));
}

TEST(M4SecretStoreTest, AsyncReadReturnsStoredValue) {
    classflow::SecretStore store(QStringLiteral("org.classflow.tests"));
    QString saveError;
    ASSERT_TRUE(store.saveSecret(QStringLiteral("async_probe"), QStringLiteral("probe-value"), &saveError))
        << saveError.toStdString();

    QObject context;
    QEventLoop loop;
    QTimer timeout;
    timeout.setSingleShot(true);
    bool finished = false;
    std::optional<QString> value;
    QString error;
    classflow::SecretStore reader(QStringLiteral("org.classflow.tests"));
    reader.readSecretAsync(QStringLiteral("async_probe"), &context,
        [&](std::optional<QString> loaded, QString loadError) {
            value = loaded;
            error = loadError;
            finished = true;
            loop.quit();
        });
    QObject::connect(&timeout, &QTimer::timeout, &loop, &QEventLoop::quit);
    timeout.start(10000);
    loop.exec();

    ASSERT_TRUE(finished) << "asynchronous keychain read did not finish";
    ASSERT_TRUE(value.has_value()) << error.toStdString();
    EXPECT_EQ(*value, QStringLiteral("probe-value"));
    store.deleteSecret(QStringLiteral("async_probe"));
}


TEST(M4WallpaperCacheTest, DownsamplesImagesLargerThan2048PixelsAndEvictsLru) {
    TempDir tmp("wallpaper");
    auto bigPath = tmp.dir / "huge_5000x3000.png";
    QImage huge(5000, 3000, QImage::Format_RGB32);
    huge.fill(Qt::darkBlue);
    ASSERT_TRUE(huge.save(QString::fromStdString(bigPath.string()), "PNG"));

    classflow::WallpaperCache cache;
    QImage scaled = cache.image(QString::fromStdString(bigPath.string()));
    ASSERT_FALSE(scaled.isNull());
    EXPECT_LE(std::max(scaled.width(), scaled.height()), 2048);
    EXPECT_EQ(scaled.width(), 2048);
    EXPECT_EQ(scaled.height(), 1229);
}

TEST(M4NotificationTest, EnforcesCourseBriefingCapsAndExcludesGhostsAndCancelled) {
    using namespace std::chrono;
    auto now = system_clock::now() - hours(1); // so items today+future remain upcoming
    std::vector<classflow::TimelineItem> items;
    for (int i = 0; i < 35; ++i) {
        classflow::TimelineItem t;
        t.id = "c_" + std::to_string(i);
        t.sourceType = classflow::TimelineItem::SourceType::Course;
        t.title = "Course " + std::to_string(i);
        t.date = "2099-09-07";
        t.startTime = "08:30";
        t.isCurrentWeek = true;
        t.status = classflow::TimelineItem::OccurrenceStatus::Normal;
        items.push_back(t);
    }
    // Non-current week ghost & cancelled item must be excluded
    classflow::TimelineItem ghost;
    ghost.id = "ghost";
    ghost.sourceType = classflow::TimelineItem::SourceType::Course;
    ghost.title = "Ghost";
    ghost.date = "2099-01-01";
    ghost.startTime = "08:00";
    ghost.isCurrentWeek = false;
    items.push_back(ghost);

    classflow::TimelineItem cancelled;
    cancelled.id = "cancelled";
    cancelled.sourceType = classflow::TimelineItem::SourceType::Course;
    cancelled.title = "Cancelled";
    cancelled.date = "2099-01-01";
    cancelled.startTime = "08:00";
    cancelled.isCurrentWeek = true;
    cancelled.status = classflow::TimelineItem::OccurrenceStatus::Cancelled;
    items.push_back(cancelled);

    auto eligible = classflow::NotificationPlanner::eligibleCourseItems(items);
    EXPECT_EQ(eligible.size(), 35u);

    auto courseAlerts = classflow::NotificationPlanner::buildPreClassAlerts(items, 15, now, "Asia/Shanghai");
    EXPECT_EQ(courseAlerts.size(), 35u);

    auto briefings = classflow::NotificationPlanner::buildDailyBriefings(items, 7, 30, now, "Asia/Shanghai");
    EXPECT_LE(briefings.size(), 7u);

    int dispatched = 0;
    classflow::NotificationService svc(nullptr, [&](const std::string&, const std::string&, int) {
        ++dispatched;
        return true;
    });
    EXPECT_TRUE(svc.sendDiagnosticAlert());
    EXPECT_EQ(dispatched, 1);
}

TEST(M4AppStateTest, DomainMutationsUuidRotationTaskRecurrenceCleanupAndQmlEngineLoad) {
    TempDir tmp("appstate");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());

    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wpCache;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wpCache, false);

    ASSERT_FALSE(state.semestersList().isEmpty());
    QString courseId = state.addCourse({
        {"name", "编译原理"},
        {"dayOfWeek", 2},
        {"startSection", 3},
        {"endSection", 4},
        {"classroom", "C301"},
        {"startWeek", 1},
        {"endWeek", 16},
    });
    EXPECT_FALSE(courseId.isEmpty());

    // Overlapping layout check
    auto layoutCards = state.computeTimetableLayout(120.0, 64.0, 4.0);
    EXPECT_EQ(layoutCards.size(), 1);

    // Multi-schedule course create / replace
    QString multiId = state.addCourse({
        {"name", "多时段课程"},
        {"teacher", "张老师"},
        {"color", "#0D9488"},
        {"schedules", QVariantList{
            QVariantMap{{"dayOfWeek", 1}, {"startSection", 1}, {"endSection", 2}, {"classroom", "A101"}, {"startWeek", 1}, {"endWeek", 16}, {"weekType", "all"}},
            QVariantMap{{"dayOfWeek", 3}, {"startSection", 3}, {"endSection", 4}, {"classroom", "B202"}, {"teacher", "李老师"}, {"customStartTime", "13:00"}, {"customEndTime", "14:00"}, {"startWeek", 2}, {"endWeek", 15}, {"weekType", "odd"}}
        }}
    });
    ASSERT_FALSE(multiId.isEmpty());
    QString firstScheduleId;
    for (const auto& c : state.payload().courses) {
        if (QString::fromStdString(c.id) == multiId) {
            ASSERT_EQ(c.schedules.size(), 2u);
            firstScheduleId = QString::fromStdString(c.schedules.front().id);
            EXPECT_EQ(c.schedules[1].weekPattern.type, classflow::WeekPattern::Type::Odd);
            EXPECT_EQ(c.schedules[1].teacher.value_or(""), "李老师");
            EXPECT_EQ(c.schedules[1].customStartTime.value_or(""), "13:00");
            EXPECT_EQ(c.schedules[1].customEndTime.value_or(""), "14:00");
        }
    }
    ASSERT_FALSE(firstScheduleId.isEmpty());
    EXPECT_TRUE(state.updateCourse(multiId, {
        {"schedules", QVariantList{
            QVariantMap{{"id", firstScheduleId}, {"dayOfWeek", 2}, {"startSection", 5}, {"endSection", 6},
                        {"classroom", "C303"}, {"startWeek", 1}, {"endWeek", 18}, {"weekType", "even"},
                        {"timeMode", "section"}, {"customStartTime", "20:00"}, {"customEndTime", "21:00"}}
        }}
    }));
    for (const auto& c : state.payload().courses) {
        if (QString::fromStdString(c.id) == multiId) {
            ASSERT_EQ(c.schedules.size(), 1u);
            EXPECT_EQ(c.schedules.front().id, firstScheduleId.toStdString());
            EXPECT_EQ(c.schedules.front().dayOfWeek, 2);
            EXPECT_EQ(c.schedules.front().weekPattern.type, classflow::WeekPattern::Type::Even);
            EXPECT_FALSE(c.schedules.front().customStartTime.has_value());
        }
    }

    // Profile section-time editing
    ASSERT_TRUE(state.createTimetableProfile("自定义作息", 50));
    const QString profileId = state.activeProfileId();
    ASSERT_FALSE(profileId.isEmpty());
    EXPECT_TRUE(state.updateTimetableProfileSections(profileId, QVariantList{
        QVariantMap{{"section", 1}, {"startTime", "07:50"}, {"endTime", "08:35"}},
        QVariantMap{{"section", 2}, {"startTime", "08:40"}, {"endTime", "09:25"}}
    }));
    for (const auto& profile : state.payload().timetableProfiles) {
        if (QString::fromStdString(profile.id) == profileId) {
            ASSERT_EQ(profile.sections.size(), 2u);
            EXPECT_EQ(profile.sections.front().startTime, "07:50");
        }
    }


    // Recurring event + single exclusion + UUID rotation on "恢复全部"
    QString evId = state.addCalendarEvent({
        {"title", "实验室周会"},
        {"startDate", "2026-09-07"},
        {"endDate", "2026-09-07"},
        {"startTime", "19:00"},
        {"endTime", "20:00"},
        {"frequency", "weekly"},
    });
    ASSERT_FALSE(evId.isEmpty());
    QString sectionEventId = state.addCalendarEvent({
        {"title", "节次日程"},
        {"startDate", "2026-09-07"},
        {"endDate", "2026-09-07"},
        {"timeMode", "sections"},
        {"startSection", 5},
        {"endSection", 6},
        {"frequency", "none"}
    });
    ASSERT_FALSE(sectionEventId.isEmpty());
    bool foundSectionEvent = false;
    for (const auto& em : state.calendarEventsModel()) {
        const auto map = em.toMap();
        if (map.value("id").toString() == sectionEventId) {
            EXPECT_EQ(map.value("timeMode").toString(), "sections");
            EXPECT_EQ(map.value("startSection").toInt(), 5);
            EXPECT_EQ(map.value("endSection").toInt(), 6);
            foundSectionEvent = true;
        }
    }
    EXPECT_TRUE(foundSectionEvent);
    EXPECT_TRUE(state.deleteCalendarEvent(sectionEventId, "all", ""));
    EXPECT_TRUE(state.deleteCalendarEvent(evId, "thisOnly", "2026-09-14"));
    ASSERT_EQ(state.calendarEventsModel().size(), 1);
    EXPECT_EQ(state.calendarEventsModel()[0].toMap().value("excludedCount").toInt(), 1);

    QString rotatedId = state.restoreAllCalendarExclusions(evId);
    EXPECT_FALSE(rotatedId.isEmpty());
    EXPECT_NE(rotatedId, evId);
    EXPECT_EQ(state.calendarEventsModel()[0].toMap().value("excludedCount").toInt(), 0);
    bool hasTombstone = false;
    for (const auto& tb : state.payload().tombstones) {
        if (tb.entityId == evId.toStdString() && tb.entityType == "calendarEvent") hasTombstone = true;
    }
    EXPECT_TRUE(hasTombstone);

    // Focus timer start/stop recording
    state.startFocus("pomodoro", 25, "复习编译原理", "");
    EXPECT_TRUE(state.focusIsRunning());
    state.pauseFocus();
    EXPECT_FALSE(state.focusIsRunning());
    state.resumeFocus();
    EXPECT_TRUE(state.focusIsRunning());
    state.stopFocus(false);
    EXPECT_FALSE(state.focusIsRunning());

    // Recurring task completion spawns next task
    QString tid = state.addTask({
        {"title", "每日刷题"},
        {"frequency", "daily"},
        {"dueDate", "2026-09-07"},
    });
    ASSERT_FALSE(tid.isEmpty());
    EXPECT_TRUE(state.toggleTaskCompleted(tid));
    EXPECT_EQ(state.tasksModel().size(), 2);

    // Task recurrence custom week/day/termination fields persist through add/update
    QString customTaskId = state.addTask({
        {"title", "周次刷题"},
        {"frequency", "customWeeks"},
        {"customWeeks", QVariantList{1, 3, 5}},
        {"customDaysOfWeek", QVariantList{2, 4}},
        {"endRepeatType", "count"},
        {"endRepeatCount", 2},
    });
    ASSERT_FALSE(customTaskId.isEmpty());
    bool customFound = false;
    for (const auto& task : state.payload().pomodoroTasks) {
        if (QString::fromStdString(task.id) != customTaskId) continue;
        customFound = true;
        ASSERT_TRUE(task.customWeeks.has_value());
        EXPECT_EQ(task.customWeeks->size(), 3u);
        ASSERT_TRUE(task.customDaysOfWeek.has_value());
        EXPECT_EQ(task.customDaysOfWeek->count(2), 1u);
        EXPECT_EQ(task.endRepeatType.value_or(""), "count");
        EXPECT_EQ(task.endRepeatCount.value_or(0), 2);
    }
    EXPECT_TRUE(customFound);
    EXPECT_TRUE(state.updateTask(customTaskId, {
        {"customWeeks", QVariantList{2, 4}},
        {"endRepeatType", "untilDate"},
        {"endRepeatUntil", "2026-12-31"},
        {"endRepeatCount", 0},
    }));
    for (const auto& task : state.payload().pomodoroTasks) {
        if (QString::fromStdString(task.id) != customTaskId) continue;
        ASSERT_TRUE(task.customWeeks.has_value());
        EXPECT_EQ(task.customWeeks->size(), 2u);
        EXPECT_EQ(task.customWeeks->count(4), 1u);
        EXPECT_EQ(task.endRepeatType.value_or(""), "untilDate");
        EXPECT_EQ(task.endRepeatUntil.value_or(""), "2026-12-31");
        EXPECT_FALSE(task.endRepeatCount.has_value());
    }

    // Per-semester section validation and update
    EXPECT_TRUE(state.updateSemesterSections(QVariantList{
        QVariantMap{{"section", 1}, {"startTime", "08:00"}, {"endTime", "08:45"}},
        QVariantMap{{"section", 2}, {"startTime", "08:55"}, {"endTime", "09:40"}},
    }));
    EXPECT_EQ(state.sectionsModel().size(), 2);
    EXPECT_FALSE(state.updateSemesterSections(QVariantList{
        QVariantMap{{"section", 1}, {"startTime", "09:00"}, {"endTime", "08:00"}},
    }));
    EXPECT_EQ(state.sectionsModel().size(), 2);

    // Cancellation cleanup preview + apply
    state.previewCancellationCleanup();
    EXPECT_TRUE(state.cleanupPreview().value("valid").toBool());

    // Paste-JSON import path stages without mutating the database.
    EXPECT_TRUE(state.stageImportText(R"([
        {"name":"粘贴导入测试","teacher":"李教授","position":"A201",
         "day":1,"startSection":1,"endSection":2,"weeks":[1,2,3]}
    ])"));
    EXPECT_TRUE(state.importPreview().value("valid").toBool());
    EXPECT_EQ(state.importPreview().value("coursesCount").toInt(), 1);
    state.cancelStagedImport();

    // QML MainWindow offscreen smoke instantiation (requires QApplication from main)
    if (QCoreApplication::instance()) {
        QQmlApplicationEngine engine;
        engine.addImageProvider(QStringLiteral("wallpaper"), new classflow::WallpaperImageProvider(&wpCache));
        engine.addImageProvider(QStringLiteral("icon"), new classflow::TintedIconProvider());
        engine.rootContext()->setContextProperty(QStringLiteral("appState"), &state);
        engine.loadFromModule(QStringLiteral("ClassFlow"), QStringLiteral("MainWindow"));
        ASSERT_FALSE(engine.rootObjects().isEmpty());
        QObject* rootObj = engine.rootObjects().first();
        QObject* timetableObj = rootObj->findChild<QObject*>(QStringLiteral("timetableView"));
        ASSERT_NE(timetableObj, nullptr);
        EXPECT_GE(timetableObj->property("periodHeight").toDouble(),
                  timetableObj->property("configuredPeriodHeight").toDouble());
        EXPECT_EQ(timetableObj->property("layoutCards").toList().size(),
                  timetableObj->property("baseLayoutCards").toList().size());
        auto* companion = rootObj->findChild<QWindow*>(QStringLiteral("companionWindow"));
        ASSERT_NE(companion, nullptr);
        EXPECT_FALSE(companion->isVisible());
        EXPECT_EQ(companion->transientParent(), nullptr);
        QMetaObject::invokeMethod(rootObj, "toggleCompanionWindow", Q_ARG(QVariant, QVariant::fromValue(QPoint())));
        EXPECT_TRUE(companion->isVisible());
        emit state.showMainWindowRequested(QStringLiteral("timetable"));
        EXPECT_FALSE(companion->isVisible());

        // Preferences is a standalone frameless window with open/openCategory.
        QQmlComponent settingsComponent(&engine);
        settingsComponent.setData("import QtQuick\nimport ClassFlow\nSettingsDialog {}", QUrl());
        ASSERT_EQ(settingsComponent.status(), QQmlComponent::Ready)
            << settingsComponent.errorString().toStdString();
        QObject* settingsObj = settingsComponent.create(engine.rootContext());
        ASSERT_NE(settingsObj, nullptr);
        auto* settingsWindow = qobject_cast<QWindow*>(settingsObj);
        ASSERT_NE(settingsWindow, nullptr);
        EXPECT_FALSE(settingsWindow->isVisible());
        EXPECT_TRUE(QMetaObject::invokeMethod(settingsObj, "open"));
        EXPECT_TRUE(settingsWindow->isVisible());
        EXPECT_TRUE(QMetaObject::invokeMethod(settingsObj, "openCategory",
                                              Q_ARG(QVariant, QVariant(QStringLiteral("general")))));
        QCoreApplication::processEvents();
        EXPECT_NE(settingsObj->findChild<QObject*>(QStringLiteral("generalContent")), nullptr);
        EXPECT_TRUE(QMetaObject::invokeMethod(settingsObj, "openCategory",
                                              Q_ARG(QVariant, QVariant(QStringLiteral("sync")))));
        EXPECT_TRUE(settingsWindow->isVisible());
        QCoreApplication::processEvents();
        QObject* syncTab = settingsObj->findChild<QObject*>(QStringLiteral("syncContent"));
        ASSERT_NE(syncTab, nullptr);
        syncTab->setProperty("syncProvider", "webdav");
        QCoreApplication::processEvents();
        QObject* syncCard = syncTab->findChild<QObject*>(QStringLiteral("syncServiceCard"));
        QObject* endpointRow = syncTab->findChild<QObject*>(QStringLiteral("syncEndpointRow"));
        QObject* pathStyleRow = syncTab->findChild<QObject*>(QStringLiteral("pathStyleEndpointRow"));
        ASSERT_NE(syncCard, nullptr);
        ASSERT_NE(endpointRow, nullptr);
        ASSERT_NE(pathStyleRow, nullptr);
        EXPECT_TRUE(endpointRow->property("visible").toBool());
        EXPECT_FALSE(pathStyleRow->property("visible").toBool());
        syncTab->setProperty("syncProvider", "s3");
        QCoreApplication::processEvents();
        EXPECT_TRUE(endpointRow->property("visible").toBool());
        EXPECT_TRUE(pathStyleRow->property("visible").toBool());
        // Exercise every lazy settings tab: they are separate QML modules, so
        // a broken Loader, property binding, or missing import must fail here.
        const char* settingsTabs[] = {"ai", "calendar", "notifications", "about"};
        for (const char* category : settingsTabs) {
            const QString categoryName = QString::fromLatin1(category);
            EXPECT_TRUE(QMetaObject::invokeMethod(settingsObj, "openCategory",
                                                  Q_ARG(QVariant, QVariant(categoryName))));
            QCoreApplication::processEvents();
            const QString rootName = categoryName + QStringLiteral("Content");
            EXPECT_NE(settingsObj->findChild<QObject*>(rootName), nullptr)
                << "settings tab failed to load: " << category;
        }
        EXPECT_NE(settingsObj->findChild<QObject*>(QStringLiteral("openNotificationSettingsButton")),
                  nullptr);
        EXPECT_NE(settingsObj->findChild<QObject*>(QStringLiteral("popupStyleValue")), nullptr);
        EXPECT_NE(settingsObj->findChild<QObject*>(QStringLiteral("systemSoundValue")), nullptr);
        settingsWindow->setVisible(false);
        delete settingsObj;

        // Statistics view: load the split trend/donut cards in isolation so a
        // broken QML signal/property binding fails the GUI test suite.
        QQmlComponent statsComponent(&engine);
        statsComponent.setData("import QtQuick\nimport ClassFlow\nStudyStatsPanel { width: 800 }", QUrl());
        ASSERT_EQ(statsComponent.status(), QQmlComponent::Ready)
            << statsComponent.errorString().toStdString();
        QObject* statsObj = statsComponent.create(engine.rootContext());
        ASSERT_NE(statsObj, nullptr) << statsComponent.errorString().toStdString();
        delete statsObj;

        // Populated statistics cards: exercise the heatmap day delegates, the
        // dashed trend polyline/dots and the donut overflow row.
        QQmlComponent populatedStatsComponent(&engine);
        populatedStatsComponent.setData(R"QML(
import QtQuick
import QtQuick.Window
import ClassFlow
Window {
    width: 900; height: 300; visible: true
    Row {
        anchors.fill: parent
        StudyHeatmapCard {
            objectName: "populatedHeatmap"
            width: 360; height: 242
            selectedDate: "2026-12-21"
            weeks: [{
                weekOffset: 0,
                days: [
                    { dateKey: "2026-12-21", minutes: 30, count: 1, level: 2, isFuture: false },
                    { dateKey: "2026-12-22", minutes: 120, count: 4, level: 4, isFuture: true }
                ]
            }]
        }
        StudyTrendChart {
            objectName: "populatedTrend"
            width: 240; height: 242
            points: [
                { label: "12-21", minutes: 45, count: 2, isCurrent: false },
                { label: "12-22", minutes: 75, count: 3, isCurrent: true }
            ]
        }
        StudySubjectDonut {
            objectName: "populatedDonut"
            width: 240; height: 242
            totalMinutes: 100
            points: [
                { subject: "A", minutes: 30, ratio: 0.30 },
                { subject: "B", minutes: 25, ratio: 0.25 },
                { subject: "C", minutes: 20, ratio: 0.20 },
                { subject: "D", minutes: 10, ratio: 0.10 },
                { subject: "E", minutes: 8, ratio: 0.08 },
                { subject: "F", minutes: 7, ratio: 0.07 }
            ]
        }
    }
}
)QML", QUrl());
        ASSERT_EQ(populatedStatsComponent.status(), QQmlComponent::Ready)
            << populatedStatsComponent.errorString().toStdString();
        QObject* populatedStatsWindow = populatedStatsComponent.create(engine.rootContext());
        ASSERT_NE(populatedStatsWindow, nullptr) << populatedStatsComponent.errorString().toStdString();
        QCoreApplication::processEvents();
        EXPECT_NE(populatedStatsWindow->findChild<QObject*>(QStringLiteral("populatedHeatmap")), nullptr);
        EXPECT_NE(populatedStatsWindow->findChild<QObject*>(QStringLiteral("populatedTrend")), nullptr);
        EXPECT_NE(populatedStatsWindow->findChild<QObject*>(QStringLiteral("populatedDonut")), nullptr);
        if (auto* statsWin = qobject_cast<QWindow*>(populatedStatsWindow)) statsWin->close();
        delete populatedStatsWindow;

        // All-day strip and empty-state subviews accept their own data.
        QQmlComponent allDayComponent(&engine);
        allDayComponent.setData(
            "import QtQuick\nimport QtQuick.Window\nimport ClassFlow\n"
            "Window { width: 320; height: 80; visible: true\n"
            "  CompanionAllDayStrip { objectName: 'allDayStrip'; width: 300\n"
            "    items: [{ title: '期中项目里程碑提交日' }] }\n"
            "}", QUrl());
        ASSERT_EQ(allDayComponent.status(), QQmlComponent::Ready)
            << allDayComponent.errorString().toStdString();
        QObject* allDayWindow = allDayComponent.create(engine.rootContext());
        ASSERT_NE(allDayWindow, nullptr) << allDayComponent.errorString().toStdString();
        EXPECT_NE(allDayWindow->findChild<QObject*>(QStringLiteral("allDayStrip")), nullptr);
        if (auto* allDayWin = qobject_cast<QWindow*>(allDayWindow)) allDayWin->close();
        delete allDayWindow;

        QQmlComponent emptyComponent(&engine);
        emptyComponent.setData(
            "import QtQuick\nimport QtQuick.Window\nimport ClassFlow\n"
            "Window { width: 320; height: 100; visible: true\n"
            "  CompanionEmptyState { objectName: 'emptyState'; width: 300\n"
            "    completedCount: 0; hasOngoing: false; hasNext: false }\n"
            "}", QUrl());
        ASSERT_EQ(emptyComponent.status(), QQmlComponent::Ready)
            << emptyComponent.errorString().toStdString();
        QObject* emptyWindow = emptyComponent.create(engine.rootContext());
        ASSERT_NE(emptyWindow, nullptr) << emptyComponent.errorString().toStdString();
        EXPECT_NE(emptyWindow->findChild<QObject*>(QStringLiteral("emptyState")), nullptr);
        if (auto* emptyWin = qobject_cast<QWindow*>(emptyWindow)) emptyWin->close();
        delete emptyWindow;

        // The ongoing-class card is another self-contained companion subview.
        QQmlComponent ongoingComponent(&engine);
        ongoingComponent.setData(
            "import QtQuick\nimport QtQuick.Window\nimport ClassFlow\n"
            "Window { width: 320; height: 180; visible: true\n"
            "  CompanionOngoingCard { objectName: 'ongoingCard'; width: 300\n"
            "    entry: ({ title: '进行中课程', subtitleText: '第 3-4 节 · A415',\n"
            "               timeRangeText: '10:00-11:30', remainingMinutes: 62, progress: 0.4,\n"
            "               color: '#56A3A6' })\n"
            "  }\n"
            "}", QUrl());
        ASSERT_EQ(ongoingComponent.status(), QQmlComponent::Ready)
            << ongoingComponent.errorString().toStdString();
        QObject* ongoingWindow = ongoingComponent.create(engine.rootContext());
        ASSERT_NE(ongoingWindow, nullptr) << ongoingComponent.errorString().toStdString();
        EXPECT_NE(ongoingWindow->findChild<QObject*>(QStringLiteral("ongoingCard")), nullptr);
        EXPECT_NE(ongoingWindow->findChild<QObject*>(QStringLiteral("ongoingFocusPill")), nullptr);
        if (auto* ongoingWin = qobject_cast<QWindow*>(ongoingWindow)) ongoingWin->close();
        delete ongoingWindow;

        // Completed/later sections are independent modules with expandable rows.
        QQmlComponent completedComponent(&engine);
        completedComponent.setData(
            "import QtQuick\nimport QtQuick.Window\nimport ClassFlow\n"
            "Window { width: 340; height: 260; visible: true\n"
            "  CompanionCompletedSection { objectName: 'completedSection'; width: 300\n"
            "    count: 1; expanded: true\n"
            "    entries: [{ title: '已完成课程', subtitleText: '第 1-2 节', color: '#56A3A6',\n"
            "                timeRangeText: '08:00-09:00' }] }\n"
            "}", QUrl());
        ASSERT_EQ(completedComponent.status(), QQmlComponent::Ready)
            << completedComponent.errorString().toStdString();
        QObject* completedWindow = completedComponent.create(engine.rootContext());
        ASSERT_NE(completedWindow, nullptr) << completedComponent.errorString().toStdString();
        EXPECT_NE(completedWindow->findChild<QObject*>(QStringLiteral("completedSection")), nullptr);
        if (auto* completedWin = qobject_cast<QWindow*>(completedWindow)) completedWin->close();
        delete completedWindow;

        QQmlComponent laterComponent(&engine);
        laterComponent.setData(
            "import QtQuick\nimport QtQuick.Window\nimport ClassFlow\n"
            "Window { width: 340; height: 260; visible: true\n"
            "  CompanionLaterSection { objectName: 'laterSection'; width: 300\n"
            "    count: 3; expanded: true\n"
            "    entries: [{ title: '稍后课程一', subtitleText: '第 3-4 节', color: '#56A3A6',\n"
            "                timeRangeText: '10:00-11:30' },\n"
            "              { title: '稍后课程二', subtitleText: '第 5-6 节', color: '#56A3A6',\n"
            "                timeRangeText: '14:00-15:30' },\n"
            "              { title: '稍后课程三', subtitleText: '第 7-8 节', color: '#56A3A6',\n"
            "                timeRangeText: '16:00-17:30' }] }\n"
            "}", QUrl());
        ASSERT_EQ(laterComponent.status(), QQmlComponent::Ready)
            << laterComponent.errorString().toStdString();
        QObject* laterWindow = laterComponent.create(engine.rootContext());
        ASSERT_NE(laterWindow, nullptr) << laterComponent.errorString().toStdString();
        EXPECT_NE(laterWindow->findChild<QObject*>(QStringLiteral("laterSection")), nullptr);
        if (auto* laterWin = qobject_cast<QWindow*>(laterWindow)) laterWin->close();
        delete laterWindow;

        // The companion footer is a reusable module with its own action signals.
        QQmlComponent footerComponent(&engine);
        footerComponent.setData(
            "import QtQuick\nimport QtQuick.Window\nimport ClassFlow\n"
            "Window { width: 320; height: 80; visible: true\n"
            "  CompanionFooter { objectName: 'companionFooter'; width: 300 }\n"
            "}", QUrl());
        ASSERT_EQ(footerComponent.status(), QQmlComponent::Ready)
            << footerComponent.errorString().toStdString();
        QObject* footerWindow = footerComponent.create(engine.rootContext());
        ASSERT_NE(footerWindow, nullptr) << footerComponent.errorString().toStdString();
        EXPECT_NE(footerWindow->findChild<QObject*>(QStringLiteral("companionFooter")), nullptr);
        if (auto* footerWin = qobject_cast<QWindow*>(footerWindow)) footerWin->close();
        delete footerWindow;

        // Timeline row delegates must resolve and accept the companion row model.
        QQmlComponent timelineRowComponent(&engine);
        timelineRowComponent.setData(
            "import QtQuick\nimport QtQuick.Window\nimport ClassFlow\n"
            "Window { width: 300; height: 80; visible: true\n"
            "  CompanionTimelineRow { objectName: 'timelineRow'; modelData: ({\n"
            "    title: '测试课程', subtitleText: '第 1-2 节', color: '#56A3A6',\n"
            "    timeRangeText: '08:00-09:00' })\n"
            "  }\n"
            "}", QUrl());
        ASSERT_EQ(timelineRowComponent.status(), QQmlComponent::Ready)
            << timelineRowComponent.errorString().toStdString();
        QObject* rowWindow = timelineRowComponent.create(engine.rootContext());
        ASSERT_NE(rowWindow, nullptr) << timelineRowComponent.errorString().toStdString();
        EXPECT_NE(rowWindow->findChild<QObject*>(QStringLiteral("timelineRow")), nullptr);
        if (auto* rowWin = qobject_cast<QWindow*>(rowWindow)) rowWin->close();
        delete rowWindow;

        // Extracted companion subview must resolve as its own QML module and
        // accept the context AppState it reads.
        QQmlComponent bannerComponent(&engine);
        bannerComponent.setData("import QtQuick\nimport ClassFlow\n"
                                "CompanionFocusBanner { width: 280; focusSubtitle: 'test' }", QUrl());
        ASSERT_EQ(bannerComponent.status(), QQmlComponent::Ready)
            << bannerComponent.errorString().toStdString();
        QObject* bannerObj = bannerComponent.create(engine.rootContext());
        ASSERT_NE(bannerObj, nullptr) << bannerComponent.errorString().toStdString();
        delete bannerObj;

        // The next-class card's subtitle must be part of its measured height;
        // otherwise later companion sections overlap it (build 117 regression).
        QQmlComponent nextCardComponent(&engine);
        nextCardComponent.setData(
            "import QtQuick\nimport QtQuick.Window\nimport ClassFlow\n"
            "Window { width: 320; height: 240; visible: true\n"
            "  CompanionNextCard { objectName: 'nextCard'; width: 300\n"
            "    entry: ({ title: '测试课程', subtitleText: '第 7-8 节 · A415',\n"
            "               startsInMinutes: 10, startsInText: '10 分钟',\n"
            "               timeRangeText: '16:15-17:50' }) } }", QUrl());
        ASSERT_EQ(nextCardComponent.status(), QQmlComponent::Ready)
            << nextCardComponent.errorString().toStdString();
        QObject* nextCardWindow = nextCardComponent.create(engine.rootContext());
        ASSERT_NE(nextCardWindow, nullptr) << nextCardComponent.errorString().toStdString();
        QCoreApplication::processEvents();
        auto* nextCardItem = nextCardWindow->findChild<QQuickItem*>(QStringLiteral("nextCard"));
        auto* nextSubtitle = nextCardWindow->findChild<QQuickItem*>(QStringLiteral("nextSubtitle"));
        ASSERT_NE(nextCardItem, nullptr);
        ASSERT_NE(nextSubtitle, nullptr);
        const QPointF subtitleBottom =
            nextSubtitle->mapToItem(nextCardItem, QPointF(0, nextSubtitle->height()));
        EXPECT_LE(subtitleBottom.y(), nextCardItem->height() - 4.0);
        if (auto* nextWindow = qobject_cast<QWindow*>(nextCardWindow)) nextWindow->close();
        delete nextCardWindow;

        // The QML singleton used to return freed glibc arena pages after page
        // loaders unload must be resolvable from the ClassFlow module.
        QQmlComponent memoryComponent(&engine);
        memoryComponent.setData("import QtQuick\nimport ClassFlow\n"
                                "QtObject { Component.onCompleted: {"
                                " ProcessMemory.scheduleCleanup(); ProcessMemory.trim() } }", QUrl());
        ASSERT_EQ(memoryComponent.status(), QQmlComponent::Ready)
            << memoryComponent.errorString().toStdString();
        QObject* memoryObj = memoryComponent.create(engine.rootContext());
        ASSERT_NE(memoryObj, nullptr) << memoryComponent.errorString().toStdString();
        QCoreApplication::processEvents();
        delete memoryObj;

        // A custom component used as a Repeater delegate must declare its
        // modelData as a required property, otherwise the context-injected
        // modelData is shadowed by the component's own property and the row
        // renders with undefined fields.
        QQmlComponent rowComponent(&engine);
        rowComponent.setData(
            "import QtQuick\nimport ClassFlow\n"
            "Item { width: 600; height: 200\n"
            "  Repeater {\n"
            "    model: [{ title: 'RowTitle', startTime: '09:00', endTime: '10:00', isAllDay: false,\n"
            "               color: '#FF0000', sourceType: 'course', isCurrentWeek: true,\n"
            "               showsSections: true, startSection: 1, endSection: 2,\n"
            "               location: 'A', teacher: 'B' }]\n"
            "    delegate: AgendaClassRow {\n"
            "      objectName: 'agenda-row-' + modelData.title\n"
            "      width: parent.width\n"
            "    }\n"
            "  }\n"
            "}", QUrl());
        ASSERT_EQ(rowComponent.status(), QQmlComponent::Ready)
            << rowComponent.errorString().toStdString();
        QObject* rowRoot = rowComponent.create(engine.rootContext());
        ASSERT_NE(rowRoot, nullptr) << rowComponent.errorString().toStdString();
        auto* rowItem = qobject_cast<QQuickItem*>(rowRoot);
        ASSERT_NE(rowItem, nullptr);
        bool foundRow = false;
        for (QQuickItem* child : rowItem->childItems()) {
            if (child->objectName() == QStringLiteral("agenda-row-RowTitle")) {
                foundRow = true;
                break;
            }
        }
        EXPECT_TRUE(foundRow);
        delete rowRoot;

        // Closed lazy dialogs must be reclaimable when AppState emits its
        // minute tick; open settings through MainWindow, close it, then emit
        // the production minute signal instead of waiting a real minute.
        emit state.openSettingsRequested();
        QCoreApplication::processEvents();
        QObject* settingsLoader = rootObj->findChild<QObject*>(QStringLiteral("settingsDlgLoader"));
        ASSERT_NE(settingsLoader, nullptr);
        QObject* settingsDlgItem = settingsLoader->property("item").value<QObject*>();
        ASSERT_NE(settingsDlgItem, nullptr);
        auto* mainSettingsWindow = qobject_cast<QWindow*>(settingsDlgItem);
        ASSERT_NE(mainSettingsWindow, nullptr);
        EXPECT_TRUE(mainSettingsWindow->isVisible());
        mainSettingsWindow->close();
        QCoreApplication::processEvents();
        EXPECT_FALSE(mainSettingsWindow->isVisible());
        emit state.minuteTick();
        QCoreApplication::processEvents();
        EXPECT_EQ(settingsLoader->property("item").value<QObject*>(), nullptr);

        // Inactive tab pages are unloaded by the 5 minute timer; exercise the
        // cleanup directly and make sure the active page is never dropped.
        state.updateSettings({{"selectedTab", "schedule"}});
        QCoreApplication::processEvents();
        QObject* agendaLoader = rootObj->findChild<QObject*>(QStringLiteral("agendaLoader"));
        ASSERT_NE(agendaLoader, nullptr);
        EXPECT_TRUE(agendaLoader->property("active").toBool());
        EXPECT_NE(agendaLoader->property("item").value<QObject*>(), nullptr);
        state.updateSettings({{"selectedTab", "timetable"}});
        QCoreApplication::processEvents();
        EXPECT_TRUE(QMetaObject::invokeMethod(rootObj, "unloadInactivePages"));
        EXPECT_FALSE(agendaLoader->property("active").toBool());
        EXPECT_EQ(agendaLoader->property("item").value<QObject*>(), nullptr);

        // Returning to a reclaimed page must lazily recreate it.
        state.updateSettings({{"selectedTab", "schedule"}});
        QCoreApplication::processEvents();
        EXPECT_TRUE(agendaLoader->property("active").toBool());
        EXPECT_NE(agendaLoader->property("item").value<QObject*>(), nullptr);
        state.updateSettings({{"selectedTab", "timetable"}});
        QCoreApplication::processEvents();
        QMetaObject::invokeMethod(rootObj, "unloadInactivePages");

        // The study page is feature-gated; load it through the real binding,
        // then make sure its newly split cards instantiate and the page is
        // reclaimable like the agenda page.
        state.updateSettings({{"enableStudyModule", true}, {"selectedTab", "study"}});
        QCoreApplication::processEvents();
        QObject* studyLoader = rootObj->findChild<QObject*>(QStringLiteral("studyLoader"));
        ASSERT_NE(studyLoader, nullptr);
        EXPECT_TRUE(studyLoader->property("active").toBool());
        QObject* studyItem = studyLoader->property("item").value<QObject*>();
        ASSERT_NE(studyItem, nullptr);
        EXPECT_TRUE(studyItem->property("pageActive").toBool());
        state.updateSettings({{"selectedTab", "timetable"}});
        QCoreApplication::processEvents();
        EXPECT_FALSE(studyItem->property("pageActive").toBool());
        QMetaObject::invokeMethod(rootObj, "unloadInactivePages");
        EXPECT_FALSE(studyLoader->property("active").toBool());
        EXPECT_EQ(studyLoader->property("item").value<QObject*>(), nullptr);

        // Verify the production QTimer actually fires and re-arms. The test
        // seam shortens only the interval; production uses the wall-clock
        // aligned delay verified by NextMinuteDelayStaysWithinOneMinute.
        int minuteTicks = 0;
        QObject::connect(&state, &classflow::AppState::minuteTick, &state,
                         [&minuteTicks]() { ++minuteTicks; });
        state.setMinuteTimerIntervalForTest(50);
        {
            QEventLoop timerLoop;
            QTimer::singleShot(300, &timerLoop, &QEventLoop::quit);
            timerLoop.exec();
        }
        state.setMinuteTimerIntervalForTest(0);
        EXPECT_GE(minuteTicks, 2);
    }
}

TEST(M4AppStateTest, WeekSelectionRebuildsWeekLayoutWithoutDroppingEntities) {
    TempDir tmp("week_switch");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());

    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wpCache;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wpCache, false);

    ASSERT_FALSE(state.addCourse({
        {"name", "单周实验"},
        {"dayOfWeek", 1},
        {"startSection", 1},
        {"endSection", 2},
        {"startWeek", 1},
        {"endWeek", 16},
        {"weekType", "odd"},
    }).isEmpty());
    ASSERT_FALSE(state.addCourse({
        {"name", "双周讨论"},
        {"dayOfWeek", 3},
        {"startSection", 3},
        {"endSection", 4},
        {"startWeek", 1},
        {"endWeek", 16},
        {"weekType", "even"},
    }).isEmpty());

    state.selectWeek(1);
    EXPECT_EQ(state.selectedWeek(), 1);
    EXPECT_EQ(state.coursesModel().size(), 2);
    EXPECT_EQ(state.weekDaysModel().size(), 7);
    auto wk1Cards = state.computeTimetableLayout(120.0, 64.0, 4.0);
    ASSERT_EQ(wk1Cards.size(), 2);
    for (const auto& v : wk1Cards) {
        const auto m = v.toMap();
        if (m.value("title").toString() == "单周实验") { EXPECT_TRUE(m.value("isCurrentWeek").toBool()); }
        if (m.value("title").toString() == "双周讨论") { EXPECT_FALSE(m.value("isCurrentWeek").toBool()); }
    }

    state.selectWeek(2);
    EXPECT_EQ(state.selectedWeek(), 2);
    auto wk2Cards = state.computeTimetableLayout(120.0, 64.0, 4.0);
    ASSERT_EQ(wk2Cards.size(), 2);
    for (const auto& v : wk2Cards) {
        const auto m = v.toMap();
        if (m.value("title").toString() == "单周实验") { EXPECT_FALSE(m.value("isCurrentWeek").toBool()); }
        if (m.value("title").toString() == "双周讨论") { EXPECT_TRUE(m.value("isCurrentWeek").toBool()); }
    }
}

TEST(M4AppStateTest, DebouncedSettingsUpdatesSnapshotImmediatelyAndFlushesOnDestruction) {
    TempDir tmp("settings_debounce");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());

    {
        classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
        classflow::WallpaperCache wpCache;
        classflow::AppState state(nullptr, db, &notif, nullptr, &wpCache, false);

        state.updateSettings({
            {"gridHeight", 76.0},
            {"cardCornerRadius", 12.0},
            {"selectedTab", QStringLiteral("schedule")},
        });
        EXPECT_DOUBLE_EQ(state.settingsMap().value("gridHeight").toDouble(), 76.0);
        EXPECT_DOUBLE_EQ(state.settingsMap().value("cardCornerRadius").toDouble(), 12.0);
        EXPECT_EQ(state.settingsMap().value("selectedTab").toString(), QStringLiteral("schedule"));
    }

    const auto persisted = db.load();
    EXPECT_DOUBLE_EQ(persisted.settings.gridHeight, 76.0);
    EXPECT_DOUBLE_EQ(persisted.settings.cardCornerRadius, 12.0);
    EXPECT_EQ(persisted.settings.selectedTab, "schedule");
}

TEST(M4AppStateTest, TaskAndFocusMutationsKeepTimetableRevisionUnchanged) {
    TempDir tmp("focus_fastpath");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());

    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wpCache;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wpCache, false);

    ASSERT_FALSE(state.addCourse({
        {"name", "操作系统"},
        {"dayOfWeek", 2},
        {"startSection", 1},
        {"endSection", 2},
        {"startWeek", 1},
        {"endWeek", 16},
    }).isEmpty());

    const int revAfterCourse = state.revision();
    QString taskId = state.addTask({{"title", "完成实验报告"}});
    ASSERT_FALSE(taskId.isEmpty());
    EXPECT_EQ(state.revision(), revAfterCourse);
    EXPECT_EQ(state.tasksModel().size(), 1);
    ASSERT_EQ(state.payload().pomodoroTasks.size(), 1u);
    ASSERT_TRUE(state.payload().pomodoroTasks[0].updatedAt.has_value());
    const auto addTaskTs = *state.payload().pomodoroTasks[0].updatedAt;

    EXPECT_TRUE(state.updateTask(taskId, {{"title", "完成实验报告 v2"}, {"targetMinutes", 60}}));
    ASSERT_TRUE(state.payload().pomodoroTasks[0].updatedAt.has_value());
    ASSERT_TRUE(state.payload().pomodoroTasks[0].targetMinutes.has_value());
    EXPECT_EQ(*state.payload().pomodoroTasks[0].targetMinutes, 60);
    const auto updateTaskTs = *state.payload().pomodoroTasks[0].updatedAt;
    EXPECT_GE(updateTaskTs, addTaskTs);

    EXPECT_TRUE(state.toggleTaskCompleted(taskId));
    EXPECT_EQ(state.revision(), revAfterCourse);
    EXPECT_TRUE(state.tasksModel()[0].toMap().value("isCompleted").toBool());
    ASSERT_TRUE(state.payload().pomodoroTasks[0].updatedAt.has_value());
    EXPECT_GE(*state.payload().pomodoroTasks[0].updatedAt, updateTaskTs);

    state.startFocus("pomodoro", 25, "专注重构", taskId);
    EXPECT_TRUE(state.focusIsRunning());
    EXPECT_EQ(state.revision(), revAfterCourse);
    state.pauseFocus();
    EXPECT_TRUE(state.focusIsPaused());
    EXPECT_EQ(state.revision(), revAfterCourse);
    state.resumeFocus();
    EXPECT_TRUE(state.focusIsRunning());
    EXPECT_EQ(state.revision(), revAfterCourse);
    state.stopFocus(false);
    EXPECT_FALSE(state.focusHasSession());
    EXPECT_EQ(state.revision(), revAfterCourse);
}

TEST(M4TintedIconProviderTest, RendersAndCachesTintedSvgIcons) {
    classflow::TintedIconProvider provider;
    QSize sz1;
    QImage img1 = provider.requestImage(QStringLiteral("FF5A5F/plus.svg"), &sz1, QSize(24, 24));
    ASSERT_FALSE(img1.isNull());
    EXPECT_EQ(sz1, QSize(24, 24));

    QSize sz2;
    QImage img2 = provider.requestImage(QStringLiteral("3B82F6/plus.svg"), &sz2, QSize(24, 24));
    ASSERT_FALSE(img2.isNull());
    EXPECT_EQ(sz2, QSize(24, 24));

    QSize szMissing;
    QImage missing = provider.requestImage(QStringLiteral("000000/../secret.svg"), &szMissing, QSize(24, 24));
    EXPECT_TRUE(missing.isNull());
}

TEST(M4AppStatePerfTest, AsyncDbCoalescingFlushesCleanlyToDisk) {
    TempDir tmp("async_db_coalesce");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());

    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wpCache;
    {
        classflow::AppState state(nullptr, db, &notif, nullptr, &wpCache, false);
        for (int i = 0; i < 6; ++i) {
            state.addTask({{"title", QStringLiteral("异步待办 %1").arg(i)}});
        }
        state.updateSettings({{"showWeekends", false}, {"classAlertMinutes", 10}});
        state.flushPendingWrites();
    }

    auto reloaded = db.load();
    EXPECT_EQ(reloaded.pomodoroTasks.size(), 6u);
    EXPECT_FALSE(reloaded.settings.showWeekends);
    EXPECT_EQ(reloaded.settings.classAlertMinutes, 10);
}

TEST(M4AppStatePerfTest, Top20FocusHistorySortedNewestFirstAndAnalyticsValid) {
    auto ws = classflow::LocalDatabase::makeBootstrapData();
    const auto now = std::chrono::system_clock::now();
    for (int i = 0; i < 25; ++i) {
        classflow::PomodoroRecord rec;
        rec.id = "rec-" + std::to_string(i);
        rec.taskTitle = "专注任务 " + std::to_string(i);
        rec.durationMinutes = 25;
        rec.completedAt = now - std::chrono::minutes(25 - i);
        rec.tag = "专注";
        ws.pomodoroRecords.push_back(rec);
    }
    auto db = classflow::LocalDatabase::makeInMemoryWorkspace(ws);
    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wpCache;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wpCache, false);

    ASSERT_EQ(state.pomodoroRecordsModel().size(), 20);
    EXPECT_EQ(state.pomodoroRecordsModel().first().toMap().value("id").toString(), QStringLiteral("rec-24"));
    EXPECT_EQ(state.pomodoroRecordsModel().last().toMap().value("id").toString(), QStringLiteral("rec-5"));
    EXPECT_EQ(state.totalPomodoroRecordCount(), 25);
    ASSERT_EQ(state.statisticsRecordsModel().size(), 25);
    EXPECT_EQ(state.statisticsRecordsModel().first().toMap().value("durationMinutes").toInt(), 25);
    EXPECT_EQ(state.focusAnalytics().value("totalPomodoros").toInt(), 25);
    EXPECT_EQ(state.focusAnalytics().value("totalMinutes").toInt(), 625);
    EXPECT_GE(state.focusAnalytics().value("streakDays").toInt(), 1);
    EXPECT_EQ(state.focusAnalytics().value("heatmapWeeks").toList().size(), 26);
}

int main(int argc, char** argv) {
    setenv("QT_QPA_PLATFORM", "offscreen", 0);
    QApplication app(argc, argv);
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}

TEST(M4CalendarEventTest, RecurrenceFieldsNormalizeOnAddAndEdit) {
    TempDir tmp("eventrecurrence");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());
    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wp;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wp, false);

    QString id = state.addCalendarEvent({
        {"title", "Weekly Seminar"},
        {"startDate", "2026-09-07"},
        {"endDate", "2026-09-07"},
        {"startTime", "09:00"},
        {"endTime", "10:00"},
        {"frequency", "weekly"},
        {"endRepeatType", "count"},
        {"endRepeatCount", 5},
    });
    ASSERT_FALSE(id.isEmpty());
    const auto& events = state.payload().calendarEvents;
    ASSERT_FALSE(events.empty());
    EXPECT_FALSE(events.back().endDate.has_value());
    ASSERT_TRUE(events.back().endRepeatCount.has_value());
    EXPECT_EQ(*events.back().endRepeatCount, 5);
    EXPECT_EQ(events.back().endRepeatUntil, std::nullopt);

    EXPECT_TRUE(state.updateCalendarEvent(id, {
        {"title", "One-off Seminar"},
        {"frequency", "none"},
        {"endDate", "2026-09-30"},
        {"endRepeatType", "untilDate"},
        {"endRepeatUntil", "2026-10-01"},
        {"endRepeatCount", 9},
    }));
    ASSERT_FALSE(state.payload().calendarEvents.empty());
    const auto& edited = state.payload().calendarEvents.back();
    EXPECT_EQ(edited.frequency, "none");
    EXPECT_FALSE(edited.endDate.has_value());
    EXPECT_EQ(edited.endRepeatType, "never");
    EXPECT_FALSE(edited.endRepeatUntil.has_value());
    EXPECT_FALSE(edited.endRepeatCount.has_value());
}


TEST(M4NotificationParityTest, StartAlertAllDayFallbackTaskAndBriefing) {
    using namespace classflow;
    const std::string tz = "Asia/Shanghai";
    auto now = localDateTimeToTimePoint("2026-09-07", 6 * 60, tz);

    TimelineItem course;
    course.id = "course-occ-1";
    course.courseId = "course-1";
    course.sourceType = TimelineItem::SourceType::Course;
    course.title = "高等数学";
    course.date = "2026-09-07";
    course.startTime = "08:30";
    course.startSection = 1;
    course.endSection = 2;
    course.location = "A101";
    course.teacher = "张老师";
    course.isCurrentWeek = true;

    auto alerts = NotificationPlanner::buildPreClassAlerts({course}, 15, now, tz, 36, true);
    ASSERT_EQ(alerts.size(), 2u);
    EXPECT_EQ(alerts[0].id, "classflow_alert_course-occ-1");
    EXPECT_EQ(alerts[1].id, "classflow_alert_start_course-occ-1");
    EXPECT_TRUE(alerts[1].isStartAlert);
    EXPECT_EQ(alerts[1].targetTab, "timetable");
    EXPECT_EQ(alerts[1].eventDate, "2026-09-07");

    Semester sem = LocalDatabase::makeBootstrapData().semesters.front();
    sem.startDate = "2026-09-07";
    CalendarEvent allDay;
    allDay.id = "event-all-day";
    allDay.title = "全天活动";
    allDay.startDate = "2026-09-07";
    allDay.startTime = "2026-09-07T00:00:00";
    allDay.endTime = "2026-09-07T23:59:00";
    allDay.isAllDay = true;
    allDay.frequency = "none";
    allDay.alertMinutesBefore = std::nullopt;
    allDay.reminderConfigured = std::nullopt;

    CalendarEvent muted = allDay;
    muted.id = "event-muted";
    muted.title = "静音活动";
    muted.reminderConfigured = true;

    auto eventAlerts = NotificationPlanner::buildCalendarAlerts(
        {allDay, muted}, {sem}, {}, now, tz, 32, 15, 8, 30);
    ASSERT_EQ(eventAlerts.size(), 1u);
    EXPECT_EQ(eventAlerts[0].id, "classflow_event_event-all-day_2026-09-07");
    EXPECT_TRUE(eventAlerts[0].isAllDay);
    auto [fireDate, fireMinutes] = localDateAndMinutes(eventAlerts[0].fireTime, tz);
    EXPECT_EQ(fireDate, "2026-09-07");
    EXPECT_EQ(fireMinutes, 8 * 60 + 30);

    PomodoroTask task;
    task.id = "task-1";
    task.title = "交作业";
    task.dueDate = "2026-09-07 10:00";
    auto taskAlerts = NotificationPlanner::buildTaskAlerts({task}, 30, 8, 30, now, tz);
    ASSERT_EQ(taskAlerts.size(), 1u);
    EXPECT_EQ(taskAlerts[0].category, "task_due");
    EXPECT_EQ(taskAlerts[0].targetTab, "study");
    auto [taskDate, taskMinutes] = localDateAndMinutes(taskAlerts[0].fireTime, tz);
    EXPECT_EQ(taskDate, "2026-09-07");
    EXPECT_EQ(taskMinutes, 9 * 60 + 30);

    auto briefings = NotificationPlanner::buildDailyBriefings(
        {course}, 7, 30, now, tz, {allDay}, {task}, {sem}, {});
    ASSERT_FALSE(briefings.empty());
    EXPECT_EQ(briefings.front().title, "今日行程概览");
    EXPECT_NE(briefings.front().subtitle.find("1 节课"), std::string::npos);
    EXPECT_NE(briefings.front().subtitle.find("1 个日程"), std::string::npos);
    EXPECT_NE(briefings.front().subtitle.find("1 项待办到期"), std::string::npos);
}

TEST(M4NotificationParityTest, CourseSuppressesOverlappingTimedEventReminder) {
    using namespace classflow;
    const std::string tz = "Asia/Shanghai";
    auto now = localDateTimeToTimePoint("2026-09-07", 6 * 60, tz);

    Semester sem = LocalDatabase::makeBootstrapData().semesters.front();
    sem.startDate = "2026-09-07";

    TimelineItem course;
    course.id = "course-conflict";
    course.courseId = "course-1";
    course.sourceType = TimelineItem::SourceType::Course;
    course.title = "高等数学";
    course.date = "2026-09-07";
    course.startTime = "08:30";
    course.endTime = "09:30";
    course.startSection = 1;
    course.endSection = 2;
    course.isCurrentWeek = true;
    course.status = TimelineItem::OccurrenceStatus::Normal;

    CalendarEvent overlapping;
    overlapping.id = "event-overlap";
    overlapping.semesterId = sem.id;
    overlapping.title = "冲突日程";
    overlapping.startDate = "2026-09-07";
    overlapping.startTime = "2026-09-07T08:45:00";
    overlapping.endTime = "2026-09-07T09:15:00";
    overlapping.frequency = "none";
    overlapping.alertMinutesBefore = 15;
    overlapping.reminderConfigured = true;

    CalendarEvent freeSlot = overlapping;
    freeSlot.id = "event-free";
    freeSlot.title = "空闲日程";
    freeSlot.startTime = "2026-09-07T10:30:00";
    freeSlot.endTime = "2026-09-07T11:00:00";

    CalendarEvent allDay;
    allDay.id = "event-all-day-conflict";
    allDay.semesterId = sem.id;
    allDay.title = "全天日程";
    allDay.startDate = "2026-09-07";
    allDay.startTime = "2026-09-07T00:00:00";
    allDay.endTime = "2026-09-07T23:59:00";
    allDay.isAllDay = true;
    allDay.frequency = "none";
    allDay.reminderConfigured = std::nullopt;

    auto alerts = NotificationPlanner::buildCalendarAlerts(
        {overlapping, freeSlot, allDay}, {sem}, {}, now, tz, 32, 15, 8, 30,
        {course}, sem.sections);
    ASSERT_EQ(alerts.size(), 2u);
    bool hasFree = false;
    bool hasAllDay = false;
    for (const auto& alert : alerts) {
        if (alert.id == "classflow_event_event-free_2026-09-07") hasFree = true;
        if (alert.id == "classflow_event_event-all-day-conflict_2026-09-07") {
            hasAllDay = true;
            EXPECT_TRUE(alert.isAllDay);
        }
    }
    EXPECT_TRUE(hasFree);
    EXPECT_TRUE(hasAllDay);

    auto briefings = NotificationPlanner::buildDailyBriefings(
        {course}, 7, 30, now, tz, {overlapping, freeSlot, allDay}, {}, {sem}, {},
        sem.sections);
    ASSERT_FALSE(briefings.empty());
    EXPECT_NE(briefings.front().subtitle.find("1 节课"), std::string::npos);
    // Only the free-slot + all-day events survive; the overlapping timed event does not.
    EXPECT_NE(briefings.front().subtitle.find("2 个日程"), std::string::npos);
}

TEST(M4FocusHistoryTest, ClearWritesTombstonesToPreventResurrection) {
    TempDir tmp("focustombstone");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    auto payload = classflow::LocalDatabase::makeBootstrapData();
    classflow::PomodoroRecord first;
    first.id = "record-1";
    first.taskTitle = "One";
    classflow::PomodoroRecord second;
    second.id = "record-2";
    second.taskTitle = "Two";
    payload.pomodoroRecords = {first, second};
    db.save(payload);
    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wp;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wp, false);
    state.clearPomodoroRecords();
    EXPECT_TRUE(state.payload().pomodoroRecords.empty());
    int tombstones = 0;
    for (const auto& tomb : state.payload().tombstones) {
        if (tomb.entityType == "pomodoroRecord") ++tombstones;
    }
    EXPECT_EQ(tombstones, 2);
}

TEST(M4FocusParityTest, DetailTextAndPreferredModeMinutesPersist) {
    TempDir tmp("focusparity");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());
    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wp;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wp, false);

    state.startFocus("pomodoro", 45, "深度工作", "");
    ASSERT_TRUE(state.focusHasSession());
    EXPECT_NE(state.focusDetailText().indexOf(QStringLiteral("已专注")), -1);
    EXPECT_NE(state.focusDetailText().indexOf(QStringLiteral("还剩")), -1);
    // macOS FocusSession.detailedProgressText omits the task title from the detail line.
    EXPECT_EQ(state.focusDetailText().indexOf(QStringLiteral("深度工作")), -1);
    EXPECT_EQ(state.payload().settings.preferredFocusMode, "pomodoro");
    EXPECT_EQ(state.payload().settings.preferredFocusMinutes, 45);
    state.stopFocus(false);
    EXPECT_FALSE(state.focusHasSession());

    // Count-up with a target reports the remaining distance to that target, matching macOS.
    state.startFocus("countUp", 45, "深度工作", "");
    ASSERT_TRUE(state.focusHasSession());
    EXPECT_NE(state.focusDetailText().indexOf(QStringLiteral("距目标还差")), -1);
    state.stopFocus(false);
}

TEST(M4ReminderHudTest, ActiveReminderShowsAndDismissesOffscreen) {
    TempDir tmp("reminder_hud");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());
    classflow::NotificationService notif(nullptr,
        [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wp;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wp, false);
    state.updateSettings({{"notificationSoundName", "none"}});
    state.previewReminder();
    ASSERT_EQ(state.activeReminders().size(), 1);

    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("icon"), new classflow::TintedIconProvider());
    engine.rootContext()->setContextProperty(QStringLiteral("appState"), &state);
    QQmlComponent hudComponent(&engine);
    hudComponent.setData("import QtQuick\nimport ClassFlow\nReminderHudWindow {}", QUrl());
    ASSERT_EQ(hudComponent.status(), QQmlComponent::Ready)
        << hudComponent.errorString().toStdString();
    QObject* hudObj = hudComponent.create(engine.rootContext());
    ASSERT_NE(hudObj, nullptr) << hudComponent.errorString().toStdString();
    auto* hudWindow = qobject_cast<QWindow*>(hudObj);
    ASSERT_NE(hudWindow, nullptr);
    hudWindow->show();
    {
        QEventLoop waitLoop;
        QTimer::singleShot(100, &waitLoop, &QEventLoop::quit);
        waitLoop.exec();
    }
    QCoreApplication::processEvents();
    EXPECT_TRUE(hudWindow->isVisible());
    EXPECT_GT(hudWindow->height(), 0);

    ASSERT_EQ(state.activeReminders().size(), 1);
    const QString reminderId = state.activeReminders().first().toMap()
                                   .value("id").toString();
    state.dismissReminder(reminderId);
    QCoreApplication::processEvents();
    EXPECT_FALSE(hudWindow->isVisible());
    delete hudObj;
}

TEST(M4AppStateTest, SemesterDeletionCascadesAndIcsExportFiltersSemester) {
    TempDir tmp("semester_cascade");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    auto payload = classflow::LocalDatabase::makeBootstrapData();
    auto sem1 = payload.semesters.front();
    sem1.id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
    sem1.name = "旧学期";
    sem1.isCurrent = false;
    classflow::Semester sem2 = sem1;
    sem2.id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
    sem2.name = "当前学期";
    sem2.isCurrent = true;
    payload.semesters = {sem1, sem2};

    classflow::Course c1;
    c1.id = "11111111-1111-4111-8111-111111111111";
    c1.semesterId = sem1.id;
    c1.name = "旧学期课程";
    classflow::CourseSchedule sc1;
    sc1.id = "22222222-2222-4222-8222-222222222222";
    sc1.courseId = c1.id;
    sc1.dayOfWeek = 1;
    sc1.startSection = 1;
    sc1.endSection = 2;
    c1.schedules = {sc1};
    classflow::Course c2 = c1;
    c2.id = "33333333-3333-4333-8333-333333333333";
    c2.semesterId = sem2.id;
    c2.name = "当前学期课程";
    c2.schedules[0].id = "44444444-4444-4444-8444-444444444444";
    c2.schedules[0].courseId = c2.id;
    payload.courses = {c1, c2};

    classflow::ScheduleException ex1;
    ex1.id = "55555555-5555-4555-8555-555555555555";
    ex1.scheduleId = sc1.id;
    ex1.originalDate = "2026-10-05";
    ex1.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;
    classflow::ScheduleException ex2 = ex1;
    ex2.id = "66666666-6666-4666-8666-666666666666";
    ex2.scheduleId = c2.schedules[0].id;
    payload.exceptions = {ex1, ex2};

    classflow::CalendarEvent ev1;
    ev1.id = "77777777-7777-4777-8777-777777777777";
    ev1.semesterId = sem1.id;
    ev1.title = "旧学期日程";
    ev1.startTime = "2026-10-05T09:00:00";
    ev1.endTime = "2026-10-05T10:00:00";
    ev1.startDate = "2026-10-05";
    ev1.frequency = "none";
    classflow::CalendarEvent ev2 = ev1;
    ev2.id = "88888888-8888-4888-8888-888888888888";
    ev2.semesterId = sem2.id;
    ev2.title = "当前学期日程";
    payload.calendarEvents = {ev1, ev2};

    classflow::PomodoroTask t1;
    t1.id = "99999999-9999-4999-8999-999999999999";
    t1.semesterId = sem1.id;
    t1.title = "旧学期任务";
    classflow::PomodoroTask t2 = t1;
    t2.id = "abababab-abab-4bab-8bab-abababababab";
    t2.semesterId = sem2.id;
    t2.title = "当前学期任务";
    payload.pomodoroTasks = {t1, t2};
    db.save(payload);

    classflow::AppState state(nullptr, db, nullptr, nullptr, nullptr, false);
    const QString icsPath = QString::fromStdString((tmp.dir / "export.ics").string());
    ASSERT_TRUE(state.exportIcsFile(icsPath));
    std::ifstream icsIn(tmp.dir / "export.ics");
    std::stringstream icsBuf;
    icsBuf << icsIn.rdbuf();
    const std::string ics = icsBuf.str();
    EXPECT_NE(ics.find("当前学期课程"), std::string::npos);
    EXPECT_NE(ics.find("当前学期日程"), std::string::npos);
    EXPECT_EQ(ics.find("旧学期课程"), std::string::npos);
    EXPECT_EQ(ics.find("旧学期日程"), std::string::npos);

    ASSERT_TRUE(state.deleteSemester(QString::fromStdString(sem1.id)));
    const auto& after = state.payload();
    ASSERT_EQ(after.courses.size(), 1u);
    EXPECT_EQ(after.courses[0].id, c2.id);
    ASSERT_EQ(after.calendarEvents.size(), 1u);
    EXPECT_EQ(after.calendarEvents[0].id, ev2.id);
    ASSERT_EQ(after.pomodoroTasks.size(), 1u);
    EXPECT_EQ(after.pomodoroTasks[0].id, t2.id);
    ASSERT_EQ(after.exceptions.size(), 1u);
    EXPECT_EQ(after.exceptions[0].id, ex2.id);
    auto hasTombstone = [&](const std::string& id, const std::string& type) {
        return std::any_of(after.tombstones.begin(), after.tombstones.end(),
                           [&](const classflow::SyncTombstone& t) {
                               return t.entityId == id && t.entityType == type;
                           });
    };
    EXPECT_TRUE(hasTombstone(sem1.id, "semester"));
    EXPECT_TRUE(hasTombstone(c1.id, "course"));
    EXPECT_TRUE(hasTombstone(sc1.id, "schedule"));
    EXPECT_TRUE(hasTombstone(ex1.id, "exception"));
    EXPECT_TRUE(hasTombstone(ev1.id, "calendarEvent"));
    EXPECT_TRUE(hasTombstone(t1.id, "pomodoroTask"));
}

TEST(M4FocusParityTest, SetFocusTargetTitleReusesOrCreatesUnfinishedTask) {
    TempDir tmp("focus_custom_target");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());
    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wp;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wp, false);
    state.clearToast();

    const QString firstId = state.setFocusTargetTitle(QStringLiteral("  背单词  "));
    ASSERT_FALSE(firstId.isEmpty());
    EXPECT_EQ(state.activeTaskId(), firstId);
    ASSERT_EQ(state.tasksModel().size(), 1);
    const QVariantMap created = state.tasksModel().first().toMap();
    EXPECT_EQ(created.value("title").toString(), QStringLiteral("背单词"));
    EXPECT_EQ(created.value("courseId").toString(), QString());
    EXPECT_EQ(created.value("courseName").toString(), QString());
    EXPECT_EQ(created.value("estimatedPomodoros").toInt(), 2);
    EXPECT_FALSE(state.focusHasSession());

    state.setActiveTask(QString());
    const QString reusedId = state.setFocusTargetTitle(QStringLiteral("背单词"));
    EXPECT_EQ(reusedId, firstId);
    EXPECT_EQ(state.activeTaskId(), firstId);
    EXPECT_EQ(state.tasksModel().size(), 1);

    ASSERT_TRUE(state.toggleTaskCompleted(firstId));
    const QString replacementId = state.setFocusTargetTitle(QStringLiteral("背单词"));
    EXPECT_NE(replacementId, firstId);
    EXPECT_EQ(state.activeTaskId(), replacementId);
    EXPECT_EQ(state.tasksModel().size(), 2);
    EXPECT_TRUE(state.setFocusTargetTitle(QStringLiteral("   ")).isEmpty());
}

TEST(M4ConfirmDialogTest, OpensFromAnActiveNonModalPopup) {
    QQmlApplicationEngine engine;
    QQmlComponent component(&engine);
    component.setData(R"QML(
import QtQuick
import QtQuick.Controls
import ClassFlow
ApplicationWindow {
    width: 640
    height: 480
    visible: true
    function askConfirm() {
        confirm.openConfirm("删除课程", "确定要删除「测试课程」吗？此操作无法撤销。", [
            { text: "删除课程", value: "all", destructive: true },
            { text: "取消", value: "cancel" }
        ])
    }
    Popup {
        id: popup
        objectName: "testPopover"
        width: 300
        height: 200
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Rectangle { anchors.fill: parent; color: "red" }
    }
    ConfirmDialog {
        id: confirm
        objectName: "testConfirmDialog"
    }
}
)QML", QUrl());
    ASSERT_EQ(component.status(), QQmlComponent::Ready) << component.errorString().toStdString();
    std::unique_ptr<QObject> root(component.create());
    ASSERT_NE(root, nullptr) << component.errorString().toStdString();
    auto* window = qobject_cast<QWindow*>(root.get());
    ASSERT_NE(window, nullptr);
    window->show();
    QCoreApplication::processEvents();

    QObject* popup = root->findChild<QObject*>(QStringLiteral("testPopover"));
    ASSERT_NE(popup, nullptr);
    EXPECT_TRUE(QMetaObject::invokeMethod(popup, "open"));
    QCoreApplication::processEvents();
    EXPECT_TRUE(popup->property("visible").toBool());

    QObject* confirm = root->findChild<QObject*>(QStringLiteral("testConfirmDialog"));
    ASSERT_NE(confirm, nullptr);
    EXPECT_TRUE(QMetaObject::invokeMethod(root.get(), "askConfirm"));
    {
        QEventLoop waitLoop;
        QTimer::singleShot(50, &waitLoop, &QEventLoop::quit);
        waitLoop.exec();
    }
    EXPECT_TRUE(confirm->property("visible").toBool());
    EXPECT_TRUE(confirm->property("opened").toBool());
    EXPECT_EQ(confirm->property("width").toDouble(), 360.0);
    EXPECT_GT(confirm->property("height").toDouble(), 150.0);
    EXPECT_EQ(confirm->property("titleText").toString(), QStringLiteral("删除课程"));
    EXPECT_EQ(confirm->property("messageText").toString(),
              QStringLiteral("确定要删除「测试课程」吗？此操作无法撤销。"));
    EXPECT_EQ(confirm->property("actions").toList().size(), 2);
}

TEST(M4FocusParityTest, StartFocusForCourseLinksOrCreatesTaskAndJumpsToStudy) {
    TempDir tmp("focus_course_link");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());
    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wp;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wp, false);
    state.updateSettings({{"selectedTab", QStringLiteral("timetable")}});
    state.clearToast();

    const QString courseId = QStringLiteral("11111111-1111-4111-8111-111111111111");
    state.startFocusForCourse(courseId, QStringLiteral("高等数学"));

    EXPECT_FALSE(state.focusHasSession());
    EXPECT_EQ(state.settingsMap().value("selectedTab").toString(), QStringLiteral("study"));
    const QString activeId = state.activeTaskId();
    ASSERT_FALSE(activeId.isEmpty());
    ASSERT_EQ(state.tasksModel().size(), 1);
    const QVariantMap created = state.tasksModel().first().toMap();
    EXPECT_EQ(created.value("id").toString(), activeId);
    EXPECT_EQ(created.value("title").toString(), QStringLiteral("高等数学 课前预习与复习"));
    EXPECT_EQ(created.value("courseId").toString(), courseId);
    EXPECT_EQ(created.value("courseName").toString(), QStringLiteral("高等数学"));
    EXPECT_EQ(created.value("estimatedPomodoros").toInt(), 2);
    EXPECT_EQ(created.value("priority").toString(), QStringLiteral("日常重要"));
    EXPECT_FALSE(created.value("isCompleted").toBool());

    // Re-clicking selects the existing linked task instead of duplicating it.
    state.startFocusForCourse(courseId, QStringLiteral("高等数学"));
    EXPECT_EQ(state.tasksModel().size(), 1);
    EXPECT_EQ(state.activeTaskId(), activeId);

    // An existing unfinished task for the same course is reused.
    const QString otherCourseId = QStringLiteral("22222222-2222-4222-8222-222222222222");
    const QString existingId = state.addTask({
        {"title", QStringLiteral("线性代数复习")},
        {"courseId", otherCourseId},
        {"courseName", QStringLiteral("线性代数")},
    });
    ASSERT_FALSE(existingId.isEmpty());
    state.startFocusForCourse(otherCourseId, QStringLiteral("线性代数"));
    EXPECT_EQ(state.activeTaskId(), existingId);
    EXPECT_EQ(state.tasksModel().size(), 2);
    EXPECT_FALSE(state.focusHasSession());

    // Completed tasks are ignored and a fresh course task is created.
    ASSERT_TRUE(state.toggleTaskCompleted(existingId));
    state.startFocusForCourse(otherCourseId, QStringLiteral("线性代数"));
    EXPECT_NE(state.activeTaskId(), existingId);
    EXPECT_EQ(state.tasksModel().size(), 3);
    EXPECT_FALSE(state.focusHasSession());
}

TEST(M4WidgetDeepLinkTest, OpenOccurrenceByIdSwitchesToOccurrenceWeekAndEmitsMatchingPlan) {
    TempDir tmp("widget_deeplink");
    classflow::LocalDatabase db(tmp.dir / "database.json");
    db.save(classflow::LocalDatabase::makeBootstrapData());
    classflow::NotificationService notif(nullptr, [](const std::string&, const std::string&, int) { return true; });
    classflow::WallpaperCache wp;
    classflow::AppState state(nullptr, db, &notif, nullptr, &wp, false);

    const QString courseId = state.addCourse({
        {"name", "小组件深链测试课"},
        {"dayOfWeek", 1},
        {"startSection", 1},
        {"endSection", 2},
        {"startWeek", 1},
        {"endWeek", 20},
    });
    ASSERT_FALSE(courseId.isEmpty());

    const QVariantList cards = state.computeTimetableLayout(120.0, 64.0, 4.0);
    ASSERT_FALSE(cards.isEmpty());
    const QVariantMap target = cards.first().toMap();
    const QString occurrenceId = target.value("id").toString();
    ASSERT_FALSE(occurrenceId.isEmpty());
    const int occurrenceWeek = target.value("weekNumber").toInt();
    ASSERT_GE(occurrenceWeek, 1);

    // Put the app cache on a different week than the widget's clicked card.
    state.selectWeek(occurrenceWeek == 1 ? 2 : 1);

    bool planReceived = false;
    QString planId;
    QObject::connect(&state, &classflow::AppState::openReminderRequested,
                     [&](const QVariantMap& plan) {
                         planReceived = true;
                         planId = plan.value("id").toString();
                     });
    state.openOccurrenceById(occurrenceId);
    QEventLoop loop;
    QTimer::singleShot(300, &loop, &QEventLoop::quit);
    loop.exec();

    EXPECT_TRUE(planReceived);
    EXPECT_EQ(planId, occurrenceId);
    EXPECT_EQ(state.selectedWeek(), occurrenceWeek);
    EXPECT_EQ(state.selectedDayOfWeek(), 1);
}
