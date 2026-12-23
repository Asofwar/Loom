import CoreGraphics
import Foundation

func context(_ side: Int) -> CGContext {
    CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
}

func before(clear: Bool, color: CGColor, scale: CGFloat) -> Data {
    let factor = max(1, scale)
    let ctx = context(max(1, Int(((clear ? 16 : 20) * factor).rounded())))
    ctx.scaleBy(x: factor, y: factor)
    ctx.setStrokeColor(color)
    ctx.setFillColor(color)
    ctx.setLineCap(.round)
    if clear {
        ctx.fillEllipse(in: CGRect(x: 1, y: 1, width: 14, height: 14))
        ctx.setBlendMode(.clear)
        ctx.setLineWidth(1.5)
        ctx.move(to: CGPoint(x: 5.5, y: 5.5)); ctx.addLine(to: CGPoint(x: 10.5, y: 10.5))
        ctx.move(to: CGPoint(x: 10.5, y: 5.5)); ctx.addLine(to: CGPoint(x: 5.5, y: 10.5))
        ctx.strokePath()
    } else {
        ctx.setLineWidth(1.5)
        ctx.strokeEllipse(in: CGRect(x: 4, y: 7, width: 9, height: 9))
        ctx.move(to: CGPoint(x: 11.5, y: 8.5)); ctx.addLine(to: CGPoint(x: 15.5, y: 4.5))
        ctx.strokePath()
    }
    return ctx.makeImage()!.dataProvider!.data! as Data
}

func after(_ icon: LoomSearchFieldIcon, color: CGColor, scale: CGFloat) -> Data {
    let factor = max(1, scale), shape = icon.flipped
    let ctx = context(max(1, Int((icon.side * factor).rounded())))
    ctx.scaleBy(x: factor, y: factor)
    ctx.setStrokeColor(color)
    ctx.setFillColor(color)
    ctx.setLineCap(.round)
    ctx.setLineWidth(LoomSearchFieldIcon.lineWidth)
    if shape.isSolid {
        ctx.fillEllipse(in: shape.circle)
        ctx.setBlendMode(.clear)
    } else {
        ctx.strokeEllipse(in: shape.circle)
    }
    for line in shape.lines {
        ctx.move(to: line.start)
        ctx.addLine(to: line.end)
    }
    ctx.strokePath()
    return ctx.makeImage()!.dataProvider!.data! as Data
}

var same = 0, different = 0
for scale in [0.5, 1, 1.5, 2, 3] as [CGFloat] {
    for color in [CGColor(srgbRed: 0.62, green: 0.62, blue: 0.64, alpha: 1), CGColor(srgbRed: 0.14, green: 0.5, blue: 0.8, alpha: 0.6)] {
        for clear in [false, true] {
            let old = before(clear: clear, color: color, scale: scale), new = after(clear ? .clear : .magnifier, color: color, scale: scale)
            if old == new, old.contains(where: { $0 != 0 }) { same += 1 } else { different += 1; print("different", clear, scale) }
        }
    }
}
print("same", same, "different", different)
