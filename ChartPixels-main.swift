import AppKit
import CryptoKit
@testable import LoomCompiler
@testable import LoomCore
@testable import LoomUI

struct Missing: Error { let what: String }

@MainActor func need<T>(_ value: T?) throws -> T {
    guard let value else { throw Missing(what: "\(T.self)") }
    return value
}

@MainActor final class ChartPixels {
    private func picture(_ layer: CALayer) throws -> String {
        layer.layoutIfNeeded()
        let width = Int(layer.bounds.width) * 2, height = Int(layer.bounds.height) * 2
        let ctx = try need(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.scaleBy(x: 2, y: 2)
        layer.render(in: ctx)
        let data = try need(ctx.makeImage()?.dataProvider?.data as Data?)
        if Set(data).count <= 8 { throw Missing(what: "blank picture") }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func run() throws {
        let cases = [
            ("line", ""), ("line", ", zoomable: true"), ("line", ", style: .classic, zoomable: true"), ("area", ""), ("stackedArea", ""),
            ("bars", ""), ("stackedBars", ""), ("stackedBars", ", style: .classic"), ("percent", ", zoomToPie: true"), ("percent", ", style: .classic"),
            ("step", ""), ("step", ", dualAxis: true"), ("pie", ""), ("pie", ", style: .classic, zoomable: true"),
            ("bars", ", currency: \"TON\", rate: 5.0"), ("stackedBars", ", currency: \"XTR\", rate: 0.013"), ("line", ", zoomed: true"), ("line", ", dualAxis: true"), ("line", ", loading: true, skeletonSeries: 3"),
        ]
        var lines: [String] = []
        for theme in [LoomTheme.light, .dark] {
            for (type, options) in cases {
                let source = """
                state r = [0.0, 1.0]
                state series = [
                    ["id": "y0", "name": "Joined", "color": "#34C759", "values": [120, 138, 152, 145, 168, 195]],
                    ["id": "y1", "name": "Left", "color": "#FF3B30", "values": [24, 28, 31, 22, 35, 29]],
                    ["id": "y2", "name": "Muted", "values": [55, 62, 58, 69, 73, 80]]
                ]
                Chart(type: .\(type), series: series, x: [1704067200, 1704153600, 1704240000, 1704326400, 1704412800, 1704499200], range: $r, animated: false\(options)).id("chart")
                """
                let view = LoomView(document: try Document(data: LoomCompiler.compile(source).encoded()), theme: theme, initialState: [:],
                                    frame: NSRect(x: 0, y: 0, width: 440, height: 300))
                view.updateNow()
                let chart = try need(view.element(id: "chart")?.renderObject as? ChartLayer)
                for point in [CGPoint(x: 60, y: 120), CGPoint(x: 200, y: 110), CGPoint(x: 260, y: 170), CGPoint(x: 400, y: 120)] {
                    chart.hover(at: nil)
                    chart.hover(at: point)
                    let shot = try picture(chart)
                    lines.append("\(theme.isDark) \(type)\(options) \(point) picture \(shot)")
                    guard let tip = chart.sublayers?.first(where: { $0.zPosition == 20 }), !tip.isHidden, let contents = tip.contents else {
                        lines.append("\(theme.isDark) \(type)\(options) \(point) none")
                        continue
                    }
                    let image = contents as! CGImage
                    let data = try need(image.dataProvider?.data as Data?)
                    let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    lines.append("\(theme.isDark) \(type)\(options) \(point) \(tip.frame) \(hash)")
                }
            }
        }
        print("lines", lines.count, "tooltips", lines.filter { !$0.hasSuffix("none") && !$0.contains(" picture ") }.count)
        try (lines.joined(separator: "\n") + "\n").write(toFile: CommandLine.arguments[1], atomically: false, encoding: .utf8)
    }
}

_ = NSApplication.shared
if #available(macOS 10.15, *) { try MainActor.assumeIsolated { try ChartPixels().run() } } else { fatalError("needs macOS 10.15") }
