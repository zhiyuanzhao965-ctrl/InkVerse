import Foundation
import SwiftUI

enum MediaType: String, Codable, CaseIterable, Identifiable {
    case novel

    var id: String { rawValue }

    var displayName: String { "书籍" }
    var systemImage: String { "book.closed.fill" }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "novel"
        self = MediaType(rawValue: raw) ?? .novel
    }
}

struct BookCategory: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var iconName: String
    var colorName: String
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        name: String,
        iconName: String = "folder.fill",
        colorName: String = "indigo",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.colorName = colorName
        self.createdAt = createdAt
    }

    var swiftUIColor: Color {
        Self.color(for: colorName)
    }

    static func color(for name: String) -> Color {
        switch name {
        case "indigo": return .indigo
        case "blue": return .blue
        case "teal": return .teal
        case "green": return .green
        case "orange": return .orange
        case "pink": return .pink
        case "purple": return .purple
        case "brown": return .brown
        default: return .indigo
        }
    }

    static let availableColors: [(name: String, label: String)] = [
        ("indigo", "靛蓝"),
        ("blue", "海蓝"),
        ("teal", "青绿"),
        ("green", "森绿"),
        ("orange", "暖橙"),
        ("pink", "玫红"),
        ("purple", "紫罗兰"),
        ("brown", "暖棕")
    ]

    static let availableIcons: [String] = [
        "graduationcap.fill",
        "chevron.left.forwardslash.chevron.right",
        "book.closed.fill",
        "doc.text.fill",
        "wrench.and.screwdriver.fill",
        "lightbulb.fill",
        "globe.asia.australia.fill",
        "chart.bar.fill",
        "brain.head.profile",
        "sparkles",
        "folder.fill",
        "star.fill"
    ]

    static let defaultCategories: [BookCategory] = [
        BookCategory(id: "cat-study", name: "专业教材", iconName: "graduationcap.fill", colorName: "indigo"),
        BookCategory(id: "cat-tech", name: "技术文档", iconName: "chevron.left.forwardslash.chevron.right", colorName: "blue"),
        BookCategory(id: "cat-lit", name: "文学经典", iconName: "book.closed.fill", colorName: "teal"),
        BookCategory(id: "cat-ref", name: "工具参考", iconName: "wrench.and.screwdriver.fill", colorName: "orange"),
        BookCategory(id: "cat-casual", name: "随身读物", iconName: "sparkles", colorName: "purple")
    ]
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
        case .localCBZ: return "ZIP"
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
    var url: String
    var localText: String?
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

    var coverURL: String?
    var localCoverPath: String?
    var localFolderName: String?

    var ruleSourceID: String?
    var bookURL: String?
    var tocURL: String?

    var chapters: [Chapter]

    var lastChapterIndex: Int
    var lastPageIndex: Int
    var lastScrollProgress: Double
    var lastReadAt: Date?
    var addedAt: Date
    var isFavorite: Bool
    var tags: [String]
    /// Optional user-assigned manual category ID
    var categoryID: String?

    init(
        id: String = UUID().uuidString,
        title: String,
        author: String = "未知作者",
        summary: String = "",
        mediaType: MediaType = .novel,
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
        tags: [String] = [],
        categoryID: String? = nil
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
        self.categoryID = categoryID
    }

    var progressFraction: Double {
        let total = max(1, chapters.count)
        if origin == .localPDF {
            return min(1.0, Double(lastPageIndex + 1) / Double(total))
        }
        return min(1.0, Double(lastChapterIndex + 1) / Double(total))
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
        mediaType: MediaType = .novel,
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
