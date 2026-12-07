#include "core/sync/MockStorageProvider.h"

namespace classflow {

static std::string normalizeMockKey(const std::string& path) {
    size_t start = 0;
    while (start < path.size() && path[start] == '/') ++start;
    return path.substr(start);
}

ConfigurationValidationResult MockStorageProvider::validateConfiguration() const {
    return ConfigurationValidationResult::valid();
}

ConnectionHealth MockStorageProvider::testConnection() {
    return {true, 1.0, true, "Mock storage reachable"};
}

std::string MockStorageProvider::readObject(const std::string& path) {
    std::lock_guard<std::mutex> lock(mu_);
    auto key = normalizeMockKey(path);
    auto it = objects_.find(key);
    if (it == objects_.end()) {
        throw StorageException(404, "Object not found: " + key);
    }
    return it->second.data;
}

void MockStorageProvider::writeObject(const std::string& path,
                                      const std::string& data,
                                      const std::map<std::string, std::string>& metadata) {
    std::lock_guard<std::mutex> lock(mu_);
    objects_[normalizeMockKey(path)] = StoredObject{data, metadata};
}

void MockStorageProvider::deleteObject(const std::string& path) {
    std::lock_guard<std::mutex> lock(mu_);
    objects_.erase(normalizeMockKey(path));
}

std::vector<StorageObjectSummary> MockStorageProvider::listObjects(const std::string& prefix) {
    std::lock_guard<std::mutex> lock(mu_);
    auto normPrefix = normalizeMockKey(prefix);
    std::vector<StorageObjectSummary> out;
    for (const auto& [k, v] : objects_) {
        if (k.rfind(normPrefix, 0) == 0) {
            out.push_back(StorageObjectSummary{k, static_cast<int64_t>(v.data.size()), std::nullopt, std::nullopt});
        }
    }
    return out;
}

StorageObjectMetadata MockStorageProvider::getObjectMetadata(const std::string& path) {
    std::lock_guard<std::mutex> lock(mu_);
    auto key = normalizeMockKey(path);
    auto it = objects_.find(key);
    if (it == objects_.end()) {
        throw StorageException(404, "Object not found: " + key);
    }
    return StorageObjectMetadata{static_cast<int64_t>(it->second.data.size()), std::nullopt, "application/json", it->second.metadata};
}

void MockStorageProvider::clear() {
    std::lock_guard<std::mutex> lock(mu_);
    objects_.clear();
}

bool MockStorageProvider::contains(const std::string& path) const {
    std::lock_guard<std::mutex> lock(mu_);
    return objects_.count(normalizeMockKey(path)) > 0;
}

size_t MockStorageProvider::objectCount() const {
    std::lock_guard<std::mutex> lock(mu_);
    return objects_.size();
}

} // namespace classflow
