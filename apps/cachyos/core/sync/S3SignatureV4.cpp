#include "core/sync/S3SignatureV4.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/Uuid.h"

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <vector>

namespace classflow {

namespace {

struct ParsedUrl {
    std::string host;
    std::string path;
    std::string query;
};

ParsedUrl splitUrl(std::string_view url) {
    ParsedUrl out;
    auto schemeEnd = url.find("://");
    size_t authorityStart = (schemeEnd == std::string_view::npos) ? 0 : schemeEnd + 3;
    auto pathStart = url.find('/', authorityStart);
    auto queryStart = url.find('?', authorityStart);

    size_t hostEnd = url.size();
    if (pathStart != std::string_view::npos) hostEnd = std::min(hostEnd, pathStart);
    if (queryStart != std::string_view::npos) hostEnd = std::min(hostEnd, queryStart);
    out.host = std::string(url.substr(authorityStart, hostEnd - authorityStart));

    if (pathStart != std::string_view::npos) {
        size_t pathEnd = (queryStart != std::string_view::npos && queryStart > pathStart) ? queryStart : url.size();
        out.path = std::string(url.substr(pathStart, pathEnd - pathStart));
    }
    if (out.path.empty()) out.path = "/";

    if (queryStart != std::string_view::npos) {
        auto fragStart = url.find('#', queryStart);
        size_t qEnd = (fragStart != std::string_view::npos) ? fragStart : url.size();
        out.query = std::string(url.substr(queryStart + 1, qEnd - (queryStart + 1)));
    }
    return out;
}

std::string percentDecode(std::string_view s) {
    std::string out;
    out.reserve(s.size());
    for (size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '%' && i + 2 < s.size()) {
            auto hexVal = [](char c) -> int {
                if (c >= '0' && c <= '9') return c - '0';
                if (c >= 'A' && c <= 'F') return c - 'A' + 10;
                if (c >= 'a' && c <= 'f') return c - 'a' + 10;
                return -1;
            };
            int hi = hexVal(s[i + 1]);
            int lo = hexVal(s[i + 2]);
            if (hi >= 0 && lo >= 0) {
                out.push_back(static_cast<char>((hi << 4) | lo));
                i += 2;
                continue;
            }
        }
        out.push_back(s[i]);
    }
    return out;
}

} // namespace

S3SignatureV4::S3SignatureV4(std::string accessKey,
                             std::string secretKey,
                             std::string region,
                             std::string service)
    : accessKey_(std::move(accessKey)),
      secretKey_(std::move(secretKey)),
      region_(std::move(region)),
      service_(std::move(service)) {}

std::string S3SignatureV4::uriEncode(std::string_view input, bool encodeSlash) {
    static constexpr char kHex[] = "0123456789ABCDEF";
    std::string out;
    out.reserve(input.size());
    for (unsigned char c : input) {
        bool unreserved = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
                          (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~';
        if (unreserved || (!encodeSlash && c == '/')) {
            out.push_back(static_cast<char>(c));
        } else {
            out.push_back('%');
            out.push_back(kHex[(c >> 4) & 0x0F]);
            out.push_back(kHex[c & 0x0F]);
        }
    }
    return out;
}

S3SignatureV4::SignatureResult S3SignatureV4::signRequest(
    std::string_view method,
    std::string_view url,
    const std::map<std::string, std::string>& headers,
    std::string_view payload,
    std::chrono::system_clock::time_point requestDate) const {
    auto secs = std::chrono::floor<std::chrono::seconds>(requestDate);
    auto dp = std::chrono::floor<std::chrono::days>(secs);
    std::chrono::year_month_day ymd{dp};
    std::chrono::hh_mm_ss<std::chrono::seconds> hms{secs - dp};

    char amzDateBuf[32];
    char dateStampBuf[16];
    std::snprintf(amzDateBuf, sizeof(amzDateBuf), "%04d%02u%02uT%02lld%02lld%02lldZ",
                  static_cast<int>(ymd.year()), static_cast<unsigned>(ymd.month()), static_cast<unsigned>(ymd.day()),
                  static_cast<long long>(hms.hours().count()),
                  static_cast<long long>(hms.minutes().count()),
                  static_cast<long long>(hms.seconds().count()));
    std::snprintf(dateStampBuf, sizeof(dateStampBuf), "%04d%02u%02u",
                  static_cast<int>(ymd.year()), static_cast<unsigned>(ymd.month()), static_cast<unsigned>(ymd.day()));

    std::string amzDate(amzDateBuf);
    std::string dateStamp(dateStampBuf);

    std::string payloadHash = sha256Hex(payload);
    ParsedUrl parsed = splitUrl(url);

    std::map<std::string, std::string> lowerHeaders;
    for (const auto& [k, v] : headers) {
        lowerHeaders[toLowerAscii(k)] = trimAscii(v);
    }
    lowerHeaders["x-amz-date"] = amzDate;
    lowerHeaders["x-amz-content-sha256"] = payloadHash;
    if (lowerHeaders.find("host") == lowerHeaders.end() && !parsed.host.empty()) {
        lowerHeaders["host"] = parsed.host;
    }

    std::string canonicalHeaders;
    std::string signedHeaders;
    for (auto it = lowerHeaders.begin(); it != lowerHeaders.end(); ++it) {
        canonicalHeaders += it->first + ":" + it->second + "\n";
        if (!signedHeaders.empty()) signedHeaders += ";";
        signedHeaders += it->first;
    }

    std::string canonicalUri = parsed.path.empty() ? "/" : uriEncode(percentDecode(parsed.path), false);

    // Canonical query string sorted by encoded parameter name, then value
    std::vector<std::pair<std::string, std::string>> queryPairs;
    if (!parsed.query.empty()) {
        size_t pos = 0;
        while (pos <= parsed.query.size()) {
            size_t amp = parsed.query.find('&', pos);
            std::string_view part = (amp == std::string_view::npos)
                                        ? std::string_view(parsed.query).substr(pos)
                                        : std::string_view(parsed.query).substr(pos, amp - pos);
            if (!part.empty()) {
                auto eq = part.find('=');
                std::string k = eq == std::string_view::npos ? std::string(part) : std::string(part.substr(0, eq));
                std::string v = eq == std::string_view::npos ? "" : std::string(part.substr(eq + 1));
                queryPairs.emplace_back(uriEncode(percentDecode(k)), uriEncode(percentDecode(v)));
            }
            if (amp == std::string_view::npos) break;
            pos = amp + 1;
        }
    }
    std::sort(queryPairs.begin(), queryPairs.end());
    std::string canonicalQuery;
    for (size_t i = 0; i < queryPairs.size(); ++i) {
        if (i > 0) canonicalQuery += "&";
        canonicalQuery += queryPairs[i].first + "=" + queryPairs[i].second;
    }

    std::string canonicalRequest = toUpperAscii(method) + "\n" +
                                   canonicalUri + "\n" +
                                   canonicalQuery + "\n" +
                                   canonicalHeaders + "\n" +
                                   signedHeaders + "\n" +
                                   payloadHash;
    std::string canonicalRequestHash = sha256Hex(canonicalRequest);

    std::string credentialScope = dateStamp + "/" + region_ + "/" + service_ + "/aws4_request";
    std::string stringToSign = "AWS4-HMAC-SHA256\n" + amzDate + "\n" + credentialScope + "\n" + canonicalRequestHash;

    auto kDate = hmacSha256("AWS4" + secretKey_, dateStamp);
    auto kRegion = hmacSha256Bytes(kDate, region_);
    auto kService = hmacSha256Bytes(kRegion, service_);
    auto kSigning = hmacSha256Bytes(kService, "aws4_request");

    auto sigBytes = hmacSha256Bytes(kSigning, stringToSign);
    std::string sigHex = bytesToHexLower(sigBytes);

    std::string authHeader = "AWS4-HMAC-SHA256 Credential=" + accessKey_ + "/" + credentialScope +
                             ", SignedHeaders=" + signedHeaders + ", Signature=" + sigHex;

    return {authHeader, amzDate, payloadHash, sigHex};
}

} // namespace classflow
