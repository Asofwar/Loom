import LoomCompiler
import LoomCore
import XCTest
@testable import LoomDesktop

final class GrowingTextTests: XCTestCase {
    private let plain = Face(family: Palette.system, size: 14, weight: 400)
    private let bold = Face(family: Palette.system, size: 14, weight: 700)
    private let large = Face(family: Palette.system, size: 19, weight: 600)

    override func setUp() { prepareDesktopText() }

    private func typesetter() throws -> Typesetter {
        try Typesetter(palette: Palette(file: nil, name: "light"), images: Images(icons: nil, media: nil))
    }

    private var answer: [Span] {
        [
            Span(text: "Heading of the answer\n", face: large),
            Span(text: "The first paragraph explains how ", face: plain),
            Span(text: "finished lines ", face: bold),
            Span(text: "stay where they are while the ", face: plain),
            Span(text: "last ", face: bold, flags: 1),
            Span(text: "words keep arriving, with عربي نص طويل داخل السطر and a family 👨‍👩‍👧‍👦 inside. ", face: plain),
            Span(text: "Bold text goes on ", face: bold),
            Span(text: "until Pneumonoultramicroscopicsilicovolcanoconiosis fills more than one line of a narrow bubble.\n", face: plain),
            Span(text: "\u{FFFC}", face: plain, gap: 3, attachment: 18),
            Span(text: "«Кавычки» и русский текст ", face: plain),
            Span(text: "жирный ", face: bold),
            Span(text: "дальше обычный\u{2028}новая строка 中文字符排版測試", face: plain),
            Span(text: "\r\n\n", face: plain),
            Span(text: "שלום עולם ", face: plain),
            Span(text: "bold ", face: bold),
            Span(text: "in a line that starts from the right.\n", face: plain),
            Span(text: "The last paragraph has (", face: plain),
            Span(text: "brackets", face: bold),
            Span(text: ") and ", face: plain),
            Span(text: "kern ", face: plain, kern: 1.5),
            Span(text: "before it ends, e\u{301} included.", face: plain),
        ]
    }

    private func prefix(_ spans: [Span], _ count: Int) -> [Span] {
        var left = count, result: [Span] = []
        for span in spans where left > 0 {
            var part = span
            part.text = String(span.text.unicodeScalars.prefix(left))
            left -= span.text.unicodeScalars.count
            result.append(part)
        }
        return result
    }

    private func check(_ made: TextBlock, _ expected: TextBlock, _ message: String, line: UInt = #line) {
        XCTAssertEqual(made.lines, expected.lines, message, line: line)
        guard made.lines == expected.lines else { return }
        XCTAssertEqual(made.size, expected.size, message, line: line)
        XCTAssertEqual(made.baselines, expected.baselines, message, line: line)
        XCTAssertEqual(made.runsRightToLeft, expected.runsRightToLeft, message, line: line)
        for row in 0..<made.lines {
            XCTAssertEqual(made.start(row), expected.start(row), message, line: line)
            XCTAssertEqual(made.end(row), expected.end(row), message, line: line)
            XCTAssertEqual(made.widths[row], expected.widths[row], accuracy: 0.001, message, line: line)
            XCTAssertEqual(made.lineMetrics[row].width, expected.lineMetrics[row].width, accuracy: 0.001, message, line: line)
            XCTAssertEqual(made.lineMetrics[row].inkWidth, expected.lineMetrics[row].inkWidth, accuracy: 0.001, message, line: line)
            for byte in stride(from: made.start(row), through: made.end(row), by: 7) {
                XCTAssertEqual(made.x(row, byte), expected.x(row, byte), accuracy: 0.001, message, line: line)
            }
        }
    }

    private func follow(_ counts: [Int], width: Double, natural: Bool = false, line: UInt = #line) throws {
        let type = try typesetter(), fresh = try typesetter()
        var previous: TextBlock?
        for count in counts {
            let key = Typesetter.Key(spans: prefix(answer, count), width: width, natural: natural)
            let made = type.block(key, after: previous)
            check(made, fresh.block(key), "\(count) characters, width \(width)", line: line)
            previous = made
        }
    }

    func testGrowingTextMatchesTextBuiltAtOnce() throws {
        let length = answer.reduce(0) { $0 + $1.text.unicodeScalars.count }
        try follow(Array(1...length), width: 160)
        for width in [90.0, 247.5, 420] {
            try follow(Array(stride(from: 5, to: length, by: 4)) + [length], width: width, natural: width > 400)
        }
    }

    func testShrinkingAndJumpingTextMatchesTextBuiltAtOnce() throws {
        let length = answer.reduce(0) { $0 + $1.text.unicodeScalars.count }
        for width in [90.0, 247.5] {
            try follow(Array(stride(from: length, to: 0, by: -3)), width: width)
            try follow((0..<80).map { 1 + ($0 * 7919) % length }, width: width)
        }
    }

    private func shaped(_ type: Typesetter) -> Set<String> { Set(type.shaper.paragraphs.known.keys.map(\.text)) }

    func testOnlyTheEndOfAGrownTextIsShapedAgain() throws {
        let length = answer.reduce(0) { $0 + $1.text.unicodeScalars.count }
        let before = try typesetter().block(.init(spans: prefix(answer, length - 4), width: 160))
        let type = try typesetter()
        _ = type.block(.init(spans: answer, width: 160), after: before)
        XCTAssertTrue(shaped(type).contains("before it ends, e\u{301} included."))
        XCTAssertFalse(shaped(type).contains("Heading of the answer"))
        XCTAssertFalse(shaped(type).contains("The first paragraph explains how "))
    }

    func testTextIsBuiltWholeWhenItsStartOrShapeChanges() throws {
        let key = Typesetter.Key(spans: answer, width: 160)
        let before = try typesetter().block(key)
        var changes: [Typesetter.Key] = []
        var changed = key
        changed.width = 161
        changes.append(changed)
        changed = key
        changed.lineHeight = 30
        changes.append(changed)
        changed = key
        changed.base = large
        changes.append(changed)
        changed = key
        changed.limit = 40
        changes.append(changed)
        changed = key
        changed.indent = 12
        changes.append(changed)
        changed = key
        changed.truncation = .balance
        changes.append(changed)
        changed = key
        changed.spans[0].text = "Another heading\n"
        changes.append(changed)
        for (index, key) in changes.enumerated() {
            let type = try typesetter()
            let made = type.block(key, after: before)
            XCTAssertTrue(shaped(type).contains("The first paragraph explains how "), "change \(index)")
            check(made, try typesetter().block(key), "change \(index)")
        }
    }

    func testAChangedStyleIsNotTakenFromTheOldLines() throws {
        let key = Typesetter.Key(spans: answer, width: 160)
        let before = try typesetter().block(key)
        for index in key.spans.indices {
            var changed = key
            changed.spans[index].face = Face(family: Palette.system, size: 23, weight: 400)
            check(try typesetter().block(changed, after: before), try typesetter().block(changed), "style of span \(index)")
            changed = key
            changed.spans[index].gap = 9
            check(try typesetter().block(changed, after: before), try typesetter().block(changed), "gap of span \(index)")
        }
    }

    func testAMessageThatGrowsKeepsItsLines() throws {
        let words = "\"## Title\\n\\nThe **first** part of the answer stays, and **nothing** in it changes while the **rest** is written. \""
        let runtime = LoomRuntime(document: try LoomCompiler.compile("""
        state more = "Some"
        VStack { Text(\(words) + more).markdown() }
        """))
        _ = runtime.flush()
        var found: Element?
        runtime.root.forEachDescendant { if $0.kind == .text { found = $0 } }
        let label = try XCTUnwrap(found)
        _ = try typesetter().measureText(label, maxWidth: 120)
        runtime.set("more", .string("Some **more** words"))
        _ = runtime.flush()
        let type = try typesetter()
        let size = type.measureText(label, maxWidth: 120)
        XCTAssertFalse(shaped(type).contains { $0.contains("part of the answer stays") })
        XCTAssertTrue(shaped(type).contains(" words"))
        let content = type.content(label)
        let whole = try typesetter().block(label, content: content, width: 120)
        XCTAssertEqual(size, whole.size)
        check(type.block(label, width: 120), whole, "message")
    }
}
