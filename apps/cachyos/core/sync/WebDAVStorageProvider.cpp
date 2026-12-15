#include "core/sync/WebDAVStorageProvider.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/Uuid.h"

#include <chrono>
#include <cstring>
#include <curl/curl.h>
#include <regex>

namespace classflow {

namespace {

size_t webdavWriteCb(void* contents, size_t size, size_t nmemb, void* userp) {
    auto* str = static_cast<std::string*>(userp);
    str->append(static_cast<const char*>(contents), size * nmemb);
    return size * nmemb;
}

size_t webdavReadCb(char* buffer, size_t size, size_t nitems, void* userdata) {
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

size_t webdavHeaderCb(char* buffer, size_t size, size_t nitems, void* userdata) {
    size_t total = size * nitems;
    auto* headers = static_cast<std::map<std::string, std::string>*>(userdata);
    std::string line(buffer, total);
    auto colon = line.find(':');
    if (colon != std::string::npos) {
        (*headers)[toLowerAscii(trimAscii(line.substr(0, colon)))] = trimAscii(line.substr(colon + 1));
    }
    return total;
}

struct DavResponse {
    long status = 0;
    std::string body;
    std::map<std::string, std::string> headers;
};

DavResponse performWebDavRequest(
    const std::string& method,
    const std::string& url,
    const std::map<std::string, std::string>& reqHeaders,
    const std::string& body,
    bool allowInsecureTls) {
    CURL* curl = curl_easy_init();
    if (!curl) throw StorageException(500, "Failed to initialize libcurl");

    DavResponse resp;
    struct ReadCtx {
        const std::string* data;
        size_t offset;
    } readCtx{&body, 0};

    curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
    curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 15L);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, webdavWriteCb);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &resp.body);
    curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, webdavHeaderCb);
    curl_easy_setopt(curl, CURLOPT_HEADERDATA, &resp.headers);

    if (allowInsecureTls) {
        curl_easy_setopt(curl, CURLOPT_SSL_VERIFYPEER, 0L);
        curl_easy_setopt(curl, CURLOPT_SSL_VERIFYHOST, 0L);
    }

    if (method == "HEAD") {
        curl_easy_setopt(curl, CURLOPT_NOBODY, 1L);
    } else if (method == "PUT") {
        curl_easy_setopt(curl, CURLOPT_UPLOAD, 1L);
        curl_easy_setopt(curl, CURLOPT_READFUNCTION, webdavReadCb);
        curl_easy_setopt(curl, CURLOPT_READDATA, &readCtx);
        curl_easy_setopt(curl, CURLOPT_INFILESIZE_LARGE, static_cast<curl_off_t>(body.size()));
    } else if (method != "GET") {
        curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, method.c_str());
        if (!body.empty()) {
            curl_easy_setopt(curl, CURLOPT_POSTFIELDS, body.data());
            curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE_LARGE, static_cast<curl_off_t>(body.size()));
        }
    }

    struct curl_slist* headerList = nullptr;
    for (const auto& [k, v] : reqHeaders) {
        headerList = curl_slist_append(headerList, (k + ": " + v).c_str());
    }
    if (headerList) curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headerList);

    CURLcode res = curl_easy_perform(curl);
    if (res != CURLE_OK) {
        std::string errMsg = curl_easy_strerror(res);
        if (headerList) curl_slist_free_all(headerList);
        curl_easy_cleanup(curl);
        throw StorageException(503, "WebDAV network error: " + errMsg);
    }
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &resp.status);
    if (headerList) curl_slist_free_all(headerList);
    curl_easy_cleanup(curl);
    return resp;
}

std::string percentDecodeHref(std::string_view s) {
    std::string out;
    out.reserve(s.size());
    for (size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '%' && i + 2 < s.size()) {
            auto hv = [](char c) -> int {
                if (c >= '0' && c <= '9') return c - '0';
                if (c >= 'A' && c <= 'F') return c - 'A' + 10;
                if (c >= 'a' && c <= 'f') return c - 'a' + 10;
                return -1;
            };
            int hi = hv(s[i + 1]);
            int lo = hv(s[i + 2]);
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

std::string extractXmlTag(const std::string& tag, const std::string& text) {
    std::string pattern = "<(?:[a-zA-Z0-9_]+:)?" + tag + "[^>]*>([\\s\\S]*?)</(?:[a-zA-Z0-9_]+:)?" + tag + ">";
    std::regex re(pattern, std::regex::icase);
    std::smatch m;
    if (std::regex_search(text, m, re) && m.size() > 1) {
        return trimAscii(m[1].str());
    }
    return "";
}

} // namespace

WebDAVStorageProvider::Configuration WebDAVStorageProvider::Configuration::normalized(Configuration cfg) {
    cfg.serverURL = trimAscii(cfg.serverURL);
    if (!cfg.serverURL.empty() && cfg.serverURL.find("://") == std::string::npos) {
        cfg.serverURL = "https://" + cfg.serverURL;
    }
    if (!cfg.serverURL.empty() && cfg.serverURL.back() != '/') {
        cfg.serverURL.push_back('/');
    }
    cfg.username = trimAscii(cfg.username);
    cfg.password = trimAscii(cfg.password);
    cfg.pathPrefix = trimAscii(cfg.pathPrefix);
    while (!cfg.pathPrefix.empty() && cfg.pathPrefix.front() == '/') {
        cfg.pathPrefix.erase(cfg.pathPrefix.begin());
    }
    if (!cfg.pathPrefix.empty() && cfg.pathPrefix.back() != '/') {
        cfg.pathPrefix.push_back('/');
    }
    if (cfg.pathPrefix.empty()) {
        cfg.pathPrefix = "ClassFlow/";
    }
    return cfg;
}

WebDAVStorageProvider::WebDAVStorageProvider(Configuration config)
    : config_(Configuration::normalized(std::move(config))) {}

ConfigurationValidationResult WebDAVStorageProvider::validateConfiguration() const {
    std::vector<std::string> errors;
    if (config_.serverURL.rfind("http://", 0) != 0 && config_.serverURL.rfind("https://", 0) != 0) {
        errors.push_back("无效的 WebDAV 服务器 URL (必须以 http:// 或 https:// 开头)");
        return ConfigurationValidationResult::invalid(std::move(errors));
    }
    if (config_.username.empty()) {
        errors.push_back("WebDAV 用户名/账号不能为空");
    }
    if (config_.password.empty()) {
        errors.push_back("WebDAV 密码/应用授权密码不能为空");
    }
    return errors.empty() ? ConfigurationValidationResult::valid()
                          : ConfigurationValidationResult::invalid(std::move(errors));
}

std::string WebDAVStorageProvider::authHeaderValue() const {
    return "Basic " + base64Encode(config_.username + ":" + config_.password);
}

std::string WebDAVStorageProvider::buildUrl(const std::string& relativePath) const {
    std::string rel = relativePath;
    while (!rel.empty() && rel.front() == '/') rel.erase(rel.begin());
    if (rel.rfind(config_.pathPrefix, 0) != 0) {
        rel = config_.pathPrefix + rel;
    }
    return config_.serverURL + rel;
}

std::string WebDAVStorageProvider::parentPath(const std::string& path) {
    auto pos = path.rfind('/');
    if (pos == std::string::npos || pos == 0) return "";
    return path.substr(0, pos + 1);
}

ConnectionHealth WebDAVStorageProvider::testConnection() {
    auto val = validateConfiguration();
    if (!val.isValid) {
        std::string msg;
        for (size_t i = 0; i < val.errorMessages.size(); ++i) {
            if (i > 0) msg += "; ";
            msg += val.errorMessages[i];
        }
        return {false, 0.0, false, msg};
    }

    auto start = std::chrono::steady_clock::now();
    try {
        std::string fullUrl = config_.serverURL + config_.pathPrefix;
        auto resp = performWebDavRequest("PROPFIND", fullUrl,
                                         {{"Depth", "0"}, {"Authorization", authHeaderValue()}},
                                         "", config_.allowInsecureTls);
        double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start).count();

        if ((resp.status >= 200 && resp.status < 300) || resp.status == 207) {
            return {true, ms, true, "WebDAV 服务器连接成功，授权有效 (HTTP " + std::to_string(resp.status) + ")"};
        }
        if (resp.status == 404) {
            createDirectory(config_.pathPrefix);
            return {true, ms, true, "WebDAV 服务器连接成功，已自动初始化数据目录"};
        }
        if (resp.status == 401 || resp.status == 403) {
            return {true, ms, false, "WebDAV 账号或密码认证失败 (HTTP " + std::to_string(resp.status) + ")"};
        }
        return {true, ms, false, "WebDAV 服务器响应异常 (HTTP " + std::to_string(resp.status) + ")"};
    } catch (const std::exception& e) {
        return {false, 0.0, false, e.what()};
    }
}

void WebDAVStorageProvider::createDirectory(const std::string& path) {
    // Recursively ensure parent segments exist
    std::string rel = path;
    while (!rel.empty() && rel.front() == '/') rel.erase(rel.begin());
    size_t pos = 0;
    while ((pos = rel.find('/', pos)) != std::string::npos) {
        std::string sub = rel.substr(0, pos + 1);
        std::string url = config_.serverURL + sub;
        (void)performWebDavRequest("MKCOL", url, {{"Authorization", authHeaderValue()}}, "", config_.allowInsecureTls);
        ++pos;
    }
}

std::string WebDAVStorageProvider::readObject(const std::string& path) {
    auto resp = performWebDavRequest("GET", buildUrl(path), {{"Authorization", authHeaderValue()}},
                                     "", config_.allowInsecureTls);
    if (resp.status < 200 || resp.status >= 300) {
        throw StorageException(static_cast<int>(resp.status),
                               "读取 WebDAV 对象失败: HTTP " + std::to_string(resp.status));
    }
    return resp.body;
}

void WebDAVStorageProvider::writeObject(const std::string& path,
                                        const std::string& data,
                                        const std::map<std::string, std::string>& /*metadata*/) {
    std::string url = buildUrl(path);
    std::map<std::string, std::string> headers{
        {"Authorization", authHeaderValue()},
        {"Content-Type", "application/octet-stream"},
    };
    auto resp = performWebDavRequest("PUT", url, headers, data, config_.allowInsecureTls);
    if (resp.status == 404 || resp.status == 409) {
        std::string rel = path;
        while (!rel.empty() && rel.front() == '/') rel.erase(rel.begin());
        if (rel.rfind(config_.pathPrefix, 0) != 0) rel = config_.pathPrefix + rel;
        std::string parent = parentPath(rel);
        if (!parent.empty()) {
            createDirectory(parent);
            resp = performWebDavRequest("PUT", url, headers, data, config_.allowInsecureTls);
        }
    }
    if (!((resp.status >= 200 && resp.status < 300) || resp.status == 201 || resp.status == 204)) {
        throw StorageException(static_cast<int>(resp.status),
                               "写入 WebDAV 对象失败: HTTP " + std::to_string(resp.status));
    }
}

void WebDAVStorageProvider::deleteObject(const std::string& path) {
    auto resp = performWebDavRequest("DELETE", buildUrl(path), {{"Authorization", authHeaderValue()}},
                                     "", config_.allowInsecureTls);
    if (!((resp.status >= 200 && resp.status < 300) || resp.status == 404)) {
        throw StorageException(static_cast<int>(resp.status),
                               "删除 WebDAV 对象失败: HTTP " + std::to_string(resp.status));
    }
}

std::vector<StorageObjectSummary> WebDAVStorageProvider::listObjects(const std::string& prefix) {
    auto resp = performWebDavRequest(
        "PROPFIND",
        buildUrl(prefix),
        {
            {"Depth", "1"},
            {"Content-Type", "application/xml; charset=utf-8"},
            {"Authorization", authHeaderValue()},
        },
        "",
        config_.allowInsecureTls);
    if (resp.status == 404) return {};
    if (!((resp.status >= 200 && resp.status < 300) || resp.status == 207)) {
        throw StorageException(static_cast<int>(resp.status),
                               "列举 WebDAV 对象失败: HTTP " + std::to_string(resp.status));
    }
    return parseWebDAVPropfindXml(resp.body);
}

StorageObjectMetadata WebDAVStorageProvider::getObjectMetadata(const std::string& path) {
    auto resp = performWebDavRequest("HEAD", buildUrl(path), {{"Authorization", authHeaderValue()}},
                                     "", config_.allowInsecureTls);
    if (resp.status < 200 || resp.status >= 300) {
        throw StorageException(static_cast<int>(resp.status),
                               "获取 WebDAV 元数据失败: HTTP " + std::to_string(resp.status));
    }
    StorageObjectMetadata meta;
    if (auto it = resp.headers.find("content-length"); it != resp.headers.end()) {
        try {
            meta.size = std::max<int64_t>(0, std::stoll(it->second));
        } catch (...) {}
    }
    if (auto it = resp.headers.find("content-type"); it != resp.headers.end()) {
        meta.contentType = it->second;
    }
    if (auto it = resp.headers.find("last-modified"); it != resp.headers.end()) {
        meta.lastModified = it->second;
    }
    return meta;
}

std::vector<StorageObjectSummary> WebDAVStorageProvider::parseWebDAVPropfindXml(const std::string& xml) {
    std::vector<StorageObjectSummary> out;
    static const std::regex kResponseRe("<(?:[a-zA-Z0-9_]+:)?response[^>]*>([\\s\\S]*?)</(?:[a-zA-Z0-9_]+:)?response>",
                                        std::regex::icase);
    auto begin = std::sregex_iterator(xml.begin(), xml.end(), kResponseRe);
    auto end = std::sregex_iterator();

    for (auto it = begin; it != end; ++it) {
        std::string block = (*it)[1].str();
        std::string href = extractXmlTag("href", block);
        if (href.empty()) continue;

        // Collection elements may use a namespace prefix, attributes or an
        // explicit closing tag; hrefs may also end with a trailing slash.
        static const std::regex kCollectionRe(
            "<(?:[a-zA-Z0-9_]+:)?collection(?:\\s[^>]*)?/?>", std::regex::icase);
        std::string decodedHref = percentDecodeHref(href);
        if ((!decodedHref.empty() && decodedHref.back() == '/') ||
            std::regex_search(block, kCollectionRe)) {
            continue;
        }

        std::string lenStr = extractXmlTag("getcontentlength", block);
        int64_t size = 0;
        if (!lenStr.empty()) {
            try {
                size = std::stoll(lenStr);
            } catch (...) {}
        }
        std::string lmStr = extractXmlTag("getlastmodified", block);
        std::string etag = extractXmlTag("getetag", block);

        std::string key = decodedHref;
        auto schemeEnd = key.find("://");
        if (schemeEnd != std::string::npos) {
            auto pathPos = key.find('/', schemeEnd + 3);
            key = (pathPos == std::string::npos) ? "/" : key.substr(pathPos);
        }

        out.push_back(StorageObjectSummary{
            std::move(key),
            size,
            lmStr.empty() ? std::nullopt : std::optional<std::string>(lmStr),
            etag.empty() ? std::nullopt : std::optional<std::string>(etag),
        });
    }
    return out;
}

} // namespace classflow
