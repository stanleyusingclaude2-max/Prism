#if canImport(CoreGraphics)
// On Apple platforms `CGSize.zero` and the other geometry helpers come from
// CoreGraphics; Foundation alone provides them only on Linux.
import CoreGraphics
#endif
import Foundation

/// Geometry of the actual photo, excluding letterbox margins.
public enum PhotoLayout {
    public static func fittedSize(image: CGSize, viewport: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, viewport.width > 0, viewport.height > 0 else { return .zero }
        let factor = min(viewport.width / image.width, viewport.height / image.height)
        return CGSize(width: image.width * factor, height: image.height * factor)
    }

    public static func focus(offset: CGPoint, content: CGSize, viewport: CGSize) -> CGPoint {
        func fraction(_ offset: CGFloat, _ length: CGFloat, _ visible: CGFloat) -> CGFloat {
            guard length > visible else { return 0.5 }
            return max(0, min(1, (offset + visible / 2) / length))
        }
        return CGPoint(x: fraction(offset.x, content.width, viewport.width),
                       y: fraction(offset.y, content.height, viewport.height))
    }

    public static func offset(focus: CGPoint, content: CGSize, viewport: CGSize) -> CGPoint {
        func origin(_ focus: CGFloat, _ length: CGFloat, _ visible: CGFloat) -> CGFloat {
            guard length > visible else { return (length - visible) / 2 }
            return max(0, min(length - visible, focus * length - visible / 2))
        }
        return CGPoint(x: origin(focus.x, content.width, viewport.width),
                       y: origin(focus.y, content.height, viewport.height))
    }
}
