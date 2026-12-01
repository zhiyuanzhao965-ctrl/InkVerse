import Foundation

struct WebDAVConfig: Codable, Equatable {
    var serverURL: String = ""
    var username: String = ""
    var password: String = ""
    var remoteDirectory: String = "/InkVerse"

    var isConfigured: Bool {
        !serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct WebDAVEntry: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let isDirectory: Bool
    let contentLength: Int64
    let lastModified: String

    init(name: String, path: String, isDirectory: Bool, contentLength: Int64 = 0, lastModified: String = "") {
        self.id = path
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
        self.contentLength = contentLength
        self.lastModified = lastModified
    }

    var isSupportedBook: Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return ["pdf", "txt", "epub", "cbz", "zip", "md", "markdown", "html", "htm", "rtf", "docx", "fb2"].contains(ext)
    }
}

struct OPDSServer: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var feedURL: String
    var username: String
    var password: String

    init(
        id: String = UUID().uuidString,
        name: String,
        feedURL: String,
        username: String = "",
        password: String = ""
    ) {
        self.id = id
        self.name = name
        self.feedURL = feedURL
        self.username = username
        self.password = password
    }
}

struct OPDSLink: Hashable {
    let href: String
    let rel: String
    let type: String
    let title: String?
}

struct OPDSEntry: Identifiable, Hashable {
    let id: String
    let title: String
    let author: String
    let summary: String
    let thumbnailURL: String?
    let subsectionURL: String?
    let acquisitionLinks: [OPDSLink]

    var isNavigation: Bool {
        subsectionURL != nil && acquisitionLinks.isEmpty
    }
}

struct OPDSFeed {
    let title: String
    let entries: [OPDSEntry]
    let nextURL: String?
    let searchTemplateURL: String?
}
