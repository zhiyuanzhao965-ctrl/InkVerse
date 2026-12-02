import Combine
import SwiftUI
import UIKit

struct StudyView: View {
    @Environment(LibraryStore.self) private var store

    @State private var selectedSection: StudySection = .lookup
    @State private var showAddNote = false
    @State private var showAddCard = false

    enum StudySection: String, CaseIterable, Identifiable {
        case lookup = "速查"
        case notes = "笔记"
        case flashcards = "闪卡"
        case focus = "专注"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("学习模块", selection: $selectedSection) {
                    ForEach(StudySection.allCases) { sec in
                        Text(sec.rawValue).tag(sec)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                switch selectedSection {
                case .lookup:
                    QuickLookupPanel()
                case .notes:
                    StudyNotesPanel(showAddNote: $showAddNote)
                case .flashcards:
                    FlashcardsPanel(showAddCard: $showAddCard)
                case .focus:
                    PomodoroFocusPanel()
                }
            }
            .navigationTitle("学习")
            .toolbar {
                if selectedSection == .notes {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showAddNote = true } label: {
                            Label("记笔记", systemImage: "square.and.pencil")
                        }
                    }
                } else if selectedSection == .flashcards {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showAddCard = true } label: {
                            Label("新建闪卡", systemImage: "plus")
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 1. Quick Lookup (Wikipedia ZH/EN + English Dictionary)

private struct QuickLookupPanel: View {
    @Environment(LibraryStore.self) private var store

    @State private var mode: LookupMode = .wikiZH
    @State private var query: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMsg: String?
    @State private var wikiResult: WikiSummaryResult?
    @State private var dictResult: DictionaryResult?

    enum LookupMode: String, CaseIterable, Identifiable {
        case wikiZH = "中文百科"
        case wikiEN = "英文百科"
        case dictEN = "英文词典"
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Picker("查询类型", selection: $mode) {
                    ForEach(LookupMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 8) {
                    TextField(placeholderText, text: $query)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.search)
                        .onSubmit { runLookup() }

                    Button("查询") {
                        runLookup()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
                }

                if isLoading {
                    ProgressView("正在查阅资料...")
                        .padding(.vertical, 32)
                } else if let errorMsg {
                    ContentUnavailableView(
                        "未查询到结果",
                        systemImage: "magnifyingglass",
                        description: Text(errorMsg)
                    )
                    .padding(.top, 20)
                } else if let wiki = wikiResult {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(wiki.title)
                                    .font(.title3.bold())
                                if !wiki.subtitle.isEmpty {
                                    Text(wiki.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                        }

                        Text(wiki.extract)
                            .font(.body)
                            .lineSpacing(5)
                            .textSelection(.enabled)

                        HStack(spacing: 10) {
                            Button {
                                store.addNote(
                                    StudyNote(
                                        bookTitle: "百科速查",
                                        locationLabel: wiki.title,
                                        quote: wiki.subtitle,
                                        content: wiki.extract,
                                        tags: ["百科"]
                                    )
                                )
                                store.showToast("已存入学习笔记")
                            } label: {
                                Label("存入笔记", systemImage: "note.text.badge.plus")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                store.addFlashcard(
                                    FlashcardItem(
                                        front: wiki.title,
                                        back: wiki.extract,
                                        sourceBook: "百科速查"
                                    )
                                )
                                store.showToast("已加入复习闪卡")
                            } label: {
                                Label("做成闪卡", systemImage: "rectangle.on.rectangle.angled")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                } else if let dict = dictResult {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(dict.word)
                                .font(.title2.bold())
                            if !dict.phonetic.isEmpty {
                                Text(dict.phonetic)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                TTSManager.shared.speak(text: dict.word)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }
                        }

                        ForEach(dict.meanings) { meaning in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(meaning.partOfSpeech)
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.accentColor)
                                ForEach(Array(meaning.definitions.prefix(3).enumerated()), id: \.offset) { idx, def in
                                    Text("\(idx + 1). \(def)")
                                        .font(.subheadline)
                                        .textSelection(.enabled)
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                store.addFlashcard(
                                    FlashcardItem(
                                        front: dict.word,
                                        back: dict.compactSummary,
                                        phonetic: dict.phonetic,
                                        sourceBook: "英文词典"
                                    )
                                )
                                store.showToast("已加入生词闪卡")
                            } label: {
                                Label("加入生词闪卡", systemImage: "plus.rectangle.on.rectangle")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                store.addNote(
                                    StudyNote(
                                        bookTitle: "词汇笔记",
                                        locationLabel: "\(dict.word) \(dict.phonetic)",
                                        content: dict.compactSummary,
                                        tags: ["英语"]
                                    )
                                )
                                store.showToast("已存入笔记")
                            } label: {
                                Label("存笔记", systemImage: "note.text.badge.plus")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                } else {
                    ContentUnavailableView(
                        "学习资料一键速查",
                        systemImage: "text.magnifyingglass",
                        description: Text("支持维基百科（中/英）概念速查与英文词典发音释义，查完可一键沉淀到笔记或闪卡。")
                    )
                    .padding(.top, 24)
                }
            }
            .padding()
        }
    }

    private var placeholderText: String {
        switch mode {
        case .wikiZH: return "输入中文概念/人物/术语（如 量子力学）"
        case .wikiEN: return "Enter English topic (e.g. Swift)"
        case .dictEN: return "输入英文单词（如 serendipity）"
        }
    }

    private func runLookup() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isLoading = true
        errorMsg = nil
        wikiResult = nil
        dictResult = nil

        Task {
            do {
                switch mode {
                case .wikiZH:
                    wikiResult = try await LookupService.shared.lookupWikipedia(query: q, language: "zh")
                case .wikiEN:
                    wikiResult = try await LookupService.shared.lookupWikipedia(query: q, language: "en")
                case .dictEN:
                    dictResult = try await LookupService.shared.lookupEnglishWord(q)
                }
                isLoading = false
            } catch {
                isLoading = false
                errorMsg = error.localizedDescription
            }
        }
    }
}

// MARK: - 2. Reading & Study Notes

private struct StudyNotesPanel: View {
    @Environment(LibraryStore.self) private var store
    @Binding var showAddNote: Bool

    @State private var searchText: String = ""
    @State private var draftBookTitle: String = ""
    @State private var draftQuote: String = ""
    @State private var draftContent: String = ""

    private var filteredNotes: [StudyNote] {
        guard !searchText.isEmpty else { return store.notes }
        return store.notes.filter {
            $0.bookTitle.localizedCaseInsensitiveContains(searchText)
                || $0.content.localizedCaseInsensitiveContains(searchText)
                || $0.quote.localizedCaseInsensitiveContains(searchText)
                || $0.locationLabel.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索笔记、摘录或书名...", text: $searchText)
            }
            .padding(10)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal)
            .padding(.bottom, 8)

            if filteredNotes.isEmpty {
                ContentUnavailableView(
                    store.notes.isEmpty ? "还没有学习笔记" : "无匹配笔记",
                    systemImage: "note.text",
                    description: Text("阅读小说或 PDF 时点顶部「记笔记」，或在右上角随时新建摘录。")
                )
            } else {
                List {
                    ForEach(filteredNotes) { note in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(note.bookTitle)
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.accentColor)
                                if !note.locationLabel.isEmpty {
                                    Text("· \(note.locationLabel)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(note.createdAt, style: .date)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            if !note.quote.isEmpty {
                                Text("“\(note.quote)”")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 8)
                                    .overlay(alignment: .leading) {
                                        Rectangle()
                                            .fill(Color.accentColor.opacity(0.6))
                                            .frame(width: 2.5)
                                    }
                            }
                            Text(note.content)
                                .font(.subheadline)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 4)
                        .contextMenu {
                            Button {
                                UIPasteboard.general.string = "【\(note.bookTitle)】\(note.locationLabel)\n\(note.content)"
                                store.showToast("已复制笔记")
                            } label: {
                                Label("复制内容", systemImage: "doc.on.doc")
                            }
                            Button(role: .destructive) {
                                store.deleteNote(id: note.id)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            store.deleteNote(id: filteredNotes[idx].id)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .sheet(isPresented: $showAddNote) {
            NavigationStack {
                Form {
                    Section("来源") {
                        TextField("书名 / 主题 (如 高等数学 / 随手记)", text: $draftBookTitle)
                    }
                    Section("原文摘录（可选）") {
                        TextField("粘贴关键句或公式描述", text: $draftQuote)
                    }
                    Section("笔记正文") {
                        TextEditor(text: $draftContent)
                            .frame(minHeight: 140)
                    }
                }
                .navigationTitle("新建笔记")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("取消") { showAddNote = false }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("保存") {
                            store.addNote(
                                StudyNote(
                                    bookTitle: draftBookTitle.isEmpty ? "随手记" : draftBookTitle,
                                    quote: draftQuote,
                                    content: draftContent
                                )
                            )
                            draftBookTitle = ""
                            draftQuote = ""
                            draftContent = ""
                            showAddNote = false
                            store.showToast("笔记已保存")
                        }
                        .disabled(draftContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }
}

// MARK: - 3. Flashcards / Vocabulary Review

private struct FlashcardsPanel: View {
    @Environment(LibraryStore.self) private var store
    @Binding var showAddCard: Bool

    @State private var flippedIDs: Set<String> = []
    @State private var showUnmasteredOnly: Bool = false
    @State private var frontInput: String = ""
    @State private var backInput: String = ""

    private var visibleCards: [FlashcardItem] {
        showUnmasteredOnly ? store.flashcards.filter { !$0.isMastered } : store.flashcards
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                let mastered = store.flashcards.filter(\.isMastered).count
                Text("已掌握 \(mastered) / \(store.flashcards.count)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle("只看待复习", isOn: $showUnmasteredOnly)
                    .labelsHidden()
                Text("只看待复习")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)

            if visibleCards.isEmpty {
                ContentUnavailableView(
                    "暂无闪卡",
                    systemImage: "rectangle.stack",
                    description: Text("在「速查」查词/查百科后可一键生成闪卡，或点击右上角 + 手动添加考点。")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(visibleCards) { card in
                            let isFlipped = flippedIDs.contains(card.id)
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(isFlipped ? "解析 / 背面" : "词条 / 正面")
                                        .font(.caption2.bold())
                                        .foregroundStyle(isFlipped ? Color.green : Color.accentColor)
                                    Spacer()
                                    Button {
                                        store.toggleFlashcardMastered(id: card.id)
                                    } label: {
                                        Label(
                                            card.isMastered ? "已掌握" : "待复习",
                                            systemImage: card.isMastered ? "checkmark.circle.fill" : "circle"
                                        )
                                        .font(.caption)
                                        .foregroundStyle(card.isMastered ? .green : .secondary)
                                    }
                                    .buttonStyle(.plain)
                                }

                                if isFlipped {
                                    Text(card.back)
                                        .font(.subheadline)
                                        .lineSpacing(4)
                                } else {
                                    Text(card.front)
                                        .font(.title3.bold())
                                    if !card.phonetic.isEmpty {
                                        Text(card.phonetic)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Text("点击卡片翻面查看释义")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                            .onTapGesture {
                                withAnimation(.spring(duration: 0.25)) {
                                    if isFlipped {
                                        flippedIDs.remove(card.id)
                                    } else {
                                        flippedIDs.insert(card.id)
                                    }
                                }
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    store.deleteFlashcard(id: card.id)
                                } label: {
                                    Label("删除闪卡", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 20)
                }
            }
        }
        .sheet(isPresented: $showAddCard) {
            NavigationStack {
                Form {
                    Section("正面（问题 / 单词 / 概念）") {
                        TextField("输入正面内容", text: $frontInput)
                    }
                    Section("背面（答案 / 释义 / 公式）") {
                        TextEditor(text: $backInput)
                            .frame(minHeight: 120)
                    }
                }
                .navigationTitle("新建闪卡")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("取消") { showAddCard = false }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("保存") {
                            store.addFlashcard(FlashcardItem(front: frontInput, back: backInput))
                            frontInput = ""
                            backInput = ""
                            showAddCard = false
                            store.showToast("已新建闪卡")
                        }
                        .disabled(frontInput.isEmpty || backInput.isEmpty)
                    }
                }
            }
        }
    }
}

// MARK: - 4. Pomodoro Focus Timer

private struct PomodoroFocusPanel: View {
    @Environment(LibraryStore.self) private var store

    @State private var presetMinutes: Int = 25
    @State private var remainingSeconds: Int = 25 * 60
    @State private var isRunning: Bool = false

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var formattedTime: String {
        let m = remainingSeconds / 60
        let s = remainingSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                HStack(spacing: 12) {
                    statBox(title: "今日专注", value: "\(store.todayFocusMinutes) 分钟")
                    statBox(title: "累计专注", value: "\(store.studyStats.totalFocusMinutes) 分钟")
                }

                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.18), lineWidth: 14)
                    Circle()
                        .trim(from: 0, to: CGFloat(remainingSeconds) / CGFloat(max(1, presetMinutes * 60)))
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.4), value: remainingSeconds)

                    VStack(spacing: 6) {
                        Text(formattedTime)
                            .font(.system(size: 46, weight: .bold, design: .rounded).monospacedDigit())
                        Text(isRunning ? "专注中..." : "准备就绪")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 220, height: 220)
                .padding(.vertical, 8)

                HStack(spacing: 10) {
                    ForEach([15, 25, 45, 5], id: \.self) { mins in
                        Button(mins == 5 ? "休息 5m" : "\(mins) 分钟") {
                            isRunning = false
                            presetMinutes = mins
                            remainingSeconds = mins * 60
                        }
                        .buttonStyle(.bordered)
                        .tint(presetMinutes == mins ? Color.accentColor : .secondary)
                    }
                }

                HStack(spacing: 16) {
                    Button {
                        isRunning.toggle()
                    } label: {
                        Label(isRunning ? "暂停" : "开始专注", systemImage: isRunning ? "pause.fill" : "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button {
                        isRunning = false
                        remainingSeconds = presetMinutes * 60
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
            .padding()
        }
        .onReceive(timer) { _ in
            guard isRunning else { return }
            if remainingSeconds > 1 {
                remainingSeconds -= 1
            } else {
                isRunning = false
                remainingSeconds = 0
                if presetMinutes >= 15 {
                    store.recordFocusSession(minutes: presetMinutes)
                }
                store.showToast("专注完成！已记录 \(presetMinutes) 分钟")
            }
        }
    }

    private func statBox(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}
