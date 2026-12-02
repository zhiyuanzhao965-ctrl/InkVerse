import SwiftUI

struct SettingsView: View {
    @Environment(LibraryStore.self) private var store
    @State private var cacheSizeText: String = "计算中..."

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            List {
                Section("内容源") {
                    NavigationLink {
                        RuleManagerView()
                    } label: {
                        HStack {
                            Label("书源 / 图源管理", systemImage: "globe")
                            Spacer()
                            Text("\(store.rules.filter(\.enabled).count) / \(store.rules.count) 启用")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("默认阅读偏好") {
                    Picker("小说主题", selection: $bindableStore.settings.novelTheme) {
                        ForEach(NovelTheme.allCases) { theme in
                            Text(theme.displayName).tag(theme)
                        }
                    }
                    .onChange(of: store.settings.novelTheme) { _, _ in store.saveSettings() }

                    Picker("漫画默认模式", selection: $bindableStore.settings.mangaMode) {
                        ForEach(MangaReadingMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .onChange(of: store.settings.mangaMode) { _, _ in store.saveSettings() }
                }

                Section("存储与缓存") {
                    HStack {
                        Label("书架作品数", systemImage: "books.vertical")
                        Spacer()
                        Text("\(store.items.count) 部")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Label("章节与图片缓存", systemImage: "internaldrive")
                        Spacer()
                        Text(cacheSizeText)
                            .foregroundStyle(.secondary)
                    }
                    Button(role: .destructive) {
                        store.clearCache()
                        refreshCacheSize()
                    } label: {
                        Label("清理缓存", systemImage: "trash")
                    }
                }

                Section("关于 InkVerse") {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text("1.1.0 (自签版)")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("支持格式")
                        Spacer()
                        Text("PDF / EPUB / TXT / CBZ / ZIP / MD / DOCX / HTML / RTF / FB2")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            .navigationTitle("设置")
            .onAppear {
                refreshCacheSize()
            }
        }
    }

    private func refreshCacheSize() {
        let bytes = store.calculateCacheSizeBytes()
        cacheSizeText = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
