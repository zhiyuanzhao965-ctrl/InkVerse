import SwiftUI

struct WebDAVBrowserView: View {
    @Environment(LibraryStore.self) private var store

    let relativePath: String

    @State private var entries: [WebDAVEntry] = []
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var downloadingPath: String?

    var body: some View {
        Group {
            if isLoading {
                ProgressView("正在加载 WebDAV 目录...")
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("加载失败", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("重试") { Task { await loadEntries() } }
                        .buttonStyle(.borderedProminent)
                }
            } else if entries.isEmpty {
                ContentUnavailableView("空目录", systemImage: "folder")
            } else {
                List(entries) { entry in
                    if entry.isDirectory {
                        NavigationLink {
                            WebDAVBrowserView(relativePath: entry.path)
                        } label: {
                            Label(entry.name, systemImage: "folder.fill")
                                .foregroundStyle(.primary)
                        }
                    } else {
                        Button {
                            downloadAndImport(entry)
                        } label: {
                            HStack {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.name)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if entry.contentLength > 0 {
                                            Text(ByteCountFormatter.string(fromByteCount: entry.contentLength, countStyle: .file))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                } icon: {
                                    Image(systemName: entry.isSupportedBook ? "doc.fill" : "doc")
                                        .foregroundStyle(entry.isSupportedBook ? Color.accentColor : .secondary)
                                }
                                Spacer()
                                if downloadingPath == entry.path {
                                    ProgressView()
                                } else if entry.isSupportedBook {
                                    Text("导入")
                                        .font(.caption.bold())
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .disabled(!entry.isSupportedBook || downloadingPath != nil)
                    }
                }
            }
        }
        .navigationTitle(relativePath.isEmpty ? "WebDAV 根目录" : (relativePath as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadEntries()
        }
    }

    @MainActor
    private func loadEntries() async {
        isLoading = true
        errorMessage = nil
        do {
            entries = try await WebDAVService.shared.listDirectory(
                config: store.webDAVConfig,
                relativePath: relativePath
            )
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    private func downloadAndImport(_ entry: WebDAVEntry) {
        downloadingPath = entry.path
        Task {
            do {
                let data = try await WebDAVService.shared.downloadFile(
                    config: store.webDAVConfig,
                    remotePath: entry.path
                )
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(entry.name)
                try data.write(to: tempURL, options: .atomic)
                let item = try await LocalFileImporter.importFile(
                    from: tempURL,
                    booksDirectory: store.booksDirectory
                )
                try? FileManager.default.removeItem(at: tempURL)
                store.addOrUpdateItem(item)
                downloadingPath = nil
                store.showToast("已导入书架：\(item.title)")
            } catch {
                downloadingPath = nil
                store.showToast("下载导入失败：\(error.localizedDescription)")
            }
        }
    }
}
