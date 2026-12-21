#include "core/io/ClassFlowBackup.h"
#include "core/models/CalendarEvent.h"
#include "core/models/Course.h"
#include "core/models/DatabasePayload.h"
#include "core/models/ScheduleException.h"
#include "core/models/Semester.h"
#include "core/models/SyncModels.h"
#include "core/storage/LocalDatabase.h"

#include <filesystem>
#include <fstream>
#include <gtest/gtest.h>
#include <nlohmann/json.hpp>
#include <sstream>
#include <sys/stat.h>

namespace {

std::string readFixture(const std::string& filename) {
    std::filesystem::path p = std::filesystem::path(CLASSFLOW_FIXTURES_DIR) / filename;
    std::ifstream ifs(p, std::ios::binary);
    EXPECT_TRUE(ifs.is_open()) << "Failed to open fixture: " << p;
    std::ostringstream oss;
    oss << ifs.rdbuf();
    return oss.str();
}

struct TempDir {
    std::filesystem::path path;
    explicit TempDir(const std::string& name) {
        path = std::filesystem::temp_directory_path() / ("classflow_test_" + name + "_" + classflow::generateUuid());
        std::filesystem::create_directories(path);
    }
    ~TempDir() {
        std::error_code ec;
        std::filesystem::remove_all(path, ec);
    }
};

} // namespace

TEST(M1FixturesTest, DeserializesAllSixGoldenFixtures) {
    // 1. sample_semester.json
    auto sem = nlohmann::json::parse(readFixture("sample_semester.json")).get<classflow::Semester>();
    EXPECT_EQ(sem.id, "e6740bfa-8935-4cb2-8e14-d035f2990a41");
    EXPECT_EQ(sem.totalWeeks, 20);
    EXPECT_EQ(sem.sections.size(), 12u);
    EXPECT_TRUE(sem.isCurrent);

    // 2. sample_course.json
    auto course = nlohmann::json::parse(readFixture("sample_course.json")).get<classflow::Course>();
    EXPECT_EQ(course.name, "高等数学 (上)");
    EXPECT_EQ(course.schedules.size(), 2u);
    EXPECT_EQ(course.schedules[0].weekPattern.type, classflow::WeekPattern::Type::All);

    // 3. sample_exception.json
    auto ex = nlohmann::json::parse(readFixture("sample_exception.json")).get<classflow::ScheduleException>();
    EXPECT_EQ(ex.exceptionType, classflow::ScheduleException::ExceptionType::Reschedule);
    EXPECT_EQ(ex.targetDayOfWeek, 6);
    EXPECT_EQ(ex.targetStartSection, 5);

    // 4. sample_backup.classflow.json
    auto pkg = nlohmann::json::parse(readFixture("sample_backup.classflow.json")).get<classflow::ClassFlowPackage>();
    EXPECT_EQ(pkg.manifest.formatVersion, 1);
    EXPECT_EQ(pkg.semesters.size(), 1u);
    EXPECT_EQ(pkg.courses.size(), 1u);
    EXPECT_EQ(pkg.exceptions.size(), 1u);

    // 5. sample_calendar_exclusions.json
    auto ev = nlohmann::json::parse(readFixture("sample_calendar_exclusions.json")).get<classflow::CalendarEvent>();
    ASSERT_EQ(ev.excludedDates.size(), 1u);
    EXPECT_EQ(ev.excludedDates[0], "2026-11-03");
    EXPECT_EQ(ev.frequency, "daily");
    EXPECT_EQ(ev.endRepeatCount, 3);

    // 6. sample_device_manifest.json
    auto dm = nlohmann::json::parse(readFixture("sample_device_manifest.json")).get<classflow::DeviceSyncManifest>();
    EXPECT_EQ(dm.deviceId, "dev_mac_7a9f4ce1");
    EXPECT_EQ(dm.latestSequence, 42);
    EXPECT_FALSE(dm.snapshotFile.has_value());
}

TEST(M1DatabaseTest, AtomicSaveAndRoundtripAll16Fields) {
    TempDir tmp("db16");
    classflow::LocalDatabase db(tmp.path / "database.json");

    auto payload = classflow::LocalDatabase::makeBootstrapData();
    classflow::PomodoroTask task;
    task.title = "Review linear algebra";
    task.totalFocusMinutes = 75;
    payload.pomodoroTasks.push_back(task);

    classflow::PomodoroRecord rec;
    rec.taskTitle = "Review linear algebra";
    rec.durationMinutes = 25;
    payload.pomodoroRecords.push_back(rec);

    classflow::CalendarEvent ev;
    ev.title = "Seminar";
    ev.startTime = "2026-09-10T14:00:00";
    ev.endTime = "2026-09-10T15:00:00";
    ev.excludedDates = {"2026-09-17", "2026-09-10", "2026-09-17"};
    ev.normalizeExcludedDates();
    payload.calendarEvents.push_back(ev);

    payload.tombstones.push_back({"id-1", "course", 123456789});
    payload.syncDeviceId = "dev_cachy_1";
    payload.syncSequence = 7;
    payload.syncPeerSequences = std::map<std::string, int>{{"peer_1", 3}};
    payload.focusSession = classflow::FocusSession{};
    payload.focusSession->title = "Deep Work";
    payload.calendarImportReceipts = std::map<std::string, classflow::CalendarImportReceipt>{
        {"batch_1", {"deadbeef", "{}"}}
    };

    db.save(payload);
    auto loaded = db.loadForAutomation();
    EXPECT_EQ(loaded.semesters.size(), 1u);
    EXPECT_EQ(loaded.timetableProfiles.size(), 2u);
    EXPECT_EQ(loaded.pomodoroTasks.size(), 1u);
    EXPECT_EQ(loaded.pomodoroTasks[0].totalFocusMinutes, 75);
    EXPECT_EQ(loaded.pomodoroRecords.size(), 1u);
    ASSERT_EQ(loaded.calendarEvents.size(), 1u);
    EXPECT_EQ(loaded.calendarEvents[0].excludedDates, (std::vector<std::string>{"2026-09-10", "2026-09-17"}));
    EXPECT_EQ(loaded.syncDeviceId, "dev_cachy_1");
    EXPECT_EQ(loaded.syncSequence, 7);
    ASSERT_TRUE(loaded.syncPeerSequences.has_value());
    EXPECT_EQ((*loaded.syncPeerSequences)["peer_1"], 3);
    ASSERT_TRUE(loaded.focusSession.has_value());
    EXPECT_EQ(loaded.focusSession->title, "Deep Work");
    ASSERT_TRUE(loaded.calendarImportReceipts.has_value());
    EXPECT_EQ((*loaded.calendarImportReceipts)["batch_1"].digest, "deadbeef");
}

TEST(M1DatabaseTest, FailClosedOnCorruptedJsonForAutomation) {
    TempDir tmp("corrupt");
    auto dbPath = tmp.path / "database.json";
    {
        std::ofstream ofs(dbPath);
        ofs << "{ not valid json !!!";
    }
    classflow::LocalDatabase db(dbPath);
    EXPECT_THROW((void)db.loadForAutomation(), std::exception);
    EXPECT_THROW(db.validateForAutomation(), std::exception);
    // Interactive load falls back gracefully and preserves the corrupted file.
    auto fallback = db.load();
    EXPECT_FALSE(fallback.semesters.empty());
    bool foundBackup = false;
    for (const auto& entry : std::filesystem::directory_iterator(tmp.path)) {
        if (entry.path().filename().string().rfind("database.corrupted.", 0) == 0) {
            foundBackup = true;
            std::ifstream backup(entry.path());
            std::stringstream buffer;
            buffer << backup.rdbuf();
            EXPECT_NE(buffer.str().find("not valid json"), std::string::npos);
        }
    }
    EXPECT_TRUE(foundBackup);
}

TEST(M1DatabaseTest, LegacyCompletedMinutesAndUnknownExceptionTypePreserved) {
    auto taskJson = nlohmann::json::parse(R"({
        "id": "11111111-1111-4111-8111-111111111111",
        "title": "Legacy Task",
        "completedMinutes": 45
    })");
    auto task = taskJson.get<classflow::PomodoroTask>();
    EXPECT_EQ(task.totalFocusMinutes, 45);

    auto exJson = nlohmann::json::parse(R"({
        "id": "22222222-2222-4222-8222-222222222222",
        "scheduleId": "33333333-3333-4333-8333-333333333333",
        "originalDate": "2026-11-03",
        "type": "FUTURE_TYPE"
    })");
    auto ex = exJson.get<classflow::ScheduleException>();
    EXPECT_EQ(ex.unrecognizedType, "FUTURE_TYPE");
    nlohmann::json reencoded = ex;
    EXPECT_EQ(reencoded.get<classflow::ScheduleException>(), ex);
}

TEST(M1SettingsTest, CalendarReminderNullRoundTripsAndNewNotificationDefaults) {
    classflow::AppSettings settings;
    settings.calendarReminderMinutes = std::nullopt;
    settings.notificationSoundName = "Purr";
    settings.enableClassStartAlert = false;
    settings.enableFloatingReminderHUD = false;
    settings.preferredFocusMinutes = 45;
    nlohmann::json j = settings;
    ASSERT_TRUE(j.contains("calendarReminderMinutes"));
    EXPECT_TRUE(j["calendarReminderMinutes"].is_null());
    auto restored = j.get<classflow::AppSettings>();
    EXPECT_FALSE(restored.calendarReminderMinutes.has_value());
    EXPECT_EQ(restored.notificationSoundName, "Purr");
    EXPECT_FALSE(restored.enableClassStartAlert);
    EXPECT_FALSE(restored.enableFloatingReminderHUD);
    EXPECT_EQ(restored.preferredFocusMinutes, 45);
}

TEST(M1SettingsTest, WidgetDisplaySettingsSplitAcrossLargeAndExtraLarge) {
    // Legacy payloads only stored the shared Large settings; XL inherits them.
    auto legacy = nlohmann::json::parse(R"({
        "widgetWeekDisplayMode": "smart",
        "widgetWeekTimeRangeMode": "fullDay"
    })");
    auto inherited = legacy.get<classflow::AppSettings>();
    EXPECT_EQ(inherited.widgetWeekDisplayMode, "smart");
    EXPECT_EQ(inherited.widgetWeekTimeRangeMode, "fullDay");
    EXPECT_EQ(inherited.widgetExtraLargeDisplayMode, "smart");
    EXPECT_EQ(inherited.widgetExtraLargeTimeRangeMode, "fullDay");

    classflow::AppSettings settings;
    settings.widgetWeekDisplayMode = "focusedGrid";
    settings.widgetWeekTimeRangeMode = "auto";
    settings.widgetExtraLargeDisplayMode = "coursesOnly";
    settings.widgetExtraLargeTimeRangeMode = "fullDay";
    nlohmann::json j = settings;
    auto restored = j.get<classflow::AppSettings>();
    EXPECT_EQ(restored.widgetWeekDisplayMode, "focusedGrid");
    EXPECT_EQ(restored.widgetWeekTimeRangeMode, "auto");
    EXPECT_EQ(restored.widgetExtraLargeDisplayMode, "coursesOnly");
    EXPECT_EQ(restored.widgetExtraLargeTimeRangeMode, "fullDay");

    auto invalid = nlohmann::json::parse(R"({
        "widgetWeekDisplayMode": "bogus",
        "widgetExtraLargeDisplayMode": "bogus",
        "widgetExtraLargeTimeRangeMode": "night"
    })");
    auto normalized = invalid.get<classflow::AppSettings>();
    EXPECT_EQ(normalized.widgetWeekDisplayMode, "focusedGrid");
    EXPECT_EQ(normalized.widgetExtraLargeDisplayMode, "focusedGrid");
    EXPECT_EQ(normalized.widgetExtraLargeTimeRangeMode, "auto");
}

TEST(M1ModelTest, WeekPatternSanitizesCustomWeeksAndCanonicalizesRanges) {
    auto cleaned = classflow::WeekPattern::custom({0, -2, 3, 1, 3, 2});
    ASSERT_TRUE(cleaned.customWeeks.has_value());
    EXPECT_EQ(*cleaned.customWeeks, (std::vector<int>{1, 2, 3}));
    EXPECT_EQ(cleaned.startWeek, 1);
    EXPECT_EQ(cleaned.endWeek, 3);

    auto all = classflow::WeekPattern::canonicalized({1, 2, 3, 4});
    EXPECT_EQ(all.type, classflow::WeekPattern::Type::All);
    EXPECT_EQ(all.startWeek, 1);
    EXPECT_EQ(all.endWeek, 4);

    auto odd = classflow::WeekPattern::canonicalized({1, 3, 5, 7});
    EXPECT_EQ(odd.type, classflow::WeekPattern::Type::Odd);
    EXPECT_EQ(odd.startWeek, 1);
    EXPECT_EQ(odd.endWeek, 7);

    auto even = classflow::WeekPattern::canonicalized({2, 4, 6});
    EXPECT_EQ(even.type, classflow::WeekPattern::Type::Even);
    EXPECT_EQ(even.startWeek, 2);
    EXPECT_EQ(even.endWeek, 6);

    auto single = classflow::WeekPattern::canonicalized({5});
    EXPECT_EQ(single.type, classflow::WeekPattern::Type::Custom);
    EXPECT_EQ(*single.customWeeks, (std::vector<int>{5}));

    auto mixed = classflow::WeekPattern::canonicalized({1, 3, 6});
    EXPECT_EQ(mixed.type, classflow::WeekPattern::Type::Custom);
    EXPECT_EQ(*mixed.customWeeks, (std::vector<int>{1, 3, 6}));

    EXPECT_TRUE(classflow::WeekPattern::canonicalized({}).expandedWeeks().empty());
    EXPECT_EQ(classflow::WeekPattern::range(1, 8, classflow::WeekPattern::Type::Odd).expandedWeeks(60).size(), 4u);
}

TEST(M1ModelTest, PomodoroTaskUpdatedAtRoundTripsAndLegacyCompletedMinutesCompatibility) {
    auto legacy = nlohmann::json::parse(R"({
        "id": "11111111-1111-4111-8111-111111111111",
        "title": "兼容测试",
        "completedMinutes": 40,
        "updatedAt": "2026-10-19T08:30:00Z"
    })");
    auto decoded = legacy.get<classflow::PomodoroTask>();
    EXPECT_EQ(decoded.totalFocusMinutes, 40);
    EXPECT_TRUE(decoded.updatedAt.has_value());
    EXPECT_EQ(classflow::formatIsoTimestampUtc(*decoded.updatedAt), "2026-10-19T08:30:00Z");

    auto encoded = nlohmann::json(decoded);
    EXPECT_EQ(encoded.at("completedMinutes").get<int>(), 40);
    EXPECT_TRUE(encoded.contains("updatedAt"));

    classflow::PomodoroTask noTimestamp;
    noTimestamp.title = "无更新时间";
    auto nilEncoded = nlohmann::json(noTimestamp);
    EXPECT_FALSE(nilEncoded.contains("updatedAt"));
}

TEST(M1ModelTest, FocusSessionPausedElapsedDoesNotDoubleCount) {
    using Clock = std::chrono::system_clock;
    const auto start = Clock::time_point{std::chrono::seconds(1760000000)};
    classflow::FocusSession session;
    session.startedAt = start;
    session.accumulatedSeconds = 10;
    session.pausedAt = start + std::chrono::seconds(30);
    EXPECT_EQ(session.elapsedSeconds(start + std::chrono::seconds(100)), 40);
}
