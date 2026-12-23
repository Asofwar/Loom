import Foundation
import LoomGeometry

public enum LoomIconDrawPlan {
    public static let defaultByteLimit = 16 << 20
    public static let defaultCountLimit = 4096

    public enum PaintMode: Equatable {
        case direct
        case mask
        case tintedLayer
    }

    public static func paintMode(isMask: Bool, hasFill: Bool) -> PaintMode {
        guard hasFill else { return .direct }
        return isMask ? .mask : .tintedLayer
    }

    public static func shouldDraw(rect: CGRect) -> Bool {
        rect.width > 0 && rect.height > 0
    }

    public static func unflippedTranslateY(rect: CGRect) -> CGFloat {
        rect.minY + rect.maxY
    }

    public static func maskScale(pixelWidth: Int, pixelHeight: Int, size: CGSize) -> CGPoint {
        CGPoint(x: CGFloat(pixelWidth) / size.width, y: CGFloat(pixelHeight) / size.height)
    }

    public static func placeMask(pixelWidth: Int, pixelHeight: Int, size: CGSize, scaleBy: (CGFloat, CGFloat) -> Void, translateBy: (CGFloat, CGFloat) -> Void) {
        let scale = maskScale(pixelWidth: pixelWidth, pixelHeight: pixelHeight, size: size)
        scaleBy(scale.x, scale.y)
        translateBy(0, size.height)
        scaleBy(1, -1)
    }

    public static func placeDrawing(in rect: CGRect, flipped: Bool, scaleBy: (CGFloat, CGFloat) -> Void, translateBy: (CGFloat, CGFloat) -> Void) {
        guard !flipped else { return }
        translateBy(0, unflippedTranslateY(rect: rect))
        scaleBy(1, -1)
    }
}
