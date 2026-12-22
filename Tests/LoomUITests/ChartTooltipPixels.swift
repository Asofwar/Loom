import AppKit
import CryptoKit
import XCTest
@testable import LoomCompiler
@testable import LoomCore
@testable import LoomUI

final class ChartTooltipPixels: XCTestCase {
    func testWriteTooltipHashes() throws {
        let cases = [
            ("line", ""), ("line", ", zoomable: true"), ("line", ", style: .classic, zoomable: true"), ("area", ""), ("stackedArea", ""),
            ("bars", ""), ("stackedBars", ""), ("stackedBars", ", style: .classic"), ("percent", ", zoomToPie: true"), ("percent", ", style: .classic"),
            ("step", ""), ("step", ", dualAxis: true"), ("pie", ""), ("pie", ", style: .classic, zoomable: true"),
            ("bars", ", currency: \"TON\", rate: 5.0"), ("stackedBars", ", currency: \"XTR\", rate: 0.013"), ("line", ", zoomed: true"),
        ]
        var lines: [String] = []
        for theme in [LoomTheme.light, .dark] {
            for (type, options) in cases {
                let source = """
                state r = [0.0, 1.0]
                state series = [
                    ["id": "y0", "name": "Joined", "color": "#34C759", "values": [120, 138, 152, 145, 168, 195]],
                    ["id": "y1", "name": "Left", "color": "#FF3B30", "values": [24, 28, 31, 22, 35, 29]],
                    ["id": "y2", "name": "Muted", "color": "#3497ED", "values": [55, 62, 58, 69, 73, 80]]
                ]
                Chart(type: .\(type), series: series, x: [1704067200, 1704153600, 1704240000, 1704326400, 1704412800, 1704499200], range: $r, animated: false\(options)).id("chart")
                """
                let view = LoomView(document: try Document(data: LoomCompiler.compile(source).encoded()), theme: theme, initialState: [:],
                                    frame: NSRect(x: 0, y: 0, width: 440, height: 300))
                view.updateNow()
                let chart = try XCTUnwrap(view.element(id: "chart")?.renderObject as? ChartLayer)
                for point in [CGPoint(x: 60, y: 120), CGPoint(x: 200, y: 110), CGPoint(x: 260, y: 170), CGPoint(x: 400, y: 120)] {
                    chart.hover(at: nil)
                    chart.hover(at: point)
                    guard let tip = chart.sublayers?.first(where: { $0.zPosition == 20 }), !tip.isHidden, let contents = tip.contents else {
                        lines.append("\(theme.isDark) \(type)\(options) \(point) none")
                        continue
                    }
                    let image = contents as! CGImage
                    let data = try XCTUnwrap(image.dataProvider?.data as Data?)
                    let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    lines.append("\(theme.isDark) \(type)\(options) \(point) \(tip.frame) \(hash)")
                }
            }
        }
        XCTAssertGreaterThan(lines.filter { !$0.hasSuffix("none") }.count, 100)
        try (lines.joined(separator: "\n") + "\n").write(toFile: ProcessInfo.processInfo.environment["TOOLTIP_OUT"] ?? "/dev/null", atomically: false, encoding: .utf8)
    }
}
