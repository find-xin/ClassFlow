#pragma once

#include "core/sync/S3SignatureV4.h"
#include "core/sync/StorageProvider.h"
#include <optional>
#include <string>

namespace classflow {

class S3StorageProvider : public StorageProvider {
public:
    struct Configuration {
        std::string endpoint = "https://s3.cn-east-1.qiniucs.com";
        std::string region = "cn-east-1";
        std::string bucket;
        std::string accessKey;
        std::string secretKey;
        std::string pathPrefix = "classflow-sync/";
        bool usePathStyle = true; // true: endpoint/bucket/key (MinIO, Qiniu Kodo); false: bucket.endpoint/key
        bool allowInsecureTls = false;

        static Configuration normalized(Configuration cfg);
        bool operator==(const Configuration&) const = default;
    };

    explicit S3StorageProvider(Configuration config);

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

    static std::vector<StorageObjectSummary> parseListBucketXml(const std::string& xml);
    static std::optional<std::string> parseNextContinuationToken(const std::string& xml);
    std::string makeObjectUrl(const std::string& sanitizedKey) const;
    std::string makeListUrl(const std::string& fullPrefix,
                            const std::string& continuationToken = "") const;
    std::string sanitizeKey(const std::string& key) const;

private:
    Configuration config_;
    S3SignatureV4 signer_;
};

} // namespace classflow
