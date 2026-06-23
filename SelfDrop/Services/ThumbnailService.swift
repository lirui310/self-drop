import AppKit
import QuickLookThumbnailing

final class ThumbnailService: @unchecked Sendable {
    static let shared = ThumbnailService()

    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 240
    }

    func thumbnail(for url: URL, size: CGSize, completion: @escaping @MainActor (NSImage) -> Void) {
        let key = "\(url.path)|\(Int(size.width))x\(Int(size.height))" as NSString
        if let cached = cache.object(forKey: key) {
            Task { @MainActor in completion(cached) }
            return
        }

        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: scale,
            representationTypes: .all
        )

        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            let image = representation?.nsImage ?? NSWorkspace.shared.icon(forFile: url.path)
            self?.cache.setObject(image, forKey: key)
            Task { @MainActor in completion(image) }
        }
    }
}

