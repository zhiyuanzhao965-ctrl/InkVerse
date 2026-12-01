import Foundation
import SwiftSoup

enum WebDAVError: LocalizedError {
    case notConfigured
    case invalidURL
    case httpError(Int)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "请先配置 WebDAV 服务器地址"
        case .invalidURL: return "无效的 WebDAV 地址"
        case .httpError(let code): return "WebDAV 请求失败 (HTTP \(code))"
        case .emptyResponse: return "服务器返回为空"
        }
    }
}

actor WebDAVService {
    static let shared = WebDAVService()

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        self.session = URLSession(configuration: config)
    }

    func listDirectory(config: WebDAVConfig, relativePath: String = "") async throws -> [WebDAVEntry] {
        guard config.isConfigured else { throw WebDAVError.notConfigured }
        let targetURL = try buildURL(config: config, relativePath: relativePath)

        var request = URLRequest(url: targetURL)
        request.httpMethod = "PROPFIND"
        request.setValue("1", forHTTPHeaderField: "Depth")
        request.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        applyAuth(&request, config: config)
        request.httpBody = """
        <?xml version="1.0" encoding="utf-8" ?>
        <D:propfind xmlns:D="DAV:">
            <D:prop>
                <D:resourcetype/>
                <D:getcontentlength/>
                <D:getlastmodified/>
            </D:prop>
        </D:propfind>
        """.data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WebDAVError.httpError(http.statusCode)
        }

        let xmlString = String(decoding: data, as: UTF8.self)
        return parsePropfindXML(xmlString, requestedPath: targetURL.path)
    }

    func downloadFile(config: WebDAVConfig, remotePath: String) async throws -> Data {
        guard config.isConfigured else { throw WebDAVError.notConfigured }
        let targetURL = try buildAbsolutePathURL(config: config, absoluteOrRelativePath: remotePath)
        var request = URLRequest(url: targetURL)
        request.httpMethod = "GET"
        applyAuth(&request, config: config)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WebDAVError.httpError(http.statusCode)
        }
        return data
    }

    func uploadData(config: WebDAVConfig, remotePath: String, data: Data) async throws {
        guard config.isConfigured else { throw WebDAVError.notConfigured }

        // Ensure remote directory exists (best effort)
        if !config.remoteDirectory.isEmpty {
            if let dirURL = try? buildURL(config: config, relativePath: config.remoteDirectory) {
                var mkcol = URLRequest(url: dirURL)
                mkcol.httpMethod = "MKCOL"
                applyAuth(&mkcol, config: config)
                _ = try? await session.data(for: mkcol)
            }
        }

        let targetURL = try buildAbsolutePathURL(config: config, absoluteOrRelativePath: remotePath)
        var request = URLRequest(url: targetURL)
        request.httpMethod = "PUT"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        applyAuth(&request, config: config)

        let (_, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WebDAVError.httpError(http.statusCode)
        }
    }

    // MARK: - Helpers

    private func buildURL(config: WebDAVConfig, relativePath: String) throws -> URL {
        var base = config.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        var rel = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rel.isEmpty && !rel.hasPrefix("/") {
            rel = "/" + rel
        }
        let encodedRel = rel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? rel
        guard let url = URL(string: base + encodedRel) else {
            throw WebDAVError.invalidURL
        }
        return url
    }

    private func buildAbsolutePathURL(config: WebDAVConfig, absoluteOrRelativePath: String) throws -> URL {
        if absoluteOrRelativePath.hasPrefix("http://") || absoluteOrRelativePath.hasPrefix("https://"),
           let url = URL(string: absoluteOrRelativePath) {
            return url
        }
        guard let baseURL = URL(string: config.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw WebDAVError.invalidURL
        }
        if absoluteOrRelativePath.hasPrefix("/") {
            var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
            comps?.path = absoluteOrRelativePath
            if let url = comps?.url { return url }
        }
        return try buildURL(config: config, relativePath: absoluteOrRelativePath)
    }

    private func applyAuth(_ request: inout URLRequest, config: WebDAVConfig) {
        if !config.username.isEmpty || !config.password.isEmpty {
            let credential = "\(config.username):\(config.password)"
            if let data = credential.data(using: .utf8) {
                request.setValue("Basic \(data.base64EncodedString())", forHTTPHeaderField: "Authorization")
            }
        }
    }

    private func parsePropfindXML(_ xml: String, requestedPath: String) -> [WebDAVEntry] {
        guard let doc = try? SwiftSoup.parse(xml, "", Parser.xmlParser()) else { return [] }
        let responses = (try? doc.select("response, d|response, D|response").array()) ?? []

        let normalizedReq = requestedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var entries: [WebDAVEntry] = []

        for resp in responses {
            guard let rawHref = try? resp.select("href, d|href, D|href").first()?.text(),
                  !rawHref.isEmpty else { continue }

            let decodedHref = rawHref.removingPercentEncoding ?? rawHref
            let pathOnly: String
            if let url = URL(string: decodedHref) {
                pathOnly = url.path
            } else {
                pathOnly = decodedHref
            }

            let normalizedHref = pathOnly.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if normalizedHref == normalizedReq {
                continue // Skip self directory entry
            }

            let hasCollection = ((try? resp.select("collection, d|collection, D|collection").isEmpty()) == false)
            let isDir = hasCollection || decodedHref.hasSuffix("/")
            let sizeStr = (try? resp.select("getcontentlength, d|getcontentlength, D|getcontentlength").first()?.text()) ?? "0"
            let modified = (try? resp.select("getlastmodified, d|getlastmodified, D|getlastmodified").first()?.text()) ?? ""
            let name = (pathOnly as NSString).lastPathComponent

            guard !name.isEmpty else { continue }
            entries.append(
                WebDAVEntry(
                    name: name,
                    path: pathOnly,
                    isDirectory: isDir,
                    contentLength: Int64(sizeStr) ?? 0,
                    lastModified: modified
                )
            )
        }

        return entries.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}
