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

struct ReaderSettings: Codable, Equatable {
    var fontSize: Double = 19
    var lineSpacing: Double = 10
    var paragraphSpacing: Double = 14
    var horizontalPadding: Double = 20
    var novelTheme: NovelTheme = .warmSepia
    var useSerifFont: Bool = false
    var ttsRate: Double = 0.52

    init(
        fontSize: Double = 19,
        lineSpacing: Double = 10,
        paragraphSpacing: Double = 14,
        horizontalPadding: Double = 20,
        novelTheme: NovelTheme = .warmSepia,
        useSerifFont: Bool = false,
        ttsRate: Double = 0.52
    ) {
        self.fontSize = fontSize
        self.lineSpacing = lineSpacing
        self.paragraphSpacing = paragraphSpacing
        self.horizontalPadding = horizontalPadding
        self.novelTheme = novelTheme
        self.useSerifFont = useSerifFont
        self.ttsRate = ttsRate
    }

    enum CodingKeys: String, CodingKey {
        case fontSize, lineSpacing, paragraphSpacing, horizontalPadding, novelTheme, useSerifFont, ttsRate
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fontSize = (try? c.decode(Double.self, forKey: .fontSize)) ?? 19
        lineSpacing = (try? c.decode(Double.self, forKey: .lineSpacing)) ?? 10
        paragraphSpacing = (try? c.decode(Double.self, forKey: .paragraphSpacing)) ?? 14
        horizontalPadding = (try? c.decode(Double.self, forKey: .horizontalPadding)) ?? 20
        novelTheme = (try? c.decode(NovelTheme.self, forKey: .novelTheme)) ?? .warmSepia
        useSerifFont = (try? c.decode(Bool.self, forKey: .useSerifFont)) ?? false
        ttsRate = (try? c.decode(Double.self, forKey: .ttsRate)) ?? 0.52
    }
}
