#include "app/state/AppState.h"
#include "core/CoreVersion.h"
#include "app/cloud/CloudCredentialStore.h"
#include "app/state/VariantHelpers.h"

#include "core/engine/CalendarEventProjector.h"
#include "core/engine/WeekCalculator.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"
#include "platform/notifications/NotificationService.h"
#include "platform/tray/TrayCompanionController.h"
#include "platform/wallpaper/WallpaperCache.h"

#include <QApplication>
#include <QDateTime>
#include <QGuiApplication>
#include <QMetaObject>
#include <QProcess>
#include <algorithm>
#include <chrono>
#include <condition_variable>
#include <mutex>
#include <thread>

namespace classflow {

struct AppState::DbWriteState {
    std::mutex mu;
    std::condition_variable cv;
    std::optional<DatabasePayload> pending;
    bool writing = false;
    bool stop = false;
    std::thread worker;
};

namespace {

using detail::intVal;
using detail::strVal;

} // namespace

QString AppState::appVersion() const {
    return QString::fromUtf8(kAppVersion.data(), static_cast<qsizetype>(kAppVersion.size()));
}

AppState::AppState(QObject* parent,
                   std::optional<LocalDatabase> customDb,
                   NotificationService* notifications,
                   TrayCompanionController* tray,
                   WallpaperCache* wallpaperCache,
                   bool enableMcpMailbox)
    : QObject(parent),
      db_(customDb.value_or(LocalDatabase())),
      notifications_(notifications),
      tray_(tray),
      wallpaperCache_(wallpaperCache),
      enableBackgroundServices_(enableMcpMailbox) {
    cloudCredentials_ = std::make_unique<CloudCredentialStore>();
    connect(cloudCredentials_.get(), &CloudCredentialStore::loadFinished,
            this, &AppState::handleCloudCredentialLoaded);

    syncWatchdogTimer_.setSingleShot(true);
    connect(&syncWatchdogTimer_, &QTimer::timeout, this, &AppState::handleCloudSyncTimeout);

    saveSettingsDebounceTimer_.setSingleShot(true);
    saveSettingsDebounceTimer_.setInterval(250);
    connect(&saveSettingsDebounceTimer_, &QTimer::timeout, this, &AppState::flushPendingSettingsSave);

    focusTimer_.setInterval(1000);
    connect(&focusTimer_, &QTimer::timeout, this, &AppState::handleFocusTimerTick);

    minuteTimer_.setSingleShot(true);
    connect(&minuteTimer_, &QTimer::timeout, this, [this]() {
        const std::string tz = cachedSemester_ ? cachedSemester_->timeZone : "Asia/Shanghai";
        const auto [today, _] = localDateAndMinutes(std::chrono::system_clock::now(), tz);
        if (!notificationDateKey_.isEmpty() &&
            notificationDateKey_ != QString::fromStdString(today)) {
            recomputeWeekCaches();
            recomputeLiveClockCaches(true);
            recomputeAnalyticsCache();
            rebuildNotificationsIfAttached();
            emit dataChanged();
        }
        if (recomputeLiveClockCaches(false)) {
            emit liveClockChanged();
        }
        scheduleMinuteTimer();
        emit minuteTick();
    });
    scheduleMinuteTimer();

    autoSyncTimer_.setSingleShot(false);
    connect(&autoSyncTimer_, &QTimer::timeout, this, [this]() {
        if (cachedSyncConfig_.value("provider").toString() != "none") {
            triggerCloudSync();
        }
    });

    if (notifications_) {
        connect(notifications_, &NotificationService::daemonAvailabilityChanged,
                this, [this](bool) { emit notificationsAvailableChanged(); });
        connect(notifications_, &NotificationService::notificationTriggered,
                this, &AppState::handleNotificationTriggered);
        connect(notifications_, &NotificationService::notificationActivated,
                this, &AppState::handleNotificationActivated);
    }

    loadInitialState();
    loadCloudSyncConfig();
    if (wallpaperCache_) {
        wallpaperCache_->setActivePath(QString::fromStdString(payload_.settings.customBackgroundPath.value_or("")));
    }
    recomputeAllCaches();
    recomputeLiveClockCaches(true);
    recomputeAnalyticsCache();
    rebuildNotificationsIfAttached();
    startOrStopFocusTimer();
    rescheduleAutoSyncTimer();

    if (enableMcpMailbox) {
        setupMcpMailbox();
        if (payload_.settings.syncOnStartup &&
            cachedSyncConfig_.value("provider").toString() != "none") {
            QTimer::singleShot(2500, this, [this]() { triggerCloudSync(); });
        }
    }
}

AppState::~AppState() {
    if (cloudLifetime_) {
        std::lock_guard<std::mutex> lock(cloudLifetime_->mu);
        cloudLifetime_->alive = false;
    }
    flushPendingSettingsSave();
    stopDbWriter();
    if (mailboxNotifier_) mailboxNotifier_->setEnabled(false);
    if (mailboxReceiver_) mailboxReceiver_->stop();
}

void AppState::loadInitialState() {
    std::error_code ec;
    if (!db_.isInMemoryWorkspace() && !std::filesystem::exists(db_.filePath(), ec)) {
        payload_ = LocalDatabase::makeBootstrapData();
        db_.save(payload_);
    } else {
        payload_ = db_.load();
    }

    if (payload_.semesters.empty()) {
        auto boot = LocalDatabase::makeBootstrapData();
        payload_.semesters = boot.semesters;
        if (payload_.timetableProfiles.empty()) {
            payload_.timetableProfiles = boot.timetableProfiles;
        }
        db_.save(payload_);
    }

    if (payload_.timetableProfiles.empty()) {
        payload_.timetableProfiles = {
            TimetableProfile::standardDefault(),
            TimetableProfile::earlyDefault(),
        };
    }
    if (activeProfileId_.isEmpty() && !payload_.timetableProfiles.empty()) {
        activeProfileId_ = QString::fromStdString(payload_.timetableProfiles.front().id);
    }

    const Semester* activeSem = nullptr;
    for (const auto& s : payload_.semesters) {
        if (s.isCurrent) { activeSem = &s; break; }
    }
    if (!activeSem && !payload_.semesters.empty()) activeSem = &payload_.semesters.front();
    if (activeSem) {
        WeekCalculator calc(activeSem->timeZone);
        auto [today, _] = localDateAndMinutes(std::chrono::system_clock::now(), activeSem->timeZone);
        int wk = calc.weekIndex(today, activeSem->startDate).value_or(1);
        selectedWeek_ = std::clamp(wk, 1, std::max(1, activeSem->totalWeeks));
        if (auto wd = parseIsoDate(today)) {
            selectedDayOfWeek_ = isoDayOfWeek(*wd);
        }
    }
}

void AppState::enqueueDbSave() {
    if (db_.isInMemoryWorkspace()) {
        db_.save(payload_);
        return;
    }
    if (!dbWrite_) {
        dbWrite_ = std::make_unique<DbWriteState>();
        auto* state = dbWrite_.get();
        state->worker = std::thread([this, state]() {
            for (;;) {
                DatabasePayload snapshot;
                {
                    std::unique_lock<std::mutex> lock(state->mu);
                    state->cv.wait(lock, [state]() {
                        return state->pending.has_value() || state->stop;
                    });
                    if (!state->pending.has_value()) {
                        if (state->stop) break;
                        continue;
                    }
                    snapshot = std::move(*state->pending);
                    state->pending.reset();
                    state->writing = true;
                }
                bool notifyStop = false;
                QString errorMsg;
                try {
                    db_.save(snapshot);
                } catch (const std::exception& e) {
                    errorMsg = QStringLiteral("保存本地数据失败：%1").arg(QString::fromUtf8(e.what()));
                } catch (...) {
                    errorMsg = QStringLiteral("保存本地数据时发生未知错误");
                }
                {
                    std::lock_guard<std::mutex> lock(state->mu);
                    state->writing = false;
                    notifyStop = state->stop;
                }
                state->cv.notify_all();
                if (!errorMsg.isEmpty() && !notifyStop) {
                    QMetaObject::invokeMethod(this, [this, errorMsg]() {
                        setToast(errorMsg, true);
                    }, Qt::QueuedConnection);
                }
            }
        });
    }
    {
        std::lock_guard<std::mutex> lock(dbWrite_->mu);
        dbWrite_->pending = payload_;
    }
    dbWrite_->cv.notify_one();
}

void AppState::flushPendingDbSave() {
    if (!dbWrite_) return;
    std::unique_lock<std::mutex> lock(dbWrite_->mu);
    dbWrite_->cv.wait(lock, [this]() {
        return !dbWrite_->pending.has_value() && !dbWrite_->writing;
    });
}

void AppState::stopDbWriter() {
    if (!dbWrite_) return;
    {
        std::lock_guard<std::mutex> lock(dbWrite_->mu);
        dbWrite_->stop = true;
    }
    dbWrite_->cv.notify_all();
    if (dbWrite_->worker.joinable()) {
        dbWrite_->worker.join();
    }
    dbWrite_.reset();
}

void AppState::flushPendingWrites() {
    flushPendingSettingsSave();
    flushPendingDbSave();
}

void AppState::flushPendingSettingsSave() {
    if (!pendingSettingsSave_) return;
    saveSettingsDebounceTimer_.stop();
    pendingSettingsSave_ = false;
    enqueueDbSave();
}

void AppState::saveAndRefresh(bool rebuildNotifs, bool recomputeAnalytics) {
    saveSettingsDebounceTimer_.stop();
    pendingSettingsSave_ = false;
    enqueueDbSave();
    ++revision_;
    ++payloadGeneration_;
    recomputeAllCaches();
    recomputeLiveClockCaches(true);
    if (recomputeAnalytics) {
        recomputeAnalyticsCache();
    }
    startOrStopFocusTimer();
    if (rebuildNotifs) {
        rebuildNotificationsIfAttached();
    }
    updateTraySummary();
    emit dataChanged();
    emit settingsChanged();
    emit liveClockChanged();
    emit focusTick();
}

void AppState::saveFocusStateOnly(bool refreshTasksAndRecords) {
    saveSettingsDebounceTimer_.stop();
    pendingSettingsSave_ = false;
    enqueueDbSave();
    startOrStopFocusTimer();
    if (refreshTasksAndRecords) {
        ++payloadGeneration_;
        recomputeTasksAndRecordsCaches();
        recomputeAnalyticsCache();
        emit dataChanged();
    }
    emit focusTick();
}

void AppState::saveTasksOnly() {
    saveSettingsDebounceTimer_.stop();
    pendingSettingsSave_ = false;
    enqueueDbSave();
    ++payloadGeneration_;
    recomputeTasksAndRecordsCaches();
    recomputeAnalyticsCache();
    rebuildNotificationsIfAttached();
    emit dataChanged();
    emit focusTick();
}

int AppState::totalWeeks() const {
    return cachedSemester_ ? std::max(1, cachedSemester_->totalWeeks) : 20;
}

void AppState::rebuildNotificationsIfAttached() {
    if (!notifications_ || !cachedSemester_) return;
    notificationDateKey_ = cachedTodayDate_;
    const std::string tz = cachedSemester_->timeZone;
    std::vector<TimelineItem> horizon;
    std::vector<Course> semCourses;
    for (const auto& course : payload_.courses) {
        if (equalsIgnoreCase(course.semesterId, cachedSemester_->id)) semCourses.push_back(course);
    }
    TimelineEngine engine(tz);
    const int currentWeek = std::max(1, cachedCurrentWeekOfSemester_);
    const int lastWeek = std::min(totalWeeks(), currentWeek + 1);
    for (int week = currentWeek; week <= lastWeek; ++week) {
        auto items = engine.generateOccurrences(
            *cachedSemester_, semCourses, payload_.exceptions, week, currentWeek, true);
        horizon.insert(horizon.end(), std::make_move_iterator(items.begin()),
                       std::make_move_iterator(items.end()));
    }
    CalendarEventProjector projector(tz);
    for (int week = currentWeek; week <= lastWeek; ++week) {
        auto items = projector.project(payload_.calendarEvents, *cachedSemester_, week,
                                       payload_.exceptions);
        horizon.insert(horizon.end(), std::make_move_iterator(items.begin()),
                       std::make_move_iterator(items.end()));
    }
    notifications_->rebuildSchedule(
        payload_.settings, horizon, payload_.calendarEvents,
        payload_.pomodoroTasks, payload_.semesters, payload_.exceptions, tz);
}

void AppState::updateTraySummary() {
    if (!tray_) return;
    QString title;
    QString subtitle;
    if (!payload_.settings.showMenuBarCountdown) {
        title = QStringLiteral("ClassFlow 课表伴侣");
        subtitle = QStringLiteral("点击托盘图标查看今日安排");
    } else if (cachedCompanionSnapshot_.value("hasOngoing").toBool()) {
        auto on = cachedCompanionSnapshot_.value("ongoing").toMap();
        title = QStringLiteral("进行中：%1").arg(on.value("title").toString());
        subtitle = QStringLiteral("剩余 %1 分钟 · %2").arg(on.value("remainingMinutes").toInt()).arg(on.value("location").toString());
    } else if (cachedCompanionSnapshot_.value("hasNext").toBool()) {
        auto nx = cachedCompanionSnapshot_.value("next").toMap();
        title = QStringLiteral("下一项：%1").arg(nx.value("title").toString());
        subtitle = QStringLiteral("%1后开始 · %2").arg(nx.value("startsInText").toString()).arg(nx.value("timeRangeText").toString());
    } else {
        title = QStringLiteral("ClassFlow 课表伴侣");
        subtitle = QStringLiteral("今日无待上安排");
    }
    if (title == lastTrayTitle_ && subtitle == lastTraySubtitle_) return;
    lastTrayTitle_ = title;
    lastTraySubtitle_ = subtitle;
    tray_->updateStatusSummary(title, subtitle);
}

void AppState::refreshLiveSnapshots() {
    recomputeLiveClockCaches(true);
    emit liveClockChanged();
}

void AppState::previousWeek() {
    selectWeek(selectedWeek_ - 1);
}

void AppState::nextWeek() {
    selectWeek(selectedWeek_ + 1);
}

void AppState::jumpToCurrentWeek() {
    if (!cachedSemester_) return;
    if (selectedWeek_ == cachedCurrentWeekOfSemester_ && selectedDayOfWeek_ == cachedTodayWeekday_) {
        return;
    }
    selectedWeek_ = cachedCurrentWeekOfSemester_;
    selectedDayOfWeek_ = cachedTodayWeekday_;
    recomputeWeekCaches();
    recomputeLiveClockCaches(true);
    emit dataChanged();
    emit liveClockChanged();
}

void AppState::selectWeek(int week) {
    int clamped = std::clamp(week, 1, totalWeeks());
    if (clamped != selectedWeek_) {
        selectedWeek_ = clamped;
        recomputeWeekCaches();
        recomputeLiveClockCaches(true);
        emit dataChanged();
        emit liveClockChanged();
    }
}

void AppState::setDisplayMode(const QString& mode) {
    QString m = (mode == QStringLiteral("day")) ? QStringLiteral("day") : QStringLiteral("week");
    if (m != displayMode_) {
        displayMode_ = m;
        emit dataChanged();
    }
}

void AppState::setSelectedDayOfWeek(int day) {
    int clamped = std::clamp(day, 1, 7);
    if (clamped != selectedDayOfWeek_) {
        selectedDayOfWeek_ = clamped;
        recomputeLiveClockCaches(true);
        emit dataChanged();
        emit liveClockChanged();
    }
}

void AppState::updateSettings(const QVariantMap& patch) {
    if (patch.isEmpty()) return;
    auto& s = payload_.settings;
    if (patch.contains("showWeekends")) s.showWeekends = patch.value("showWeekends").toBool();
    if (patch.contains("showSaturday")) s.showSaturday = patch.value("showSaturday").toBool();
    if (patch.contains("showSunday")) s.showSunday = patch.value("showSunday").toBool();
    if (patch.contains("showNonCurrentWeekCourses")) s.showNonCurrentWeekCourses = patch.value("showNonCurrentWeekCourses").toBool();
    if (patch.contains("dimNonCurrentWeekCourses")) s.dimNonCurrentWeekCourses = patch.value("dimNonCurrentWeekCourses").toBool();
    if (patch.contains("cardOpacity")) s.cardOpacity = std::clamp(patch.value("cardOpacity").toDouble(), 0.25, 1.0);
    if (patch.contains("wallpaperPreset")) s.wallpaperPreset = patch.value("wallpaperPreset").toString().toStdString();
    if (patch.contains("customBackgroundPath")) {
        QString p = patch.value("customBackgroundPath").toString();
        s.customBackgroundPath = p.isEmpty() ? std::nullopt : std::optional<std::string>(p.toStdString());
        if (wallpaperCache_) wallpaperCache_->setActivePath(p);
    }
    if (patch.contains("usePureColorBackground")) {
        s.usePureColorBackground = patch.value("usePureColorBackground").toBool();
        if (s.usePureColorBackground && wallpaperCache_) wallpaperCache_->setActivePath(QString());
    }
    if (patch.contains("wallpaperPreset") && !s.customBackgroundPath.has_value() && wallpaperCache_) {
        wallpaperCache_->setActivePath(QString());
    }
    if (patch.contains("themeMode")) s.themeMode = patch.value("themeMode").toString().toStdString();
    if (patch.contains("headerColorHex")) {
        const QString hex = patch.value("headerColorHex").toString().trimmed();
        s.headerColorHex = hex.isEmpty() ? std::string("#1F1F1F") : hex.toStdString();
    }
    if (patch.contains("selectedTab")) s.selectedTab = patch.value("selectedTab").toString().toStdString();
    if (patch.contains("enableMenuBarExtra")) s.enableMenuBarExtra = patch.value("enableMenuBarExtra").toBool();
    if (patch.contains("enableStudyModule")) {
        s.enableStudyModule = patch.value("enableStudyModule").toBool();
        if (!s.enableStudyModule && s.selectedTab == "study") {
            s.selectedTab = "timetable";
        }
    }
    if (patch.contains("showGridGuideLines")) s.showGridGuideLines = patch.value("showGridGuideLines").toBool();
    if (patch.contains("showSectionTimeInAxis")) s.showSectionTimeInAxis = patch.value("showSectionTimeInAxis").toBool();
    if (patch.contains("gridHeight")) s.gridHeight = std::clamp(patch.value("gridHeight").toDouble(), 38.0, 110.0);
    if (patch.contains("cardCornerRadius")) s.cardCornerRadius = std::clamp(patch.value("cardCornerRadius").toDouble(), 0.0, 18.0);
    if (patch.contains("nonCurrentWeekOpacityRatio")) s.nonCurrentWeekOpacityRatio = std::clamp(patch.value("nonCurrentWeekOpacityRatio").toDouble(), 0.1, 1.0);
    if (patch.contains("cardFontSize")) s.cardFontSize = std::clamp(patch.value("cardFontSize").toDouble(), 9.0, 20.0);
    if (patch.contains("showTimeInCard")) s.showTimeInCard = patch.value("showTimeInCard").toBool();
    if (patch.contains("showLocationInCard")) s.showLocationInCard = patch.value("showLocationInCard").toBool();
    if (patch.contains("showAtPrefixForRoom")) s.showAtPrefixForRoom = patch.value("showAtPrefixForRoom").toBool();
    if (patch.contains("showTeacherInCard")) s.showTeacherInCard = patch.value("showTeacherInCard").toBool();
    if (patch.contains("showNotesInCard")) s.showNotesInCard = patch.value("showNotesInCard").toBool();
    if (patch.contains("cardTextHorizontalCenter")) s.cardTextHorizontalCenter = patch.value("cardTextHorizontalCenter").toBool();
    if (patch.contains("cardTextVerticalCenter")) s.cardTextVerticalCenter = patch.value("cardTextVerticalCenter").toBool();
    if (patch.contains("cardTextColorMode")) s.cardTextColorMode = patch.value("cardTextColorMode").toString().toStdString();
    if (patch.contains("cardBorderColorMode")) s.cardBorderColorMode = patch.value("cardBorderColorMode").toString().toStdString();
    if (patch.contains("cardUseDottedBorder")) s.cardUseDottedBorder = patch.value("cardUseDottedBorder").toBool();
    if (patch.contains("cardBorderUseCardColor")) s.cardBorderUseCardColor = patch.value("cardBorderUseCardColor").toBool();
    if (patch.contains("cardTextBlendCardColor")) s.cardTextBlendCardColor = patch.value("cardTextBlendCardColor").toBool();
    if (patch.contains("enableClassAlerts")) s.enableClassAlerts = patch.value("enableClassAlerts").toBool();
    if (patch.contains("classAlertMinutes")) s.classAlertMinutes = std::clamp(patch.value("classAlertMinutes").toInt(), 1, 120);
    if (patch.contains("enableClassStartAlert")) s.enableClassStartAlert = patch.value("enableClassStartAlert").toBool();
    if (patch.contains("enableCalendarAlerts")) s.enableCalendarAlerts = patch.value("enableCalendarAlerts").toBool();
    if (patch.contains("defaultCalendarAlertMinutes")) s.defaultCalendarAlertMinutes = std::clamp(patch.value("defaultCalendarAlertMinutes").toInt(), 0, 1440);
    if (patch.contains("allDayAlertHour")) s.allDayAlertHour = std::clamp(patch.value("allDayAlertHour").toInt(), 0, 23);
    if (patch.contains("allDayAlertMinute")) s.allDayAlertMinute = std::clamp(patch.value("allDayAlertMinute").toInt(), 0, 59);
    if (patch.contains("enableTaskDueAlerts")) s.enableTaskDueAlerts = patch.value("enableTaskDueAlerts").toBool();
    if (patch.contains("taskAlertMinutes")) s.taskAlertMinutes = std::clamp(patch.value("taskAlertMinutes").toInt(), 0, 1440);
    if (patch.contains("enableDailyBriefing")) s.enableDailyBriefing = patch.value("enableDailyBriefing").toBool();
    if (patch.contains("dailyBriefingHour")) s.dailyBriefingHour = std::clamp(patch.value("dailyBriefingHour").toInt(), 0, 23);
    if (patch.contains("dailyBriefingMinute")) s.dailyBriefingMinute = std::clamp(patch.value("dailyBriefingMinute").toInt(), 0, 59);
    if (patch.contains("notificationSoundName")) s.notificationSoundName = patch.value("notificationSoundName").toString().toStdString();
    if (patch.contains("enableTimeSensitiveAlerts")) s.enableTimeSensitiveAlerts = patch.value("enableTimeSensitiveAlerts").toBool();
    if (patch.contains("enableFloatingReminderHUD")) s.enableFloatingReminderHUD = patch.value("enableFloatingReminderHUD").toBool();
    if (patch.contains("showMenuBarCountdown")) s.showMenuBarCountdown = patch.value("showMenuBarCountdown").toBool();
    if (patch.contains("widgetWeekDisplayMode")) {
        const QString mode = patch.value("widgetWeekDisplayMode").toString();
        s.widgetWeekDisplayMode = normalizeWidgetDisplayMode(
            (mode == "coursesOnly" || mode == "smart") ? mode.toStdString() : "focusedGrid");
    }
    if (patch.contains("widgetWeekTimeRangeMode")) {
        const QString range = patch.value("widgetWeekTimeRangeMode").toString();
        s.widgetWeekTimeRangeMode = normalizeWidgetTimeRangeMode(
            (range == "fullDay") ? "fullDay" : "auto");
    }
    if (patch.contains("widgetExtraLargeDisplayMode")) {
        const QString mode = patch.value("widgetExtraLargeDisplayMode").toString();
        s.widgetExtraLargeDisplayMode = normalizeWidgetDisplayMode(
            (mode == "coursesOnly" || mode == "smart") ? mode.toStdString() : "focusedGrid");
    }
    if (patch.contains("widgetExtraLargeTimeRangeMode")) {
        const QString range = patch.value("widgetExtraLargeTimeRangeMode").toString();
        s.widgetExtraLargeTimeRangeMode = normalizeWidgetTimeRangeMode(
            (range == "fullDay") ? "fullDay" : "auto");
    }
    if (patch.contains("enableFloatingFocusPill")) s.enableFloatingFocusPill = patch.value("enableFloatingFocusPill").toBool();
    if (patch.contains("preferredFocusMode")) s.preferredFocusMode = patch.value("preferredFocusMode").toString().toStdString();
    if (patch.contains("preferredFocusMinutes")) s.preferredFocusMinutes = std::clamp(patch.value("preferredFocusMinutes").toInt(), 1, 180);
    if (patch.contains("calendarName")) s.calendarName = patch.value("calendarName").toString().toStdString();
    if (patch.contains("calendarReminderMinutes")) {
        int mins = patch.value("calendarReminderMinutes").toInt();
        s.calendarReminderMinutes = mins < 0 ? std::nullopt : std::optional<int>(mins);
    }
    if (patch.contains("syncOnStartup")) s.syncOnStartup = patch.value("syncOnStartup").toBool();
    if (patch.contains("autoSyncInterval")) s.autoSyncInterval = patch.value("autoSyncInterval").toString().toStdString();

    const bool trayTouched = patch.contains("enableMenuBarExtra") || patch.contains("showMenuBarCountdown");
    if (tray_ && trayTouched) {
        lastTrayTitle_.clear();
        lastTraySubtitle_.clear();
        if (s.enableMenuBarExtra) {
            tray_->initializeIfAvailable();
        } else {
            tray_->shutdown();
        }
    }

    const bool notificationsTouched =
        patch.contains("enableClassAlerts") || patch.contains("classAlertMinutes") ||
        patch.contains("enableClassStartAlert") || patch.contains("enableCalendarAlerts") ||
        patch.contains("defaultCalendarAlertMinutes") || patch.contains("allDayAlertHour") ||
        patch.contains("allDayAlertMinute") || patch.contains("enableTaskDueAlerts") ||
        patch.contains("taskAlertMinutes") || patch.contains("enableDailyBriefing") ||
        patch.contains("dailyBriefingHour") || patch.contains("dailyBriefingMinute") ||
        patch.contains("calendarName") || patch.contains("calendarReminderMinutes") ||
        patch.contains("notificationSoundName") || patch.contains("enableFloatingReminderHUD") ||
        patch.contains("enableTimeSensitiveAlerts");
    const bool layoutTouched =
        patch.contains("showWeekends") || patch.contains("showSaturday") ||
        patch.contains("showSunday") || patch.contains("showNonCurrentWeekCourses");

    // Settings are local-only: apply in-memory snapshot immediately for 60fps UI
    // feedback (e.g. appearance sliders) and coalesce disk fsync writes.
    rebuildSettingsCache();
    pendingSettingsSave_ = true;
    saveSettingsDebounceTimer_.start();
    if (notificationsTouched) rebuildNotificationsIfAttached();
    if (patch.contains("enableFloatingReminderHUD") && !s.enableFloatingReminderHUD) {
        activeReminders_.clear();
        emit remindersChanged();
    }
    if (trayTouched) updateTraySummary();
    emit settingsChanged();
    if (layoutTouched) emit dataChanged();
    if (patch.contains("autoSyncInterval")) {
        rescheduleAutoSyncTimer();
    }
}

void AppState::scheduleMinuteTimer() {
    if (minuteTimerTestIntervalMs_ > 0) {
        minuteTimer_.start(minuteTimerTestIntervalMs_);
        return;
    }
    if (!uiSurfaceVisible_) {
        minuteTimer_.start(15 * 60 * 1000);
        return;
    }
    // Wake once at the next wall-clock minute instead of polling every 30 s.
    minuteTimer_.start(nextMinuteDelayMs(QDateTime::currentMSecsSinceEpoch()));
}

int AppState::nextMinuteDelayMs(qint64 nowMs) {
    const qint64 untilNextMinute = 60000 - (nowMs % 60000);
    return static_cast<int>(qBound<qint64>(qint64(250), untilNextMinute + qint64(150), qint64(60000)));
}

void AppState::setMinuteTimerIntervalForTest(int intervalMs) {
    minuteTimerTestIntervalMs_ = intervalMs;
    scheduleMinuteTimer();
}

void AppState::setUiSurfaceVisible(bool visible) {
    if (uiSurfaceVisible_ == visible) return;
    uiSurfaceVisible_ = visible;
    scheduleMinuteTimer();
    if (visible) {
        recomputeLiveClockCaches(true);
        emit liveClockChanged();
    }
}

void AppState::rescheduleAutoSyncTimer() {
    autoSyncTimer_.stop();
    if (!enableBackgroundServices_) return;
    const QString provider = strVal(cachedSyncConfig_, "provider", "none");
    if (provider == QStringLiteral("none") || provider.isEmpty()) return;

    QString interval = QString::fromStdString(payload_.settings.autoSyncInterval);
    interval = interval.trimmed().toLower();
    int minutes = 0;
    if (interval.endsWith(QStringLiteral("m"))) {
        minutes = interval.left(interval.size() - 1).toInt();
    } else if (interval.endsWith(QStringLiteral("min"))) {
        minutes = interval.left(interval.size() - 3).toInt();
    } else if (interval.endsWith(QStringLiteral("h"))) {
        minutes = interval.left(interval.size() - 1).toInt() * 60;
    }
    if (minutes <= 0) return;
    autoSyncTimer_.setInterval(minutes * 60 * 1000);
    autoSyncTimer_.start();
}

void AppState::switchSemester(const QString& semesterId) {
    const std::string target = semesterId.toStdString();
    bool found = false;
    for (auto& s : payload_.semesters) {
        if (s.id == target) { found = true; break; }
    }
    if (!found) return;
    for (auto& s : payload_.semesters) {
        s.isCurrent = (s.id == target);
    }
    selectedWeek_ = 1;
    saveAndRefresh(true, true);
}

bool AppState::createSemester(const QString& name, const QString& startDate, int totalWeeks, const QString& timeZone) {
    return createSemesterWithProfile(name, startDate, totalWeeks, QString(), timeZone);
}

bool AppState::createSemesterWithProfile(const QString& name, const QString& startDate, int totalWeeks,
                                         const QString& profileId, const QString& timeZone) {
    auto startYmd = parseIsoDate(startDate.toStdString());
    if (name.trimmed().isEmpty() || !startYmd.has_value()) {
        setToast(QStringLiteral("学期名称与开学日期（YYYY-MM-DD）不能为空"), true);
        return false;
    }
    int weeks = std::clamp(totalWeeks, 1, 40);
    Semester sem;
    sem.id = generateUuid();
    sem.name = name.trimmed().toStdString();
    sem.startDate = startDate.toStdString();
    sem.endDate = formatIsoDate(addDays(*startYmd, weeks * 7 - 1));
    sem.totalWeeks = weeks;
    sem.isCurrent = true;
    sem.timeZone = timeZone.trimmed().isEmpty() ? "Asia/Shanghai" : timeZone.trimmed().toStdString();
    sem.sections = cachedSemester_ ? cachedSemester_->sections : Semester::standardDefaultSections();
    if (!profileId.isEmpty()) {
        for (const auto& profile : payload_.timetableProfiles) {
            if (QString::fromStdString(profile.id) == profileId) {
                sem.sections = profile.sections;
                activeProfileId_ = profileId;
                break;
            }
        }
    }

    for (auto& s : payload_.semesters) s.isCurrent = false;
    payload_.semesters.push_back(std::move(sem));
    selectedWeek_ = 1;
    saveAndRefresh(true, true);
    setToast(QStringLiteral("已创建并切换至新学期：%1").arg(name));
    return true;
}

bool AppState::updateSemester(const QString& semesterId, const QString& name, const QString& startDate, int totalWeeks) {
    auto startYmd = parseIsoDate(startDate.toStdString());
    if (name.trimmed().isEmpty() || !startYmd.has_value()) {
        setToast(QStringLiteral("请输入合法的学期名称与日期"), true);
        return false;
    }
    const std::string id = semesterId.toStdString();
    int weeks = std::clamp(totalWeeks, 1, 40);
    for (auto& s : payload_.semesters) {
        if (s.id == id) {
            s.name = name.trimmed().toStdString();
            s.startDate = startDate.toStdString();
            s.endDate = formatIsoDate(addDays(*startYmd, weeks * 7 - 1));
            s.totalWeeks = weeks;
            saveAndRefresh(true, true);
            setToast(QStringLiteral("已更新学期信息"));
            return true;
        }
    }
    return false;
}

bool AppState::deleteSemester(const QString& semesterId) {
    if (payload_.semesters.size() <= 1) {
        setToast(QStringLiteral("至少需要保留一个学期"), true);
        return false;
    }
    const std::string id = semesterId.toStdString();
    auto it = std::find_if(payload_.semesters.begin(), payload_.semesters.end(),
                           [&](const Semester& s) { return equalsIgnoreCase(s.id, id); });
    if (it == payload_.semesters.end()) return false;
    bool wasCurrent = it->isCurrent;
    const std::string removedSemesterId = it->id;
    payload_.semesters.erase(it);
    payload_.tombstones.push_back(SyncTombstone{removedSemesterId, "semester"});

    std::set<std::string> removedScheduleIds;
    for (auto cit = payload_.courses.begin(); cit != payload_.courses.end();) {
        if (equalsIgnoreCase(cit->semesterId, removedSemesterId)) {
            for (const auto& sched : cit->schedules) {
                removedScheduleIds.insert(toLowerAscii(sched.id));
                payload_.tombstones.push_back(SyncTombstone{sched.id, "schedule"});
            }
            payload_.tombstones.push_back(SyncTombstone{cit->id, "course"});
            cit = payload_.courses.erase(cit);
        } else {
            ++cit;
        }
    }
    for (auto exIt = payload_.exceptions.begin(); exIt != payload_.exceptions.end();) {
        if (removedScheduleIds.count(toLowerAscii(exIt->scheduleId)) > 0) {
            payload_.tombstones.push_back(SyncTombstone{exIt->id, "exception"});
            exIt = payload_.exceptions.erase(exIt);
        } else {
            ++exIt;
        }
    }
    for (auto evIt = payload_.calendarEvents.begin(); evIt != payload_.calendarEvents.end();) {
        if (evIt->semesterId.has_value() &&
            equalsIgnoreCase(*evIt->semesterId, removedSemesterId)) {
            payload_.tombstones.push_back(SyncTombstone{evIt->id, "calendarEvent"});
            evIt = payload_.calendarEvents.erase(evIt);
        } else {
            ++evIt;
        }
    }
    for (auto taskIt = payload_.pomodoroTasks.begin(); taskIt != payload_.pomodoroTasks.end();) {
        if (taskIt->semesterId.has_value() &&
            equalsIgnoreCase(*taskIt->semesterId, removedSemesterId)) {
            payload_.tombstones.push_back(SyncTombstone{taskIt->id, "pomodoroTask"});
            if (activeTaskId_ == QString::fromStdString(taskIt->id)) activeTaskId_.clear();
            taskIt = payload_.pomodoroTasks.erase(taskIt);
        } else {
            ++taskIt;
        }
    }
    if (wasCurrent && !payload_.semesters.empty()) {
        payload_.semesters.front().isCurrent = true;
    }
    saveAndRefresh(true, true);
    return true;
}

static bool parseSectionsVariant(const QVariantList& sections, std::vector<SectionTime>& parsed, QString* errorOut) {
    for (const auto& value : sections) {
        const QVariantMap m = value.toMap();
        SectionTime sec;
        sec.section = intVal(m, "section", intVal(m, "number", static_cast<int>(parsed.size() + 1)));
        sec.startTime = strVal(m, "startTime", QStringLiteral("08:00")).toStdString();
        sec.endTime = strVal(m, "endTime", QStringLiteral("08:45")).toStdString();
        auto start = parseClockMinutes(sec.startTime);
        auto end = parseClockMinutes(sec.endTime);
        if (!start || !end || *end <= *start) {
            if (errorOut) {
                *errorOut = QStringLiteral("节次时间格式无效：%1")
                                .arg(QString::fromStdString(sec.startTime + "-" + sec.endTime));
            }
            return false;
        }
        parsed.push_back(std::move(sec));
    }
    std::sort(parsed.begin(), parsed.end(), [](const SectionTime& a, const SectionTime& b) {
        return a.section < b.section;
    });
    return true;
}

bool AppState::updateSemesterSections(const QVariantList& sections) {
    if (!cachedSemester_ || sections.isEmpty()) {
        setToast(QStringLiteral("作息方案至少需要一个节次"), true);
        return false;
    }
    std::vector<SectionTime> parsed;
    QString err;
    if (!parseSectionsVariant(sections, parsed, &err)) {
        setToast(err, true);
        return false;
    }
    for (auto& s : payload_.semesters) {
        if (s.id == cachedSemester_->id) {
            s.sections = std::move(parsed);
            break;
        }
    }
    saveAndRefresh(true);
    setToast(QStringLiteral("已更新作息节次时间"));
    return true;
}

void AppState::applyTimetableProfile(const QString& profileId) {
    if (!cachedSemester_) return;
    const std::string pid = profileId.toStdString();
    for (const auto& prof : payload_.timetableProfiles) {
        if (prof.id == pid) {
            for (auto& s : payload_.semesters) {
                if (s.id == cachedSemester_->id) {
                    s.sections = prof.sections;
                    break;
                }
            }
            activeProfileId_ = profileId;
            saveAndRefresh(true);
            setToast(QStringLiteral("已应用作息方案：%1").arg(QString::fromStdString(prof.name)));
            return;
        }
    }
}

bool AppState::createTimetableProfile(const QString& name, int durationMinutes) {
    if (name.trimmed().isEmpty()) return false;
    TimetableProfile prof = cachedSemester_
                                ? TimetableProfile{generateUuid(), name.trimmed().toStdString(), cachedSemester_->sections, true, std::clamp(durationMinutes, 15, 180)}
                                : TimetableProfile::standardDefault();
    prof.id = generateUuid();
    prof.name = name.trimmed().toStdString();
    payload_.timetableProfiles.push_back(prof);
    activeProfileId_ = QString::fromStdString(prof.id);
    saveAndRefresh(false);
    setToast(QStringLiteral("已保存新预设：%1").arg(name));
    return true;
}

bool AppState::updateTimetableProfile(const QString& profileId, const QString& name, int durationMinutes) {
    if (name.trimmed().isEmpty()) {
        setToast(QStringLiteral("预设名称不能为空"), true);
        return false;
    }
    const std::string pid = profileId.toStdString();
    for (auto& prof : payload_.timetableProfiles) {
        if (prof.id != pid) continue;
        prof.name = name.trimmed().toStdString();
        prof.sectionDurationMinutes = std::clamp(durationMinutes, 15, 180);
        if (activeProfileId_ == profileId && cachedSemester_) {
            for (auto& sem : payload_.semesters) {
                if (sem.id == cachedSemester_->id) {
                    sem.sections = prof.sections;
                    break;
                }
            }
        }
        saveAndRefresh(false);
        setToast(QStringLiteral("已更新作息预设：%1").arg(name));
        return true;
    }
    return false;
}

bool AppState::updateTimetableProfileSections(const QString& profileId, const QVariantList& sections) {
    if (sections.isEmpty()) {
        setToast(QStringLiteral("作息方案至少需要一个节次"), true);
        return false;
    }
    std::vector<SectionTime> parsed;
    QString err;
    if (!parseSectionsVariant(sections, parsed, &err)) {
        setToast(err, true);
        return false;
    }

    const std::string pid = profileId.toStdString();
    for (auto& prof : payload_.timetableProfiles) {
        if (prof.id != pid) continue;
        prof.sections = std::move(parsed);
        if (activeProfileId_ == profileId && cachedSemester_) {
            for (auto& sem : payload_.semesters) {
                if (sem.id == cachedSemester_->id) {
                    sem.sections = prof.sections;
                    break;
                }
            }
        }
        saveAndRefresh(true);
        setToast(QStringLiteral("已更新作息节次时间"));
        return true;
    }
    return false;
}

bool AppState::deleteTimetableProfile(const QString& profileId) {
    const std::string pid = profileId.toStdString();
    auto before = payload_.timetableProfiles.size();
    payload_.timetableProfiles.erase(
        std::remove_if(payload_.timetableProfiles.begin(), payload_.timetableProfiles.end(),
                       [&](const TimetableProfile& p) { return p.id == pid; }),
        payload_.timetableProfiles.end());
    if (payload_.timetableProfiles.size() == before) return false;
    payload_.tombstones.push_back(SyncTombstone{pid, "timetableProfile"});
    if (activeProfileId_ == profileId) {
        activeProfileId_ = payload_.timetableProfiles.empty()
                               ? QString()
                               : QString::fromStdString(payload_.timetableProfiles.front().id);
    }
    saveAndRefresh(false);
    setToast(QStringLiteral("已删除作息预设"));
    return true;
}

void AppState::setToast(const QString& message, bool isError) {
    toastMessage_ = message;
    toastIsError_ = isError;
    emit toastChanged();
}

void AppState::setToastMessage(const QString& message, bool isError) {
    setToast(message, isError);
}

void AppState::clearToast() {
    toastMessage_.clear();
    toastIsError_ = false;
    emit toastChanged();
}

void AppState::reloadFromDatabase() {
    saveSettingsDebounceTimer_.stop();
    pendingSettingsSave_ = false;
    flushPendingDbSave();
    payload_ = db_.load();
    ++revision_;
    recomputeAllCaches();
    recomputeLiveClockCaches(true);
    recomputeAnalyticsCache();
    rebuildNotificationsIfAttached();
    startOrStopFocusTimer();
    emit dataChanged();
    emit settingsChanged();
    emit liveClockChanged();
    emit focusTick();
}

NotificationPlanItem AppState::notificationPlanFromVariant(const QVariantMap& plan) {
    NotificationPlanItem item;
    item.id = plan.value("id").toString().toStdString();
    item.category = plan.value("category").toString().toStdString();
    item.title = plan.value("title").toString().toStdString();
    item.subtitle = plan.value("subtitle").toString().toStdString();
    item.body = plan.value("body").toString().toStdString();
    const auto toTp = [](qint64 seconds) {
        return std::chrono::system_clock::time_point{std::chrono::seconds{seconds}};
    };
    item.fireTime = toTp(plan.value("fireTime").toLongLong());
    item.eventStartTime = toTp(plan.value("eventStartTime").toLongLong());
    item.colorHex = plan.value("color").toString().toStdString();
    item.targetTab = plan.value("targetTab").toString().toStdString();
    item.sourceId = plan.value("sourceId").toString().toStdString();
    item.eventDate = plan.value("eventDate").toString().toStdString();
    item.isStartAlert = plan.value("isStartAlert").toBool();
    item.allowsSnooze = plan.value("allowsSnooze", true).toBool();
    item.isAllDay = plan.value("isAllDay").toBool();
    return item;
}

void AppState::handleNotificationTriggered(const QVariantMap& plan) {
    if (!payload_.settings.enableFloatingReminderHUD) return;
    const QString id = plan.value("id").toString();
    if (id.isEmpty()) return;
    removeActiveReminder(id);
    while (activeReminders_.size() >= 3) activeReminders_.removeFirst();
    activeReminders_.push_back(plan);
    emit remindersChanged();
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (now - lastSoundPlayedAtMs_ > 900) {
        lastSoundPlayedAtMs_ = now;
        playNotificationSound(QString::fromStdString(payload_.settings.notificationSoundName));
    }
    QTimer::singleShot(120000, this, [this, id]() { removeActiveReminder(id); });
}

void AppState::handleNotificationActivated(const QVariantMap& plan, const QString& action) {
    const QString id = plan.value("id").toString();
    if (action == QStringLiteral("snooze")) {
        if (notifications_) {
            notifications_->snoozePlan(notificationPlanFromVariant(plan), 5);
            removeActiveReminder(id);
            setToast(QStringLiteral("已推迟 5 分钟"));
        }
        return;
    }
    removeActiveReminder(id);
    openReminderPlan(plan);
}

void AppState::removeActiveReminder(const QString& id) {
    bool changed = false;
    for (int i = activeReminders_.size() - 1; i >= 0; --i) {
        if (activeReminders_.at(i).toMap().value("id").toString() == id) {
            activeReminders_.removeAt(i);
            changed = true;
        }
    }
    if (changed) emit remindersChanged();
}

void AppState::dismissReminder(const QString& id) {
    removeActiveReminder(id);
}

void AppState::snoozeReminder(const QString& id, int minutes) {
    for (const auto& value : activeReminders_) {
        const auto plan = value.toMap();
        if (plan.value("id").toString() != id) continue;
        if (notifications_) {
            notifications_->snoozePlan(notificationPlanFromVariant(plan), std::max(1, minutes));
        }
        removeActiveReminder(id);
        setToast(QStringLiteral("已推迟 %1 分钟").arg(std::max(1, minutes)));
        return;
    }
}

void AppState::openReminder(const QString& id) {
    for (const auto& value : activeReminders_) {
        const auto plan = value.toMap();
        if (plan.value("id").toString() != id) continue;
        removeActiveReminder(id);
        openReminderPlan(plan);
        return;
    }
}

void AppState::openOccurrenceById(const QString& id) {
    const TimelineItem* found = nullptr;
    for (const auto& item : cachedWeekOccurrences_) {
        if (id == QString::fromStdString(item.id)) {
            found = &item;
            break;
        }
    }
    // Desktop widgets can show the current (or next rolled-over) week while the
    // app is still displaying another week in its cache. Occurrence ids end
    // with their ISO date, so jump to that date's week before looking up again.
    if (!found && cachedSemester_) {
        const std::string raw = id.toStdString();
        if (raw.size() > 11 && raw[raw.size() - 11] == '_') {
            const std::string date = raw.substr(raw.size() - 10);
            if (parseIsoDate(date)) {
                WeekCalculator calc(cachedSemester_->timeZone);
                if (auto week = calc.weekIndex(date, cachedSemester_->startDate);
                    week && *week >= 1 && *week <= cachedSemester_->totalWeeks) {
                    selectWeek(*week);
                    for (const auto& item : cachedWeekOccurrences_) {
                        if (id == QString::fromStdString(item.id)) {
                            found = &item;
                            break;
                        }
                    }
                }
            }
        }
    }
    if (found) {
        const TimelineItem item = *found;
        updateSettings({{"selectedTab", "timetable"}});
        if (item.weekNumber > 0) selectWeek(item.weekNumber);
        if (item.dayOfWeek > 0) setSelectedDayOfWeek(item.dayOfWeek);
        QVariantMap plan = timelineItemToVariant(item);
        plan["targetTab"] = QStringLiteral("timetable");
        plan["sourceId"] = id;
        plan["eventDate"] = QString::fromStdString(item.date);
        emit showMainWindowRequested(QStringLiteral("timetable"));
        QTimer::singleShot(220, this, [this, plan]() { emit openReminderRequested(plan); });
        return;
    }
    emit showMainWindowRequested(QStringLiteral("timetable"));
}

void AppState::openReminderPlan(const QVariantMap& plan) {
    QString tab = plan.value("targetTab").toString();
    if (tab.isEmpty()) tab = QStringLiteral("timetable");
    if (tab == QStringLiteral("study") && !payload_.settings.enableStudyModule) tab = QStringLiteral("timetable");
    if (tab == QStringLiteral("courses") || tab == QStringLiteral("profile")) tab = QStringLiteral("timetable");
    if (tab != QStringLiteral("timetable") && tab != QStringLiteral("schedule") && tab != QStringLiteral("study")) {
        tab = QStringLiteral("timetable");
    }
    updateSettings({{"selectedTab", tab}});
    const QString date = plan.value("eventDate").toString();
    if (cachedSemester_ && !date.isEmpty()) {
        WeekCalculator calc(cachedSemester_->timeZone);
        if (auto week = calc.weekIndex(date.toStdString(), cachedSemester_->startDate); week.has_value() && *week > 0) {
            selectWeek(*week);
            if (auto ymd = parseIsoDate(date.toStdString())) {
                setSelectedDayOfWeek(isoDayOfWeek(*ymd));
            }
        }
    }
    emit openReminderRequested(plan);
    emit showMainWindowRequested(tab);
}

void AppState::previewReminder() {
    QVariantMap sample{
        {"id", QStringLiteral("classflow_hud_preview_%1").arg(QString::fromStdString(generateUuid()))},
        {"category", QStringLiteral("diagnostic")},
        {"title", QStringLiteral("高等数学（提醒浮窗预览）")},
        {"subtitle", QStringLiteral("还有 15 分钟 · 教室：三教 201")},
        {"body", QStringLiteral("课程与日程临近时，此悬浮卡片会提醒，支持稍后处理。")},
        {"fireTime", QDateTime::currentSecsSinceEpoch()},
        {"eventStartTime", QDateTime::currentSecsSinceEpoch() + 900},
        {"color", QStringLiteral("#4F46E5")},
        {"targetTab", QStringLiteral("timetable")},
        {"sourceId", QString()},
        {"eventDate", cachedTodayDate_},
        {"isStartAlert", false},
        {"allowsSnooze", true},
        {"isAllDay", false},
    };
    if (!payload_.settings.enableFloatingReminderHUD) {
        activeReminders_.push_back(sample);
        emit remindersChanged();
        QTimer::singleShot(120000, this, [this, id = sample.value("id").toString()]() {
            removeActiveReminder(id);
        });
    } else {
        // Use the normal path so the preview also plays the selected sound.
        handleNotificationTriggered(sample);
    }
}

QVariantList AppState::notificationSoundOptions() const {
    return {
        QVariantMap{{"value", "Glass"}, {"label", QStringLiteral("清脆水晶 (Glass)")}},
        QVariantMap{{"value", "Hero"}, {"label", QStringLiteral("明亮号角 (Hero)")}},
        QVariantMap{{"value", "Ping"}, {"label", QStringLiteral("清亮叮咚 (Ping)")}},
        QVariantMap{{"value", "Submarine"}, {"label", QStringLiteral("沉稳声呐 (Submarine)")}},
        QVariantMap{{"value", "Funk"}, {"label", QStringLiteral("醒目节奏 (Funk)")}},
        QVariantMap{{"value", "Bottle"}, {"label", QStringLiteral("柔和清音 (Bottle)")}},
        QVariantMap{{"value", "Pop"}, {"label", QStringLiteral("轻快气泡 (Pop)")}},
        QVariantMap{{"value", "Purr"}, {"label", QStringLiteral("温和提示 (Purr)")}},
        QVariantMap{{"value", "default"}, {"label", QStringLiteral("系统默认提示音")}},
        QVariantMap{{"value", "none"}, {"label", QStringLiteral("静音（仅视觉提醒）")}},
    };
}

void AppState::playNotificationSound(const QString& soundName) {
    if (soundName.isEmpty() || soundName == QStringLiteral("none")) return;
    QString id = QStringLiteral("bell");
    if (soundName == QStringLiteral("Glass")) id = QStringLiteral("complete");
    else if (soundName == QStringLiteral("Hero")) id = QStringLiteral("message");
    else if (soundName == QStringLiteral("Ping")) id = QStringLiteral("message-new-instant");
    else if (soundName == QStringLiteral("Submarine")) id = QStringLiteral("alarm-clock-elapsed");
    else if (soundName == QStringLiteral("Funk")) id = QStringLiteral("audio-test-signal");
    else if (soundName == QStringLiteral("Bottle")) id = QStringLiteral("bell");
    else if (soundName == QStringLiteral("Pop")) id = QStringLiteral("message");
    else if (soundName == QStringLiteral("Purr")) id = QStringLiteral("service-login");
    if (!QProcess::startDetached(QStringLiteral("canberra-gtk-play"), {QStringLiteral("-i"), id})) {
        QApplication::beep();
    }
}

QVariantMap AppState::reminderOccurrence(const QVariantMap& plan) const {
    const QString sourceId = plan.value("sourceId").toString();
    const QString date = plan.value("eventDate").toString();
    for (const auto& item : cachedWeekOccurrences_) {
        const QString itemDate = QString::fromStdString(item.date);
        if (!date.isEmpty() && itemDate != date) continue;
        const bool matches = (!sourceId.isEmpty() &&
                              (sourceId == QString::fromStdString(item.courseId.value_or("")) ||
                               sourceId == QString::fromStdString(item.calendarEventId.value_or("")) ||
                               sourceId == QString::fromStdString(item.id)));
        if (matches) return timelineItemToVariant(item);
    }
    return plan;
}

void AppState::setupMcpMailbox() {
    mcp::MCPHandlers::Hooks hooks;
    hooks.onDatabaseChanged = [this](const DatabasePayload&) {
        QMetaObject::invokeMethod(this, [this]() { reloadFromDatabase(); }, Qt::QueuedConnection);
    };
    hooks.onTriggerCloudSync = [this]() -> std::string {
        return triggerCloudSync() ? "云同步已启动，后台执行中"
                                  : "云同步未启动，请检查设置";
    };
    hooks.onOpenApp = [this](const std::optional<std::string>& tab) -> std::string {
        QString qtab = tab ? QString::fromStdString(*tab) : QStringLiteral("timetable");
        QMetaObject::invokeMethod(this, [this, qtab]() {
            if (!qtab.isEmpty()) updateSettings({{"selectedTab", qtab}});
            emit showMainWindowRequested(qtab);
        }, Qt::QueuedConnection);
        return "已请求唤起主窗口";
    };
    hooks.onSwitchSemesterOrWeek = [this](const std::optional<std::string>& semId, std::optional<int> wk) {
        QMetaObject::invokeMethod(this, [this, semId, wk]() {
            if (semId) switchSemester(QString::fromStdString(*semId));
            if (wk) selectWeek(*wk);
        }, Qt::QueuedConnection);
    };

    mcpHandlers_ = std::make_unique<mcp::MCPHandlers>(db_, true, std::move(hooks));
    mailboxReceiver_ = std::make_unique<mcp::MCPMailboxReceiver>(
        mcp::MCPMailbox::defaultMailboxDir(),
        [this](const std::string& tool, const nlohmann::json& args) {
            flushPendingWrites();
            return mcpHandlers_->invoke(tool, args);
        });
    if (mailboxReceiver_->inotifyFd() >= 0) {
        mailboxNotifier_ = std::make_unique<QSocketNotifier>(
            mailboxReceiver_->inotifyFd(), QSocketNotifier::Read, this);
        connect(mailboxNotifier_.get(), &QSocketNotifier::activated, this, [this]() {
            if (mailboxReceiver_) mailboxReceiver_->drain();
        });
    }
}

} // namespace classflow
