import Foundation
import SwiftSoup

enum OPDSError: LocalizedError {
    case invalidURL
    case httpError(Int)
    case parseError

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的 OPDS 地址"
        case .httpError(let code): return "OPDS 请求失败 (HTTP \(code))"
        case .parseError: return "OPDS XML 解析失败"
        }
    }
}

actor OPDSService {
    static let shared = OPDSService()

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        self.session = URLSession(configuration: config)
    }

    func fetchFeed(urlString: String, username: String = "", password: String = "") async throws -> OPDSFeed {
        guard let url = URL(string: urlString) else { throw OPDSError.invalidURL }
        var request = URLRequest(url: url)
        request.setValue("InkVerse/1.0 (OPDS)", forHTTPHeaderField: "User-Agent")
        applyAuth(&request, username: username, password: password)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw OPDSError.httpError(http.statusCode)
        }

        let finalURL = response.url?.absoluteString ?? urlString
        let xml = String(decoding: data, as: UTF8.self)
        guard let doc = try? SwiftSoup.parse(xml, finalURL, Parser.xmlParser()) else {
            throw OPDSError.parseError
        }

        let feedTitle = (try? doc.select("title").first()?.text()) ?? "OPDS 书库"
        var nextURL: String?
        var searchTemplateURL: String?

        if let feedLinks = try? doc.select("feed > link").array() {
            for link in feedLinks {
                let rel = (try? link.attr("rel")) ?? ""
                let href = ((try? link.attr("href")) ?? "").replacingOccurrences(of: "&amp;", with: "&")
                guard !href.isEmpty else { continue }
                if rel == "next" {
                    nextURL = resolveURL(href, base: finalURL)
                } else if rel == "search" && ((try? link.attr("type"))?.contains("atom") == true) {
                    searchTemplateURL = resolveURL(href, base: finalURL)
                }
            }
        }

        let rawEntries = (try? doc.select("entry").array()) ?? []
        var entries: [OPDSEntry] = []

        for entryEl in rawEntries {
            let id = (try? entryEl.select("id").first()?.text()) ?? UUID().uuidString
            let title = (try? entryEl.select("title").first()?.text()) ?? "未命名"
            let author = (try? entryEl.select("author name").first()?.text()) ?? ""
            let summary = (try? entryEl.select("summary, content").first()?.text()) ?? ""

            var thumbnailURL: String?
            var subsectionURL: String?
            var acquisitions: [OPDSLink] = []

            let links = (try? entryEl.select("link").array()) ?? []
            for link in links {
                let href = ((try? link.attr("href")) ?? "").replacingOccurrences(of: "&amp;", with: "&")
                let rel = (try? link.attr("rel")) ?? ""
                let type = (try? link.attr("type")) ?? ""
                let linkTitle = try? link.attr("title")
                guard !href.isEmpty else { continue }
                let resolved = resolveURL(href, base: finalURL)

                let isBookMime = type.contains("epub")
                    || type.contains("pdf")
                    || type.contains("cbz")
                    || type.contains("zip")
                    || type.contains("text/plain")

                if rel.contains("image") || rel.contains("thumbnail") || type.hasPrefix("image/") {
                    if thumbnailURL == nil { thumbnailURL = resolved }
                } else if rel.contains("acquisition") || rel == "enclosure" || isBookMime {
                    acquisitions.append(OPDSLink(href: resolved, rel: rel, type: type, title: linkTitle))
                } else if rel == "subsection" || type.contains("atom+xml") || rel.contains("opds-spec.org") {
                    if subsectionURL == nil { subsectionURL = resolved }
                }
            }

            entries.append(
                OPDSEntry(
                    id: id,
                    title: title,
                    author: author,
                    summary: summary,
                    thumbnailURL: thumbnailURL,
                    subsectionURL: subsectionURL,
                    acquisitionLinks: acquisitions
                )
            )
        }

        return OPDSFeed(
            title: feedTitle,
            entries: entries,
            nextURL: nextURL,
            searchTemplateURL: searchTemplateURL
        )
    }

    func downloadBook(from urlString: String, username: String = "", password: String = "") async throws -> (Data, String?) {
        guard let url = URL(string: urlString) else { throw OPDSError.invalidURL }
        var request = URLRequest(url: url)
        applyAuth(&request, username: username, password: password)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw OPDSError.httpError(http.statusCode)
        }
        return (data, response.suggestedFilename)
    }

    private func applyAuth(_ request: inout URLRequest, username: String, password: String) {
        if !username.isEmpty || !password.isEmpty {
            let cred = "\(username):\(password)"
            if let data = cred.data(using: .utf8) {
                request.setValue("Basic \(data.base64EncodedString())", forHTTPHeaderField: "Authorization")
            }
        }
    }

    private func resolveURL(_ raw: String, base: String) -> String {
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") { return raw }
        guard let baseURL = URL(string: base),
              let resolved = URL(string: raw, relativeTo: baseURL)?.absoluteURL else {
            return raw
        }
        return resolved.absoluteString
    }
}
