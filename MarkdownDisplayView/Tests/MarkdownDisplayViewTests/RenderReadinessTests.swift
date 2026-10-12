import Testing
import UIKit
@testable import MarkdownDisplayView

@MainActor
@Test func reusedRendererAnnouncesReadyEvenWhenTheHeightIsUnchanged() {
    let view = MarkdownViewTextKit(frame: CGRect(x: 0, y: 0, width: 300, height: 80))
    var heights: [CGFloat] = []
    view.onHeightChange = { heights.append($0) }
    func addContent() {
        let child = UIView()
        child.translatesAutoresizingMaskIntoConstraints = false
        child.heightAnchor.constraint(equalToConstant: 80).isActive = true
        view.contentStackView.addArrangedSubview(child)
        view.notifyHeightChange()
    }
    addContent()
    let height = view.lastReportedHeight
    heights.removeAll()
    view.resetForReuse()
    view.notifyHeightChange()
    #expect(heights.isEmpty)
    addContent()
    #expect(heights == [height])
    view.notifyHeightChange()
    #expect(heights == [height])
}
