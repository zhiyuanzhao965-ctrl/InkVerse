import SwiftUI

struct MediaDetailView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let item: MediaItem
    var onStartReading: (Int) -> Void

    @State private var reversedTOC: Bool = false

    private var displayedChapters: [Chapter] {
        reversedTOC ? item.chapters.reversed() : item.chapters
    }

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 14) {
                    let localURL = item.localCoverPath.flatMap { store.localFileURL(for: item, relativePath: $0) }
                    let headers = store.rule(for: item.ruleSourceID)?.headers ?? [:]

                    CachedHeaderImage(
                        urlString: item.coverURL,
                        localFileURL: localURL,
                        headers: headers,
                        contentMode: .fill
                    )
                    .frame(width: 90, height: 126)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title)
                            .font(.headline)
                        Text("作者：\(item.author)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            Label(item.mediaType.displayName, systemImage: item.mediaType.systemImage)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.accentColor.opacity(0.15), in: Capsule())

                            Text(item.origin.badgeText)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.secondary.opacity(0.15), in: Capsule())
                        }
                        Spacer(minLength: 4)
                        Button {
                            onStartReading(item.lastChapterIndex)
                        } label: {
                            Text(item.lastReadAt == nil ? "开始阅读" : "继续阅读 (\(item.progressDescription))")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.vertical, 4)

                if !item.summary.isEmpty {
                    Text(item.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                ForEach(displayedChapters) { chapter in
                    Button {
                        onStartReading(chapter.index)
                    } label: {
                        HStack {
                            Text(chapter.title)
                                .foregroundStyle(chapter.index == item.lastChapterIndex ? Color.accentColor : .primary)
                                .lineLimit(1)
                            Spacer()
                            if chapter.index == item.lastChapterIndex {
                                Text("上次阅读")
                                    .font(.caption2)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("目录（共 \(item.chapters.count) 章）")
                    Spacer()
                    Button(reversedTOC ? "正序" : "倒序") {
                        reversedTOC.toggle()
                    }
                    .font(.caption)
                }
            }
        }
        .navigationTitle("作品详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("关闭") { dismiss() }
            }
        }
    }
}
