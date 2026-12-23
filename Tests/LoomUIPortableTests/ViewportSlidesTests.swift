@testable import LoomUI
import XCTest

final class ViewportSlidesTests: XCTestCase {
    func testAFollowerGetsOnlyTheSlidesItIsNotRunning() {
        let first = LoomViewportSlides.key(start: 12.5), second = LoomViewportSlides.key(start: 13)
        XCTAssertEqual(first, "loom.viewportSlide.12.5")
        let keys = ["position", first, "opacity", second]
        XCTAssertEqual(LoomViewportSlides.missing(from: keys) { _ in false }, [first, second])
        XCTAssertEqual(LoomViewportSlides.missing(from: keys) { $0 == first }, [second])
        XCTAssertEqual(LoomViewportSlides.missing(from: keys) { _ in true }, [])
        XCTAssertEqual(LoomViewportSlides.missing(from: ["position"]) { _ in false }, [])
    }

    func testOtherAnimationsAreNotAskedAbout() {
        var asked: [String] = []
        let slide = LoomViewportSlides.key(start: 1)
        _ = LoomViewportSlides.missing(from: ["bounds", slide]) { asked.append($0); return false }
        XCTAssertEqual(asked, [slide])
    }
}
