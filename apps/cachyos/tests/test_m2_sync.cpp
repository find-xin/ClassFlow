#include "core/sync/LocalSyncRebase.h"
#include "core/sync/MockStorageProvider.h"
#include "core/sync/S3SignatureV4.h"
#include "core/sync/S3StorageProvider.h"
#include "core/sync/SyncEngine.h"
#include "core/sync/WebDAVStorageProvider.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <gtest/gtest.h>

TEST(M2S3SigV4Test, MatchesOfficialAwsTestVectorAndEndpointStyles) {
    // Official AWS SigV4 GET test vector (2013-05-24T00:00:00Z, us-east-1, s3, UNSIGNED-PAYLOAD-style empty body)
    classflow::S3SignatureV4 signer(
        "AKIAIOSFODNN7EXAMPLE",
        "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
        "us-east-1",
        "s3");
    auto tp = classflow::parseIsoTimestamp("2013-05-24T00:00:00Z");
    ASSERT_TRUE(tp.has_value());

    auto res = signer.signRequest(
        "GET",
        "https://examplebucket.s3.amazonaws.com/test.txt",
        {{"host", "examplebucket.s3.amazonaws.com"}, {"Range", "bytes=0-9"}},
        "",
        *tp);
    EXPECT_EQ(res.dateHeader, "20130524T000000Z");
    EXPECT_EQ(res.payloadHashHeader, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
    EXPECT_EQ(res.signatureHex, "f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41");

    // Path-style vs Virtual-host-style URL generation
    classflow::S3StorageProvider pathStyle({
        .endpoint = "s3.cn-south-1.qiniucs.com/",
        .region = "cn-south-1",
        .bucket = "classflow-sync",
        .accessKey = "ak",
        .secretKey = "sk",
        .pathPrefix = "/sync-data",
        .usePathStyle = true,
    });
    EXPECT_EQ(pathStyle.makeObjectUrl("sync-data/a.json"),
              "https://s3.cn-south-1.qiniucs.com/classflow-sync/sync-data/a.json");

    classflow::S3StorageProvider vhostStyle({
        .endpoint = "https://s3.us-east-1.amazonaws.com",
        .region = "us-east-1",
        .bucket = "my-bucket",
        .accessKey = "ak",
        .secretKey = "sk",
        .pathPrefix = "classflow-sync/",
        .usePathStyle = false,
    });
    EXPECT_EQ(vhostStyle.makeObjectUrl("classflow-sync/a.json"),
              "https://my-bucket.s3.us-east-1.amazonaws.com/classflow-sync/a.json");

    const std::string s3Xml = R"(<?xml version="1.0" encoding="UTF-8"?>
<ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
  <Name>my-bucket</Name>
  <Contents>
    <Key>classflow-sync/devices/dev1/device_manifest.json</Key>
    <Size>256</Size>
    <ETag>"abc123"</ETag>
  </Contents>
</ListBucketResult>)";
    auto items = classflow::S3StorageProvider::parseListBucketXml(s3Xml);
    ASSERT_EQ(items.size(), 1u);
    EXPECT_EQ(items[0].key, "classflow-sync/devices/dev1/device_manifest.json");
    EXPECT_EQ(items[0].size, 256);
    EXPECT_EQ(items[0].etag, "\"abc123\"");
}

TEST(M2WebDAVTest, ValidatesConfigAndParsesPropfindXml) {
    classflow::WebDAVStorageProvider invalid({"ftp://bad.example.com", "u", "p"});
    EXPECT_FALSE(invalid.validateConfiguration().isValid);

    classflow::WebDAVStorageProvider valid({"https://dav.jianguoyun.com/dav/", "u@test.com", "app-pass"});
    EXPECT_TRUE(valid.validateConfiguration().isValid);

    const std::string propfindXml = R"(<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response>
    <D:href>/dav/ClassFlow/</D:href>
    <D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/ClassFlow/manifest.json</D:href>
    <D:propstat>
      <D:prop>
        <D:getcontentlength>1280</D:getcontentlength>
        <D:getlastmodified>Wed, 14 Oct 2026 12:00:00 GMT</D:getlastmodified>
        <D:getetag>"abcd1234"</D:getetag>
      </D:prop>
    </D:propstat>
  </D:response>
</D:multistatus>)";
    auto objects = classflow::WebDAVStorageProvider::parseWebDAVPropfindXml(propfindXml);
    ASSERT_EQ(objects.size(), 1u);
    EXPECT_EQ(objects[0].key, "/dav/ClassFlow/manifest.json");
    EXPECT_EQ(objects[0].size, 1280);
    EXPECT_EQ(objects[0].etag, "\"abcd1234\"");
}

TEST(M2SyncEngineTest, MultiDeviceBidirectionalSyncAndAndroidAliases) {
    classflow::MockStorageProvider storage;
    classflow::SyncEngine engineA("dev_cachy_01", "CachyOS Desktop");
    classflow::SyncEngine engineB("dev_droid_02", "Xiaomi 15");

    std::vector<classflow::Course> coursesA;
    std::vector<classflow::ScheduleException> exA;
    std::vector<classflow::Course> coursesB;
    std::vector<classflow::ScheduleException> exB;

    classflow::Course c1;
    c1.semesterId = classflow::generateUuid();
    c1.name = "高等数学";
    coursesA.push_back(c1);
    engineA.recordOperation("INSERT", "course", c1.id, nlohmann::json(c1).dump());

    classflow::Course c2;
    c2.semesterId = classflow::generateUuid();
    c2.name = "大学物理";
    coursesB.push_back(c2);
    engineB.recordOperation("INSERT", "course", c2.id, nlohmann::json(c2).dump());

    auto sumA1 = engineA.executeSync(storage, coursesA, exA);
    EXPECT_EQ(sumA1.uploadedOperationsCount, 1);
    EXPECT_EQ(sumA1.downloadedPeerOperationsCount, 0);

    auto sumB1 = engineB.executeSync(storage, coursesB, exB);
    EXPECT_EQ(sumB1.uploadedOperationsCount, 1);
    EXPECT_GE(sumB1.downloadedPeerOperationsCount, 1);
    EXPECT_EQ(coursesB.size(), 2u);

    auto sumA2 = engineA.executeSync(storage, coursesA, exA);
    EXPECT_GE(sumA2.downloadedPeerOperationsCount, 1);
    EXPECT_EQ(coursesA.size(), 2u);

    // Android snapshot alias ingestion (schedules / studyTasks / focusRecords / sem_main)
    const std::string androidSnap = R"({
      "deviceId": "android_test_dev",
      "sequence": 5,
      "semesters": [{
        "id": "sem_main",
        "name": "2026-2027 秋季学期",
        "startDate": "2026-09-01",
        "endDate": "2027-01-20",
        "totalWeeks": 16,
        "isCurrent": true
      }],
      "schedules": [{
        "id": "11111111-1111-4111-8111-111111111111",
        "semesterId": "sem_main",
        "title": "晨考",
        "startTime": "08:00",
        "endTime": "09:00",
        "isAllDay": false
      }],
      "studyTasks": [{
        "id": "22222222-2222-4222-8222-222222222222",
        "semesterId": "sem_main",
        "title": "复习高数",
        "completedMinutes": 20
      }],
      "focusRecords": [{
        "id": "33333333-3333-4333-8333-333333333333",
        "taskTitle": "复习高数",
        "durationMinutes": 25
      }]
    })";
    auto decoded = nlohmann::json::parse(androidSnap).get<classflow::DeviceSnapshot>();
    EXPECT_EQ(decoded.semesters.size(), 1u);
    EXPECT_EQ(decoded.calendarEvents.size(), 1u);
    EXPECT_EQ(decoded.calendarEvents[0].title, "晨考");
    EXPECT_EQ(decoded.pomodoroTasks.size(), 1u);
    EXPECT_EQ(decoded.pomodoroTasks[0].totalFocusMinutes, 20);
    EXPECT_EQ(decoded.pomodoroRecords.size(), 1u);
}

TEST(M2LocalSyncRebaseTest, ConcurrentFieldMergeAndExcludedDatesUnion) {
    classflow::CalendarEvent base;
    base.id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
    base.title = "Group Meeting";
    base.startTime = "2026-10-19T14:00:00";
    base.endTime = "2026-10-19T15:00:00";
    base.location = "Room A";
    base.excludedDates = {"2026-10-26"};

    // Local changes location and adds exclusion 2026-11-02 while offline
    classflow::CalendarEvent local = base;
    local.location = "Room B";
    local.excludedDates = {"2026-10-26", "2026-11-02"};

    // Remote concurrently changes title and adds exclusion 2026-11-09
    classflow::CalendarEvent remote = base;
    remote.title = "Weekly Group Meeting";
    remote.excludedDates = {"2026-10-26", "2026-11-09"};

    auto merged = classflow::LocalSyncRebase::merge<classflow::CalendarEvent>({base}, {local}, {remote});
    ASSERT_EQ(merged.size(), 1u);
    EXPECT_EQ(merged[0].title, "Weekly Group Meeting"); // remote independent field preserved
    EXPECT_EQ(merged[0].location, "Room B");             // local concurrent change wins
    EXPECT_EQ(merged[0].excludedDates,
              (std::vector<std::string>{"2026-10-26", "2026-11-02", "2026-11-09"}));
}

TEST(M2TombstoneTest, CaseInsensitiveTombstoneUuidRotationAndForcePull) {
    classflow::MockStorageProvider storage;
    classflow::SyncEngine engineA("dev_a", "A");
    classflow::SyncEngine engineB("dev_b", "B");

    classflow::Semester sem;
    sem.name = "Fall";
    sem.startDate = "2026-09-07";
    sem.endDate = "2027-01-24";

    classflow::Course course;
    course.semesterId = sem.id;
    course.name = "Networks";
    classflow::CourseSchedule s1;
    s1.courseId = course.id;
    s1.dayOfWeek = 1;
    s1.startSection = 1;
    s1.endSection = 2;
    classflow::CourseSchedule s2;
    s2.courseId = course.id;
    s2.dayOfWeek = 3;
    s2.startSection = 3;
    s2.endSection = 4;
    course.schedules = {s1, s2};

    classflow::CalendarEvent ev;
    ev.semesterId = sem.id;
    ev.title = "Standup";
    ev.startTime = "2026-09-07T09:00:00";
    ev.endTime = "2026-09-07T09:30:00";
    ev.frequency = "daily";
    ev.excludedDates = {"2026-09-08"};

    std::vector<classflow::Course> cA{course}, cB{course};
    std::vector<classflow::ScheduleException> exA, exB;
    std::vector<classflow::Semester> semA{sem}, semB{sem};
    std::vector<classflow::CalendarEvent> evA{ev}, evB{ev};
    std::vector<classflow::PomodoroTask> tA, tB;
    std::vector<classflow::PomodoroRecord> rA, rB;
    std::vector<classflow::TimetableProfile> pA, pB;
    std::vector<classflow::SyncTombstone> tombA, tombB;

    engineA.executeSync(storage, cA, exA, semA, evA, tA, rA, pA, tombA);
    engineB.executeSync(storage, cB, exB, semB, evB, tB, rB, pB, tombB);

    // Device A deletes schedule s1 (with uppercase UUID in tombstone) AND restores all excludedDates via UUID rotation
    cA[0].schedules.erase(cA[0].schedules.begin());
    tombA.push_back({classflow::toUpperAscii(s1.id), "courseSchedule"});

    std::string oldEvId = evA[0].id;
    evA[0].id = classflow::generateUuid();
    evA[0].excludedDates.clear();
    tombA.push_back({classflow::toUpperAscii(oldEvId), "calendarEvent"});

    engineA.executeSync(storage, cA, exA, semA, evA, tA, rA, pA, tombA);
    engineB.executeSync(storage, cB, exB, semB, evB, tB, rB, pB, tombB);

    // Verify s1 is gone on B and old excludedDates did not resurrect!
    ASSERT_EQ(cB.size(), 1u);
    ASSERT_EQ(cB[0].schedules.size(), 1u);
    EXPECT_EQ(cB[0].schedules[0].id, s2.id);
    ASSERT_EQ(evB.size(), 1u);
    EXPECT_EQ(evB[0].id, evA[0].id);
    EXPECT_TRUE(evB[0].excludedDates.empty());

    // Force Pull on B restores clean state from A
    std::vector<classflow::Course> cPull{course};
    std::vector<classflow::SyncTombstone> tombPull;
    engineB.executeForcePull(storage, cPull, exB, semB, evB, tB, rB, pB, tombPull);
    ASSERT_EQ(cPull.size(), 1u);
    ASSERT_EQ(cPull[0].schedules.size(), 1u);
    EXPECT_EQ(cPull[0].schedules[0].id, s2.id);
}
