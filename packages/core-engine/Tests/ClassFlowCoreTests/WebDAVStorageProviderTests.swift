import Foundation
import Testing
@testable import ClassFlowCore

@Suite("WebDAVStorageProviderTests", .serialized)
struct WebDAVStorageProviderTests {

    @Test("Validate configuration with various URLs and credentials")
    func testConfigurationValidation() {
        // Missing URL
        let invalid1 = WebDAVStorageProvider.Configuration(serverURL: "", username: "user", password: "pwd")
        let provider1 = WebDAVStorageProvider(config: invalid1)
        #expect(!provider1.validateConfiguration().isValid)

        // Invalid scheme
        let invalid2 = WebDAVStorageProvider.Configuration(serverURL: "ftp://example.com/dav/", username: "user", password: "pwd")
        let provider2 = WebDAVStorageProvider(config: invalid2)
        #expect(!provider2.validateConfiguration().isValid)

        // Missing username
        let invalid3 = WebDAVStorageProvider.Configuration(serverURL: "https://dav.jianguoyun.com/dav/", username: "", password: "pwd")
        let provider3 = WebDAVStorageProvider(config: invalid3)
        #expect(!provider3.validateConfiguration().isValid)

        // Valid configuration
        let valid = WebDAVStorageProvider.Configuration(
            serverURL: "https://dav.jianguoyun.com/dav/",
            username: "student@university.edu.cn",
            password: "application-password-1234",
            pathPrefix: "ClassFlow/"
        )
        let providerValid = WebDAVStorageProvider(config: valid)
        let res = providerValid.validateConfiguration()
        #expect(res.isValid)
        #expect(res.errorMessages.isEmpty)
    }

    @Test("Test Mock URLSession WebDAV CRUD operations")
    func testMockURLSessionWebDAVOperations() async throws {
        // Setup mock URLProtocol
        MockURLProtocol.reset()

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)

        let providerConfig = WebDAVStorageProvider.Configuration(
            serverURL: "https://dav.example.com/dav/",
            username: "alice",
            password: "secretpassword",
            pathPrefix: "ClassFlow/"
        )
        let provider = WebDAVStorageProvider(config: providerConfig, session: session)

        // 1. Test testConnection()
        MockURLProtocol.requestHandler = { request in
            #expect(request.httpMethod == "PROPFIND")
            #expect(request.value(forHTTPHeaderField: "Depth") == "0")
            let auth = request.value(forHTTPHeaderField: "Authorization") ?? ""
            #expect(auth.starts(with: "Basic "))

            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 207,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }

        let health = try await provider.testConnection()
        #expect(health.isReachable)
        #expect(health.bucketAccessible)

        // 2. Test writeObject() PUT
        let testPayload = "hello world classflow".data(using: .utf8)!
        MockURLProtocol.requestHandler = { request in
            #expect(request.httpMethod == "PUT")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }

        try await provider.writeObject(path: "manifest.json", data: testPayload, metadata: nil)

        // 3. Test readObject() GET
        MockURLProtocol.requestHandler = { request in
            #expect(request.httpMethod == "GET")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, testPayload)
        }

        let downloaded = try await provider.readObject(path: "manifest.json")
        #expect(downloaded == testPayload)

        // 4. Test listObjects() PROPFIND
        let propfindXML = """
        <?xml version="1.0" encoding="utf-8"?>
        <D:multistatus xmlns:D="DAV:">
            <D:response>
                <D:href>/dav/ClassFlow/</D:href>
                <D:propstat>
                    <D:prop>
                        <D:resourcetype><D:collection/></D:resourcetype>
                    </D:prop>
                    <D:status>HTTP/1.1 200 OK</D:status>
                </D:propstat>
            </D:response>
            <D:response>
                <D:href>/dav/ClassFlow/manifest.json</D:href>
                <D:propstat>
                    <D:prop>
                        <D:getcontentlength>1280</D:getcontentlength>
                        <D:getlastmodified>Wed, 14 Oct 2026 12:00:00 GMT</D:getlastmodified>
                        <D:getetag>"abcd1234efgh"</D:getetag>
                    </D:prop>
                    <D:status>HTTP/1.1 200 OK</D:status>
                </D:propstat>
            </D:response>
        </D:multistatus>
        """

        MockURLProtocol.requestHandler = { request in
            #expect(request.httpMethod == "PROPFIND")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 207,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, propfindXML.data(using: .utf8)!)
        }

        let objects = try await provider.listObjects(prefix: "ClassFlow/")
        #expect(objects.count == 1)
        #expect(objects.first?.size == 1280)
        #expect(objects.first?.etag == "\"abcd1234efgh\"")
        #expect(objects.first?.key.contains("manifest.json") == true)
    }

    @Test("Nested WebDAV writes recursively create MKCOL folders and retry PUT")
    func testNestedDirectoryCreationAndRetry() async throws {
        MockURLProtocol.reset()

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        let provider = WebDAVStorageProvider(
            config: WebDAVStorageProvider.Configuration(
                serverURL: "https://dav.example.com/dav/",
                username: "alice",
                password: "secretpassword",
                pathPrefix: "ClassFlow/"
            ),
            session: session
        )

        let recorder = WebDAVRequestRecorder()
        MockURLProtocol.requestHandler = { request in
            let attempt = recorder.record(request)
            let status: Int
            if request.httpMethod == "PUT" {
                status = attempt == 1 ? 404 : 201
            } else if request.httpMethod == "MKCOL" {
                status = 201
            } else {
                status = 200
            }
            return (
                HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!,
                Data()
            )
        }

        try await provider.writeObject(
            path: "devices/dev_mac/revisions/000001_op.json",
            data: Data("revision".utf8),
            metadata: nil
        )

        #expect(recorder.snapshot == [
            "PUT /dav/ClassFlow/devices/dev_mac/revisions/000001_op.json",
            "MKCOL /dav/ClassFlow",
            "MKCOL /dav/ClassFlow/devices",
            "MKCOL /dav/ClassFlow/devices/dev_mac",
            "MKCOL /dav/ClassFlow/devices/dev_mac/revisions",
            "PUT /dav/ClassFlow/devices/dev_mac/revisions/000001_op.json"
        ])
    }

    @Test("PROPFIND keys strip server path and prefix exactly once")
    func testListObjectsKeyNormalizationAvoidsDoublePrefix() async throws {
        MockURLProtocol.reset()

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        let provider = WebDAVStorageProvider(
            config: WebDAVStorageProvider.Configuration(
                serverURL: "https://example.com/remote.php/dav/",
                username: "alice",
                password: "secretpassword",
                pathPrefix: "ClassFlow/"
            ),
            session: session
        )

        let propfindXML = """
        <?xml version="1.0" encoding="utf-8"?>
        <D:multistatus xmlns:D="DAV:">
            <D:response>
                <D:href>/remote.php/dav/ClassFlow/</D:href>
                <D:propstat>
                    <D:prop>
                        <D:resourcetype><D:collection/></D:resourcetype>
                    </D:prop>
                    <D:status>HTTP/1.1 200 OK</D:status>
                </D:propstat>
            </D:response>
            <D:response>
                <D:href>/remote.php/dav/ClassFlow/manifest.json</D:href>
                <D:propstat>
                    <D:prop>
                        <D:getcontentlength>128</D:getcontentlength>
                        <D:getetag>"manifest-etag"</D:getetag>
                    </D:prop>
                    <D:status>HTTP/1.1 200 OK</D:status>
                </D:propstat>
            </D:response>
            <D:response>
                <D:href>/remote.php/dav/ClassFlow/devices/dev_mac/revisions/000001_op.json</D:href>
                <D:propstat>
                    <D:prop>
                        <D:getcontentlength>2048</D:getcontentlength>
                        <D:getetag>"revision-etag"</D:getetag>
                    </D:prop>
                    <D:status>HTTP/1.1 200 OK</D:status>
                </D:propstat>
            </D:response>
        </D:multistatus>
        """

        let recorder = WebDAVRequestRecorder()
        MockURLProtocol.requestHandler = { request in
            recorder.record(request)
            if request.httpMethod == "PROPFIND" {
                return (
                    HTTPURLResponse(url: request.url!, statusCode: 207, httpVersion: nil, headerFields: nil)!,
                    propfindXML.data(using: .utf8)!
                )
            }
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data("ok".utf8)
            )
        }

        let objects = try await provider.listObjects(prefix: "ClassFlow/")
        #expect(objects.map(\.key).sorted() == [
            "devices/dev_mac/revisions/000001_op.json",
            "manifest.json"
        ])

        // Keys returned by listObjects must be directly consumable by readObject without re-prefixing.
        _ = try await provider.readObject(path: "manifest.json")
        #expect(recorder.snapshot.last == "GET /remote.php/dav/ClassFlow/manifest.json")
    }
}

// MARK: - Mock URL Protocol for WebDAV Tests

private final class WebDAVRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []
    private var putAttempts = 0

    func record(_ request: URLRequest) -> Int {
        lock.withLock {
            let method = request.httpMethod ?? ""
            entries.append("\(method) \(request.url?.path ?? "")")
            if method == "PUT" {
                putAttempts += 1
            }
            return putAttempts
        }
    }

    var snapshot: [String] {
        lock.withLock { entries }
    }
}

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    static func reset() {
        requestHandler = nil
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = MockURLProtocol.requestHandler else {
            client?.urlProtocol(self, didFailWithError: NSError(domain: "MockURLProtocol", code: 500))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
