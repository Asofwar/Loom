import XCTest
import LoomGeometry
@testable import LoomUI

final class IconDrawPlanTests: XCTestCase {
    func testPaintModesAndGeometry() {
        XCTAssertEqual(LoomIconDrawPlan.defaultByteLimit, 16 << 20)
        XCTAssertEqual(LoomIconDrawPlan.defaultCountLimit, 4096)
        XCTAssertEqual(LoomIconDrawPlan.paintMode(isMask: false, hasFill: false), .direct)
        XCTAssertEqual(LoomIconDrawPlan.paintMode(isMask: true, hasFill: false), .direct)
        XCTAssertEqual(LoomIconDrawPlan.paintMode(isMask: true, hasFill: true), .mask)
        XCTAssertEqual(LoomIconDrawPlan.paintMode(isMask: false, hasFill: true), .tintedLayer)
        XCTAssertFalse(LoomIconDrawPlan.shouldDraw(rect: CGRect(x: 0, y: 0, width: 0, height: 10)))
        XCTAssertFalse(LoomIconDrawPlan.shouldDraw(rect: CGRect(x: 0, y: 0, width: 10, height: 0)))
        XCTAssertTrue(LoomIconDrawPlan.shouldDraw(rect: CGRect(x: 4, y: 6, width: 10, height: 12)))
        XCTAssertEqual(LoomIconDrawPlan.unflippedTranslateY(rect: CGRect(x: 4, y: 6, width: 10, height: 12)), 24)
        XCTAssertEqual(LoomIconDrawPlan.maskScale(pixelWidth: 48, pixelHeight: 32, size: CGSize(width: 24, height: 16)), CGPoint(x: 2, y: 2))
    }

    private func placed(_ point: CGPoint, _ place: ((CGFloat, CGFloat) -> Void, (CGFloat, CGFloat) -> Void) -> Void) -> CGPoint {
        var scale = CGPoint(x: 1, y: 1), origin = CGPoint.zero
        place({ scale.x *= $0; scale.y *= $1 }, { origin.x += $0 * scale.x; origin.y += $1 * scale.y })
        return CGPoint(x: origin.x + point.x * scale.x, y: origin.y + point.y * scale.y)
    }

    func testMasksFillTheirPixelsUpsideDown() {
        let size = CGSize(width: 24, height: 16)
        func mask(_ point: CGPoint) -> CGPoint {
            placed(point) { LoomIconDrawPlan.placeMask(pixelWidth: 48, pixelHeight: 48, size: size, scaleBy: $0, translateBy: $1) }
        }
        XCTAssertEqual(mask(.zero), CGPoint(x: 0, y: 48))
        XCTAssertEqual(mask(CGPoint(x: 24, y: 16)), CGPoint(x: 48, y: 0))
        XCTAssertEqual(mask(CGPoint(x: 6, y: 4)), CGPoint(x: 12, y: 36))
    }

    func testDrawingsTurnOverInsideTheirOwnRectangle() {
        let rect = CGRect(x: 4, y: 6, width: 10, height: 12)
        func drawn(_ point: CGPoint, flipped: Bool) -> CGPoint {
            placed(point) { LoomIconDrawPlan.placeDrawing(in: rect, flipped: flipped, scaleBy: $0, translateBy: $1) }
        }
        XCTAssertEqual(drawn(CGPoint(x: 4, y: 6), flipped: true), CGPoint(x: 4, y: 6))
        XCTAssertEqual(drawn(CGPoint(x: 4, y: 6), flipped: false), CGPoint(x: 4, y: 18))
        XCTAssertEqual(drawn(CGPoint(x: 14, y: 18), flipped: false), CGPoint(x: 14, y: 6))
    }
}
