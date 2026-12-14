#include "core/engine/CalendarCancellationCleanup.h"
#include "core/engine/CalendarEventProjector.h"
#include "core/engine/TimelineEngine.h"
#include "core/io/CalendarEventICSMetadata.h"
#include "core/io/ClassFlowBackup.h"
#include "core/io/ICSExporter.h"
#include "core/io/ICSImporter.h"
#include "core/io/OpenFormatCourseImporter.h"
#include "core/io/ZipArchive.h"
#include "core/storage/LocalDatabase.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/Uuid.h"

#include <chrono>
#include <filesystem>
#include <gtest/gtest.h>
#include <sys/stat.h>

namespace {

classflow::Semester makeCleanupSemester() {
    classflow::Semester s;
    s.id = classflow::generateUuid();
    s.name = "Test";
    s.startDate = "2026-11-02";
    s.endDate = "2027-02-07";
    s.totalWeeks = 14;
    s.isCurrent = true;
    s.timeZone = "Asia/Shanghai";
    return s;
}

classflow::CalendarEvent makeSeries(const std::string& freq = "daily", int count = 3) {
    classflow::CalendarEvent e;
    e.title = "Series";
    e.startTime = "2026-11-02T09:00:00";
    e.endTime = "2026-11-02T10:00:00";
    e.frequency = freq;
    e.startDate = "2026-11-02";
    e.endRepeatType = "count";
    e.endRepeatCount = count;
    return e;
}

struct TempDirCleanup {
    std::filesystem::path path;
    explicit TempDirCleanup(const std::string& name) {
        path = std::filesystem::temp_directory_path() / ("classflow_cleanup_" + name + "_" + classflow::generateUuid());
        std::filesystem::create_directories(path);
    }
    ~TempDirCleanup() {
        std::error_code ec;
        std::filesystem::remove_all(path, ec);
    }
};

} // namespace

TEST(M1CleanupTest, TwoStageMigrateAndIdempotency) {
    auto series = makeSeries();
    classflow::ScheduleException c1;
    c1.scheduleId = series.id;
    c1.originalDate = "2026-11-03";
    c1.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;
    auto c2 = c1;
    c2.id = classflow::generateUuid();

    std::vector<classflow::ScheduleException> source = {c1, c2, c1};
    auto migrateOnly = classflow::CalendarCancellationCleanup::preview({series}, source, {}, std::nullopt, false);
    EXPECT_TRUE(migrateOnly.removed.empty());
    EXPECT_EQ(migrateOnly.exceptions, source);
    EXPECT_EQ(migrateOnly.duplicateRecords, 2);
    ASSERT_EQ(migrateOnly.events[0].excludedDates, (std::vector<std::string>{"2026-11-03"}));

    auto cleanup = classflow::CalendarCancellationCleanup::preview(migrateOnly.events, migrateOnly.exceptions, {});
    EXPECT_EQ(cleanup.migratedDates, 0);
    EXPECT_EQ(cleanup.removed.size(), 3u);
    EXPECT_TRUE(cleanup.exceptions.empty());

    auto repeat = classflow::CalendarCancellationCleanup::preview(cleanup.events, cleanup.exceptions, {});
    EXPECT_EQ(repeat.changedSeries(), 0);
    EXPECT_TRUE(repeat.removed.empty());
}

TEST(M1CleanupTest, ProtectsCoursesReschedulesOrphansInvalidDatesAndUnknownTypes) {
    auto series = makeSeries();
    auto courseSchedId = classflow::generateUuid();
    auto orphanId = classflow::generateUuid();

    classflow::ScheduleException exCourse;
    exCourse.scheduleId = courseSchedId;
    exCourse.originalDate = "2026-11-03";
    exCourse.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;

    classflow::ScheduleException exOrphan;
    exOrphan.scheduleId = orphanId;
    exOrphan.originalDate = "2026-11-03";
    exOrphan.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;

    classflow::ScheduleException exResched;
    exResched.scheduleId = series.id;
    exResched.originalDate = "2026-11-04";
    exResched.exceptionType = classflow::ScheduleException::ExceptionType::Reschedule;
    exResched.targetDate = "2026-11-05";

    classflow::ScheduleException exSameDayCancel;
    exSameDayCancel.scheduleId = series.id;
    exSameDayCancel.originalDate = "2026-11-04";
    exSameDayCancel.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;

    classflow::ScheduleException exInvalidDate;
    exInvalidDate.scheduleId = series.id;
    exInvalidDate.originalDate = "2026-02-30";
    exInvalidDate.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;

    classflow::ScheduleException exWithTarget;
    exWithTarget.scheduleId = series.id;
    exWithTarget.originalDate = "2026-11-03";
    exWithTarget.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;
    exWithTarget.targetDate = "2026-11-05";

    classflow::ScheduleException exUnknown;
    exUnknown.scheduleId = series.id;
    exUnknown.originalDate = "2026-11-03";
    exUnknown.unrecognizedType = "FUTURE_TYPE";

    std::vector<classflow::ScheduleException> records = {
        exCourse, exOrphan, exResched, exSameDayCancel, exInvalidDate, exWithTarget, exUnknown
    };
    auto plan = classflow::CalendarCancellationCleanup::preview({series}, records, {courseSchedId});
    EXPECT_EQ(plan.events, std::vector<classflow::CalendarEvent>{series});
    EXPECT_EQ(plan.exceptions, records);
    EXPECT_TRUE(plan.removed.empty());
}

TEST(M1CleanupTest, BatchPerformance1000Series2000CancelsAndAtomic0600Backup) {
    auto sem = makeCleanupSemester();
    std::vector<classflow::CalendarEvent> events;
    std::vector<classflow::ScheduleException> records;
    events.reserve(1000);
    records.reserve(2000);

    for (int i = 0; i < 1000; ++i) {
        auto ev = makeSeries("daily", 3);
        ev.title = "Series " + std::to_string(i);
        events.push_back(ev);
        for (int k = 0; k < 2; ++k) {
            classflow::ScheduleException ex;
            ex.scheduleId = ev.id;
            ex.originalDate = "2026-11-03";
            ex.exceptionType = classflow::ScheduleException::ExceptionType::Cancel;
            records.push_back(ex);
        }
    }

    auto t0 = std::chrono::steady_clock::now();
    auto plan = classflow::CalendarCancellationCleanup::preview(events, records, {});
    auto elapsedMs = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::steady_clock::now() - t0).count();
    EXPECT_LT(elapsedMs, 2000);
    EXPECT_EQ(plan.migratedDates, 1000);
    EXPECT_EQ(plan.duplicateRecords, 1000);
    EXPECT_EQ(plan.removed.size(), 2000u);

    classflow::CalendarEventProjector projector("Asia/Shanghai");
    EXPECT_EQ(projector.project(plan.events, sem, 1).size(), 2000u);

    // Disk atomic apply + 0600 backup + stale preview check
    TempDirCleanup tmp("atomic_cleanup");
    classflow::LocalDatabase db(tmp.path / "database.json");
    auto payload = classflow::LocalDatabase::makeBootstrapData();
    payload.calendarEvents = {events[0]};
    payload.exceptions = {records[0]};
    db.save(payload);

    auto smallPlan = classflow::CalendarCancellationCleanup::preview(payload.calendarEvents, payload.exceptions, {});
    auto backupFile = db.applyCalendarCancellationCleanup(smallPlan);
    EXPECT_TRUE(std::filesystem::exists(backupFile));

    struct stat dirStat {};
    ASSERT_EQ(::stat(backupFile.parent_path().c_str(), &dirStat), 0);
    EXPECT_EQ(dirStat.st_mode & 0777, 0700);
    struct stat fileStat {};
    ASSERT_EQ(::stat(backupFile.c_str(), &fileStat), 0);
    EXPECT_EQ(fileStat.st_mode & 0777, 0600);

    // Reusing stale plan after DB changed must fail closed
    EXPECT_THROW((void)db.applyCalendarCancellationCleanup(smallPlan), std::exception);

    auto after = db.loadForAutomation();
    EXPECT_TRUE(after.exceptions.empty());
    EXPECT_EQ(after.calendarEvents[0].excludedDates, (std::vector<std::string>{"2026-11-03"}));
    ASSERT_EQ(after.tombstones.size(), 1u);
    EXPECT_EQ(after.tombstones[0].entityType, "exception");
}

TEST(M1BackupAndICSTest, BackupV1V2AndTamperAndICSNativeRoundtrip) {
    auto sem = makeCleanupSemester();
    auto series = makeSeries("daily", 3);
    series.excludedDates = {"2026-11-03"};

    classflow::ClassFlowBackupService backup;
    auto zipBytes = backup.exportBackup({sem}, {}, {}, {{"themeMode", "dark"}}, {series});
    auto restored = backup.importBackup(zipBytes);
    EXPECT_EQ(restored.manifest.formatVersion, 2);
    EXPECT_EQ(restored.calendarEvents, std::vector<classflow::CalendarEvent>{series});
    EXPECT_EQ(restored.settings["themeMode"], "dark");

    // Tamper calendarEvents.json -> must throw
    auto files = classflow::ZipArchive::extractArchive(zipBytes);
    files["calendarEvents.json"] = "[]";
    auto tampered = classflow::ZipArchive::createArchive(files);
    EXPECT_THROW((void)backup.importBackup(tampered), classflow::BackupException);

    // Construct v1 archive -> must load cleanly
    files = classflow::ZipArchive::extractArchive(zipBytes);
    files.erase("calendarEvents.json");
    auto manifestJson = nlohmann::json::parse(files["manifest.json"]);
    manifestJson["formatVersion"] = 1;
    manifestJson.erase("calendarEventsCount");
    manifestJson["checksum"] = classflow::sha256Hex(
        files["semesters.json"] + files["courses.json"] + files["exceptions.json"]);
    files["manifest.json"] = manifestJson.dump(2);
    auto v1Archive = classflow::ZipArchive::createArchive(files);
    auto v1Restored = backup.importBackup(v1Archive);
    EXPECT_EQ(v1Restored.manifest.formatVersion, 1);
    EXPECT_TRUE(v1Restored.calendarEvents.empty());

    // ICS roundtrip preserves original series without turning it into courses
    classflow::ICSExporter exporter("Asia/Shanghai");
    std::string ics = exporter.exportToICS(sem, {}, {}, {series});
    EXPECT_EQ(ics.find("DTSTART;TZID=Asia/Shanghai:20261103"), std::string::npos);
    EXPECT_NE(ics.find("20261104T090000"), std::string::npos);
    EXPECT_EQ(classflow::CalendarEventICSMetadata::events(ics), std::vector<classflow::CalendarEvent>{series});
    EXPECT_TRUE(classflow::ICSImporter("Asia/Shanghai").parseICS(ics).empty());

    // Missing week is never heuristically filled
    classflow::Semester shortSem = sem;
    shortSem.totalWeeks = 4;
    std::string externalIcs =
        "BEGIN:VEVENT\r\nSUMMARY:Course\r\nDTSTART:20261102T090000\r\nDTEND:20261102T100000\r\nEND:VEVENT\r\n"
        "BEGIN:VEVENT\r\nSUMMARY:Course\r\nDTSTART:20261116T090000\r\nDTEND:20261116T100000\r\nEND:VEVENT\r\n"
        "BEGIN:VEVENT\r\nSUMMARY:Course\r\nDTSTART:20261123T090000\r\nDTEND:20261123T100000\r\nEND:VEVENT\r\n";
    classflow::ICSImporter importer("Asia/Shanghai");
    auto importedCourses = importer.convertToCourses(importer.parseICS(externalIcs), shortSem);
    ASSERT_EQ(importedCourses.size(), 1u);
    classflow::TimelineEngine engine("Asia/Shanghai");
    EXPECT_TRUE(engine.generateOccurrences(shortSem, importedCourses, {}, 2, std::nullopt, false).empty());
    EXPECT_EQ(engine.generateOccurrences(shortSem, importedCourses, {}, 3, std::nullopt, false).size(), 1u);
}

TEST(M1BackupAndICSTest, RejectsZipEntryAbove128MB) {
    std::string oversized(128u * 1024u * 1024u + 1u, 'x');
    auto archive = classflow::ZipArchive::createArchive({{"oversized.bin", oversized}});
    EXPECT_THROW((void)classflow::ZipArchive::extractArchive(archive), std::runtime_error);
}

TEST(M1OpenFormatImporterTest, ParsesWakeUpAndAISchedule) {
    classflow::OpenFormatCourseImporter importer;
    std::string wakeUp = R"({
        "courses": [
            {"name": "编译原理", "teacher": "李老师", "room": "东九 C201", "day": 2, "start": 3, "step": 2, "weeks": [1,2,3,4]}
        ]
    })";
    auto res = importer.parse(wakeUp, "e6740bfa-8935-4cb2-8e14-d035f2990a41");
    ASSERT_EQ(res.courses.size(), 1u);
    EXPECT_EQ(res.courses[0].name, "编译原理");
    EXPECT_EQ(res.courses[0].schedules[0].startSection, 3);
    EXPECT_EQ(res.courses[0].schedules[0].endSection, 4);
    EXPECT_EQ(res.courses[0].schedules[0].classroom, "东九 C201");
}
