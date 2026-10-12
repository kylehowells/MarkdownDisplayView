import Combine
import UIKit

/// Supplies images for Markdown sources that need application-specific loading.
///
/// Return `nil` when the source is not handled so MarkdownDisplayView can use its
/// built-in HTTP(S) loader. Publishers must deliver at most one image and finish.
@available(iOS 15.0, *)
public protocol MarkdownImageLoading: AnyObject {
    func loadMarkdownImage(from source: String) -> AnyPublisher<UIImage?, Never>?

    /// Returns previously loaded image dimensions without starting work or decoding pixels.
    /// - Parameter source: The same source passed to `loadMarkdownImage(from:)`.
    /// - Returns: Known dimensions, or `nil` before the first successful load.
    /// Called on main during view construction. Retaining dimensions after pixel-cache eviction
    /// lets reusable cells keep their settled geometry while an image loads again.
    func cachedMarkdownImageSize(from source: String) -> CGSize?
}

@available(iOS 15.0, *)
public extension MarkdownImageLoading {
    /// Defaults to no known dimensions for loaders that do not cache image metadata.
    func cachedMarkdownImageSize(from source: String) -> CGSize? { return nil }
}

@available(iOS 15.0, *)
extension MarkdownViewTextKit {
    func cachedImageSize(for source: String) -> CGSize? {
        if let size = imageLoader?.cachedMarkdownImageSize(from: source) { return size }
        guard let url = ImageView.normalizedImageURL(from: source) else { return nil }
        return ImageLoader.shared.cachedImageSize(from: url)
    }

    func imagePublisher(for source: String) -> AnyPublisher<UIImage?, Never> {
        if let publisher = imageLoader?.loadMarkdownImage(from: source) {
            return publisher
                .receive(on: DispatchQueue.main)
                .eraseToAnyPublisher()
        }

        guard let url = ImageView.normalizedImageURL(from: source) else {
            return Just(nil).eraseToAnyPublisher()
        }

        return ImageLoader.shared.loadImage(from: url)
    }
}
