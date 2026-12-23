import Testing
import UIKit
import Combine
import Kingfisher
@testable import MarkdownDisplayView

@MainActor
@Test func memoryCachedImagePublisherDeliversPixelsBeforeFinishing() async throws {
    let url = URL(string: "https://cache-test.invalid/\(UUID().uuidString).png")!
    let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 120)).image { context in
        UIColor.systemBlue.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 120))
    }
    ImageCache.default.store(image, forKey: url.absoluteString, toDisk: false, completionHandler: nil)
    var delivered: UIImage?
    var finished = false
    let subscription = ImageLoader.shared.loadImage(from: url).sink(
        receiveCompletion: { _ in finished = true },
        receiveValue: { delivered = $0 }
    )
    try await Task.sleep(nanoseconds: 100_000_000)
    #expect(delivered?.size == image.size)
    #expect(finished)
    withExtendedLifetime(subscription) {}
    ImageCache.default.removeImage(forKey: url.absoluteString, fromDisk: false, completionHandler: nil)
}

@MainActor
@Test func memoryCachedPixelsReachTheAttachedMarkdownImageBlockOnFirstRenderAndReuse() async throws {
    let source = "https://cache-test.invalid/\(UUID().uuidString).png"
    let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 200)).image { context in
        UIColor.systemBlue.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
    }
    ImageCache.default.store(image, forKey: source, toDisk: false, completionHandler: nil)
    defer { ImageCache.default.removeImage(forKey: source, fromDisk: false, completionHandler: nil) }

    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 200, height: 116))
    let prepared = MarkdownRenderer(containerWidth: 200).prepare("![Cached](\(source))")
    for _ in 0..<2 {
        view.setPreparedContent(prepared)
        let block = try #require(view.contentStackView.arrangedSubviews.first)
        let imageView = try #require(block.subviews.first as? ImageView)
        #expect(imageView.isDescendant(of: view))
        #expect(imageView.image !== image)
        // A synchronous Kingfisher hit must reach the block after its initializer returns.
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(imageView.image === image)
        view.notifyHeightChange(force: true)
        #expect(view.intrinsicContentSize.height == 116)
        view.resetForReuse()
    }
}
