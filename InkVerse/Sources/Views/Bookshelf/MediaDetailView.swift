import SwiftUI

struct MediaDetailView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let item: MediaItem
    var onStartReading: (Int) -> Void

    @State private var selectedTab: DetailTab = .toc
    @State private var reversedTOC: Bool = false
    @State private var showEditSheet: Bool = false
    @State private var editTitle: String = ""
    @State private var editAuthor: String = ""
    @State private var editSummary: String = ""
    @State private var editCategoryID: String?

    enum DetailTab: String, CaseIterable, Identifiable {
        case toc = "目录"
        case bookmarks = "书签"
        case notes = "笔记"
        var id: String { rawValue }
    }

    private var liveItem: MediaItem {
        store.findItem(id: item.id) ?? item
    }

    private var displayedChapters: [Chapter] {
        reversedTOC ? liveItem.chapters.reversed() : liveItem.chapters
    }

    private var bookBookmarks: [BookmarkItem] {
        store.bookmarks(for: liveItem.id)
    }

    private var bookNotes: [StudyNote] {
        store.notes(for: liveItem.id)
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 14) {
                    let localURL = liveItem.localCoverPath.flatMap { store.localFileURL(for: liveItem, relativePath: $0) }
                    let headers = store.rule(for: liveItem.ruleSourceID)?.headers ?? [:]

                    CachedHeaderImage(
                        urlString: liveItem.coverURL,
                        localFileURL: localURL,
                        headers: headers,
                        contentMode: .fill
                    )
                    .frame(width: 88, height: 124)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(liveItem.title)
                            .font(.headline)
                        Text("作者：\(liveItem.author)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        // Interactive Category Picker Pill
                        HStack(spacing: 6) {
                            Menu {
                                ForEach(store.categories) { cat in
                                    Button {
                                        store.assignCategory(itemID: liveItem.id, categoryID: cat.id)
                                    } label: {
                                        Label(cat.name, systemImage: cat.iconName)
                                    }
                                }
                                Divider()
                                Button {
                                    store.assignCategory(itemID: liveItem.id, categoryID: nil)
                                } label: {
                                    Label("移出分类（未分类）", systemImage: "tray")
                                }
                            } label: {
                                if let cat = store.category(for: liveItem.categoryID) {
                                    Label(cat.name, systemImage: cat.iconName)
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(cat.swiftUIColor, in: Capsule())
                                } else {
                                    Label("设置分类", systemImage: "folder.badge.plus")
                                        .font(.caption)
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                                }
                            }

                            Text(liveItem.origin.badgeText)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.secondary.opacity(0.15), in: Capsule())
                        }

                        Spacer(minLength: 4)

                        Button {
                            let target = liveItem.origin == .localPDF ? liveItem.lastPageIndex : liveItem.lastChapterIndex
                            onStartReading(target)
                        } label: {
                            Text(liveItem.lastReadAt == nil ? "开始阅读" : "继续阅读 (\(liveItem.progressDescription))")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.vertical, 4)

                if !liveItem.summary.isEmpty {
                    Text(liveItem.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("查看", selection: $selectedTab) {
                    Text("目录 (\(liveItem.chapters.count))").tag(DetailTab.toc)
                    Text("书签 (\(bookBookmarks.count))").tag(DetailTab.bookmarks)
                    Text("笔记 (\(bookNotes.count))").tag(DetailTab.notes)
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
            }

            switch selectedTab {
            case .toc:
                Section {
                    ForEach(displayedChapters) { chapter in
                        Button {
                            onStartReading(chapter.index)
                        } label: {
                            let isCurrent = liveItem.origin == .localPDF
                                ? (chapter.index == liveItem.lastPageIndex)
                                : (chapter.index == liveItem.lastChapterIndex)
                            HStack {
                                Text(chapter.title)
                                    .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                                    .lineLimit(1)
                                Spacer()
                                if isCurrent {
                                    Text("上次阅读")
                                        .font(.caption2)
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(liveItem.origin == .localPDF ? "页面索引" : "目录")
                        Spacer()
                        Button(reversedTOC ? "正序" : "倒序") {
                            reversedTOC.toggle()
                        }
                        .font(.caption)
                    }
                }

            case .bookmarks:
                Section("本书书签") {
                    if bookBookmarks.isEmpty {
                        Text("暂无书签。阅读时点击顶栏书签图标即可标记重点位置。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(bookBookmarks) { bm in
                            Button {
                                onStartReading(liveItem.origin == .localPDF ? bm.pageIndex : bm.chapterIndex)
                            } label: {
                                HStack {
                                    Image(systemName: "bookmark.fill")
                                        .foregroundStyle(Color.accentColor)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(bm.title)
                                            .foregroundStyle(.primary)
                                        Text(bm.createdAt, style: .date)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }

            case .notes:
                Section("本书笔记与摘录") {
                    if bookNotes.isEmpty {
                        Text("暂无笔记。阅读时点击顶栏「记笔记」或「速查」保存的内容会自动关联到这里。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(bookNotes) { note in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(note.locationLabel)
                                        .font(.caption.bold())
                                        .foregroundStyle(Color.accentColor)
                                    Spacer()
                                    Text(note.createdAt, style: .date)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                if !note.quote.isEmpty {
                                    Text("“\(note.quote)”")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(note.content)
                                    .font(.subheadline)
                                    .textSelection(.enabled)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
        }
        .navigationTitle("书籍详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("编辑") {
                    editTitle = liveItem.title
                    editAuthor = liveItem.author
                    editSummary = liveItem.summary
                    editCategoryID = liveItem.categoryID
                    showEditSheet = true
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("关闭") { dismiss() }
            }
        }
        .sheet(isPresented: $showEditSheet) {
            NavigationStack {
                Form {
                    Section("基本信息") {
                        TextField("书名", text: $editTitle)
                        TextField("作者", text: $editAuthor)
                    }
                    Section("所属分类") {
                        Picker("分类", selection: $editCategoryID) {
                            Text("未分类").tag(String?.none)
                            ForEach(store.categories) { cat in
                                Label(cat.name, systemImage: cat.iconName).tag(Optional(cat.id))
                            }
                        }
                    }
                    Section("简介") {
                        TextEditor(text: $editSummary)
                            .frame(minHeight: 90)
                    }
                }
                .navigationTitle("编辑书籍信息")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("取消") { showEditSheet = false }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("保存") {
                            store.updateItemMetadata(
                                itemID: liveItem.id,
                                title: editTitle.isEmpty ? liveItem.title : editTitle,
                                author: editAuthor.isEmpty ? "未知作者" : editAuthor,
                                summary: editSummary,
                                categoryID: editCategoryID
                            )
                            showEditSheet = false
                            store.showToast("已更新书籍信息")
                        }
                    }
                }
            }
        }
    }
}
