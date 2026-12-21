import UIKit

/// Small image loader with a memory cache. Replace it with your own image library if you like.
@MainActor
enum ShopliveImageLoader {
    private static let cache = NSCache<NSURL, UIImage>()

    /// Loads an image. Returns a task the caller can cancel when the view is reused.
    @discardableResult
    static func load(_ urlString: String?, completion: @escaping (UIImage?) -> Void) -> Task<Void, Never>? {
        guard let urlString, let url = URL(string: urlString) else {
            completion(nil)
            return nil
        }
        if let cached = cache.object(forKey: url as NSURL) {
            completion(cached)
            return nil
        }
        return Task {
            let data = try? await URLSession.shared.data(from: url).0
            if Task.isCancelled { return }
            let image = data.flatMap(UIImage.init(data:))
            if let image { cache.setObject(image, forKey: url as NSURL) }
            completion(image)
        }
    }
}
