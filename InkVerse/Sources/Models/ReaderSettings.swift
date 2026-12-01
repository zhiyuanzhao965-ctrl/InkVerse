import SwiftUI

enum NovelTheme: String, Codable, CaseIterable, Identifiable {
    case paperWhite
    case warmSepia
    case eyeCareGreen
    case nightDark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .paperWhite: return "纸白"
        case .warmSepia: return "羊皮纸"
        case .eyeCareGreen: return "护眼绿"
        case .nightDark: return "暗夜"
        }
    }

    var backgroundColor: Color {
        switch self {
        case .paperWhite: return Color(red: 0.98, green: 0.98, blue: 0.97)
        case .warmSepia: return Color(red: 0.96, green: 0.92, blue: 0.84)
        case .eyeCareGreen: return Color(red: 0.80, green: 0.91, blue: 0.81)
        case .nightDark: return Color(red: 0.11, green: 0.11, blue: 0.12)
        }
    }

    var textColor: Color {
        switch self {
        case .paperWhite: return Color(red: 0.15, green: 0.15, blue: 0.16)
        case .warmSepia: return Color(red: 0.27, green: 0.20, blue: 0.14)
        case .eyeCareGreen: return Color(red: 0.14, green: 0.22, blue: 0.15)
        case .nightDark: return Color(red: 0.82, green: 0.82, blue: 0.84)
        }
    }

    var colorScheme: ColorScheme {
        self == .nightDark ? .dark : .light
    }
}

enum MangaReadingMode: String, Codable, CaseIterable, Identifiable {
    case verticalWebtoon
    case leftToRight
    case rightToLeft

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .verticalWebtoon: return "条漫竖滑"
        case .leftToRight: return "左到右翻页"
        case .rightToLeft: return "右到左 (日漫)"
        }
    }
}

struct ReaderSettings: Codable, Equatable {
    // Novel
    var fontSize: Double = 19
    var lineSpacing: Double = 10
    var paragraphSpacing: Double = 14
    var horizontalPadding: Double = 20
    var novelTheme: NovelTheme = .warmSepia
    var useSerifFont: Bool = false

    // Manga
    var mangaMode: MangaReadingMode = .verticalWebtoon
    var mangaBackgroundDark: Bool = true
    var showPageIndicator: Bool = true
}
