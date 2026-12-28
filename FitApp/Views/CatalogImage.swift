import ImageIO
import SwiftUI

/// Images de la bibliothèque, décodées hors du fil principal à la taille affichée.
enum ImageCache {
    /// NSCache est utilisable depuis plusieurs fils, et se vide si la mémoire manque.
    private nonisolated(unsafe) static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 30_000_000
        return cache
    }()

    /// Une taille par image : la vignette et la fiche ne partagent pas la même entrée.
    private static func key(_ url: URL, _ maxPixel: Int) -> NSURL {
        url.appending(queryItems: [URLQueryItem(name: "px", value: "\(maxPixel)")]) as NSURL
    }

    static func cached(_ url: URL, maxPixel: Int) -> UIImage? {
        cache.object(forKey: key(url, maxPixel))
    }

    @concurrent static func load(_ url: URL, maxPixel: Int) async -> UIImage? {
        if let image = cached(url, maxPixel: maxPixel) { return image }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        let image = UIImage(cgImage: thumbnail)
        cache.setObject(image, forKey: key(url, maxPixel), cost: thumbnail.bytesPerRow * thumbnail.height)
        return image
    }
}

struct CatalogImage<Placeholder: View>: View {
    let url: URL?
    let maxPixel: Int
    var fill = false
    @ViewBuilder let placeholder: Placeholder
    @State private var loaded: (url: URL, image: UIImage)?

    var body: some View {
        Group {
            if let image = url.flatMap({ ImageCache.cached($0, maxPixel: maxPixel) })
                ?? (loaded?.url == url ? loaded?.image : nil) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                placeholder
            }
        }
        .task(id: url) {
            guard let url, let image = await ImageCache.load(url, maxPixel: maxPixel) else { return }
            loaded = (url, image)
        }
    }
}
