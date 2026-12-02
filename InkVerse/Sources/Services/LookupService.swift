import Foundation

struct WikiSummaryResult: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let extract: String
    let pageURL: String?
}

struct DictionaryMeaning: Identifiable {
    let id = UUID()
    let partOfSpeech: String
    let definitions: [String]
}

struct DictionaryResult: Identifiable {
    let id = UUID()
    let word: String
    let phonetic: String
    let meanings: [DictionaryMeaning]

    var compactSummary: String {
        meanings.prefix(3).map { m in
            let defs = m.definitions.prefix(2).joined(separator: "；")
            return "[\(m.partOfSpeech)] \(defs)"
        }.joined(separator: "\n")
    }
}

enum LookupError: LocalizedError {
    case emptyQuery
    case notFound
    case networkFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyQuery: return "请输入要查询的关键词"
        case .notFound: return "未找到相关词条或释义"
        case .networkFailed(let msg): return "查询失败：\(msg)"
        }
    }
}

actor LookupService {
    static let shared = LookupService()

    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        self.session = URLSession(configuration: cfg)
    }

    /// Queries Wikipedia public REST summary API (`zh` or `en`)
    func lookupWikipedia(query: String, language: String = "zh") async throws -> WikiSummaryResult {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LookupError.emptyQuery }

        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trimmed
        guard let url = URL(string: "https://\(language).wikipedia.org/api/rest_v1/page/summary/\(encoded)") else {
            throw LookupError.notFound
        }

        var req = URLRequest(url: url)
        req.setValue("InkVerse/1.1 (iOS Study Reader)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, http.statusCode == 404 {
            throw LookupError.notFound
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let title = json["title"] as? String,
              let extract = json["extract"] as? String, !extract.isEmpty else {
            throw LookupError.notFound
        }

        let desc = (json["description"] as? String) ?? ""
        let contentURLs = json["content_urls"] as? [String: Any]
        let mobile = contentURLs?["mobile"] as? [String: Any]
        let pageURL = mobile?["page"] as? String

        return WikiSummaryResult(title: title, subtitle: desc, extract: extract, pageURL: pageURL)
    }

    /// Queries Free Dictionary API for English word definitions & phonetics
    func lookupEnglishWord(_ word: String) async throws -> DictionaryResult {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { throw LookupError.emptyQuery }

        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? trimmed
        guard let url = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/\(encoded)") else {
            throw LookupError.notFound
        }

        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode == 404 {
            throw LookupError.notFound
        }

        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let first = arr.first else {
            throw LookupError.notFound
        }

        let displayWord = (first["word"] as? String) ?? trimmed
        var phonetic = (first["phonetic"] as? String) ?? ""
        if phonetic.isEmpty, let phonetics = first["phonetics"] as? [[String: Any]] {
            phonetic = phonetics.compactMap { $0["text"] as? String }.first(where: { !$0.isEmpty }) ?? ""
        }

        var parsedMeanings: [DictionaryMeaning] = []
        if let rawMeanings = first["meanings"] as? [[String: Any]] {
            for m in rawMeanings {
                let pos = (m["partOfSpeech"] as? String) ?? ""
                let rawDefs = (m["definitions"] as? [[String: Any]]) ?? []
                let defs = rawDefs.compactMap { $0["definition"] as? String }
                if !defs.isEmpty {
                    parsedMeanings.append(DictionaryMeaning(partOfSpeech: pos, definitions: defs))
                }
            }
        }

        guard !parsedMeanings.isEmpty else { throw LookupError.notFound }
        return DictionaryResult(word: displayWord, phonetic: phonetic, meanings: parsedMeanings)
    }
}
