import SwiftUI

struct OPDSBrowserView: View {
    @Environment(LibraryStore.self) private var store

    let server: OPDSServer
    let feedURL: String

    @State private var feed: OPDSFeed?
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var downloadingEntryID: String?

    var body: some View {
        Group {
            if isLoading {
                ProgressView("正在加载 OPDS 目录...")
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("加载失败", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("重试") { Task { await loadFeed() } }
                        .buttonStyle(.borderedProminent)
                }
            } else if let feed {
                List {
                    ForEach(feed.entries) { entry in
                        if entry.isNavigation, let subURL = entry.subsectionURL {
                            NavigationLink {
                                OPDSBrowserView(server: server, feedURL: subURL)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.title).font(.headline)
                                    if !entry.summary.isEmpty {
                                        Text(entry.summary)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                        } else {
                            HStack(spacing: 12) {
                                CachedHeaderImage(
                                    urlString: entry.thumbnailURL,
                                    localFileURL: nil,
                                    contentMode: .fill
                                )
                                .frame(width: 48, height: 66)
                                .clipShape(RoundedRectangle(cornerRadius: 6))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.title)
                                        .font(.headline)
                                        .lineLimit(2)
                                    if !entry.author.isEmpty {
                                        Text(entry.author)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    if let link = preferredAcquisitionLink(from: entry.acquisitionLinks) {
                                        Button {
                                            downloadAndImport(entry: entry, link: link)
                                        } label: {
                                            if downloadingEntryID == entry.id {
                                                ProgressView().controlSize(.small)
                                            } else {
                                                Label("下载到书架", systemImage: "arrow.down.circle.fill")
                                                    .font(.caption.bold())
                                            }
                                        }
                                        .buttonStyle(.bordered)
                                        .disabled(downloadingEntryID != nil)
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    if let nextURL = feed.nextURL {
                        NavigationLink("下一页") {
                            OPDSBrowserView(server: server, feedURL: nextURL)
                        }
                    }
                }
            }
        }
        .navigationTitle(feed?.title ?? server.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadFeed()
        }
    }

    @MainActor
    private func loadFeed() async {
        isLoading = true
        errorMessage = nil
        do {
            feed = try await OPDSService.shared.fetchFeed(
                urlString: feedURL,
                username: server.username,
                password: server.password
            )
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    private func preferredAcquisitionLink(from links: [OPDSLink]) -> OPDSLink? {
        links.first(where: {
            $0.type.contains("epub")
                || $0.type.contains("pdf")
                || $0.type.contains("cbz")
                || $0.type.contains("zip")
                || $0.type.contains("text/plain")
        }) ?? links.first
    }

    private func downloadAndImport(entry: OPDSEntry, link: OPDSLink) {
        downloadingEntryID = entry.id
        Task {
            do {
                let (data, suggested) = try await OPDSService.shared.downloadBook(
                    from: link.href,
                    username: server.username,
                    password: server.password
                )
                let ext: String
                if let suggested, !(suggested as NSString).pathExtension.isEmpty {
                    ext = (suggested as NSString).pathExtension
                } else if link.type.contains("pdf") {
                    ext = "pdf"
                } else if link.type.contains("epub") {
                    ext = "epub"
                } else if link.type.contains("cbz") || link.type.contains("zip") {
                    ext = "cbz"
                } else {
                    ext = "txt"
                }

                let safeName = entry.title.replacingOccurrences(of: "/", with: "_")
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).\(ext)")
                try data.write(to: tempURL, options: .atomic)

                var item = try await LocalFileImporter.importFile(
                    from: tempURL,
                    booksDirectory: store.booksDirectory
                )
                if item.title.isEmpty { item.title = entry.title }
                if !entry.author.isEmpty { item.author = entry.author }
                if item.coverURL == nil { item.coverURL = entry.thumbnailURL }
                try? FileManager.default.removeItem(at: tempURL)

                store.addOrUpdateItem(item)
                downloadingEntryID = nil
                store.showToast("已下载并导入：\(item.title)")
            } catch {
                downloadingEntryID = nil
                store.showToast("OPDS 下载失败：\(error.localizedDescription)")
            }
        }
    }
}
