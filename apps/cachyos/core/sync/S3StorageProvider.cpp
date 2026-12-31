#include "core/sync/S3StorageProvider.h"
#include <set>
#include "core/utils/Uuid.h"

#include <chrono>
#include <cctype>
#include <cstring>
#include <curl/curl.h>

namespace classflow {

namespace {

constexpr size_t kMaxHttpResponseBytes = 32 * 1024 * 1024;

size_t curlWriteCallback(void* contents, size_t size, size_t nmemb, void* userp) {
    auto* str = static_cast<std::string*>(userp);
    if (nmemb != 0 && size > kMaxHttpResponseBytes / nmemb) return 0;
    size_t total = size * nmemb;
    if (str->size() > kMaxHttpResponseBytes || total > kMaxHttpResponseBytes - str->size()) {
        return 0;
    }
    str->append(static_cast<const char*>(contents), total);
    return total;
}

std::string unescapeS3Xml(std::string_view input) {
    std::string out;
    out.reserve(input.size());
    for (size_t i = 0; i < input.size(); ++i) {
        if (input[i] == '&') {
            auto semi = input.find(';', i + 1);
            if (semi != std::string_view::npos && semi - i <= 8) {
                std::string_view ent = input.substr(i + 1, semi - i - 1);
                if (ent == "amp") { out.push_back('&'); i = semi; continue; }
                if (ent == "lt") { out.push_back('<'); i = semi; continue; }
                if (ent == "gt") { out.push_back('>'); i = semi; continue; }
                if (ent == "quot") { out.push_back('"'); i = semi; continue; }
                if (ent == "apos") { out.push_back('\''); i = semi; continue; }
            }
        }
        out.push_back(input[i]);
    }
    return out;
}

std::string extractSimpleXmlTag(std::string_view block, std::string_view tag) {
    std::string open = "<" + std::string(tag) + ">";
    std::string close = "</" + std::string(tag) + ">";
    size_t start = block.find(open);
    if (start == std::string_view::npos) return "";
    start += open.size();
    size_t end = block.find(close, start);
    if (end == std::string_view::npos) return "";
    return trimAscii(unescapeS3Xml(block.substr(start, end - start)));
}

std::string encodeS3PathSegments(const std::string& key) {
    static constexpr char kHex[] = "0123456789ABCDEF";
    std::string out;
    out.reserve(key.size());
    for (unsigned char c : key) {
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
            c == '-' || c == '_' || c == '.' || c == '~' || c == '/') {
            out.push_back(static_cast<char>(c));
        } else {
            out.push_back('%');
            out.push_back(kHex[(c >> 4) & 0x0F]);
            out.push_back(kHex[c & 0x0F]);
        }
    }
    return out;
}

size_t curlReadCallback(char* buffer, size_t size, size_t nitems, void* userdata) {
    struct ReadCtx {
        const std::string* data;
        size_t offset;
    };
    auto* ctx = static_cast<ReadCtx*>(userdata);
    size_t maxBytes = size * nitems;
    size_t remaining = ctx->data->size() - ctx->offset;
    size_t toCopy = std::min(maxBytes, remaining);
    if (toCopy > 0) {
        std::memcpy(buffer, ctx->data->data() + ctx->offset, toCopy);
        ctx->offset += toCopy;
    }
    return toCopy;
}

struct HeaderCollector {
    std::map<std::string, std::string> headers;
};

size_t curlHeaderCallback(char* buffer, size_t size, size_t nitems, void* userdata) {
    size_t total = size * nitems;
    auto* collector = static_cast<HeaderCollector*>(userdata);
    std::string line(buffer, total);
    auto colon = line.find(':');
    if (colon != std::string::npos) {
        std::string key = toLowerAscii(trimAscii(line.substr(0, colon)));
        std::string val = trimAscii(line.substr(colon + 1));
        collector->headers[key] = val;
    }
    return total;
}

struct HttpResponse {
    long statusCode = 0;
    std::string body;
    std::map<std::string, std::string> headers;
};

std::string extractHostFromUrl(const std::string& url) {
    auto schemeEnd = url.find("://");
    size_t start = (schemeEnd == std::string::npos) ? 0 : schemeEnd + 3;
    auto slash = url.find('/', start);
    return slash == std::string::npos ? url.substr(start) : url.substr(start, slash - start);
}

HttpResponse performCurlRequest(
    const std::string& method,
    const std::string& url,
    const std::map<std::string, std::string>& reqHeaders,
    const std::string& body,
    bool allowInsecureTls) {
    CURL* curl = curl_easy_init();
    if (!curl) throw StorageException(500, "Failed to initialize libcurl");

    HttpResponse resp;
    HeaderCollector headerCollector;
    struct curl_slist* headerList = nullptr;

    struct ReadCtx {
        const std::string* data;
        size_t offset;
    } readCtx{&body, 0};

    curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
    curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
#ifdef CURLOPT_PROTOCOLS_STR
    curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, "http,https");
#endif
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 15L);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, curlWriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &resp.body);
    curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, curlHeaderCallback);
    curl_easy_setopt(curl, CURLOPT_HEADERDATA, &headerCollector);

    if (allowInsecureTls) {
        curl_easy_setopt(curl, CURLOPT_SSL_VERIFYPEER, 0L);
        curl_easy_setopt(curl, CURLOPT_SSL_VERIFYHOST, 0L);
    }

    if (method == "HEAD") {
        curl_easy_setopt(curl, CURLOPT_NOBODY, 1L);
    } else if (method == "PUT") {
        curl_easy_setopt(curl, CURLOPT_UPLOAD, 1L);
        curl_easy_setopt(curl, CURLOPT_READFUNCTION, curlReadCallback);
        curl_easy_setopt(curl, CURLOPT_READDATA, &readCtx);
        curl_easy_setopt(curl, CURLOPT_INFILESIZE_LARGE, static_cast<curl_off_t>(body.size()));
    } else if (method != "GET") {
        curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, method.c_str());
        if (!body.empty()) {
            curl_easy_setopt(curl, CURLOPT_POSTFIELDS, body.data());
            curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE_LARGE, static_cast<curl_off_t>(body.size()));
        }
    }

    for (const auto& [k, v] : reqHeaders) {
        if (k.find('\r') != std::string::npos || k.find('\n') != std::string::npos ||
            v.find('\r') != std::string::npos || v.find('\n') != std::string::npos) {
            if (headerList) curl_slist_free_all(headerList);
            curl_easy_cleanup(curl);
            throw StorageException(400, "Invalid CR/LF in S3 request header");
        }
        std::string h = k + ": " + v;
        headerList = curl_slist_append(headerList, h.c_str());
    }
    if (headerList) {
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headerList);
    }

    CURLcode res = curl_easy_perform(curl);
    if (res != CURLE_OK) {
        std::string errMsg = curl_easy_strerror(res);
        if (headerList) curl_slist_free_all(headerList);
        curl_easy_cleanup(curl);
        throw StorageException(503, "Network error: " + errMsg);
    }

    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &resp.statusCode);
    resp.headers = std::move(headerCollector.headers);
    if (headerList) curl_slist_free_all(headerList);
    curl_easy_cleanup(curl);
    return resp;
}

} // namespace

S3StorageProvider::Configuration S3StorageProvider::Configuration::normalized(Configuration cfg) {
    cfg.endpoint = trimAscii(cfg.endpoint);
    while (!cfg.endpoint.empty() && cfg.endpoint.back() == '/') {
        cfg.endpoint.pop_back();
    }
    if (!cfg.endpoint.empty() && cfg.endpoint.find("://") == std::string::npos) {
        cfg.endpoint = "https://" + cfg.endpoint;
    }
    cfg.region = trimAscii(cfg.region);
    cfg.bucket = trimAscii(cfg.bucket);
    cfg.accessKey = trimAscii(cfg.accessKey);
    cfg.secretKey = trimAscii(cfg.secretKey);
    cfg.pathPrefix = trimAscii(cfg.pathPrefix);
    while (!cfg.pathPrefix.empty() && cfg.pathPrefix.front() == '/') {
        cfg.pathPrefix.erase(cfg.pathPrefix.begin());
    }
    if (!cfg.pathPrefix.empty() && cfg.pathPrefix.back() != '/') {
        cfg.pathPrefix.push_back('/');
    }
    if (cfg.pathPrefix.empty()) {
        cfg.pathPrefix = "classflow-sync/";
    }
    return cfg;
}

S3StorageProvider::S3StorageProvider(Configuration config)
    : config_(Configuration::normalized(std::move(config))),
      signer_(config_.accessKey, config_.secretKey, config_.region, "s3") {}

ConfigurationValidationResult S3StorageProvider::validateConfiguration() const {
    std::vector<std::string> errors;
    if (config_.endpoint.empty() ||
        (config_.endpoint.rfind("https://", 0) != 0 && config_.endpoint.rfind("http://", 0) != 0)) {
        errors.push_back("无效的云存储 Endpoint 地址");
    }
    if (config_.bucket.empty()) {
        errors.push_back("存储桶 Bucket 名称不能为空");
    }
    if (config_.accessKey.empty()) {
        errors.push_back("Access Key (AK) 不能为空");
    }
    if (config_.secretKey.empty()) {
        errors.push_back("Secret Key (SK) 不能为空");
    }
    return errors.empty() ? ConfigurationValidationResult::valid()
                          : ConfigurationValidationResult::invalid(std::move(errors));
}

std::string S3StorageProvider::sanitizeKey(const std::string& key) const {
    std::string trimmed = key;
    while (!trimmed.empty() && trimmed.front() == '/') trimmed.erase(trimmed.begin());
    while (!trimmed.empty() && trimmed.back() == '/') trimmed.pop_back();
    if (trimmed.empty()) return trimmed;
    // config_.pathPrefix always has a trailing slash, while callers often
    // pass the prefix itself without one (e.g. testConnection/listObjects).
    // Compare against the normalized form to avoid nesting the prefix twice.
    std::string prefix = config_.pathPrefix;
    while (!prefix.empty() && prefix.back() == '/') prefix.pop_back();
    if (!prefix.empty() && (trimmed == prefix || trimmed.rfind(prefix + "/", 0) == 0)) {
        return trimmed;
    }
    return config_.pathPrefix + trimmed;
}

std::string S3StorageProvider::makeObjectUrl(const std::string& sanitizedKey) const {
    const std::string encodedKey = encodeS3PathSegments(sanitizedKey);
    if (config_.usePathStyle) {
        return config_.endpoint + "/" + config_.bucket + "/" + encodedKey;
    }
    auto schemeEnd = config_.endpoint.find("://");
    std::string scheme = (schemeEnd == std::string::npos) ? "https" : config_.endpoint.substr(0, schemeEnd);
    std::string host = (schemeEnd == std::string::npos) ? config_.endpoint : config_.endpoint.substr(schemeEnd + 3);
    return scheme + "://" + config_.bucket + "." + host + "/" + encodedKey;
}

std::string S3StorageProvider::makeListUrl(const std::string& fullPrefix,
                                           const std::string& continuationToken) const {
    std::string encodedPrefix = S3SignatureV4::uriEncode(fullPrefix);
    std::string base = config_.usePathStyle
                           ? (config_.endpoint + "/" + config_.bucket)
                           : [&] {
                                 auto schemeEnd = config_.endpoint.find("://");
                                 std::string scheme = (schemeEnd == std::string::npos) ? "https" : config_.endpoint.substr(0, schemeEnd);
                                 std::string host = (schemeEnd == std::string::npos) ? config_.endpoint : config_.endpoint.substr(schemeEnd + 3);
                                 return scheme + "://" + config_.bucket + "." + host;
                             }();
    std::string url = base + "/?list-type=2&prefix=" + encodedPrefix;
    if (!continuationToken.empty()) {
        url += "&continuation-token=" + S3SignatureV4::uriEncode(continuationToken);
    }
    return url;
}

ConnectionHealth S3StorageProvider::testConnection() {
    auto validation = validateConfiguration();
    if (!validation.isValid) {
        std::string msg;
        for (size_t i = 0; i < validation.errorMessages.size(); ++i) {
            if (i > 0) msg += "; ";
            msg += validation.errorMessages[i];
        }
        return {false, 0.0, false, msg};
    }
    auto start = std::chrono::steady_clock::now();
    try {
        (void)listObjects(config_.pathPrefix);
        double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start).count();
        return {true, ms, true, "连接成功 (延迟: " + std::to_string(static_cast<int>(ms)) + "ms)"};
    } catch (const std::exception& e) {
        double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start).count();
        return {false, ms, false, std::string("连接失败: ") + e.what()};
    }
}

std::string S3StorageProvider::readObject(const std::string& path) {
    std::string fullPath = sanitizeKey(path);
    std::string url = makeObjectUrl(fullPath);
    std::string host = extractHostFromUrl(url);
    auto sig = signer_.signRequest("GET", url, {{"host", host}}, "");
    std::map<std::string, std::string> headers{
        {"Host", host},
        {"Authorization", sig.authorizationHeader},
        {"x-amz-date", sig.dateHeader},
        {"x-amz-content-sha256", sig.payloadHashHeader},
    };
    auto resp = performCurlRequest("GET", url, headers, "", config_.allowInsecureTls);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StorageException(static_cast<int>(resp.statusCode),
                               "Failed to read S3 object at " + fullPath + ", HTTP status: " + std::to_string(resp.statusCode));
    }
    return resp.body;
}

void S3StorageProvider::writeObject(const std::string& path,
                                    const std::string& data,
                                    const std::map<std::string, std::string>& metadata) {
    std::string fullPath = sanitizeKey(path);
    std::string url = makeObjectUrl(fullPath);
    std::string host = extractHostFromUrl(url);
    std::map<std::string, std::string> signHeaders{{"host", host}};
    for (const auto& [k, v] : metadata) {
        signHeaders["x-amz-meta-" + toLowerAscii(k)] = v;
    }
    auto sig = signer_.signRequest("PUT", url, signHeaders, data);

    std::map<std::string, std::string> reqHeaders{
        {"Host", host},
        {"Authorization", sig.authorizationHeader},
        {"x-amz-date", sig.dateHeader},
        {"x-amz-content-sha256", sig.payloadHashHeader},
    };
    for (const auto& [k, v] : signHeaders) {
        if (k.rfind("x-amz-meta-", 0) == 0) reqHeaders[k] = v;
    }
    auto resp = performCurlRequest("PUT", url, reqHeaders, data, config_.allowInsecureTls);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StorageException(static_cast<int>(resp.statusCode),
                               "Failed to write S3 object to " + fullPath + ", HTTP status: " + std::to_string(resp.statusCode));
    }
}

void S3StorageProvider::deleteObject(const std::string& path) {
    std::string fullPath = sanitizeKey(path);
    std::string url = makeObjectUrl(fullPath);
    std::string host = extractHostFromUrl(url);
    auto sig = signer_.signRequest("DELETE", url, {{"host", host}}, "");
    std::map<std::string, std::string> headers{
        {"Host", host},
        {"Authorization", sig.authorizationHeader},
        {"x-amz-date", sig.dateHeader},
        {"x-amz-content-sha256", sig.payloadHashHeader},
    };
    auto resp = performCurlRequest("DELETE", url, headers, "", config_.allowInsecureTls);
    if (!((resp.statusCode >= 200 && resp.statusCode < 300) || resp.statusCode == 404)) {
        throw StorageException(static_cast<int>(resp.statusCode),
                               "Failed to delete S3 object at " + fullPath + ", HTTP status: " + std::to_string(resp.statusCode));
    }
}

std::vector<StorageObjectSummary> S3StorageProvider::listObjects(const std::string& prefix) {
    std::string fullPrefix = sanitizeKey(prefix);
    if (!prefix.empty() && prefix.back() == '/' && !fullPrefix.empty() && fullPrefix.back() != '/') {
        fullPrefix.push_back('/');
    }
    std::vector<StorageObjectSummary> all;
    std::string token;
    std::set<std::string> seenTokens;

    while (true) {
        std::string url = makeListUrl(fullPrefix, token);
        std::string host = extractHostFromUrl(url);
        auto sig = signer_.signRequest("GET", url, {{"host", host}}, "");
        std::map<std::string, std::string> headers{
            {"Host", host},
            {"Authorization", sig.authorizationHeader},
            {"x-amz-date", sig.dateHeader},
            {"x-amz-content-sha256", sig.payloadHashHeader},
        };
        auto resp = performCurlRequest("GET", url, headers, "", config_.allowInsecureTls);
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
            std::string errorMsg;
            if (resp.statusCode == 403) {
                errorMsg = "鉴权或区域不匹配 (HTTP 403)：请检查 AccessKey/SecretKey，且确保 Endpoint 与 Region 和存储桶实际区域一致";
            } else if (resp.statusCode == 404) {
                errorMsg = "存储桶不存在 (HTTP 404)：请检查存储桶 Bucket 名称是否一致";
            } else {
                errorMsg = "连接云存储失败，HTTP 状态码: " + std::to_string(resp.statusCode);
            }
            throw StorageException(static_cast<int>(resp.statusCode), errorMsg);
        }

        auto page = parseListBucketXml(resp.body);
        all.insert(all.end(), std::make_move_iterator(page.begin()), std::make_move_iterator(page.end()));

        std::smatch m;
        static const std::regex kTruncatedRe("<IsTruncated>\\s*true\\s*</IsTruncated>", std::regex::icase);
        static const std::regex kTokenRe("<NextContinuationToken>([^<]+)</NextContinuationToken>");
        if (std::regex_search(resp.body, kTruncatedRe) && std::regex_search(resp.body, m, kTokenRe) && m.size() > 1) {
            const std::string nextToken = trimAscii(m[1].str());
            if (!nextToken.empty() && seenTokens.insert(nextToken).second) {
                token = nextToken;
            } else {
                break;
            }
        } else {
            break;
        }
    }
    return all;
}

StorageObjectMetadata S3StorageProvider::getObjectMetadata(const std::string& path) {
    std::string fullPath = sanitizeKey(path);
    std::string url = makeObjectUrl(fullPath);
    std::string host = extractHostFromUrl(url);
    auto sig = signer_.signRequest("HEAD", url, {{"host", host}}, "");
    std::map<std::string, std::string> headers{
        {"Host", host},
        {"Authorization", sig.authorizationHeader},
        {"x-amz-date", sig.dateHeader},
        {"x-amz-content-sha256", sig.payloadHashHeader},
    };
    auto resp = performCurlRequest("HEAD", url, headers, "", config_.allowInsecureTls);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StorageException(static_cast<int>(resp.statusCode),
                               "Failed to head S3 object, HTTP status: " + std::to_string(resp.statusCode));
    }
    StorageObjectMetadata meta;
    if (auto it = resp.headers.find("content-length"); it != resp.headers.end()) {
        try {
            meta.size = std::stoll(it->second);
        } catch (...) {}
    }
    if (auto it = resp.headers.find("content-type"); it != resp.headers.end()) {
        meta.contentType = it->second;
    }
    return meta;
}

std::vector<StorageObjectSummary> S3StorageProvider::parseListBucketXml(const std::string& xml) {
    std::vector<StorageObjectSummary> out;
    std::string_view view(xml);
    size_t pos = 0;
    static const std::string kOpen = "<Contents>";
    static const std::string kClose = "</Contents>";
    while (pos < view.size()) {
        size_t start = view.find(kOpen, pos);
        if (start == std::string_view::npos) break;
        start += kOpen.size();
        size_t end = view.find(kClose, start);
        if (end == std::string_view::npos) break;
        std::string_view block = view.substr(start, end - start);
        pos = end + kClose.size();

        std::string key = extractSimpleXmlTag(block, "Key");
        if (key.empty()) continue;

        int64_t size = 0;
        std::string sizeStr = extractSimpleXmlTag(block, "Size");
        if (!sizeStr.empty()) {
            try {
                size = std::stoll(sizeStr);
            } catch (...) {}
        }
        std::string etagStr = extractSimpleXmlTag(block, "ETag");
        std::optional<std::string> etag = etagStr.empty() ? std::nullopt : std::optional<std::string>(std::move(etagStr));
        out.push_back(StorageObjectSummary{std::move(key), size, std::nullopt, std::move(etag)});
    }
    return out;
}

} // namespace classflow
