import SwiftUI
import UIKit

final class ImageMemoryCache: @unchecked Sendable {
    static let shared = ImageMemoryCache()
    private let cache = NSCache<NSString, UIImage>()

    init() {
        cache.countLimit = 120
        cache.totalCostLimit = 120 * 1024 * 1024 // 120 MB
    }

    func image(forKey key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    func setImage(_ image: UIImage, forKey key: String) {
        let cost = Int(image.size.width * image.size.height * image.scale * 4)
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }

    func clear() {
        cache.removeAllObjects()
    }
}

/// Loads either a local file URL or a remote HTTP image with custom headers (e.g. Referer for manga sources)
struct CachedHeaderImage: View {
    let urlString: String?
    let localFileURL: URL?
    var headers: [String: String] = [:]
    var contentMode: ContentMode = .fill

    @State private var loadedImage: UIImage?
    @State private var isLoading = false
    @State private var failed = false

    var body: some View {
        Group {
            if let image = loadedImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed {
                ZStack {
                    Color.secondary.opacity(0.12)
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            } else {
                ZStack {
                    Color.secondary.opacity(0.08)
                    if isLoading {
                        ProgressView()
                    }
                }
            }
        }
        .task(id: cacheKey) {
            await load()
        }
    }

    private var cacheKey: String {
        localFileURL?.path ?? urlString ?? ""
    }

    @MainActor
    private func load() async {
        guard !cacheKey.isEmpty else {
            failed = true
            return
        }
        if let cached = ImageMemoryCache.shared.image(forKey: cacheKey) {
            self.loadedImage = cached
            return
        }

        isLoading = true
        failed = false

        if let localFileURL {
            let img = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let data = try? Data(contentsOf: localFileURL) else { return nil }
                return UIImage(data: data)
            }.value
            isLoading = false
            if let img {
                ImageMemoryCache.shared.setImage(img, forKey: cacheKey)
                self.loadedImage = img
            } else {
                self.failed = true
            }
            return
        }

        guard let urlString, let url = URL(string: urlString) else {
            isLoading = false
            failed = true
            return
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .returnCacheDataElseLoad
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        for (k, v) in headers {
            request.setValue(v, forHTTPHeaderField: k)
        }

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            if let img = UIImage(data: data) {
                ImageMemoryCache.shared.setImage(img, forKey: cacheKey)
                self.loadedImage = img
            } else {
                self.failed = true
            }
        } catch {
            self.failed = true
        }
        isLoading = false
    }
}
