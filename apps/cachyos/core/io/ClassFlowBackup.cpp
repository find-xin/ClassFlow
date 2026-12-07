#include "core/io/ClassFlowBackup.h"
#include "core/io/ZipArchive.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/DateUtils.h"
#include "core/utils/Uuid.h"

#include <chrono>
#include <set>

namespace classflow {

std::vector<uint8_t> ClassFlowBackupService::exportBackup(
    const std::vector<Semester>& semesters,
    const std::vector<Course>& courses,
    const std::vector<ScheduleException>& exceptions,
    const std::map<std::string, std::string>& settings,
    const std::vector<CalendarEvent>& calendarEvents) const {
    std::string semestersData = nlohmann::json(semesters).dump(2);
    std::string coursesData = nlohmann::json(courses).dump(2);
    std::string exceptionsData = nlohmann::json(exceptions).dump(2);
    std::string settingsData = nlohmann::json(settings).dump(2);
    std::string calendarEventsData = nlohmann::json(calendarEvents).dump(2);

    std::string combined;
    combined.reserve(semestersData.size() + coursesData.size() + exceptionsData.size() + calendarEventsData.size());
    combined.append(semestersData);
    combined.append(coursesData);
    combined.append(exceptionsData);
    combined.append(calendarEventsData);

    std::string checksumHex = sha256Hex(combined);

    BackupManifest manifest;
    manifest.formatVersion = 2;
    manifest.appVersion = "1.2.0";
    manifest.exportedAt = formatIsoTimestampUtc(std::chrono::system_clock::now());
    manifest.checksum = checksumHex;
    manifest.semestersCount = static_cast<int>(semesters.size());
    manifest.coursesCount = static_cast<int>(courses.size());
    manifest.exceptionsCount = static_cast<int>(exceptions.size());
    manifest.calendarEventsCount = static_cast<int>(calendarEvents.size());

    std::string manifestData = nlohmann::json(manifest).dump(2);

    std::map<std::string, std::string> files{
        {"manifest.json", manifestData},
        {"semesters.json", semestersData},
        {"courses.json", coursesData},
        {"exceptions.json", exceptionsData},
        {"settings.json", settingsData},
        {"calendarEvents.json", calendarEventsData},
    };
    return ZipArchive::createArchive(files);
}

ClassFlowPackage ClassFlowBackupService::importBackup(const std::vector<uint8_t>& data) const {
    auto files = ZipArchive::extractArchive(data);

    auto manifestIt = files.find("manifest.json");
    if (manifestIt == files.end()) {
        throw BackupException("Missing manifest.json in .classflow backup archive.");
    }

    BackupManifest manifest;
    try {
        manifest = nlohmann::json::parse(manifestIt->second).get<BackupManifest>();
    } catch (const std::exception& e) {
        throw BackupException(std::string("Failed to decode backup JSON: manifest.json: ") + e.what());
    }

    if (manifest.formatVersion != 1 && manifest.formatVersion != 2) {
        throw BackupException("Unsupported backup format version: " + std::to_string(manifest.formatVersion));
    }

    auto semIt = files.find("semesters.json");
    if (semIt == files.end()) throw BackupException("Missing required archive component: semesters.json");
    auto courseIt = files.find("courses.json");
    if (courseIt == files.end()) throw BackupException("Missing required archive component: courses.json");
    auto excIt = files.find("exceptions.json");
    if (excIt == files.end()) throw BackupException("Missing required archive component: exceptions.json");

    if (manifest.formatVersion == 2 && files.find("calendarEvents.json") == files.end()) {
        throw BackupException("Missing required archive component: calendarEvents.json");
    }

    std::string settingsData = files.count("settings.json") ? files.at("settings.json") : "{}";
    std::string calendarEventsData = files.count("calendarEvents.json") ? files.at("calendarEvents.json") : "[]";

    std::string combined = semIt->second + courseIt->second + excIt->second;
    if (manifest.formatVersion == 2) {
        combined += calendarEventsData;
    }
    std::string actualChecksum = sha256Hex(combined);
    if (!equalsIgnoreCase(actualChecksum, manifest.checksum)) {
        throw BackupException("Integrity checksum mismatch (expected " + manifest.checksum +
                              ", got " + actualChecksum + ").");
    }

    ClassFlowPackage pkg;
    pkg.manifest = manifest;
    try {
        pkg.semesters = nlohmann::json::parse(semIt->second).get<std::vector<Semester>>();
        pkg.courses = nlohmann::json::parse(courseIt->second).get<std::vector<Course>>();
        pkg.exceptions = nlohmann::json::parse(excIt->second).get<std::vector<ScheduleException>>();
        pkg.calendarEvents = nlohmann::json::parse(calendarEventsData).get<std::vector<CalendarEvent>>();
    } catch (const std::exception& e) {
        throw BackupException(std::string("Failed to decode backup JSON: ") + e.what());
    }
    try {
        auto sJson = nlohmann::json::parse(settingsData);
        if (sJson.is_object()) {
            for (auto& [k, v] : sJson.items()) {
                if (v.is_string()) pkg.settings[k] = v.get<std::string>();
            }
        }
    } catch (...) {
    }

    if (manifest.formatVersion == 2 &&
        manifest.calendarEventsCount.value_or(-1) != static_cast<int>(pkg.calendarEvents.size())) {
        throw BackupException("calendarEventsCount does not match calendarEvents.json");
    }
    return pkg;
}

ImportPreview ClassFlowBackupService::generateImportPreview(
    const ClassFlowPackage& package,
    const std::vector<Course>& existingCourses) const {
    std::set<std::string> existingNames;
    for (const auto& c : existingCourses) {
        existingNames.insert(toLowerAscii(c.name));
    }

    int newCount = 0;
    int conflictCount = 0;
    for (const auto& c : package.courses) {
        if (existingNames.count(toLowerAscii(c.name)) > 0) {
            ++conflictCount;
        } else {
            ++newCount;
        }
    }

    ImportPreview preview;
    preview.semestersCount = static_cast<int>(package.semesters.size());
    for (const auto& s : package.semesters) {
        preview.semesterNames.push_back(s.name);
    }
    preview.totalCoursesCount = static_cast<int>(package.courses.size());
    preview.newCoursesCount = newCount;
    preview.conflictingCoursesCount = conflictCount;
    preview.exceptionsCount = static_cast<int>(package.exceptions.size());
    preview.calendarEventsCount = static_cast<int>(package.calendarEvents.size());
    return preview;
}

} // namespace classflow
