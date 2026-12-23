import Combine
import Testing
import UIKit
@testable import MarkdownDisplayView

private final class BlockImageLoader: MarkdownImageLoading {
    var sizes: [String: CGSize] = [:]
    var requests: [PassthroughSubject<UIImage?, Never>] = []

    func cachedMarkdownImageSize(from source: String) -> CGSize? { sizes[source] }

    func loadMarkdownImage(from source: String) -> AnyPublisher<UIImage?, Never>? {
        let request = PassthroughSubject<UIImage?, Never>()
        requests.append(request)
        return request.eraseToAnyPublisher()
    }

    @MainActor
    func deliver(_ image: UIImage, request index: Int) async {
        requests[index].send(image)
        requests[index].send(completion: .finished)
        // The application loader delivers on the main queue.
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}

@MainActor
private func renderImage(_ source: String, in view: MarkdownViewTextKit) throws -> ImageView {
    view.updateViews(
        newElements: [.image(source: source, altText: "")],
        footnotes: [],
        containerWidth: view.bounds.width
    )
    return try #require(view.contentStackView.arrangedSubviews.first?.subviews.first as? ImageView)
}

@MainActor
@Test func imageBlockResizesAcrossWidthChangesWithoutReloading() throws {
    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 320, height: 176))
    let loader = BlockImageLoader()
    loader.sizes["wide"] = CGSize(width: 800, height: 400)
    view.imageLoader = loader
    let imageView = try renderImage("wide", in: view)
    for width: CGFloat in [200, 360, 160, 320] {
        view.bounds.size.width = width
        view.notifyHeightChange(force: true)
        #expect(view.intrinsicContentSize.height == width / 2 + 16)
        view.bounds.size.height = view.intrinsicContentSize.height
        view.layoutIfNeeded()
        #expect(imageView.bounds.size == CGSize(width: width, height: width / 2))
    }
    #expect(loader.requests.count == 1)
}

@MainActor
@Test func delayedImageUsesLatestWidthAndOriginalDimensions() async throws {
    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 320, height: 166))
    let loader = BlockImageLoader()
    view.imageLoader = loader
    let imageView = try renderImage("delayed", in: view)
    view.bounds.size.width = 200
    view.layoutIfNeeded()
    let image = UIGraphicsImageRenderer(size: CGSize(width: 420, height: 210)).image { _ in }
    await loader.deliver(image, request: 0)
    view.notifyHeightChange(force: true)
    #expect(imageView.image === image)
    #expect(view.intrinsicContentSize.height == 116)
    view.bounds.size.width = 380
    view.notifyHeightChange(force: true)
    #expect(view.intrinsicContentSize.height == 206)
    #expect(loader.requests.count == 1)
}

@MainActor
@Test func replacingImageReservesNewGeometryAndIgnoresLatePixels() async throws {
    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 200, height: 116))
    let loader = BlockImageLoader()
    loader.sizes["wide"] = CGSize(width: 400, height: 200)
    loader.sizes["portrait"] = CGSize(width: 400, height: 640)
    view.imageLoader = loader
    let first = try renderImage("wide", in: view)
    #expect(view.intrinsicContentSize.height == 116)
    let replacement = try renderImage("portrait", in: view)
    #expect(view.intrinsicContentSize.height == 336)
    #expect(replacement.accessibilityIdentifier == "portrait")
    let current = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 380)).image { _ in }
    let stale = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 200)).image { _ in }
    await loader.deliver(current, request: 1)
    await loader.deliver(stale, request: 0)
    view.notifyHeightChange(force: true)
    #expect(replacement.image === current)
    #expect(view.intrinsicContentSize.height == 396)
    #expect(first !== replacement)
    let reused = try renderImage("portrait", in: view)
    #expect(reused === replacement)
    #expect(loader.requests.count == 2)
}

@MainActor
@Test func replacementReportsSmallCachedHeightDifferenceWithoutWaitingForPixels() throws {
    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 200, height: 116))
    let loader = BlockImageLoader()
    loader.sizes["first"] = CGSize(width: 400, height: 200)
    loader.sizes["second"] = CGSize(width: 400, height: 210)
    view.imageLoader = loader
    _ = try renderImage("first", in: view)
    var heights: [CGFloat] = []
    view.onHeightChange = { heights.append($0) }
    _ = try renderImage("second", in: view)
    #expect(heights == [121])
}

@MainActor
@Test func imageParseFinishingAfterResizeUsesTheNewWidth() async {
    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 320, height: 176))
    let loader = BlockImageLoader()
    loader.sizes["wide.png"] = CGSize(width: 800, height: 400)
    view.imageLoader = loader
    var heights: [CGFloat] = []
    view.onHeightChange = { if $0 > 0 { heights.append($0) } }
    view.performFullParse(markdownText: "![Wide](wide.png)", config: .default, containerWidth: 320, perfStartTime: 0)
    view.bounds.size = CGSize(width: 200, height: 116)
    await withCheckedContinuation { continuation in
        view.renderQueue.async {
            DispatchQueue.main.async { continuation.resume() }
        }
    }
    #expect(heights.first == 116)
    #expect(view.intrinsicContentSize.height == 116)
}

@MainActor
@Test func equalHeightPreparedImagesAreDistinctAndResetCancelsTheOldRequest() async throws {
    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 200, height: 116))
    let loader = BlockImageLoader()
    loader.sizes["first.png"] = CGSize(width: 800, height: 400)
    loader.sizes["second.png"] = CGSize(width: 800, height: 400)
    view.imageLoader = loader
    let parser = MarkdownRenderer(containerWidth: 320)
    let first = parser.prepare("![First](first.png)")
    let second = parser.prepare("![Second](second.png)")
    #expect(first.estimatedTotalHeight == second.estimatedTotalHeight)
    view.setPreparedContent(first)
    view.setPreparedContent(second)
    view.setPreparedContent(second)
    let block = try #require(view.contentStackView.arrangedSubviews.first)
    let imageView = try #require(block.subviews.first as? ImageView)
    #expect(imageView.accessibilityIdentifier == "second.png")
    try #require(loader.requests.count == 2)
    let current = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 400)).image { _ in }
    let stale = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600)).image { _ in }
    await loader.deliver(current, request: 1)
    await loader.deliver(stale, request: 0)
    #expect(imageView.image === current)
    #expect(view.intrinsicContentSize.height == 116)
}

@MainActor
@Test func streamingImageRevealsItsWholeHeightIncludingSpacing() {
    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 320, height: 176))
    let loader = BlockImageLoader()
    loader.sizes["wide"] = CGSize(width: 800, height: 400)
    view.imageLoader = loader
    view.isRealStreamingMode = true
    let block = view.createView(for: .image(source: "wide", altText: ""), containerWidth: 320)
    view.contentStackView.addArrangedSubview(block)
    view.handleTypewriterLayoutChange(.rootBecameVisible(block))
    #expect(view.lastReportedHeight == 176)
}
