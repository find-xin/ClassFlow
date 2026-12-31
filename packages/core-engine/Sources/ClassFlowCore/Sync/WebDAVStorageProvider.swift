import Foundation

/// WebDAV RFC 4918 StorageProvider supporting mainstream personal cloud storage providers
/// such as Jianguoyun (坚果云), Nextcloud, ownCloud, and local NAS WebDAV servers.
/// Demystifies cloud synchronization by eliminating AK/SK key acquisition hurdles.
public final class WebDAVStorageProvider: StorageProvider, @unchecked Sendable {
    public struct Configuration: Sendable, Codable, Equatable {
        public var serverURL: String    // e.g. "https://dav.jianguoyun.com/dav/"
        public var username: String     // e.g. user@domain.com
        public var password: String     // e.g. application-specific password
        public var pathPrefix: String   // e.g. "ClassFlow/"

        public init(
            serverURL: String = "https://dav.jianguoyun.com/dav/",
            username: String = "",
            password: String = "",
            pathPrefix: String = "ClassFlow/"
        ) {
            var url = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if !url.isEmpty && !url.contains("://") {
                url = "https://" + url
            }
            if !url.isEmpty && !url.hasSuffix("/") {
                url += "/"
            }
            self.serverURL = url
            self.username = username.trimmingCharacters(in: .whitespacesAndNewlines)
            self.password = password.trimmingCharacters(in: .whitespacesAndNewlines)
            var prefix = pathPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
            while prefix.hasPrefix("/") {
                prefix.removeFirst()
            }
            if !prefix.isEmpty && !prefix.hasSuffix("/") {
                prefix += "/"
            }
            self.pathPrefix = prefix.isEmpty ? "ClassFlow/" : prefix
        }
    }

    public let config: Configuration
    private let session: URLSession
    private let basicAuthHeader: String?

    private static let sharedSession: URLSession = makeDefaultSession()
    private static let gmtTimeZone = TimeZone(secondsFromGMT: 0)!
    private static let responseBlockRegex = try! NSRegularExpression(
        pattern: "(?s)<(?:[a-zA-Z0-9_]+:)?response>(.*?)</(?:[a-zA-Z0-9_]+:)?response>",
        options: .caseInsensitive
    )
    private static let collectionTagRegex = try! NSRegularExpression(
        pattern: "<(?:[a-zA-Z0-9_]+:)?collection(?:\\s*/?>|\\s*></)",
        options: .caseInsensitive
    )
    private static let hrefTagRegex = makeTagRegex("href")
    private static let lengthTagRegex = makeTagRegex("getcontentlength")
    private static let modifiedTagRegex = makeTagRegex("getlastmodified")
    private static let etagTagRegex = makeTagRegex("getetag")

    private static func makeTagRegex(_ tag: String) -> NSRegularExpression {
        try! NSRegularExpression(
            pattern: "<(?:[a-zA-Z0-9_]+:)?\(tag)[^>]*>(.*?)</(?:[a-zA-Z0-9_]+:)?\(tag)>",
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        )
    }

    public static func makeDefaultSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        return URLSession(configuration: configuration, delegate: BYOCSessionDelegate(), delegateQueue: nil)
    }

    public init(config: Configuration, session: URLSession? = nil) {
        self.config = config
        self.session = session ?? Self.sharedSession
        let authString = "\(config.username):\(config.password)"
        self.basicAuthHeader = authString.data(using: .utf8).map { "Basic \($0.base64EncodedString())" }
    }

    // MARK: - Validation & Connectivity

    public func validateConfiguration() -> ConfigurationValidationResult {
        var errors: [String] = []
        guard let url = URL(string: config.serverURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            errors.append("无效的 WebDAV 服务器 URL (必须以 http:// 或 https:// 开头)")
            return .invalid(errors)
        }
        if config.username.trimmingCharacters(in: .whitespaces).isEmpty {
            errors.append("WebDAV 用户名/账号不能为空")
        }
        if config.password.trimmingCharacters(in: .whitespaces).isEmpty {
            errors.append("WebDAV 密码/应用授权密码不能为空")
        }
        return errors.isEmpty ? .valid : .invalid(errors)
    }

    public func testConnection() async throws -> ConnectionHealth {
        let validation = validateConfiguration()
        guard validation.isValid else {
            return ConnectionHealth(
                isReachable: false,
                latencyMs: 0,
                bucketAccessible: false,
                message: validation.errorMessages.joined(separator: "; ")
            )
        }

        let start = Date()
        do {
            let fullURL = try buildURL(for: config.pathPrefix)
            var request = URLRequest(url: fullURL)
            request.httpMethod = "PROPFIND"
            request.setValue("0", forHTTPHeaderField: "Depth")
            applyAuthorization(to: &request)

            let (_, response) = try await session.data(for: request)
            let elapsed = Date().timeIntervalSince(start) * 1000

            if let httpResp = response as? HTTPURLResponse {
                if (200...299).contains(httpResp.statusCode) || httpResp.statusCode == 207 {
                    return ConnectionHealth(
                        isReachable: true,
                        latencyMs: elapsed,
                        bucketAccessible: true,
                        message: "WebDAV 服务器连接成功，授权有效 (HTTP \(httpResp.statusCode))"
                    )
                } else if httpResp.statusCode == 404 {
                    // Try to create base folder
                    try await createDirectory(path: config.pathPrefix)
                    return ConnectionHealth(
                        isReachable: true,
                        latencyMs: elapsed,
                        bucketAccessible: true,
                        message: "WebDAV 服务器连接成功，已自动初始化数据目录"
                    )
                } else if httpResp.statusCode == 401 || httpResp.statusCode == 403 {
                    return ConnectionHealth(
                        isReachable: true,
                        latencyMs: elapsed,
                        bucketAccessible: false,
                        message: "WebDAV 账号或密码认证失败 (HTTP \(httpResp.statusCode))"
                    )
                } else {
                    return ConnectionHealth(
                        isReachable: true,
                        latencyMs: elapsed,
                        bucketAccessible: false,
                        message: "WebDAV 服务器响应异常 (HTTP \(httpResp.statusCode))"
                    )
                }
            }

            return ConnectionHealth(
                isReachable: false,
                latencyMs: elapsed,
                bucketAccessible: false,
                message: "未知的网络响应类型"
            )
        } catch {
            return ConnectionHealth(
                isReachable: false,
                latencyMs: 0,
                bucketAccessible: false,
                message: error.localizedDescription
            )
        }
    }

    // MARK: - CRUD Operations

    public func readObject(path: String) async throws -> Data {
        let fullURL = try buildURL(for: path)
        var request = URLRequest(url: fullURL)
        request.httpMethod = "GET"
        applyAuthorization(to: &request)

        let (data, response) = try await session.data(for: request)
        guard let httpResp = response as? HTTPURLResponse else {
            throw NSError(domain: "WebDAVStorageProvider", code: 500, userInfo: [NSLocalizedDescriptionKey: "无效的网络响应"])
        }
        guard (200...299).contains(httpResp.statusCode) else {
            throw NSError(
                domain: "WebDAVStorageProvider",
                code: httpResp.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "读取 WebDAV 对象失败: HTTP \(httpResp.statusCode)"]
            )
        }
        return data
    }

    public func writeObject(path: String, data: Data, metadata: [String: String]?) async throws {
        let fullURL = try buildURL(for: path)
        var request = URLRequest(url: fullURL)
        request.httpMethod = "PUT"
        request.httpBody = data
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        applyAuthorization(to: &request)

        let (_, response) = try await session.data(for: request)
        guard let httpResp = response as? HTTPURLResponse else {
            throw NSError(domain: "WebDAVStorageProvider", code: 500, userInfo: [NSLocalizedDescriptionKey: "无效的网络响应"])
        }

        var effectiveStatusCode = httpResp.statusCode
        // If 404 or 409 parent conflict, create parent folders recursively and retry
        if httpResp.statusCode == 404 || httpResp.statusCode == 409 {
            let parentDir = parentPath(of: path)
            if !parentDir.isEmpty {
                try await createDirectory(path: parentDir)
                // Retry PUT
                let (_, retryResp) = try await session.data(for: request)
                if let retryHttp = retryResp as? HTTPURLResponse {
                    effectiveStatusCode = retryHttp.statusCode
                    if (200...299).contains(retryHttp.statusCode) {
                        return
                    }
                }
            }
        }

        guard (200...299).contains(effectiveStatusCode) || effectiveStatusCode == 201 || effectiveStatusCode == 204 else {
            throw NSError(
                domain: "WebDAVStorageProvider",
                code: effectiveStatusCode,
                userInfo: [NSLocalizedDescriptionKey: "写入 WebDAV 对象失败: HTTP \(effectiveStatusCode)"]
            )
        }
    }

    public func deleteObject(path: String) async throws {
        let fullURL = try buildURL(for: path)
        var request = URLRequest(url: fullURL)
        request.httpMethod = "DELETE"
        applyAuthorization(to: &request)

        let (_, response) = try await session.data(for: request)
        guard let httpResp = response as? HTTPURLResponse else {
            throw NSError(domain: "WebDAVStorageProvider", code: 500, userInfo: [NSLocalizedDescriptionKey: "无效的网络响应"])
        }
        // 404 is considered successfully deleted / idempotent
        guard (200...299).contains(httpResp.statusCode) || httpResp.statusCode == 404 else {
            throw NSError(
                domain: "WebDAVStorageProvider",
                code: httpResp.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "删除 WebDAV 对象失败: HTTP \(httpResp.statusCode)"]
            )
        }
    }

    public func listObjects(prefix: String) async throws -> [StorageObjectSummary] {
        let fullURL = try buildURL(for: prefix)
        var request = URLRequest(url: fullURL)
        request.httpMethod = "PROPFIND"
        request.setValue("1", forHTTPHeaderField: "Depth")
        request.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        applyAuthorization(to: &request)

        let (data, response) = try await session.data(for: request)
        guard let httpResp = response as? HTTPURLResponse else {
            throw NSError(domain: "WebDAVStorageProvider", code: 500, userInfo: [NSLocalizedDescriptionKey: "无效的网络响应"])
        }
        if httpResp.statusCode == 404 {
            return []
        }
        guard (200...299).contains(httpResp.statusCode) || httpResp.statusCode == 207 else {
            throw NSError(
                domain: "WebDAVStorageProvider",
                code: httpResp.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "列举 WebDAV 对象失败: HTTP \(httpResp.statusCode)"]
            )
        }

        guard let xmlString = String(data: data, encoding: .utf8) else {
            return []
        }

        return parseWebDAVPropfindXML(xmlString, basePath: prefix)
    }

    public func getObjectMetadata(path: String) async throws -> StorageObjectMetadata {
        let fullURL = try buildURL(for: path)
        var request = URLRequest(url: fullURL)
        request.httpMethod = "HEAD"
        applyAuthorization(to: &request)

        let (_, response) = try await session.data(for: request)
        guard let httpResp = response as? HTTPURLResponse else {
            throw NSError(domain: "WebDAVStorageProvider", code: 500, userInfo: [NSLocalizedDescriptionKey: "无效的网络响应"])
        }
        guard (200...299).contains(httpResp.statusCode) else {
            throw NSError(
                domain: "WebDAVStorageProvider",
                code: httpResp.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "获取 WebDAV 元数据失败: HTTP \(httpResp.statusCode)"]
            )
        }

        let length = httpResp.expectedContentLength
        let contentType = httpResp.value(forHTTPHeaderField: "Content-Type")
        var lastModified: Date? = nil
        if let lmStr = httpResp.value(forHTTPHeaderField: "Last-Modified") {
            lastModified = FastISODate.parseDate(
                lmStr,
                format: "EEE, dd MMM yyyy HH:mm:ss zzz",
                timeZone: Self.gmtTimeZone
            )
        }

        return StorageObjectMetadata(
            size: max(0, length),
            lastModified: lastModified,
            contentType: contentType,
            customMetadata: [:]
        )
    }

    // MARK: - Directory Helper (MKCOL)

    public func createDirectory(path: String) async throws {
        var normalized = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let cleanPrefix = config.pathPrefix.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !cleanPrefix.isEmpty {
            if normalized.isEmpty {
                normalized = cleanPrefix
            } else if normalized != cleanPrefix && !normalized.hasPrefix(cleanPrefix + "/") {
                normalized = cleanPrefix + "/" + normalized
            }
        }
        let segments = normalized.split(separator: "/").map(String.init)
        guard !segments.isEmpty else { return }

        var cumulative = ""
        for segment in segments {
            cumulative += segment + "/"
            let fullURL = try buildURL(for: cumulative)
            var request = URLRequest(url: fullURL)
            request.httpMethod = "MKCOL"
            applyAuthorization(to: &request)

            let (_, response) = try await session.data(for: request)
            if let httpResp = response as? HTTPURLResponse {
                // 201 Created, 405 Method Not Allowed (already exists), 200 OK
                if httpResp.statusCode == 201 || httpResp.statusCode == 405 || httpResp.statusCode == 200 {
                    continue
                }
            }
        }
    }

    // MARK: - Internal Helpers

    private func applyAuthorization(to request: inout URLRequest) {
        guard let basicAuthHeader else { return }
        request.setValue(basicAuthHeader, forHTTPHeaderField: "Authorization")
    }

    private func buildURL(for relativePath: String) throws -> URL {
        let cleanBase = config.serverURL.hasSuffix("/") ? config.serverURL : config.serverURL + "/"
        guard URL(string: cleanBase) != nil else {
            throw NSError(
                domain: "WebDAVStorageProvider",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "无效的 WebDAV 服务器地址"]
            )
        }
        var cleanRel = relativePath
        while cleanRel.hasPrefix("/") {
            cleanRel.removeFirst()
        }
        let prefix = config.pathPrefix // Guaranteed non-empty and ends with "/"
        let cleanPrefixNoSlash = prefix.hasSuffix("/") ? String(prefix.dropLast()) : prefix
        let effectiveRel: String
        if cleanRel.isEmpty {
            effectiveRel = prefix
        } else if cleanRel == cleanPrefixNoSlash || cleanRel.hasPrefix(prefix) {
            effectiveRel = cleanRel
        } else {
            effectiveRel = prefix + cleanRel
        }
        let hadTrailingSlash = effectiveRel.hasSuffix("/")
        let segments = effectiveRel.split(separator: "/", omittingEmptySubsequences: true)
        if segments.contains("..") {
            throw NSError(
                domain: "WebDAVStorageProvider",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "非法的 WebDAV 路径"]
            )
        }
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))
        let encodedSegments = segments.map { segment -> String in
            let decoded = segment.removingPercentEncoding ?? String(segment)
            return decoded.addingPercentEncoding(withAllowedCharacters: allowed) ?? String(segment)
        }
        var encodedRel = encodedSegments.joined(separator: "/")
        if hadTrailingSlash && !encodedRel.isEmpty {
            encodedRel += "/"
        }
        guard let finalURL = URL(string: cleanBase + encodedRel) else {
            throw NSError(
                domain: "WebDAVStorageProvider",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "无法构建有效的 WebDAV 请求 URL"]
            )
        }
        return finalURL
    }

    private func parentPath(of path: String) -> String {
        let components = path.split(separator: "/")
        guard components.count > 1 else { return "" }
        return components.dropLast().joined(separator: "/") + "/"
    }

    /// Fast regex-based XML parser for standard RFC 4918 multistatus responses.
    private func parseWebDAVPropfindXML(_ xml: String, basePath: String) -> [StorageObjectSummary] {
        var summaries: [StorageObjectSummary] = []
        let nsString = xml as NSString
        let matches = Self.responseBlockRegex.matches(
            in: xml,
            options: [],
            range: NSRange(location: 0, length: nsString.length)
        )

        for match in matches {
            guard match.numberOfRanges > 1 else { continue }
            let block = nsString.substring(with: match.range(at: 1))

            // Ignore collection / directory responses
            let blockRange = NSRange(location: 0, length: (block as NSString).length)
            if Self.collectionTagRegex.firstMatch(in: block, options: [], range: blockRange) != nil
                || block.range(of: "<iscollection>1", options: .caseInsensitive) != nil {
                continue
            }

            // Extract href
            let href = extractXMLTag(using: Self.hrefTagRegex, from: block) ?? ""
            if href.isEmpty { continue }

            // Extract content length
            let lengthStr = extractXMLTag(using: Self.lengthTagRegex, from: block) ?? "0"
            let size = Int64(lengthStr) ?? 0

            // Extract last modified
            var lastModified: Date? = nil
            if let lmStr = extractXMLTag(using: Self.modifiedTagRegex, from: block) {
                lastModified = FastISODate.parseDate(
                    lmStr,
                    format: "EEE, dd MMM yyyy HH:mm:ss zzz",
                    timeZone: Self.gmtTimeZone
                )
            }

            // Clean key name relative to serverURL + pathPrefix so subsequent readObject calls never double-prefix
            var key = (URL(string: href)?.path ?? href).removingPercentEncoding ?? href
            if let serverPathRaw = URL(string: config.serverURL)?.path {
                let serverPath = serverPathRaw.hasSuffix("/") ? serverPathRaw : serverPathRaw + "/"
                if key.hasPrefix(serverPath) {
                    key.removeFirst(serverPath.count)
                }
            }
            while key.hasPrefix("/") {
                key.removeFirst()
            }
            if key.hasPrefix(config.pathPrefix) {
                key.removeFirst(config.pathPrefix.count)
            }

            summaries.append(StorageObjectSummary(
                key: key,
                size: size,
                lastModified: lastModified,
                etag: extractXMLTag(using: Self.etagTagRegex, from: block)
            ))
        }

        return summaries
    }

    private func extractXMLTag(using regex: NSRegularExpression, from text: String) -> String? {
        let ns = text as NSString
        if let match = regex.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)), match.numberOfRanges > 1 {
            return ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }
}
