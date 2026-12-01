import SwiftUI

@main
struct InkVerseApp: App {
    @State private var store = LibraryStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(store)
                .onOpenURL { url in
                    Task {
                        do {
                            let item = try await LocalFileImporter.importFile(
                                from: url,
                                booksDirectory: store.booksDirectory
                            )
                            store.addOrUpdateItem(item)
                            store.showToast("已导入：\(item.title)")
                        } catch {
                            store.showToast("导入失败：\(error.localizedDescription)")
                        }
                    }
                }
        }
    }
}
