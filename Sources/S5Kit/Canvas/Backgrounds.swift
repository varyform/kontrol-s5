import CoreGraphics
import Foundation

/// Backgrounds are slow to generate, so each theme's is made once.
final class Backgrounds: @unchecked Sendable {
    static let shared = Backgrounds()
    private let lock = NSLock()
    private var cache: [String: [UInt8]] = [:]

    /// A background drawn with CoreGraphics rather than per pixel.
    static func painted(_ theme: Theme, _ paint: (Canvas) -> Void) -> [UInt8] {
        let w = Pixels.width, h = Pixels.height
        var px = [UInt8](repeating: 255, count: w * h * 4)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            paint(Canvas(ctx: ctx, theme: theme))
        }
        return px
    }

    /// How a theme draws its background with CoreGraphics, if it does (so
    /// it can be drawn at any scale); nil for per-pixel textures.
    static func painter(_ theme: Theme) -> ((Canvas) -> Void)? {
        if theme.layout == .drummer { return { PageRenderer.drawStudioWall($0) } }
        if theme.skin == .notebook { return { PageRenderer.drawNotebookPaper($0) } }
        return nil
    }

    func pixels(for theme: Theme) -> [UInt8] {
        if let px = lock.withLock({ cache[theme.id] }) { return px }
        let px = Self.painter(theme).map { Self.painted(theme, $0) }
            ?? theme.backgroundPixels(width: Pixels.width, height: Pixels.height)
        lock.withLock { cache[theme.id] = px }
        return px
    }

}
