import Foundation

enum MediaType: String, Codable, CaseIterable, Identifiable {
    case novel
    case manga

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .novel: return "小说"
        case .manga: return "漫画"
        }
    }

    var systemImage: String {
        switch self {
        case .novel: return "book.closed.fill"
        case .manga: return "photo.stack.fill"
        }
    }
}

enum SourceOrigin: String, Codable {
    case localTXT
    case localEPUB
    case localCBZ
    case localPDF
    case localMarkdown
    case localHTML
    case localRTF
    case localDOCX
    case localFB2
    case customRule
    case opds

    var badgeText: String {
        switch self {
        case .localTXT: return "TXT"
        case .localEPUB: return "EPUB"
        case .localCBZ: return "CBZ"
        case .localPDF: return "PDF"
        case .localMarkdown: return "MD"
        case .localHTML: return "HTML"
        case .localRTF: return "RTF"
        case .localDOCX: return "DOCX"
        case .localFB2: return "FB2"
        case .customRule: return "在线源"
        case .opds: return "OPDS"
        }
    }
}

struct Chapter: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var index: Int
    /// Remote URL (for online rule sources) or relative path inside extracted local archive
    var url: String
    /// Optional inline text for lightweight local chapters
    var localText: String?
    /// Optional local image paths (relative to book folder) for local CBZ chapters
    var localImagePaths: [String]?

    init(
        id: String = UUID().uuidString,
        title: String,
        index: Int,
        url: String = "",
        localText: String? = nil,
        localImagePaths: [String]? = nil
    ) {
        self.id = id
        self.title = title
        self.index = index
        self.url = url
        self.localText = localText
        self.localImagePaths = localImagePaths
    }
}

struct MediaItem: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var author: String
    var summary: String
    var mediaType: MediaType
    var origin: SourceOrigin

    /// Remote cover URL or local file path relative to Documents/InkVerseData
    var coverURL: String?
    var localCoverPath: String?

    /// Folder name under Documents/InkVerseData/Books/<localFolderName> for local books
    var localFolderName: String?

    /// Online rule source linkage
    var ruleSourceID: String?
    var bookURL: String?
    var tocURL: String?

    /// Chapters list
    var chapters: [Chapter]

    /// Reading progress
    var lastChapterIndex: Int
    var lastPageIndex: Int
    var lastScrollProgress: Double
    var lastReadAt: Date?
    var addedAt: Date
    var isFavorite: Bool
    var tags: [String]

    init(
        id: String = UUID().uuidString,
        title: String,
        author: String = "未知作者",
        summary: String = "",
        mediaType: MediaType,
        origin: SourceOrigin,
        coverURL: String? = nil,
        localCoverPath: String? = nil,
        localFolderName: String? = nil,
        ruleSourceID: String? = nil,
        bookURL: String? = nil,
        tocURL: String? = nil,
        chapters: [Chapter] = [],
        lastChapterIndex: Int = 0,
        lastPageIndex: Int = 0,
        lastScrollProgress: Double = 0,
        lastReadAt: Date? = nil,
        addedAt: Date = Date(),
        isFavorite: Bool = false,
        tags: [String] = []
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.summary = summary
        self.mediaType = mediaType
        self.origin = origin
        self.coverURL = coverURL
        self.localCoverPath = localCoverPath
        self.localFolderName = localFolderName
        self.ruleSourceID = ruleSourceID
        self.bookURL = bookURL
        self.tocURL = tocURL
        self.chapters = chapters
        self.lastChapterIndex = lastChapterIndex
        self.lastPageIndex = lastPageIndex
        self.lastScrollProgress = lastScrollProgress
        self.lastReadAt = lastReadAt
        self.addedAt = addedAt
        self.isFavorite = isFavorite
        self.tags = tags
    }

    var progressDescription: String {
        if origin == .localPDF {
            let total = max(1, chapters.count)
            let current = min(max(lastPageIndex + 1, 1), total)
            return "第 \(current) / \(total) 页"
        }
        guard !chapters.isEmpty else { return "暂无章节" }
        let current = min(max(lastChapterIndex + 1, 1), chapters.count)
        return "第 \(current) / \(chapters.count) 章"
    }
}

struct SearchResultItem: Identifiable, Hashable {
    let id: String
    let title: String
    let author: String
    let summary: String
    let coverURL: String?
    let bookURL: String
    let mediaType: MediaType
    let ruleSourceID: String
    let ruleSourceName: String

    init(
        id: String = UUID().uuidString,
        title: String,
        author: String = "未知作者",
        summary: String = "",
        coverURL: String? = nil,
        bookURL: String,
        mediaType: MediaType,
        ruleSourceID: String,
        ruleSourceName: String
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.summary = summary
        self.coverURL = coverURL
        self.bookURL = bookURL
        self.mediaType = mediaType
        self.ruleSourceID = ruleSourceID
        self.ruleSourceName = ruleSourceName
    }
}
