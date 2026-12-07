#pragma once

#include "core/sync/StorageProvider.h"
#include <map>
#include <mutex>
#include <string>

namespace classflow {

class MockStorageProvider : public StorageProvider {
public:
    ConfigurationValidationResult validateConfiguration() const override;
    ConnectionHealth testConnection() override;
    std::string readObject(const std::string& path) override;
    void writeObject(const std::string& path,
                     const std::string& data,
                     const std::map<std::string, std::string>& metadata = {}) override;
    void deleteObject(const std::string& path) override;
    std::vector<StorageObjectSummary> listObjects(const std::string& prefix) override;
    StorageObjectMetadata getObjectMetadata(const std::string& path) override;

    void clear();
    bool contains(const std::string& path) const;
    size_t objectCount() const;

private:
    struct StoredObject {
        std::string data;
        std::map<std::string, std::string> metadata;
    };

    mutable std::mutex mu_;
    std::map<std::string, StoredObject> objects_;
};

} // namespace classflow
