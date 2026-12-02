import SwiftUI

/// Reusable in-reader Quick Lookup sheet (Wikipedia ZH/EN + English Dictionary)
/// so users can look up concepts/words without leaving the book or PDF.
struct QuickLookupSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var sourceBookID: String? = nil
    var sourceBookTitle: String = "速查"
    var sourceLocation: String = ""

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
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("查询模式", selection: $mode) {
                        ForEach(LookupMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack(spacing: 8) {
                        TextField(placeholder, text: $query)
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
                        ProgressView("正在查阅...")
                            .padding(.vertical, 28)
                    } else if let errorMsg {
                        ContentUnavailableView("未找到结果", systemImage: "magnifyingglass", description: Text(errorMsg))
                    } else if let wiki = wikiResult {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(wiki.title).font(.title3.bold())
                            if !wiki.subtitle.isEmpty {
                                Text(wiki.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                            Text(wiki.extract)
                                .font(.body)
                                .lineSpacing(5)
                                .textSelection(.enabled)

                            HStack(spacing: 10) {
                                Button {
                                    store.addNote(
                                        StudyNote(
                                            bookID: sourceBookID,
                                            bookTitle: sourceBookTitle,
                                            locationLabel: sourceLocation.isEmpty ? wiki.title : "\(sourceLocation) · \(wiki.title)",
                                            quote: wiki.subtitle,
                                            content: wiki.extract,
                                            tags: ["百科"]
                                        )
                                    )
                                    store.showToast("已存入本书笔记")
                                } label: {
                                    Label("存笔记", systemImage: "note.text.badge.plus")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)

                                Button {
                                    store.addFlashcard(
                                        FlashcardItem(front: wiki.title, back: wiki.extract, sourceBook: sourceBookTitle)
                                    )
                                    store.showToast("已做成复习闪卡")
                                } label: {
                                    Label("做闪卡", systemImage: "rectangle.on.rectangle.angled")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding()
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                    } else if let dict = dictResult {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(dict.word).font(.title2.bold())
                                if !dict.phonetic.isEmpty {
                                    Text(dict.phonetic).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    TTSManager.shared.speak(text: dict.word)
                                } label: {
                                    Image(systemName: "speaker.wave.2.fill")
                                }
                            }
                            ForEach(dict.meanings) { m in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(m.partOfSpeech).font(.caption.bold()).foregroundStyle(Color.accentColor)
                                    ForEach(Array(m.definitions.prefix(3).enumerated()), id: \.offset) { idx, def in
                                        Text("\(idx + 1). \(def)").font(.subheadline)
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
                                            sourceBook: sourceBookTitle
                                        )
                                    )
                                    store.showToast("已加入生词闪卡")
                                } label: {
                                    Label("加闪卡", systemImage: "plus.rectangle.on.rectangle")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)

                                Button {
                                    store.addNote(
                                        StudyNote(
                                            bookID: sourceBookID,
                                            bookTitle: sourceBookTitle,
                                            locationLabel: "\(dict.word) \(dict.phonetic)",
                                            content: dict.compactSummary,
                                            tags: ["词典"]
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
                    }
                }
                .padding()
            }
            .navigationTitle("随手速查")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private var placeholder: String {
        switch mode {
        case .wikiZH: return "输入概念/人物/专业术语"
        case .wikiEN: return "Enter English topic"
        case .dictEN: return "输入英文单词"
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
