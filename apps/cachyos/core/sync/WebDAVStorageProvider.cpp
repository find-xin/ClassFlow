#include "core/sync/WebDAVStorageProvider.h"
#include "core/utils/CryptoUtils.h"
#include "core/utils/Uuid.h"

#include <chrono>
#include <cctype>
#include <cstring>
#include <curl/curl.h>

namespace classflow {

namespace {

constexpr size_t kMaxHttpResponseBytes = 32 * 1024 * 1024;

size_t webdavWriteCb(void* contents, size_t size, size_t nmemb, void* userp) {
    auto* str = static_cast<std::string*>(userp);
    if (nmemb != 0 && size > kMaxHttpResponseBytes / nmemb) return 0;
    size_t total = size * nmemb;
    if (str->size() > kMaxHttpResponseBytes || total > kMaxHttpResponseBytes - str->size()) {
        return 0;
    }
    str->append(static_cast<const char*>(contents), total);
    return total;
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
#ifdef CURLOPT_PROTOCOLS_STR
    curl_easy_setopt(curl, CURLOPT_PROTOCOLS_STR, "http,https");
#endif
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
        if (k.find('\r') != std::string::npos || k.find('\n') != std::string::npos ||
            v.find('\r') != std::string::npos || v.find('\n') != std::string::npos) {
            curl_slist_free_all(headerList);
            curl_easy_cleanup(curl);
            throw StorageException(400, "Invalid CR/LF in WebDAV request header");
        }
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

std::string unescapeXmlEntities(std::string_view input) {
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

bool isTagNameChar(char c) {
    auto u = static_cast<unsigned char>(c);
    return std::isalnum(u) || c == '_' || c == '-' || c == ':';
}

bool tagLocalNameMatches(std::string_view fullName, std::string_view localName) {
    auto colon = fullName.rfind(':');
    std::string_view local = (colon == std::string_view::npos) ? fullName : fullName.substr(colon + 1);
    return toLowerAscii(std::string(local)) == toLowerAscii(std::string(localName));
}

bool findXmlElement(std::string_view xml,
                    std::string_view localTag,
                    size_t startPos,
                    std::string_view& innerOut,
                    size_t& nextPosOut) {
    size_t pos = startPos;
    while (pos < xml.size()) {
        size_t lt = xml.find('<', pos);
        if (lt == std::string_view::npos) return false;
        if (lt + 1 < xml.size() && (xml[lt + 1] == '/' || xml[lt + 1] == '?' || xml[lt + 1] == '!')) {
            pos = lt + 2;
            continue;
        }
        size_t nameStart = lt + 1;
        size_t nameEnd = nameStart;
        while (nameEnd < xml.size() && isTagNameChar(xml[nameEnd])) ++nameEnd;
        if (nameEnd == nameStart) { pos = lt + 1; continue; }
        std::string_view openName = xml.substr(nameStart, nameEnd - nameStart);
        size_t gt = xml.find('>', nameEnd);
        if (gt == std::string_view::npos) return false;
        bool selfClosing = (gt > nameEnd && xml[gt - 1] == '/');
        if (!tagLocalNameMatches(openName, localTag)) {
            pos = gt + 1;
            continue;
        }
        if (selfClosing) {
            innerOut = {};
            nextPosOut = gt + 1;
            return true;
        }
        size_t contentStart = gt + 1;
        size_t closeSearch = contentStart;
        while (closeSearch < xml.size()) {
            size_t clt = xml.find("</", closeSearch);
            if (clt == std::string_view::npos) return false;
            size_t cnStart = clt + 2;
            size_t cnEnd = cnStart;
            while (cnEnd < xml.size() && isTagNameChar(xml[cnEnd])) ++cnEnd;
            size_t cgt = xml.find('>', cnEnd);
            if (cgt == std::string_view::npos) return false;
            std::string_view closeName = xml.substr(cnStart, cnEnd - cnStart);
            if (tagLocalNameMatches(closeName, localTag)) {
                innerOut = xml.substr(contentStart, clt - contentStart);
                nextPosOut = cgt + 1;
                return true;
            }
            closeSearch = cgt + 1;
        }
        return false;
    }
    return false;
}

std::string extractXmlTag(const std::string& tag, const std::string& text) {
    std::string_view inner;
    size_t nextPos = 0;
    if (findXmlElement(text, tag, 0, inner, nextPos)) {
        return trimAscii(unescapeXmlEntities(inner));
    }
    return "";
}

bool containsCollectionTag(std::string_view block) {
    std::string_view inner;
    size_t nextPos = 0;
    return findXmlElement(block, "collection", 0, inner, nextPos);
}

std::string percentEncodePathSegment(std::string_view seg) {
    static constexpr char kHex[] = "0123456789ABCDEF";
    std::string out;
    out.reserve(seg.size());
    for (unsigned char c : seg) {
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
            c == '-' || c == '_' || c == '.' || c == '~') {
            out.push_back(static_cast<char>(c));
        } else {
            out.push_back('%');
            out.push_back(kHex[(c >> 4) & 0x0F]);
            out.push_back(kHex[c & 0x0F]);
        }
    }
    return out;
}

std::string extractBasePathFromUrl(const std::string& serverUrl) {
    auto schemeEnd = serverUrl.find("://");
    size_t start = (schemeEnd == std::string::npos) ? 0 : schemeEnd + 3;
    auto slash = serverUrl.find('/', start);
    if (slash == std::string::npos) return "/";
    std::string p = serverUrl.substr(slash);
    if (p.empty() || p.back() != '/') p.push_back('/');
    return p;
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
    bool trailingSlash = (!rel.empty() && rel.back() == '/');
    std::string encoded;
    size_t pos = 0;
    while (pos <= rel.size()) {
        size_t slash = rel.find('/', pos);
        std::string seg = (slash == std::string::npos) ? rel.substr(pos) : rel.substr(pos, slash - pos);
        if (!seg.empty()) {
            std::string decoded = percentDecodeHref(seg);
            if (decoded == "..") {
                throw StorageException(400, "Invalid path traversal in WebDAV path");
            }
            if (!encoded.empty()) encoded.push_back('/');
            encoded += percentEncodePathSegment(decoded);
        }
        if (slash == std::string::npos) break;
        pos = slash + 1;
    }
    if (trailingSlash && !encoded.empty()) encoded.push_back('/');
    return config_.serverURL + encoded;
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
    auto results = parseWebDAVPropfindXml(resp.body);
    const std::string basePath = percentDecodeHref(extractBasePathFromUrl(config_.serverURL));
    for (auto& item : results) {
        if (!basePath.empty() && basePath != "/" && item.key.rfind(basePath, 0) == 0) {
            item.key.erase(0, basePath.size());
        }
        while (!item.key.empty() && item.key.front() == '/') {
            item.key.erase(item.key.begin());
        }
        if (!config_.pathPrefix.empty() && item.key.rfind(config_.pathPrefix, 0) == 0) {
            item.key.erase(0, config_.pathPrefix.size());
        }
    }
    return results;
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
    std::string_view view(xml);
    std::string_view blockView;
    size_t pos = 0;

    while (findXmlElement(view, "response", pos, blockView, pos)) {
        std::string block(blockView);
        std::string href = extractXmlTag("href", block);
        if (href.empty()) continue;

        std::string decodedHref = percentDecodeHref(href);
        if ((!decodedHref.empty() && decodedHref.back() == '/') ||
            containsCollectionTag(block)) {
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
