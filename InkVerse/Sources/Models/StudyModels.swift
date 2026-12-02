import Foundation

struct StudyNote: Identifiable, Codable, Hashable {
    var id: String
    var bookID: String?
    var bookTitle: String
    var locationLabel: String
    var quote: String
    var content: String
    var tags: [String]
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        bookID: String? = nil,
        bookTitle: String = "随手记",
        locationLabel: String = "",
        quote: String = "",
        content: String,
        tags: [String] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.bookID = bookID
        self.bookTitle = bookTitle
        self.locationLabel = locationLabel
        self.quote = quote
        self.content = content
        self.tags = tags
        self.createdAt = createdAt
    }
}

struct BookmarkItem: Identifiable, Codable, Hashable {
    var id: String
    var bookID: String
    var chapterIndex: Int
    var pageIndex: Int
    var title: String
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        bookID: String,
        chapterIndex: Int = 0,
        pageIndex: Int = 0,
        title: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.bookID = bookID
        self.chapterIndex = chapterIndex
        self.pageIndex = pageIndex
        self.title = title
        self.createdAt = createdAt
    }
}

struct FlashcardItem: Identifiable, Codable, Hashable {
    var id: String
    var front: String
    var back: String
    var phonetic: String
    var sourceBook: String
    var isMastered: Bool
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        front: String,
        back: String,
        phonetic: String = "",
        sourceBook: String = "",
        isMastered: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.front = front
        self.back = back
        self.phonetic = phonetic
        self.sourceBook = sourceBook
        self.isMastered = isMastered
        self.createdAt = createdAt
    }
}

struct StudyStats: Codable, Equatable {
    var totalFocusMinutes: Int = 0
    var todayFocusMinutes: Int = 0
    var lastFocusDayKey: String = ""

    static func dayKey(for date: Date = Date()) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    mutating func recordFocus(minutes: Int) {
        let today = Self.dayKey()
        if lastFocusDayKey != today {
            todayFocusMinutes = 0
            lastFocusDayKey = today
        }
        todayFocusMinutes += minutes
        totalFocusMinutes += minutes
    }
}
