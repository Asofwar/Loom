import Foundation
import LoomCore
import LoomGeometry

public struct TextRollSpec: Equatable, Sendable {
    public var pending = false
    public var at: Double = 0
    public var duration: Double = 0.42
    public var delay: Double = 0
    public var turns = 2
    public var curve = LoomTiming.bezier(0.25, 0, 0.2, 1)

    public init?(_ v: Value) {
        guard case let .record(r) = v else { return nil }
        pending = r["pending"]?.isTruthy ?? false
        if let a = r["at"]?.asDouble, a.isFinite, a > 0 { at = a }
        if let d = r["duration"]?.asDouble, d.isFinite { duration = max(0, min(10, d)) }
        if let d = r["delay"]?.asDouble, d.isFinite { delay = max(0, min(10, d)) }
        if let t = r["turns"]?.asDouble, t.isFinite { turns = max(0, min(5, Int(t))) }
        if let c = LoomTiming.parse(r["curve"]) { curve = c }
    }
}

public enum TextRollModel {
    public struct MorphSample: Equatable, Sendable {
        public let offsetY: Double
        public let scale: Double
        public let opacity: Float

        public init(offsetY: Double, scale: Double, opacity: Float) {
            self.offsetY = offsetY
            self.scale = scale
            self.opacity = opacity
        }
    }

    public static let offsetFactor: Double = 0.6
    public static let minScale: Double = 0.3
    public static let maxDigits = 32

    struct Digit: Equatable {
        let index: Int
        let value: Int
    }

    static func digits(in string: NSString) -> [Digit]? {
        var digits: [Digit] = []
        for index in 0..<string.length {
            let unit = Int(string.character(at: index))
            guard unit >= 48, unit <= 57 else { continue }
            guard digits.count < maxDigits else { return nil }
            digits.append(Digit(index: index, value: unit - 48))
        }
        return digits.isEmpty ? nil : digits
    }

    static func window(for size: CGSize) -> CGRect {
        CGRect(x: 0, y: -3, width: size.width, height: size.height + 6)
    }

    struct Column: Equatable {
        let frame: CGRect
        let anchor: CGPoint
        let height: CGFloat
        private let glyphX: CGFloat
        private let finalAdvance: CGFloat
        private let advances: [CGFloat]

        init(span: ClosedRange<CGFloat>, pen: CGFloat, baseline: CGFloat, window: CGRect, advances: [CGFloat], ascent: CGFloat, capHeight: CGFloat?, lineHeight: CGFloat?) {
            finalAdvance = span.upperBound - span.lowerBound
            let widest = max(finalAdvance, advances.max() ?? 0)
            let glyphMinX = pen + span.lowerBound
            let center = glyphMinX + finalAdvance / 2
            let minX = (center - widest / 2).rounded(.down) - 2
            let maxX = (center + widest / 2).rounded(.up) + 2
            frame = CGRect(x: minX, y: window.minY, width: maxX - minX, height: window.height)
            let middle = baseline - (capHeight ?? ascent / 2) / 2
            anchor = CGPoint(x: (center - minX) / frame.width, y: middle / frame.height)
            height = lineHeight ?? window.height
            glyphX = glyphMinX - minX
            self.advances = advances
        }

        func value(at step: Int) -> Int { step % 10 }

        func glyphX(at step: Int) -> CGFloat {
            glyphX + (finalAdvance - advances[value(at: step)]) / 2
        }
    }

    @inline(__always)
    public static func morph(_ distance: Double, height: Double) -> MorphSample {
        let amount = min(1, abs(distance))
        let offset = max(-1, min(1, distance)) * height * offsetFactor
        let scale = 1 - (1 - minScale) * amount
        return MorphSample(offsetY: offset, scale: scale, opacity: Float(1 - amount))
    }

    public static func digitSteps(digits: [Int], turns: Int) -> [Int] {
        var result: [Int] = []
        result.reserveCapacity(digits.count)
        var prefix = 0
        for value in digits {
            prefix = min(prefix * 10 + value, 1_000_000)
            result.append(value + 10 * min(turns, prefix / 10))
        }
        return result
    }

    public static func sampleCount(duration: Double) -> Int {
        max(2, Int(ceil(duration * 120)))
    }

    public static func cubicBezierProgress(_ x: Double, x1: Double, y1: Double, x2: Double, y2: Double) -> Double {
        func bezier(_ t: Double, _ a: Double, _ b: Double) -> Double {
            let u = 1 - t
            return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
        }
        let target = max(0, min(1, x))
        var low = 0.0, high = 1.0, t = target
        for _ in 0..<32 {
            let value = bezier(t, x1, x2)
            if abs(value - target) < 1e-6 { break }
            if value < target { low = t } else { high = t }
            t = (low + high) / 2
        }
        return bezier(t, y1, y2)
    }
}
