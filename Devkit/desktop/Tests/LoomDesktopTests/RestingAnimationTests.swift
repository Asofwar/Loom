@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class RestingAnimationTests: XCTestCase {
    private final class Stage {
        let painter: Painter
        let session: LoomLayoutSession

        init(_ box: String, state: String = "state on = false") throws {
            let document = try LoomCompiler.compile("\(state)\nZStack(alignment: .topLeading) { \(box).id(\"box\") }.fillWidth().fillHeight()")
            let palette = try Palette(file: nil, name: "Day"), images = try Images(icons: nil, media: nil)
            let type = Typesetter(palette: palette, images: images)
            painter = Painter(type: type, images: images, document: document)
            session = LoomLayoutSession(document: document, measurer: type, visibleRowsOnly: true)
        }

        var box: Element {
            get throws {
                func find(_ e: Element) -> Element? { e.style.id == "box" ? e : e.children.lazy.compactMap(find).first }
                return try XCTUnwrap(find(session.runtime.root))
            }
        }

        @discardableResult
        func paint(_ time: Double, _ changes: [String: Value] = [:]) throws -> Shown? {
            for (name, value) in changes { session.runtime.set(name, value) }
            let size = CGSize(width: 200, height: 200), root = session.layout(in: size)
            painter.time = time
            _ = painter.paint(root, size: size, background: Ink(1, 1, 1))
            return try painter.animated(box)
        }

        func rests() throws -> Bool {
            if case .still = try painter.animations.resting(box, palette: painter.palette, generation: painter.type.generation, reduced: painter.reducesMotion) { return true }
            return false
        }
    }

    private func rect(_ modifiers: String, state: String = "state on = false") throws -> Stage {
        try Stage("Rect().fill(\"#ff0000\").frame(width: 40, height: 40)\(modifiers)", state: state)
    }

    func testAStillElementRestsUntilItsStyleChanges() throws {
        let stage = try rect(#".offset(x: on ? 100 : 0).animation(duration: 1, curve: "linear")"#)
        for frame in 0..<5 { XCTAssertNil(try stage.paint(Double(frame) / 60)) }
        XCTAssertTrue(try stage.rests())
        XCTAssertEqual(try stage.paint(1, ["on": .bool(true)])?.turn.x, 0)
        XCTAssertFalse(try stage.rests())
        XCTAssertEqual(try XCTUnwrap(stage.paint(1.5)?.turn.x), 50, accuracy: 1e-9)
        XCTAssertNil(try stage.paint(2))
        XCTAssertTrue(try stage.rests())
        XCTAssertEqual(try stage.paint(3, ["on": .bool(false)])?.turn.x, 100)
    }

    func testAStillElementAnimatesToANewFrame() throws {
        let stage = try rect(#".margin(leading: on ? 60 : 0).animation(duration: 1, curve: "linear")"#)
        for frame in 0..<5 { try stage.paint(Double(frame) / 60) }
        XCTAssertTrue(try stage.rests())
        XCTAssertEqual(try stage.paint(1, ["on": .bool(true)])?.frame.minX, 0)
        XCTAssertEqual(try stage.paint(1.5)?.frame.minX, 30)
    }

    func testAStillElementThatWasGoneForAFrameStartsInPlace() throws {
        let stage = try rect(#".offset(x: on ? 100 : 0).hidden(gone).animation(duration: 1, curve: "linear")"#, state: "state on = false\nstate gone = false")
        for frame in 0..<5 { try stage.paint(Double(frame) / 60) }
        try stage.paint(1, ["gone": .bool(true)])
        try stage.paint(1.1)
        XCTAssertNil(try stage.paint(2, ["gone": .bool(false), "on": .bool(true)]))
    }

    func testAColorStartsFromThePaletteThatWasShown() throws {
        let stage = try Stage(#"Rect().fill(on ? "accent" : "text").frame(width: 40, height: 40).animation(duration: 1, curve: "linear")"#)
        for frame in 0..<5 { try stage.paint(Double(frame) / 60) }
        stage.painter.type.palette = try Palette(file: nil, name: "Night")
        try stage.paint(1)
        XCTAssertTrue(try stage.rests())
        XCTAssertEqual(try stage.paint(2, ["on": .bool(true)])?.fill.ink, stage.painter.palette.ink(.token("text")))
    }

    func testPressingAndLeavingAStillElementFadesItsColor() throws {
        let stage = try rect(##".pressColor("#0000ff").animation(duration: 1, curve: "linear")"##)
        for frame in 0..<5 { try stage.paint(Double(frame) / 60) }
        stage.painter.pressed = try stage.box
        XCTAssertEqual(try stage.paint(1)?.fill.ink, Ink(1, 0, 0))
        XCTAssertNil(try stage.paint(3))
        stage.painter.pressed = nil
        XCTAssertEqual(try stage.paint(4)?.fill.ink, Ink(0, 0, 1))
        XCTAssertNil(try stage.paint(6))
        try stage.paint(7)
        XCTAssertTrue(try stage.rests())
    }

    func testKeyframesPlayFromTheKeptLookLikeFromAFreshOne() throws {
        let stage = try rect(#".offset(y: on ? 5 : 3).shadow(radius: 3).keyframes(x: [0, 80], scaleX: [1, 3], opacity: [1, 0], width: [40, 80], cornerRadius: [0, 20], blur: [0, 4], shadowOpacity: [0, 1], duration: 1, repeat: true, curve: "linear")"#)
        for frame in 0..<90 {
            let time = Double(frame) / 60
            let kept = try XCTUnwrap(stage.paint(time, frame == 45 ? ["on": .bool(true)] : [:])), fresh = try stage.painter.shown(stage.box).look
            XCTAssertEqual(String(describing: kept), String(describing: fresh))
            XCTAssertEqual(kept.turn.y, frame < 45 ? 3 : 5)
            XCTAssertEqual(kept.turn.x, 80 * time.truncatingRemainder(dividingBy: 1), accuracy: 1e-9)
        }
    }

    func testKeyframesRestAfterTheirEndAndRestart() throws {
        let stage = try rect(#".keyframes(x: [0, 80], duration: 1, restart: on, curve: "linear")"#)
        try stage.paint(0)
        XCTAssertEqual(try XCTUnwrap(stage.paint(0.5)?.turn.x), 40, accuracy: 1e-9)
        XCTAssertNil(try stage.paint(1.5))
        XCTAssertTrue(try stage.rests())
        XCTAssertEqual(try stage.paint(2, ["on": .bool(true)])?.turn.x, 0)
        XCTAssertEqual(try XCTUnwrap(stage.paint(2.5)?.turn.x), 40, accuracy: 1e-9)
    }

    func testKeyframesStopAndStartAgainWithReducedMotion() throws {
        let stage = try rect(#".keyframes(x: [0, 80], duration: 1, repeat: true, curve: "linear")"#)
        try stage.paint(0)
        XCTAssertNotNil(try stage.paint(0.25))
        stage.painter.reducesMotion = true
        for frame in 1..<4 { XCTAssertNil(try stage.paint(0.25 + Double(frame) / 60)) }
        XCTAssertTrue(try stage.rests())
        stage.painter.reducesMotion = false
        XCTAssertEqual(try stage.paint(1)?.turn.x, 0)
        XCTAssertEqual(try XCTUnwrap(stage.paint(1.5)?.turn.x), 40, accuracy: 1e-9)
    }

    func testScrubbedKeyframesNeverRest() throws {
        let stage = try rect(#".keyframes(x: [0, 80], duration: 1, curve: "linear").scrub(by: 0.5)"#)
        for frame in 0..<5 { XCTAssertEqual(try XCTUnwrap(stage.paint(Double(frame) / 60)?.turn.x), 40, accuracy: 1e-9) }
        XCTAssertFalse(try stage.rests())
    }
}
