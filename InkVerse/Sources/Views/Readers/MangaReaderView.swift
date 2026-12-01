import SwiftUI

struct MangaPageSource: Identifiable, Hashable {
    let id: String
    let remoteURL: String?
    let localURL: URL?
}

struct MangaReaderView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let item: MediaItem

    @State private var currentChapterIndex: Int
    @State private var pages: [MangaPageSource] = []
    @State private var currentPageIndex: Int = 0
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    @State private var showHUD: Bool = false
    @State private var showTOC: Bool = false
    @State private var showSettings: Bool = false

    init(item: MediaItem) {
        self.item = item
        let clamped = max(0, min(item.lastChapterIndex, max(0, item.chapters.count - 1)))
        _currentChapterIndex = State(initialValue: clamped)
        _currentPageIndex = State(initialValue: max(0, item.lastPageIndex))
    }

    private var currentChapter: Chapter? {
        guard item.chapters.indices.contains(currentChapterIndex) else { return nil }
        return item.chapters[currentChapterIndex]
    }

    private var headers: [String: String] {
        store.rule(for: item.ruleSourceID)?.headers ?? [:]
    }

    var body: some View {
        ZStack {
            (store.settings.mangaBackgroundDark ? Color.black : Color(.systemBackground))
                .ignoresSafeArea()

            if isLoading {
                ProgressView("正在加载漫画页面...")
                    .tint(.white)
                    .foregroundStyle(.white)
            } else if let errorMessage {
                VStack(spacing: 12) {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                    Button("重试") {
                        Task { await loadCurrentChapter() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if pages.isEmpty {
                Text("本章暂无图片")
                    .foregroundStyle(.secondary)
            } else {
                readerCanvas
            }

            // Subtle page indicator
            if store.settings.showPageIndicator && !pages.isEmpty && !showHUD {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Text("\(min(currentPageIndex + 1, pages.count)) / \(pages.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.6), in: Capsule())
                            .padding(12)
                    }
                }
            }

            if showHUD {
                VStack {
                    topBar
                    Spacer()
                    bottomBar
                }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(store.settings.mangaBackgroundDark ? .dark : .light)
        .statusBarHidden(!showHUD)
        .task(id: currentChapterIndex) {
            await loadCurrentChapter()
        }
        .sheet(isPresented: $showTOC) {
            tocSheet
        }
        .sheet(isPresented: $showSettings) {
            settingsSheet
                .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private var readerCanvas: some View {
        switch store.settings.mangaMode {
        case .verticalWebtoon:
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(pages.enumerated()), id: \.element.id) { idx, page in
                        CachedHeaderImage(
                            urlString: page.remoteURL,
                            localFileURL: page.localURL,
                            headers: headers,
                            contentMode: .fit
                        )
                        .frame(maxWidth: .infinity)
                        .onAppear {
                            currentPageIndex = idx
                            store.updateProgress(itemID: item.id, chapterIndex: currentChapterIndex, pageIndex: idx)
                        }
                    }

                    // Next chapter button at bottom of webtoon scroll
                    HStack(spacing: 16) {
                        Button("上一话") { goToChapter(currentChapterIndex - 1) }
                            .buttonStyle(.bordered)
                            .disabled(currentChapterIndex <= 0)
                        Button("下一话") { goToChapter(currentChapterIndex + 1) }
                            .buttonStyle(.borderedProminent)
                            .disabled(currentChapterIndex >= item.chapters.count - 1)
                    }
                    .padding(.vertical, 32)
                }
            }
            .ignoresSafeArea(edges: .horizontal)
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) { showHUD.toggle() }
            }

        case .leftToRight, .rightToLeft:
            let orderedPages = (store.settings.mangaMode == .rightToLeft) ? Array(pages.reversed()) : pages
            TabView(selection: $currentPageIndex) {
                ForEach(Array(orderedPages.enumerated()), id: \.element.id) { idx, page in
                    ZoomableMangaPage(page: page, headers: headers) {
                        withAnimation(.easeInOut(duration: 0.2)) { showHUD.toggle() }
                    }
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            .onChange(of: currentPageIndex) { _, newVal in
                store.updateProgress(itemID: item.id, chapterIndex: currentChapterIndex, pageIndex: newVal)
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .padding(8)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if let ch = currentChapter {
                    Text(ch.title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, ignoresSafeAreaEdges: .top)
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            if pages.count > 1 && store.settings.mangaMode != .verticalWebtoon {
                HStack {
                    Text("\(currentPageIndex + 1)")
                        .font(.caption.monospacedDigit())
                    Slider(
                        value: Binding(
                            get: { Double(currentPageIndex) },
                            set: { currentPageIndex = Int($0.rounded()) }
                        ),
                        in: 0...Double(max(1, pages.count - 1)),
                        step: 1
                    )
                    Text("\(pages.count)")
                        .font(.caption.monospacedDigit())
                }
            }

            HStack {
                Button { showTOC = true } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "list.bullet")
                        Text("章节").font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                }

                Button { goToChapter(currentChapterIndex - 1) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "backward.frame")
                        Text("上一话").font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(currentChapterIndex <= 0)

                Button { goToChapter(currentChapterIndex + 1) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "forward.frame")
                        Text("下一话").font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(currentChapterIndex >= item.chapters.count - 1)

                Button { showSettings = true } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                        Text("模式").font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, ignoresSafeAreaEdges: .bottom)
    }

    private var tocSheet: some View {
        NavigationStack {
            List(item.chapters) { chapter in
                Button {
                    currentChapterIndex = chapter.index
                    showTOC = false
                    showHUD = false
                } label: {
                    HStack {
                        Text(chapter.title)
                            .foregroundStyle(chapter.index == currentChapterIndex ? Color.accentColor : .primary)
                        Spacer()
                        if chapter.index == currentChapterIndex {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
            .navigationTitle("章节列表 (\(item.chapters.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { showTOC = false }
                }
            }
        }
    }

    private var settingsSheet: some View {
        @Bindable var bindableStore = store
        return NavigationStack {
            Form {
                Section("阅读方向") {
                    Picker("翻页模式", selection: $bindableStore.settings.mangaMode) {
                        ForEach(MangaReadingMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.inline)
                    .onChange(of: store.settings.mangaMode) { _, _ in store.saveSettings() }
                }
                Section("显示") {
                    Toggle("深色背景", isOn: $bindableStore.settings.mangaBackgroundDark)
                        .onChange(of: store.settings.mangaBackgroundDark) { _, _ in store.saveSettings() }
                    Toggle("显示右下角页码", isOn: $bindableStore.settings.showPageIndicator)
                        .onChange(of: store.settings.showPageIndicator) { _, _ in store.saveSettings() }
                }
            }
            .navigationTitle("漫画阅读设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { showSettings = false }
                }
            }
        }
    }

    private func goToChapter(_ idx: Int) {
        guard item.chapters.indices.contains(idx) else { return }
        currentPageIndex = 0
        currentChapterIndex = idx
    }

    @MainActor
    private func loadCurrentChapter() async {
        guard let chapter = currentChapter else {
            pages = []
            return
        }
        errorMessage = nil

        // Local CBZ / ZIP manga chapter
        if let localPaths = chapter.localImagePaths, !localPaths.isEmpty {
            pages = localPaths.enumerated().compactMap { idx, relPath in
                guard let url = store.localFileURL(for: item, relativePath: relPath) else { return nil }
                return MangaPageSource(id: "local_\(chapter.index)_\(idx)", remoteURL: nil, localURL: url)
            }
            store.updateProgress(itemID: item.id, chapterIndex: currentChapterIndex, pageIndex: currentPageIndex)
            return
        }

        // Online rule manga chapter
        guard let rule = store.rule(for: item.ruleSourceID) else {
            errorMessage = "未找到对应的图源规则"
            return
        }

        isLoading = true
        do {
            let imageURLs = try await RuleEngine.shared.fetchMangaChapterImages(chapterURL: chapter.url, using: rule)
            pages = imageURLs.enumerated().map { idx, urlStr in
                MangaPageSource(id: "remote_\(chapter.index)_\(idx)_\(urlStr)", remoteURL: urlStr, localURL: nil)
            }
            store.updateProgress(itemID: item.id, chapterIndex: currentChapterIndex, pageIndex: 0)
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }
}

private struct ZoomableMangaPage: View {
    let page: MangaPageSource
    let headers: [String: String]
    let onTap: () -> Void

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    var body: some View {
        GeometryReader { geo in
            ScrollView([.horizontal, .vertical], showsIndicators: false) {
                CachedHeaderImage(
                    urlString: page.remoteURL,
                    localFileURL: page.localURL,
                    headers: headers,
                    contentMode: .fit
                )
                .frame(width: geo.size.width * scale, height: geo.size.height * scale)
            }
            .gesture(
                MagnificationGesture()
                    .onChanged { val in
                        scale = min(max(lastScale * val, 1.0), 4.0)
                    }
                    .onEnded { _ in
                        lastScale = scale
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation(.spring(duration: 0.25)) {
                    scale = (scale > 1.2) ? 1.0 : 2.2
                    lastScale = scale
                }
            }
            .onTapGesture(count: 1) {
                onTap()
            }
        }
    }
}
