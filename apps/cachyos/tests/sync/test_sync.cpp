#include "core/storage/LocalDatabase.h"
#include "core/sync/LocalSyncRebase.h"
#include "core/sync/MockStorageProvider.h"
#include "core/sync/S3SignatureV4.h"
#include "core/sync/S3StorageProvider.h"
#include "core/sync/SyncEngine.h"
#include "core/sync/WebDAVStorageProvider.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <arpa/inet.h>
#include <gtest/gtest.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

#include <atomic>
#include <cstring>
#include <map>
#include <mutex>
#include <set>
#include <sstream>
#include <thread>
#include <vector>

namespace {

/// Minimal strict WebDAV server on loopback used to exercise libcurl transport,
/// recursive MKCOL, pathPrefix handling and 409 retry behaviour end-to-end.
class LocalWebDavServer {
public:
    LocalWebDavServer() {
        listenFd_ = ::socket(AF_INET, SOCK_STREAM, 0);
        if (listenFd_ < 0) throw std::runtime_error("socket failed");
        int yes = 1;
        ::setsockopt(listenFd_, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
        sockaddr_in addr{};
        addr.sin_family = AF_INET;
        addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        addr.sin_port = 0;
        if (::bind(listenFd_, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0)
            throw std::runtime_error("bind failed");
        if (::listen(listenFd_, 16) != 0) throw std::runtime_error("listen failed");
        socklen_t len = sizeof(addr);
        if (::getsockname(listenFd_, reinterpret_cast<sockaddr*>(&addr), &len) != 0)
            throw std::runtime_error("getsockname failed");
        port_ = ntohs(addr.sin_port);
        // The WebDAV base URL already exists on a real server.
        dirs_.insert("/dav/");
        thread_ = std::thread([this] { serve(); });
    }

    ~LocalWebDavServer() {
        stop_.store(true);
        if (listenFd_ >= 0) ::shutdown(listenFd_, SHUT_RDWR);
        if (thread_.joinable()) thread_.join();
        if (listenFd_ >= 0) ::close(listenFd_);
    }

    int port() const { return port_; }
    std::string baseUrl() const { return "http://127.0.0.1:" + std::to_string(port_) + "/dav/"; }
    std::string expectedAuth() const {
        return "Basic " + classflow::base64Encode("tester:secret-pass");
    }

    std::vector<std::string> requests() const {
        std::lock_guard<std::mutex> lock(mutex_);
        return requests_;
    }

private:
    static std::string reason(int code) {
        switch (code) {
        case 200: return "OK";
        case 201: return "Created";
        case 204: return "No Content";
        case 207: return "Multi-Status";
        case 401: return "Unauthorized";
        case 404: return "Not Found";
        case 405: return "Method Not Allowed";
        case 409: return "Conflict";
        default: return "Error";
        }
    }

    static std::string parentOf(const std::string& path) {
        if (path.empty() || path.back() == '/') {
            auto pos = path.rfind('/', path.size() >= 2 ? path.size() - 2 : 0);
            return pos == std::string::npos ? std::string{} : path.substr(0, pos + 1);
        }
        auto pos = path.rfind('/');
        return pos == std::string::npos ? std::string{} : path.substr(0, pos + 1);
    }

    void serve() {
        while (!stop_.load()) {
            fd_set set;
            FD_ZERO(&set);
            FD_SET(listenFd_, &set);
            timeval tv{0, 50000};
            int ready = ::select(listenFd_ + 1, &set, nullptr, nullptr, &tv);
            if (ready <= 0) continue;
            int client = ::accept(listenFd_, nullptr, nullptr);
            if (client < 0) continue;
            handleClient(client);
            ::close(client);
        }
    }

    void handleClient(int fd) {
        std::string raw;
        char buf[4096];
        size_t headerEnd = std::string::npos;
        while ((headerEnd = raw.find("\r\n\r\n")) == std::string::npos) {
            ssize_t n = ::recv(fd, buf, sizeof(buf), 0);
            if (n <= 0) return;
            raw.append(buf, static_cast<size_t>(n));
            if (raw.size() > 1024 * 1024) return;
        }
        std::istringstream head(raw.substr(0, headerEnd));
        std::string requestLine;
        std::getline(head, requestLine);
        if (!requestLine.empty() && requestLine.back() == '\r') requestLine.pop_back();
        std::istringstream lineStream(requestLine);
        std::string method, target, version;
        lineStream >> method >> target >> version;
        auto qpos = target.find('?');
        if (qpos != std::string::npos) target.erase(qpos);

        std::map<std::string, std::string> headers;
        std::string headerLine;
        while (std::getline(head, headerLine)) {
            if (!headerLine.empty() && headerLine.back() == '\r') headerLine.pop_back();
            auto colon = headerLine.find(':');
            if (colon == std::string::npos) continue;
            std::string key = headerLine.substr(0, colon);
            for (auto& c : key) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
            std::string value = headerLine.substr(colon + 1);
            while (!value.empty() && (value.front() == ' ' || value.front() == '\t')) value.erase(value.begin());
            headers[key] = value;
        }
        if (headers.count("expect") && headers["expect"].find("100-continue") != std::string::npos) {
            const char* cont = "HTTP/1.1 100 Continue\r\n\r\n";
            (void)::send(fd, cont, std::strlen(cont), 0);
        }
        size_t contentLength = 0;
        if (auto it = headers.find("content-length"); it != headers.end())
            contentLength = static_cast<size_t>(std::stoull(it->second));
        std::string body = raw.substr(headerEnd + 4);
        while (body.size() < contentLength) {
            ssize_t n = ::recv(fd, buf, sizeof(buf), 0);
            if (n <= 0) break;
            body.append(buf, static_cast<size_t>(n));
        }

        int status = 404;
        std::string responseBody;
        std::map<std::string, std::string> extraHeaders;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            requests_.push_back(method + " " + target);
            if (headers["authorization"] != expectedAuth()) {
                status = 401;
            } else if (method == "MKCOL") {
                std::string dirPath = target;
                if (dirPath.empty() || dirPath.back() != '/') dirPath.push_back('/');
                if (dirs_.count(dirPath)) {
                    status = 405;
                } else if (!dirs_.count(parentOf(dirPath))) {
                    status = 409;
                } else {
                    dirs_.insert(dirPath);
                    status = 201;
                }
            } else if (method == "PUT") {
                if (!dirs_.count(parentOf(target))) {
                    status = 409;
                } else {
                    files_[target] = body;
                    status = 201;
                }
            } else if (method == "GET") {
                if (auto it = files_.find(target); it != files_.end()) {
                    status = 200;
                    responseBody = it->second;
                }
            } else if (method == "HEAD") {
                if (auto it = files_.find(target); it != files_.end()) {
                    status = 200;
                    extraHeaders["Content-Length"] = std::to_string(it->second.size());
                }
            } else if (method == "DELETE") {
                if (files_.erase(target) > 0) {
                    status = 204;
                } else if (dirs_.erase(target) > 0) {
                    status = 204;
                }
            } else if (method == "PROPFIND") {
                if (!dirs_.count(target)) {
                    status = 404;
                } else {
                    status = 207;
                    std::ostringstream xml;
                    xml << "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
                        << "<D:multistatus xmlns:D=\"DAV:\">";
                    xml << "<D:response><D:href>" << target
                        << "</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype>"
                        << "</D:prop></D:propstat></D:response>";
                    const std::string depth = headers["depth"];
                    if (depth != "0") {
                        for (const auto& [path, data] : files_) {
                            if (parentOf(path) != target) continue;
                            xml << "<D:response><D:href>" << path << "</D:href>"
                                << "<D:propstat><D:prop><D:resourcetype/>"
                                << "<D:getcontentlength>" << data.size() << "</D:getcontentlength>"
                                << "<D:getlastmodified>Mon, 14 Dec 2026 00:00:00 GMT</D:getlastmodified>"
                                << "<D:getetag>\"etag-" << data.size() << "\"</D:getetag>"
                                << "</D:prop></D:propstat></D:response>";
                        }
                    }
                    xml << "</D:multistatus>";
                    responseBody = xml.str();
                }
            }
        }
        std::ostringstream resp;
        resp << "HTTP/1.1 " << status << " " << reason(status) << "\r\n"
             << "Connection: close\r\n";
        if (!extraHeaders.count("Content-Length"))
            resp << "Content-Length: " << responseBody.size() << "\r\n";
        else
            resp << "Content-Length: " << extraHeaders["Content-Length"] << "\r\n";
        resp << "\r\n" << responseBody;
        const std::string out = resp.str();
        size_t offset = 0;
        while (offset < out.size()) {
            ssize_t n = ::send(fd, out.data() + offset, out.size() - offset, 0);
            if (n <= 0) break;
            offset += static_cast<size_t>(n);
        }
    }

    int listenFd_ = -1;
    int port_ = 0;
    std::atomic<bool> stop_{false};
    std::thread thread_;
    mutable std::mutex mutex_;
    std::set<std::string> dirs_;
    std::map<std::string, std::string> files_;
    std::vector<std::string> requests_;
};

} // namespace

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

TEST(M2WebDAVTest, SkipsCollectionVariantsAndTrailingSlashHrefs) {
    const std::string propfindXml = R"(<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:" xmlns:C="urn:custom">
  <D:response>
    <D:href>/dav/ClassFlow/empty/</D:href>
    <D:propstat><D:prop><D:resourcetype><D:collection></D:collection></D:resourcetype></D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/ClassFlow/prefixed-dir</D:href>
    <D:propstat><D:prop><D:resourcetype><C:collection xmlns:C="DAV:" /></D:resourcetype></D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/ClassFlow/file.json</D:href>
    <D:propstat><D:prop>
      <D:getcontentlength>42</D:getcontentlength>
    </D:prop></D:propstat>
  </D:response>
</D:multistatus>)";
    auto objects = classflow::WebDAVStorageProvider::parseWebDAVPropfindXml(propfindXml);
    ASSERT_EQ(objects.size(), 1u);
    EXPECT_EQ(objects[0].key, "/dav/ClassFlow/file.json");
    EXPECT_EQ(objects[0].size, 42);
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

TEST(M2SyncEngineTest, IdleSyncKeepsSequenceAndSnapshotStable) {
    classflow::MockStorageProvider storage;
    classflow::SyncEngine engine("dev_idle", "Idle Desk");

    classflow::Course course;
    course.semesterId = classflow::generateUuid();
    course.name = "高等数学";
    std::vector<classflow::Course> courses{course};
    std::vector<classflow::ScheduleException> exceptions;
    engine.recordOperation("INSERT", "course", course.id, nlohmann::json(course).dump());

    auto first = engine.executeSync(storage, courses, exceptions);
    ASSERT_EQ(first.uploadedOperationsCount, 1);
    EXPECT_TRUE(first.snapshotPublished);
    ASSERT_FALSE(engine.lastPublishedStateFingerprint().empty());
    const int sequence = engine.latestSequence();
    const std::string fingerprint = engine.lastPublishedStateFingerprint();
    const std::string snapshot =
        storage.readObject("devices/dev_idle/snapshots/snapshot.json");
    const std::string manifest =
        storage.readObject("devices/dev_idle/device_manifest.json");
    const size_t objectCount = storage.objectCount();

    // Same engine, no local edits: no sequence bump, no PUTs.
    auto second = engine.executeSync(storage, courses, exceptions);
    EXPECT_EQ(second.uploadedOperationsCount, 0);
    EXPECT_FALSE(second.snapshotPublished);
    EXPECT_EQ(engine.latestSequence(), sequence);
    EXPECT_EQ(engine.lastPublishedStateFingerprint(), fingerprint);
    EXPECT_EQ(storage.readObject("devices/dev_idle/snapshots/snapshot.json"), snapshot);
    EXPECT_EQ(storage.readObject("devices/dev_idle/device_manifest.json"), manifest);
    EXPECT_EQ(storage.objectCount(), objectCount);

    // New engine instance with the persisted fingerprint is equally idle.
    classflow::SyncEngine next("dev_idle", "Idle Desk", sequence, {}, fingerprint);
    auto third = next.executeSync(storage, courses, exceptions);
    EXPECT_FALSE(third.snapshotPublished);
    EXPECT_EQ(next.latestSequence(), sequence);
    EXPECT_EQ(storage.readObject("devices/dev_idle/device_manifest.json"), manifest);
    EXPECT_EQ(storage.objectCount(), objectCount);

    // Legacy direct mutation without recordOperation still publishes once.
    courses[0].name = "高等数学（改）";
    classflow::SyncEngine changed("dev_idle", "Idle Desk", sequence, {}, fingerprint);
    auto fourth = changed.executeSync(storage, courses, exceptions);
    EXPECT_TRUE(fourth.snapshotPublished);
    EXPECT_EQ(changed.latestSequence(), sequence + 1);
    EXPECT_NE(changed.lastPublishedStateFingerprint(), fingerprint);
    EXPECT_NE(storage.readObject("devices/dev_idle/device_manifest.json"), manifest);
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

TEST(M2ScheduleMergeTest, PreservesDisjointParityRoomsAndCustomTimes) {
    auto make = [](classflow::WeekPattern pattern, const std::string& room) {
        classflow::CourseSchedule s;
        s.dayOfWeek = 1;
        s.startSection = 1;
        s.endSection = 2;
        s.weekPattern = pattern;
        s.classroom = room;
        s.teacher = "Teacher";
        return s;
    };

    {
        auto odd = make(classflow::WeekPattern::odd(), "A101");
        auto even = make(classflow::WeekPattern::even(), "B202");
        auto merged = classflow::SyncEngine::consolidateSchedules({odd, even});
        ASSERT_EQ(merged.size(), 2u);
    }
    {
        auto odd = make(classflow::WeekPattern::odd(), "A101");
        auto even = make(classflow::WeekPattern::even(), "A101");
        auto merged = classflow::SyncEngine::consolidateSchedules({odd, even});
        ASSERT_EQ(merged.size(), 2u);
    }
    {
        auto first = make(classflow::WeekPattern::all(), "A101");
        auto second = make(classflow::WeekPattern::all(), "A101");
        auto merged = classflow::SyncEngine::consolidateSchedules({first, second});
        ASSERT_EQ(merged.size(), 1u);
        EXPECT_EQ(merged[0].weekPattern.type, classflow::WeekPattern::Type::Custom);
        EXPECT_FALSE(merged[0].weekPattern.customWeeks->empty());
    }
    {
        auto first = make(classflow::WeekPattern::all(), "A101");
        auto second = make(classflow::WeekPattern::all(), "A101");
        second.customStartTime = "09:00";
        auto merged = classflow::SyncEngine::consolidateSchedules({first, second});
        ASSERT_EQ(merged.size(), 2u);
    }
}

TEST(M2ScheduleMergeTest, PeerSnapshotKeepsOddEvenRoomSchedulesSeparate) {
    classflow::MockStorageProvider storage;
    classflow::SyncEngine engineA("dev_merge_a", "A");
    classflow::SyncEngine engineB("dev_merge_b", "B");

    classflow::Semester sem;
    sem.name = "Merge Test";
    sem.startDate = "2026-09-07";
    sem.endDate = "2027-01-24";

    classflow::Course course;
    course.id = "11111111-1111-4111-8111-111111111111";
    course.semesterId = sem.id;
    course.name = "Parity Course";
    classflow::CourseSchedule odd;
    odd.id = "22222222-2222-4222-8222-222222222222";
    odd.dayOfWeek = 1;
    odd.startSection = 1;
    odd.endSection = 2;
    odd.weekPattern = classflow::WeekPattern::odd();
    odd.classroom = "A101";
    classflow::CourseSchedule even = odd;
    even.id = "33333333-3333-4333-8333-333333333333";
    even.weekPattern = classflow::WeekPattern::even();
    even.classroom = "B202";
    course.schedules = {odd};

    auto payloadFor = [&](const classflow::CourseSchedule& schedule) {
        auto payload = classflow::LocalDatabase::makeBootstrapData();
        payload.semesters = {sem};
        auto c = course;
        c.schedules = {schedule};
        payload.courses = {c};
        return payload;
    };

    auto a = payloadFor(odd);
    auto b = payloadFor(even);
    std::vector<classflow::SyncTombstone> ta, tb;
    engineA.executeSync(storage, a.courses, a.exceptions, a.semesters, a.calendarEvents,
                        a.pomodoroTasks, a.pomodoroRecords, a.timetableProfiles, ta);
    engineB.executeSync(storage, b.courses, b.exceptions, b.semesters, b.calendarEvents,
                        b.pomodoroTasks, b.pomodoroRecords, b.timetableProfiles, tb);
    engineA.executeSync(storage, a.courses, a.exceptions, a.semesters, a.calendarEvents,
                        a.pomodoroTasks, a.pomodoroRecords, a.timetableProfiles, ta);

    ASSERT_EQ(a.courses.size(), 1u);
    EXPECT_EQ(a.courses[0].schedules.size(), 2u);
    ASSERT_EQ(b.courses.size(), 1u);
    EXPECT_EQ(b.courses[0].schedules.size(), 2u);
}

TEST(M2WebDAVTest, LiveHttpServerRecursiveMkcolAndPathPrefixRoundtrip) {
    LocalWebDavServer server;
    classflow::WebDAVStorageProvider::Configuration config;
    config.serverURL = server.baseUrl();
    config.username = "tester";
    config.password = "secret-pass";
    config.pathPrefix = "/team/sub/ClassFlow";
    classflow::WebDAVStorageProvider provider(config);
    EXPECT_EQ(provider.config().pathPrefix, "team/sub/ClassFlow/");

    // PROPFIND returns 404 initially -> recursive MKCOL for every prefix segment.
    auto health = provider.testConnection();
    EXPECT_TRUE(health.isReachable) << health.message;
    EXPECT_TRUE(health.bucketAccessible) << health.message;
    EXPECT_NE(health.message.find("已自动初始化数据目录"), std::string::npos);

    auto requests = server.requests();
    std::vector<std::string> mkcolPaths;
    for (const auto& req : requests) {
        if (req.rfind("MKCOL ", 0) == 0) mkcolPaths.push_back(req.substr(6));
    }
    EXPECT_EQ(mkcolPaths, (std::vector<std::string>{
        "/dav/team/", "/dav/team/sub/", "/dav/team/sub/ClassFlow/"}));

    // PUT under a missing nested directory -> 409, recursive MKCOL, retry.
    const std::string payload = R"({"hello":"webdav"})";
    provider.writeObject("devices/dev1/revisions/rev-1.json", payload);
    requests = server.requests();
    bool sawConflictPut = false;
    bool sawNestedMkcol = false;
    bool sawFinalPut = false;
    for (const auto& req : requests) {
        if (req == "PUT /dav/team/sub/ClassFlow/devices/dev1/revisions/rev-1.json") {
            if (!sawNestedMkcol) sawConflictPut = true;
            else sawFinalPut = true;
        }
        if (req == "MKCOL /dav/team/sub/ClassFlow/devices/") sawNestedMkcol = true;
    }
    EXPECT_TRUE(sawConflictPut);
    EXPECT_TRUE(sawNestedMkcol);
    EXPECT_TRUE(sawFinalPut);

    EXPECT_EQ(provider.readObject("devices/dev1/revisions/rev-1.json"), payload);

    auto listed = provider.listObjects("devices/dev1/revisions/");
    ASSERT_EQ(listed.size(), 1u);
    EXPECT_NE(listed[0].key.find("rev-1.json"), std::string::npos);
    EXPECT_EQ(listed[0].size, static_cast<int64_t>(payload.size()));

    auto meta = provider.getObjectMetadata("devices/dev1/revisions/rev-1.json");
    EXPECT_EQ(meta.size, static_cast<int64_t>(payload.size()));

    provider.deleteObject("devices/dev1/revisions/rev-1.json");
    EXPECT_THROW((void)provider.readObject("devices/dev1/revisions/rev-1.json"),
                 classflow::StorageException);

    // Wrong credentials surface as reachable-but-unauthorized, not a crash.
    classflow::WebDAVStorageProvider::Configuration bad = config;
    bad.password = "wrong";
    classflow::WebDAVStorageProvider badProvider(bad);
    auto badHealth = badProvider.testConnection();
    EXPECT_TRUE(badHealth.isReachable);
    EXPECT_FALSE(badHealth.bucketAccessible);
    EXPECT_NE(badHealth.message.find("401"), std::string::npos);
}

TEST(M2SyncEngineTest, SameUuidPeerScheduleUpdatesInPlace) {
    classflow::MockStorageProvider storage;
    const std::string courseId = "44444444-4444-4444-8444-444444444444";
    const std::string scheduleId = "55555555-5555-4555-8555-555555555555";
    const std::string semesterId = "66666666-6666-4666-8666-666666666666";

    classflow::SyncEngine engineB("dev_mac_b", "Mac B");
    classflow::CourseSchedule moved;
    moved.id = scheduleId;
    moved.courseId = courseId;
    moved.dayOfWeek = 2;
    moved.startSection = 3;
    moved.endSection = 4;
    classflow::Course peerCourse;
    peerCourse.id = courseId;
    peerCourse.semesterId = semesterId;
    peerCourse.name = "数据结构";
    peerCourse.schedules = {moved};
    std::vector<classflow::Course> coursesB{peerCourse};
    std::vector<classflow::ScheduleException> exceptionsB;
    engineB.recordOperation("INSERT", "course", courseId, nlohmann::json(peerCourse).dump());
    engineB.executeSync(storage, coursesB, exceptionsB);

    classflow::CourseSchedule oldSchedule;
    oldSchedule.id = scheduleId;
    oldSchedule.courseId = courseId;
    oldSchedule.dayOfWeek = 1;
    oldSchedule.startSection = 1;
    oldSchedule.endSection = 2;
    classflow::Course localCourse = peerCourse;
    localCourse.schedules = {oldSchedule};
    std::vector<classflow::Course> coursesA{localCourse};
    std::vector<classflow::ScheduleException> exceptionsA;
    classflow::SyncEngine engineA("dev_mac_a", "Mac A");
    engineA.recordOperation("INSERT", "course", courseId, nlohmann::json(localCourse).dump());
    engineA.executeSync(storage, coursesA, exceptionsA);

    ASSERT_EQ(coursesA.size(), 1u);
    ASSERT_EQ(coursesA[0].schedules.size(), 1u);
    EXPECT_EQ(coursesA[0].schedules[0].id, scheduleId);
    EXPECT_EQ(coursesA[0].schedules[0].dayOfWeek, 2);
    EXPECT_EQ(coursesA[0].schedules[0].startSection, 3);
    EXPECT_EQ(coursesA[0].schedules[0].endSection, 4);
}
