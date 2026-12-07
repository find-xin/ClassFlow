#pragma once

#include <chrono>
#include <map>
#include <string>
#include <string_view>

namespace classflow {

class S3SignatureV4 {
public:
    struct SignatureResult {
        std::string authorizationHeader;
        std::string dateHeader;
        std::string payloadHashHeader;
        std::string signatureHex;

        bool operator==(const SignatureResult&) const = default;
    };

    S3SignatureV4(std::string accessKey,
                  std::string secretKey,
                  std::string region = "cn-east-1",
                  std::string service = "s3");

    static std::string uriEncode(std::string_view input, bool encodeSlash = true);

    SignatureResult signRequest(
        std::string_view method,
        std::string_view url,
        const std::map<std::string, std::string>& headers,
        std::string_view payload,
        std::chrono::system_clock::time_point requestDate = std::chrono::system_clock::now()) const;

private:
    std::string accessKey_;
    std::string secretKey_;
    std::string region_;
    std::string service_;
};

} // namespace classflow
