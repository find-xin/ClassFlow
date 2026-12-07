#pragma once

#include "core/sync/StorageProvider.h"
#include <string>

namespace classflow {

class WebDAVStorageProvider : public StorageProvider {
public:
    struct Configuration {
        std::string serverURL = "https://dav.jianguoyun.com/dav/";
        std::string username;
        std::string password;
        std::string pathPrefix = "ClassFlow/";
        bool allowInsecureTls = false;

        static Configuration normalized(Configuration cfg);
        bool operator==(const Configuration&) const = default;
    };

    explicit WebDAVStorageProvider(Configuration config);

    const Configuration& config() const { return config_; }

    ConfigurationValidationResult validateConfiguration() const override;
    ConnectionHealth testConnection() override;
    std::string readObject(const std::string& path) override;
    void writeObject(const std::string& path,
                     const std::string& data,
                     const std::map<std::string, std::string>& metadata = {}) override;
    void deleteObject(const std::string& path) override;
    std::vector<StorageObjectSummary> listObjects(const std::string& prefix) override;
    StorageObjectMetadata getObjectMetadata(const std::string& path) override;

    void createDirectory(const std::string& path);

    static std::vector<StorageObjectSummary> parseWebDAVPropfindXml(const std::string& xml);

private:
    Configuration config_;

    std::string buildUrl(const std::string& relativePath) const;
    std::string authHeaderValue() const;
    static std::string parentPath(const std::string& path);
};

} // namespace classflow
