import Foundation
import PDFKit
import SwiftSoup
import UIKit
import ZIPFoundation

enum LocalImportError: LocalizedError {
    case unsupportedFormat(String)
    case unreadableFile
    case emptyArchive

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext):
            return "不支持的文件格式：.\(ext)（支持 PDF / EPUB / TXT / CBZ / ZIP / MD / HTML / RTF / DOCX / FB2 / 图片）"
        case .unreadableFile:
            return "无法读取该文件内容"
        case .emptyArchive:
            return "文件中未找到可阅读的章节或图片"
        }
    }
}

struct LocalFileImporter {
    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "heic", "bmp"]

    static func importFile(from sourceURL: URL, booksDirectory: URL) async throws -> MediaItem {
        try await Task.detached(priority: .userInitiated) {
            let needsSecurityScope = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if needsSecurityScope {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }

            let ext = sourceURL.pathExtension.lowercased()
            let baseTitle = sourceURL.deletingPathExtension().lastPathComponent
            let folderName = UUID().uuidString
            let destFolder = booksDirectory.appendingPathComponent(folderName, isDirectory: true)
            try FileManager.default.createDirectory(at: destFolder, withIntermediateDirectories: true)

            do {
                switch ext {
                case "pdf":
                    return try importPDF(from: sourceURL, fallbackTitle: baseTitle, folderName: folderName, destFolder: destFolder)
                case "txt":
                    return try importTXT(from: sourceURL, title: baseTitle, folderName: folderName, destFolder: destFolder)
                case "md", "markdown":
                    return try importMarkdown(from: sourceURL, title: baseTitle, folderName: folderName, destFolder: destFolder)
                case "html", "htm":
                    return try importHTML(from: sourceURL, fallbackTitle: baseTitle, folderName: folderName, destFolder: destFolder)
                case "rtf":
                    return try importRTF(from: sourceURL, title: baseTitle, folderName: folderName, destFolder: destFolder)
                case "docx":
                    return try importDOCX(from: sourceURL, title: baseTitle, folderName: folderName, destFolder: destFolder)
                case "fb2":
                    return try importFB2(from: sourceURL, fallbackTitle: baseTitle, folderName: folderName, destFolder: destFolder)
                case "epub":
                    return try importEPUB(from: sourceURL, fallbackTitle: baseTitle, folderName: folderName, destFolder: destFolder)
                case "cbz", "zip":
                    return try importCBZ(from: sourceURL, title: baseTitle, folderName: folderName, destFolder: destFolder)
                default:
                    if imageExtensions.contains(ext) {
                        return try importSingleImage(from: sourceURL, title: baseTitle, folderName: folderName, destFolder: destFolder)
                    }
                    throw LocalImportError.unsupportedFormat(ext)
                }
            } catch {
                try? FileManager.default.removeItem(at: destFolder)
                throw error
            }
        }.value
    }

    // MARK: - PDF Import (Native PDFKit + Cover Thumbnail)

    private static func importPDF(
        from sourceURL: URL,
        fallbackTitle: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let destPDF = destFolder.appendingPathComponent("document.pdf")
        try FileManager.default.copyItem(at: sourceURL, to: destPDF)

        guard let doc = PDFDocument(url: destPDF), doc.pageCount > 0 else {
            throw LocalImportError.unreadableFile
        }

        let attrs = doc.documentAttributes
        let metaTitle = (attrs?[PDFDocumentAttribute.titleAttribute] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let metaAuthor = (attrs?[PDFDocumentAttribute.authorAttribute] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let title = (metaTitle?.isEmpty == false) ? metaTitle! : fallbackTitle
        let author = (metaAuthor?.isEmpty == false) ? metaAuthor! : "PDF 文档"

        // Render first page as cover thumbnail
        var localCoverPath: String?
        if let firstPage = doc.page(at: 0) {
            let thumb = firstPage.thumbnail(of: CGSize(width: 480, height: 720), for: .mediaBox)
            if let jpeg = thumb.jpegData(compressionQuality: 0.82) {
                let coverURL = destFolder.appendingPathComponent("cover.jpg")
                try? jpeg.write(to: coverURL, options: .atomic)
                localCoverPath = "cover.jpg"
            }
        }

        // Represent pages in chapters array so progress & total page count work seamlessly
        let chapters = (0..<doc.pageCount).map { idx in
            Chapter(title: "第 \(idx + 1) 页", index: idx, url: "document.pdf")
        }

        return MediaItem(
            title: title,
            author: author,
            summary: "共 \(doc.pageCount) 页 · PDF 文档 / 漫画",
            mediaType: .novel,
            origin: .localPDF,
            localCoverPath: localCoverPath,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    // MARK: - TXT Import (UTF-8 / GB18030 Auto-Detection + Chapter Split)

    private static func importTXT(
        from sourceURL: URL,
        title: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let data = try Data(contentsOf: sourceURL)
        guard let text = decodeTextData(data) else {
            throw LocalImportError.unreadableFile
        }

        let chapters = splitTXTIntoChapters(text, destFolder: destFolder)
        return MediaItem(
            title: title,
            author: "本地导入",
            summary: "共 \(chapters.count) 章 · TXT 文本",
            mediaType: .novel,
            origin: .localTXT,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    // MARK: - Markdown Import

    private static func importMarkdown(
        from sourceURL: URL,
        title: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let data = try Data(contentsOf: sourceURL)
        guard let raw = decodeTextData(data) else {
            throw LocalImportError.unreadableFile
        }

        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let headingPattern = #"(?m)^#{1,2}[ \t]+(.+)$"#
        let regex = try? NSRegularExpression(pattern: headingPattern, options: [])
        let nsText = normalized as NSString
        let matches = regex?.matches(in: normalized, options: [], range: NSRange(location: 0, length: nsText.length)) ?? []

        var chapters: [Chapter] = []
        if matches.isEmpty {
            chapters = splitTXTIntoChapters(normalized, destFolder: destFolder)
        } else {
            for i in 0..<matches.count {
                let match = matches[i]
                let heading = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                let start = match.range.location + match.range.length
                let end = (i + 1 < matches.count) ? matches[i + 1].range.location : nsText.length
                let body = nsText.substring(with: NSRange(location: start, length: max(0, end - start)))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let fileName = "chapter_\(chapters.count).txt"
                try? body.write(to: destFolder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
                chapters.append(Chapter(title: heading, index: chapters.count, url: fileName))
            }
        }

        return MediaItem(
            title: title,
            author: "Markdown",
            summary: "共 \(chapters.count) 节 · Markdown 文档",
            mediaType: .novel,
            origin: .localMarkdown,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    // MARK: - HTML Import

    private static func importHTML(
        from sourceURL: URL,
        fallbackTitle: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let data = try Data(contentsOf: sourceURL)
        guard let html = decodeTextData(data),
              let doc = try? SwiftSoup.parse(html) else {
            throw LocalImportError.unreadableFile
        }
        let docTitle = (try? doc.title())?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (docTitle?.isEmpty == false) ? docTitle! : fallbackTitle
        let text = extractCleanText(from: doc)
        guard !text.isEmpty else { throw LocalImportError.unreadableFile }

        let chapters = splitTXTIntoChapters(text, destFolder: destFolder)
        return MediaItem(
            title: title,
            author: "HTML 网页",
            summary: "共 \(chapters.count) 章 · HTML 文档",
            mediaType: .novel,
            origin: .localHTML,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    // MARK: - RTF Import

    private static func importRTF(
        from sourceURL: URL,
        title: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let data = try Data(contentsOf: sourceURL)
        let attributed = try NSAttributedString(
            data: data,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        )
        let text = attributed.string
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LocalImportError.unreadableFile
        }
        let chapters = splitTXTIntoChapters(text, destFolder: destFolder)
        return MediaItem(
            title: title,
            author: "RTF 文档",
            summary: "共 \(chapters.count) 章 · RTF 富文本",
            mediaType: .novel,
            origin: .localRTF,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    // MARK: - DOCX Import (ZIP + word/document.xml)

    private static func importDOCX(
        from sourceURL: URL,
        title: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let extractedDir = destFolder.appendingPathComponent("docx_raw", isDirectory: true)
        try FileManager.default.createDirectory(at: extractedDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: extractedDir) }

        try FileManager.default.unzipItem(at: sourceURL, to: extractedDir)
        let docXMLURL = extractedDir.appendingPathComponent("word/document.xml")
        guard let xmlData = try? Data(contentsOf: docXMLURL),
              let xmlStr = decodeTextData(xmlData),
              let xmlDoc = try? SwiftSoup.parse(xmlStr, "", Parser.xmlParser()) else {
            throw LocalImportError.unreadableFile
        }

        let paragraphs = (try? xmlDoc.select("p, w|p").array()) ?? []
        let lines = paragraphs.compactMap { p -> String? in
            let t = ((try? p.text()) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        let fullText = lines.joined(separator: "\n\n")
        guard !fullText.isEmpty else { throw LocalImportError.unreadableFile }

        let chapters = splitTXTIntoChapters(fullText, destFolder: destFolder)
        return MediaItem(
            title: title,
            author: "Word 文档",
            summary: "共 \(chapters.count) 章 · DOCX 文档",
            mediaType: .novel,
            origin: .localDOCX,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    // MARK: - FB2 (FictionBook) Import

    private static func importFB2(
        from sourceURL: URL,
        fallbackTitle: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let data = try Data(contentsOf: sourceURL)
        guard let xmlStr = decodeTextData(data),
              let doc = try? SwiftSoup.parse(xmlStr, "", Parser.xmlParser()) else {
            throw LocalImportError.unreadableFile
        }

        let metaTitle = (try? doc.select("book-title").first()?.text())?.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstName = (try? doc.select("author first-name").first()?.text()) ?? ""
        let lastName = (try? doc.select("author last-name").first()?.text()) ?? ""
        let authorName = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespacesAndNewlines)

        let sections = (try? doc.select("body > section").array()) ?? []
        var chapters: [Chapter] = []

        for (idx, sec) in sections.enumerated() {
            let chTitle = (try? sec.select("title").first()?.text())?.trimmingCharacters(in: .whitespacesAndNewlines)
            let pList = (try? sec.select("p").array()) ?? []
            let body = pList.compactMap { try? $0.text() }.joined(separator: "\n\n")
            guard !body.isEmpty else { continue }
            let fileName = "chapter_\(chapters.count).txt"
            try? body.write(to: destFolder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
            chapters.append(
                Chapter(
                    title: (chTitle?.isEmpty == false) ? chTitle! : "第 \(idx + 1) 章",
                    index: chapters.count,
                    url: fileName
                )
            )
        }

        if chapters.isEmpty {
            let fallbackText = (try? doc.select("body").text()) ?? ""
            guard !fallbackText.isEmpty else { throw LocalImportError.emptyArchive }
            chapters = splitTXTIntoChapters(fallbackText, destFolder: destFolder)
        }

        return MediaItem(
            title: (metaTitle?.isEmpty == false) ? metaTitle! : fallbackTitle,
            author: authorName.isEmpty ? "FB2 电子书" : authorName,
            summary: "共 \(chapters.count) 章 · FB2 电子书",
            mediaType: .novel,
            origin: .localFB2,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    // MARK: - Single Image Import

    private static func importSingleImage(
        from sourceURL: URL,
        title: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let ext = sourceURL.pathExtension.lowercased()
        let fileName = "page_0.\(ext)"
        let destImage = destFolder.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: sourceURL, to: destImage)

        let chapter = Chapter(title: "图片 (1P)", index: 0, url: "", localImagePaths: [fileName])
        return MediaItem(
            title: title,
            author: "本地图片",
            summary: "1 张图片",
            mediaType: .manga,
            origin: .localCBZ,
            localCoverPath: fileName,
            localFolderName: folderName,
            chapters: [chapter]
        )
    }

    private static func decodeTextData(_ data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        // GB18030 covers GBK & GB2312 (very common for Chinese TXT novels)
        let gb18030 = CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
        if let gbk = String(data: data, encoding: String.Encoding(rawValue: gb18030)) {
            return gbk
        }
        if let utf16 = String(data: data, encoding: .utf16) {
            return utf16
        }
        return String(data: data, encoding: .isoLatin1)
    }

    private static func splitTXTIntoChapters(_ rawText: String, destFolder: URL) -> [Chapter] {
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let pattern = #"(?m)^[ \t　]*(第[零一二三四五六七八九十百千万两\d]+[章节回卷集部篇][^\n]{0,40}|Chapter[ \t]+\d+[^\n]{0,50}|序章[^\n]{0,30}|楔子[^\n]{0,30}|尾声[^\n]{0,30})[ \t]*$"#
        let regex = try? NSRegularExpression(pattern: pattern, options: [])
        let nsText = normalized as NSString
        let matches = regex?.matches(in: normalized, options: [], range: NSRange(location: 0, length: nsText.length)) ?? []

        var chapters: [Chapter] = []

        if matches.isEmpty {
            let chunkSize = 8000
            var offset = 0
            var idx = 0
            while offset < nsText.length {
                let len = min(chunkSize, nsText.length - offset)
                let slice = nsText.substring(with: NSRange(location: offset, length: len))
                let fileName = "chapter_\(idx).txt"
                try? slice.write(to: destFolder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
                chapters.append(Chapter(title: "第 \(idx + 1) 节", index: idx, url: fileName))
                offset += len
                idx += 1
            }
            return chapters
        }

        if matches[0].range.location > 80 {
            let preface = nsText.substring(with: NSRange(location: 0, length: matches[0].range.location))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !preface.isEmpty {
                let fileName = "chapter_0.txt"
                try? preface.write(to: destFolder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
                chapters.append(Chapter(title: "前言 / 简介", index: 0, url: fileName))
            }
        }

        for i in 0..<matches.count {
            let match = matches[i]
            let heading = nsText.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
            let start = match.range.location + match.range.length
            let end = (i + 1 < matches.count) ? matches[i + 1].range.location : nsText.length
            let body = nsText.substring(with: NSRange(location: start, length: max(0, end - start)))
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let chIndex = chapters.count
            let fileName = "chapter_\(chIndex).txt"
            let fullContent = "\(heading)\n\n\(body)"
            try? fullContent.write(to: destFolder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
            chapters.append(Chapter(title: heading, index: chIndex, url: fileName))
        }

        return chapters
    }

    // MARK: - EPUB Import (ZIPFoundation + OPF + SwiftSoup)

    private static func importEPUB(
        from sourceURL: URL,
        fallbackTitle: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let extractedDir = destFolder.appendingPathComponent("epub_raw", isDirectory: true)
        try FileManager.default.createDirectory(at: extractedDir, withIntermediateDirectories: true)
        try FileManager.default.unzipItem(at: sourceURL, to: extractedDir)

        let containerURL = extractedDir.appendingPathComponent("META-INF/container.xml")
        var opfURL: URL?
        if let containerXML = try? String(contentsOf: containerURL, encoding: .utf8),
           let doc = try? SwiftSoup.parse(containerXML, "", Parser.xmlParser()),
           let rootfile = try? doc.select("rootfile").first(),
           let fullPath = try? rootfile.attr("full-path"), !fullPath.isEmpty {
            opfURL = extractedDir.appendingPathComponent(fullPath)
        }

        if opfURL == nil {
            opfURL = findFirstFile(withExtension: "opf", in: extractedDir)
        }

        var bookTitle = fallbackTitle
        var bookAuthor = "未知作者"
        var bookSummary = ""
        var localCoverPath: String?
        var chapters: [Chapter] = []

        if let opfURL,
           let opfContent = try? String(contentsOf: opfURL, encoding: .utf8),
           let opfDoc = try? SwiftSoup.parse(opfContent, "", Parser.xmlParser()) {
            let opfBaseDir = opfURL.deletingLastPathComponent()

            if let t = try? opfDoc.select("title, dc|title").first()?.text(), !t.isEmpty {
                bookTitle = t
            }
            if let a = try? opfDoc.select("creator, dc|creator").first()?.text(), !a.isEmpty {
                bookAuthor = a
            }
            if let d = try? opfDoc.select("description, dc|description").first()?.text(), !d.isEmpty {
                bookSummary = d
            }

            var manifest: [String: String] = [:]
            if let items = try? opfDoc.select("manifest item") {
                for el in items.array() {
                    if let id = try? el.attr("id"), let href = try? el.attr("href") {
                        manifest[id] = href.removingPercentEncoding ?? href
                    }
                }
            }

            if let coverMeta = try? opfDoc.select("meta[name=cover]").first()?.attr("content"),
               let coverHref = manifest[coverMeta] {
                let coverSrc = opfBaseDir.appendingPathComponent(coverHref)
                if FileManager.default.fileExists(atPath: coverSrc.path) {
                    let coverDest = destFolder.appendingPathComponent("cover.\(coverSrc.pathExtension)")
                    try? FileManager.default.copyItem(at: coverSrc, to: coverDest)
                    localCoverPath = coverDest.lastPathComponent
                }
            }

            let spineRefs = (try? opfDoc.select("spine itemref").array()) ?? []
            for (idx, itemRef) in spineRefs.enumerated() {
                guard let idref = try? itemRef.attr("idref"),
                      let href = manifest[idref] else { continue }
                let htmlURL = opfBaseDir.appendingPathComponent(href)
                guard let htmlData = try? Data(contentsOf: htmlURL),
                      let htmlString = decodeTextData(htmlData),
                      let htmlDoc = try? SwiftSoup.parse(htmlString) else { continue }

                let extractedTitle = (try? htmlDoc.select("h1, h2, h3, title").first()?.text())?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let chapterTitle = (extractedTitle?.isEmpty == false) ? extractedTitle! : "第 \(idx + 1) 章"
                let text = extractCleanText(from: htmlDoc)
                guard !text.isEmpty else { continue }

                let fileName = "chapter_\(chapters.count).txt"
                try? text.write(to: destFolder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
                chapters.append(Chapter(title: chapterTitle, index: chapters.count, url: fileName))
            }
        }

        try? FileManager.default.removeItem(at: extractedDir)

        guard !chapters.isEmpty else {
            throw LocalImportError.emptyArchive
        }

        return MediaItem(
            title: bookTitle,
            author: bookAuthor,
            summary: bookSummary.isEmpty ? "共 \(chapters.count) 章 · EPUB 电子书" : bookSummary,
            mediaType: .novel,
            origin: .localEPUB,
            localCoverPath: localCoverPath,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    private static func extractCleanText(from doc: Document) -> String {
        guard let body = doc.body() else { return "" }
        _ = try? body.select("br").after("\\n")
        _ = try? body.select("p, div, h1, h2, h3, h4, li").after("\\n\\n")
        let raw = (try? body.text()) ?? ""
        return raw
            .replacingOccurrences(of: "\\n", with: "\n")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    // MARK: - CBZ / ZIP Manga Import (Natural Sort + Multi-Folder Chapters)

    private static func importCBZ(
        from sourceURL: URL,
        title: String,
        folderName: String,
        destFolder: URL
    ) throws -> MediaItem {
        let imagesRoot = destFolder.appendingPathComponent("pages", isDirectory: true)
        try FileManager.default.createDirectory(at: imagesRoot, withIntermediateDirectories: true)
        try FileManager.default.unzipItem(at: sourceURL, to: imagesRoot)

        var grouped: [String: [String]] = [:]
        if let enumerator = FileManager.default.enumerator(
            at: imagesRoot,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                let path = fileURL.path
                if path.contains("__MACOSX") { continue }
                let ext = fileURL.pathExtension.lowercased()
                guard imageExtensions.contains(ext) else { continue }

                let relativeToDest = fileURL.path.replacingOccurrences(of: destFolder.path + "/", with: "")
                let parentName = fileURL.deletingLastPathComponent().lastPathComponent
                let groupKey = (parentName == "pages") ? title : parentName
                grouped[groupKey, default: []].append(relativeToDest)
            }
        }

        let sortedGroupKeys = grouped.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        var chapters: [Chapter] = []
        var firstImageCover: String?

        for (idx, groupKey) in sortedGroupKeys.enumerated() {
            let sortedImages = (grouped[groupKey] ?? []).sorted {
                $0.localizedStandardCompare($1) == .orderedAscending
            }
            guard !sortedImages.isEmpty else { continue }
            if firstImageCover == nil {
                firstImageCover = sortedImages.first
            }
            let chapterTitle = sortedGroupKeys.count == 1 ? "全一卷 (\(sortedImages.count)P)" : "\(groupKey) (\(sortedImages.count)P)"
            chapters.append(
                Chapter(
                    title: chapterTitle,
                    index: idx,
                    url: "",
                    localImagePaths: sortedImages
                )
            )
        }

        guard !chapters.isEmpty else {
            throw LocalImportError.emptyArchive
        }

        return MediaItem(
            title: title,
            author: "本地漫画",
            summary: "共 \(chapters.count) 话 · CBZ/ZIP 漫画包",
            mediaType: .manga,
            origin: .localCBZ,
            localCoverPath: firstImageCover,
            localFolderName: folderName,
            chapters: chapters
        )
    }

    private static func findFirstFile(withExtension ext: String, in directory: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) else {
            return nil
        }
        for case let url as URL in enumerator {
            if url.pathExtension.lowercased() == ext.lowercased() {
                return url
            }
        }
        return nil
    }
}
