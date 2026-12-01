import SwiftUI
import UniformTypeIdentifiers

struct BookshelfView: View {
    @Environment(LibraryStore.self) private var store

    @State private var filterType: BookshelfFilter = .all
    @State private var searchText: String = ""
    @State private var isGridLayout: Bool = true
    @State private var showFileImporter: Bool = false
    @State private var isImporting: Bool = false
    @State private var activeReaderItem: MediaItem?
    @State private var detailItem: MediaItem?

    enum BookshelfFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case novel = "小说"
        case manga = "漫画"
        case favorite = "收藏"
        var id: String { rawValue }
    }

    private var filteredItems: [MediaItem] {
        store.items.filter { item in
            let matchesFilter: Bool
            switch filterType {
            case .all: matchesFilter = true
            case .novel: matchesFilter = item.mediaType == .novel
            case .manga: matchesFilter = item.mediaType == .manga
            case .favorite: matchesFilter = item.isFavorite
            }
            let matchesSearch = searchText.isEmpty
                || item.title.localizedCaseInsensitiveContains(searchText)
                || item.author.localizedCaseInsensitiveContains(searchText)
            return matchesFilter && matchesSearch
        }
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if store.items.isEmpty {
                    emptyStateView
                } else {
                    ScrollView {
                        VStack(spacing: 14) {
                            Picker("筛选", selection: $filterType) {
                                ForEach(BookshelfFilter.allCases) { f in
                                    Text(f.rawValue).tag(f)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal)

                            if filteredItems.isEmpty {
                                ContentUnavailableView(
                                    "没有匹配的作品",
                                    systemImage: "magnifyingglass",
                                    description: Text("换个关键词或切换分类试试")
                                )
                                .padding(.top, 40)
                            } else if isGridLayout {
                                LazyVGrid(columns: gridColumns, spacing: 18) {
                                    ForEach(filteredItems) { item in
                                        gridCard(for: item)
                                    }
                                }
                                .padding(.horizontal)
                            } else {
                                LazyVStack(spacing: 12) {
                                    ForEach(filteredItems) { item in
                                        listRow(for: item)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .navigationTitle("书架")
            .searchable(text: $searchText, prompt: "搜索书名或作者")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isGridLayout.toggle()
                    } label: {
                        Image(systemName: isGridLayout ? "list.bullet" : "square.grid.2x2")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("导入", systemImage: "plus")
                    }
                    .disabled(isImporting)
                }
            }
            .overlay {
                if isImporting {
                    ZStack {
                        Color.black.opacity(0.25).ignoresSafeArea()
                        ProgressView("正在解析文件...")
                            .padding(20)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: allowedImportTypes,
                allowsMultipleSelection: true
            ) { result in
                handleFileImport(result)
            }
            .fullScreenCover(item: $activeReaderItem) { item in
                let latest = store.findItem(id: item.id) ?? item
                if latest.origin == .localPDF {
                    PDFReaderView(item: latest)
                } else if latest.mediaType == .novel {
                    NovelReaderView(item: latest)
                } else {
                    MangaReaderView(item: latest)
                }
            }
            .sheet(item: $detailItem) { item in
                NavigationStack {
                    MediaDetailView(item: item) { selectedChapterIndex in
                        var updated = store.findItem(id: item.id) ?? item
                        if updated.origin == .localPDF {
                            updated.lastPageIndex = selectedChapterIndex
                        } else {
                            updated.lastChapterIndex = selectedChapterIndex
                        }
                        store.addOrUpdateItem(updated)
                        detailItem = nil
                        activeReaderItem = updated
                    }
                }
            }
        }
    }

    private var allowedImportTypes: [UTType] {
        var types: [UTType] = [.pdf, .plainText, .zip, .html, .rtf, .image]
        for ext in ["epub", "cbz", "md", "markdown", "docx", "fb2"] {
            if let ut = UTType(filenameExtension: ext) {
                types.append(ut)
            }
        }
        return types
    }

    private var emptyStateView: some View {
        ContentUnavailableView {
            Label("书架还是空的", systemImage: "books.vertical")
        } description: {
            Text("点击右上角 + 导入本地 PDF / EPUB / TXT / CBZ / MD / DOCX / HTML / RTF / FB2，或在「发现」「云端」添加在线作品。")
        } actions: {
            Button("导入本地文件") {
                showFileImporter = true
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func gridCard(for item: MediaItem) -> some View {
        Button {
            activeReaderItem = item
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    Color.clear
                        .aspectRatio(2.0 / 3.0, contentMode: .fit)
                        .overlay {
                            coverView(for: item)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)

                    Text(item.origin.badgeText)
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(item.mediaType == .manga ? Color.orange : Color.indigo, in: Capsule())
                        .padding(6)
                }

                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(item.progressDescription)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            itemContextMenu(for: item)
        }
    }

    private func listRow(for item: MediaItem) -> some View {
        Button {
            activeReaderItem = item
        } label: {
            HStack(spacing: 12) {
                coverView(for: item)
                    .frame(width: 56, height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.title)
                            .font(.headline)
                            .lineLimit(1)
                        Spacer()
                        Text(item.origin.badgeText)
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(item.mediaType == .manga ? Color.orange : Color.indigo, in: Capsule())
                    }
                    Text(item.author)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(item.progressDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .contextMenu {
            itemContextMenu(for: item)
        }
    }

    @ViewBuilder
    private func coverView(for item: MediaItem) -> some View {
        let localURL = item.localCoverPath.flatMap { store.localFileURL(for: item, relativePath: $0) }
        let headers = store.rule(for: item.ruleSourceID)?.headers ?? [:]

        if localURL != nil || (item.coverURL?.isEmpty == false) {
            CachedHeaderImage(
                urlString: item.coverURL,
                localFileURL: localURL,
                headers: headers,
                contentMode: .fill
            )
        } else {
            ZStack {
                LinearGradient(
                    colors: item.mediaType == .manga
                        ? [Color.orange.opacity(0.75), Color.pink.opacity(0.65)]
                        : [Color.indigo.opacity(0.78), Color.blue.opacity(0.62)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(spacing: 8) {
                    Image(systemName: item.mediaType.systemImage)
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.9))
                    Text(item.title)
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal, 8)
                }
            }
        }
    }

    @ViewBuilder
    private func itemContextMenu(for item: MediaItem) -> some View {
        Button {
            detailItem = item
        } label: {
            Label("详情与目录", systemImage: "list.bullet.rectangle")
        }
        Button {
            store.toggleFavorite(itemID: item.id)
        } label: {
            Label(item.isFavorite ? "取消收藏" : "收藏", systemImage: item.isFavorite ? "star.slash" : "star")
        }
        Divider()
        Button(role: .destructive) {
            store.removeItem(item)
        } label: {
            Label("从书架移除", systemImage: "trash")
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard !urls.isEmpty else { return }
            isImporting = true
            Task {
                var importedCount = 0
                var lastError: String?
                for url in urls {
                    do {
                        let item = try await LocalFileImporter.importFile(
                            from: url,
                            booksDirectory: store.booksDirectory
                        )
                        store.addOrUpdateItem(item)
                        importedCount += 1
                    } catch {
                        lastError = error.localizedDescription
                    }
                }
                isImporting = false
                if importedCount > 0 {
                    store.showToast("成功导入 \(importedCount) 部作品")
                } else if let lastError {
                    store.showToast("导入失败：\(lastError)")
                }
            }
        case .failure(let error):
            store.showToast("选择文件失败：\(error.localizedDescription)")
        }
    }
}
