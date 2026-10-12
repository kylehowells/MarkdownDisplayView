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
