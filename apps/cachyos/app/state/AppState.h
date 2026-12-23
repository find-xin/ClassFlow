#pragma once

#include "core/engine/AgendaTimelinePolicy.h"
#include "core/engine/CalendarCancellationCleanup.h"
#include "core/engine/MenuBarTimelinePolicy.h"
#include "core/engine/TimelineEngine.h"
#include "core/engine/TimetableLayout.h"
#include "core/io/ClassFlowBackup.h"
#include "core/models/DatabasePayload.h"
#include "core/storage/LocalDatabase.h"
#include "platform/notifications/NotificationService.h"
#include "mcp/handlers/MCPHandlers.h"
#include "mcp/transport/MCPMailbox.h"

#include <QColor>
#include <QObject>
#include <QSocketNotifier>
#include <QString>
#include <QTimer>
#include <mutex>
#include <QVariantList>
#include <QVariantMap>
#include <map>
#include <memory>
#include <optional>
#include <vector>

namespace classflow {

struct CloudTaskLifetime {
    std::mutex mu;
    bool alive = true;
};

class CloudCredentialStore;
class NotificationService;
class TrayCompanionController;
class WallpaperCache;

class AppState : public QObject {
    Q_OBJECT

    Q_PROPERTY(QString appVersion READ appVersion CONSTANT)
    Q_PROPERTY(int revision READ revision NOTIFY dataChanged)
    Q_PROPERTY(QVariantList semestersList READ semestersList NOTIFY dataChanged)
    Q_PROPERTY(QVariantMap currentSemester READ currentSemesterMap NOTIFY dataChanged)
    Q_PROPERTY(int selectedWeek READ selectedWeek NOTIFY dataChanged)
    Q_PROPERTY(int currentWeekOfSemester READ currentWeekOfSemester NOTIFY dataChanged)
    Q_PROPERTY(int totalWeeks READ totalWeeks NOTIFY dataChanged)
    Q_PROPERTY(QString displayMode READ displayMode NOTIFY dataChanged)
    Q_PROPERTY(int selectedDayOfWeek READ selectedDayOfWeek NOTIFY dataChanged)
    Q_PROPERTY(int todayWeekday READ todayWeekday NOTIFY dataChanged)
    Q_PROPERTY(QString todayDate READ todayDate NOTIFY dataChanged)
    Q_PROPERTY(QString formattedDateTitle READ formattedDateTitle NOTIFY dataChanged)

    Q_PROPERTY(QVariantList weekDaysModel READ weekDaysModel NOTIFY dataChanged)
    Q_PROPERTY(QVariantList sectionsModel READ sectionsModel NOTIFY dataChanged)
    Q_PROPERTY(QVariantList effectiveSectionsModel READ effectiveSectionsModel NOTIFY dataChanged)
    Q_PROPERTY(QVariantList profilesModel READ profilesModel NOTIFY dataChanged)
    Q_PROPERTY(QString activeProfileId READ activeProfileId NOTIFY dataChanged)

    Q_PROPERTY(QVariantList coursesModel READ coursesModel NOTIFY dataChanged)
    Q_PROPERTY(QVariantList calendarEventsModel READ calendarEventsModel NOTIFY dataChanged)
    Q_PROPERTY(QVariantList tasksModel READ tasksModel NOTIFY dataChanged)
    Q_PROPERTY(QVariantList pomodoroRecordsModel READ pomodoroRecordsModel NOTIFY dataChanged)
    Q_PROPERTY(QVariantList statisticsRecordsModel READ statisticsRecordsModel NOTIFY dataChanged)
    Q_PROPERTY(int totalPomodoroRecordCount READ totalPomodoroRecordCount NOTIFY dataChanged)
    Q_PROPERTY(QVariantList agendaUpcomingHero READ agendaUpcomingHero NOTIFY liveClockChanged)
    Q_PROPERTY(QVariantList agendaDayItemsModel READ agendaDayItemsModel NOTIFY agendaDayChanged)
    Q_PROPERTY(QVariantList allDayItemsModel READ allDayItemsModel NOTIFY dataChanged)
    Q_PROPERTY(QVariantMap companionSnapshot READ companionSnapshot NOTIFY liveClockChanged)
    Q_PROPERTY(QVariantMap settingsMap READ settingsMap NOTIFY settingsChanged)
    Q_PROPERTY(QVariantMap focusAnalytics READ focusAnalytics NOTIFY dataChanged)

    // Focus timer state (1Hz updates ONLY while focusIsRunning == true)
    Q_PROPERTY(bool focusIsRunning READ focusIsRunning NOTIFY focusTick)
    Q_PROPERTY(bool focusHasSession READ focusHasSession NOTIFY focusTick)
    Q_PROPERTY(bool focusIsPaused READ focusIsPaused NOTIFY focusTick)
    Q_PROPERTY(QString focusMode READ focusMode NOTIFY focusTick)
    Q_PROPERTY(int focusTargetMinutes READ focusTargetMinutes NOTIFY focusTick)
    Q_PROPERTY(int focusSecondsRemaining READ focusSecondsRemaining NOTIFY focusTick)
    Q_PROPERTY(int focusElapsedSeconds READ focusElapsedSeconds NOTIFY focusTick)
    Q_PROPERTY(QString focusDisplayTime READ focusDisplayTime NOTIFY focusTick)
    Q_PROPERTY(double focusProgress READ focusProgress NOTIFY focusTick)
    Q_PROPERTY(QString focusPhaseText READ focusPhaseText NOTIFY focusTick)
    Q_PROPERTY(QString activeTaskId READ activeTaskId NOTIFY focusTick)
    Q_PROPERTY(QString activeTaskTitle READ activeTaskTitle NOTIFY focusTick)
    Q_PROPERTY(int focusCompletedPomodoros READ focusCompletedPomodoros NOTIFY focusTick)

    // Maintenance, Import, Sync, Toast
    Q_PROPERTY(QVariantMap cleanupPreview READ cleanupPreview NOTIFY maintenanceChanged)
    Q_PROPERTY(QVariantMap importPreview READ importPreview NOTIFY importPreviewChanged)
    Q_PROPERTY(bool hasStagedImport READ hasStagedImport NOTIFY importPreviewChanged)
    Q_PROPERTY(QVariantMap syncConfig READ syncConfig NOTIFY syncChanged)
    Q_PROPERTY(QString syncStatusText READ syncStatusText NOTIFY syncChanged)
    Q_PROPERTY(QString syncStateKey READ syncStateKey NOTIFY syncChanged)
    Q_PROPERTY(bool keychainAvailable READ keychainAvailable NOTIFY syncChanged)
    Q_PROPERTY(QString toastMessage READ toastMessage NOTIFY toastChanged)
    Q_PROPERTY(bool toastIsError READ toastIsError NOTIFY toastChanged)
    Q_PROPERTY(bool notificationsDaemonAvailable READ notificationsAvailable NOTIFY notificationsAvailableChanged)
    Q_PROPERTY(QVariantList activeReminders READ activeReminders NOTIFY remindersChanged)
    Q_PROPERTY(QString focusDetailText READ focusDetailText NOTIFY focusTick)
    Q_PROPERTY(bool focusPillHiddenForSession READ focusPillHiddenForSession NOTIFY focusTick)

public:
    /// Delay until the next wall-clock minute boundary, bounded for QTimer.
    static int nextMinuteDelayMs(qint64 nowMs);

    /// Test-only hook: arm minuteTimer_ with a short interval to verify re-arming.
    /// Production code never calls this with a non-zero value.
    void setMinuteTimerIntervalForTest(int intervalMs);

    explicit AppState(QObject* parent = nullptr,
                      std::optional<LocalDatabase> customDb = std::nullopt,
                      NotificationService* notifications = nullptr,
                      TrayCompanionController* tray = nullptr,
                      WallpaperCache* wallpaperCache = nullptr,
                      bool enableMcpMailbox = false);
    ~AppState() override;

    QString appVersion() const;
    int revision() const { return revision_; }
    const DatabasePayload& payload() const { return payload_; }

    QVariantList semestersList() const { return cachedSemestersList_; }
    QVariantMap currentSemesterMap() const { return cachedCurrentSemesterMap_; }
    int selectedWeek() const { return selectedWeek_; }
    int currentWeekOfSemester() const { return cachedCurrentWeekOfSemester_; }
    int totalWeeks() const;
    QString displayMode() const { return displayMode_; }
    int selectedDayOfWeek() const { return selectedDayOfWeek_; }
    int todayWeekday() const { return cachedTodayWeekday_; }
    QString todayDate() const { return cachedTodayDate_; }
    QString formattedDateTitle() const { return cachedFormattedDateTitle_; }

    QVariantList weekDaysModel() const { return cachedWeekDaysModel_; }
    QVariantList sectionsModel() const { return cachedSectionsModel_; }
    QVariantList effectiveSectionsModel() const { return cachedEffectiveSectionsModel_; }
    QVariantList profilesModel() const { return cachedProfilesModel_; }
    QString activeProfileId() const { return activeProfileId_; }

    QVariantList coursesModel() const { return cachedCoursesModel_; }
    QVariantList calendarEventsModel() const { return cachedCalendarEventsModel_; }
    QVariantList tasksModel() const { return cachedTasksModel_; }
    QVariantList pomodoroRecordsModel() const { return cachedPomodoroRecordsModel_; }
    QVariantList statisticsRecordsModel() const { return cachedStatisticsRecordsModel_; }
    int totalPomodoroRecordCount() const { return static_cast<int>(payload_.pomodoroRecords.size()); }
    QVariantList agendaUpcomingHero() const { return cachedAgendaUpcomingHero_; }
    QVariantList agendaDayItemsModel() const { return cachedAgendaDayItemsModel_; }
    QVariantList allDayItemsModel() const { return cachedAllDayItemsModel_; }
    QVariantMap companionSnapshot() const { return cachedCompanionSnapshot_; }
    QVariantMap settingsMap() const { return cachedSettingsMap_; }
    QVariantMap focusAnalytics() const { return cachedFocusAnalytics_; }

    // Timetable layout computed strictly on cached week occurrences + columnWidth/periodHeight
    Q_INVOKABLE QVariantList computeTimetableLayout(double dayColumnWidth, double periodHeight,
                                                    double periodSpacing = 4.0,
                                                    const QString& selectedOccurrenceId = {}) const;
    Q_INVOKABLE double timetableTimeOffset(int minutes, double periodHeight, double periodSpacing = 4.0) const;
    Q_INVOKABLE int currentMinutesOfDay() const;

    bool focusIsRunning() const { return payload_.focusSession.has_value() && !payload_.focusSession->pausedAt.has_value(); }
    bool focusHasSession() const { return payload_.focusSession.has_value(); }
    bool focusIsPaused() const { return payload_.focusSession.has_value() && payload_.focusSession->pausedAt.has_value(); }
    QString focusMode() const;
    int focusTargetMinutes() const;
    int focusSecondsRemaining() const;
    int focusElapsedSeconds() const;
    QString focusDisplayTime() const;
    double focusProgress() const;
    QString focusPhaseText() const;
    QString focusDetailText() const;
    bool focusPillHiddenForSession() const { return focusPillHiddenForSession_; }
    bool focusPillVisible() const {
        return payload_.focusSession.has_value() && payload_.settings.enableFloatingFocusPill
               && !focusPillHiddenForSession_;
    }
    QString activeTaskId() const { return activeTaskId_; }
    QString activeTaskTitle() const;
    int focusCompletedPomodoros() const { return focusCompletedPomodoros_; }

    QVariantMap cleanupPreview() const { return cachedCleanupPreview_; }
    QVariantMap importPreview() const { return cachedImportPreview_; }
    bool hasStagedImport() const { return stagedImport_.has_value(); }
    QVariantMap syncConfig() const { return cachedSyncConfig_; }
    QString syncStatusText() const { return syncStatusText_; }
    QString syncStateKey() const { return syncStateKey_; }
    bool keychainAvailable() const { return keychainAvailable_; }
    QVariantList activeReminders() const { return activeReminders_; }
    QString toastMessage() const { return toastMessage_; }
    bool toastIsError() const { return toastIsError_; }

    // Navigation & View Settings
    Q_INVOKABLE void previousWeek();
    Q_INVOKABLE void nextWeek();
    Q_INVOKABLE void jumpToCurrentWeek();
    Q_INVOKABLE void selectWeek(int week);
    Q_INVOKABLE void setDisplayMode(const QString& mode);
    Q_INVOKABLE void setSelectedDayOfWeek(int day);
    Q_INVOKABLE void updateSettings(const QVariantMap& patch);
    Q_INVOKABLE void clearToast();
    Q_INVOKABLE void refreshLiveSnapshots();
    Q_INVOKABLE void setUiSurfaceVisible(bool visible);

    // Semesters & Sections & Profiles
    Q_INVOKABLE void switchSemester(const QString& semesterId);
    Q_INVOKABLE bool createSemester(const QString& name, const QString& startDate, int totalWeeks, const QString& timeZone = "Asia/Shanghai");
    Q_INVOKABLE bool createSemesterWithProfile(const QString& name, const QString& startDate, int totalWeeks, const QString& profileId, const QString& timeZone = "Asia/Shanghai");
    Q_INVOKABLE bool updateSemester(const QString& semesterId, const QString& name, const QString& startDate, int totalWeeks);
    Q_INVOKABLE bool deleteSemester(const QString& semesterId);
    Q_INVOKABLE bool updateSemesterSections(const QVariantList& sections);
    Q_INVOKABLE void applyTimetableProfile(const QString& profileId);
    Q_INVOKABLE bool createTimetableProfile(const QString& name, int durationMinutes);
    Q_INVOKABLE bool updateTimetableProfile(const QString& profileId, const QString& name, int durationMinutes);
    Q_INVOKABLE bool updateTimetableProfileSections(const QString& profileId, const QVariantList& sections);
    Q_INVOKABLE bool deleteTimetableProfile(const QString& profileId);

    // Courses & Schedules & Mutations
    Q_INVOKABLE QString addCourse(const QVariantMap& input);
    Q_INVOKABLE bool updateCourse(const QString& courseId, const QVariantMap& input);
    Q_INVOKABLE bool deleteCourse(const QString& courseId);
    Q_INVOKABLE bool applyCourseMutation(const QString& courseId,
                                           const QString& scheduleId,
                                           const QString& scope,
                                           const QString& occurrenceDate,
                                           int dayOfWeek,
                                           int startSection,
                                           int endSection,
                                           const QString& classroom);
    Q_INVOKABLE bool cancelCourseOccurrence(const QString& courseId,
                                              const QString& scheduleId,
                                              const QString& scope,
                                              const QString& occurrenceDate);
    Q_INVOKABLE bool restoreCancelledOccurrence(const QString& courseId,
                                                  const QString& scheduleId,
                                                  const QString& occurrenceDate);

    // Calendar Events
    Q_INVOKABLE QString addCalendarEvent(const QVariantMap& input);
    Q_INVOKABLE bool updateCalendarEvent(const QString& eventId, const QVariantMap& input);
    Q_INVOKABLE QString restoreAllCalendarExclusions(const QString& eventId);
    Q_INVOKABLE bool deleteCalendarEvent(const QString& eventId,
                                         const QString& scope = "all",
                                         const QString& occurrenceDate = "");

    // Pomodoro Tasks & Focus Timer
    Q_INVOKABLE QString addTask(const QVariantMap& input);
    Q_INVOKABLE bool updateTask(const QString& taskId, const QVariantMap& input);
    Q_INVOKABLE bool toggleTaskCompleted(const QString& taskId);
    Q_INVOKABLE bool deleteTask(const QString& taskId);
    Q_INVOKABLE void setActiveTask(const QString& taskId);

    Q_INVOKABLE void startFocus(const QString& mode, int targetMinutes, const QString& title = "", const QString& taskId = "");
    Q_INVOKABLE void startFocusForItem(const QString& title, const QString& taskId = "");
    Q_INVOKABLE void startFocusForCourse(const QString& courseId, const QString& courseTitle);
    Q_INVOKABLE QString setFocusTargetTitle(const QString& title);
    Q_INVOKABLE void pauseFocus();
    Q_INVOKABLE void resumeFocus();
    Q_INVOKABLE void stopFocus(bool recordIfCompleted = true);
    Q_INVOKABLE void resetFocus();
    Q_INVOKABLE void hideFocusPillForSession();
    Q_INVOKABLE void requestOpenTab(const QString& tab);

    // Import / Export
    Q_INVOKABLE bool stageImportFile(const QString& localPathOrUrl);
    Q_INVOKABLE bool stageImportText(const QString& text);
    Q_INVOKABLE double customWallpaperLuminance(bool topOnly = false) const;
    Q_INVOKABLE bool confirmStagedImport();
    Q_INVOKABLE void cancelStagedImport();
    Q_INVOKABLE bool exportIcsFile(const QString& localPathOrUrl);
    Q_INVOKABLE bool exportBackupFile(const QString& localPathOrUrl);

    // Calendar Cancellation Cleanup Maintenance
    Q_INVOKABLE void previewCancellationCleanup();
    Q_INVOKABLE bool applyCancellationCleanup();

    // BYOC Cloud Sync + Keychain (Secrets isolated in org.freedesktop.secrets)
    Q_INVOKABLE bool saveCloudSyncConfig(const QVariantMap& config, const QString& secret);
    Q_INVOKABLE bool testCloudSyncConnection();
    Q_INVOKABLE bool triggerCloudSync();
    Q_INVOKABLE bool forcePullCloudSync();
    Q_INVOKABLE bool clearCloudCredentials();

    // Notifications & Integrations
    Q_INVOKABLE bool sendDiagnosticNotification();
    Q_INVOKABLE void refreshNotificationPlan();
    Q_INVOKABLE void cancelAllScheduledNotifications();
    Q_INVOKABLE bool notificationsAvailable() const;
    Q_INVOKABLE void refreshNotificationsAvailability();
    Q_INVOKABLE void dismissReminder(const QString& id);
    Q_INVOKABLE void snoozeReminder(const QString& id, int minutes = 5);
    Q_INVOKABLE void openReminder(const QString& id);
    Q_INVOKABLE void openOccurrenceById(const QString& id);
    Q_INVOKABLE void previewReminder();
    Q_INVOKABLE QVariantList notificationSoundOptions() const;
    Q_INVOKABLE void playNotificationSound(const QString& soundName);
    Q_INVOKABLE QVariantMap reminderOccurrence(const QVariantMap& plan) const;
    Q_INVOKABLE void flushPendingWrites();
    Q_INVOKABLE void clearPomodoroRecords();
    Q_INVOKABLE QString mcpBinaryPath() const;
    Q_INVOKABLE QString generateAntigravityMcpJson() const;
    Q_INVOKABLE QString generateWaybarConfigSnippet() const;
    Q_INVOKABLE void copyToClipboard(const QString& text);
    Q_INVOKABLE void chooseWallpaperAsync(const QString& localPathOrUrl);
    Q_INVOKABLE void setToastMessage(const QString& message, bool isError = false);

    Q_INVOKABLE QStringList semanticPaletteHexes() const;
    Q_INVOKABLE QVariantMap cardAppearance(const QString& hex, bool isCurrentWeek) const;

signals:
    void dataChanged();
    void liveClockChanged();
    void agendaDayChanged();
    void minuteTick();
    void settingsChanged();
    void focusTick();
    void maintenanceChanged();
    void importPreviewChanged();
    void syncChanged();
    void toastChanged();
    void notificationsAvailableChanged();
    void remindersChanged();
    void openReminderRequested(const QVariantMap& plan);
    void showMainWindowRequested(const QString& tab);
    void openSettingsRequested();

private:
    struct StagedImport {
        std::string fileType; // "backup", "ics", "open_json"
        std::optional<ClassFlowPackage> backupPackage;
        std::vector<Course> importedCourses;
        std::vector<CalendarEvent> importedEvents;
        std::optional<std::vector<SectionTime>> importedSections;
    };

    LocalDatabase db_;
    DatabasePayload payload_;
    NotificationService* notifications_ = nullptr;
    TrayCompanionController* tray_ = nullptr;
    QString lastTrayTitle_;
    QString lastTraySubtitle_;
    WallpaperCache* wallpaperCache_ = nullptr;
    bool enableBackgroundServices_ = false;

    int revision_ = 0;
    int payloadGeneration_ = 0;
    int selectedWeek_ = 1;
    QString displayMode_ = QStringLiteral("week");
    int selectedDayOfWeek_ = 1;
    QString activeProfileId_;
    QString activeTaskId_;
    int focusCompletedPomodoros_ = 0;
    bool focusPillHiddenForSession_ = false;
    bool uiSurfaceVisible_ = true;

    // Precomputed C++ snapshots
    std::vector<TimelineItem> cachedWeekOccurrences_;
    std::vector<SectionTime> cachedEffectiveSections_;
    std::optional<Semester> cachedSemester_;
    int cachedCurrentWeekOfSemester_ = 1;
    int cachedTodayWeekday_ = 1;
    QString cachedTodayDate_;
    QString cachedFormattedDateTitle_;
    QString lastLiveClockKey_;
    QString cachedAgendaDayModelKey_;
    QString lastCompanionKey_;
    QString notificationDateKey_;

    QVariantList cachedSemestersList_;
    QVariantMap cachedCurrentSemesterMap_;
    QVariantList cachedWeekDaysModel_;
    QVariantList cachedSectionsModel_;
    QVariantList cachedEffectiveSectionsModel_;
    QVariantList cachedProfilesModel_;
    QVariantList cachedCoursesModel_;
    QVariantList cachedCalendarEventsModel_;
    QVariantList cachedTasksModel_;
    QVariantList cachedPomodoroRecordsModel_;
    QVariantList cachedStatisticsRecordsModel_;
    QVariantList cachedAgendaUpcomingHero_;
    QVariantList cachedAgendaDayItemsModel_;
    QVariantList cachedAllDayItemsModel_;
    QVariantMap cachedCompanionSnapshot_;
    std::optional<MenuBarDayTemplate> cachedCompanionDayTemplate_;
    QString cachedCompanionDayKey_;
    QVariantMap cachedSettingsMap_;
    QVariantMap cachedFocusAnalytics_;
    QVariantList activeReminders_;
    qint64 lastSoundPlayedAtMs_ = 0;

    // Cleanup preview
    std::optional<CalendarCancellationCleanupPlan> stagedCleanupPlan_;
    std::chrono::system_clock::time_point cleanupPreviewExpiresAt_;
    QVariantMap cachedCleanupPreview_;

    // Import preview
    std::optional<StagedImport> stagedImport_;
    QVariantMap cachedImportPreview_;

    // Cloud Sync state (non-secret metadata stored separately from database.json)
    QVariantMap cachedSyncConfig_;
    QString syncStatusText_ = QStringLiteral("未配置云同步");
    QString syncStateKey_ = QStringLiteral("unconfigured");
    bool keychainAvailable_ = false;
    int syncLocalSequence_ = 0;
    std::map<std::string, int> syncPeerSequences_;
    std::string syncLastPublishedFingerprint_;
    bool syncInProgress_ = false;
    int syncGeneration_ = 0;

    enum class CloudAction { None, Sync, ForcePull, TestConnection };
    CloudAction pendingCloudAction_ = CloudAction::None;
    std::unique_ptr<CloudCredentialStore> cloudCredentials_;
    std::shared_ptr<CloudTaskLifetime> cloudLifetime_ = std::make_shared<CloudTaskLifetime>();

    // Toast
    QString toastMessage_;
    bool toastIsError_ = false;

    // Timers & MCP mailbox
    QTimer focusTimer_;
    QTimer minuteTimer_;
    int minuteTimerTestIntervalMs_ = 0;
    QTimer autoSyncTimer_;
    QTimer syncWatchdogTimer_;
    QTimer saveSettingsDebounceTimer_;
    bool pendingSettingsSave_ = false;
    struct DbWriteState;
    std::unique_ptr<DbWriteState> dbWrite_;
    mutable QString cachedMcpBinaryPath_;
    std::unique_ptr<mcp::MCPHandlers> mcpHandlers_;
    std::unique_ptr<mcp::MCPMailboxReceiver> mailboxReceiver_;
    std::unique_ptr<QSocketNotifier> mailboxNotifier_;

    void loadInitialState();
    void saveAndRefresh(bool rebuildNotifs = true, bool recomputeAnalytics = false);
    void saveFocusStateOnly(bool refreshTasksAndRecords = false);
    void saveTasksOnly();
    void flushPendingSettingsSave();
    void enqueueDbSave();
    void flushPendingDbSave();
    void stopDbWriter();
    void rebuildSettingsCache();
    void reloadFromDatabase();
    void handleNotificationTriggered(const QVariantMap& plan);
    void handleNotificationActivated(const QVariantMap& plan, const QString& action);
    void openReminderPlan(const QVariantMap& plan);
    void removeActiveReminder(const QString& id);
    static NotificationPlanItem notificationPlanFromVariant(const QVariantMap& plan);
    bool ensureCloudConfigured();
    bool beginCloudAction(CloudAction action);
    void startCloudAction(CloudAction action, int generation);
    void handleCloudCredentialLoaded(const QString& provider, bool ok, const QString& error);
    void handleCloudSyncTimeout();
    void finishCloudSyncSuccess(const DatabasePayload& syncedPayload,
                                int localSequence,
                                const std::map<std::string, int>& peerSequences,
                                const std::string& stateFingerprint,
                                const QString& message,
                                int expectedRevision,
                                int expectedGeneration,
                                int generation);
    void finishCloudSyncFailure(const QString& message, int generation);
    void finishCloudConnectionTest(bool reachable, const QString& message, int generation);
    void recomputeWeekCaches();
    void recomputeEntityCaches();
    void recomputeTasksAndRecordsCaches();
    void recomputeAllCaches();
    bool recomputeLiveClockCaches(bool force = true);
    void scheduleMinuteTimer();
    void recomputeAnalyticsCache();
    void rebuildNotificationsIfAttached();
    void updateTraySummary();
    void startOrStopFocusTimer();
    void handleFocusTimerTick();
    void rescheduleAutoSyncTimer();
    void setToast(const QString& message, bool isError = false);

    std::filesystem::path cloudSyncConfigPath() const;
    void loadCloudSyncConfig();
    void saveCloudSyncMetadataLocked() const;

    void setupMcpMailbox();
    static QString toLocalPath(const QString& localPathOrUrl);
    static QVariantMap timelineItemToVariant(const TimelineItem& item);
};

} // namespace classflow
