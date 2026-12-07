#pragma once

#include <cstdint>
#include <map>
#include <optional>
#include <stdexcept>
#include <string>
#include <vector>

namespace classflow {

struct StorageObjectSummary {
    std::string key;
    int64_t size = 0;
    std::optional<std::string> lastModified;
    std::optional<std::string> etag;

    bool operator==(const StorageObjectSummary&) const = default;
};

struct StorageObjectMetadata {
    int64_t size = 0;
    std::optional<std::string> lastModified;
    std::optional<std::string> contentType;
    std::map<std::string, std::string> customMetadata;

    bool operator==(const StorageObjectMetadata&) const = default;
};

struct ConfigurationValidationResult {
    bool isValid = true;
    std::vector<std::string> errorMessages;

    static ConfigurationValidationResult valid() { return {true, {}}; }
    static ConfigurationValidationResult invalid(std::vector<std::string> errors) {
        return {false, std::move(errors)};
    }
    bool operator==(const ConfigurationValidationResult&) const = default;
};

struct ConnectionHealth {
    bool isReachable = false;
    double latencyMs = 0.0;
    bool bucketAccessible = false;
    std::string message;

    bool operator==(const ConnectionHealth&) const = default;
};

class StorageException : public std::runtime_error {
public:
    int statusCode;
    StorageException(int code, const std::string& msg)
        : std::runtime_error(msg), statusCode(code) {}
};

class StorageProvider {
public:
    virtual ~StorageProvider() = default;

    virtual ConfigurationValidationResult validateConfiguration() const = 0;
    virtual ConnectionHealth testConnection() = 0;
    virtual std::string readObject(const std::string& path) = 0;
    virtual void writeObject(const std::string& path,
                             const std::string& data,
                             const std::map<std::string, std::string>& metadata = {}) = 0;
    virtual void deleteObject(const std::string& path) = 0;
    virtual std::vector<StorageObjectSummary> listObjects(const std::string& prefix) = 0;
    virtual StorageObjectMetadata getObjectMetadata(const std::string& path) = 0;
};

} // namespace classflow
