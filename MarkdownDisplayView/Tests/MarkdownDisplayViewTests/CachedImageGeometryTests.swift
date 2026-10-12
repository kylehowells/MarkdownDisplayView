import Testing
import UIKit
import Combine
@testable import MarkdownDisplayView

@available(iOS 15.0, *)
private final class GeometryImageLoader: MarkdownImageLoading {
    let size: CGSize
    init(size: CGSize) { self.size = size }
    func cachedMarkdownImageSize(from source: String) -> CGSize? { return self.size }
    func loadMarkdownImage(from source: String) -> AnyPublisher<UIImage?, Never>? {
        return Empty<UIImage?, Never>().eraseToAnyPublisher()
    }
}

@available(iOS 15.0, *)
@MainActor
@Test func cachedImageGeometryIsReservedBeforeImageDelivery() {
    let view = MarkdownViewTextKit()
    let loader = GeometryImageLoader(size: CGSize(width: 400, height: 1200))
    view.imageLoader = loader
    let image = view.createImageView(source: "/portrait.png", altText: "", width: 300, topSpacing: 0, bottomSpacing: 0)
    let size = image.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
    #expect(size.height == min(900, view.configuration.imageMaxHeight))
    #expect(size.height > view.configuration.imagePlaceholderHeight)
}

@available(iOS 15.0, *)
@MainActor
@Test func cachedImageGeometryUsesTheCurrentWidthAndLoader() {
    let view = MarkdownViewTextKit()
    let first = GeometryImageLoader(size: CGSize(width: 400, height: 200))
    let second = GeometryImageLoader(size: CGSize(width: 400, height: 400))
    view.imageLoader = first
    let wide = view.createImageView(source: "/same-path.png", altText: "", width: 300, topSpacing: 0, bottomSpacing: 0)
    let narrow = view.createImageView(source: "/same-path.png", altText: "", width: 200, topSpacing: 0, bottomSpacing: 0)
    view.imageLoader = second
    let otherServer = view.createImageView(source: "/same-path.png", altText: "", width: 300, topSpacing: 0, bottomSpacing: 0)
    #expect(wide.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height == 150)
    #expect(narrow.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height == 100)
    #expect(otherServer.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height == 300)
}

@available(iOS 15.0, *)
@MainActor
@Test func loadedImageMayStillChangeSizeAfterCachedGeometry() {
    let view = MarkdownViewTextKit()
    let image = UIImageView()
    let width = image.widthAnchor.constraint(equalToConstant: 100)
    let height = image.heightAnchor.constraint(equalToConstant: 100)
    width.isActive = true
    height.isActive = true
    let size = view.applyLoadedImageSize(CGSize(width: 400, height: 200), maxWidth: 300, widthConstraint: width, heightConstraint: height)
    #expect(size == CGSize(width: 300, height: 150))
    #expect(width.constant == 300)
    #expect(height.constant == 150)
    #expect(view.renderedImageSize(.zero, maxWidth: 300) == nil)
}
